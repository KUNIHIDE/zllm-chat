"""Bounded extraction for ZAI attachments. The worker has no model or tool access."""

import base64
import io
import json
import re
import sys
import zipfile
from pathlib import PurePosixPath


MAX_FILES = 4
MAX_FILE = 2 * 1024 * 1024
MAX_TOTAL = 4 * 1024 * 1024
MAX_REQUEST = 6 * 1024 * 1024
MAX_TEXT = 2600
MAX_PIXELS = 16_000_000
TEXT_EXTENSIONS = {"txt", "csv", "tsv", "md", "json", "xml", "log", "abap", "sql"}
IMAGE_FORMATS = {"png": "PNG", "jpg": "JPEG", "jpeg": "JPEG", "webp": "WEBP", "bmp": "BMP", "gif": "GIF"}
OFFICE_PARTS = {"docx": "word/document.xml", "xlsx": "xl/workbook.xml", "pptx": "ppt/presentation.xml"}


class BadAttachment(ValueError):
    pass


def valid_request(payload):
    return (isinstance(payload, dict) and set(payload) == {"question", "files"}
            and isinstance(payload["question"], str) and len(payload["question"]) <= 2000
            and isinstance(payload["files"], list) and 1 <= len(payload["files"]) <= MAX_FILES)


def read_file(item):
    if (not isinstance(item, dict) or set(item) != {"name", "content"}
            or not isinstance(item["name"], str) or not isinstance(item["content"], str)):
        raise BadAttachment("文件参数无效")
    name = item["name"]
    if not (0 < len(name) <= 180 and name.isprintable() and not re.search(r"[/\\:]", name)):
        raise BadAttachment("只能提交文件名")
    if len(item["content"]) > (MAX_FILE + 2) // 3 * 4:
        raise BadAttachment("文件超过 2 MiB")
    try:
        raw = base64.b64decode(item["content"], validate=True)
    except (ValueError, TypeError):
        raise BadAttachment("文件编码无效") from None
    if not (0 < len(raw) <= MAX_FILE):
        raise BadAttachment("文件为空或超过 2 MiB")
    return name, PurePosixPath(name).suffix.lower().lstrip("."), raw


def bounded(text):
    text = text.replace("\x00", "").strip()
    if not text:
        raise BadAttachment("文件没有可读取的文字")
    return text[:MAX_TEXT], len(text) > MAX_TEXT


def read_text(raw):
    for encoding in (("utf-16",) if raw.startswith((b"\xff\xfe", b"\xfe\xff")) else ("utf-8-sig", "gb18030")):
        try:
            text = raw.decode(encoding)
        except UnicodeError:
            continue
        if any(ord(char) < 32 and char not in "\r\n\t" for char in text):
            break
        return bounded(text)
    raise BadAttachment("文本编码无法识别，或内容为二进制")


def read_image(raw, extension):
    from PIL import Image, ImageOps

    with Image.open(io.BytesIO(raw), formats=[IMAGE_FORMATS[extension]]) as image:
        if image.width * image.height > MAX_PIXELS:
            raise BadAttachment("图片像素超过 1600 万")
        animated = getattr(image, "n_frames", 1) > 1
        image = ImageOps.exif_transpose(image)
        image.thumbnail((2400, 2400))
        if image.mode in {"RGBA", "LA", "P"}:
            image = image.convert("RGBA")
            background = Image.new("RGB", image.size, "white")
            background.paste(image, mask=image.getchannel("A"))
            image = background
        else:
            image = image.convert("RGB")
        for quality in (92, 80, 65):
            output = io.BytesIO()
            image.save(output, "JPEG", quality=quality)
            payload = output.getvalue()
            if len(payload) <= MAX_FILE // 2:
                break
    if len(payload) > MAX_FILE // 2:
        raise BadAttachment("图片转换后体积过大，请缩小后重试")
    note = "（动画仅读取第一帧）" if animated else ""
    return "data:image/jpeg;base64," + base64.b64encode(payload).decode("ascii"), note


def read_pdf(raw):
    from pypdf import PdfReader

    if not raw.startswith(b"%PDF-"):
        raise BadAttachment("文件不是 PDF")
    document = PdfReader(io.BytesIO(raw), strict=False)
    if document.is_encrypted:
        raise BadAttachment("PDF 已加密，请先解密")
    pages = []
    for number, page in enumerate(document.pages[:12], 1):
        text = (page.extract_text() or "").strip()
        if text:
            pages.append(f"第 {number} 页\n{text[:MAX_TEXT + 1]}")
    if not pages:
        reason = "前 12 页没有可提取文字" if len(document.pages) > 12 else "未发现可提取文字"
        raise BadAttachment(f"PDF {reason}，扫描件可转成图片后上传")
    text, truncated = bounded("\n\n".join(pages))
    return text, truncated or len(document.pages) > 12


def check_office(raw, extension):
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        entries = archive.infolist()
        if (len(entries) > 600 or sum(member.file_size for member in entries) > 24 * 1024 * 1024
                or any(member.file_size > 8 * 1024 * 1024 for member in entries)):
            raise BadAttachment("Office 文件展开后超过处理上限")
        names = {member.filename for member in entries}
        if len(names) != len(entries) or OFFICE_PARTS[extension] not in names:
            raise BadAttachment("Office 文件结构与后缀不匹配")
        if any(member.flag_bits & 1 or "vbaproject" in member.filename.lower() or "\\" in member.filename
               or PurePosixPath(member.filename).is_absolute() or ".." in PurePosixPath(member.filename).parts
               for member in entries):
            raise BadAttachment("Office 文件加密、带宏或结构异常")


def read_docx(raw):
    from docx import Document

    document = Document(io.BytesIO(raw))
    lines = []
    truncated = False
    for number, block in enumerate(document.iter_inner_content()):
        if number >= 150:
            truncated = True
            break
        if hasattr(block, "text"):
            if block.text.strip():
                lines.append(block.text[:MAX_TEXT + 1])
        else:
            truncated |= len(block.rows) > 30
            for row in block.rows[:30]:
                truncated |= len(row.cells) > 20
                lines.append("\t".join(cell.text[:MAX_TEXT + 1] for cell in row.cells[:20]))
    text, clipped = bounded("\n".join(lines))
    return text, truncated or clipped


def read_xlsx(raw):
    from openpyxl import load_workbook

    workbook = load_workbook(io.BytesIO(raw), read_only=True, data_only=True, keep_links=False)
    try:
        lines = []
        truncated = len(workbook.worksheets) > 8
        for sheet in workbook.worksheets[:8]:
            sheet.reset_dimensions()
            lines.append("工作表 " + sheet.title)
            for number, row in enumerate(sheet.iter_rows(max_row=81, max_col=21, values_only=True), 1):
                cells = ["" if cell is None else str(cell)[:MAX_TEXT + 1] for cell in row]
                truncated |= bool(cells[20]) or (number > 80 and any(cells))
                if number <= 80 and any(cells[:20]):
                    lines.append(f"第 {number} 行\t" + "\t".join(cells[:20]).rstrip("\t"))
        if not any(line.startswith("第 ") for line in lines):
            raise BadAttachment("工作表中没有已保存的可读单元格值")
        text, clipped = bounded("\n".join(lines))
        return text, truncated or clipped, "（单元格使用已保存的值，公式未重算。每表检查前 80 行、20 列。）"
    finally:
        workbook.close()


def read_pptx(raw):
    from pptx import Presentation

    deck = Presentation(io.BytesIO(raw))
    lines = []
    for number, slide in enumerate(deck.slides, 1):
        if number > 15:
            break
        items = []
        for shape in slide.shapes:
            if shape.has_text_frame and shape.text.strip():
                items.append(shape.text[:MAX_TEXT + 1])
            if shape.has_table:
                items.extend("\t".join(cell.text[:MAX_TEXT + 1] for cell in row.cells) for row in shape.table.rows)
        if any(item.strip() for item in items):
            lines.append(f"第 {number} 张\n" + "\n".join(items))
    text, truncated = bounded("\n\n".join(lines))
    return text, truncated or len(deck.slides) > 15


def extract_batch(payload):
    files = [read_file(item) for item in payload["files"]]
    if sum(len(raw) for _, _, raw in files) > MAX_TOTAL:
        raise BadAttachment("所选附件合计超过 4 MiB")
    results = []
    for name, extension, raw in files:
        item = {"name": name}
        try:
            note = ""
            if extension in IMAGE_FORMATS:
                item["image"], item["note"] = read_image(raw, extension)
            else:
                if extension in OFFICE_PARTS:
                    check_office(raw, extension)
                if extension == "xlsx":
                    text, clipped, note = read_xlsx(raw)
                elif extension in TEXT_EXTENSIONS:
                    text, clipped = read_text(raw)
                elif extension in {"pdf", "docx", "pptx"}:
                    text, clipped = {"pdf": read_pdf, "docx": read_docx, "pptx": read_pptx}[extension](raw)
                else:
                    raise BadAttachment("该文件格式暂不支持")
                item.update(text=text, note=note + ("（内容已截断）" if clipped else ""))
        except BadAttachment as exc:
            item["error"] = str(exc)
        except Exception:
            item["error"] = "文件损坏、内容格式不匹配或无法提取"
        results.append(item)
    return results


def main():
    import resource

    resource.setrlimit(resource.RLIMIT_AS, (640 * 1024 * 1024,) * 2)
    resource.setrlimit(resource.RLIMIT_CPU, (10, 10))
    try:
        raw = sys.stdin.buffer.read(MAX_REQUEST + 1)
        if len(raw) > MAX_REQUEST:
            raise BadAttachment("请求超过处理上限")
        payload = json.loads(raw)
        if not valid_request(payload):
            raise BadAttachment("附件请求格式无效")
        print(json.dumps({"files": extract_batch(payload)}, ensure_ascii=False))
    except (ValueError, RecursionError) as exc:
        message = str(exc) if isinstance(exc, BadAttachment) else "附件请求格式无效"
        print(json.dumps({"error": message}, ensure_ascii=False))


if __name__ == "__main__":
    main()

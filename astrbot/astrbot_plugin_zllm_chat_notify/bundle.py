import base64
import binascii
import io
import zipfile


MAX_ARTIFACT = 64 * 1024
MAX_STAGE_BODY = 192 * 1024


def decode_artifact(encoded):
    if not encoded:
        return b""
    try:
        value = base64.b64decode(encoded, validate=True)
        content = value.decode("utf-8-sig")
    except (binascii.Error, UnicodeError) as exc:
        raise ValueError("Artifact must be UTF-8 text") from exc
    if not content.strip() or "\x00" in content or len(value) > MAX_ARTIFACT:
        raise ValueError("Invalid artifact length")
    return value


def build_bundle(request, applicant, title, logic, skill, abap):
    text = skill.decode("utf-8-sig")
    lines = text.splitlines()
    if not lines or lines[0] != "---" or "---" not in lines[1:]:
        raise ValueError("Missing SKILL.md front matter")
    summary = (f"# {title}\n\n需求编号 {request}\nSAP 申请账号 {applicant}\n\n"
               f"## 业务与实现说明\n\n{logic}\n")
    if abap:
        summary += "\n附带的 ABAP 文件为审阅草稿，试用和发布须通过 SAP 的工具管理。\n"
    stream = io.BytesIO()
    with zipfile.ZipFile(stream, "w") as archive:
        for name, body in (("SKILL.md", skill), ("README.md", summary.encode()), ("tool-draft.abap", abap)):
            if body:
                archive.writestr(zipfile.ZipInfo(name), body, compress_type=zipfile.ZIP_DEFLATED)
    return stream.getvalue()

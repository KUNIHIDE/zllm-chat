"""Retrieve public SAP Help topics through the portal's own content service."""

import json
import re
from dataclasses import dataclass, replace
from datetime import datetime, timezone
from html.parser import HTMLParser
from urllib.parse import parse_qsl, urlsplit

import httpx


HOST = "https://help.sap.com"
TOPICS = {
    "GR_BASED_INVOICE_VERIFICATION": "Goods-Receipt-Based Invoice Verification",
    "PURCHASE_ORDER": "Purchase Order",
    "GOODS_RECEIPT": "Goods Receipt",
    "INVOICE_VERIFICATION": "Logistics Invoice Verification",
    "STOCK_TRANSFER": "Stock Transport Order",
    "SALES_ORDER": "Sales Order",
    "SALES_AREA": "Sales Area",
    "SALES_ORDER_CREATION": "Creating a Sales Order",
    "SALES_DELIVERY_COMPLETION": "Updating Delivery Status in Sales Orders",
    "DELIVERY": "Delivery Processing",
    "ARCHIVED_DELIVERY": "Display Function for Archived Deliveries",
    "BILLING": "Billing Document",
    "MATERIAL_MASTER": "Material Master",
    "PRODUCTION_ORDER": "Production Order",
    "INVENTORY_MANAGEMENT": "Inventory Management and Physical Inventory",
    "BUSINESS_PARTNER": "Business Partner",
    "ACCOUNTING_DOCUMENT": "Accounting Document",
    "AUTHORIZATION": "Authorization Objects and Authorization Checks",
    "ABAP_OPEN_SQL": "ABAP SQL",
    "ABAP_ENHANCEMENTS": "Enhancement Framework",
    "SAPSCRIPT_TEXT": "SAPscript Text Management",
    "BACKGROUND_JOBS": "Background Processing",
}
# Preserve the older catalogue label when the portal changes an article title.
FORMER_TITLES = {"ARCHIVED_DELIVERY": ("Displaying Archived Deliveries",)}
PRODUCT_IDS = {
    "SAP_ERP": ("SAP_ERP", "SAP_ERP_SPV"),
    "SAP_S4HANA_ON_PREMISE": ("SAP_S4HANA_ON-PREMISE",),
    "SAP_S4HANA_CLOUD": ("SAP_S4HANA_CLOUD",),
    "SAP_NETWEAVER": (
        "SAP_NETWEAVER", "SAP_NETWEAVER_700", "SAP_NETWEAVER_701", "SAP_NETWEAVER_702",
        "SAP_NETWEAVER_731", "SAP_NETWEAVER_731_BW_ABAP", "SAP_NETWEAVER_740", "SAP_NETWEAVER_750",
    ),
}
PRODUCTS = {alias: product for product, aliases in PRODUCT_IDS.items() for alias in aliases}
HEX = r"[0-9a-fA-F]{32}"
PAGE = re.compile(rf"/docs/([A-Z0-9_-]+)/({HEX})/({HEX})[.]html")
RELEASE = re.compile(r"[0-9]{1,4}(?:[.](?:[0-9]{1,4}|latest)){0,3}", re.I)
LOCALES = set("en-US en-GB zh-CN zh-TW de-DE ja-JP fr-FR it-IT es-ES ko-KR pt-BR".split())
REQUESTED_RELEASE = {
    "SAP_ERP": r"6[.]0(?: EHP[0-8])?(?: SP[0-9]{1,2})?",
    "SAP_S4HANA_ON_PREMISE": r"(?:[12][0-9]{3})(?: (?:FPS|SPS)[0-9]{1,2})?",
    "SAP_S4HANA_CLOUD": r"2[0-9]{3}",
    "SAP_NETWEAVER": r"7[.](?:00|01|02|03|30|31|40|50)(?: SPS?[0-9]{1,2})?",
}
SECTION_NAMES = {
    "PURPOSE": {"purpose", "use", "用途", "使用"},
    "DEFINITION": {"definition", "定义"},
    "PREREQUISITES": {"prerequisites", "prerequisite", "前提条件", "先决条件", "前提"},
    "PROCEDURE": {"procedure", "steps", "过程", "步骤", "操作步骤"},
    "RESULT": {"result", "results", "结果"},
}
MAX_BYTES = 2 * 1024 * 1024
MESSAGES = {
    "OK": "已读取 SAP Help 官方正文。适用范围以所列文档集与正文为准。",
    "INVALID_INPUT": "请使用公开主题或完整 SAP Help 文档链接，并核对产品、版本和章节。",
    "NO_MATCH": "本次官网检索未找到可核实的同产品主题。",
    "NO_VERIFIED_BODY": "官网本次未返回能与该主题匹配的公开正文。",
    "SECTION_UNVERIFIED": "读到了官方主题，但本次未找到所请求章节的正文。",
    "VERSION_MISMATCH": "官网返回的文档版本与指定版本不同。",
    "VERSION_UNVERIFIED": "官网正文回执无法核实该指定版本。",
    "LANGUAGE_MISMATCH": "官网返回的正文字段与指定语言不同。",
    "PRODUCT_MISMATCH": "官网返回的是另一产品的文档。",
    "SAP_HELP_UNAVAILABLE": "本次无法连接 SAP Help 公开正文服务。",
}


class DocError(Exception):
    def __init__(self, status):
        self.status = status


@dataclass(frozen=True)
class Link:
    url: str
    alias: str
    package: str
    topic: str
    release: str
    locale: str
    guide_root: bool = False
    component: str = ""

    @property
    def product(self):
        return PRODUCTS[self.alias]


def link_from_url(url):
    if not isinstance(url, str) or len(url) > 230 or not re.fullmatch(r"[A-Za-z0-9._:/?=&-]+", url):
        raise DocError("INVALID_INPUT")
    parsed = urlsplit(url)
    match = PAGE.fullmatch(parsed.path)
    if parsed.scheme != "https" or parsed.netloc != "help.sap.com" or not match:
        raise DocError("INVALID_INPUT")
    alias, package, topic = match.groups()
    if alias not in PRODUCTS:
        raise DocError("INVALID_INPUT")
    try:
        pairs = parse_qsl(parsed.query, strict_parsing=True, keep_blank_values=True, max_num_fields=4)
    except ValueError as exc:
        raise DocError("INVALID_INPUT") from exc
    args = dict(pairs)
    if len(args) != len(pairs) or set(args) - {"locale", "state", "version", "ai"}:
        raise DocError("INVALID_INPUT")
    if ("version" in args and not RELEASE.fullmatch(args["version"])
        or "locale" in args and args["locale"] not in LOCALES
        or args.get("state", "PRODUCTION") != "PRODUCTION" or args.get("ai", "true") != "true"):
        raise DocError("INVALID_INPUT")
    return Link(url, alias, package.lower(), topic.lower(), args.get("version", ""), args.get("locale", ""))


def validate_request(body):
    fields = {"topic_id", "product", "version", "official_url", "section"}
    if not isinstance(body, dict) or set(body) - fields or any(not isinstance(v, str) for v in body.values()):
        raise DocError("INVALID_INPUT")
    topic, product, version, url, section = (
        body.get(name, "") for name in ("topic_id", "product", "version", "official_url", "section")
    )
    link = link_from_url(url) if url else None
    if link and not product:
        product = link.product
    if (product not in PRODUCT_IDS or (topic and topic not in TOPICS) or (not link and not topic)
        or (link and product != link.product) or (section and section not in SECTION_NAMES)):
        raise DocError("INVALID_INPUT")
    if version and not re.fullmatch(REQUESTED_RELEASE[product], version, re.I):
        raise DocError("INVALID_INPUT")
    return topic, product, version, link, section


def same_release(wanted, actual):
    if not wanted:
        return True
    # The portal labels service packs SP02, while user input may be SP2.
    def tokens(value):
        return tuple(re.sub(r"^0+(?=\d)", "", part) for part in re.findall(r"[A-Z]+|\d+", value.upper()))
    requested = tokens(wanted)
    return tokens(actual)[:len(requested)] == requested


def portal_url(raw):
    if isinstance(raw, str) and raw.startswith("/docs/"):
        raw = HOST + raw
    return link_from_url(raw)


async def read_api(client, operation, params):
    if operation not in {"elasticsearch", "deliverableMetadata", "pagecontent"}:
        raise ValueError("unsupported operation")
    try:
        async with client.stream("GET", f"{HOST}/http.svc/{operation}", params=params) as response:
            if response.status_code == 404:
                raise DocError("NO_VERIFIED_BODY")
            if response.status_code in {401, 403}:
                raise DocError("NO_VERIFIED_BODY")
            if (response.status_code != 200
                or not response.headers.get("content-type", "").lower().startswith("application/json")):
                raise DocError("SAP_HELP_UNAVAILABLE")
            data = bytearray()
            async for chunk in response.aiter_bytes():
                data.extend(chunk)
                if len(data) > MAX_BYTES:
                    raise DocError("NO_VERIFIED_BODY")
        result = json.loads(data)
    except (httpx.HTTPError, ValueError, RecursionError) as exc:
        raise DocError("SAP_HELP_UNAVAILABLE") from exc
    if not isinstance(result, dict) or result.get("status") != "OK" or not isinstance(result.get("data"), dict):
        raise DocError("NO_VERIFIED_BODY")
    return result["data"]


def normalized(title):
    return " ".join(re.findall(r"[^\W_]+", title.casefold()))


# Keep qualifiers intact unless the title ends with a component-shaped code.
# The suffix still participates in consistency checks and is returned to SAP.
COMPONENT_SUFFIX = re.compile(r"\s+\(([A-Z]{2,3}(?:-[A-Z][A-Z0-9]{1,5}){1,3})\)$")


def split_component(title):
    title = title.strip()
    match = COMPONENT_SUFFIX.search(title)
    return (title[:match.start()], match[1]) if match else (title, "")


def document_label(value):
    if isinstance(value, str) and 0 < len(value) <= 180 and not any(ch in value for ch in "<>\u202e"):
        return " ".join(value.split())
    return ""


def title_match(terms, title):
    """Match a complete registered English title, preserving modifiers and order.

    Score only eligible titles. A related topic cannot replace the requested
    subject just because it shares one or more words with it.
    """
    articles = {"a", "an", "the"}

    def words(value):
        tokens = normalized(value).split()
        return tokens[1:] if tokens and tokens[0] in articles else tokens

    def plural(word):
        if len(word) < 4 or not word.isascii() or not word.isalpha():
            return word
        if word.endswith("y") and word[-2] not in "aeiou":
            return word[:-1] + "ies"
        return word + ("es" if word.endswith(("s", "x", "z", "ch", "sh")) else "s")

    terms, required = split_component(terms)
    title, found = split_component(title)
    if required and found and required != found:
        return 0
    expected, actual = words(terms), words(title)
    # Only a known article in the catalog may be omitted inside a phrase.
    # Dropping every "a" could hide a qualifier such as a trailing class code.
    for index in reversed(range(len(expected) - 1)):
        if expected[index] in articles:
            del expected[index]
            if index < len(actual) - 1 and actual[index] in articles:
                del actual[index]
    if not expected or not actual or expected[:-1] != actual[:-1]:
        return 0
    if expected == actual:
        if terms.casefold() == title.casefold():
            return 4
        return 3 if normalized(terms) == normalized(title) else 2
    return int(plural(expected[-1]) == actual[-1] or plural(actual[-1]) == expected[-1])


def topic_score(topic, title):
    return max(title_match(label, title) for label in (TOPICS[topic], *FORMER_TITLES.get(topic, ())))


async def discover(client, topic, product, wanted=""):
    terms = TOPICS[topic]
    params = {
        "q": terms, "area": "content", "language": "en-US", "state": "PRODUCTION",
        "advancedSearch": 0, "excludeNotSearchable": 1, "transtype": "html,standard",
        "product": ",".join(PRODUCT_IDS[product]), "to": 12,
    }
    data = await read_api(client, "elasticsearch", params)
    entries = data.get("results")
    if not isinstance(entries, list):
        raise DocError("NO_MATCH")
    candidates = {}
    wrong_release = False
    for entry in entries[:12]:
        if not isinstance(entry, dict) or not isinstance(entry.get("title"), str):
            continue
        try:
            link = portal_url(entry.get("url"))
        except DocError:
            continue
        if (link.product != product or link.locale not in ("", params["language"])
            or entry.get("productId") not in (None, "", link.alias)
            or (link.release and entry.get("versionId") not in (None, "", link.release))):
            continue
        title = entry["title"]
        guide = document_label(entry.get("deliverableTitle"))
        page_score, guide_score = topic_score(topic, title), topic_score(topic, guide)
        guide_code = split_component(guide)[1]
        if not page_score and not (guide_score and guide_code):
            continue
        # A component guide may appear in search only via unrelated subtopics.
        # Resolve its own landing page; never cite those subtopics instead.
        root = not page_score
        component = guide_code if root else split_component(title)[1]
        link = replace(link, guide_root=root, component=component)
        key = (link.alias, link.package, link.release, link.locale, "" if root else link.topic)
        release = entry.get("version")
        preferred = bool(wanted and isinstance(release, str) and release.strip())
        if preferred and not same_release(wanted, release):
            wrong_release = True
            continue
        overlap = len(set(normalized(terms).split()) & set(normalized(guide).split()))
        # Component labels help rank eligible ties. They cannot make an
        # unrelated title eligible or establish that the guide applies locally.
        rank = (preferred, max(page_score, guide_score), bool(guide_score), page_score,
                bool(guide_code), overlap)
        if key not in candidates or rank > candidates[key][0]:
            candidates[key] = (rank, link)
    if not candidates and wrong_release:
        raise DocError("VERSION_MISMATCH")
    return [link for _, link in sorted(candidates.values(), key=lambda record: record[0], reverse=True)][:3]


def check_redirect(original, target):
    if target.product != original.product or target.topic != original.topic:
        raise DocError("NO_VERIFIED_BODY")
    if original.release and target.release.lower() != original.release.lower():
        raise DocError("VERSION_MISMATCH")
    if original.locale and target.locale != original.locale:
        raise DocError("LANGUAGE_MISMATCH")


async def get_article(client, link, wanted):
    original = link
    for _ in range(3):
        params = {
            "product_url": link.alias, "deliverable_url": link.package,
            "version": link.release or "LATEST", "language": link.locale or "en-US",
            "state": "PRODUCTION", "loadlandingpageontopicnotfound": "false",
        }
        if not link.guide_root:
            params["topic_url"] = link.topic + ".html"
        data = await read_api(client, "deliverableMetadata", params)
        if link.guide_root:
            landing = data.get("topicLoio")
            if (data.get("redirect") or data.get("deliverableLoio") != link.package
                or not isinstance(landing, str) or not re.fullmatch(HEX, landing)):
                raise DocError("NO_VERIFIED_BODY")
            url = urlsplit(link.url)
            path = url.path.rsplit("/", 1)[0] + "/" + landing + ".html"
            link = link_from_url(url._replace(path=path).geturl())
        if not data.get("redirect"):
            break
        try:
            link = portal_url(data["redirect"])
        except DocError as exc:
            raise DocError("NO_VERIFIED_BODY") from exc
        check_redirect(original, link)
    else:
        raise DocError("NO_VERIFIED_BODY")

    meta = data.get("deliverable")
    if not isinstance(meta, dict) or PRODUCTS.get(meta.get("product")) != link.product:
        raise DocError("PRODUCT_MISMATCH")
    if (data.get("deliverableLoio", link.package) != link.package
        or data.get("topicLoio") != link.topic or data.get("filePath") != link.topic + ".html"):
        raise DocError("NO_VERIFIED_BODY")
    deliverable, build = meta.get("id"), meta.get("buildNo")
    release, version, locale = meta.get("version"), meta.get("versionName"), meta.get("language")
    if not isinstance(deliverable, int) or not isinstance(build, int) or deliverable <= 0 or build <= 0:
        raise DocError("NO_VERIFIED_BODY")
    if not isinstance(release, str) or not RELEASE.fullmatch(release):
        if wanted or original.release:
            raise DocError("VERSION_UNVERIFIED")
        release = ""
    if original.release and release.lower() != original.release.lower():
        raise DocError("VERSION_MISMATCH")
    version = version.strip() if isinstance(version, str) else ""
    if wanted and not version:
        raise DocError("VERSION_UNVERIFIED")
    if wanted and not same_release(wanted, version):
        raise DocError("VERSION_MISMATCH")
    if locale != (original.locale or "en-US"):
        raise DocError("LANGUAGE_MISMATCH")

    page = await read_api(client, "pagecontent", {
        "deliverable_id": deliverable, "buildNo": build, "file_path": data["filePath"],
        "deliverableInfo": 1, "loadlandingpageontopicnotfound": "false",
    })
    identity, header, body = page.get("currentPage"), page.get("deliverable"), page.get("body")
    if (page.get("fallback") or not isinstance(identity, dict) or not isinstance(header, dict)
        or identity.get("loio") != link.topic or identity.get("u") != data["filePath"]
        or header.get("loio") != link.package or header.get("state") != "PRODUCTION"
        or not isinstance(body, str) or not body.strip()
        or not isinstance(identity.get("t"), str) or not identity["t"].strip()):
        raise DocError("NO_VERIFIED_BODY")
    if release and header.get("version") != release:
        raise DocError("VERSION_MISMATCH")
    page_locale = header.get("languageCode")
    if locale and page_locale != locale:
        raise DocError("LANGUAGE_MISMATCH")
    document = document_label(header.get("title"))
    if original.guide_root and (not document or header.get("landingPage") != data["filePath"]):
        raise DocError("NO_VERIFIED_BODY")
    return link, identity["t"], version, page_locale if page_locale in LOCALES else "", body, document


class Article(HTMLParser):
    """Capture paragraph, list and heading text in document order."""
    ignored = {"head", "script", "style", "noscript", "nav", "svg", "button"}
    content = {"p", "li", "dt", "dd", "pre", "th", "td", "div", "section", "blockquote"}
    heading = {"h1", "h2", "h3", "h4", "h5", "h6"}
    void = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "wbr"}

    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.hidden = []
        self.stack = []
        self.pending = []
        self.blocks = []

    def flush(self):
        text = " ".join("".join(self.pending).split())
        self.pending.clear()
        if text:
            title = next((tag for tag in reversed(self.stack) if tag in self.heading), "")
            marker = "HEADING" if title else "LIST" if "li" in self.stack else "PARAGRAPH"
            if not self.blocks or self.blocks[-1] != (title, marker, text):
                self.blocks.append((title, marker, text))

    def handle_starttag(self, tag, attrs):
        if self.hidden:
            if tag not in self.void:
                self.hidden.append(tag)
            return
        if tag in self.ignored:
            self.hidden.append(tag)
            return
        if tag in self.content or tag in self.heading:
            self.flush()
        elif tag == "br":
            self.pending.append(" ")
        if tag not in self.void:
            self.stack.append(tag)

    def handle_endtag(self, tag):
        if self.hidden:
            while tag in self.hidden:
                if self.hidden.pop() == tag:
                    break
            return
        if tag in self.content or tag in self.heading:
            self.flush()
        if tag in self.stack:
            while self.stack.pop() != tag:
                pass

    def handle_data(self, text):
        if not self.hidden and "body" in self.stack:
            self.pending.append(text)


def extract(body, section, terms="", component=""):
    parser = Article()
    parser.feed(body)
    parser.close()
    parser.flush()
    heading = ""
    rows = []
    level = 0
    blocks = parser.blocks
    if terms:
        # Some pages have no h1. Where one exists, check the first article
        # heading and avoid returning introductory or adjacent article text.
        for index, (tag, _, text) in enumerate(blocks):
            if tag == "h1":
                heading_component = split_component(text)[1]
                if (not title_match(terms, text)
                    or (component and heading_component and component != heading_component)):
                    raise DocError("NO_MATCH")
                blocks = blocks[index + 1:]
                break
    for tag, marker, text in blocks:
        if tag == "h1":
            if terms or heading:
                break
            continue
        if marker == "HEADING":
            current = int(tag[1])
            if section:
                if heading and current <= level:
                    break
                if not heading and normalized(text) not in SECTION_NAMES[section]:
                    continue
                if not heading:
                    heading, level = text, current
                    continue
            elif not heading:
                heading = text
        if (not section or heading) and normalized(text) not in {"loading", "sap help portal", "loading please wait"}:
            rows.append((marker, text))
    if sum(len(text) for mark, text in rows if mark != "HEADING") < 20:
        raise DocError("SECTION_UNVERIFIED" if section else "NO_VERIFIED_BODY")
    items = []
    truncated = False
    for marker, text in rows:
        if len(items) >= 12:
            truncated = True
            break
        if len(text) > 1600:
            prefix = text[:1600].rsplit(" ", 1)[0] or text[:1600]
            items.append({"sequence": len(items) + 1, "marker": marker, "text": prefix})
            truncated = True
            break
        items.append({"sequence": len(items) + 1, "marker": marker, "text": text})
    excerpt = next((item["text"] for item in items if item["marker"] != "HEADING"), "")[:460]
    if not excerpt:
        raise DocError("NO_VERIFIED_BODY")
    return heading, items, excerpt, truncated


async def lookup(client, body):
    attempts = 0
    try:
        topic, product, version, direct, section = validate_request(body)
        terms = TOPICS.get(topic, "")
        candidates = [direct] if direct else await discover(client, topic, product, version)
        reason = "NO_MATCH"
        for candidate in candidates:
            attempts += 1
            try:
                link, title, edition, locale, html, document = await get_article(client, candidate, version)
                component = split_component(title)[1]
                if candidate.guide_root and not (topic_score(topic, document) and title_match(title, document)):
                    raise DocError("NO_MATCH")
                if candidate.component and candidate.component != component:
                    raise DocError("NO_MATCH")
                if terms and not topic_score(topic, title):
                    if direct:
                        # Page identity was checked. Keep only a bounded metadata title
                        # for a user-supplied link, never the unrelated article body.
                        label = " ".join(title.split())
                        detail = f"页面标题《{label}》" if 0 < len(label) <= 160 and not any(
                            ch in label for ch in "<>\u202e"
                        ) else "页面标题"
                        return {
                            "status": "NO_MATCH", "attempts": attempts, "sources": [],
                            "message": f"指定链接的{detail}与请求主题《{terms}》未匹配。该页正文未作为依据。",
                        }
                    continue
                heading, items, excerpt, truncated = extract(html, section, title, component)
            except DocError as exc:
                reason = exc.status
                continue
            source = {
                "title": title, "url": link.url, "product": link.product, "version": edition,
                "document_title": document, "component": component,
                "version_status": "VERIFIED" if edition else "UNKNOWN",
                "language": locale, "language_status": "VERIFIED" if locale else "UNKNOWN",
                "section_kind": section, "section_heading": heading,
                "items": items, "excerpt": excerpt, "truncated": truncated,
                "coverage": "PARTIAL" if truncated else "COMPLETE",
                "truncation_reason": "RESPONSE_LIMIT" if truncated else "",
                "retrieval": "LIVE", "content_form": "OFFICIAL_HTML",
                "fetched_date": datetime.now(timezone.utc).date().isoformat(),
            }
            note_numbers = {}
            for item in items:
                for number in re.findall(r"\bSAP\s+Note\s+(?:No[.]?\s*)?([1-9][0-9]{0,9})\b", item["text"], re.I):
                    note_numbers[number] = None
            source["note_references"] = [{"note_number": number} for number in list(note_numbers)[:5]]
            return {"status": "OK", "message": MESSAGES["OK"], "attempts": attempts, "sources": [source]}
        raise DocError(reason)
    except DocError as exc:
        return {"status": exc.status, "message": MESSAGES[exc.status], "attempts": attempts, "sources": []}

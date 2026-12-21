import json
import re
from hashlib import sha256
from hmac import compare_digest
from ipaddress import ip_address, ip_network

from astrbot.api.web import json_response
from astrbot.core.platform.platform import Platform, PlatformStatus
from astrbot.core.platform.platform_metadata import PlatformMetadata

from .bundle import MAX_STAGE_BODY, decode_artifact


ROUTE = "zllm-chat-notify"
FIELDS = {"event_id", "request", "applicant", "title", "logic"}
STAGE_FIELDS = FIELDS | {"op", "skill_b64", "abap_b64"}


def sap_networks(entries):
    # 本入口同时供微信与个人记忆使用。网段只用于校验来源，租户仍须逐个登记。
    if not isinstance(entries, list):
        raise ValueError("sources must be a list")
    networks = set()
    for index, raw in enumerate(entries, 1):
        entry = raw.strip() if isinstance(raw, str) else ""
        if not re.fullmatch(r"[0-9a-fA-F:.]+(?:/[1-9][0-9]{0,2})?", entry):
            raise ValueError(f"Invalid SAP source at entry {index}")
        networks.add(ip_network(entry, strict=True))
    return networks


class SapNotifyIngress(Platform):
    def __init__(self, queue, store, settings, route=ROUTE):
        super().__init__({"id": route, "unified_webhook_mode": True, "webhook_uuid": route}, queue)
        self.route = route
        self.store = store
        self.sources = sap_networks(settings["sources"])
        tenants = settings["tenants"]
        if not isinstance(tenants, list) or not all(
                isinstance(tenant, str) and re.fullmatch(r"[A-Z0-9]{3}/[0-9]{3}", tenant) for tenant in tenants):
            raise ValueError("Invalid SAP tenant scope")
        self.tenants = set(tenants)
        self.header_hash = settings["authorization_sha256"]
        if not self.sources or not self.tenants or not re.fullmatch(r"[a-f0-9]{64}", self.header_hash):
            raise ValueError("Notification ingress configuration is incomplete")
        self.status = PlatformStatus.RUNNING

    def meta(self):
        return PlatformMetadata(name=self.route, id=self.route, description="Authenticated ZAI SAP ingress",
                                support_streaming_message=False, support_proactive_message=False)

    async def run(self):
        pass

    def authorized(self, request):
        try:
            source = ip_address(request.remote_addr)
        except ValueError:
            source = None
        authorization = request.headers.get("authorization", "")
        return (source is not None and any(source in network for network in self.sources)
                and 0 < len(authorization) <= 400
                and compare_digest(sha256(authorization.encode()).hexdigest(), self.header_hash))

    async def webhook_callback(self, request):
        if not self.authorized(request):
            return json_response({"status": "DENIED"}, status_code=403)
        if (request.content_type or "").split(";", 1)[0] != "application/json":
            return json_response({"status": "INVALID_INPUT"}, status_code=415)
        size = request.headers.get("content-length", "")
        if not size.isascii() or not size.isdecimal() or len(size) > 6 or int(size) > MAX_STAGE_BODY:
            return json_response({"status": "INVALID_INPUT"}, status_code=413)
        raw = await request.get_data()
        if len(raw) > MAX_STAGE_BODY:
            return json_response({"status": "INVALID_INPUT"}, status_code=413)
        try:
            event = json.loads(raw)
            if not isinstance(event, dict) or any(not isinstance(v, str) for v in event.values()):
                raise ValueError("Invalid event")
            operation = event.get("op", "")
            fields = set(event)
            if not (fields == FIELDS or fields == FIELDS | {"op"} and operation in {"bundle", "status", "text"}
                    or fields == STAGE_FIELDS and operation == "stage"):
                raise ValueError("Invalid event fields")
            if event["applicant"].rsplit("/", 1)[0] not in self.tenants:
                return json_response({"status": "DENIED"}, status_code=403)
            details = {field: event[field] for field in FIELDS}
            if operation == "stage":
                result = self.store.stage_bundle(**details, skill=decode_artifact(event["skill_b64"]),
                                                 abap=decode_artifact(event["abap_b64"]))
                return json_response({"status": result}, status_code=200 if result == "STAGED" else 409)
            if len(raw) > 4096:
                return json_response({"status": "INVALID_INPUT"}, status_code=413)
            if operation == "status":
                summary = self.store.summary(**details)
                if summary is None:
                    return json_response({"status": "NOT_FOUND"}, status_code=404)
                return json_response({"status": "FOUND", "accepted": summary.get("ACCEPTED", 0),
                                      "waiting": summary.get("QUEUED", 0) + summary.get("IN_FLIGHT", 0),
                                      "other": sum(summary.values()) - summary.get("ACCEPTED", 0)
                                      - summary.get("QUEUED", 0) - summary.get("IN_FLIGHT", 0)})
            results = self.store.enqueue_request(**details, require_bundle=operation == "bundle")
            if results is None:
                return json_response({"status": "BUNDLE_UNAVAILABLE"}, status_code=409)
        except (ValueError, RecursionError):
            return json_response({"status": "INVALID_INPUT"}, status_code=400)
        return json_response({"status": "RECORDED", "recipients": len(results),
                              "unbound": sum(state == "UNBOUND" for state in results.values())})

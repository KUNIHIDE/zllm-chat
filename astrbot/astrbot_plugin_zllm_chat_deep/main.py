import json
import re
from ipaddress import ip_address, ip_network
from urllib.parse import urlsplit

from astrbot.api.star import Context, Star, StarTools
from astrbot.api.web import json_response
from astrbot.core.platform.platform import Platform, PlatformStatus
from astrbot.core.platform.platform_metadata import PlatformMetadata
from astrbot.core.provider.sources.openai_source import ProviderOpenAIOfficial

from .runner import DEFAULT_QUEUE_TIMEOUT, DEFAULT_TASK_TIMEOUT, Runner, TaskError


WEBHOOK_ID = "zllm-chat-deep"
MAX_BODY = 8 * 1024 * 1024
OPTIONS = {
    "temperature", "top_p", "max_tokens", "max_completion_tokens", "frequency_penalty",
    "presence_penalty", "stop", "seed", "response_format", "parallel_tool_calls", "reasoning_effort", "thinking",
}
OWNER = re.compile(r"[A-Z0-9]{3}/[0-9]{3}/[A-Za-z0-9_./@-]{1,12}")
TASK_ID = re.compile(r"[A-F0-9]{32}")
STEP_ID = re.compile(r"[a-f0-9]{64}")


def sap_networks(entries):
    # 独立安装的插件仅接受单个 IP 或带前缀长度的网络地址，不纠正误填的主机位。
    if not isinstance(entries, list):
        raise ValueError("allowed_sap_hosts must be a list")
    networks = set()
    for index, raw in enumerate(entries, 1):
        entry = raw.strip() if isinstance(raw, str) else ""
        if not re.fullmatch(r"[0-9a-fA-F:.]+(?:/[1-9][0-9]{0,2})?", entry):
            raise ValueError(f"Invalid SAP source at entry {index}")
        networks.add(ip_network(entry, strict=True))
    return networks


class SapTaskWebhook(Platform):
    def __init__(self, event_queue, handle):
        super().__init__({"id": WEBHOOK_ID, "unified_webhook_mode": True, "webhook_uuid": WEBHOOK_ID}, event_queue)
        self.handle = handle
        self.status = PlatformStatus.RUNNING

    def meta(self):
        return PlatformMetadata(name=WEBHOOK_ID, id=WEBHOOK_ID, description="SAP deep investigation",
                                support_streaming_message=False, support_proactive_message=False)

    async def run(self):
        pass

    async def webhook_callback(self, request):
        return await self.handle(request)


class ZllmChatDeep(Star):
    def __init__(self, context: Context, config):
        super().__init__(context)
        self.config = config
        self.webhook = None
        self.runner = None

    async def initialize(self):
        manager = self.context.platform_manager
        if any(platform.config.get("webhook_uuid") == WEBHOOK_ID for platform in manager.platform_insts):
            raise RuntimeError("Duplicate SAP deep investigation webhook")
        self.sources = sap_networks(self.config.get("allowed_sap_hosts", []))
        self.runner = Runner(StarTools.get_data_dir(), self.complete,
                             step_timeout=int(self.config.get("step_timeout_seconds", 85)),
                             queue_timeout=int(self.config.get("queue_timeout_seconds", DEFAULT_QUEUE_TIMEOUT)),
                             task_timeout=int(self.config.get("task_timeout_seconds", DEFAULT_TASK_TIMEOUT)))
        self.webhook = SapTaskWebhook(manager.event_queue, self.handle)
        manager.platform_insts.append(self.webhook)

    async def terminate(self):
        platforms = self.context.platform_manager.platform_insts
        if self.webhook in platforms:
            platforms.remove(self.webhook)
        if self.runner is not None:
            await self.runner.close()

    async def complete(self, payload):
        provider = self.context.get_provider_by_id(self.config.get("provider_id", "").strip())
        approved = self.config.get("approved_local_base_url", "").strip().rstrip("/")
        url = urlsplit(approved)
        if (not isinstance(provider, ProviderOpenAIOfficial) or url.scheme not in {"http", "https"}
                or url.username or url.query or url.fragment or not url.hostname
                or not ip_address(url.hostname).is_private
                or str(provider.client.base_url).rstrip("/") != approved or not provider.get_model()):
            raise RuntimeError("Approved on-premises provider unavailable")
        options = {key: value for key, value in payload.items() if key in OPTIONS | {"tools", "tool_choice"}}
        client = provider.client.with_options(max_retries=0)
        async with client.chat.completions.with_streaming_response.create(
                model=provider.get_model(), messages=payload["messages"], stream=False, extra_body=options) as response:
            body = bytearray()
            async for chunk in response.http_response.aiter_bytes():
                body.extend(chunk)
                if len(body) > 1048576:
                    raise ValueError("Model reply too large")
        return json.loads(body)

    async def handle(self, request):
        try:
            if request.method != "POST":
                raise TaskError("METHOD_NOT_ALLOWED", 405)
            try:
                source = ip_address(request.remote_addr)
            except ValueError:
                source = None
            if source is None or not any(source in network for network in self.sources):
                raise TaskError("NOT_AN_APPROVED_SAP_HOST", 403)
            if (request.content_type or "").split(";", 1)[0] != "application/json":
                raise TaskError("EXPECTED_JSON", 415)
            length_header = request.headers.get("content-length", "")
            if not length_header.isascii() or not length_header.isdecimal() or len(length_header) > 8:
                raise TaskError("CONTENT_LENGTH_REQUIRED", 411)
            length = int(length_header)
            if not length or length > MAX_BODY:
                raise TaskError("INVALID_REQUEST_SIZE", 413)
            raw = await request.get_data()
            if len(raw) != length:
                raise TaskError("INVALID_REQUEST_SIZE", 400)
            payload = json.loads(raw)
            if not isinstance(payload, dict):
                raise TaskError("INVALID_REQUEST", 400)
            kind, task, pair, step = (payload.get(key, "") for key in ("action", "task_id", "owner", "step_id"))
            if (not all(isinstance(value, str) for value in (kind, task, pair, step))
                    or not OWNER.fullmatch(pair) or not TASK_ID.fullmatch(task)):
                raise TaskError("INVALID_TASK_BINDING", 400)
            # The source is part of the task owner, so a different approved system cannot claim it.
            owner = f"{source}/{pair}"
            if kind == "cancel":
                return json_response({"state": self.runner.cancel(task, owner)})
            if kind == "recover":
                reply = self.runner.recover_result(task, owner)
                return json_response(self.runner.success(task, owner, reply),
                                     headers={"Cache-Control": "no-store"})
            if not STEP_ID.fullmatch(step):
                raise TaskError("INVALID_STEP_ID", 400)
            if kind == "submit":
                model_request = payload.get("request")
                rounds, calls = payload.get("rounds"), payload.get("calls")
                separate_queue = payload.get("separate_queue", False)
                if (type(rounds) is not int or not 0 <= rounds <= 1000
                        or type(calls) is not int or not 0 <= calls <= 100
                        or type(separate_queue) is not bool
                        or not valid_model_request(model_request)):
                    raise TaskError("INVALID_STEP_REQUEST", 400)
                reply = self.runner.submit(task, owner, step, model_request, rounds, calls,
                                           separate_queue=separate_queue)
            elif kind == "sync":
                reply = self.runner.poll(task, owner, step)
            elif kind == "resume":
                reply = self.runner.resume(task, owner, step)
            else:
                raise TaskError("INVALID_ACTION", 400)
            headers = {"Cache-Control": "no-store"}
            if reply is None:
                return json_response({"state": "RUNNING"}, status_code=202, headers=headers)
            # 整题超时不可重试。排队、推理超时均只允许 SAP 显式恢复原步骤。
            if reply.get("error", {}).get("code") == "TASK_TIMEOUT":
                return json_response(reply, status_code=422, headers=headers)
            if "error" in reply:
                return json_response(reply, status_code=504, headers=headers)
            return json_response(self.runner.success(task, owner, reply, step), headers=headers)
        except TaskError as exc:
            return json_response({"error": {"code": exc.code}}, status_code=exc.status)
        except (ValueError, RecursionError):
            return json_response({"error": {"code": "INVALID_REQUEST"}}, status_code=400)


def valid_model_request(request):
    if (not isinstance(request, dict) or request.get("model") != "sap-main"
            or request.get("stream", False) is not False
            or set(request) - (OPTIONS | {"model", "stream", "messages", "tools", "tool_choice"})):
        return False
    messages = request.get("messages")
    if not isinstance(messages, list) or not messages or any(
            not isinstance(message, dict) or message.get("role") not in {"system", "user", "assistant", "tool"}
            for message in messages):
        return False
    tools = request.get("tools", [])
    return isinstance(tools, list) and all(
        isinstance(tool, dict) and tool.get("type") == "function" and isinstance(tool.get("function"), dict)
        and isinstance(tool["function"].get("name"), str) for tool in tools
    )

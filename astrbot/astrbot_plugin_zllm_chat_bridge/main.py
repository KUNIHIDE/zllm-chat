import asyncio
import json
import re
from ipaddress import ip_address, ip_network

import httpx
from astrbot.api.star import Context, Star
from astrbot.api.web import json_response
from astrbot.core.platform.platform import Platform, PlatformStatus
from astrbot.core.platform.platform_metadata import PlatformMetadata
from astrbot.core.provider.sources.openai_source import ProviderOpenAIOfficial
from openai import APIStatusError, APITimeoutError


WEBHOOK_ID = "zllm-chat-model"
KNOWLEDGE_ID = "zllm-chat-knowledge"
MAX_REQUEST_BYTES = 8 * 1024 * 1024
MAX_RESPONSE_BYTES = 1024 * 1024
KNOWLEDGE_TOPICS = re.compile(
    r"MRP ?组|MRP ?类型|工厂 ?MRP ?参数|MRP ?工厂|维护工厂MRP参数|MIGO ?增强"
    r"|采购订单|销售订单|物料主数据|计划策略组|发票校验"
)
OPTIONS = {
    "temperature", "top_p", "max_tokens", "max_completion_tokens",
    "frequency_penalty", "presence_penalty", "stop", "seed",
    "response_format", "parallel_tool_calls", "reasoning_effort", "thinking",
}


def error(code: str, status: int):
    return json_response({"error": {"code": code}}, status_code=status)


def valid_messages(messages) -> bool:
    if not isinstance(messages, list) or not messages:
        return False
    for message in messages:
        if not isinstance(message, dict):
            return False
        if message.get("role") not in ("system", "user", "assistant", "tool"):
            return False
        if set(message) - {"role", "name", "content", "tool_calls", "tool_call_id", "reasoning_content"}:
            return False
        content = message.get("content")
        if content is None or isinstance(content, str):
            continue
        if message.get("role") != "user" or not isinstance(content, list) or not content:
            return False
        for part in content:
            if not isinstance(part, dict):
                return False
            if part.get("type") == "text" and isinstance(part.get("text"), str):
                continue
            image = part.get("image_url")
            if part.get("type") != "image_url" or not isinstance(image, dict):
                return False
            url = image.get("url")
            if not isinstance(url, str) or not url.startswith(("data:image/png;base64,", "data:image/jpeg;base64,")):
                return False
    return True


def valid_tools(payload: dict) -> bool:
    tools = payload.get("tools", [])
    return isinstance(tools, list) and all(
        isinstance(tool, dict) and tool.get("type") == "function" and isinstance(tool.get("function"), dict)
        for tool in tools
    )


class SapWebhook(Platform):
    def __init__(self, bridge, event_queue, webhook_id, callback):
        super().__init__({"id": webhook_id, "unified_webhook_mode": True, "webhook_uuid": webhook_id}, event_queue)
        self.bridge = bridge
        self.webhook_id = webhook_id
        self.callback = callback
        self.status = PlatformStatus.RUNNING

    def meta(self):
        return PlatformMetadata(name=self.webhook_id, id=self.webhook_id, description="SAP internal webhook",
                                support_streaming_message=False, support_proactive_message=False)

    async def run(self):
        pass

    async def webhook_callback(self, request):
        if request.method != "POST":
            return error("METHOD_NOT_ALLOWED", 405)
        # 使用 AstrBot 收到的来源地址，不从请求头取地址。
        try:
            source = ip_address(request.remote_addr)
        except ValueError:
            source = None
        if source is None or not any(source in network for network in self.bridge.allowed_networks):
            self.bridge.logger.warning("ZAI_SOURCE_DENIED endpoint=%s source=%s",
                                       self.webhook_id, source or "unknown")
            return error("NOT_AN_INTERNAL_CLIENT", 403)
        return await self.callback(request)


class ZllmChatBridge(Star):
    def __init__(self, context: Context, config):
        super().__init__(context)
        self.config = config
        self.slots = asyncio.Semaphore(8)
        self.knowledge_slots = asyncio.Semaphore(4)
        self.webhooks = []
        self.allowed_networks = []

    async def initialize(self):
        manager = self.context.platform_manager
        if any(p.config.get("webhook_uuid") in {WEBHOOK_ID, KNOWLEDGE_ID} for p in manager.platform_insts):
            raise RuntimeError("Duplicate ZLLM_CHAT webhook ID")
        self.allowed_networks.clear()
        entries = self.config.get("allowed_clients", [])
        if not isinstance(entries, list):
            self.logger.warning("ZAI allowed_clients must be a list")
            entries = []
        for position, entry in enumerate(entries, 1):
            try:
                if not isinstance(entry, str):
                    raise ValueError
                self.allowed_networks.append(ip_network(entry.strip()))
            except ValueError:
                self.logger.warning("ZAI ignored invalid allowed_clients entry %d", position)
        self.webhooks = [
            SapWebhook(self, manager.event_queue, WEBHOOK_ID, self.complete),
            SapWebhook(self, manager.event_queue, KNOWLEDGE_ID, self.knowledge),
        ]
        manager.platform_insts.extend(self.webhooks)

    async def terminate(self):
        platforms = self.context.platform_manager.platform_insts
        for webhook in self.webhooks:
            if webhook in platforms:
                platforms.remove(webhook)
        self.webhooks.clear()

    async def knowledge(self, request):
        if (request.content_type or "").split(";", 1)[0] != "application/json":
            return error("EXPECTED_JSON", 415)
        length = request.headers.get("content-length", "")
        if not length.isascii() or not length.isdecimal() or len(length) > 4:
            return error("CONTENT_LENGTH_REQUIRED", 411)
        if int(length) > 512:
            return error("REQUEST_TOO_LARGE", 413)
        raw = await request.get_data()
        if len(raw) > 512:
            return error("REQUEST_TOO_LARGE", 413)
        try:
            payload = json.loads(raw)
        except (ValueError, RecursionError):
            return error("INVALID_JSON", 400)
        if not isinstance(payload, dict) or len(payload) != 1:
            return error("INVALID_KNOWLEDGE_REQUEST", 400)
        field, value = next(iter(payload.items()))
        if not isinstance(value, str):
            return error("INVALID_KNOWLEDGE_REQUEST", 400)
        if field == "query" and (re.fullmatch(r"[A-X][A-Z0-9_]{1,19}", value) or KNOWLEDGE_TOPICS.fullmatch(value)):
            name = "FENGINFO_SEARCH"
        elif field == "url" and re.fullmatch(r"https://fenginfo[.]com/[1-9][0-9]{0,11}[.]html", value):
            name = "FENGINFO_READ"
        else:
            return error("INVALID_KNOWLEDGE_REQUEST", 400)

        tool = self.context.provider_manager.llm_tools.get_func(name)
        if (tool is None or not tool.active or not callable(tool.handler)
                or type(tool).__module__ != "data.plugins.astrbot_plugin_sap_knowledge.main"):
            return error("FENGINFO_UNAVAILABLE", 503)
        if self.knowledge_slots.locked():
            return error("FENGINFO_BUSY", 429)
        async with self.knowledge_slots:
            try:
                async with asyncio.timeout(40):
                    raw_result = await tool.handler(None, **payload)
                if not isinstance(raw_result, str) or len(raw_result.encode("utf-8")) > MAX_RESPONSE_BYTES:
                    return error("INVALID_FENGINFO_RESPONSE", 502)
                document = json.loads(raw_result)
                if not isinstance(document, dict) or document.get("status") not in {"OK", "PARTIAL", "NO_MATCH", "ERROR"}:
                    return error("INVALID_FENGINFO_RESPONSE", 502)
                return json_response(document, headers={"Cache-Control": "no-store"})
            except TimeoutError:
                return error("FENGINFO_TIMEOUT", 504)
            except Exception:
                return error("FENGINFO_ERROR", 502)

    async def complete(self, request):
        if request.content_type is None or request.content_type.split(";", 1)[0] != "application/json":
            return error("EXPECTED_JSON", 415)
        length = request.headers.get("content-length", "")
        if not length.isascii() or not length.isdecimal() or len(length) > 8:
            return error("CONTENT_LENGTH_REQUIRED", 411)
        if int(length) > MAX_REQUEST_BYTES:
            return error("REQUEST_TOO_LARGE", 413)
        raw = await request.get_data()
        if len(raw) > MAX_REQUEST_BYTES:
            return error("REQUEST_TOO_LARGE", 413)
        try:
            payload = json.loads(raw)
        except (ValueError, RecursionError):
            return error("INVALID_JSON", 400)
        if (not isinstance(payload, dict) or payload.get("model") != "sap-main"
                or payload.get("stream", False) is not False
                or not valid_messages(payload.get("messages")) or not valid_tools(payload)
                or set(payload) - (OPTIONS | {"model", "stream", "messages", "tools", "tool_choice"})):
            return error("INVALID_COMPLETION_REQUEST", 400)

        provider_id = self.config.get("provider_id", "").strip()
        approved = self.config.get("approved_base_url", "").strip().rstrip("/")
        provider = self.context.get_provider_by_id(provider_id) if provider_id else None
        if not isinstance(provider, ProviderOpenAIOfficial) or not approved:
            return error("SAP_MODEL_UNAVAILABLE", 503)
        if str(provider.client.base_url).rstrip("/") != approved or not provider.get_model():
            return error("SAP_MODEL_UNAVAILABLE", 503)
        if self.slots.locked():
            return error("BRIDGE_BUSY", 429)

        # 一次调用只推理。工具定义、回执及调用 ID 由 SAP 维护。
        options = {key: value for key, value in payload.items() if key in OPTIONS | {"tools", "tool_choice"}}
        async with self.slots:
            try:
                async with asyncio.timeout(85):
                    client = provider.client.with_options(max_retries=0, timeout=80)
                    async with client.chat.completions.with_streaming_response.create(
                        model=provider.get_model(), messages=payload["messages"], stream=False, extra_body=options
                    ) as reply:
                        body = bytearray()
                        async for chunk in reply.http_response.aiter_bytes():
                            if len(body) + len(chunk) > MAX_RESPONSE_BYTES:
                                return error("MODEL_RESPONSE_TOO_LARGE", 502)
                            body.extend(chunk)
                    data = json.loads(body)
                choices = data.get("choices") if isinstance(data, dict) else None
                if (not isinstance(choices, list) or len(choices) != 1
                        or not isinstance(choices[0], dict) or not isinstance(choices[0].get("message"), dict)
                        or choices[0]["message"].get("role") != "assistant"):
                    return error("INVALID_MODEL_RESPONSE", 502)
                return json_response(data, headers={"Cache-Control": "no-store"})
            except (TimeoutError, APITimeoutError):
                return error("MODEL_TIMEOUT", 504)
            except APIStatusError as exc:
                if exc.status_code == 429:
                    return error("MODEL_BUSY", 429)
                if exc.status_code in {400, 422}:
                    return error("MODEL_REJECTED_REQUEST", 422)
                return error("MODEL_UPSTREAM_ERROR", 502)
            except (ValueError, RecursionError, httpx.HTTPError):
                return error("MODEL_UPSTREAM_ERROR", 502)
            except Exception:
                return error("MODEL_UPSTREAM_ERROR", 502)

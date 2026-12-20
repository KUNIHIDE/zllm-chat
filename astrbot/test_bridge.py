import asyncio
import json
import unittest
from types import SimpleNamespace

import httpx
from astrbot.core.star.context import Context
from astrbot.dashboard.api.platform import router
from astrbot.dashboard.services.platform_service import PlatformService
from fastapi import FastAPI
from openai import AsyncOpenAI

from astrbot_plugin_zllm_chat_bridge.main import (
    KNOWLEDGE_ID, MAX_REQUEST_BYTES, WEBHOOK_ID, ProviderOpenAIOfficial, ZllmChatBridge,
)


PATH = f"/api/v1/webhooks/platforms/{WEBHOOK_ID}"
KNOWLEDGE_PATH = f"/api/v1/webhooks/platforms/{KNOWLEDGE_ID}"
BASE_URL = "https://model.example/v1"
TOOL = {"type": "function", "function": {"name": "READ_DDIC", "parameters": {"type": "object"}}}
CALL = {"id": "call_sample_7", "type": "function", "function": {"name": "READ_DDIC", "arguments": '{"name":"T000"}'}}


class BridgeTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.sent = []
        self.knowledge_calls = []
        self.knowledge_tools = {}
        self.upstream_status = 200
        self.provider = object.__new__(ProviderOpenAIOfficial)
        self.provider.set_model("astrbot-selected-model")
        self.provider.client = AsyncOpenAI(
            api_key="test-upstream", base_url=BASE_URL,
            http_client=httpx.AsyncClient(transport=httpx.MockTransport(self.model)),
        )
        self.addAsyncCleanup(self.provider.client.close)
        self.context = object.__new__(Context)
        self.context.platform_manager = SimpleNamespace(platform_insts=[], event_queue=asyncio.Queue())
        self.context.provider_manager = SimpleNamespace(
            inst_map={"sap-provider": self.provider},
            llm_tools=SimpleNamespace(get_func=self.knowledge_tools.get),
        )
        self.config = {"provider_id": "sap-provider", "approved_base_url": BASE_URL,
                       "allowed_clients": ["192.168.5.188"]}
        self.bridge = ZllmChatBridge(self.context, self.config)
        await self.bridge.initialize()

        app = FastAPI()
        app.include_router(router, prefix="/api/v1")
        app.state.services = SimpleNamespace(platforms=PlatformService(self.context))
        self.app = app
        self.http = httpx.AsyncClient(transport=httpx.ASGITransport(app=app, client=("192.168.5.188", 43123)),
                                      base_url="http://astrbot.test")
        self.addAsyncCleanup(self.http.aclose)

    def model(self, req):
        assert req.url.path == "/v1/chat/completions"
        payload = json.loads(req.content)
        self.sent.append(payload)
        if self.upstream_status != 200:
            return httpx.Response(self.upstream_status, json={"error": {"message": "internal diagnostics"}})
        if not self.config.get("test_model_reply", True):
            return httpx.Response(200, json={"error": "upstream returned no choice"})
        if payload.get("tools") and payload["messages"][-1]["role"] == "user":
            message = {"role": "assistant", "content": None, "tool_calls": [CALL]}
            reason = "tool_calls"
        else:
            message = {"role": "assistant", "content": "已读取 SAP 返回的证据。"}
            reason = "stop"
        return httpx.Response(200, json={"model": payload["model"], "choices": [{"message": message, "finish_reason": reason}],
                                         "usage": {"prompt_tokens": 14, "completion_tokens": 7, "total_tokens": 21}})

    async def post(self, **updates):
        payload = {"model": "sap-main", "messages": [{"role": "user", "content": "查一个字典对象"}]}
        payload.update(updates)
        return await self.http.post(PATH, json=payload)

    async def test_sap_tool_round_trip_keeps_ids_and_usage(self):
        first = await self.post(tools=[TOOL], tool_choice="auto")
        self.assertEqual(first.status_code, 200)
        call_message = first.json()["choices"][0]["message"]
        self.assertEqual(call_message["tool_calls"], [CALL])
        self.assertEqual(len(self.sent), 1)
        tool_result = {"role": "tool", "name": "READ_DDIC", "tool_call_id": CALL["id"], "content": '{"status":"OK"}'}
        messages = [{"role": "system", "content": "基于 SAP 回执回答"},
                    {"role": "user", "content": "查一个字典对象"}, call_message, tool_result]
        final = await self.post(messages=messages, tools=[TOOL])
        self.assertEqual(final.status_code, 200)
        self.assertEqual(self.sent[-1]["messages"], messages)
        self.assertEqual(self.sent[-1]["model"], "astrbot-selected-model")
        self.assertEqual(final.json()["usage"]["total_tokens"], 21)
        self.assertEqual(final.json()["choices"][0]["finish_reason"], "stop")

    async def test_text_and_image(self):
        reply = await self.post()
        self.assertEqual(reply.status_code, 200)
        self.assertNotIn("tools", self.sent[-1])
        parts = [{"type": "text", "text": "识别图片"}, {"type": "image_url", "image_url": {"url": "data:image/png;base64,YQ=="}}]
        reply = await self.post(messages=[{"role": "user", "content": parts}], max_tokens=2400)
        self.assertEqual(reply.status_code, 200)
        self.assertEqual(self.sent[-1]["messages"][0]["content"], parts)
        self.assertEqual(self.sent[-1]["max_tokens"], 2400)

    async def test_post_only_and_internal_network_scope(self):
        self.assertEqual((await self.http.get(PATH)).status_code, 405)
        async with httpx.AsyncClient(transport=httpx.ASGITransport(app=self.app, client=("192.168.5.108", 8080)),
                                     base_url="http://astrbot.test") as other:
            with self.assertLogs(self.bridge.logger, level="WARNING") as logs:
                result = await other.post(PATH, json={}, headers={"X-Forwarded-For": "192.168.5.188"})
        self.assertEqual(result.status_code, 403)
        self.assertIn("ZAI_SOURCE_DENIED endpoint=zllm-chat-model source=192.168.5.108", logs.output[0])
        self.assertEqual(self.sent, [])

    async def test_cidr_and_exact_entries_on_both_webhooks(self):
        self.config["allowed_clients"] = ["192.168.5.0/24", "127.0.0.1", "192.168.6.108/24", "*"]
        await self.bridge.terminate()
        with self.assertLogs(self.bridge.logger, level="WARNING") as logs:
            await self.bridge.initialize()
        self.assertEqual(len(logs.output), 2)

        for source, allowed in (("192.168.5.1", True), ("192.168.5.254", True),
                                ("127.0.0.1", True), ("192.168.6.108", False), ("192.168.4.254", False)):
            async with httpx.AsyncClient(
                transport=httpx.ASGITransport(app=self.app, client=(source, 8080)),
                base_url="http://astrbot.test",
            ) as peer:
                for path in (PATH, KNOWLEDGE_PATH):
                    reply = await peer.post(path, json={}, headers={"X-Forwarded-For": "192.168.5.188"})
                    self.assertEqual(reply.status_code, 400 if allowed else 403, (source, path))
        self.assertEqual(self.sent, [])

    async def test_rejects_model_override_external_image_and_hosted_tools(self):
        self.assertEqual((await self.post(model="override")).status_code, 400)
        self.assertEqual((await self.post(stream=True)).status_code, 400)
        self.assertEqual((await self.post(tools=[{"type": "web_search"}])).status_code, 400)
        self.assertEqual((await self.post(messages=[{"role": [], "content": "x"}])).status_code, 400)
        parts = [{"type": "image_url", "image_url": {"url": "https://files.example/test.png"}}]
        self.assertEqual((await self.post(messages=[{"role": "user", "content": parts}])).status_code, 400)
        self.assertEqual(self.sent, [])

    async def test_provider_unavailable_or_endpoint_changed(self):
        self.config["approved_base_url"] = "https://different.example/v1"
        self.assertEqual((await self.post()).status_code, 503)
        self.config["provider_id"] = "missing"
        self.assertEqual((await self.post()).status_code, 503)
        self.assertEqual(self.sent, [])

    async def test_invalid_upstream_response_and_status_mapping(self):
        self.config["test_model_reply"] = False
        self.assertEqual((await self.post()).status_code, 502)
        for model_status, bridge_status in ((401, 502), (422, 422), (429, 429), (503, 502)):
            self.upstream_status = model_status
            reply = await self.post()
            self.assertEqual(reply.status_code, bridge_status)
            self.assertNotIn("internal diagnostics", reply.text)
        self.assertEqual(len(self.sent), 5)

    async def test_size_gate_and_unload(self):
        reply = await self.http.post(PATH, content=b"{}", headers={"Content-Type": "application/json",
                                                                   "Content-Length": str(MAX_REQUEST_BYTES + 1)})
        self.assertEqual(reply.status_code, 413)
        await self.bridge.terminate()
        self.assertEqual(self.context.platform_manager.platform_insts, [])
        self.assertEqual(self.sent, [])

    def add_knowledge_tool(self, name, status):
        tool_type = type("FengInfoTool", (SimpleNamespace,), {
            "__module__": "data.plugins.astrbot_plugin_sap_knowledge.main",
        })

        async def handler(event, **kwargs):
            self.assertIsNone(event)
            self.knowledge_calls.append((name, kwargs))
            return json.dumps({"status": status})

        tool = tool_type(active=True, handler=handler)
        self.knowledge_tools[name] = tool
        return tool

    async def test_knowledge_dispatches_to_fenginfo_without_model(self):
        self.add_knowledge_tool("FENGINFO_SEARCH", "OK")
        self.add_knowledge_tool("FENGINFO_READ", "PARTIAL")
        article = "https://fenginfo.com/4214.html"
        search = await self.http.post(KNOWLEDGE_PATH, json={"query": "OPPR"})
        read = await self.http.post(KNOWLEDGE_PATH, json={"url": article})
        self.assertEqual([search.status_code, read.status_code], [200, 200])
        self.assertEqual([search.json()["status"], read.json()["status"]], ["OK", "PARTIAL"])
        self.assertEqual(self.knowledge_calls, [
            ("FENGINFO_SEARCH", {"query": "OPPR"}), ("FENGINFO_READ", {"url": article}),
        ])
        self.assertEqual(self.sent, [])

    async def test_knowledge_rejects_unapproved_arguments_and_tool_ownership(self):
        tool = self.add_knowledge_tool("FENGINFO_SEARCH", "OK")
        for payload in (
            {"query": "这个客户的销售订单没有发货"},
            {"query": "ZMM020"},
            {"url": "https://fenginfo.com/4214.html/2"},
            {"url": "https://fenginfo.com.example/4214.html"},
            {"query": "OPPR", "user": "operator"},
        ):
            reply = await self.http.post(KNOWLEDGE_PATH, json=payload)
            self.assertEqual(reply.status_code, 400)
        tool.active = False
        self.assertEqual((await self.http.post(KNOWLEDGE_PATH, json={"query": "OPPR"})).status_code, 503)
        self.knowledge_tools["FENGINFO_SEARCH"] = SimpleNamespace(active=True, handler=tool.handler)
        self.assertEqual((await self.http.post(KNOWLEDGE_PATH, json={"query": "OPPR"})).status_code, 503)
        self.assertEqual(self.knowledge_calls, [])
        self.assertEqual(self.sent, [])

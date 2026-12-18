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

from astrbot_plugin_zllm_chat_bridge.main import MAX_REQUEST_BYTES, WEBHOOK_ID, ProviderOpenAIOfficial, ZllmChatBridge


PATH = f"/api/v1/webhooks/platforms/{WEBHOOK_ID}"
BASE_URL = "https://model.example/v1"
TOOL = {"type": "function", "function": {"name": "READ_DDIC", "parameters": {"type": "object"}}}
CALL = {"id": "call_sample_7", "type": "function", "function": {"name": "READ_DDIC", "arguments": '{"name":"T000"}'}}


class BridgeTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.sent = []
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
        self.context.provider_manager = SimpleNamespace(inst_map={"sap-provider": self.provider})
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
            result = await other.post(PATH, json={}, headers={"X-Forwarded-For": "192.168.5.188"})
        self.assertEqual(result.status_code, 403)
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

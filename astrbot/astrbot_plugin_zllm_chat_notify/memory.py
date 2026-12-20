import asyncio
import json
import re

import httpx
from astrbot.api.web import json_response

from .ingress import SapNotifyIngress


ROUTE = "zllm-chat-memory"
PERSONA = "zai-preferences"
PREFIX = "ZAI 个人答复偏好："
ACCOUNT = re.compile(r"[A-Z0-9]{3}/[0-9]{3}/[A-Z0-9_.@-]{1,12}")
MAX_ITEMS = 10


class PreferenceMemory:
    def __init__(self, token):
        self.mutation_lock = asyncio.Lock()
        self.http = httpx.AsyncClient(
            base_url="http://127.0.0.1:7801/page/external/",
            headers={"Authorization": f"Bearer {token}"},
            trust_env=False,
            timeout=4.0,
        )

    async def query(self, operation, account, value):
        scope = f"livingmemory:user:zai:{account}"
        identity = {"scope": scope, "persona_id": PERSONA}
        async with asyncio.timeout(7):
            if operation == "save":
                content = PREFIX + value
                async with self.mutation_lock:
                    matching = await self.recall(identity, content, 20)
                    existing = next((item for item in matching if item["content"] == content), None)
                    if existing is not None:
                        return {"status": "SAVED", "id": int(existing["memory_id"])}
                    reply = await self.http.post("memories", json={**identity, "content": content})
                    reply.raise_for_status()
                    return {"status": "SAVED", "id": int(reply.json()["memory_id"])}
            if operation == "archive":
                async with self.mutation_lock:
                    reply = await self.http.get(f"memories/{value}")
                    if reply.status_code in {403, 404}:
                        return {"status": "NOT_FOUND"}
                    reply.raise_for_status()
                    memory = reply.json()["memory"]
                    if not (self.belongs_to(memory, scope) and memory["status"] == "active"):
                        return {"status": "NOT_FOUND"}
                    reply = await self.http.post(f"memories/{value}/archive", json={})
                    reply.raise_for_status()
                    return {"status": "ARCHIVED" if reply.json()["archived"] else "NOT_FOUND"}
            items = await self.recall(identity, PREFIX, MAX_ITEMS)
            return {"status": "OK", "items": [
                {"id": int(item["memory_id"]), "text": item["content"][len(PREFIX):][:200]}
                for item in items
            ]}

    async def recall(self, identity, query, limit):
        reply = await self.http.post("recall", json={**identity, "query": query, "k": limit})
        reply.raise_for_status()
        return [item for item in reply.json()["items"][:limit] if self.belongs_to(item, identity["scope"])]

    @staticmethod
    def belongs_to(item, scope):
        return (item.get("session_id") == scope and item.get("persona_id") == PERSONA
                and isinstance(item.get("content"), str) and item["content"].startswith(PREFIX))


class SapMemoryIngress(SapNotifyIngress):
    def __init__(self, queue, memory, settings):
        super().__init__(queue, None, settings, route=ROUTE)
        self.memory = memory

    async def webhook_callback(self, request):
        if not self.authorized(request):
            return json_response({"status": "DENIED"}, status_code=403)
        size = request.headers.get("content-length", "")
        if (not size.isascii() or not size.isdecimal() or len(size) > 4 or int(size) > 1600
                or (request.content_type or "").split(";", 1)[0] != "application/json"):
            return json_response({"status": "INVALID_INPUT"}, status_code=400)
        try:
            raw = await request.get_data()
            if len(raw) > 1600:
                raise ValueError
            data = json.loads(raw)
            if (not isinstance(data, dict) or set(data) != {"account", "operation", "value"}
                    or any(not isinstance(item, str) for item in data.values())):
                raise ValueError
            account, operation, value = (data[field] for field in ("account", "operation", "value"))
            if not ACCOUNT.fullmatch(account) or account.rsplit("/", 1)[0] not in self.tenants:
                return json_response({"status": "DENIED"}, status_code=403)
            valid = ((operation == "list" and value == "")
                     or (operation == "save" and 0 < len(value) <= 200 and value.isprintable() and value.strip() == value)
                     or (operation == "archive" and re.fullmatch(r"[1-9][0-9]{0,9}", value)))
            if not valid:
                raise ValueError
        except (ValueError, RecursionError):
            return json_response({"status": "INVALID_INPUT"}, status_code=400)
        try:
            result = await self.memory.query(operation, account, value)
        except (httpx.HTTPError, TimeoutError, ValueError, TypeError, KeyError):
            return json_response({"status": "UNAVAILABLE"}, status_code=503)
        return json_response(result, headers={"Cache-Control": "no-store"})

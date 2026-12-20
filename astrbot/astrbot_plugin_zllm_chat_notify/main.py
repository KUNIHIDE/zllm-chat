import asyncio
import json
from contextlib import suppress
from pathlib import Path
from tempfile import TemporaryDirectory

from astrbot.api.event import AstrMessageEvent, MessageChain, filter
from astrbot.api.message_components import File
from astrbot.api.star import Context, Star, StarTools

from .ingress import ROUTE, SapNotifyIngress
from .memory import ROUTE as MEMORY_ROUTE, PreferenceMemory, SapMemoryIngress
from .store import Store


class ZllmChatNotify(Star):
    def __init__(self, context: Context):
        super().__init__(context)
        self.store = None
        self.worker = None
        self.ingress = None
        self.memory_ingress = None

    async def initialize(self):
        directory = StarTools.get_data_dir()
        self.store = Store(directory)
        self.store.recover()
        config = directory / "ingress.json"
        if config.is_file():
            manager = self.context.platform_manager
            if any(platform.config.get("webhook_uuid") == ROUTE for platform in manager.platform_insts):
                raise RuntimeError("Duplicate SAP notification ingress")
            settings = json.loads(config.read_text(encoding="utf-8"))
            self.ingress = SapNotifyIngress(manager.event_queue, self.store, settings)
            manager.platform_insts.append(self.ingress)
            secret = directory / "livingmemory.key"
            if secret.is_file() and not any(p.config.get("webhook_uuid") == MEMORY_ROUTE for p in manager.platform_insts):
                token = secret.read_text(encoding="ascii").strip()
                if token:
                    self.memory_ingress = SapMemoryIngress(manager.event_queue, PreferenceMemory(token), settings)
                    manager.platform_insts.append(self.memory_ingress)
        self.worker = asyncio.create_task(self.dispatch())

    async def terminate(self):
        if self.memory_ingress is not None:
            platforms = self.context.platform_manager.platform_insts
            if self.memory_ingress in platforms:
                platforms.remove(self.memory_ingress)
            await self.memory_ingress.memory.http.aclose()
            self.memory_ingress = None
        if self.ingress is not None:
            platforms = self.context.platform_manager.platform_insts
            if self.ingress in platforms:
                platforms.remove(self.ingress)
            self.ingress = None
        if self.worker:
            self.worker.cancel()
            with suppress(asyncio.CancelledError):
                await self.worker

    @filter.command("zai_bind")
    async def bind_weixin(self, event: AstrMessageEvent, code: str):
        """Claim a short-lived ZAI pairing code from an actual personal WeChat DM."""
        event.stop_event()
        if event.get_platform_name() != "weixin_oc" or not event.is_private_chat():
            yield event.plain_result("请在个人微信中私聊机器人后绑定。")
            return
        proof = self.store.claim(code.strip().lower(), event.unified_msg_origin)
        if proof:
            yield event.plain_result(f"已识别当前微信私聊。请在原 ZAI 验证会话确认校验码 {proof}。")
        else:
            yield event.plain_result("配对码无效、已使用、已过期，或当前微信已与其他开发账号绑定。")

    async def dispatch(self):
        while True:
            try:
                row = self.store.take()
                if row is not None:
                    status = "UNKNOWN"
                    try:
                        async with asyncio.timeout(45):
                            accepted = await self.send_delivery(row)
                        status = "ACCEPTED" if accepted else "UNAVAILABLE"
                    except asyncio.CancelledError:
                        raise
                    except Exception:
                        self.logger.warning("ZAI notification %s has no confirmed delivery", row["event_id"])
                    finally:
                        self.store.finish(row, status)
            except asyncio.CancelledError:
                raise
            except Exception:
                self.logger.warning("ZAI notification queue temporarily unavailable")
            await asyncio.sleep(2)

    async def send_delivery(self, row):
        chain = MessageChain().message(row["message"])
        if row["archive"] is None:
            return await self.context.send_message(row["target"], chain)
        with TemporaryDirectory(prefix="zai-notify-") as temporary:
            name = f"ZAI-{row['request_id']}.zip"
            path = Path(temporary) / name
            path.write_bytes(row["archive"])
            chain.chain.append(File(name=name, file=str(path)))
            return await self.context.send_message(row["target"], chain)

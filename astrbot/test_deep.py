import asyncio
import tempfile
import unittest
from pathlib import Path

from astrbot_plugin_zllm_chat_deep.runner import Runner, TaskError


def answer(text="done"):
    return {"choices": [{"message": {"role": "assistant", "content": text}, "finish_reason": "stop"}]}


def request(*messages):
    return {"model": "sap-main", "messages": [{"role": "user", "content": "look up"}] + list(messages)}


def receipt(content):
    return {"role": "tool", "name": "READ_SOURCE", "tool_call_id": "test", "content": content}


class DeepRunnerTests(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addAsyncCleanup(self.directory_cleanup)
        self.path = Path(self.directory.name)
        self.responses = []
        self.invocations = []
        self.runner = Runner(self.path, self.complete)

    async def directory_cleanup(self):
        await self.runner.close()
        self.directory.cleanup()

    async def complete(self, payload):
        self.invocations.append(payload)
        return self.responses.pop(0) if self.responses else answer()

    def tool_reply(self):
        self.responses.append({"choices": [{"message": {"role": "assistant", "content": None,
                            "tool_calls": [{"id": "tool-1", "type": "function",
                                            "function": {"name": "READ_SOURCE", "arguments": "{}"}}]}}]})

    def submit(self, step, payload, rounds=0, calls=0):
        payload["tools"] = [{"type": "function", "function": {"name": "READ_SOURCE"}}]
        return self.runner.submit("task", "ED1/800/DEV", step, payload, rounds, calls)

    async def collect(self, step):
        for _ in range(30):
            response = self.runner.poll("task", "ED1/800/DEV", step)
            if response is not None:
                return response
            await asyncio.sleep(0.003)
        self.fail("Model step did not complete")

    async def test_same_task_can_continue_at_40_with_new_evidence(self):
        self.tool_reply()
        self.submit("38", request(receipt("caller")), 38, 95)
        await self.collect("38")
        self.tool_reply()
        self.submit("40", request(receipt("caller"), receipt("method")), 40, 99)
        calls = (await self.collect("40"))["choices"][0]["message"]["tool_calls"]
        self.assertEqual(calls[0]["id"], "dep_40_1")
        self.assertEqual(self.runner.get_step("task", "38")["request"], "")
        self.submit("41", request(receipt("header"), receipt("item")), 41, 100)
        await self.collect("41")
        self.assertNotIn("tools", self.invocations[-1])
        self.assertEqual(self.runner.get_task("task", "ED1/800/DEV")["state"], "PARTIAL")
        with self.assertRaises(TaskError):
            self.submit("40", request(receipt("caller"), receipt("method")), 40, 99)

    async def test_resume_same_step_and_owner(self):
        self.tool_reply()
        payload = request(receipt("known evidence"))
        self.submit("same", payload, 16, 37)
        expected = await self.collect("same")
        await self.runner.close()
        self.runner = Runner(self.path, self.complete)
        with self.assertRaises(TaskError):
            self.runner.resume("task", "ED1/800/OTHER", "same")
        self.assertEqual(self.runner.resume("task", "ED1/800/DEV", "same"), expected)
        self.assertEqual(self.submit("same", payload, 16, 37), expected)
        with self.assertRaises(TaskError):
            self.submit("same", request(receipt("changed payload")), 16, 37)
        self.assertEqual(len(self.invocations), 1)

    async def test_empty_rounds_force_summary(self):
        for index in range(4):
            if index < 3:
                self.tool_reply()
            self.submit(str(index), request(receipt('{"status":"NOT_EXECUTED","reason":"REPEAT_LIMIT"}')), index)
            await self.collect(str(index))
        self.assertNotIn("tools", self.invocations[-1])
        self.assertEqual(self.runner.get_task("task", "ED1/800/DEV")["state"], "PARTIAL")

    async def test_model_timeout_and_retry(self):
        async def stall(_):
            await asyncio.sleep(60)

        self.runner.complete = stall
        self.runner.step_timeout = .01
        self.submit("timeout", request())
        self.assertEqual((await self.collect("timeout"))["error"]["code"], "MODEL_TIMEOUT")
        self.runner.complete = self.complete
        self.assertIsNone(self.runner.resume("task", "ED1/800/DEV", "timeout"))
        self.assertEqual(await self.collect("timeout"), answer())

    async def test_task_deadline_applies_even_with_new_evidence(self):
        now = [1.0]
        self.runner.clock = lambda: now[0]
        self.tool_reply()
        self.submit("started", request(receipt("first proof")), 3, 5)
        await self.collect("started")
        now[0] += self.runner.task_timeout + 1
        self.submit("late", request(receipt("new proof")), 4, 6)
        self.assertEqual((await self.collect("late"))["error"]["code"], "TASK_TIMEOUT")
        self.assertEqual(len(self.invocations), 1)

    async def test_restart_after_sap_receipt_reuses_recorded_step(self):
        started = asyncio.Event()

        async def wait_for_model(payload):
            self.invocations.append(payload)
            started.set()
            await asyncio.sleep(60)

        self.runner.complete = wait_for_model
        payload = request(receipt("SAP proof before interruption"))
        self.assertIsNone(self.submit("next", payload, 40, 60))
        await asyncio.wait_for(started.wait(), 1)
        await self.runner.close()
        self.runner = Runner(self.path, self.complete)
        self.assertIsNone(self.runner.resume("task", "ED1/800/DEV", "next"))
        self.assertEqual(await self.collect("next"), answer())
        self.assertEqual(len(self.invocations), 2)
        self.assertEqual(self.invocations[1]["messages"][-1]["content"], "SAP proof before interruption")
        self.assertEqual(self.runner.get_task("task", "ED1/800/DEV")["calls"], 60)

    async def test_completed_answer_retrieval_does_not_restart_task(self):
        self.submit("finish", request(receipt("proof")), 4, 6)
        await self.collect("finish")
        await self.runner.close()
        self.runner = Runner(self.path, self.complete)
        self.assertEqual(self.runner.recover_result("task", "ED1/800/DEV"), answer())
        with self.assertRaises(TaskError):
            self.runner.recover_result("task", "ED1/800/OTHER")
        self.assertEqual(len(self.invocations), 1)

    async def test_cancel_discards_late_result(self):
        started = asyncio.Event()

        async def late(_):
            started.set()
            try:
                await asyncio.sleep(60)
            except asyncio.CancelledError:
                return answer("late")

        self.runner.complete = late
        self.submit("cancel", request())
        await asyncio.wait_for(started.wait(), 1)
        self.assertEqual(self.runner.cancel("task", "ED1/800/DEV"), "CANCELED")
        await asyncio.sleep(.005)
        with self.assertRaises(TaskError):
            self.runner.poll("task", "ED1/800/DEV", "cancel")
        self.assertIsNone(self.runner.get_step("task", "cancel")["reply"])

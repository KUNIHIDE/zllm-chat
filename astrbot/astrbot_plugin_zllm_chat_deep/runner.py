"""Durable model steps for SAP-owned tool execution."""

import asyncio
import hashlib
import json
import sqlite3
import time
from pathlib import Path


DEFAULT_TASK_TIMEOUT = 1800
RETRYABLE_ERRORS = {"MODEL_TIMEOUT", "MODEL_UNAVAILABLE"}


def encode(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":"), sort_keys=True, allow_nan=False)


def fingerprint(value):
    return hashlib.sha256(encode(value).encode()).hexdigest()


def evidence(messages):
    # Ignore receipt IDs and transient dates when deciding if the investigation advanced.
    result = []
    for message in messages:
        if message["role"] != "tool" or not message.get("content"):
            continue
        content = message["content"]
        try:
            value = json.loads(content)
        except ValueError:
            value = content
        if isinstance(value, dict):
            if message.get("name") == "RESTORE_RECEIPT":
                # 同一页从正文切回定位信息时没有新证据。偏移微调也不延长空转预算。
                offset = value.get("offset", 0)
                if (value.get("status") == "OK" and isinstance(value.get("call_id"), str)
                        and type(offset) is int and offset >= 0):
                    result.append(fingerprint(["RESTORE_RECEIPT", value["call_id"], offset // 32000]))
                continue
            if value.get("status") in {"NOT_EXECUTED", "EXECUTION_ERROR", "AUDIT_UNAVAILABLE", "NOT_PROCESSED"}:
                continue
            value = {key: item for key, item in value.items()
                     if key not in {"observed_at", "queried_at", "executed_at", "elapsed_ms", "timestamp", "tool_call_id"}}
        result.append(fingerprint([message.get("name"), value]))
    return result


class TaskError(Exception):
    def __init__(self, code, status):
        self.code = code
        self.status = status


class Runner:
    def __init__(self, directory: Path, complete, *, clock=time.time,
                 step_timeout=85, task_timeout=DEFAULT_TASK_TIMEOUT, workers=4):
        directory.mkdir(parents=True, exist_ok=True)
        self.db = sqlite3.connect(directory / "steps.sqlite3")
        self.db.row_factory = sqlite3.Row
        self.db.execute("PRAGMA journal_mode=WAL")
        self.db.execute("PRAGMA foreign_keys=ON")
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS task (
                id TEXT PRIMARY KEY, owner TEXT NOT NULL, created REAL NOT NULL, updated REAL NOT NULL,
                state TEXT NOT NULL, current TEXT, rounds INTEGER NOT NULL DEFAULT 0,
                calls INTEGER NOT NULL DEFAULT 0, evidence TEXT NOT NULL DEFAULT '[]',
                idle INTEGER NOT NULL DEFAULT 0
            );
            CREATE TABLE IF NOT EXISTS step (
                task_id TEXT NOT NULL REFERENCES task(id) ON DELETE CASCADE, id TEXT NOT NULL,
                fingerprint TEXT NOT NULL, request TEXT NOT NULL, reply TEXT, reason TEXT, final INTEGER DEFAULT 0,
                PRIMARY KEY (task_id, id)
            );
        """)
        self.complete = complete
        self.clock = clock
        self.step_timeout = step_timeout
        self.task_timeout = task_timeout
        self.slots = asyncio.Semaphore(workers)
        self.running = {}
        self.closed = False

    def get_task(self, task_id, owner):
        task = self.db.execute("SELECT * FROM task WHERE id=? AND owner=?", (task_id, owner)).fetchone()
        if task is None:
            raise TaskError("TASK_NOT_FOUND", 404)
        return task

    def get_step(self, task_id, step_id):
        return self.db.execute("SELECT * FROM step WHERE task_id=? AND id=?", (task_id, step_id)).fetchone()

    def submit(self, task_id, owner, step_id, request, rounds, calls):
        now = self.clock()
        digest = fingerprint(request)
        with self.db:
            self.db.execute("DELETE FROM task WHERE updated<?", (now - 86400,))
            self.db.execute("""INSERT OR IGNORE INTO task(id,owner,created,updated,state)
                               VALUES(?,?,?,?,'READY')""", (task_id, owner, now, now))
            task = self.get_task(task_id, owner)
            previous = self.get_step(task_id, step_id)
            if previous is not None:
                if previous["fingerprint"] != digest:
                    raise TaskError("STEP_CONFLICT", 409)
                if task["state"] in {"COMPLETED", "PARTIAL", "CANCELED"} and task["current"] != step_id:
                    raise TaskError("TASK_CLOSED", 409)
            else:
                if task["state"] in {"CANCELED", "COMPLETED", "PARTIAL"}:
                    raise TaskError("TASK_CLOSED", 409)
                if task["state"] == "RUNNING":
                    raise TaskError("STEP_IN_PROGRESS", 409)
                if rounds < task["rounds"] or calls < task["calls"]:
                    raise TaskError("STALE_COUNTER", 409)
                known = set(json.loads(task["evidence"]))
                recent = set(evidence(request["messages"]))
                idle = 0 if not task["current"] or recent - known else task["idle"] + 1
                finalize = idle >= 3 or rounds > 0 and calls >= 100 or request.get("tool_choice") == "none"
                reason = ("NO_NEW_EVIDENCE" if idle >= 3 else "SAP_CALL_LIMIT"
                          if calls >= 100 and rounds > 0 else "FINALIZE")
                payload = request
                if finalize:
                    payload = {key: value for key, value in request.items()
                               if key not in {"tools", "tool_choice", "parallel_tool_calls"}}
                    payload["messages"] = [*request["messages"], {"role": "user", "content":
                        "请结束查证，只根据已有工具回执作答。列出已核实的结论、证据位置、未覆盖范围和未完成项。"}]
                self.db.execute("""INSERT INTO step(task_id,id,fingerprint,request,reason,final)
                                   VALUES(?,?,?,?,?,?)""",
                                (task_id, step_id, digest, encode(payload), reason if finalize else None, finalize))
                # Dedup only needs old replies and fingerprints. Retain one full request per task.
                self.db.execute("UPDATE step SET request='' WHERE task_id=? AND id<>? AND request<>''",
                                (task_id, step_id))
                self.db.execute("""UPDATE task SET state='RUNNING',current=?,updated=?,rounds=?,
                                   calls=?,evidence=?,idle=? WHERE id=?""",
                                (step_id, now, rounds, calls, encode(sorted(known | recent)), idle, task_id))
        return self.poll(task_id, owner, step_id)

    def poll(self, task_id, owner, step_id):
        task = self.get_task(task_id, owner)
        step = self.get_step(task_id, step_id)
        if step is None:
            raise TaskError("STEP_NOT_FOUND", 404)
        if task["state"] == "CANCELED":
            raise TaskError("TASK_CANCELED", 410)
        if step["reply"] is not None:
            # 单步失败后再接回时，原任务可能已经到期。保留已完成的有效回执。
            if step["reason"] in RETRYABLE_ERRORS and self.clock() >= task["created"] + self.task_timeout:
                return self.interrupted("TASK_TIMEOUT")
            return json.loads(step["reply"])
        if task["current"] != step_id:
            raise TaskError("STALE_STEP", 409)
        key = (task_id, step_id)
        if key not in self.running and not self.closed:
            job = asyncio.create_task(self.run(task, step))
            self.running[key] = job
            job.add_done_callback(lambda _: self.running.pop(key, None))
        return None

    def resume(self, task_id, owner, step_id):
        task = self.get_task(task_id, owner)
        step = self.get_step(task_id, step_id)
        # A stale resume request may read its receipt, but cannot reopen a closed task.
        if step is not None and task["current"] == step_id and task["state"] == "PARTIAL":
            if step["reason"] in RETRYABLE_ERRORS and self.clock() < task["created"] + self.task_timeout:
                with self.db:
                    self.db.execute("UPDATE step SET reply=NULL,reason=NULL WHERE task_id=? AND id=?",
                                    (task_id, step_id))
                    self.db.execute("UPDATE task SET state='RUNNING' WHERE id=?", (task_id,))
        return self.poll(task_id, owner, step_id)

    def cancel(self, task_id, owner):
        task = self.get_task(task_id, owner)
        if task["state"] in {"COMPLETED", "PARTIAL", "CANCELED"}:
            return task["state"]
        with self.db:
            self.db.execute("UPDATE task SET state='CANCELED',updated=? WHERE id=?", (self.clock(), task_id))
        job = self.running.get((task_id, task["current"]))
        if job is not None:
            job.cancel()
        return "CANCELED"

    def recover_result(self, task_id, owner):
        task = self.get_task(task_id, owner)
        if task["state"] not in {"COMPLETED", "PARTIAL"}:
            raise TaskError("RESULT_NOT_READY", 409)
        step = self.get_step(task_id, task["current"])
        reply = json.loads(step["reply"]) if step and step["reply"] else {}
        choices = reply.get("choices") or []
        message = choices[0].get("message", {}) if len(choices) == 1 else {}
        if not message.get("content") or message.get("tool_calls"):
            raise TaskError("RESULT_NOT_READY", 409)
        return reply

    async def run(self, task, step):
        task_id, step_id = task["id"], step["id"]
        deadline = task["created"] + self.task_timeout
        reason = step["reason"]
        state = "PARTIAL"
        request = json.loads(step["request"])
        try:
            remaining = deadline - self.clock()
            if remaining <= 0:
                raise TimeoutError
            async with asyncio.timeout(min(remaining, self.step_timeout)):
                async with self.slots:
                    remaining = deadline - self.clock()
                    if remaining <= 0:
                        raise TimeoutError
                    reply = await self.complete(request)
                    if self.clock() >= deadline:
                        raise TimeoutError
            choices = reply.get("choices") or []
            if len(choices) != 1 or choices[0].get("message", {}).get("role") != "assistant":
                raise ValueError("invalid model reply")
            message = choices[0]["message"]
            calls = message.get("tool_calls") or []
            if calls and step["final"]:
                raise ValueError("tools in final response")
            allowed = {tool["function"]["name"] for tool in request.get("tools", [])}
            ids = set()
            for index, call in enumerate(calls, 1):
                func = call["function"]
                if (func["name"] not in allowed or not call["id"] or call["id"] in ids
                        or not isinstance(json.loads(func["arguments"]), dict)):
                    raise ValueError("invalid tool call")
                ids.add(call["id"])
                # Model providers may reuse their own IDs across rounds. SAP requires an ID stable across retries.
                call["id"] = f"dep_{step_id[:24]}_{index}"
            state = "WAITING_SAP" if calls else ("PARTIAL" if reason in {"SAP_CALL_LIMIT", "NO_NEW_EVIDENCE"} else "COMPLETED")
            if not calls and not str(message.get("content") or "").strip():
                raise ValueError("empty model reply")
        except TimeoutError:
            reason = "TASK_TIMEOUT" if self.clock() >= deadline else "MODEL_TIMEOUT"
            state = "PARTIAL"
            reply = self.interrupted(reason)
        except asyncio.CancelledError:
            raise
        except Exception:
            reason = "TASK_TIMEOUT" if self.clock() >= deadline else "MODEL_UNAVAILABLE"
            state = "PARTIAL"
            reply = self.interrupted(reason)
        with self.db:
            active = self.db.execute("SELECT state,current FROM task WHERE id=?", (task_id,)).fetchone()
            if active is None or active["state"] != "RUNNING" or active["current"] != step_id:
                return
            self.db.execute("UPDATE step SET reply=?,reason=? WHERE task_id=? AND id=?",
                            (encode(reply), reason, task_id, step_id))
            self.db.execute("UPDATE task SET state=?,updated=? WHERE id=?", (state, self.clock(), task_id))

    @staticmethod
    def interrupted(reason):
        # SAP can present its own stored evidence even when inference is unavailable.
        return {"error": {"code": reason}}

    async def close(self):
        self.closed = True
        jobs = list(self.running.values())
        for job in jobs:
            job.cancel()
        await asyncio.gather(*jobs, return_exceptions=True)
        self.db.close()

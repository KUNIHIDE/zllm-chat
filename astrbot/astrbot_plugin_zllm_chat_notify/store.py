import re
import secrets
import sqlite3
import time
from contextlib import closing, contextmanager
from hashlib import sha256
from pathlib import Path

from .bundle import build_bundle


SYSTEM_ACCOUNT = re.compile(r"[A-Z0-9]{3}/[0-9]{3}/[A-Z0-9_]{1,12}")
ABAP_ACCOUNT = re.compile(r"[A-Z0-9]{3}/[0-9]{3}/ABAP[A-Z0-9_]{0,8}")
EVENT_ID = re.compile(r"[A-Za-z0-9_-]{1,64}")
BUNDLE_TTL = 7 * 24 * 60 * 60


def validated_account(value, *, developer=False):
    pattern = ABAP_ACCOUNT if developer else SYSTEM_ACCOUNT
    if not isinstance(value, str) or not pattern.fullmatch(value):
        raise ValueError("Invalid SAP account")
    return value


def notification(request, applicant, title, logic):
    if not isinstance(request, str) or not EVENT_ID.fullmatch(request):
        raise ValueError("Invalid request number")
    validated_account(applicant)
    if not isinstance(title, str) or not title.strip() or len(title) > 100 or not title.isprintable():
        raise ValueError("Invalid title")
    if not isinstance(logic, str) or not logic.strip() or len(logic) > 600 or not logic.isprintable():
        raise ValueError("Invalid implementation summary")
    return (f"ZAI 需求 {request}｜{title}\n"
            f"SAP 申请账号｜{applicant}\n"
            f"实现逻辑｜{logic}\n"
            "请在 ZAI 的需求管理查看详情。")


def envelope(request, applicant, title, logic):
    return sha256(repr((request, applicant, title, logic)).encode()).hexdigest()


class Store:
    def __init__(self, directory):
        directory = Path(directory)
        directory.mkdir(mode=0o700, parents=True, exist_ok=True)
        self.path = directory / "notify.sqlite3"
        self.path.touch(mode=0o600, exist_ok=True)
        with self.transaction() as db:
            db.executescript("""
                CREATE TABLE IF NOT EXISTS pairing (
                    account TEXT PRIMARY KEY, code_hash TEXT UNIQUE NOT NULL,
                    expires REAL NOT NULL, target TEXT, proof TEXT,
                    UNIQUE(target)
                );
                CREATE TABLE IF NOT EXISTS binding (
                    account TEXT PRIMARY KEY, target TEXT UNIQUE NOT NULL,
                    binding_id TEXT UNIQUE NOT NULL
                );
                CREATE TABLE IF NOT EXISTS recipient (
                    account TEXT PRIMARY KEY
                );
                CREATE TABLE IF NOT EXISTS delivery (
                    event_id TEXT NOT NULL, account TEXT NOT NULL, binding_id TEXT NOT NULL,
                    message TEXT NOT NULL, status TEXT NOT NULL, updated REAL NOT NULL,
                    PRIMARY KEY(event_id, account)
                );
                CREATE TABLE IF NOT EXISTS broadcast (
                    event_id TEXT PRIMARY KEY, fingerprint TEXT NOT NULL
                );
                CREATE TABLE IF NOT EXISTS bundle (
                    event_id TEXT PRIMARY KEY, request_id TEXT NOT NULL,
                    applicant TEXT NOT NULL, fingerprint TEXT NOT NULL,
                    archive BLOB NOT NULL, expires REAL NOT NULL
                );
                CREATE INDEX IF NOT EXISTS bundle_expiry ON bundle(expires);
                CREATE TABLE IF NOT EXISTS bundle_delivery (
                    event_id TEXT PRIMARY KEY, request_id TEXT NOT NULL
                );
            """)

    @contextmanager
    def transaction(self):
        with closing(sqlite3.connect(self.path, timeout=3)) as db, db:
            db.row_factory = sqlite3.Row
            db.execute("BEGIN IMMEDIATE")
            yield db

    def begin_pairing(self, account, seconds=1200):
        validated_account(account, developer=True)
        if not 1 <= seconds <= 1800:
            raise ValueError("Invalid pairing lifetime")
        code = secrets.token_hex(8)
        digest = sha256(code.encode()).hexdigest()
        with self.transaction() as db:
            if db.execute("SELECT 1 FROM recipient WHERE account=?", (account,)).fetchone() is None:
                raise ValueError("Account absent from the recipient list")
            db.execute("DELETE FROM pairing WHERE expires <= ? OR account = ?", (time.time(), account))
            db.execute("INSERT INTO pairing(account, code_hash, expires) VALUES(?, ?, ?)",
                       (account, digest, time.time() + seconds))
        return code

    def add_recipient(self, account):
        validated_account(account, developer=True)
        with self.transaction() as db:
            db.execute("INSERT OR IGNORE INTO recipient VALUES(?)", (account,))

    def remove_recipient(self, account):
        validated_account(account, developer=True)
        with self.transaction() as db:
            db.execute("DELETE FROM recipient WHERE account=?", (account,))
            self.clear_binding(db, account)

    def claim(self, code, target):
        if not re.fullmatch(r"[0-9a-f]{16}", code):
            return None
        digest = sha256(code.encode()).hexdigest()
        proof = secrets.token_hex(6)
        with self.transaction() as db:
            db.execute("DELETE FROM pairing WHERE expires <= ?", (time.time(),))
            found = db.execute("SELECT account FROM pairing WHERE code_hash=? AND target IS NULL", (digest,)).fetchone()
            if found is None:
                return None
            current = db.execute("SELECT account FROM binding WHERE target=?", (target,)).fetchone()
            if current is not None and current["account"] != found["account"]:
                return None
            try:
                db.execute("UPDATE pairing SET target=?, proof=? WHERE code_hash=?", (target, proof, digest))
            except sqlite3.IntegrityError:
                return None
        return proof

    def confirm(self, account, proof):
        validated_account(account, developer=True)
        with self.transaction() as db:
            row = db.execute("SELECT target FROM pairing WHERE account=? AND proof=? AND expires>?",
                             (account, proof, time.time())).fetchone()
            if row is None:
                return False
            current = db.execute("SELECT account FROM binding WHERE target=?", (row["target"],)).fetchone()
            if current is not None and current["account"] != account:
                return False
            db.execute("UPDATE delivery SET status='CANCELLED', updated=? WHERE account=? AND status='QUEUED'",
                       (time.time(), account))
            db.execute("DELETE FROM binding WHERE account=?", (account,))
            db.execute("INSERT INTO binding VALUES(?, ?, ?)", (account, row["target"], secrets.token_hex(16)))
            db.execute("DELETE FROM pairing WHERE account=?", (account,))
        return True

    def unbind(self, account):
        validated_account(account, developer=True)
        with self.transaction() as db:
            self.clear_binding(db, account)

    @staticmethod
    def clear_binding(db, account):
        db.execute("DELETE FROM pairing WHERE account=?", (account,))
        db.execute("DELETE FROM binding WHERE account=?", (account,))
        db.execute("UPDATE delivery SET status='CANCELLED', updated=? WHERE account=? AND status='QUEUED'",
                   (time.time(), account))

    def stage_bundle(self, event_id, request, applicant, title, logic, skill, abap):
        if not EVENT_ID.fullmatch(event_id):
            raise ValueError("Invalid event identifier")
        notification(request, applicant, title, logic)
        fingerprint = envelope(request, applicant, title, logic)
        now = time.time()
        with self.transaction() as db:
            if not skill:
                raise ValueError("Missing SKILL.md")
            archive = build_bundle(request, applicant, title, logic, skill, abap)
            prior = db.execute("SELECT fingerprint,archive,expires FROM bundle WHERE event_id=?", (event_id,)).fetchone()
            if prior is not None and prior["expires"] > now:
                if prior["fingerprint"] != fingerprint or prior["archive"] != archive:
                    raise ValueError("Staged bundle differs")
                return "STAGED"
            if db.execute("SELECT 1 FROM broadcast WHERE event_id=?", (event_id,)).fetchone():
                return "BUNDLE_UNAVAILABLE"
            db.execute("DELETE FROM bundle WHERE event_id=?", (event_id,))
            db.execute("INSERT INTO bundle VALUES(?, ?, ?, ?, ?, ?)",
                       (event_id, request, applicant, fingerprint, archive, now + BUNDLE_TTL))
            return "STAGED"

    def enqueue_request(self, event_id, request, applicant, title, logic, require_bundle=False):
        if not EVENT_ID.fullmatch(event_id):
            raise ValueError("Invalid event identifier")
        message = notification(request, applicant, title, logic)
        fingerprint = envelope(request, applicant, title, logic)
        with self.transaction() as db:
            prior = db.execute("SELECT fingerprint FROM broadcast WHERE event_id=?", (event_id,)).fetchone()
            if prior is not None:
                was_bundle = db.execute("SELECT 1 FROM bundle_delivery WHERE event_id=?", (event_id,)).fetchone()
                if prior["fingerprint"] != fingerprint or bool(was_bundle) != require_bundle:
                    raise ValueError("Event content has changed")
                rows = db.execute("SELECT account, status FROM delivery WHERE event_id=?", (event_id,))
                return {row["account"]: row["status"] for row in rows}
            prefix = applicant.rsplit("/", 1)[0] + "/"
            recipients = [row["account"] for row in db.execute(
                "SELECT account FROM recipient WHERE substr(account,1,?)=? ORDER BY account", (len(prefix), prefix))]
            if require_bundle:
                staged = db.execute("SELECT fingerprint FROM bundle WHERE event_id=? AND expires>?", (event_id, time.time())).fetchone()
                if staged is None:
                    return None
                if staged["fingerprint"] != fingerprint:
                    raise ValueError("Staged bundle belongs to a different event")
                db.execute("INSERT INTO bundle_delivery VALUES(?, ?)", (event_id, request))
            db.execute("INSERT INTO broadcast VALUES(?, ?)", (event_id, fingerprint))
            result = {}
            for account in recipients:
                binding = db.execute("SELECT binding_id FROM binding WHERE account=?", (account,)).fetchone()
                status = "QUEUED" if binding else "UNBOUND"
                db.execute("INSERT INTO delivery VALUES(?, ?, ?, ?, ?, ?)",
                           (event_id, account, binding["binding_id"] if binding else "", message, status, time.time()))
                result[account] = status
            return result

    def take(self):
        with self.transaction() as db:
            now = time.time()
            db.execute("DELETE FROM bundle WHERE expires<=?", (now,))
            db.execute("""
                UPDATE delivery SET status='EXPIRED', updated=? WHERE status='QUEUED'
                AND event_id IN (SELECT r.event_id FROM bundle_delivery r
                    LEFT JOIN bundle z USING(event_id) WHERE z.event_id IS NULL)
            """, (now,))
            row = db.execute("""
                SELECT d.event_id, d.account, d.message, b.target, z.request_id, z.archive
                FROM delivery d JOIN binding b USING(account, binding_id)
                LEFT JOIN bundle_delivery r ON r.event_id=d.event_id
                LEFT JOIN bundle z ON z.event_id=r.event_id
                WHERE d.status='QUEUED' ORDER BY d.updated, d.event_id LIMIT 1
            """).fetchone()
            if row is not None:
                db.execute("UPDATE delivery SET status='IN_FLIGHT', updated=? WHERE event_id=? AND account=?",
                           (time.time(), row["event_id"], row["account"]))
            return row

    def summary(self, event_id, request, applicant, title, logic):
        expected = envelope(request, applicant, title, logic)
        with self.transaction() as db:
            prior = db.execute("SELECT fingerprint FROM broadcast WHERE event_id=?", (event_id,)).fetchone()
            if prior is None or prior["fingerprint"] != expected:
                return None
            rows = db.execute("SELECT status, count(*) AS total FROM delivery WHERE event_id=? GROUP BY status", (event_id,))
            return {row["status"]: row["total"] for row in rows}

    def finish(self, row, status):
        if status not in {"ACCEPTED", "UNAVAILABLE", "UNKNOWN"}:
            raise ValueError("Invalid dispatch status")
        with self.transaction() as db:
            db.execute("UPDATE delivery SET status=?, updated=? WHERE event_id=? AND account=? AND status='IN_FLIGHT'",
                       (status, time.time(), row["event_id"], row["account"]))

    def recover(self):
        with self.transaction() as db:
            db.execute("UPDATE delivery SET status='UNKNOWN', updated=? WHERE status='IN_FLIGHT'", (time.time(),))

    def status(self, event_id, account):
        with self.transaction() as db:
            row = db.execute("SELECT status FROM delivery WHERE event_id=? AND account=?", (event_id, account)).fetchone()
            return row["status"] if row else "NOT_FOUND"

"""Run with python -m unittest discover -s tests."""
import json
from pathlib import Path
import runpy
import sqlite3
import tempfile
import time
import unittest
from datetime import datetime, timezone

usage = runpy.run_path(str(Path(__file__).resolve().parents[1] / "scripts/codex-usage.py"))
thread = "00000000-0000-0000-0000-000000000001"


class UsageSyncTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.db = sqlite3.connect(":memory:")
        self.addCleanup(self.db.close)
        self.db.execute("""CREATE TABLE calls (owner, id, time, input, cached, output,
                           thread, model, PRIMARY KEY(owner,id))""")
        self.log = self.home / "sessions" / f"rollout-{thread}.jsonl"
        self.log.parent.mkdir()
        self.reset = int(time.time()) + 3600
        self.append("session_meta", dict(id=thread, creator_account_id="test"))
        self.append("turn_context", dict(model="test-model"))
        self.append("event_msg", dict(
            type="token_count",
            info=dict(total_token_usage=dict(total_tokens=25),
                      last_token_usage=dict(total_tokens=25, input_tokens=20,
                                            cached_input_tokens=10, output_tokens=5)),
            rate_limits=dict(limit_id="codex", plan_type="plus",
                             secondary=dict(window_minutes=10080, used_percent=10, resets_at=self.reset))))

    def append(self, kind, payload):
        with self.log.open("a") as f:
            event = dict(type=kind, payload=payload, timestamp=datetime.now(timezone.utc).isoformat())
            print(json.dumps(event), file=f)

    def sync(self, readings=False, calls=False):
        result = usage["sync"](self.db, self.home, "a", "plus", self.reset)
        self.assertFalse(result["partial"])
        self.assertEqual((result["readingsChanged"], result["usageChanged"]), (readings, calls))
        return result["names"]

    def test_replay_and_enrichment(self):
        self.sync(True, True)
        self.sync()
        self.db.execute("DELETE FROM offsets")
        self.sync()
        self.db.execute("UPDATE calls SET model=NULL")
        self.db.execute("DELETE FROM offsets")
        self.sync(calls=True)
        self.assertEqual(self.db.execute("SELECT model FROM calls").fetchall(), [("test-model",)])
        self.append("compacted", {})
        self.sync(calls=True)
        self.sync()

    def test_names_and_expiry(self):
        self.sync(True, True)
        for title in ("old", "new"):
            with (self.home / "session_index.jsonl").open("a") as index:
                print(json.dumps(dict(id=thread, thread_name=title)), file=index)
            self.assertEqual(self.sync(), {usage["key"](thread): title})
        self.db.execute("UPDATE readings SET time=0")
        self.sync(readings=True)
        self.db.execute("UPDATE calls SET time=0")
        self.sync(calls=True)
        self.sync()

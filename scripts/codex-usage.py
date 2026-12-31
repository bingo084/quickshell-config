"""Reconcile local Codex rollout statistics with Quickshell's live notifications."""
import datetime
import hashlib
import json
import os
from pathlib import Path
import sqlite3
import sys
import time


def key(text):
    return hashlib.md5(text.encode()).hexdigest()


def read_log(path, since, resume, plan):
    offset, model, previous = resume or (0, "", 0)
    with path.open("rb") as stream:
        meta = json.loads(stream.readline())["payload"]
        creator = meta.get("creator_account_id")
        if not creator:
            return
        thread = meta["id"]
        if offset:
            stream.seek(offset)
        events = []
        while line := stream.readline():
            if not line.endswith(b"\n"):
                stream.seek(-len(line), 1)
                break
            if not any(tag in line for tag in (b'"token_count"', b'"turn_context"', b'"compacted"')):
                continue
            event = json.loads(line)
            data = event["payload"]
            if event["type"] == "turn_context":
                model = data.get("model") or ""
                continue
            stamp = round(datetime.datetime.fromisoformat(event["timestamp"]).timestamp() * 1000)
            if event["type"] == "compacted":
                if stamp >= since:
                    events.append((stamp, None, None, model))
                continue
            if event["type"] != "event_msg" or data.get("type") != "token_count":
                continue
            info = data.get("info") or {}
            total = (info.get("total_token_usage") or {}).get("total_tokens")
            last = info.get("last_token_usage") if total and total != previous else None
            previous = total or previous
            limits = data.get("rate_limits") or {}
            if stamp < since or (limits and (limits.get("limit_id") != "codex" or limits.get("plan_type") != plan)):
                continue
            call = None
            if last and last.get("total_tokens"):
                call = (key(f"{thread}:{total}"), last["input_tokens"], last["cached_input_tokens"], last["output_tokens"])
            events.append((stamp, limits, call, model))
        return key(creator), key(thread), events, (stream.tell(), model, previous)


def sync(db, home, owner, plan, reset):
    since = int(time.time() * 1000) - 30 * 86400000
    db.executescript("""
        CREATE TABLE IF NOT EXISTS sources (owner TEXT PRIMARY KEY, creator TEXT, updated INTEGER);
        CREATE TABLE IF NOT EXISTS offsets (owner TEXT, thread TEXT, pos INTEGER, model TEXT, total INTEGER,
            updated INTEGER, PRIMARY KEY(owner,thread));
        CREATE TABLE IF NOT EXISTS compactions (owner TEXT, thread TEXT, time INTEGER, PRIMARY KEY(owner,time,thread));
        CREATE TABLE IF NOT EXISTS readings (owner TEXT, time INTEGER, minutes INTEGER, remaining INTEGER,
            reset INTEGER, PRIMARY KEY(owner,time,minutes)) WITHOUT ROWID;
    """)
    with db:
        for table in ("sources", "offsets"):
            db.execute(f"DELETE FROM {table} WHERE updated < ?", (since,))
        for table in ("compactions", "readings", "calls"):
            db.execute(f"DELETE FROM {table} WHERE time < ?", (since,))
    source = db.execute("SELECT creator FROM sources WHERE owner=?", (owner,)).fetchone()
    creator = source[0] if source else None
    offsets = {row[0]: row[1:] for row in db.execute("SELECT thread,pos,model,total FROM offsets WHERE owner=?", (owner,))}
    paths = []
    for folder in ("sessions", "archived_sessions"):
        for path in (home / folder).rglob("rollout-*.jsonl"):
            if path.is_symlink():
                continue
            stat = path.stat()
            if stat.st_mtime * 1000 >= since:
                paths.append((stat.st_mtime, path, stat.st_size))
    skipped = 0
    for mtime, path, size in sorted(paths, reverse=True):
        resume = offsets.get(key(path.stem[-36:]))
        if resume and resume[0] == size:
            continue
        try:
            result = read_log(path, since, resume if resume and resume[0] < size else None, plan)
        except (ValueError, KeyError, OSError, TypeError):
            skipped += 1
            continue
        if not result:
            continue
        user, thread, events, cursor = result
        if not creator:
            # Require an observed call or a matching current weekly window before
            # associating an account with the creator recorded in older logs.
            for _, limits, call, _ in reversed(events):
                week = ((limits or {}).get("secondary") or {}).get("resets_at")
                if (week and abs(week - reset) <= 10) or (call and db.execute(
                    "SELECT 1 FROM calls WHERE owner=? AND id=?", (owner, call[0])).fetchone()):
                    creator = user
                    break
        if user != creator:
            continue
        latest = {}
        with db:
            for stamp, limits, call, model in events:
                if limits is None:
                    db.execute("INSERT OR IGNORE INTO compactions VALUES (?,?,?)", (owner, thread, stamp))
                    continue
                if call:
                    ident, inputs, cached, outputs = call
                    db.execute("""INSERT INTO calls (owner,id,time,input,cached,output,thread,model)
                        VALUES (?,?,?,?,?,?,?,?) ON CONFLICT(owner,id) DO UPDATE SET
                        thread=excluded.thread, model=excluded.model""",
                        (owner, ident, stamp, inputs, cached, outputs, thread, model))
                for name in ("primary", "secondary"):
                    w = limits.get(name)
                    if w and w.get("resets_at") and w["resets_at"] * 1000 >= stamp:
                        last = latest.get(name)
                        if last and last[1] == w["used_percent"] and abs(last[2] - w["resets_at"]) <= 10 and stamp - last[0] < 240000:
                            continue
                        latest[name] = stamp, w["used_percent"], w["resets_at"]
                        db.execute("INSERT OR IGNORE INTO readings VALUES (?,?,?,?,?)",
                                   (owner, stamp, w["window_minutes"], 100 - w["used_percent"], w["resets_at"]))
            db.execute("INSERT OR REPLACE INTO offsets VALUES (?,?,?,?,?,?)", (owner, thread, *cursor, int(mtime * 1000)))
            db.execute("INSERT OR REPLACE INTO sources VALUES (?,?,?)", (owner, creator, int(time.time() * 1000)))
        offsets[thread] = cursor

    # Resolve names at runtime. Do not copy prompts or titles into the database.
    names = {}
    index = home / "session_index.jsonl"
    if index.exists():
        for line in index.open():
            try:
                row = json.loads(line)
                ident = key(row["id"])
                if ident in offsets:
                    names[ident] = row["thread_name"][:80]
            except (ValueError, KeyError, TypeError):
                continue
    # Return earlier snapshots for the chart, leaving the live JSON history intact.
    archive = {}
    for stamp, minutes, left, reset_at in db.execute(
            "SELECT time,minutes,remaining,reset FROM readings WHERE owner=? ORDER BY time", (owner,)):
        archive.setdefault(minutes, []).append(dict(time=stamp, left=left, reset=reset_at))
    return dict(names=names, archive=archive, partial=bool(skipped or not creator))


if __name__ == "__main__":
    config = json.load(sys.stdin)
    home = Path(os.environ.get("CODEX_HOME") or Path.home() / ".codex")
    with sqlite3.connect(Path(config.pop("file")).as_uri() + "?mode=rw", uri=True) as db:
        print(json.dumps(sync(db, home, **config)))

#!/usr/bin/env python3
"""Watch local browser and ~/Downloads activity and emit JSON lines for Quickshell."""

import glob
import json
import os
import sqlite3
import time

HOME = os.path.expanduser("~")
CONFIG = os.path.join(HOME, ".config")
DOWNLOADS_DIR = os.path.join(HOME, "Downloads")

CHROMIUM_GLOBS = (
    os.path.join(CONFIG, "BraveSoftware", "*", "*", "History"),
    os.path.join(CONFIG, "chromium", "*", "History"),
    os.path.join(CONFIG, "google-chrome", "*", "History"),
    os.path.join(CONFIG, "vivaldi", "*", "History"),
)

PARTIAL_EXTS = (".crdownload", ".part", ".aria2", ".ytdl")


def fmt_bytes(n):
    if n < 1024:
        return f"{n} B"
    for unit in ("KB", "MB", "GB"):
        n /= 1024.0
        if n < 1024.0:
            return f"{n:.1f} {unit}" if n < 100 else f"{n:.0f} {unit}"
    return f"{n / 1024.0:.1f} TB"


def find_history_dbs():
    dbs = []
    for pat in CHROMIUM_GLOBS:
        dbs.extend(glob.glob(pat))
    return sorted(set(dbs))


def query_chromium_active(db_path):
    conn = None
    try:
        conn = sqlite3.connect(f"file:{db_path}?immutable=1", uri=True, timeout=0.2)
        rows = conn.execute(
            "SELECT id, target_path, current_path, received_bytes, total_bytes "
            "FROM downloads WHERE state = 0 ORDER BY start_time DESC LIMIT 8"
        ).fetchall()
        return rows
    except sqlite3.Error:
        return []
    finally:
        if conn is not None:
            try:
                conn.close()
            except sqlite3.Error:
                pass


def query_chromium_state(db_path, dl_id):
    conn = None
    try:
        conn = sqlite3.connect(f"file:{db_path}?immutable=1", uri=True, timeout=0.2)
        row = conn.execute(
            "SELECT state, target_path FROM downloads WHERE id = ?", (dl_id,)
        ).fetchone()
        return row
    except sqlite3.Error:
        return None
    finally:
        if conn is not None:
            try:
                conn.close()
            except sqlite3.Error:
                pass


def scan_partial_files():
    if not os.path.isdir(DOWNLOADS_DIR):
        return []
    items = []
    try:
        with os.scandir(DOWNLOADS_DIR) as it:
            for entry in it:
                name = entry.name
                if not name.endswith(PARTIAL_EXTS):
                    continue
                if name.endswith(".aria2"):
                    base = name[:-6]
                    target = os.path.join(DOWNLOADS_DIR, base)
                    try:
                        size = os.stat(target).st_size if os.path.exists(target) else 0
                    except OSError:
                        size = 0
                    items.append((target, base, size))
                else:
                    try:
                        size = entry.stat().st_size
                    except OSError:
                        size = 0
                    base = name
                    for ext in PARTIAL_EXTS:
                        if base.endswith(ext):
                            base = base[: -len(ext)]
                            break
                    items.append((entry.path, base, size))
    except OSError:
        return []
    return items


def main():
    db_mtimes = {}
    cached_rows = {}
    tracked_chromium = {}  # (db, id) -> target_path
    tracked_partials = {}  # path -> base_name
    prev_bytes = None
    prev_time = None
    last_payload = None
    done_until = 0.0
    done_info = None

    while True:
        now = time.monotonic()
        dbs = find_history_dbs()
        active_chromium = []

        for db in dbs:
            try:
                mtime = os.stat(db).st_mtime_ns
            except OSError:
                continue
            has_tracked = any(k[0] == db for k in tracked_chromium)
            if db_mtimes.get(db) != mtime or has_tracked:
                db_mtimes[db] = mtime
                cached_rows[db] = query_chromium_active(db)
            for row in cached_rows.get(db, ()):
                dl_id, target_path, current_path, rec_bytes, tot_bytes = row
                disk_bytes = 0
                if current_path:
                    try:
                        disk_bytes = os.stat(current_path).st_size
                    except OSError:
                        disk_bytes = 0
                cur_bytes = max(int(rec_bytes or 0), disk_bytes)
                tot_bytes = int(tot_bytes or 0)
                active_chromium.append((db, dl_id, target_path, cur_bytes, tot_bytes))

        current_keys = {(db, dl_id) for db, dl_id, *_ in active_chromium}
        finished_keys = set(tracked_chromium) - current_keys
        for key in finished_keys:
            db, dl_id = key
            old_target = tracked_chromium.pop(key)
            res = query_chromium_state(db, dl_id)
            if res and res[0] == 1:
                tpath = res[1] or old_target
                done_info = {
                    "name": os.path.basename(tpath) if tpath else "Download",
                    "dir": os.path.dirname(tpath) if tpath else DOWNLOADS_DIR,
                }
                done_until = now + 3.5

        for db, dl_id, target_path, *_ in active_chromium:
            tracked_chromium[(db, dl_id)] = target_path

        payload = None
        if active_chromium:
            done_until = 0.0
            total_rec = sum(x[3] for x in active_chromium)
            known_totals = [x[4] for x in active_chromium if x[4] > 0]
            total_expected = sum(known_totals) if len(known_totals) == len(active_chromium) and known_totals else 0

            speed = 0.0
            if prev_bytes is not None and prev_time is not None and now > prev_time:
                delta = total_rec - prev_bytes
                if delta >= 0:
                    speed = delta / (now - prev_time)
            prev_bytes = total_rec
            prev_time = now

            if total_expected > 0:
                pct = max(0, min(99, int((total_rec * 100) / total_expected)))
            else:
                pct = -1

            primary = active_chromium[0]
            tpath = primary[2] or ""
            name = os.path.basename(tpath) if tpath else "Download"
            dl_dir = os.path.dirname(tpath) if tpath and os.path.dirname(tpath) else DOWNLOADS_DIR
            payload = {
                "active": True,
                "done": False,
                "pct": pct,
                "bytes": total_rec,
                "total": total_expected,
                "sizeText": fmt_bytes(total_rec),
                "speed": f"{fmt_bytes(speed)}/s" if speed > 1024 else "",
                "name": name,
                "dir": dl_dir,
                "count": len(active_chromium),
            }
        else:
            partials = scan_partial_files()
            cur_paths = {p[0] for p in partials}
            for old_p in set(tracked_partials) - cur_paths:
                base = tracked_partials.pop(old_p)
                final_path = os.path.join(DOWNLOADS_DIR, base)
                if os.path.exists(final_path):
                    done_info = {"name": base, "dir": DOWNLOADS_DIR}
                    done_until = now + 3.5
            for p, base, _ in partials:
                tracked_partials[p] = base

            if partials:
                done_until = 0.0
                total_rec = sum(p[2] for p in partials)
                speed = 0.0
                if prev_bytes is not None and prev_time is not None and now > prev_time:
                    delta = total_rec - prev_bytes
                    if delta >= 0:
                        speed = delta / (now - prev_time)
                prev_bytes = total_rec
                prev_time = now
                payload = {
                    "active": True,
                    "done": False,
                    "pct": -1,
                    "bytes": total_rec,
                    "total": 0,
                    "sizeText": fmt_bytes(total_rec),
                    "speed": f"{fmt_bytes(speed)}/s" if speed > 1024 else "",
                    "name": partials[0][1],
                    "dir": DOWNLOADS_DIR,
                    "count": len(partials),
                }
            else:
                prev_bytes = None
                prev_time = None
                if done_info and now < done_until:
                    payload = {
                        "active": True,
                        "done": True,
                        "pct": 100,
                        "bytes": 0,
                        "total": 0,
                        "sizeText": "",
                        "speed": "",
                        "name": done_info["name"],
                        "dir": done_info["dir"],
                        "count": 0,
                    }
                else:
                    done_info = None
                    payload = {"active": False, "done": False, "pct": -1}

        if payload != last_payload:
            last_payload = payload
            print(json.dumps(payload), flush=True)

        time.sleep(0.8 if (active_chromium or (payload and payload.get("active"))) else 1.5)


if __name__ == "__main__":
    main()

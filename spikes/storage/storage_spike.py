#!/usr/bin/env python3
"""Throwaway spike: how do candidate storage layouts behave under the two failures that matter here?
1) many agent sessions writing at the same moment, 2) sessions on separate git branches merging later.
Run: python3 storage_spike.py   (uses a temp folder, touches nothing else)"""
import fcntl, json, os, random, sqlite3, subprocess, tempfile, time, uuid
from multiprocessing import Process

WRITERS, PER = 8, 40
EXPECT = WRITERS * PER

def rid(): return uuid.uuid4().hex[:12]

def w_json_nolock(d, _):
    p = os.path.join(d, "board.json")
    for _i in range(PER):
        try: data = json.load(open(p))
        except Exception: data = {"items": []}          # a torn read looks like an empty file
        data["items"].append({"id": rid()})
        time.sleep(random.random() * 0.001)
        with open(p, "w") as f: json.dump(data, f)

def w_json_lock(d, _):
    p = os.path.join(d, "board.json"); lk = os.path.join(d, ".lock")
    for _i in range(PER):
        with open(lk, "w") as l:
            fcntl.flock(l, fcntl.LOCK_EX)
            data = json.load(open(p)); data["items"].append({"id": rid()})
            with open(p + ".tmp", "w") as f: json.dump(data, f)
            os.replace(p + ".tmp", p)

def w_jsonl(d, _):
    p = os.path.join(d, "events.jsonl")
    for _i in range(PER):
        fd = os.open(p, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o644)
        os.write(fd, (json.dumps({"id": rid()}) + "\n").encode()); os.close(fd)

def w_perfile(d, _):
    for _i in range(PER):
        i = rid(); p = os.path.join(d, "items", i + ".json")
        with open(p + ".tmp", "w") as f: json.dump({"id": i}, f)
        os.replace(p + ".tmp", p)

def count(kind, d):
    try:
        if kind.startswith("json "): return len(json.load(open(os.path.join(d, "board.json")))["items"])
        if kind == "append log": return sum(1 for l in open(os.path.join(d, "events.jsonl")) if json.loads(l))
        return len([f for f in os.listdir(os.path.join(d, "items")) if f.endswith(".json")])
    except Exception: return -1

def concurrency():
    print(f"\n[1] {WRITERS} sessions writing {PER} records each at once (expect {EXPECT})")
    for name, fn in [("json one file, no lock", w_json_nolock), ("json one file, locked", w_json_lock),
                     ("append log", w_jsonl), ("one file per record", w_perfile)]:
        d = tempfile.mkdtemp(); os.makedirs(os.path.join(d, "items"))
        json.dump({"items": []}, open(os.path.join(d, "board.json"), "w"))
        ps = [Process(target=fn, args=(d, k)) for k in range(WRITERS)]
        [p.start() for p in ps]; [p.join() for p in ps]
        n = count(name, d)
        print(f"  {name:26s} kept {max(n,0):4d}/{EXPECT}" + ("  (file unreadable)" if n < 0 else ""))

def git(d, *a):
    return subprocess.run(["git", "-C", d, "-c", "user.email=s@x", "-c", "user.name=spike", *a],
                          capture_output=True, text=True)

def merge_case(name, setup, change_a, change_b):
    d = tempfile.mkdtemp(); git(d, "init", "-q", "-b", "main"); setup(d)
    git(d, "add", "-A"); git(d, "commit", "-qm", "base")
    git(d, "checkout", "-qb", "slice"); change_b(d); git(d, "add", "-A"); git(d, "commit", "-qm", "slice")
    git(d, "checkout", "-q", "main"); change_a(d); git(d, "add", "-A"); git(d, "commit", "-qm", "main")
    r = git(d, "merge", "-q", "--no-edit", "slice")
    print(f"  {name:52s} {'CONFLICT' if r.returncode else 'merged cleanly'}")

def write(d, rel, text, mode="w"):
    p = os.path.join(d, rel); os.makedirs(os.path.dirname(p), exist_ok=True); open(p, mode).write(text)

def merges():
    print("\n[2] two session branches, then merge")
    def j_setup(d): write(d, "board.json", json.dumps({"items": [{"id": "a"}]}, indent=1))
    def j_add(tag):
        def f(d):
            x = json.load(open(os.path.join(d, "board.json"))); x["items"].append({"id": tag}); write(d, "board.json", json.dumps(x, indent=1))
        return f
    merge_case("one JSON file: each branch adds a record", j_setup, j_add("m"), j_add("s"))
    merge_case("append log: each branch appends", lambda d: write(d, "log.jsonl", '{"id":"a"}\n'),
               lambda d: write(d, "log.jsonl", '{"id":"m"}\n', "a"), lambda d: write(d, "log.jsonl", '{"id":"s"}\n', "a"))
    def u_setup(d): write(d, ".gitattributes", "log.jsonl merge=union\n"); write(d, "log.jsonl", '{"id":"a"}\n')
    merge_case("append log + merge=union: each branch appends", u_setup,
               lambda d: write(d, "log.jsonl", '{"id":"m"}\n', "a"), lambda d: write(d, "log.jsonl", '{"id":"s"}\n', "a"))
    base = lambda d: write(d, "items/a.json", '{\n "id": "a",\n "status": "candidate"\n}\n')
    merge_case("one file per record: each branch adds a record", base,
               lambda d: write(d, "items/m.json", '{"id":"m"}\n'), lambda d: write(d, "items/s.json", '{"id":"s"}\n'))
    merge_case("one file per record: both change the SAME record", base,
               lambda d: write(d, "items/a.json", '{\n "id": "a",\n "status": "locked"\n}\n'),
               lambda d: write(d, "items/a.json", '{\n "id": "a",\n "status": "chosen"\n}\n'))
    def db_setup(d):
        c = sqlite3.connect(os.path.join(d, "w.db")); c.execute("create table i(id text)"); c.execute("insert into i values('a')"); c.commit(); c.close()
    def db_add(tag):
        def f(d):
            c = sqlite3.connect(os.path.join(d, "w.db")); c.execute("insert into i values(?)", (tag,)); c.commit(); c.close()
        return f
    merge_case("SQLite file: each branch adds a row", db_setup, db_add("m"), db_add("s"))
    print("  (moving a card must not touch the card's content: placements live in their own files)")
    def l_setup(d): write(d, "items/a.json", '{"id":"a","title":"x"}\n'); write(d, "boards/b1/a.json", '{"x":0,"y":0}\n')
    merge_case("one branch moves a card, other renames it", l_setup,
               lambda d: write(d, "boards/b1/a.json", '{"x":40,"y":8}\n'), lambda d: write(d, "items/a.json", '{"id":"a","title":"y"}\n'))

if __name__ == "__main__":
    concurrency(); merges()

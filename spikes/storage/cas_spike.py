#!/usr/bin/env python3
"""Same record, many writers: 'save only if nobody changed it since I read it' (revision check)."""
import fcntl, json, os, tempfile, time, random
from multiprocessing import Process, Value
WRITERS, PER = 8, 40

def read(p): return json.load(open(p))

def save_if_unchanged(p, expect_rev, new):
    with open(p + ".lock", "w") as l:
        fcntl.flock(l, fcntl.LOCK_EX)
        if read(p)["rev"] != expect_rev: return False
        new["rev"] = expect_rev + 1
        with open(p + ".tmp", "w") as f: json.dump(new, f)
        os.replace(p + ".tmp", p); return True

def blind(p, _):
    for _i in range(PER):
        x = read(p); time.sleep(random.random() * 0.001); x["n"] += 1
        with open(p + f".{os.getpid()}", "w") as f: json.dump(x, f)
        os.replace(p + f".{os.getpid()}", p)

def checked(p, retries):
    for _i in range(PER):
        while True:
            x = read(p); time.sleep(random.random() * 0.001); r = x["rev"]; x["n"] += 1
            if save_if_unchanged(p, r, x): break
            with retries.get_lock(): retries.value += 1

if __name__ == "__main__":
    print(f"\n[3] {WRITERS} sessions each editing the SAME record {PER} times (expect {WRITERS*PER} edits)")
    for name, fn in [("overwrite (no revision check)", blind), ("revision check + retry", checked)]:
        d = tempfile.mkdtemp(); p = os.path.join(d, "item.json"); json.dump({"rev": 0, "n": 0}, open(p, "w"))
        retries = Value("i", 0)
        ps = [Process(target=fn, args=(p, retries)) for _ in range(WRITERS)]
        [q.start() for q in ps]; [q.join() for q in ps]
        print(f"  {name:32s} kept {read(p)['n']:4d}/{WRITERS*PER}" + (f"  ({retries.value} stale saves refused and retried)" if retries.value else ""))

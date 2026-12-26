"""Fast Godot test runner: parallel, isolated, and compared against the known failures.

    python tools/run_tests.py                 # tests that reference the scripts changed since HEAD
    python tools/run_tests.py --all           # every godot_tests/test_*.gd
    python tools/run_tests.py test_ssrg_sbts_look test_game     # just these
    python tools/run_tests.py --all --update-baseline           # record today's results as the known ones

Why it is fast:
  * Tests run side by side (--jobs, default 8). Each worker is a separate Godot process with its own APPDATA,
    so each has a private user:// (preferences, games, shader cache) under .tools/test_userdata/w<N>. Tests
    never read or write your real SYNK data, and two tests never share a preferences file.
  * Tests that hang on the committed code ("hang" in godot_tests/known_failures.json) are skipped unless
    --include-hangs is given, and every test has a short --timeout (default 90 s).
  * Only failures that are not already known are reported, so there is no need to re-run anything on the
    committed code to tell old failures from new ones.

Each worker's user:// starts from a copy of your preferences.cfg and installed SSRG game packs (ssrg_games),
refreshed every run; its shader cache is kept between runs.
"""
import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GODOT = ROOT / ".tools/godot-4.7.2/Godot_v4.7.2-stable_win64_console.exe"
TESTS = ROOT / "godot_tests"
BASELINE = TESTS / "known_failures.json"
WORKERS = ROOT / ".tools/test_userdata"
REAL_USERDATA = Path(os.environ.get("APPDATA", "")) / "Godot/app_userdata/SYNK"
SEED = ["preferences.cfg"]
SEED_DIRS = ["ssrg_games"]
# Engine noise that says nothing about the test: shutdown leak reports, and a freed-lambda warning whose
# appearance depends on timing.
NOISE = re.compile(r"resources still in use|ObjectDB|Unreferenced static string|RID allocations|"
                   r"PagedAllocator|leaked at exit|Lambda capture at index|at: |^\s*$")


def all_tests():
    return sorted(p.stem for p in TESTS.glob("test_*.gd"))


def changed_tests():
    out = subprocess.run(["git", "diff", "--name-only", "HEAD"], cwd=ROOT, capture_output=True, text=True).stdout
    out += subprocess.run(["git", "ls-files", "--others", "--exclude-standard", "scripts", "godot_tests"],
                          cwd=ROOT, capture_output=True, text=True).stdout
    changed = [line.strip() for line in out.splitlines() if line.strip()]
    picked = set()
    names = [Path(c).name for c in changed if c.startswith("scripts/")]
    for test in TESTS.glob("test_*.gd"):
        if f"godot_tests/{test.name}" in changed:
            picked.add(test.stem)
            continue
        text = test.read_text(encoding="utf8", errors="ignore")
        if any(name in text for name in names):
            picked.add(test.stem)
    return sorted(picked)


def prepare_worker(index):
    home = WORKERS / f"w{index}"
    data = home / "Godot/app_userdata/SYNK"
    data.mkdir(parents=True, exist_ok=True)
    for name in SEED:
        if (REAL_USERDATA / name).exists():
            shutil.copy2(REAL_USERDATA / name, data / name)
    for name in SEED_DIRS:
        if (REAL_USERDATA / name).exists():
            shutil.copytree(REAL_USERDATA / name, data / name, dirs_exist_ok=True)
    return home


def errors_of(text):
    found = []
    for line in text.splitlines():
        if ("ERROR" in line or "Assertion failed" in line) and not NOISE.search(line):
            found.append(line.strip())
    return sorted(set(found))


def run_one(test, home, timeout):
    # Fresh preferences for every test: a test that changes a setting must not change the next one's.
    data = Path(home) / "Godot/app_userdata/SYNK"
    if (REAL_USERDATA / "preferences.cfg").exists():
        shutil.copy2(REAL_USERDATA / "preferences.cfg", data / "preferences.cfg")
    # A test that quits while recording leaves its take behind, which the editor would offer to the next test.
    for take in (data / "drafts").glob("*.take"):
        take.unlink()
    env = dict(os.environ, APPDATA=str(home))
    start = time.time()
    try:
        proc = subprocess.run([str(GODOT), "--headless", "--path", str(ROOT), "--script", f"res://godot_tests/{test}.gd"],
                              cwd=ROOT, env=env, capture_output=True, text=True, timeout=timeout,
                              encoding="utf8", errors="replace")
        status = "pass" if proc.returncode == 0 else "fail"
        errors = errors_of(proc.stdout + proc.stderr) if status == "fail" else []
    except subprocess.TimeoutExpired:
        status, errors = "hang", []
    return {"test": test, "status": status, "errors": errors, "seconds": round(time.time() - start, 1)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("tests", nargs="*")
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--jobs", type=int, default=8)
    ap.add_argument("--timeout", type=int, default=90)
    ap.add_argument("--include-hangs", action="store_true")
    ap.add_argument("--update-baseline", action="store_true")
    args = ap.parse_args()

    known = json.loads(BASELINE.read_text()) if BASELINE.exists() else {}
    tests = args.tests or (all_tests() if args.all else changed_tests())
    if not args.include_hangs and not args.update_baseline:
        skipped = [t for t in tests if known.get(t) == "hang"]
        tests = [t for t in tests if known.get(t) != "hang"]
        if skipped:
            print(f"skipping {len(skipped)} known hangs (--include-hangs to run them)")
    if not tests:
        print("no tests selected"); return 0
    homes = [prepare_worker(i) for i in range(min(args.jobs, len(tests)))]
    free = list(homes)
    results = []
    print(f"running {len(tests)} tests, {len(homes)} at a time")
    started = time.time()
    with ThreadPoolExecutor(len(homes)) as pool:
        pending = {}
        queue = list(tests)
        while queue or pending:
            while queue and free:
                home = free.pop()
                test = queue.pop(0)
                pending[pool.submit(run_one, test, home, args.timeout)] = home
            done = next(as_completed(pending))
            free.append(pending.pop(done))
            result = done.result()
            results.append(result)
            mark = {"pass": ".", "fail": "F", "hang": "H"}[result["status"]]
            print(mark, end="", flush=True)
    print(f"\nfinished in {time.time() - started:.0f} s")

    new, fixed, same = [], [], []
    for r in sorted(results, key=lambda r: r["test"]):
        before = known.get(r["test"])
        if r["status"] == "pass":
            if before: fixed.append(r["test"])
            continue
        if r["status"] == "hang":
            (same if before == "hang" else new).append((r["test"], ["hangs"]))
            continue
        old = set(before) if isinstance(before, list) else set()
        extra = [e for e in r["errors"] if e not in old]
        if extra or before is None or before == "hang":
            new.append((r["test"], extra or r["errors"] or ["exit code non-zero"]))
        else:
            same.append((r["test"], r["errors"]))
    if args.update_baseline:
        for r in results:
            if r["status"] == "pass": known.pop(r["test"], None)
            elif r["status"] == "hang": known[r["test"]] = "hang"
            else: known[r["test"]] = r["errors"]
        BASELINE.write_text(json.dumps(dict(sorted(known.items())), indent=1) + "\n")
        print(f"baseline written: {len(known)} known failures/hangs")
        return 0
    print(f"{sum(r['status'] == 'pass' for r in results)} passed, {len(same)} known failures, "
          f"{len(fixed)} now passing, {len(new)} NEW failures")
    for test in fixed: print("  now passing:", test)
    for test, errs in new:
        print("  NEW", test)
        for e in errs[:6]: print("      ", e)
    return 1 if new else 0


if __name__ == "__main__":
    sys.exit(main())

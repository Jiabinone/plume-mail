#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

bash "$ROOT_DIR/scripts/check-file-lines.sh"

exec python3 - "$@" <<'PY'
import concurrent.futures
import json
import os
import re
import subprocess
import sys
import time

args = set(sys.argv[1:])
run_rust = "--swift-only" not in args
run_swift = "--rust-only" not in args

t_total0 = time.perf_counter()

def run_rust_pipeline():
    t_b0 = time.perf_counter()
    p = subprocess.run(
        ["cargo", "test", "--workspace", "--no-run", "--message-format=json"],
        capture_output=True,
        text=True,
    )
    b_dt = time.perf_counter() - t_b0
    if p.returncode != 0:
        return (b_dt, 0.0, [("rust::build", p.returncode, b_dt, 0, p.stdout, p.stderr)])

    bins = []
    for line in p.stdout.splitlines():
        try:
            msg = json.loads(line)
        except Exception:
            continue
        if (
            msg.get("reason") == "compiler-artifact"
            and msg.get("executable")
            and msg.get("profile", {}).get("test")
        ):
            pkg = msg["package_id"].split("/")[-1].split("#")[0]
            bins.append((pkg, msg["target"]["name"], msg["executable"]))

    def run_bin(item):
        pkg, name, exe = item
        t0 = time.perf_counter()
        r = subprocess.run([exe], capture_output=True, text=True)
        dt = time.perf_counter() - t0
        passed = 0
        m = re.search(r"(\d+) passed;", r.stdout)
        if m:
            passed = int(m.group(1))
        return (f"{pkg}::{name}", r.returncode, dt, passed, r.stdout, r.stderr)

    t_e0 = time.perf_counter()
    workers = max(4, os.cpu_count() or 8)
    out = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
        for res in pool.map(run_bin, bins):
            out.append(res)
    e_dt = time.perf_counter() - t_e0
    return (b_dt, e_dt, out)

def run_swift_pipeline():
    t0 = time.perf_counter()
    p = subprocess.run(
        [
            "swift",
            "test",
            "--package-path",
            "apple",
            "--disable-xctest",
            "--disable-index-store",
        ],
        capture_output=True,
        text=True,
    )
    dt = time.perf_counter() - t0
    passed = sum(int(x) for x in re.findall(r"Test run with (\d+) tests", p.stdout))
    return ("swift::PlumeApple", p.returncode, dt, passed, p.stdout, p.stderr)

results = []
rust_build_dt = 0.0
rust_exec_dt = 0.0

with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
    f_rust = pool.submit(run_rust_pipeline) if run_rust else None
    f_swift = pool.submit(run_swift_pipeline) if run_swift else None
    if f_rust is not None:
        rust_build_dt, rust_exec_dt, r_results = f_rust.result()
        results.extend(r_results)
    if f_swift is not None:
        results.append(f_swift.result())

t_total = time.perf_counter() - t_total0
results.sort(key=lambda x: x[2], reverse=True)
failures = [r for r in results if r[1] != 0]
total_passed = sum(r[3] for r in results)

parts = []
if run_rust:
    parts.append(f"rust_build={rust_build_dt:.3f}s rust_exec={rust_exec_dt:.3f}s")
if run_swift:
    swift_dt = next((r[2] for r in results if r[0] == "swift::PlumeApple"), 0.0)
    parts.append(f"swift_total={swift_dt:.3f}s")
print(f"[summary] {' | '.join(parts)} | total_wall={t_total:.3f}s | passed={total_passed} | failures={len(failures)}")
for label, rc, dt, passed, _, _ in results:
    status = "OK" if rc == 0 else f"FAIL({rc})"
    print(f"  {dt:6.3f}s | {status:7s} | {passed:3d} tests | {label}")

if failures:
    for label, rc, _, _, out, err in failures:
        print(f"\n--- FAILURE: {label} (exit={rc}) ---", file=sys.stderr)
        print(out[-2500:], file=sys.stderr)
        print(err[-1500:], file=sys.stderr)
    sys.exit(1)
PY

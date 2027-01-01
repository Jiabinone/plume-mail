#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

bash "$ROOT_DIR/scripts/check-file-lines.sh"

exec python3 - "$@" <<'PY'
import concurrent.futures
import glob
import json
import os
import re
import subprocess
import sys
import time

raw_args = sys.argv[1:]
run_rust = True
run_swift = True
filters: list[str] = []

i = 0
while i < len(raw_args):
    arg = raw_args[i]
    if arg == "--rust-only":
        run_swift = False
        i += 1
    elif arg == "--swift-only":
        run_rust = False
        i += 1
    elif arg == "--filter":
        if i + 1 >= len(raw_args) or not raw_args[i + 1]:
            print("Usage: test-all.sh [--rust-only|--swift-only] [--filter <pattern>]", file=sys.stderr)
            sys.exit(2)
        filters.append(raw_args[i + 1])
        i += 2
    elif arg.startswith("--filter="):
        pat = arg.split("=", 1)[1]
        if not pat:
            print("Usage: test-all.sh [--rust-only|--swift-only] [--filter <pattern>]", file=sys.stderr)
            sys.exit(2)
        filters.append(pat)
        i += 1
    else:
        print(f"Unknown option: {arg}", file=sys.stderr)
        print("Usage: test-all.sh [--rust-only|--swift-only] [--filter <pattern>]", file=sys.stderr)
        sys.exit(2)

ncpu = os.cpu_count() or 8
concurrent_build_jobs = max(2, ncpu // 2) if (run_rust and run_swift) else ncpu
swift_debug_flags = ["--disable-index-store", "-debug-info-format", "none"]

t_total0 = time.perf_counter()

def discover_swift_test_targets() -> list[str]:
    targets = []
    tests_root = os.path.join("apple", "Tests")
    if os.path.isdir(tests_root):
        for entry in sorted(os.listdir(tests_root)):
            full = os.path.join(tests_root, entry)
            if os.path.isdir(full) and entry.endswith("Tests"):
                targets.append(entry)
    return targets

def resolve_swift_targets_for_filters(all_targets: list[str], pats: list[str]) -> list[str] | None:
    """Return a non-empty strict subset of test targets matching `pats`, or None to build all."""
    if not pats or not all_targets:
        return None
    matched: set[str] = set()
    for pat in pats:
        # 1. Exact target name or <Target>.<Suite> prefix
        direct = [t for t in all_targets if pat == t or pat.startswith(f"{t}.")]
        if direct:
            matched.update(direct)
            continue
        # 2. Try matching against filenames and Swift declarations/suite names in apple/Tests/<T>/*.swift
        try:
            rx = re.compile(pat, re.IGNORECASE)
        except re.error:
            return None
        pat_hits: set[str] = set()
        for t in all_targets:
            tdir = os.path.join("apple", "Tests", t)
            for sf in glob.glob(os.path.join(tdir, "**", "*.swift"), recursive=True):
                if rx.search(os.path.basename(sf)):
                    pat_hits.add(t)
                    break
                try:
                    content = open(sf, encoding="utf-8", errors="ignore").read()
                except OSError:
                    continue
                if rx.search(content):
                    pat_hits.add(t)
                    break
        if not pat_hits:
            return None
        matched.update(pat_hits)
    if 0 < len(matched) < len(all_targets):
        return sorted(matched)
    return None

def find_swiftpm_testing_helper():
    try:
        swift_bin = subprocess.check_output(["xcrun", "--find", "swift"], text=True).strip()
        dev_dir = subprocess.check_output(["xcode-select", "-p"], text=True).strip()
    except Exception:
        return None, None
    helper = os.path.normpath(os.path.join(os.path.dirname(swift_bin), "../libexec/swift/pm/swiftpm-testing-helper"))
    if not os.path.isfile(helper):
        return None, None
    fw_dir = os.path.join(dev_dir, "Platforms/MacOSX.platform/Developer/Library/Frameworks")
    lib_dir = os.path.join(dev_dir, "Platforms/MacOSX.platform/Developer/usr/lib")
    debug_dir = os.path.abspath(os.path.join("apple", ".build", "debug"))
    env = os.environ.copy()
    env["DYLD_FRAMEWORK_PATH"] = f"{fw_dir}:{debug_dir}"
    env["DYLD_LIBRARY_PATH"] = f"{lib_dir}:{debug_dir}"
    return helper, env

def run_rust_pipeline():
    t_b0 = time.perf_counter()
    env = os.environ.copy()
    if run_rust and run_swift and "CARGO_BUILD_JOBS" not in env:
        env["CARGO_BUILD_JOBS"] = str(concurrent_build_jobs)
    p = subprocess.run(
        ["cargo", "test", "--workspace", "--no-run", "--message-format=json"],
        capture_output=True,
        text=True,
        env=env,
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
        cmd = [exe, *filters] if filters else [exe]
        r = subprocess.run(cmd, capture_output=True, text=True)
        dt = time.perf_counter() - t0
        passed = 0
        m = re.search(r"(\d+) passed;", r.stdout)
        if m:
            passed = int(m.group(1))
        return (f"{pkg}::{name}", r.returncode, dt, passed, r.stdout, r.stderr)

    t_e0 = time.perf_counter()
    workers = max(4, ncpu)
    out = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=workers) as pool:
        for res in pool.map(run_bin, bins):
            out.append(res)
    e_dt = time.perf_counter() - t_e0
    return (b_dt, e_dt, out)

def run_swift_pipeline():
    all_targets = discover_swift_test_targets()
    subset_targets = resolve_swift_targets_for_filters(all_targets, filters)
    selected_targets = subset_targets if subset_targets is not None else all_targets

    job_args = ["-j", str(concurrent_build_jobs)] if (run_rust and run_swift) else []

    t_b0 = time.perf_counter()
    if subset_targets is not None:
        for tgt in subset_targets:
            p_build = subprocess.run(
                ["swift", "build", "--package-path", "apple", "--target", tgt, *swift_debug_flags, *job_args],
                capture_output=True,
                text=True,
            )
            if p_build.returncode != 0:
                b_dt = time.perf_counter() - t_b0
                return (b_dt, 0.0, [(f"swift::build({tgt})", p_build.returncode, b_dt, 0, p_build.stdout, p_build.stderr)])
    else:
        p_build = subprocess.run(
            ["swift", "build", "--package-path", "apple", "--build-tests", *swift_debug_flags, *job_args],
            capture_output=True,
            text=True,
        )
        if p_build.returncode != 0:
            b_dt = time.perf_counter() - t_b0
            return (b_dt, 0.0, [("swift::build", p_build.returncode, b_dt, 0, p_build.stdout, p_build.stderr)])
    b_dt = time.perf_counter() - t_b0

    # Prefer direct parallel swiftpm-testing-helper across built .xctest bundles
    helper, helper_env = find_swiftpm_testing_helper()
    debug_dir = os.path.abspath(os.path.join("apple", ".build", "debug"))
    bundle_exes = [
        (t, os.path.join(debug_dir, f"{t}.xctest", "Contents", "MacOS", t))
        for t in selected_targets
    ]
    if helper and helper_env and bundle_exes and all(os.path.isfile(exe) for _, exe in bundle_exes):
        def run_bundle(item):
            tgt, exe = item
            cmd = [helper, "--test-bundle-path", exe, "--testing-library", "swift-testing"]
            for pat in filters:
                if pat != tgt:
                    cmd.extend(["--filter", pat])
            t0 = time.perf_counter()
            r = subprocess.run(cmd, capture_output=True, text=True, env=helper_env)
            dt = time.perf_counter() - t0
            combined = r.stdout + "\n" + r.stderr
            passed = sum(int(x) for x in re.findall(r"Test run with (\d+) tests", combined))
            return (f"swift::{tgt}", r.returncode, dt, passed, r.stdout, r.stderr)

        t_e0 = time.perf_counter()
        out = []
        with concurrent.futures.ThreadPoolExecutor(max_workers=min(len(bundle_exes), max(4, ncpu))) as pool:
            for res in pool.map(run_bundle, bundle_exes):
                out.append(res)
        e_dt = time.perf_counter() - t_e0
        return (b_dt, e_dt, out)

    # Graceful fallback to `swift test --skip-build`
    test_cmd = [
        "swift",
        "test",
        "--package-path",
        "apple",
        "--skip-build",
        "--disable-xctest",
        *swift_debug_flags,
    ]
    for pat in filters:
        test_cmd.extend(["--filter", pat])

    t_e0 = time.perf_counter()
    p_test = subprocess.run(
        test_cmd,
        capture_output=True,
        text=True,
    )
    e_dt = time.perf_counter() - t_e0
    combined = p_test.stdout + "\n" + p_test.stderr
    passed = sum(int(x) for x in re.findall(r"Test run with (\d+) tests", combined))
    return (b_dt, e_dt, [("swift::PlumeApple", p_test.returncode, e_dt, passed, p_test.stdout, p_test.stderr)])

results = []
rust_build_dt = 0.0
rust_exec_dt = 0.0
swift_build_dt = 0.0
swift_exec_dt = 0.0

with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
    f_rust = pool.submit(run_rust_pipeline) if run_rust else None
    f_swift = pool.submit(run_swift_pipeline) if run_swift else None
    if f_rust is not None:
        rust_build_dt, rust_exec_dt, r_results = f_rust.result()
        results.extend(r_results)
    if f_swift is not None:
        swift_build_dt, swift_exec_dt, s_results = f_swift.result()
        results.extend(s_results)

t_total = time.perf_counter() - t_total0
results.sort(key=lambda x: x[2], reverse=True)
failures = [r for r in results if r[1] != 0]
total_passed = sum(r[3] for r in results)

parts = []
if run_rust:
    parts.append(f"rust_build={rust_build_dt:.3f}s rust_exec={rust_exec_dt:.3f}s")
if run_swift:
    parts.append(f"swift_build={swift_build_dt:.3f}s swift_exec={swift_exec_dt:.3f}s")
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

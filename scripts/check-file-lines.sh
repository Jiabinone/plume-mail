#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

exec python3 - "$@" <<'PY'
import json
import os
import sys

SRC_LIMIT = 800
TEST_LIMIT = 1000
BASELINE_PATH = ".file-size-baseline.json"
SCAN_ROOTS = ("crates", "apple")
SKIP_DIRS = {".git", "target", ".build", "dist", "node_modules"}


def is_test_file(rel_path: str) -> bool:
    parts = rel_path.split("/")
    if rel_path.startswith("apple/Tests/"):
        return True
    if "tests" in parts:
        return True
    base = parts[-1]
    if base.endswith("_tests.rs") or base.endswith("Tests.swift"):
        return True
    return False


def limit_for(rel_path: str) -> int:
    return TEST_LIMIT if is_test_file(rel_path) else SRC_LIMIT


def count_lines(path: str) -> int:
    with open(path, "rb") as f:
        return sum(1 for _ in f)


def scan_files() -> dict[str, int]:
    found: dict[str, int] = {}
    for root_dir in SCAN_ROOTS:
        if not os.path.isdir(root_dir):
            continue
        for cur, dirs, files in os.walk(root_dir):
            dirs[:] = sorted(d for d in dirs if d not in SKIP_DIRS)
            for fn in sorted(files):
                if not fn.endswith((".rs", ".swift")):
                    continue
                rel = os.path.join(cur, fn).replace("\\", "/")
                found[rel] = count_lines(rel)
    return found


def load_baseline() -> dict[str, int]:
    if not os.path.exists(BASELINE_PATH):
        return {}
    with open(BASELINE_PATH, "r", encoding="utf-8") as f:
        data = json.load(f)
    return {str(k): int(v) for k, v in data.get("files", {}).items()}


def save_baseline(files_map: dict[str, int]) -> None:
    payload = {
        "limits": {
            "source": SRC_LIMIT,
            "test": TEST_LIMIT,
        },
        "note": "Grandfathered legacy file line ceilings (ratchet-only: may only decrease via scripts/check-file-lines.sh --ratchet).",
        "files": dict(sorted(files_map.items(), key=lambda kv: (-kv[1], kv[0]))),
    }
    with open(BASELINE_PATH, "w", encoding="utf-8") as f:
        json.dump(payload, f, indent=2, ensure_ascii=False)
        f.write("\n")


mode = sys.argv[1] if len(sys.argv) > 1 else "--check"
all_files = scan_files()

if mode == "--init":
    over = {p: n for p, n in all_files.items() if n > limit_for(p)}
    save_baseline(over)
    print(f"[file-lines] initialized {BASELINE_PATH}: {len(over)} grandfathered files (scanned {len(all_files)} files).")
    sys.exit(0)

baseline = load_baseline()

if mode == "--ratchet":
    updated: dict[str, int] = {}
    tightened = 0
    retired = 0
    for path, ceiling in baseline.items():
        cur = all_files.get(path)
        if cur is None:
            retired += 1
            continue
        lim = limit_for(path)
        if cur <= lim:
            retired += 1
            continue
        new_ceiling = min(ceiling, cur)
        if new_ceiling < ceiling:
            tightened += 1
        updated[path] = new_ceiling
    save_baseline(updated)
    print(
        f"[file-lines] ratcheted {BASELINE_PATH}: {len(updated)} remaining "
        f"(tightened={tightened}, retired={retired})."
    )
    sys.exit(0)

if mode == "--report":
    over_now = [(n, limit_for(p), p) for p, n in all_files.items() if n > limit_for(p)]
    over_now.sort(reverse=True)
    excess = sum(n - lim for n, lim, _ in over_now)
    print(
        f"[file-lines] scanned={len(all_files)} | redlines: src<={SRC_LIMIT}, test<={TEST_LIMIT} | "
        f"grandfathered={len(baseline)} | over_redline={len(over_now)} | excess_lines={excess}"
    )
    print("Top 15 largest source/test files:")
    for n, lim, p in over_now[:15]:
        ceil = baseline.get(p)
        ceil_str = f"ceiling={ceil}" if ceil is not None else "UNTRACKED!"
        print(f"  {n:6d} / {lim:4d} ({ceil_str}) | {p}")
    sys.exit(0)

if mode != "--check":
    print(f"Usage: {sys.argv[0]} [--check|--report|--ratchet|--init]", file=sys.stderr)
    sys.exit(2)

violations = []
shrinkable = []
stale = []

for path, lines in all_files.items():
    lim = limit_for(path)
    if path in baseline:
        ceiling = baseline[path]
        if lines > ceiling:
            violations.append(
                f"  GROWN LEGACY: {path} has {lines} lines (ratchet ceiling={ceiling}, redline={lim}) "
                f"— extract new code/tests into a sibling module or extension."
            )
        elif lines < ceiling:
            shrinkable.append((path, ceiling, lines))
    elif lines > lim:
        violations.append(
            f"  OVER REDLINE: {path} has {lines} lines (redline={lim}) "
            f"— split into smaller focused modules."
        )

for path in baseline:
    if path not in all_files:
        stale.append(path)

if violations:
    print(f"[file-lines] FAILED ({len(violations)} violation(s); src<={SRC_LIMIT}, test<={TEST_LIMIT}):", file=sys.stderr)
    for v in violations:
        print(v, file=sys.stderr)
    sys.exit(1)

msg = (
    f"[file-lines] OK: {len(all_files)} files checked "
    f"(src<={SRC_LIMIT}, test<={TEST_LIMIT}, grandfathered={len(baseline)})"
)
if shrinkable or stale:
    msg += f" | {len(shrinkable)} shrunk, {len(stale)} retired (run `bash scripts/check-file-lines.sh --ratchet`)"
print(msg)
PY

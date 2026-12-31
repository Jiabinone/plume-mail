#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 1 ]; then
  echo "Usage: $0 <command> [args...]" >&2
  exit 2
fi

LOCK_PATH="${PLUME_BUILD_LOCK_PATH:-/tmp/plume-build.lock}"

if [ "${PLUME_DISABLE_SHARED_TARGET:-0}" != "1" ] && [ -z "${CARGO_TARGET_DIR:-}" ]; then
  if GIT_COMMON_DIR="$(git rev-parse --git-common-dir 2>/dev/null)"; then
    COMMON_ROOT="$(cd "$GIT_COMMON_DIR/.." 2>/dev/null && pwd -P || true)"
    if [ -n "$COMMON_ROOT" ] && [ -f "$COMMON_ROOT/Cargo.toml" ]; then
      export CARGO_TARGET_DIR="$COMMON_ROOT/target"
    fi
  fi
fi

if [ "${PLUME_DISABLE_SCCACHE:-0}" != "1" ] && [ -z "${RUSTC_WRAPPER:-}" ]; then
  if SCCACHE_BIN="$(command -v sccache 2>/dev/null)"; then
    export RUSTC_WRAPPER="$SCCACHE_BIN"
    export CARGO_INCREMENTAL=0
  fi
fi

run_target() {
  if [ "${PLUME_BG_QOS:-0}" = "1" ] && [ "${PLUME_BG_QOS_APPLIED:-0}" != "1" ] && [ -x /usr/bin/nice ]; then
    export PLUME_BG_QOS_APPLIED=1
    exec /usr/bin/nice -n 10 "$@"
  fi
  exec "$@"
}

if [ "${PLUME_BUILD_LOCK_HELD:-0}" = "1" ]; then
  run_target "$@"
fi

exec python3 - "$LOCK_PATH" "$@" <<'PY'
import datetime
import errno
import fcntl
import os
import shlex
import signal
import subprocess
import sys
import time

lock_path = sys.argv[1]
cmd = sys.argv[2:]
timeout_raw = os.environ.get("PLUME_BUILD_LOCK_TIMEOUT", "300").strip()
try:
    lock_timeout = float(timeout_raw) if timeout_raw else 300.0
except ValueError:
    lock_timeout = 300.0

os.makedirs(os.path.dirname(lock_path) or "/tmp", exist_ok=True)
lock_fd = os.open(lock_path, os.O_CREAT | os.O_RDWR, 0o666)


def read_holder() -> str:
    try:
        with open(lock_path, "r", encoding="utf-8", errors="replace") as f:
            text = f.read().strip()
        return text or "<unknown>"
    except OSError:
        return "<unknown>"


t0 = time.monotonic()
warned = False
acquired = False
try:
    while True:
        try:
            fcntl.flock(lock_fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            acquired = True
            break
        except OSError as exc:
            if exc.errno not in (errno.EAGAIN, errno.EACCES, errno.EWOULDBLOCK):
                raise
            waited = time.monotonic() - t0
            if not warned and waited >= 2.0:
                warned = True
                print(
                    f"[with-build-lock] waiting on {lock_path} held by: {read_holder()}",
                    file=sys.stderr,
                    flush=True,
                )
            if lock_timeout > 0 and waited >= lock_timeout:
                print(
                    f"[with-build-lock] timed out after {lock_timeout:.0f}s waiting on {lock_path} "
                    f"(held by: {read_holder()})",
                    file=sys.stderr,
                    flush=True,
                )
                sys.exit(124)
            time.sleep(0.2)

    started = datetime.datetime.now().astimezone().isoformat(timespec="seconds")
    cmd_preview = " ".join(shlex.quote(c) for c in cmd)[:160]
    meta = f"pid={os.getpid()} started={started} cwd={os.getcwd()} cmd={cmd_preview}\n"
    os.lseek(lock_fd, 0, os.SEEK_SET)
    os.ftruncate(lock_fd, 0)
    os.write(lock_fd, meta.encode("utf-8", errors="replace"))
    os.fsync(lock_fd)

    env = os.environ.copy()
    env["PLUME_BUILD_LOCK_HELD"] = "1"

    if (
        env.get("PLUME_BG_QOS") == "1"
        and env.get("PLUME_BG_QOS_APPLIED") != "1"
        and os.access("/usr/bin/nice", os.X_OK)
    ):
        env["PLUME_BG_QOS_APPLIED"] = "1"
        cmd = ["/usr/bin/nice", "-n", "10", *cmd]

    proc = subprocess.Popen(cmd, env=env, start_new_session=True)
    terminated_by_sig = None

    def _terminate_child(signum, _frame):
        global terminated_by_sig
        terminated_by_sig = signum
        try:
            os.killpg(proc.pid, signum)
        except ProcessLookupError:
            return
        except OSError:
            pass
        deadline = time.monotonic() + 3.0
        while time.monotonic() < deadline:
            if proc.poll() is not None:
                return
            time.sleep(0.1)
        try:
            os.killpg(proc.pid, signal.SIGKILL)
        except OSError:
            pass

    for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(sig, _terminate_child)

    rc = proc.wait()
    if terminated_by_sig is not None:
        sys.exit(128 + terminated_by_sig)
    sys.exit(rc)
finally:
    if acquired:
        try:
            os.lseek(lock_fd, 0, os.SEEK_SET)
            os.ftruncate(lock_fd, 0)
        except OSError:
            pass
        try:
            fcntl.flock(lock_fd, fcntl.LOCK_UN)
        except OSError:
            pass
    os.close(lock_fd)
PY

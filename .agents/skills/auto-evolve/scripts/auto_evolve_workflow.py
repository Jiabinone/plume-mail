import asyncio
import datetime
import json
import os
import plistlib
import re
import shutil
import subprocess
import time
from pathlib import Path

# ==============================================================================
# Plume Mail — Zero-Idle Open-Exploration Continuous Evolution Orchestrator
# ==============================================================================

_WF_ARGS = globals().get("args")
WF_ARGS = _WF_ARGS if isinstance(_WF_ARGS, dict) else {}

REPO_ROOT = Path(WORKSPACES[0])
_DEFAULT_SCRATCH = (
    Path.home() / ".gemini" / "antigravity" / "brain" / str(CONVERSATION_ID) / "scratch"
)
SCRATCH_DIR = Path(str(WF_ARGS.get("scratch_dir") or _DEFAULT_SCRATCH))
BUNDLES_DIR = SCRATCH_DIR / "bundles"
QA_SHOTS_DIR = SCRATCH_DIR / "qa_shots"
PROGRESS_FEED = SCRATCH_DIR / "progress_feed.jsonl"
LATEST_REPORT = SCRATCH_DIR / "latest_round_report.md"
STATE_SNAPSHOT = SCRATCH_DIR / "ledger_state.json"
LEDGER_PATH = REPO_ROOT / "docs/evolution-ledger.md"
STOP_FILE = Path("/tmp/plume-evolve.stop")

DEFAULT_BRANCH = str(
    WF_ARGS.get("branch") or f"auto-evolve/{datetime.date.today().strftime('%Y%m%d')}"
).strip()
FOCUS_HINT = str(WF_ARGS.get("focus_hint") or "").strip()
MAX_ROUNDS = int(WF_ARGS.get("max_rounds") or 0)

MAX_CONCURRENCY = 3
ROUND_SIZE = 3
UI_QA_BATCH_THRESHOLD = 3
CLEANUP_INTERVAL = 12
MAX_PLANNER_FAILURES = 5

SPAWN_QUIET_WINDOW_SECS = 4.0
TICKET_TIMEOUT_SECS = 1500
PLANNER_TIMEOUT_SECS = 600
FIX_TIMEOUT_SECS = 600
AUDIT_TIMEOUT_SECS = 600
CLOSING_FIX_TIMEOUT_SECS = 900

WORKTREE_RETRY_MARKERS = (
    "failed to resolve workspace",
    "failed to replay uncommitted changes",
    "failed to apply stage",
)

BUNDLES_DIR.mkdir(parents=True, exist_ok=True)
QA_SHOTS_DIR.mkdir(parents=True, exist_ok=True)


def now_iso() -> str:
    return datetime.datetime.now().astimezone().isoformat(timespec="seconds")


def sanitize_slug(text: str) -> str:
    s = re.sub(r"[^a-zA-Z0-9_-]+", "-", text.strip()).strip("-").lower()
    return s[:48] or "ticket"


def normalize_path(p: str) -> str:
    s = p.strip().replace("\\", "/")
    while s.startswith("./"):
        s = s[2:]
    return s.strip("/")


def paths_conflict(paths_a: list[str], paths_b: list[str]) -> bool:
    norm_a = [normalize_path(p) for p in paths_a if p and p.strip()]
    norm_b = [normalize_path(p) for p in paths_b if p and p.strip()]
    for a in norm_a:
        for b in norm_b:
            if not a or not b:
                continue
            if a == b or a.startswith(b + "/") or b.startswith(a + "/"):
                return True
    return False


def is_worktree_replay_error(exc: Exception) -> bool:
    msg = str(exc).lower()
    return any(marker in msg for marker in WORKTREE_RETRY_MARKERS)


def notify_macos(title: str, subtitle: str, body: str) -> None:
    def _esc(s: str) -> str:
        return s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ")[:180]

    script = (
        f'display notification "{_esc(body)}" '
        f'with title "{_esc(title)}" subtitle "{_esc(subtitle)}"'
    )
    try:
        subprocess.Popen(
            ["osascript", "-e", script],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except Exception:
        pass


async def run_cmd(
    argv: list[str],
    label: str | None = None,
    cwd: Path = REPO_ROOT,
    timeout: int | None = None,
    env_extra: dict[str, str] | None = None,
) -> tuple[int, str, str, float]:
    t0 = time.monotonic()
    if label:
        log(f"⏳ [{label}] 开始...")
    env = None
    if env_extra:
        env = os.environ.copy()
        env.update(env_extra)
    proc = await asyncio.create_subprocess_exec(
        *argv,
        cwd=str(cwd),
        env=env,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    try:
        if timeout is not None:
            stdout_b, stderr_b = await asyncio.wait_for(proc.communicate(), timeout=timeout)
        else:
            stdout_b, stderr_b = await proc.communicate()
    except asyncio.TimeoutError:
        try:
            proc.kill()
        except Exception:
            pass
        await proc.wait()
        dt = time.monotonic() - t0
        if label:
            log(f"❌ [{label}] 超时 ({dt:.1f}s)")
        return (124, "", f"Command timed out after {timeout}s", dt)

    dt = time.monotonic() - t0
    out = stdout_b.decode("utf-8", errors="replace")
    err = stderr_b.decode("utf-8", errors="replace")
    rc = proc.returncode if proc.returncode is not None else 1
    if label:
        if rc == 0:
            log(f"✅ [{label}] 完成 ({dt:.1f}s)")
        else:
            log(f"❌ [{label}] 失败 (rc={rc}, {dt:.1f}s)")
    return (rc, out, err, dt)


async def run_build_cmd(
    argv: list[str],
    label: str | None = None,
    cwd: Path = REPO_ROOT,
    timeout: int | None = None,
) -> tuple[int, str, str, float]:
    lock_script = REPO_ROOT / "scripts/with-build-lock.sh"
    wrapped = ["bash", str(lock_script), *argv] if lock_script.exists() else argv
    return await run_cmd(
        wrapped,
        label=label,
        cwd=cwd,
        timeout=timeout,
        env_extra={"PLUME_BG_QOS": "1"},
    )


async def is_screen_locked() -> bool:
    rc, out, _, _ = await run_cmd(["ioreg", "-n", "Root", "-d1", "-a"])
    if rc != 0 or not out.strip():
        return False
    try:
        data = plistlib.loads(out.encode("utf-8", errors="replace"))
    except Exception as e:
        log(f"⚠️ 锁屏检测 plist 解析异常（按未锁屏继续）: {e}")
        return False

    def _walk(obj) -> bool:
        if isinstance(obj, dict):
            if obj.get("CGSSessionScreenIsLocked") is True:
                return True
            users = obj.get("IOConsoleUsers")
            if isinstance(users, list):
                for u in users:
                    if isinstance(u, dict) and u.get("CGSSessionScreenIsLocked") is True:
                        return True
            for v in obj.values():
                if _walk(v):
                    return True
        elif isinstance(obj, list):
            for item in obj:
                if _walk(item):
                    return True
        return False

    return _walk(data)


async def git_head() -> str:
    rc, out, _, _ = await run_cmd(["git", "rev-parse", "HEAD"])
    return out.strip() if rc == 0 else ""


async def git_changed_files() -> list[str]:
    rc, out, _, _ = await run_cmd(["git", "status", "--porcelain"])
    if rc != 0:
        return []
    files: list[str] = []
    for line in out.splitlines():
        if not line.strip():
            continue
        path_part = line[3:].strip()
        if " -> " in path_part:
            path_part = path_part.split(" -> ", 1)[1].strip()
        path_part = path_part.strip('"')
        if path_part:
            files.append(path_part)
    return sorted(set(files))


def default_ledger_state() -> dict:
    return {
        "branch": DEFAULT_BRANCH,
        "base_branch": "main",
        "started_at": now_iso(),
        "last_completed_round": 0,
        "delivered": [],
        "blacklist": [],
        "ui_qa_deferred": [],
        "closing_cleanup_queue": [],
        "rounds": [],
        "cleanup_batches_done": 0,
        "ui_since_last_qa": 0,
        "pending_round_items": [],
        "recent_ui_tickets": [],
    }


def load_ledger_state() -> dict:
    base = default_ledger_state()
    if not LEDGER_PATH.exists():
        return base
    text = LEDGER_PATH.read_text(encoding="utf-8")
    m = re.search(
        r"<!-- LEDGER_STATE_START\s*(\{.*?\})\s*LEDGER_STATE_END -->",
        text,
        flags=re.DOTALL,
    )
    if not m:
        return base
    try:
        parsed = json.loads(m.group(1))
        base.update(parsed)
    except Exception as e:
        log(f"⚠️ 读取账本 JSON 失败，使用默认状态: {e}")
    return base


def _md_cell(val: str) -> str:
    return str(val or "").replace("|", "/").replace("\n", " ").strip()


def render_ledger_markdown(state: dict, overview_md: str | None = None) -> str:
    state_json = json.dumps(state, ensure_ascii=False, indent=2)
    lines: list[str] = ["# Plume Mail 自动进化账本 (Evolution Ledger)", ""]
    if overview_md:
        lines.append(overview_md.strip())
        lines.append("")
    lines.extend(
        [
            "<!-- LEDGER_STATE_START",
            state_json,
            "LEDGER_STATE_END -->",
            "",
            "## 当前状态",
            f"- **演化分支**：`{state.get('branch', '')}`",
            f"- **基准分支**：`{state.get('base_branch', 'main')}`",
            f"- **启动时间**：`{state.get('started_at', '')}`",
            f"- **最近完成轮次**：`{state.get('last_completed_round', 0)}`",
            f"- **已交付项数**：`{len(state.get('delivered', []))}`",
            f"- **已剥离黑名单项数**：`{len(state.get('blacklist', []))}`",
            f"- **延迟视觉验收队列数**：`{len(state.get('ui_qa_deferred', []))}`",
            f"- **待收官清零挂账数**：`{len(state.get('closing_cleanup_queue', []))}`",
            "",
            "## 已交付的功能",
        ]
    )
    delivered = state.get("delivered", [])
    if delivered:
        lines.append("| # | ID | 标题 | Commit | 门禁 | 耗时 | 说明 |")
        lines.append("| --- | --- | --- | --- | --- | --- | --- |")
        for idx, d in enumerate(delivered, 1):
            lines.append(
                f"| {idx} | `{_md_cell(d.get('id'))}` | {_md_cell(d.get('title'))} | "
                f"`{_md_cell(str(d.get('commit_sha', ''))[:8])}` | {_md_cell(d.get('gate', ''))} | "
                f"{_md_cell(d.get('duration', ''))} | {_md_cell(d.get('summary', ''))[:200]} |"
            )
    else:
        lines.append("（暂无）")

    lines.extend(["", "## CLOSING_CLEANUP_QUEUE（待整理波/收官清零挂账）"])
    queue = state.get("closing_cleanup_queue", [])
    if queue:
        for i, item in enumerate(queue, 1):
            lines.append(f"{i}. {_md_cell(item)}")
    else:
        lines.append("（暂无）")

    lines.extend(["", "## 已剥离黑名单"])
    bl = state.get("blacklist", [])
    if bl:
        lines.append("| ID | 标题 | 原因 | 时间 |")
        lines.append("| --- | --- | --- | --- |")
        for b in bl:
            lines.append(
                f"| `{_md_cell(b.get('id'))}` | {_md_cell(b.get('title'))} | "
                f"{_md_cell(b.get('reason'))[:220]} | `{_md_cell(b.get('at'))}` |"
            )
    else:
        lines.append("（暂无）")

    lines.extend(["", "## UI_QA_DEFERRED 延迟视觉验收队列"])
    deferred = state.get("ui_qa_deferred", [])
    if deferred:
        for d in deferred:
            lines.append(
                f"- `{_md_cell(d.get('id'))}` — {_md_cell(d.get('title'))} ({_md_cell(d.get('reason'))})"
            )
    else:
        lines.append("（暂无）")

    lines.extend(["", "## 轮次验收与视觉评分日志"])
    rounds = state.get("rounds", [])
    if rounds:
        lines.append("| 轮次 | 交付数 | 视觉快检 | 累计交付 | 时间 |")
        lines.append("| --- | --- | --- | --- | --- |")
        for r in rounds:
            lines.append(
                f"| R{r.get('round')} | {r.get('count')} | {_md_cell(r.get('visual_qa', ''))[:160]} | "
                f"{r.get('delivered_total')} | `{_md_cell(r.get('at', ''))}` |"
            )
    else:
        lines.append("（暂无）")
    lines.append("")
    return "\n".join(lines)


def write_state_snapshot(
    state: dict,
    active_meta: dict,
    backlog: list[dict],
    planner_running: bool,
    status: str = "running",
) -> None:
    now_t = time.monotonic()
    snap = {
        "updated_at": now_iso(),
        "status": status,
        "branch": state.get("branch", ""),
        "last_completed_round": state.get("last_completed_round", 0),
        "delivered_total": len(state.get("delivered", [])),
        "blacklist_total": len(state.get("blacklist", [])),
        "cleanup_queue_total": len(state.get("closing_cleanup_queue", [])),
        "ui_deferred_total": len(state.get("ui_qa_deferred", [])),
        "planner_running": planner_running,
        "active_slots": [
            {
                "id": meta["ticket"]["id"],
                "title": meta["ticket"]["title"],
                "elapsed_s": round(now_t - meta["started_at"], 1),
            }
            for meta in active_meta.values()
        ],
        "backlog": [{"id": t["id"], "title": t["title"]} for t in backlog],
    }
    try:
        STATE_SNAPSHOT.write_text(
            json.dumps(snap, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
    except Exception:
        pass


async def save_and_commit_ledger(
    state: dict,
    commit_msg: str,
    commit: bool = True,
    overview_md: str | None = None,
) -> None:
    LEDGER_PATH.write_text(
        render_ledger_markdown(state, overview_md=overview_md),
        encoding="utf-8",
    )
    if not commit:
        return
    await run_cmd(["git", "add", str(LEDGER_PATH.relative_to(REPO_ROOT))])
    rc_diff, _, _, _ = await run_cmd(["git", "diff", "--cached", "--quiet"])
    if rc_diff != 0:
        await run_cmd(["git", "commit", "-m", commit_msg])


async def collect_repo_context(
    state: dict,
    active_meta: dict,
    backlog: list[dict],
    screen_locked: bool,
) -> str:
    _, git_log_out, _, _ = await run_cmd(["git", "log", "-n", "40", "--oneline"])
    specs_dir = REPO_ROOT / "docs/specs"
    specs = sorted(p.name for p in specs_dir.glob("*.md")) if specs_dir.exists() else []
    crates_dir = REPO_ROOT / "crates"
    crates = sorted(p.name for p in crates_dir.iterdir() if p.is_dir()) if crates_dir.exists() else []
    apple_src = REPO_ROOT / "apple/Sources"
    apple_dirs = (
        sorted(p.name for p in apple_src.iterdir() if p.is_dir()) if apple_src.exists() else []
    )

    reserved_paths: list[str] = []
    active_ids: list[str] = []
    for meta in active_meta.values():
        active_ids.append(meta["ticket"]["id"])
        reserved_paths.extend(meta["ticket"].get("owned_paths", []))
    backlog_ids: list[str] = []
    for t in backlog:
        backlog_ids.append(t["id"])
        reserved_paths.extend(t.get("owned_paths", []))

    delivered_list = [f"- {d['id']}: {d['title']}" for d in state.get("delivered", [])]
    blacklist_list = [
        f"- {b['id']}: {b['title']} (原因: {b.get('reason', '')[:120]})"
        for b in state.get("blacklist", [])
    ]
    cleanup_list = [
        f"- [{i}] {item}" for i, item in enumerate(state.get("closing_cleanup_queue", []))
    ]

    return (
        f"## 当前运行环境状态\n"
        f"- 分支: `{state.get('branch')}`\n"
        f"- 锁屏状态 (`screen_locked`): `{screen_locked}`\n"
        f"- 已交付数: `{len(delivered_list)}` | 挂账数: `{len(cleanup_list)}` | 黑名单数: `{len(blacklist_list)}`\n\n"
        f"## 严禁重叠的在途与排队 Ticket\n"
        f"- 在途 IDs: {active_ids}\n"
        f"- 排队 IDs: {backlog_ids}\n"
        f"- 已占用 `owned_paths`（新规划任务必须严格避让，禁止路径重叠或父子包含）:\n"
        f"{json.dumps(sorted(set(reserved_paths)), ensure_ascii=False, indent=2)}\n\n"
        f"## 本周期已交付清单（禁止重复）\n"
        f"{chr(10).join(delivered_list) if delivered_list else '（暂无）'}\n\n"
        f"## 黑名单（禁止重试）\n"
        f"{chr(10).join(blacklist_list) if blacklist_list else '（暂无）'}\n\n"
        f"## CLOSING_CLEANUP_QUEUE 挂账队列\n"
        f"{chr(10).join(cleanup_list) if cleanup_list else '（暂无）'}\n\n"
        f"## 仓库 Crates & Apple 模块\n"
        f"- crates/: {crates}\n"
        f"- apple/Sources/: {apple_dirs}\n\n"
        f"## 已有 docs/specs/（严禁重复造轮子）\n"
        f"{', '.join(specs)}\n\n"
        f"## 最近 40 条 git log\n"
        f"```text\n{git_log_out.strip()}\n```\n"
    )


PLANNER_SCHEMA = {
    "type": "object",
    "properties": {
        "rationale": {"type": "string"},
        "tickets": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "id": {"type": "string"},
                    "slug": {"type": "string"},
                    "title": {"type": "string"},
                    "summary": {"type": "string"},
                    "complexity": {"type": "string", "enum": ["standard", "complex"]},
                    "touches_ui": {"type": "boolean"},
                    "is_cleanup": {"type": "boolean"},
                    "cleanup_targets": {"type": "array", "items": {"type": "string"}},
                    "owned_paths": {"type": "array", "items": {"type": "string"}},
                    "spec_path": {"type": "string"},
                    "ticket_path": {"type": "string"},
                    "spec_markdown": {"type": "string"},
                    "ticket_markdown": {"type": "string"},
                    "ui_qa_views": {"type": "array", "items": {"type": "string"}},
                },
                "required": [
                    "id",
                    "slug",
                    "title",
                    "summary",
                    "complexity",
                    "touches_ui",
                    "owned_paths",
                    "spec_path",
                    "ticket_path",
                    "spec_markdown",
                    "ticket_markdown",
                ],
            },
        },
    },
    "required": ["rationale", "tickets"],
}


async def run_lookahead_planner(
    state: dict,
    active_meta: dict,
    backlog: list[dict],
    screen_locked: bool,
    cleanup_mode: bool,
    git_lock: asyncio.Lock,
    last_spawn_at: list[float],
) -> dict:
    ctx = await collect_repo_context(state, active_meta, backlog, screen_locked)
    if cleanup_mode:
        mode_instruction = (
            "本轮触发【防滚雪球轻量整理批次】：请从 `CLOSING_CLEANUP_QUEUE` 挑选最高优先级条目，"
            "规划 1–2 张聚焦整理/加固/排版修复的独立单票（设置 `is_cleanup: true` 并在 `cleanup_targets` 填入被消化的挂账原文片段）。"
        )
    elif screen_locked:
        mode_instruction = (
            "当前 macOS 处于【锁屏状态】：请优先规划 3 张高价值、彼此路径完全不重叠的**无头后端/引擎/协议/SQLite/FTS5/CLI/MCP/性能/测试加固**单票"
            "（设置 `touches_ui: false`），避开需要实机截图验收的纯 UI 改动。"
        )
    else:
        mode_instruction = (
            "本轮为【开放探索高杠杆产品进化】：请你以「顶级产品创始人 + 重度高频邮件用户 + 系统架构师」视角，"
            "直接结合最新源码（`crates/`、`apple/Sources/`）、`README_zh.md`、`docs/architecture.md`、`docs/specs/`、`docs/evolution-ledger.md` 与近期 `git log`，"
            "自由发掘任意维度下最高杠杆、最能拉开产品体验代差的 **3 张**彼此 `owned_paths` 完全正交不冲突的端到端高价值单票。"
        )

    focus_block = (
        f"\n【本周期重点探索方向（用户指定）】\n{FOCUS_HINT}\n" if FOCUS_HINT else ""
    )

    prompt = f"""你是 Plume Mail 的后台预规划架构师（Lookahead Planner）。

【严格只读铁律】
- 你运行在隔离副本中，**严禁写任何磁盘文件、严禁执行 git add / git commit / 修改仓库代码**。
- 所有 `spec_markdown` 与 `ticket_markdown` 内容必须直接放在最终 `finish` JSON 返回字段中，由主控原子落盘提交。

【产品北极星与硬性技术红线】
1. Plume Mail 是本地优先、超轻量、替代 Electron 的原生 macOS 邮件客户端（Rust `#![forbid(unsafe_code)]` 常驻引擎 + 零第三方依赖纯 SwiftUI 原生界面 + SQLite/FTS5 + 多协议 IMAP/Gmail/Graph/JMAP + AI Agent CLI / MCP + Docker 远程节点）。
2. 价值准入 3 条标尺：
   - ① 直击高频或关键邮件场景痛点，拒绝脱离主场景的噱头；
   - ② 不与已有 `docs/specs/` 或已交付功能重复造轮子，不重试黑名单项；
   - ③ 单票粒度可控（单工人 10–20 分钟可完成），可端到端完整闭环（后端逻辑/持久化 + SwiftUI 交互 + EN/ZH 双语键对齐 + `--demo` 演示数据 + 必要单元测试）。
3. 硬性技术红线：
   - 严禁引入任何第三方 Swift 依赖包；
   - 严禁违反 Rust `#![forbid(unsafe_code)]`；
   - 严格遵守 `AGENTS.md` 文件行数红线（生产文件 ≤ 800 行、测试文件 ≤ 1,000 行；`.file-size-baseline.json` 中历史大文件严禁增长，新功能放独立新文件/extension）；
   - 严禁留假按钮或无法编译的半成品。
4. 路径规范：
   - `spec_path` 必须是 `docs/specs/<slug>.md`；
   - `ticket_path` 必须是 `docs/tickets/<slug>/01-<slug>.md`；
   - `id` 必须是 `<slug>-01`（全局唯一）；
   - `owned_paths` 必须列出该票会新建或修改的具体文件/子目录，且不同票之间、以及与下方在途/排队 `owned_paths` 严禁重叠！
   - 常规清晰单票设 `complexity: "standard"`，跨多层复杂架构票设 `complexity: "complex"`。
   - 若涉及 UI 改动设 `touches_ui: true`，并在 `ui_qa_views` 写明可用启动参数（如 `--view unified_inbox`、`--open-settings general` 等）。

【本轮模式】
{mode_instruction}{focus_block}

{ctx}

请先快速浏览你关心的关键源码或文档确认无重复、无超行数红线风险，然后通过 `finish` 返回严格符合 schema 的 JSON。
"""

    async def _exec():
        return await agent(
            prompt,
            schema=PLANNER_SCHEMA,
            role="Lookahead Planner (Cleanup)" if cleanup_mode else "Lookahead Planner",
            type_name="self",
            workspace="branch",
            model="inherit",
        )

    for attempt in (1, 2):
        async with git_lock:
            last_spawn_at[0] = time.monotonic()
        try:
            return await with_budget(_exec, max_seconds=PLANNER_TIMEOUT_SECS)
        except BudgetExceeded as e:
            raise RuntimeError(f"Planner timed out / budget exceeded: {e}") from e
        except Exception as e:
            if attempt == 1 and is_worktree_replay_error(e):
                log(f"⚠️ Lookahead Planner worktree 初始化遇暂存竞态，等待 2s 后自动重试: {e}")
                async with git_lock:
                    pass
                await asyncio.sleep(2.0)
                continue
            raise


WORKER_SCHEMA = {
    "type": "object",
    "properties": {
        "status": {"type": "string", "enum": ["done", "blocked"]},
        "commit_sha": {"type": "string"},
        "summary": {"type": "string"},
        "touched_files": {"type": "array", "items": {"type": "string"}},
        "touches_ui": {"type": "boolean"},
        "deferred_notes": {"type": "array", "items": {"type": "string"}},
    },
    "required": ["status", "commit_sha", "summary", "touched_files", "touches_ui"],
}


def resolve_worker_bundle_path(
    tid: str,
    expected: Path,
    worker_cid: str | None,
    started_wall_ts: float,
) -> Path:
    if expected.exists() and expected.stat().st_size > 0:
        return expected
    brain_root = Path.home() / ".gemini" / "antigravity" / "brain"
    candidate: Path | None = None
    if worker_cid:
        direct = brain_root / str(worker_cid) / "scratch" / "bundles" / f"{tid}.bundle"
        if direct.exists() and direct.stat().st_size > 0:
            candidate = direct
    if candidate is None and brain_root.exists():
        matches = [
            p
            for p in brain_root.glob(f"*/scratch/bundles/{tid}.bundle")
            if p.is_file()
            and p.stat().st_size > 0
            and p.stat().st_mtime >= started_wall_ts - 5.0
        ]
        if matches:
            matches.sort(key=lambda p: p.stat().st_mtime, reverse=True)
            candidate = matches[0]
    if candidate is not None:
        expected.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(candidate, expected)
        log(f"🩹 单票 `{tid}` 检测到子代理 bundle 路径偏移，已自动回退回收: {candidate} -> {expected}")
    return expected


async def run_tdd_worker(
    ticket: dict,
    git_lock: asyncio.Lock,
    last_spawn_at: list[float],
) -> dict:
    tid = ticket["id"]
    bundle_path = BUNDLES_DIR / f"{tid}.bundle"
    if bundle_path.exists():
        try:
            bundle_path.unlink()
        except Exception:
            pass

    model_tier = "inherit" if ticket.get("complexity") == "complex" else "flash"
    owned_json = json.dumps(ticket.get("owned_paths", []), ensure_ascii=False)

    prompt = f"""你是 Plume Mail 隔离分支 TDD 交付工程师，负责端到端完成单票 `{tid}`：{ticket['title']}。

【关键执行契约】
1. **第一步（做任何修改之前）**立刻记录当前隔离分支起始 commit：
   `START_SHA=$(git rev-parse HEAD)` 并记住这个 SHA，最后导出 bundle 时严格使用 `"$START_SHA..HEAD"`，确保 bundle 只包含本票改动！
2. 仔细阅读规格书 `{ticket['spec_path']}` 与任务单 `{ticket['ticket_path']}`（已落盘在仓库中）。
3. 严格聚焦 `owned_paths`: `{owned_json}`（除非必要最小接线，否则不要改动无关文件以防并发合并冲突）。
4. **硬性技术红线（绝对不可违背）**：
   - 严禁引入任何第三方 Swift 依赖包（保持纯 SwiftUI + Apple 系统框架）；
   - 严禁违反 Rust `#![forbid(unsafe_code)]`；
   - 严格遵守 `AGENTS.md` 文件行数红线（生产文件 ≤ 800 行、测试文件 ≤ 1,000 行；`.file-size-baseline.json` 中大文件严禁增长，新逻辑放新模块/extension）；
   - 严禁留假按钮、占位 stub 或无法编译的代码；
   - 涉及 UI 文案必须 EN / ZH-Hans 100% 键对齐，并提供 `--demo` 演示数据。
5. **必要单元测试不可省**：必须编写覆盖核心路径与关键边界的单元测试。
6. **分支内定向验证（严禁重跑全仓测试或打 App 包，避免多 worktree 冷编译争抢 CPU）**：
   - 所有 `cargo` / `swift` 编译与测试命令**必须**通过 `PLUME_BG_QOS=1 bash scripts/with-build-lock.sh <cmd>` 执行（自动排队串行编译、`nice -n 10` 低优先级调度保留 P 核性能、跨 worktree 共享热 `CARGO_TARGET_DIR` 并启用 `sccache` 缓存）。
   - 先跑 `bash scripts/check-file-lines.sh`；
   - 按实际改动运行**定向测试**：
     - 纯 Swift：`PLUME_BG_QOS=1 bash scripts/with-build-lock.sh swift test --package-path apple --disable-xctest --disable-index-store --filter <本票新增或改动测试名>`
     - 纯 Rust：`PLUME_BG_QOS=1 bash scripts/with-build-lock.sh cargo test -p <改动crate>` 与 `PLUME_BG_QOS=1 bash scripts/with-build-lock.sh cargo clippy -p <改动crate> --all-targets -- -D warnings`
     - 双端改动：分别执行上述定向 Rust crate 测试/clippy 与定向 Swift `--filter` 测试。
   - **禁止**在隔离工人分支内运行全量 `scripts/test-all.sh`、`scripts/build-macos-app.sh` 或 `peekaboo` 视觉截图（合入主仓后由主控在热缓存上统一跑增量编译与定向门禁、以及批量 Zero-Hijack 视觉快检；全量 `scripts/test-all.sh` 留给最终收官 Release 门禁）。
7. **提交并导出隔离 Bundle**：
   - `git add -A && git commit -m "feat({ticket['slug']}): {ticket['title']}"`
   - 确认 `git rev-list --count "$START_SHA..HEAD"` >= 1
   - `mkdir -p "{BUNDLES_DIR}" && git bundle create "{bundle_path}" "$START_SHA..HEAD" && git bundle verify "{bundle_path}"`
   - ⚠️ 必须逐字使用上面的绝对路径 "{bundle_path}"，严禁将路径中的 conversation-id 替换为当前子代理自身的 ID！
8. 若发现非阻断性的深层优化、边缘加固或排版细节，记入 `deferred_notes` 返回即可，不要过度发散。
9. 完成后通过 `finish` 返回 JSON（包含 `status`, `commit_sha`, `summary`, `touched_files`, `touches_ui`, `deferred_notes`）。
"""

    t0 = time.monotonic()
    wall_t0 = time.time()

    for attempt in (1, 2):
        worker = agent(
            prompt,
            schema=WORKER_SCHEMA,
            role=f"TDD {tid}",
            type_name="self",
            workspace="branch",
            model=model_tier,
        )

        async def _exec():
            return await worker

        async with git_lock:
            last_spawn_at[0] = time.monotonic()
        try:
            res = await with_budget(_exec, max_seconds=TICKET_TIMEOUT_SECS)
            dt = time.monotonic() - t0
            resolved_bundle = resolve_worker_bundle_path(
                tid,
                bundle_path,
                getattr(worker, "conversation_id", None),
                wall_t0,
            )
            return {
                "ok": True,
                "result": res,
                "duration_s": dt,
                "bundle_path": resolved_bundle,
            }
        except BudgetExceeded as e:
            dt = time.monotonic() - t0
            return {
                "ok": False,
                "error": f"BudgetExceeded ({TICKET_TIMEOUT_SECS}s): {e}",
                "duration_s": dt,
                "bundle_path": bundle_path,
            }
        except Exception as e:
            if attempt == 1 and is_worktree_replay_error(e):
                log(f"⚠️ 单票 `{tid}` worktree 初始化遇暂存竞态，等待 2s 后自动重试: {e}")
                async with git_lock:
                    pass
                await asyncio.sleep(2.0)
                continue
            dt = time.monotonic() - t0
            return {
                "ok": False,
                "error": f"WorkerError: {e}",
                "duration_s": dt,
                "bundle_path": bundle_path,
            }


def _extract_touched_rust_crates(changed_files: list[str]) -> list[str]:
    dirs: set[str] = set()
    for f in changed_files:
        norm = normalize_path(f)
        if norm.startswith("crates/"):
            parts = norm.split("/")
            if len(parts) >= 2 and parts[1]:
                dirs.add(parts[1])
    crates: set[str] = set()
    for d in sorted(dirs):
        cargo_toml = REPO_ROOT / "crates" / d / "Cargo.toml"
        if not cargo_toml.is_file():
            continue
        try:
            content = cargo_toml.read_text(encoding="utf-8", errors="replace")
        except Exception:
            continue
        m = re.search(r'^\s*name\s*=\s*"([^"]+)"', content, flags=re.MULTILINE)
        if m:
            crates.add(m.group(1))
    return sorted(crates)


def _extract_touched_swift_test_filters(changed_files: list[str]) -> list[str]:
    filters: set[str] = set()
    for f in changed_files:
        norm = normalize_path(f)
        if not (norm.startswith("apple/Tests/") and norm.endswith(".swift")):
            continue
        path = REPO_ROOT / norm
        if not path.is_file():
            continue
        try:
            content = path.read_text(encoding="utf-8", errors="replace")
        except Exception:
            continue
        file_syms: set[str] = set()
        for m in re.finditer(
            r"@Suite(?:\([^)]*\))?\s+(?:(?:public|internal|private|fileprivate|final|@MainActor)\s+)*(?:struct|class|actor|enum)\s+([A-Za-z_][A-Za-z0-9_]*)",
            content,
        ):
            file_syms.add(m.group(1))
        for m in re.finditer(
            r"\b(?:struct|class|actor|enum)\s+([A-Za-z_][A-Za-z0-9_]*Tests)\b",
            content,
        ):
            file_syms.add(m.group(1))
        if not file_syms:
            for m in re.finditer(r"@Test(?:\([^)]*\))?\s+func\s+([A-Za-z_][A-Za-z0-9_]*)", content):
                file_syms.add(m.group(1))
        filters.update(file_syms)
    return sorted(filters)


async def run_smart_incremental_gate(changed_files: list[str], tag: str) -> tuple[bool, str, str]:
    has_rust = any(
        f.startswith("crates/") or f in ("Cargo.toml", "Cargo.lock") for f in changed_files
    )
    has_swift = any(f.startswith("apple/") for f in changed_files)

    logs_out: list[str] = []
    rc_lines, out_lines, err_lines, _ = await run_cmd(
        ["bash", "scripts/check-file-lines.sh"],
        label=f"{tag} 文件行数红线检查",
    )
    logs_out.append(out_lines[-1500:] + "\n" + err_lines[-1500:])
    if rc_lines != 0:
        return (False, "line-check", "\n".join(logs_out))

    if not has_rust and not has_swift:
        return (True, "line-check", "\n".join(logs_out))

    desc_parts: list[str] = []

    if has_rust:
        touched_crates = _extract_touched_rust_crates(changed_files)
        rc_chk, out_chk, err_chk, _ = await run_build_cmd(
            ["cargo", "check", "--workspace", "--all-targets"],
            label=f"{tag} Rust 全仓编译检查",
        )
        logs_out.append(out_chk[-2000:] + "\n" + err_chk[-2000:])
        if rc_chk != 0:
            return (False, "rust-check", "\n".join(logs_out))

        if touched_crates:
            pkg_args: list[str] = []
            for c in touched_crates:
                pkg_args.extend(["-p", c])
            crates_label = ",".join(touched_crates)
            rc_t, out_t, err_t, _ = await run_build_cmd(
                ["cargo", "test", *pkg_args],
                label=f"{tag} Rust 定向单测 ({crates_label})",
            )
            logs_out.append(out_t[-3000:] + "\n" + err_t[-2000:])
            if rc_t != 0:
                return (False, f"rust-targeted({crates_label})", "\n".join(logs_out))
            rc_c, out_c, err_c, _ = await run_build_cmd(
                ["cargo", "clippy", *pkg_args, "--all-targets", "--", "-D", "warnings"],
                label=f"{tag} Rust 定向 Clippy ({crates_label})",
            )
            logs_out.append(out_c[-2000:] + "\n" + err_c[-2000:])
            if rc_c != 0:
                return (False, f"rust-targeted({crates_label})+clippy", "\n".join(logs_out))
            desc_parts.append(f"rust-targeted({crates_label})+clippy")
        else:
            rc_c, out_c, err_c, _ = await run_build_cmd(
                ["cargo", "clippy", "--workspace", "--all-targets", "--", "-D", "warnings"],
                label=f"{tag} Rust Clippy 检查",
            )
            logs_out.append(out_c[-2000:] + "\n" + err_c[-2000:])
            if rc_c != 0:
                return (False, "rust-workspace+clippy", "\n".join(logs_out))
            desc_parts.append("rust-workspace+clippy")

    if has_swift:
        swift_filters = _extract_touched_swift_test_filters(changed_files)
        rc_sb, out_sb, err_sb, _ = await run_build_cmd(
            [
                "swift",
                "build",
                "--package-path",
                "apple",
                "--build-tests",
                "--disable-index-store",
                "-debug-info-format",
                "none",
            ],
            label=f"{tag} Swift 全仓编译检查",
        )
        logs_out.append(out_sb[-2000:] + "\n" + err_sb[-2000:])
        if rc_sb != 0:
            return (False, "swift-build", "\n".join(logs_out))

        if swift_filters:
            filter_regex = "|".join(re.escape(sym) for sym in swift_filters)
            rc_st, out_st, err_st, _ = await run_build_cmd(
                [
                    "swift",
                    "test",
                    "--package-path",
                    "apple",
                    "--skip-build",
                    "--disable-xctest",
                    "--disable-index-store",
                    "-debug-info-format",
                    "none",
                    "--filter",
                    filter_regex,
                ],
                label=f"{tag} Swift 定向单测 ({len(swift_filters)} 项)",
            )
            logs_out.append(out_st[-3000:] + "\n" + err_st[-2000:])
            if rc_st != 0:
                return (False, f"swift-targeted({len(swift_filters)})", "\n".join(logs_out))
            desc_parts.append(f"swift-targeted({len(swift_filters)})")
        else:
            desc_parts.append("swift-build")

    gate_desc = "+".join(desc_parts) if desc_parts else "line-check"
    return (True, gate_desc, "\n".join(logs_out))


FIX_SCHEMA = {
    "type": "object",
    "properties": {
        "fixed": {"type": "boolean"},
        "summary": {"type": "string"},
        "deferred_notes": {"type": "array", "items": {"type": "string"}},
    },
    "required": ["fixed", "summary"],
}


async def run_opportunistic_fix(ticket: dict, failure_context: str, role_suffix: str) -> dict:
    prompt = f"""你是 Plume Mail 合并集成顺手修复工程师（最多 1 轮修复）。

当前在主演化分支工作区中合入单票 `{ticket['id']}`（{ticket['title']}）时遇到问题：
```text
{failure_context[-5000:]}
```

【任务要求】
1. 直接在当前工作区最小化修复冲突/编译错误/单测失败/clippy 告警或文件行数超标。
2. 严守硬性技术红线：零三方 Swift 依赖、`#![forbid(unsafe_code)]`、文件行数红线（`bash scripts/check-file-lines.sh` 必须通过）。
3. **不要执行 `git commit` 或 `git push`**，只需修复代码并确保工作区修改完整（主控会重新跑门禁并统一提交）。
4. 若发现非阻断性的后续优化细节，放入 `deferred_notes`，不要扩大改动面。
5. 完成后通过 `finish` 返回 JSON。
"""

    async def _exec():
        return await agent(
            prompt,
            schema=FIX_SCHEMA,
            role=f"Fix {ticket['id']} ({role_suffix})",
            type_name="self",
            workspace="inherit",
            model="inherit",
        )

    try:
        return await with_budget(_exec, max_seconds=FIX_TIMEOUT_SECS)
    except BudgetExceeded as e:
        return {"fixed": False, "summary": f"Fix BudgetExceeded: {e}", "deferred_notes": []}
    except Exception as e:
        return {"fixed": False, "summary": f"Fix Error: {e}", "deferred_notes": []}


UI_QA_SCHEMA = {
    "type": "object",
    "properties": {
        "verdict": {"type": "string", "enum": ["PASS", "MINOR", "SEVERE"]},
        "scores_summary": {"type": "string"},
        "minor_issues": {"type": "array", "items": {"type": "string"}},
        "severe_issues": {"type": "array", "items": {"type": "string"}},
        "suspect_ticket_ids": {"type": "array", "items": {"type": "string"}},
    },
    "required": ["verdict", "scores_summary"],
}


async def run_batch_ui_qa(state: dict, batch_idx: int) -> str:
    recent_ui = list(state.get("recent_ui_tickets", []))
    if not recent_ui:
        state["ui_since_last_qa"] = 0
        return "无待检 UI 票"

    if await is_screen_locked():
        log(f"🔒 检测到锁屏，将 {len(recent_ui)} 张 UI 票延迟至 UI_QA_DEFERRED（不判缺陷不回滚）")
        existing_ids = {d.get("id") for d in state.get("ui_qa_deferred", [])}
        for t in recent_ui:
            if t["id"] not in existing_ids:
                state["ui_qa_deferred"].append(
                    {
                        "id": t["id"],
                        "title": t["title"],
                        "commit_sha": t.get("commit_sha", ""),
                        "views": t.get("ui_qa_views", []),
                        "reason": "screen_locked",
                    }
                )
        state["ui_since_last_qa"] = 0
        state["recent_ui_tickets"] = []
        await save_and_commit_ledger(state, f"docs(ledger): 锁屏延迟批量 UI QA (batch {batch_idx})")
        return f"已锁屏延迟 ({len(recent_ui)} 票入 UI_QA_DEFERRED)"

    rc_b, _, err_b, dt_b = await run_build_cmd(
        ["bash", "scripts/build-macos-app.sh", "--fast", "--install"],
        label=f"批量 UI 快检 #{batch_idx} 构建 (--fast --install)",
    )
    if rc_b != 0:
        msg = f"build-macos-app.sh --fast --install 失败 ({dt_b:.1f}s): {err_b[-400:]}"
        log(f"⚠️ {msg}")
        state["closing_cleanup_queue"].append(f"[UI QA Batch #{batch_idx}] {msg}")
        state["ui_since_last_qa"] = 0
        state["recent_ui_tickets"] = []
        await save_and_commit_ledger(state, f"docs(ledger): 记录批量 UI 构建异常挂账 (batch {batch_idx})")
        return f"构建异常已挂账 ({dt_b:.1f}s)"

    shot_dir = QA_SHOTS_DIR / f"batch_{batch_idx}"
    shot_dir.mkdir(parents=True, exist_ok=True)
    tickets_desc = json.dumps(recent_ui, ensure_ascii=False, indent=2)

    def _build_qa_prompt(extra_reminder: str = "") -> str:
        return f"""你是 Plume Mail Zero-Hijack 视觉快检工程师（Batch #{batch_idx}）。{extra_reminder}

本批待抽检的 UI 功能票：
{tickets_desc}

【Zero-Hijack 纯后台抓取与评分规范（严禁切前台或移动光标）】
1. 创建临时 `PLUME_HOME=$(mktemp -d)`，直接启动 `"/Applications/Plume Mail.app/Contents/MacOS/PlumeApp"` 传入 `--demo` 与针对上述功能的 2–4 组代表性路由参数（覆盖中/英文、深/浅色及关键 `--view` / `--open-settings` 视图）。
2. 通过 `peekaboo window list --pid "$APP_PID" --json` 获取窗口 ID，使用：
   `peekaboo see --no-elements --pid "$APP_PID" --window-id "$WIN_ID" --path "{shot_dir}/<name>.png"`
   抓取 2–4 张截图。
3. 对每张截图执行：
   `python3 ~/.agents/skills/decision-gate/scripts/decide.py gate -i <png> --preset ui-qa`
   记录每张图的 verdict、visual_craft 分数与 exit_code。
4. **必须彻底清理**：退出前 kill 掉你启动的隔离 `APP_PID` 及其对应临时 `plume-daemon`，并 `rm -rf "$PLUME_HOME"`。
5. 判定标准：
   - 全部 PASS 或仅轻微视觉微瑕且无崩溃/遮挡/错位 → `PASS`（或将可优化细节写入 `minor_issues` 返回 `MINOR`）；
   - 仅当出现崩溃、白屏、严重遮挡不可用或明显文字裁切时 → `SEVERE`，并在 `suspect_ticket_ids` 指明嫌疑票 ID。
6. **必须调用 `finish` 工具返回严格符合 schema 的 JSON，严禁以纯文本结束。**
"""

    async def _run_qa(extra_reminder: str = ""):
        return await agent(
            _build_qa_prompt(extra_reminder),
            schema=UI_QA_SCHEMA,
            role=f"UI Spot QA #{batch_idx}",
            type_name="self",
            workspace="inherit",
            model="inherit",
        )

    qa_res: dict | None = None
    for attempt in (1, 2):
        reminder = (
            ""
            if attempt == 1
            else "\n【重试提醒】上一轮因未调用 finish 失败，请务必在完成评分和清理后调用 finish 工具返回 JSON。"
        )
        try:
            qa_res = await with_budget(lambda: _run_qa(reminder), max_seconds=600)
            break
        except BudgetExceeded as e:
            qa_res = {
                "verdict": "MINOR",
                "scores_summary": f"UI QA 超时跳过: {e}",
                "minor_issues": [f"UI QA Batch #{batch_idx} 超时，转收官补验"],
            }
            break
        except Exception as e:
            if attempt == 1 and "without calling finish" in str(e).lower():
                log(f"⚠️ 批量 UI 快检 #{batch_idx} 未调用 finish，自动重试 1 次...")
                continue
            qa_res = {
                "verdict": "MINOR",
                "scores_summary": f"UI QA 异常跳过: {e}",
                "minor_issues": [f"UI QA Batch #{batch_idx} 异常: {e}"],
            }
            break

    assert qa_res is not None
    verdict = qa_res.get("verdict", "PASS")
    summary = qa_res.get("scores_summary", "")

    if verdict in ("MINOR", "SEVERE"):
        issues_blob = json.dumps(
            {
                "verdict": verdict,
                "scores_summary": summary,
                "minor_issues": qa_res.get("minor_issues", []),
                "severe_issues": qa_res.get("severe_issues", []),
                "suspect_ticket_ids": qa_res.get("suspect_ticket_ids", []),
            },
            ensure_ascii=False,
            indent=2,
        )
        fix_prompt = f"""你是 Plume Mail UI 快检顺手修复工程师（最多 1 轮修复）。

Zero-Hijack 视觉快检发现以下问题：
{issues_blob}

请尽量修复明显视觉/布局缺陷（不引入三方依赖、不超文件行数红线），运行 `swift build --package-path apple --build-tests --disable-index-store`（如改动测试文件再附加定向 `swift test --filter`）验证通过，但不要 `git commit`（主控统一提交）。非阻断的微小打磨可写入 `deferred_notes`。
"""

        async def _run_ui_fix():
            return await agent(
                fix_prompt,
                schema=FIX_SCHEMA,
                role=f"UI Spot Fix #{batch_idx}",
                type_name="self",
                workspace="inherit",
                model="inherit",
            )

        try:
            fix_res = await with_budget(_run_ui_fix, max_seconds=FIX_TIMEOUT_SECS)
        except BudgetExceeded as e:
            fix_res = {"fixed": False, "summary": f"UI fix timeout: {e}", "deferred_notes": []}
        except Exception as e:
            fix_res = {"fixed": False, "summary": f"UI fix error: {e}", "deferred_notes": []}

        for note in fix_res.get("deferred_notes", []) or []:
            if note and note not in state["closing_cleanup_queue"]:
                state["closing_cleanup_queue"].append(f"[UI QA #{batch_idx}] {note}")

        changed = await git_changed_files()
        if changed:
            ok_g, _, _ = await run_smart_incremental_gate(changed, f"UI Fix #{batch_idx}")
            if ok_g:
                await run_cmd(["git", "add", "-A"])
                await run_cmd(
                    ["git", "commit", "-m", f"fix(ui): 批量视觉快检 #{batch_idx} 顺手修复"]
                )
                rc_rb, _, _, _ = await run_build_cmd(
                    ["bash", "scripts/build-macos-app.sh", "--fast", "--install"],
                    label=f"UI Fix #{batch_idx} 重新构建",
                )
                if rc_rb == 0 and verdict == "SEVERE":
                    try:
                        recheck = await with_budget(_run_qa, max_seconds=420)
                        verdict = recheck.get("verdict", verdict)
                        summary = f"顺手修后复检: {recheck.get('scores_summary', '')}"
                    except Exception:
                        pass
            else:
                await run_cmd(["git", "checkout", "--", "."])
                await run_cmd(["git", "clean", "-fd"])

        for mi in qa_res.get("minor_issues", []) or []:
            entry = f"[UI QA #{batch_idx}] {mi}"
            if entry not in state["closing_cleanup_queue"]:
                state["closing_cleanup_queue"].append(entry)

        if verdict == "SEVERE":
            suspects = qa_res.get("suspect_ticket_ids", []) or []
            reverted_ids: list[str] = []
            for sid in suspects:
                match = next((t for t in reversed(recent_ui) if t["id"] == sid), None)
                if match and match.get("commit_sha"):
                    rc_rev, _, _, _ = await run_cmd(
                        ["git", "revert", "--no-edit", match["commit_sha"]],
                        label=f"单票回滚 {sid}",
                    )
                    if rc_rev == 0:
                        reverted_ids.append(sid)
                        state["delivered"] = [
                            d for d in state["delivered"] if d.get("id") != sid
                        ]
                        state["blacklist"].append(
                            {
                                "id": sid,
                                "title": match.get("title", sid),
                                "reason": f"严重 UI 缺陷且 1 轮顺手修复未解决: {summary[:160]}",
                                "at": now_iso(),
                            }
                        )
                    else:
                        await run_cmd(["git", "revert", "--abort"])
                        state["closing_cleanup_queue"].append(
                            f"[SEVERE UI #{batch_idx}] {sid} revert 冲突，需收官前向修复: {summary[:160]}"
                        )
            if reverted_ids:
                await run_build_cmd(["bash", "scripts/test-all.sh"], label="单票回滚后验证")
                summary = f"SEVERE 已单票回滚 {reverted_ids}: {summary}"

    state["ui_since_last_qa"] = 0
    state["recent_ui_tickets"] = []
    await save_and_commit_ledger(state, f"docs(ledger): 记录批量 UI 快检 #{batch_idx} 结果")
    return f"{verdict}: {summary[:180]}"


def emit_round_report(
    state: dict,
    items: list[dict],
    active_meta: dict,
    backlog: list[dict],
    visual_qa_note: str,
    kind: str = "round",
    extra_md: str | None = None,
) -> None:
    state["last_completed_round"] = int(state.get("last_completed_round", 0)) + 1
    rnum = state["last_completed_round"]
    now_t = time.monotonic()

    active_desc = [
        f"`{m['ticket']['id']}` ({now_t - m['started_at']:.0f}s)"
        for m in active_meta.values()
    ]
    backlog_desc = [f"`{t['id']}`" for t in backlog]

    header = (
        f"📊 【第 {rnum} 轮进化汇报】"
        if kind == "round"
        else (
            f"📊 【第 {rnum} 轮（收官前余量）进化汇报】"
            if kind == "partial"
            else f"🏁 【持续进化与收官清零最终汇报 (R{rnum})】"
        )
    )
    lines = [header, ""]
    if items:
        lines.append("### 本轮交付")
        for it in items:
            lines.append(
                f"- `{it['id']}` — **{it['title']}** "
                f"(`{str(it.get('commit_sha', ''))[:8]}` | {it.get('duration', '?')} | 门禁: `{it.get('gate', '?')}`)"
            )
        lines.append("")
    if visual_qa_note:
        lines.append(f"- **视觉快检**：{visual_qa_note}")
    lines.append(
        f"- **累计进度**：已交付 `{len(state.get('delivered', []))}` 票 | "
        f"黑名单 `{len(state.get('blacklist', []))}` | "
        f"待清零挂账 `{len(state.get('closing_cleanup_queue', []))}` | "
        f"延迟 UI QA `{len(state.get('ui_qa_deferred', []))}`"
    )
    if kind != "final":
        lines.append(
            f"- **当前并发槽位 ({len(active_desc)}/{MAX_CONCURRENCY})**："
            f"{', '.join(active_desc) if active_desc else '（空闲）'}"
        )
        lines.append(
            f"- **待办队列 ({len(backlog_desc)})**："
            f"{', '.join(backlog_desc) if backlog_desc else '（后台预规划中）'}"
        )
    if extra_md:
        lines.extend(["", extra_md.strip()])

    report_md = "\n".join(lines)
    log(report_md)

    state.setdefault("rounds", []).append(
        {
            "round": rnum,
            "kind": kind,
            "count": len(items),
            "visual_qa": visual_qa_note,
            "delivered_total": len(state.get("delivered", [])),
            "at": now_iso(),
        }
    )

    feed_record = {
        "round": rnum,
        "kind": kind,
        "timestamp": now_iso(),
        "delivered_total": len(state.get("delivered", [])),
        "blacklist_total": len(state.get("blacklist", [])),
        "cleanup_queue_total": len(state.get("closing_cleanup_queue", [])),
        "ui_deferred_total": len(state.get("ui_qa_deferred", [])),
        "active_slots": active_desc,
        "backlog": backlog_desc,
        "items": items,
        "visual_qa": visual_qa_note,
        "markdown": report_md,
    }
    with PROGRESS_FEED.open("a", encoding="utf-8") as f:
        f.write(json.dumps(feed_record, ensure_ascii=False) + "\n")
    LATEST_REPORT.write_text(report_md + "\n", encoding="utf-8")

    notify_macos(
        "Plume Mail 持续进化",
        f"第 {rnum} 轮完成" if kind != "final" else "全仓收官清零完成",
        f"累计交付 {len(state.get('delivered', []))} 票 | 挂账 {len(state.get('closing_cleanup_queue', []))} 项",
    )


async def integrate_finished_worker(
    ticket: dict,
    outcome: dict,
    state: dict,
    git_lock: asyncio.Lock,
    last_spawn_at: list[float],
    batch_qa_counter: list[int],
    last_qa_note: list[str],
    active_meta: dict,
    backlog: list[dict],
    planner_running: bool,
) -> None:
    tid = ticket["id"]
    dur_str = f"{outcome.get('duration_s', 0.0):.1f}s"

    # Wait briefly after any fresh workspace="branch" spawn so worktree creation
    # completes on a clean main repo before we stage a squash merge.
    since_spawn = time.monotonic() - last_spawn_at[0]
    if last_spawn_at[0] > 0 and since_spawn < SPAWN_QUIET_WINDOW_SECS:
        await asyncio.sleep(SPAWN_QUIET_WINDOW_SECS - since_spawn)

    async with git_lock:
        pre_merge_sha = await git_head()

        if not outcome.get("ok"):
            reason = outcome.get("error", "unknown worker failure")
            log(f"❌ 单票 `{tid}` 执行失败（隔离黑名单，不影响其他槽位）: {reason}")
            state["blacklist"].append(
                {"id": tid, "title": ticket["title"], "reason": reason[:240], "at": now_iso()}
            )
            await save_and_commit_ledger(state, f"docs(ledger): 单票 {tid} 失败记入黑名单")
            return

        wres = outcome["result"]
        bundle_path: Path = outcome["bundle_path"]
        if wres.get("status") != "done" or not bundle_path.exists() or bundle_path.stat().st_size == 0:
            reason = (
                f"Worker status={wres.get('status')} 或 bundle 缺失/为空: {wres.get('summary', '')}"
            )
            log(f"❌ 单票 `{tid}` 未产出有效 bundle: {reason}")
            state["blacklist"].append(
                {"id": tid, "title": ticket["title"], "reason": reason[:240], "at": now_iso()}
            )
            await save_and_commit_ledger(state, f"docs(ledger): 单票 {tid} 无有效交付物记入黑名单")
            return

        tmp_ref = f"refs/tmp/ticket-{sanitize_slug(tid)}"
        fix_used = False
        deferred_notes = list(wres.get("deferred_notes", []) or [])

        try:
            rc_f, _, err_f, _ = await run_cmd(
                ["git", "fetch", str(bundle_path), f"HEAD:{tmp_ref}"],
                label=f"拉取 {tid} bundle",
            )
            if rc_f != 0:
                raise RuntimeError(f"git fetch bundle failed: {err_f[-500:]}")

            rc_m, out_m, err_m, _ = await run_cmd(
                ["git", "merge", "--squash", tmp_ref],
                label=f"流式合并 {tid}",
            )
            if rc_m != 0:
                fix_used = True
                log(f"⚠️ `{tid}` 合并冲突，启动 1 轮顺手修复...")
                fix_res = await run_opportunistic_fix(
                    ticket, f"Merge conflict:\n{out_m}\n{err_m}", "merge-conflict"
                )
                deferred_notes.extend(fix_res.get("deferred_notes", []) or [])

            changed = await git_changed_files()
            if not changed:
                raise RuntimeError("合并后无任何文件变更")

            ok_gate, gate_desc, gate_log = await run_smart_incremental_gate(changed, tid)
            if not ok_gate and not fix_used:
                fix_used = True
                log(f"⚠️ `{tid}` 增量门禁 ({gate_desc}) 失败，启动 1 轮顺手修复...")
                fix_res = await run_opportunistic_fix(ticket, gate_log, "gate-fix")
                deferred_notes.extend(fix_res.get("deferred_notes", []) or [])
                changed = await git_changed_files()
                ok_gate, gate_desc, gate_log = await run_smart_incremental_gate(
                    changed, f"{tid}-recheck"
                )

            if not ok_gate:
                raise RuntimeError(f"增量门禁 ({gate_desc}) 在顺手修复后仍失败:\n{gate_log[-1000:]}")

            await run_cmd(["git", "add", "-A"])
            prefix = "refactor(cleanup)" if ticket.get("is_cleanup") else f"feat({ticket['slug']})"
            rc_c, _, err_c, _ = await run_cmd(
                ["git", "commit", "-m", f"{prefix}: {ticket['title']}"],
                label=f"提交 {tid}",
            )
            if rc_c != 0:
                raise RuntimeError(f"git commit failed: {err_c[-500:]}")

            commit_sha = await git_head()
            touches_ui = bool(ticket.get("touches_ui")) or bool(wres.get("touches_ui")) or any(
                f.startswith("apple/Sources/PlumeApp/") for f in changed
            )

            delivered_entry = {
                "id": tid,
                "slug": ticket["slug"],
                "title": ticket["title"],
                "commit_sha": commit_sha,
                "gate": gate_desc,
                "duration": dur_str,
                "touches_ui": touches_ui,
                "summary": wres.get("summary", ""),
                "ui_qa_views": ticket.get("ui_qa_views", []),
            }
            state["delivered"].append(delivered_entry)
            state["pending_round_items"].append(delivered_entry)

            for note in deferred_notes:
                n = str(note or "").strip()
                if n:
                    tagged = f"[{tid}] {n}"
                    if tagged not in state["closing_cleanup_queue"]:
                        state["closing_cleanup_queue"].append(tagged)

            if ticket.get("is_cleanup"):
                targets = [str(x).strip() for x in (ticket.get("cleanup_targets") or []) if x]
                if targets:
                    state["closing_cleanup_queue"] = [
                        item
                        for item in state["closing_cleanup_queue"]
                        if not any(tgt in item for tgt in targets)
                    ]
                state["cleanup_batches_done"] = int(state.get("cleanup_batches_done", 0)) + 1

            if touches_ui:
                state["ui_since_last_qa"] = int(state.get("ui_since_last_qa", 0)) + 1
                state.setdefault("recent_ui_tickets", []).append(delivered_entry)

            log(
                f"🎉 单票 `{tid}` 已流式合入 `{commit_sha[:8]}` "
                f"(耗时 {dur_str} | 门禁 {gate_desc} | 累计交付 {len(state['delivered'])})"
            )

            await save_and_commit_ledger(state, f"docs(ledger): 记录交付 {tid}")

            if int(state.get("ui_since_last_qa", 0)) >= UI_QA_BATCH_THRESHOLD:
                batch_qa_counter[0] += 1
                qa_note = await run_batch_ui_qa(state, batch_qa_counter[0])
                last_qa_note[0] = qa_note

            while len(state.get("pending_round_items", [])) >= ROUND_SIZE:
                round_items = state["pending_round_items"][:ROUND_SIZE]
                state["pending_round_items"] = state["pending_round_items"][ROUND_SIZE:]
                emit_round_report(
                    state,
                    round_items,
                    active_meta,
                    backlog,
                    last_qa_note[0],
                    kind="round",
                )
                await save_and_commit_ledger(
                    state, f"docs(ledger): 更新第 {state['last_completed_round']} 轮进化汇报"
                )

        except Exception as e:
            log(f"🔙 单票 `{tid}` 集成失败，精准隔离回滚到 `{pre_merge_sha[:8]}`: {e}")
            await run_cmd(["git", "reset", "--hard", pre_merge_sha])
            await run_cmd(["git", "clean", "-fd"])
            state["blacklist"].append(
                {"id": tid, "title": ticket["title"], "reason": str(e)[:260], "at": now_iso()}
            )
            await save_and_commit_ledger(state, f"docs(ledger): 隔离回滚 {tid} 并记入黑名单")
        finally:
            await run_cmd(["git", "update-ref", "-d", tmp_ref])
            write_state_snapshot(state, active_meta, backlog, planner_running)


AUDIT_SCHEMA = {
    "type": "object",
    "properties": {
        "clean": {"type": "boolean"},
        "summary": {"type": "string"},
        "findings": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "severity": {"type": "string", "enum": ["blocking", "major", "minor"]},
                    "title": {"type": "string"},
                    "files": {"type": "array", "items": {"type": "string"}},
                    "details": {"type": "string"},
                    "suspect_ticket_id": {"type": "string"},
                },
                "required": ["severity", "title", "details"],
            },
        },
    },
    "required": ["clean", "summary", "findings"],
}


async def run_closing_phase(state: dict, stop_reason: str) -> None:
    phase("收官清零与全量 Release 门禁")
    log(f"🛑 进入收官阶段，停止原因：{stop_reason}")

    if state.get("pending_round_items"):
        rem = list(state["pending_round_items"])
        state["pending_round_items"] = []
        emit_round_report(state, rem, {}, [], "收官前余量补发", kind="partial")
        await save_and_commit_ledger(state, "docs(ledger): 补发收官前余量轮次汇报")

    STOP_FILE.unlink(missing_ok=True)
    closing_notes: list[str] = []

    if state.get("ui_qa_deferred") and not await is_screen_locked():
        log(f"🖼️ 开始补验 {len(state['ui_qa_deferred'])} 项延迟 UI QA（最多 3 轮视觉爬山）...")
        rc_b, _, _, _ = await run_build_cmd(
            ["bash", "scripts/build-macos-app.sh", "--fast", "--install"],
            label="收官延迟 UI QA 预构建",
        )
        if rc_b == 0:
            deferred_json = json.dumps(state["ui_qa_deferred"], ensure_ascii=False, indent=2)
            for r in range(1, 4):
                shot_dir = QA_SHOTS_DIR / f"closing_deferred_r{r}"
                shot_dir.mkdir(parents=True, exist_ok=True)
                p = f"""你是 Plume Mail 收官延迟 UI QA 视觉爬山工程师（第 {r}/3 轮）。
请对以下延迟验证的 UI 票执行 Zero-Hijack 后台截图（`PLUME_HOME=$(mktemp -d)` + `PlumeApp --demo` + `peekaboo`）与 `decision-gate` (`ui-qa`) 评分，并在退出前彻底清理临时进程和目录：
{deferred_json}
截图保存至 `{shot_dir}`。必须调用 `finish` 返回结构化 JSON。"""

                async def _qa_def():
                    return await agent(
                        p,
                        schema=UI_QA_SCHEMA,
                        role=f"Closing UI QA R{r}",
                        type_name="self",
                        workspace="inherit",
                        model="inherit",
                    )

                try:
                    res = await with_budget(_qa_def, max_seconds=600)
                except Exception as e:
                    closing_notes.append(f"延迟 UI QA R{r} 异常: {e}")
                    break

                if res.get("verdict") == "PASS":
                    closing_notes.append(f"延迟 UI QA R{r} 全部通过: {res.get('scores_summary', '')}")
                    state["ui_qa_deferred"] = []
                    break
                else:
                    fix_p = f"""修复收官延迟 UI QA 第 {r} 轮发现的视觉问题：
{json.dumps(res, ensure_ascii=False, indent=2)}
修复后跑 `swift build --package-path apple --build-tests --disable-index-store`（如改动测试文件再附加定向 `swift test --filter`）验证，不要 git commit。"""

                    async def _fix_def():
                        return await agent(
                            fix_p,
                            schema=FIX_SCHEMA,
                            role=f"Closing UI Fix R{r}",
                            type_name="self",
                            workspace="inherit",
                            model="inherit",
                        )

                    try:
                        await with_budget(_fix_def, max_seconds=FIX_TIMEOUT_SECS)
                    except Exception:
                        pass
                    if await git_changed_files():
                        ok_g, _, _ = await run_smart_incremental_gate(
                            await git_changed_files(), f"Closing UI Fix R{r}"
                        )
                        if ok_g:
                            await run_cmd(["git", "add", "-A"])
                            await run_cmd(
                                ["git", "commit", "-m", f"fix(ui): 收官延迟 UI QA 第 {r} 轮视觉修复"]
                            )
                            await run_build_cmd(
                                ["bash", "scripts/build-macos-app.sh", "--fast", "--install"],
                                label=f"收官 UI 修复第 {r} 轮重构建",
                            )
                    if r == 3:
                        closing_notes.append(
                            f"延迟 UI QA 3 轮爬山结束: {res.get('scores_summary', '')}"
                        )
                        state["ui_qa_deferred"] = []
    elif state.get("ui_qa_deferred"):
        closing_notes.append(
            f"收官时仍处于锁屏状态，保留 {len(state['ui_qa_deferred'])} 项 UI_QA_DEFERRED 待解锁复验"
        )

    all_clean = False

    async def _run_audit(round_label: str) -> dict:
        _, diff_stat, _, _ = await run_cmd(["git", "diff", "--stat", "main..HEAD"])
        _, log_out, _, _ = await run_cmd(["git", "log", "--oneline", "main..HEAD"])
        queue_json = json.dumps(state.get("closing_cleanup_queue", []), ensure_ascii=False, indent=2)
        audit_prompt = f"""你是 Plume Mail 收官独立终审架构师（{round_label}，严格只读，禁止写文件或提交）。

请基于 `main..HEAD` 全量改动与 `CLOSING_CLEANUP_QUEUE`，系统审计以下维度：
1. 边界条件、并发/竞态、资源泄漏、错误处理与安全护栏；
2. 遗留 `TODO`/`FIXME`、假按钮、未接线逻辑；
3. EN / ZH-Hans 双语键 100% 对齐与 `--demo` 夹具一致性；
4. 文件行数红线（`bash scripts/check-file-lines.sh`）、Rust `#![forbid(unsafe_code)]`、零三方 Swift 依赖；
5. 核心与边界单元测试覆盖。

## `git log --oneline main..HEAD`
```text
{log_out.strip()}
```

## `git diff --stat main..HEAD`
```text
{diff_stat.strip()}
```

## 当前 `CLOSING_CLEANUP_QUEUE`
{queue_json}

只报告真实可复现的代码缺陷或未消化的挂账项（不要吹毛求疵编造问题）。若全仓干净且挂账已清零，返回 `clean: true, findings: []`。"""

        async def _exec():
            return await agent(
                audit_prompt,
                schema=AUDIT_SCHEMA,
                role=f"Closing Audit ({round_label})",
                type_name="self",
                workspace="branch",
                model="inherit",
            )

        return await with_budget(_exec, max_seconds=AUDIT_TIMEOUT_SECS)

    for cycle in range(1, 4):
        try:
            audit_res = await _run_audit(f"第 {cycle}/3 轮审计")
        except Exception as e:
            closing_notes.append(f"收官审计第 {cycle} 轮异常: {e}")
            break
        findings = audit_res.get("findings", []) or []
        if audit_res.get("clean") and not findings and not state.get("closing_cleanup_queue"):
            all_clean = True
            closing_notes.append(f"收官第 {cycle} 轮全仓审计零问题清零通过")
            break

        log(
            f"🔧 收官第 {cycle}/3 轮检出 {len(findings)} 项问题 + "
            f"{len(state.get('closing_cleanup_queue', []))} 项挂账，启动集中修复..."
        )
        fix_prompt = f"""你是 Plume Mail 收官集中清零修复工程师（第 {cycle}/3 轮修复）。

请一次性解决以下审计发现与 `CLOSING_CLEANUP_QUEUE` 全部条目，并补齐必要的回归测试：

## 审计发现
{json.dumps(findings, ensure_ascii=False, indent=2)}

## CLOSING_CLEANUP_QUEUE
{json.dumps(state.get('closing_cleanup_queue', []), ensure_ascii=False, indent=2)}

【要求】
1. 严格遵守零三方 Swift 依赖、`#![forbid(unsafe_code)]` 与文件行数红线；
2. 修复后运行 `bash scripts/test-all.sh && cargo clippy --workspace --all-targets -- -D warnings` 确认全绿；
3. 不要执行 `git commit`（主控统一提交）。"""

        async def _exec_fix():
            return await agent(
                fix_prompt,
                schema=FIX_SCHEMA,
                role=f"Closing Fix R{cycle}",
                type_name="self",
                workspace="inherit",
                model="inherit",
            )

        try:
            await with_budget(_exec_fix, max_seconds=CLOSING_FIX_TIMEOUT_SECS)
        except Exception as e:
            log(f"⚠️ 收官修复第 {cycle} 轮异常: {e}")

        if await git_changed_files():
            rc_t, _, _, _ = await run_build_cmd(
                ["bash", "scripts/test-all.sh"], label=f"收官修复第 {cycle} 轮全量单测"
            )
            rc_c, _, _, _ = await run_build_cmd(
                ["cargo", "clippy", "--workspace", "--all-targets", "--", "-D", "warnings"],
                label=f"收官修复第 {cycle} 轮 Clippy",
            )
            if rc_t == 0 and rc_c == 0:
                await run_cmd(["git", "add", "-A"])
                await run_cmd(
                    ["git", "commit", "-m", f"fix(closing): 收官终审第 {cycle} 轮全仓清零修复与回归测试"]
                )
                state["closing_cleanup_queue"] = []
                closing_notes.append(f"收官第 {cycle} 轮修复并验证通过（检出 {len(findings)} 项）")
            else:
                closing_notes.append(f"收官第 {cycle} 轮修复门禁未过，留待下一轮继续收口")

    if not all_clean:
        try:
            final_audit = await _run_audit("第 4 轮最终复验")
            blocking = [
                f
                for f in (final_audit.get("findings", []) or [])
                if f.get("severity") in ("blocking", "major")
            ]
            if final_audit.get("clean") or not blocking:
                closing_notes.append("收官第 4 轮最终复验通过（无阻断缺陷）")
            else:
                log(f"⚠️ 第 4 轮最终复验仍有 {len(blocking)} 项无法根治缺陷，执行精准单票剥离或定向收口...")
                culprit_ids = sorted(
                    {f.get("suspect_ticket_id") for f in blocking if f.get("suspect_ticket_id")}
                )
                revert_conflicted = False
                for cid in culprit_ids:
                    match = next(
                        (d for d in reversed(state.get("delivered", [])) if d.get("id") == cid),
                        None,
                    )
                    if match and match.get("commit_sha"):
                        rc_rev, _, _, _ = await run_cmd(
                            ["git", "revert", "--no-edit", match["commit_sha"]],
                            label=f"收官精准剥离 {cid}",
                        )
                        if rc_rev == 0:
                            state["delivered"] = [
                                d for d in state["delivered"] if d.get("id") != cid
                            ]
                            state["blacklist"].append(
                                {
                                    "id": cid,
                                    "title": match.get("title", cid),
                                    "reason": "第 4 轮收官复验仍存在无法根治阻断缺陷，已精准剥离",
                                    "at": now_iso(),
                                }
                            )
                            closing_notes.append(f"第 4 轮复验精准剥离单票 `{cid}`")
                        else:
                            await run_cmd(["git", "revert", "--abort"])
                            revert_conflicted = True
                if revert_conflicted or not culprit_ids:
                    ff_prompt = f"""你是 Plume Mail 最终定向前向修复工程师。
第 4 轮复验遗留以下阻断问题（无法干净 revert 或跨票耦合），请做最小、最稳妥的定向前向修复收口并通过 `bash scripts/test-all.sh && cargo clippy --workspace --all-targets -- -D warnings`（不要 git commit）：
{json.dumps(blocking, ensure_ascii=False, indent=2)}"""

                    async def _ff():
                        return await agent(
                            ff_prompt,
                            schema=FIX_SCHEMA,
                            role="Closing Final Forward-Fix",
                            type_name="self",
                            workspace="inherit",
                            model="inherit",
                        )

                    try:
                        await with_budget(_ff, max_seconds=FIX_TIMEOUT_SECS)
                        if await git_changed_files():
                            await run_cmd(["git", "add", "-A"])
                            await run_cmd(
                                ["git", "commit", "-m", "fix(closing): 第 4 轮复验最终定向前向修复收口"]
                            )
                            closing_notes.append("已完成第 4 轮复验最终定向前向修复收口")
                    except Exception as e:
                        closing_notes.append(f"最终定向修复异常: {e}")
        except Exception as e:
            closing_notes.append(f"第 4 轮最终复验异常: {e}")

    locked_now = await is_screen_locked()
    delivered_summary_json = json.dumps(
        [{"id": d["id"], "title": d["title"], "summary": d.get("summary", "")} for d in state.get("delivered", [])],
        ensure_ascii=False,
        indent=2,
    )
    doc_prompt = f"""你是 Plume Mail 文档与视觉同步工程师。
请根据本周期新增交付功能，同步更新 `README.md` 与 `README_zh.md` 的新特性、快捷键与 CLI/MCP 说明（保持原有风格与双语一致）。
锁屏状态: `{locked_now}`。
- 若未锁屏且主界面有明显可见新特性，可先 `bash scripts/build-macos-app.sh --fast --install` 后使用 Zero-Hijack（`PLUME_HOME=$(mktemp -d)` + `PlumeApp --demo` + `peekaboo` + `decision-gate` `ui-qa`）按需刷新 `docs/assets/` 下深浅色主图并彻底清理临时进程/目录；若无必要则保持原图。
- 不要执行 `git commit`（主控统一提交）。

本周期已交付清单：
{delivered_summary_json}
"""

    async def _doc_sync():
        return await agent(
            doc_prompt,
            schema=FIX_SCHEMA,
            role="Closing Docs & Screenshots Sync",
            type_name="self",
            workspace="inherit",
            model="inherit",
        )

    try:
        doc_res = await with_budget(_doc_sync, max_seconds=600)
        if await git_changed_files():
            await run_cmd(["git", "add", "-A"])
            await run_cmd(
                ["git", "commit", "-m", "docs(readme): 同步更新中英文 README 新特性与截图"]
            )
            closing_notes.append(f"文档与截图同步完成: {doc_res.get('summary', '')[:120]}")
    except Exception as e:
        closing_notes.append(f"文档同步跳过/异常: {e}")

    async def _run_release_gate() -> tuple[bool, str]:
        rc_fmt, _, _, _ = await run_cmd(
            ["cargo", "fmt", "--all", "--", "--check"], label="Release 门禁: cargo fmt check"
        )
        if rc_fmt != 0:
            await run_cmd(["cargo", "fmt", "--all"], label="自动执行 cargo fmt --all")
            if await git_changed_files():
                await run_cmd(["git", "add", "-A"])
                await run_cmd(["git", "commit", "-m", "style: 统一全仓 Rust 代码格式"])

        rc_t, out_t, err_t, _ = await run_build_cmd(
            ["bash", "scripts/test-all.sh"], label="Release 门禁: 全量 test-all.sh"
        )
        if rc_t != 0:
            return (False, f"test-all.sh failed:\n{out_t[-2000:]}\n{err_t[-1500:]}")

        rc_c, out_c, err_c, _ = await run_build_cmd(
            ["cargo", "clippy", "--workspace", "--all-targets", "--", "-D", "warnings"],
            label="Release 门禁: cargo clippy",
        )
        if rc_c != 0:
            return (False, f"clippy failed:\n{out_c[-1500:]}\n{err_c[-1500:]}")

        rc_app, out_app, err_app, _ = await run_build_cmd(
            ["bash", "scripts/build-macos-app.sh", "--install"],
            label="Release 门禁: 正式 Release 构建签名安装",
        )
        if rc_app != 0:
            return (False, f"build-macos-app.sh --install failed:\n{out_app[-1500:]}\n{err_app[-1500:]}")

        return (True, "cargo fmt + test-all.sh + clippy + build-macos-app.sh --install (Release) 全部通过")

    rel_ok, rel_msg = await _run_release_gate()
    if not rel_ok:
        log(f"⚠️ 最终 Release 门禁失败，启动 1 轮定向修复: {rel_msg[:400]}")
        rf_prompt = f"""你是 Plume Mail Release 门禁紧急修复工程师。
以下最终 Release 门禁失败，请最小化修复（不要 git commit）：
```text
{rel_msg[-4000:]}
```"""

        async def _rel_fix():
            return await agent(
                rf_prompt,
                schema=FIX_SCHEMA,
                role="Closing Release Gate Fix",
                type_name="self",
                workspace="inherit",
                model="inherit",
            )

        try:
            await with_budget(_rel_fix, max_seconds=FIX_TIMEOUT_SECS)
            if await git_changed_files():
                await run_cmd(["git", "add", "-A"])
                await run_cmd(["git", "commit", "-m", "fix(release): 修复最终 Release 门禁问题"])
            rel_ok, rel_msg = await _run_release_gate()
        except Exception as e:
            rel_msg = f"Release 门禁修复异常: {e}"

    closing_notes.append(f"最终 Release 门禁 ({'PASS' if rel_ok else 'FAIL'}): {rel_msg[:220]}")

    _, commit_list, _, _ = await run_cmd(["git", "log", "--oneline", "main..HEAD"])
    delivered = state.get("delivered", [])
    blacklist = state.get("blacklist", [])

    overview_lines = [
        "## 持续进化与清零成果总览",
        "",
        f"- **进化分支**：`{state.get('branch')}`",
        f"- **停止原因**：{stop_reason}",
        f"- **累计交付**：**{len(delivered)} 项**端到端功能，已剥离/黑名单 **{len(blacklist)} 项**",
        f"- **最终 Release 门禁**：{'✅ 全部通过' if rel_ok else '❌ 存在未通过项'}（{rel_msg[:180]}）",
        "",
        "### 1. 全部已交付功能与 Commit 列表",
    ]
    if delivered:
        overview_lines.append("| # | Ticket ID | 功能标题 | Commit | 核心摘要 |")
        overview_lines.append("| --- | --- | --- | --- | --- |")
        for i, d in enumerate(delivered, 1):
            overview_lines.append(
                f"| {i} | `{_md_cell(d.get('id'))}` | {_md_cell(d.get('title'))} | "
                f"`{_md_cell(str(d.get('commit_sha', ''))[:8])}` | {_md_cell(d.get('summary', ''))[:180]} |"
            )
    else:
        overview_lines.append("（无新增功能交付）")

    overview_lines.extend(
        [
            "",
            "### 2. 收官集中清零与全量 Release 门禁 / 视觉 QA 实测结果",
            *[f"- {n}" for n in closing_notes],
            "",
            "### 3. 因熔断已剥离未合入的单票记录",
        ]
    )
    if blacklist:
        for b in blacklist:
            overview_lines.append(
                f"- `{_md_cell(b.get('id'))}` — {_md_cell(b.get('title'))}：{_md_cell(b.get('reason'))}"
            )
    else:
        overview_lines.append("无。")

    overview_lines.extend(
        [
            "",
            "### 分支提交历史 (`main..HEAD`)",
            "```text",
            commit_list.strip() or "(empty)",
            "```",
        ]
    )
    overview_md = "\n".join(overview_lines)

    await save_and_commit_ledger(
        state,
        "docs(ledger): 写入持续进化与清零成果总览",
        commit=True,
        overview_md=overview_md,
    )
    write_state_snapshot(state, {}, [], False, status="finished")
    emit_round_report(
        state,
        [],
        {},
        [],
        f"Release 门禁: {'PASS' if rel_ok else 'FAIL'}",
        kind="final",
        extra_md=overview_md,
    )


# ==============================================================================
# Main Zero-Idle 3-Slot Streaming Event Loop
# ==============================================================================

phase("启动零空等持续进化引擎")
caffeinate_proc = None
try:
    caffeinate_proc = subprocess.Popen(
        ["caffeinate", "-dims", "-w", str(os.getpid())],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    log(f"☕ 已拉起 caffeinate 防休眠 (pid={caffeinate_proc.pid}, watch={os.getpid()})")
except Exception as e:
    log(f"⚠️ caffeinate 启动失败（继续运行）: {e}")

try:
    STOP_FILE.unlink(missing_ok=True)
    state = load_ledger_state()
    git_lock = asyncio.Lock()
    last_spawn_at = [0.0]

    backlog: list[dict] = []
    active_tasks: dict[asyncio.Task, dict] = {}
    planner_slot: list[asyncio.Task | None] = [None]
    consecutive_planner_failures = 0
    stop_requested = False
    stop_reason = ""
    batch_qa_counter = [0]
    last_qa_note = ["累计满 3 票 UI 改动后自动触发批量快检"]

    def _try_dispatch_slots() -> None:
        if stop_requested:
            return
        target_tickets = MAX_ROUNDS * ROUND_SIZE if MAX_ROUNDS > 0 else 0
        while len(active_tasks) < MAX_CONCURRENCY and backlog:
            if target_tickets > 0 and (
                len(state.get("delivered", [])) + len(active_tasks) >= target_tickets
            ):
                break
            active_paths: list[str] = []
            for m in active_tasks.values():
                active_paths.extend(m["ticket"].get("owned_paths", []))
            picked_idx = None
            for idx, cand in enumerate(backlog):
                if not paths_conflict(cand.get("owned_paths", []), active_paths):
                    picked_idx = idx
                    break
            if picked_idx is None:
                break
            ticket = backlog.pop(picked_idx)
            log(
                f"🚀 派发槽位 ({len(active_tasks) + 1}/{MAX_CONCURRENCY}): "
                f"`{ticket['id']}` — {ticket['title']} (model={'inherit' if ticket.get('complexity') == 'complex' else 'flash'})"
            )
            task = asyncio.create_task(run_tdd_worker(ticket, git_lock, last_spawn_at))
            active_tasks[task] = {"ticket": ticket, "started_at": time.monotonic()}

    async def _maybe_start_planner() -> None:
        if stop_requested or planner_slot[0] is not None:
            return
        target_tickets = MAX_ROUNDS * ROUND_SIZE if MAX_ROUNDS > 0 else 0
        if target_tickets > 0 and (
            len(state.get("delivered", [])) + len(active_tasks) + len(backlog)
            >= target_tickets
        ):
            return
        if len(backlog) >= 2:
            return
        if consecutive_planner_failures >= MAX_PLANNER_FAILURES:
            return
        locked = await is_screen_locked()
        cleanup_mode = (
            len(state.get("delivered", []))
            >= (int(state.get("cleanup_batches_done", 0)) + 1) * CLEANUP_INTERVAL
            and len(state.get("closing_cleanup_queue", [])) > 0
        )
        mode_tag = "防滚雪球轻量整理" if cleanup_mode else ("无头锁屏探索" if locked else "开放探索")
        log(f"🧠 启动后台只读预规划 Lookahead Planner（模式: {mode_tag} | backlog={len(backlog)}）...")
        planner_slot[0] = asyncio.create_task(
            run_lookahead_planner(
                state, active_tasks, backlog, locked, cleanup_mode, git_lock, last_spawn_at
            )
        )

    phase("常驻 3 槽位流式迭代")
    while True:
        if STOP_FILE.exists():
            stop_requested = True
            stop_reason = "收到人工优雅停机信号 (/tmp/plume-evolve.stop)"
            log(f"🛑 {stop_reason}，停止派发新任务并等待在途工人收尾...")
            break

        if MAX_ROUNDS > 0 and int(state.get("last_completed_round", 0)) >= MAX_ROUNDS:
            stop_requested = True
            stop_reason = f"已完成目标 {MAX_ROUNDS} 轮进化（共交付 {len(state.get('delivered', []))} 项）"
            log(f"🏁 {stop_reason}，停止派发新任务并进入优雅收官...")
            break

        if consecutive_planner_failures >= MAX_PLANNER_FAILURES:
            stop_requested = True
            stop_reason = f"连续 {MAX_PLANNER_FAILURES} 轮预规划异常熔断"
            log(f"🛑 {stop_reason}，进入优雅收官...")
            break

        _try_dispatch_slots()
        await _maybe_start_planner()
        write_state_snapshot(state, active_tasks, backlog, planner_slot[0] is not None)

        wait_set: set[asyncio.Task] = set(active_tasks.keys())
        if planner_slot[0] is not None:
            wait_set.add(planner_slot[0])

        if not wait_set:
            await asyncio.sleep(2)
            continue

        done, _ = await asyncio.wait(
            wait_set, timeout=5.0, return_when=asyncio.FIRST_COMPLETED
        )

        for finished in done:
            if finished is planner_slot[0]:
                planner_slot[0] = None
                try:
                    plan = finished.result()
                    raw_tickets = plan.get("tickets", []) or []
                    existing_ids = (
                        {d["id"] for d in state.get("delivered", [])}
                        | {b["id"] for b in state.get("blacklist", [])}
                        | {t["id"] for t in backlog}
                        | {m["ticket"]["id"] for m in active_tasks.values()}
                    )
                    accepted: list[dict] = []
                    for t in raw_tickets:
                        tid = str(t.get("id", "")).strip()
                        slug = sanitize_slug(t.get("slug") or tid)
                        owned = [normalize_path(p) for p in (t.get("owned_paths") or []) if p]
                        if not tid or tid in existing_ids or not owned:
                            continue
                        if any(paths_conflict(owned, a["owned_paths"]) for a in accepted):
                            continue
                        sp = normalize_path(t.get("spec_path") or f"docs/specs/{slug}.md")
                        if not sp.startswith("docs/specs/") or not sp.endswith(".md"):
                            sp = f"docs/specs/{slug}.md"
                        tp = normalize_path(
                            t.get("ticket_path") or f"docs/tickets/{slug}/01-{slug}.md"
                        )
                        if not tp.startswith("docs/tickets/") or not tp.endswith(".md"):
                            tp = f"docs/tickets/{slug}/01-{slug}.md"
                        t["slug"] = slug
                        t["owned_paths"] = owned
                        t["spec_path"] = sp
                        t["ticket_path"] = tp
                        accepted.append(t)
                        existing_ids.add(tid)

                    if not accepted:
                        consecutive_planner_failures += 1
                        log(
                            f"⚠️ 预规划未产出有效新票 (连续异常 {consecutive_planner_failures}/{MAX_PLANNER_FAILURES})"
                        )
                    else:
                        async with git_lock:
                            doc_paths: list[str] = []
                            for t in accepted:
                                s_abs = REPO_ROOT / t["spec_path"]
                                t_abs = REPO_ROOT / t["ticket_path"]
                                s_abs.parent.mkdir(parents=True, exist_ok=True)
                                t_abs.parent.mkdir(parents=True, exist_ok=True)
                                s_abs.write_text(t["spec_markdown"], encoding="utf-8")
                                t_abs.write_text(t["ticket_markdown"], encoding="utf-8")
                                doc_paths.extend([t["spec_path"], t["ticket_path"]])
                            await run_cmd(["git", "add", *doc_paths])
                            rc_d, _, _, _ = await run_cmd(["git", "diff", "--cached", "--quiet"])
                            if rc_d != 0:
                                ids_str = ", ".join(t["id"] for t in accepted)
                                await run_cmd(
                                    ["git", "commit", "-m", f"docs(sdd): 后台预规划 {ids_str}"]
                                )
                        backlog.extend(accepted)
                        consecutive_planner_failures = 0
                        log(
                            f"📋 预规划完成并原子落盘 {len(accepted)} 张票: "
                            f"{[t['id'] for t in accepted]} | 理由: {plan.get('rationale', '')[:120]}"
                        )
                except Exception as e:
                    consecutive_planner_failures += 1
                    log(
                        f"⚠️ 预规划任务异常 ({consecutive_planner_failures}/{MAX_PLANNER_FAILURES}): {e}"
                    )
                continue

            if finished in active_tasks:
                meta = active_tasks.pop(finished)
                ticket = meta["ticket"]
                try:
                    outcome = finished.result()
                except Exception as e:
                    outcome = {
                        "ok": False,
                        "error": str(e),
                        "duration_s": time.monotonic() - meta["started_at"],
                        "bundle_path": BUNDLES_DIR / f"{ticket['id']}.bundle",
                    }
                await integrate_finished_worker(
                    ticket,
                    outcome,
                    state,
                    git_lock,
                    last_spawn_at,
                    batch_qa_counter,
                    last_qa_note,
                    active_tasks,
                    backlog,
                    planner_slot[0] is not None,
                )

    if planner_slot[0] is not None and not planner_slot[0].done():
        log("🧹 取消未落盘的后台 Lookahead Planner...")
        planner_slot[0].cancel()
        try:
            await planner_slot[0]
        except asyncio.CancelledError:
            pass
        except Exception as e:
            log(f"⚠️ 取消 Planner 忽略异常: {e}")
        planner_slot[0] = None

    if active_tasks:
        log(f"⏳ 等待 {len(active_tasks)} 个在途 TDD 工人优雅交卷并流式合入...")
        while active_tasks:
            write_state_snapshot(state, active_tasks, [], False, status="draining")
            done, _ = await asyncio.wait(
                set(active_tasks.keys()), timeout=5.0, return_when=asyncio.FIRST_COMPLETED
            )
            for finished in done:
                meta = active_tasks.pop(finished)
                ticket = meta["ticket"]
                try:
                    outcome = finished.result()
                except Exception as e:
                    outcome = {
                        "ok": False,
                        "error": str(e),
                        "duration_s": time.monotonic() - meta["started_at"],
                        "bundle_path": BUNDLES_DIR / f"{ticket['id']}.bundle",
                    }
                await integrate_finished_worker(
                    ticket,
                    outcome,
                    state,
                    git_lock,
                    last_spawn_at,
                    batch_qa_counter,
                    last_qa_note,
                    active_tasks,
                    [],
                    False,
                )

    await run_closing_phase(state, stop_reason or "正常收官")

finally:
    if caffeinate_proc is not None:
        try:
            caffeinate_proc.terminate()
        except Exception:
            pass

"""
NeoChud - Reusable Backend Services

Modular helpers imported by `backend/nvim_bridge.py` so the core RPC loop stays
small and easy to read:
- Git panel operations (status, diff, stage, unstage, commit, non-force push)
- Session persistence ($XDG_STATE_HOME/neochud/sessions.json)
- Find & replace across files with live before/after previews
- Test discovery & structured per-test pass/fail runner (unittest, pytest, go, node)
- Beginner project templates (Python, C++, Kotlin)
- ANSI escape stripping for the docked terminal
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import time
from pathlib import Path
from typing import Any

IGNORED_DIRS = {
    ".git",
    "__pycache__",
    "node_modules",
    ".mypy_cache",
    ".pytest_cache",
    ".ruff_cache",
    ".venv",
    "venv",
    "target",
    ".cache",
}

ANSI_RE = re.compile(r"\x1b(?:\[[0-?]*[ -/]*[@-~]|\][^\x07]*\x07|[@-Z\\-_])")


def strip_ansi(text: str) -> str:
    return ANSI_RE.sub("", text).replace("\r", "")


def safe_resolve_in_root(root: Path, rel_or_abs: str) -> Path | None:
    """Resolve a path strictly inside `root`, rejecting traversal and escaping symlinks."""
    if not rel_or_abs or "\x00" in rel_or_abs:
        return None
    try:
        root_resolved = root.resolve()
        candidate = Path(rel_or_abs)
        if not candidate.is_absolute():
            candidate = root_resolved / candidate
        resolved = candidate.resolve()
        if resolved == root_resolved or root_resolved in resolved.parents:
            return resolved
        return None
    except OSError:
        return None


# ---------------------------------------------------------------------------
# 1. Git Panel Operations
# ---------------------------------------------------------------------------

def _git(cwd: Path, args: list[str], timeout: float = 5.0) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", "-C", str(cwd), *args],
        capture_output=True,
        text=True,
        timeout=timeout,
        check=False,
    )


def git_panel_status(cwd: Path) -> dict[str, Any]:
    if not shutil.which("git"):
        return {"isRepo": False, "error": "git is not installed", "branch": "", "ahead": 0, "behind": 0, "staged": [], "unstaged": [], "untracked": []}
    try:
        top = _git(cwd, ["rev-parse", "--show-toplevel"], timeout=2.0)
        if top.returncode != 0:
            return {"isRepo": False, "error": "", "branch": "", "ahead": 0, "behind": 0, "staged": [], "unstaged": [], "untracked": []}
        repo_root = Path(top.stdout.strip())
        branch_res = _git(repo_root, ["branch", "--show-current"], timeout=2.0)
        branch = branch_res.stdout.strip() if branch_res.returncode == 0 else ""
        if not branch:
            branch_res = _git(repo_root, ["rev-parse", "--short", "HEAD"], timeout=2.0)
            branch = branch_res.stdout.strip() if branch_res.returncode == 0 else ""

        ahead = behind = 0
        ab = _git(repo_root, ["rev-list", "--left-right", "--count", "HEAD...@{upstream}"], timeout=2.0)
        if ab.returncode == 0:
            parts = ab.stdout.strip().split()
            if len(parts) == 2:
                ahead, behind = int(parts[0]), int(parts[1])

        st = _git(repo_root, ["status", "--porcelain=v1", "-uall"], timeout=3.0)
        staged: list[dict[str, Any]] = []
        unstaged: list[dict[str, Any]] = []
        untracked: list[dict[str, Any]] = []

        if st.returncode == 0:
            for raw in st.stdout.splitlines():
                if len(raw) < 4:
                    continue
                x, y = raw[0], raw[1]
                rel = raw[3:].strip()
                if " -> " in rel:
                    rel = rel.split(" -> ", 1)[1]
                rel = rel.strip('"')
                abs_p = str((repo_root / rel).resolve())
                name = Path(rel).name
                if x == "?" and y == "?":
                    untracked.append({"rel": rel, "path": abs_p, "name": name, "status": "U"})
                else:
                    if x != " ":
                        staged.append({"rel": rel, "path": abs_p, "name": name, "status": x})
                    if y != " ":
                        unstaged.append({"rel": rel, "path": abs_p, "name": name, "status": y})

        return {
            "isRepo": True,
            "repoRoot": str(repo_root),
            "branch": branch,
            "ahead": ahead,
            "behind": behind,
            "staged": staged[:200],
            "unstaged": unstaged[:200],
            "untracked": untracked[:200],
            "error": "",
        }
    except (OSError, subprocess.SubprocessError, ValueError) as exc:
        return {"isRepo": False, "error": str(exc), "branch": "", "ahead": 0, "behind": 0, "staged": [], "unstaged": [], "untracked": []}


def git_diff(cwd: Path, rel_path: str = "", staged: bool = False) -> dict[str, Any]:
    try:
        top = _git(cwd, ["rev-parse", "--show-toplevel"], timeout=2.0)
        repo_root = Path(top.stdout.strip()) if top.returncode == 0 else cwd
        args = ["diff", "--no-color"]
        if staged:
            args.append("--cached")
        if rel_path:
            args.extend(["--", rel_path])
        res = _git(repo_root, args, timeout=5.0)
        text = res.stdout
        if not text and rel_path and not staged:
            # Show untracked file contents as an added diff preview
            target = safe_resolve_in_root(repo_root, rel_path)
            if target and target.is_file() and target.stat().st_size <= 200_000:
                lines = target.read_text(encoding="utf-8", errors="replace").splitlines()
                header = ["--- /dev/null", f"+++ b/{rel_path}", f"@@ -0,0 +1,{len(lines)} @@"]
                text = "\n".join(header + ["+" + ln for ln in lines[:400]])
        return {"ok": res.returncode == 0, "path": rel_path, "staged": staged, "diff": text[:40_000]}
    except (OSError, subprocess.SubprocessError) as exc:
        return {"ok": False, "path": rel_path, "staged": staged, "diff": str(exc)}


def git_stage(cwd: Path, rel_path: str = "") -> tuple[bool, str]:
    try:
        top = _git(cwd, ["rev-parse", "--show-toplevel"], timeout=2.0)
        repo_root = Path(top.stdout.strip()) if top.returncode == 0 else cwd
        args = ["add", "--", rel_path] if rel_path else ["add", "-A"]
        res = _git(repo_root, args, timeout=5.0)
        if res.returncode == 0:
            return True, f"Staged {rel_path or 'all changes'}"
        return False, (res.stderr or res.stdout or "git add failed").strip()[:160]
    except (OSError, subprocess.SubprocessError) as exc:
        return False, str(exc)


def git_unstage(cwd: Path, rel_path: str = "") -> tuple[bool, str]:
    try:
        top = _git(cwd, ["rev-parse", "--show-toplevel"], timeout=2.0)
        repo_root = Path(top.stdout.strip()) if top.returncode == 0 else cwd
        has_head = _git(repo_root, ["rev-parse", "--verify", "HEAD"], timeout=2.0).returncode == 0
        if has_head:
            args = ["restore", "--staged", "--", rel_path] if rel_path else ["restore", "--staged", "."]
        else:
            # Unborn branch (before first commit): unstage via git rm --cached
            args = ["rm", "--cached", "-r", "--", rel_path] if rel_path else ["rm", "--cached", "-r", "--", "."]
        res = _git(repo_root, args, timeout=5.0)
        if res.returncode == 0:
            return True, f"Unstaged {rel_path or 'all changes'}"
        return False, (res.stderr or res.stdout or "git unstage failed").strip()[:160]
    except (OSError, subprocess.SubprocessError) as exc:
        return False, str(exc)


def git_commit(cwd: Path, message: str) -> tuple[bool, str]:
    msg = message.strip()
    if not msg:
        return False, "Commit message cannot be empty"
    try:
        res = _git(cwd, ["commit", "-m", msg], timeout=10.0)
        if res.returncode == 0:
            summary = (res.stdout.splitlines() or ["Committed"])[0]
            return True, summary[:140]
        return False, (res.stderr or res.stdout or "git commit failed").strip()[:180]
    except (OSError, subprocess.SubprocessError) as exc:
        return False, str(exc)


def git_push(cwd: Path) -> tuple[bool, str]:
    """Safely push current branch (never force-push)."""
    try:
        res = _git(cwd, ["push"], timeout=25.0)
        if res.returncode == 0:
            return True, "Pushed to remote"
        return False, (res.stderr or res.stdout or "git push failed").strip()[:180]
    except (OSError, subprocess.SubprocessError) as exc:
        return False, str(exc)


# ---------------------------------------------------------------------------
# 2. Session Persistence ($XDG_STATE_HOME/neochud/sessions.json)
# ---------------------------------------------------------------------------

def _sessions_file() -> Path:
    state_home = Path(os.environ.get("XDG_STATE_HOME", str(Path.home() / ".local" / "state")))
    return state_home / "neochud" / "sessions.json"


def _load_all_sessions() -> dict[str, Any]:
    fp = _sessions_file()
    if not fp.is_file():
        return {"lastWorkspace": "", "workspaces": {}}
    try:
        data = json.loads(fp.read_text(encoding="utf-8"))
        if isinstance(data, dict) and isinstance(data.get("workspaces"), dict):
            return data
    except (OSError, json.JSONDecodeError):
        pass
    return {"lastWorkspace": "", "workspaces": {}}


def save_session(cwd: Path, buffers: list[dict[str, Any]], active_path: str, cursors: dict[str, list[int]]) -> bool:
    """Persist open buffers and cursor positions for `cwd` atomically."""
    try:
        fp = _sessions_file()
        fp.parent.mkdir(parents=True, exist_ok=True)
        store = _load_all_sessions()
        key = str(cwd.resolve())
        open_files = [
            b["path"]
            for b in buffers
            if isinstance(b, dict) and b.get("path") and os.path.isfile(b["path"])
        ]
        store["lastWorkspace"] = key
        store["workspaces"][key] = {
            "openFiles": open_files[:40],
            "activeFile": active_path if (active_path and os.path.isfile(active_path)) else "",
            "cursors": {k: v for k, v in cursors.items() if os.path.isfile(k)},
            "updatedAt": int(time.time()),
        }
        tmp = fp.with_suffix(".tmp")
        tmp.write_text(json.dumps(store, indent=2), encoding="utf-8")
        os.replace(tmp, fp)
        return True
    except OSError:
        return False


def load_session(cwd: Path) -> dict[str, Any]:
    store = _load_all_sessions()
    key = str(cwd.resolve())
    ws = store.get("workspaces", {}).get(key)
    if not isinstance(ws, dict):
        return {"found": False, "openFiles": [], "activeFile": "", "cursors": {}}
    open_files = [p for p in ws.get("openFiles", []) if isinstance(p, str) and os.path.isfile(p)]
    active = ws.get("activeFile", "")
    if active and not os.path.isfile(active):
        active = open_files[0] if open_files else ""
    cursors = {
        k: v
        for k, v in (ws.get("cursors") or {}).items()
        if isinstance(k, str) and os.path.isfile(k) and isinstance(v, list) and len(v) == 2
    }
    return {
        "found": bool(open_files),
        "openFiles": open_files,
        "activeFile": active,
        "cursors": cursors,
    }


# ---------------------------------------------------------------------------
# 3. Find & Replace Across Files with Preview
# ---------------------------------------------------------------------------

def _compile_search_pattern(query: str, case_sensitive: bool = False, whole_word: bool = False, is_regex: bool = False) -> re.Pattern[str]:
    pat = query if is_regex else re.escape(query)
    if whole_word:
        pat = rf"\b(?:{pat})\b"
    flags = 0 if case_sensitive else re.IGNORECASE
    return re.compile(pat, flags)


def search_in_files(
    cwd: Path,
    query: str,
    replace_text: str | None = None,
    case_sensitive: bool = False,
    whole_word: bool = False,
    is_regex: bool = False,
    max_items: int = 150,
) -> dict[str, Any]:
    q = query
    if not q or not q.strip():
        return {"type": "search_results", "query": query, "items": [], "error": ""}
    try:
        rx = _compile_search_pattern(q, case_sensitive=case_sensitive, whole_word=whole_word, is_regex=is_regex)
    except re.error as exc:
        return {"type": "search_results", "query": query, "items": [], "error": f"Invalid regex: {exc}"}

    items: list[dict[str, Any]] = []
    # Fast path using ripgrep when no preview replace is needed and plain/simple search is used
    use_rg = bool(shutil.which("rg")) and not is_regex and not whole_word and replace_text is None
    if use_rg:
        try:
            rg_args = ["rg", "--json", "--line-number", "--max-count", "10", "-g", "!.git", "--fixed-strings"]
            rg_args.append("--case-sensitive" if case_sensitive else "--ignore-case")
            rg_args.extend(["--", q, str(cwd)])
            res = subprocess.run(rg_args, capture_output=True, text=True, timeout=4.0, check=False)
            for raw in res.stdout.splitlines():
                if len(items) >= max_items:
                    break
                try:
                    obj = json.loads(raw)
                except json.JSONDecodeError:
                    continue
                if obj.get("type") != "match":
                    continue
                d = obj.get("data", {})
                p_str = d.get("path", {}).get("text", "")
                if not p_str:
                    continue
                try:
                    rel = str(Path(p_str).resolve().relative_to(cwd.resolve()))
                except ValueError:
                    rel = p_str
                text_line = d.get("lines", {}).get("text", "").rstrip("\r\n")
                items.append({
                    "id": f"{rel}:{int(d.get('line_number', 1))}",
                    "path": p_str,
                    "rel": rel,
                    "name": Path(p_str).name,
                    "line": int(d.get("line_number", 1)),
                    "text": text_line[:180],
                    "preview": "",
                })
            return {"type": "search_results", "query": query, "items": items, "error": ""}
        except (OSError, subprocess.SubprocessError):
            pass

    for root, dirs, files in os.walk(cwd):
        dirs[:] = sorted(d for d in dirs if d not in IGNORED_DIRS)
        for fname in sorted(files):
            if len(items) >= max_items:
                break
            full = Path(root) / fname
            try:
                if full.stat().st_size > 1_000_000:
                    continue
                raw_text = full.read_text(encoding="utf-8", errors="ignore")
                if "\x00" in raw_text[:2048]:
                    continue
                rel = str(full.relative_to(cwd))
                for ln, line in enumerate(raw_text.splitlines(), start=1):
                    if rx.search(line):
                        preview = ""
                        if replace_text is not None:
                            try:
                                repl = replace_text if is_regex else replace_text.replace("\\", "\\\\")
                                preview = rx.sub(repl, line)[:180]
                            except re.error:
                                preview = line[:180]
                        items.append({
                            "id": f"{rel}:{ln}",
                            "path": str(full),
                            "rel": rel,
                            "name": fname,
                            "line": ln,
                            "text": line[:180],
                            "preview": preview,
                        })
                        if len(items) >= max_items:
                            break
            except OSError:
                continue
    return {"type": "search_results", "query": query, "items": items, "error": ""}


def replace_in_files(
    cwd: Path,
    query: str,
    replace_text: str,
    selected_ids: list[str] | None = None,
    case_sensitive: bool = False,
    whole_word: bool = False,
    is_regex: bool = False,
) -> dict[str, Any]:
    """Replace matching lines strictly inside `cwd`. If `selected_ids` is set, only those `rel:line` entries change."""
    if not query:
        return {"ok": False, "filesChanged": 0, "replacements": 0, "error": "Search query is empty"}
    try:
        rx = _compile_search_pattern(query, case_sensitive=case_sensitive, whole_word=whole_word, is_regex=is_regex)
    except re.error as exc:
        return {"ok": False, "filesChanged": 0, "replacements": 0, "error": f"Invalid regex: {exc}"}

    allowed = set(selected_ids) if selected_ids is not None else None
    files_changed = 0
    total_replacements = 0
    repl_arg = replace_text if is_regex else replace_text.replace("\\", "\\\\")

    for root, dirs, files in os.walk(cwd):
        dirs[:] = sorted(d for d in dirs if d not in IGNORED_DIRS)
        for fname in sorted(files):
            full = Path(root) / fname
            safe = safe_resolve_in_root(cwd, str(full))
            if not safe or not safe.is_file():
                continue
            try:
                if safe.stat().st_size > 1_000_000:
                    continue
                rel = str(safe.relative_to(cwd.resolve()))
                content = safe.read_text(encoding="utf-8", errors="replace")
                if "\x00" in content[:2048]:
                    continue
                lines = content.splitlines(keepends=True)
                changed = False
                for idx, line in enumerate(lines):
                    ln = idx + 1
                    line_id = f"{rel}:{ln}"
                    if allowed is not None and line_id not in allowed:
                        continue
                    new_line, count = rx.subn(repl_arg, line)
                    if count > 0 and new_line != line:
                        lines[idx] = new_line
                        total_replacements += count
                        changed = True
                if changed:
                    safe.write_text("".join(lines), encoding="utf-8")
                    files_changed += 1
            except (OSError, re.error) as exc:
                return {"ok": False, "filesChanged": files_changed, "replacements": total_replacements, "error": str(exc)}

    return {"ok": True, "filesChanged": files_changed, "replacements": total_replacements, "error": ""}


# ---------------------------------------------------------------------------
# 4. Test Explorer (Discovery & Structured Runner)
# ---------------------------------------------------------------------------

def discover_tests(cwd: Path) -> dict[str, Any]:
    """Discover tests in Python (unittest/pytest), Go, or Node without extra dependencies."""
    tests: list[dict[str, Any]] = []
    runner = ""

    # Python unittest/pytest files
    py_files: list[Path] = []
    for root, dirs, files in os.walk(cwd):
        dirs[:] = sorted(d for d in dirs if d not in IGNORED_DIRS)
        for fname in sorted(files):
            if fname.endswith(".py") and (fname.startswith("test_") or fname.endswith("_test.py")):
                py_files.append(Path(root) / fname)

    if py_files:
        runner = "pytest" if shutil.which("pytest") else "unittest"
        cls_re = re.compile(r"^class\s+(Test\w+)\b")
        fn_re = re.compile(r"^(\s*)(?:async\s+)?def\s+(test_\w+)\s*\(")
        for pf in py_files[:60]:
            try:
                rel = str(pf.relative_to(cwd))
                cur_cls = ""
                for ln, line in enumerate(pf.read_text(encoding="utf-8", errors="replace").splitlines(), start=1):
                    mc = cls_re.match(line)
                    if mc:
                        cur_cls = mc.group(1)
                        continue
                    mf = fn_re.match(line)
                    if mf:
                        indent, fn_name = mf.group(1), mf.group(2)
                        scope = cur_cls if indent and cur_cls else ""
                        display = f"{scope}.{fn_name}" if scope else fn_name
                        mod = rel[:-3].replace("/", ".")
                        test_id = f"{mod}.{scope}.{fn_name}" if scope else f"{rel}::{fn_name}"
                        tests.append({
                            "id": test_id,
                            "name": display,
                            "file": rel,
                            "path": str(pf),
                            "line": ln,
                            "status": "pending",
                            "duration": 0,
                            "output": "",
                            "runner": runner,
                        })
            except OSError:
                continue

    # Go tests
    if not tests and (cwd / "go.mod").is_file() and shutil.which("go"):
        runner = "go"
        go_fn_re = re.compile(r"^func\s+(Test\w+)\s*\(")
        for root, dirs, files in os.walk(cwd):
            dirs[:] = sorted(d for d in dirs if d not in IGNORED_DIRS)
            for fname in sorted(files):
                if fname.endswith("_test.go"):
                    gf = Path(root) / fname
                    try:
                        rel = str(gf.relative_to(cwd))
                        for ln, line in enumerate(gf.read_text(encoding="utf-8", errors="replace").splitlines(), start=1):
                            m = go_fn_re.match(line)
                            if m:
                                tests.append({
                                    "id": f"{rel}::{m.group(1)}",
                                    "name": m.group(1),
                                    "file": rel,
                                    "path": str(gf),
                                    "line": ln,
                                    "status": "pending",
                                    "duration": 0,
                                    "output": "",
                                    "runner": "go",
                                })
                    except OSError:
                        continue

    return {"runner": runner, "tests": tests[:300]}


def run_tests(cwd: Path) -> dict[str, Any]:
    """Run discovered tests and return per-test pass/fail/skip results."""
    disc = discover_tests(cwd)
    tests = disc["tests"]
    runner = disc["runner"]
    summary = {"pass": 0, "fail": 0, "skip": 0, "total": len(tests)}
    if not runner:
        return {"runner": "", "tests": [], "summary": summary, "output": "No supported tests detected in this workspace."}

    started = time.monotonic()
    raw_output = ""
    try:
        if runner in ("unittest", "pytest") and shutil.which("python3"):
            cmd = ["python3", "-m", "unittest", "discover", "-v"]
            if runner == "pytest":
                cmd = ["pytest", "-v", "--tb=short"]
            res = subprocess.run(cmd, cwd=str(cwd), capture_output=True, text=True, timeout=60.0, check=False)
            raw_output = (res.stdout + "\n" + res.stderr).strip()
            # Parse unittest verbose lines: `test_foo (mod.Cls.test_foo) ... ok`
            if runner == "unittest":
                u_re = re.compile(r"^(test_\w+)\s+\(([^)]+)\)\s+\.\.\.\s+(ok|FAIL|ERROR|skipped.*)$")
                by_name: dict[str, dict[str, Any]] = {}
                for t in tests:
                    by_name[t["name"].split(".")[-1]] = t
                for line in raw_output.splitlines():
                    m = u_re.match(line.strip())
                    if not m:
                        continue
                    fn_name, _full, result = m.group(1), m.group(2), m.group(3)
                    target = next((t for t in tests if t["id"] == _full or t["name"].endswith("." + fn_name) or t["name"] == fn_name), by_name.get(fn_name))
                    if target:
                        if result == "ok":
                            target["status"] = "pass"
                        elif result.startswith("skipped"):
                            target["status"] = "skip"
                        else:
                            target["status"] = "fail"
            else:
                p_re = re.compile(r"^([^\s]+::[^\s]+)\s+(PASSED|FAILED|SKIPPED|ERROR)")
                for line in raw_output.splitlines():
                    m = p_re.match(line.strip())
                    if not m:
                        continue
                    node, st = m.group(1), m.group(2)
                    fn_name = node.split("::")[-1]
                    for t in tests:
                        if t["name"] == fn_name or t["id"].endswith(fn_name):
                            t["status"] = "pass" if st == "PASSED" else ("skip" if st == "SKIPPED" else "fail")
                            break
        elif runner == "go":
            res = subprocess.run(["go", "test", "-json", "./..."], cwd=str(cwd), capture_output=True, text=True, timeout=60.0, check=False)
            raw_output = (res.stdout + "\n" + res.stderr).strip()
            for raw in res.stdout.splitlines():
                try:
                    ev = json.loads(raw)
                except json.JSONDecodeError:
                    continue
                tname = ev.get("Test")
                action = ev.get("Action")
                if tname and action in ("pass", "fail", "skip"):
                    for t in tests:
                        if t["name"] == tname:
                            t["status"] = action
                            t["duration"] = int(float(ev.get("Elapsed", 0)) * 1000)
                            break
    except (OSError, subprocess.SubprocessError) as exc:
        raw_output = str(exc)

    summary = {
        "pass": sum(1 for t in tests if t["status"] == "pass"),
        "fail": sum(1 for t in tests if t["status"] == "fail"),
        "skip": sum(1 for t in tests if t["status"] == "skip"),
        "total": len(tests),
        "elapsedMs": int((time.monotonic() - started) * 1000),
    }
    return {"runner": runner, "tests": tests, "summary": summary, "output": raw_output[-8000:]}


# ---------------------------------------------------------------------------
# 5. Beginner Project Templates (Python, C++, Kotlin)
# ---------------------------------------------------------------------------

def available_template_tools() -> dict[str, bool]:
    return {
        "python": bool(shutil.which("python3")),
        "cpp": bool(shutil.which("g++")),
        "kotlin": bool(shutil.which("kotlinc") or shutil.which("gradle")),
    }


def create_project_template(base_dir: Path, template_id: str, project_name: str) -> tuple[bool, str, str]:
    """Create a starter Python, C++, or Kotlin project strictly inside `base_dir`."""
    raw = project_name.strip()
    if not raw or "/" in raw or "\\" in raw or ".." in raw or raw.startswith(".") or "\x00" in raw:
        return False, "Invalid project name (use letters, numbers, '-', or '_')", ""
    safe_name = re.sub(r"[^A-Za-z0-9_.-]+", "_", raw).strip("._")
    if not safe_name:
        return False, "Invalid project name", ""
    target = safe_resolve_in_root(base_dir, safe_name)
    if not target or target == base_dir.resolve():
        return False, "Invalid project directory", ""
    if target.exists():
        return False, f"Folder '{safe_name}' already exists", ""

    try:
        if template_id == "python":
            (target / "src").mkdir(parents=True)
            (target / "tests").mkdir(parents=True)
            entry = target / "src" / "main.py"
            entry.write_text(
                f'"""{safe_name} — starter Python project created by NeoChud."""\n\n\n'
                'def greet(name: str = "world") -> str:\n'
                '    return f"Hello, {name}!"\n\n\n'
                'if __name__ == "__main__":\n'
                "    print(greet())\n",
                encoding="utf-8",
            )
            (target / "tests" / "test_main.py").write_text(
                "import unittest\n"
                "from src.main import greet\n\n\n"
                "class TestMain(unittest.TestCase):\n"
                "    def test_greet(self) -> None:\n"
                '        self.assertEqual(greet("NeoChud"), "Hello, NeoChud!")\n\n\n'
                'if __name__ == "__main__":\n'
                "    unittest.main()\n",
                encoding="utf-8",
            )
            (target / "README.md").write_text(
                f"# {safe_name}\n\nRun: `python3 src/main.py`\nTest: `python3 -m unittest discover -v`\n",
                encoding="utf-8",
            )
            return True, f"Created Python project '{safe_name}'", str(entry)

        if template_id == "cpp":
            (target / "src").mkdir(parents=True)
            entry = target / "src" / "main.cpp"
            entry.write_text(
                "#include <iostream>\n"
                "#include <string>\n\n"
                "int main() {\n"
                f'    std::string app = "{safe_name}";\n'
                '    std::cout << "Hello from " << app << "!" << std::endl;\n'
                "    return 0;\n"
                "}\n",
                encoding="utf-8",
            )
            (target / "Makefile").write_text(
                f"CXX = g++\nCXXFLAGS = -std=c++20 -Wall -Wextra -g\nTARGET = {safe_name}\n\n"
                "all:\n\t$(CXX) $(CXXFLAGS) src/main.cpp -o $(TARGET)\n\n"
                "run: all\n\t./$(TARGET)\n\n"
                "clean:\n\trm -f $(TARGET)\n",
                encoding="utf-8",
            )
            (target / "README.md").write_text(
                f"# {safe_name}\n\nBuild & Run: `make run` (or `g++ -std=c++20 src/main.cpp -o app && ./app`)\n",
                encoding="utf-8",
            )
            return True, f"Created C++ project '{safe_name}'", str(entry)

        if template_id == "kotlin":
            (target / "src").mkdir(parents=True)
            entry = target / "src" / "Main.kt"
            entry.write_text(
                f'fun main() {{\n    println("Hello from {safe_name}!")\n}}\n',
                encoding="utf-8",
            )
            (target / "README.md").write_text(
                f"# {safe_name}\n\nCompile & Run: `kotlinc src/Main.kt -include-runtime -d {safe_name}.jar && java -jar {safe_name}.jar`\n",
                encoding="utf-8",
            )
            return True, f"Created Kotlin project '{safe_name}'", str(entry)

        return False, f"Unknown template: {template_id}", ""
    except OSError as exc:
        return False, str(exc), ""

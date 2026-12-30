#!/usr/bin/env python3
"""
Ryoku Neovim IDE - Msgpack-RPC Bridge

Bridges a real headless Neovim instance (over Unix domain socket) with the
Quickshell QML IDE UI (over newline-delimited JSON on stdin/stdout).
"""

from __future__ import annotations

import argparse
import asyncio
import fcntl
import json
import os
import pty
import re
import shutil
import signal
import subprocess
import sys
import termios
import time
from pathlib import Path
from typing import Any

import msgpack

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ide_services  # noqa: E402

IGNORED_DIRS = ide_services.IGNORED_DIRS
safe_resolve_in_root = ide_services.safe_resolve_in_root

OUTLINE_PATTERNS: list[tuple[str, re.Pattern[str], str]] = [
    ("lua", re.compile(r"^\s*(?:local\s+)?function\s+([\w.:]+)"), "fn"),
    ("python", re.compile(r"^\s*(?:async\s+)?def\s+(\w+)"), "fn"),
    ("python", re.compile(r"^\s*class\s+(\w+)"), "class"),
    ("qml", re.compile(r"^\s*function\s+(\w+)"), "fn"),
    ("qml", re.compile(r"^\s*component\s+(\w+)"), "class"),
    ("qml", re.compile(r"^\s*(?:readonly\s+)?property\s+[\w<>]+\s+(\w+)"), "prop"),
    ("javascript", re.compile(r"^\s*(?:export\s+)?(?:async\s+)?function\s+(\w+)"), "fn"),
    ("javascript", re.compile(r"^\s*(?:export\s+)?class\s+(\w+)"), "class"),
    ("typescript", re.compile(r"^\s*(?:export\s+)?(?:async\s+)?function\s+(\w+)"), "fn"),
    ("typescript", re.compile(r"^\s*(?:export\s+)?(?:interface|type|class)\s+(\w+)"), "class"),
    ("go", re.compile(r"^func\s+(?:\([^)]+\)\s*)?(\w+)"), "fn"),
    ("go", re.compile(r"^type\s+(\w+)\s+(?:struct|interface)"), "class"),
    ("rust", re.compile(r"^\s*(?:pub\s+)?(?:async\s+)?fn\s+(\w+)"), "fn"),
    ("rust", re.compile(r"^\s*(?:pub\s+)?(?:struct|enum|trait)\s+(\w+)"), "class"),
    ("sh", re.compile(r"^\s*(?:function\s+)?([A-Za-z_][\w-]*)\s*\(\)\s*\{"), "fn"),
    ("bash", re.compile(r"^\s*(?:function\s+)?([A-Za-z_][\w-]*)\s*\(\)\s*\{"), "fn"),
    ("markdown", re.compile(r"^(#{1,4})\s+(.+?)\s*$"), "heading"),
]

EXT_TO_LANG = {
    ".lua": "lua",
    ".py": "python",
    ".qml": "qml",
    ".js": "javascript",
    ".mjs": "javascript",
    ".ts": "typescript",
    ".tsx": "typescript",
    ".go": "go",
    ".rs": "rust",
    ".sh": "sh",
    ".bash": "bash",
    ".md": "markdown",
}

STATE_FALLBACK_LUA = """
if _G.RyokuIDEState then return _G.RyokuIDEState() end
local b = vim.api.nvim_get_current_buf()
local n = vim.api.nvim_buf_get_name(b)
local p = vim.api.nvim_win_get_cursor(0)
local t = vim.api.nvim_buf_line_count(b)
local ln = math.max(1, p[1])
local d = vim.diagnostic.count(b)
local s = vim.diagnostic.severity
local bufs = {}
for _, id in ipairs(vim.api.nvim_list_bufs()) do
  if vim.api.nvim_buf_is_valid(id) and vim.bo[id].buflisted then
    local bp = vim.api.nvim_buf_get_name(id)
    table.insert(bufs, {
      id = id,
      name = bp ~= "" and vim.fn.fnamemodify(bp, ":t") or "[No Name]",
      path = bp,
      modified = vim.bo[id].modified,
      active = (id == b),
      filetype = vim.bo[id].filetype,
    })
  end
end
return {
  mode = vim.api.nvim_get_mode().mode,
  raw_mode = vim.api.nvim_get_mode().mode,
  cwd = vim.fn.getcwd(),
  file = {
    bufnr = b, path = n,
    name = n ~= "" and vim.fn.fnamemodify(n, ":t") or "[No Name]",
    modified = vim.bo[b].modified, readonly = vim.bo[b].readonly,
    filetype = vim.bo[b].filetype ~= "" and vim.bo[b].filetype or "text",
    encoding = vim.bo[b].fileencoding ~= "" and vim.bo[b].fileencoding or vim.o.encoding,
    line_ending = vim.bo[b].fileformat,
  },
  cursor = { line = ln, col = p[2] + 1, total = t, percent = t > 0 and math.floor(ln / t * 100) or 0 },
  git = { branch = "" },
  diagnostics = { errors = d[s.ERROR] or 0, warnings = d[s.WARN] or 0, info = d[s.INFO] or 0, hints = d[s.HINT] or 0 },
  buffers = bufs,
}
"""


# Diagnostics fallback Lua used when attaching to a user's native config without NeoChud Lua loaded.
DIAGNOSTICS_LUA = """
if _G.NeoChudDiagnostics then return _G.NeoChudDiagnostics() end
local cwd = vim.fn.getcwd()
local prefix = cwd .. '/'
local items = {}
local counts = { errors = 0, warnings = 0, info = 0, hints = 0 }
local sev_names = { [1] = 'error', [2] = 'warning', [3] = 'info', [4] = 'hint' }
for _, d in ipairs(vim.diagnostic.get(nil)) do
  local sn = d.severity or 3
  if sn == 1 then counts.errors = counts.errors + 1
  elseif sn == 2 then counts.warnings = counts.warnings + 1
  elseif sn == 3 then counts.info = counts.info + 1
  else counts.hints = counts.hints + 1 end
  local b = d.bufnr
  local path = (b and vim.api.nvim_buf_is_valid(b)) and vim.api.nvim_buf_get_name(b) or ''
  local rel = (path ~= '' and path:sub(1, #prefix) == prefix) and path:sub(#prefix + 1) or path
  local name = path ~= '' and vim.fn.fnamemodify(path, ':t') or '[No Name]'
  table.insert(items, {
    bufnr = b or 0, path = path, rel = rel ~= '' and rel or name, name = name,
    line = (d.lnum or 0) + 1, col = (d.col or 0) + 1,
    severity = sev_names[sn] or 'info', severityRank = sn,
    source = d.source or '', message = tostring(d.message or ''):gsub('\\r?\\n', ' '),
    code = d.code ~= nil and tostring(d.code) or '',
  })
end
table.sort(items, function(a, b)
  if a.severityRank ~= b.severityRank then return a.severityRank < b.severityRank end
  if a.rel ~= b.rel then return a.rel < b.rel end
  if a.line ~= b.line then return a.line < b.line end
  return a.col < b.col
end)
return { items = items, counts = counts }
"""

class TerminalSession:
    """Lightweight non-blocking PTY shell for the docked NeoChud terminal panel (stdlib only)."""

    def __init__(self, cwd: Path, loop: asyncio.AbstractEventLoop) -> None:
        self.cwd = cwd
        self.loop = loop
        self.master_fd: int | None = None
        self.proc: subprocess.Popen[bytes] | None = None
        self._reader_attached = False

    def is_running(self) -> bool:
        return self.proc is not None and self.proc.poll() is None and self.master_fd is not None

    def start(self, initial_cmd: str = "") -> bool:
        if self.is_running():
            if initial_cmd:
                self.write(initial_cmd + "\n")
            return True
        self.stop()
        shell = os.environ.get("SHELL") or shutil.which("bash") or "/bin/sh"
        master = slave = -1
        try:
            master, slave = pty.openpty()
            flags = fcntl.fcntl(master, fcntl.F_GETFL)
            fcntl.fcntl(master, fcntl.F_SETFL, flags | os.O_NONBLOCK)
            env = os.environ.copy()
            env.setdefault("TERM", "xterm-256color")
            env["COLORTERM"] = "truecolor"
            self.proc = subprocess.Popen(
                [shell],
                cwd=str(self.cwd),
                stdin=slave,
                stdout=slave,
                stderr=slave,
                env=env,
                start_new_session=True,
                close_fds=True,
            )
            os.close(slave)
            slave = -1
            self.master_fd = master
            self.loop.add_reader(master, self._on_readable)
            self._reader_attached = True
            emit({"type": "terminal_status", "running": True, "cwd": str(self.cwd)})
            if initial_cmd:
                self.write(initial_cmd + "\n")
            return True
        except OSError as exc:
            for fd in (slave, master):
                if fd >= 0:
                    try:
                        os.close(fd)
                    except OSError:
                        pass
            emit({"type": "terminal_output", "text": f"[terminal error: {exc}]\n"})
            emit({"type": "terminal_status", "running": False, "cwd": str(self.cwd)})
            return False

    def _on_readable(self) -> None:
        if self.master_fd is None:
            return
        try:
            data = os.read(self.master_fd, 8192)
        except BlockingIOError:
            return
        except OSError:
            self.stop()
            return
        if not data:
            self.stop()
            return
        text = ide_services.strip_ansi(data.decode("utf-8", errors="replace"))
        if text:
            emit({"type": "terminal_output", "text": text})

    def write(self, data: str) -> None:
        if self.master_fd is None or not self.is_running():
            if not self.start():
                return
        try:
            assert self.master_fd is not None
            os.write(self.master_fd, data.encode("utf-8", errors="replace"))
        except OSError:
            self.stop()

    def resize(self, cols: int, rows: int) -> None:
        if self.master_fd is None:
            return
        try:
            import struct
            winsz = struct.pack("HHHH", max(4, int(rows)), max(10, int(cols)), 0, 0)
            fcntl.ioctl(self.master_fd, termios.TIOCSWINSZ, winsz)
        except OSError:
            pass

    def stop(self) -> None:
        if self.master_fd is not None:
            if self._reader_attached:
                try:
                    self.loop.remove_reader(self.master_fd)
                except Exception:
                    pass
                self._reader_attached = False
            try:
                os.close(self.master_fd)
            except OSError:
                pass
            self.master_fd = None
        if self.proc is not None:
            if self.proc.poll() is None:
                try:
                    os.killpg(os.getpgid(self.proc.pid), signal.SIGTERM)
                except OSError:
                    try:
                        self.proc.terminate()
                    except OSError:
                        pass
                try:
                    self.proc.wait(timeout=1.0)
                except subprocess.TimeoutExpired:
                    try:
                        self.proc.kill()
                    except OSError:
                        pass
            self.proc = None
            emit({"type": "terminal_status", "running": False, "cwd": str(self.cwd)})


def rgb_int_to_hex(val: int | None, fallback: str) -> str:
    if val is None or val < 0:
        return fallback
    return f"#{val & 0xFFFFFF:06x}"


def emit(payload: dict[str, Any]) -> None:
    try:
        sys.stdout.write(json.dumps(payload, separators=(",", ":")) + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        os._exit(0)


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


def write_ryoku_status(state: dict[str, Any] | None, online: bool = True) -> None:
    """Atomically write NeoChud live status to $XDG_CACHE_HOME/ryoku/ide_status.json.

    Fails silently if the cache directory cannot be created or written so editor
    responsiveness is never affected.
    """
    try:
        cache_home = Path(os.environ.get("XDG_CACHE_HOME", str(Path.home() / ".cache")))
        status_dir = cache_home / "ryoku"
        status_dir.mkdir(parents=True, exist_ok=True)
        target = status_dir / "ide_status.json"
        tmp = status_dir / f".ide_status.{os.getpid()}.tmp"
        if online and state:
            file_obj = state.get("file", {}) if isinstance(state.get("file"), dict) else {}
            payload = {
                "app": "NeoChud",
                "online": True,
                "mode": state.get("mode", "NORMAL"),
                "cwd": state.get("cwd", ""),
                "file": file_obj.get("name", "[No Name]"),
                "path": file_obj.get("path", ""),
                "filetype": file_obj.get("filetype", "text"),
                "modified": bool(file_obj.get("modified", False)),
                "branch": (state.get("git") or {}).get("branch", ""),
                "diagnostics": state.get("diagnostics", {}),
                "lsp": state.get("lsp", []),
                "updatedAt": int(time.time()),
            }
        else:
            payload = {"app": "NeoChud", "online": False, "updatedAt": int(time.time())}
        tmp.write_text(json.dumps(payload, separators=(",", ":")), encoding="utf-8")
        os.replace(tmp, target)
    except OSError:
        pass


def open_in_ryofiles(target: Path) -> str | None:
    """Reveal a folder or file's parent directory in Ryoku's native RyoFiles."""
    folder = target if target.is_dir() else target.parent
    fm = shutil.which("ryofiles") or shutil.which("xdg-open")
    if not fm:
        return None
    try:
        subprocess.Popen(
            [fm, str(folder)],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        return Path(fm).name
    except OSError:
        return None


def detect_project(cwd: Path) -> dict[str, Any]:
    """Inspect workspace for frontend dev servers, Vercel config, tests, and formatters."""
    info: dict[str, Any] = {
        "hasPackageJson": False,
        "scripts": [],
        "framework": "",
        "devScript": "",
        "hasVercel": False,
        "vercelCli": bool(shutil.which("vercel")),
        "hasStaticHtml": False,
        "staticEntry": "",
        "hasPython": False,
        "hasGo": False,
        "hasRust": False,
        "testCmd": "",
        "nodeManager": "npm",
    }
    try:
        if (cwd / "pnpm-lock.yaml").exists():
            info["nodeManager"] = "pnpm"
        elif (cwd / "yarn.lock").exists():
            info["nodeManager"] = "yarn"
        elif (cwd / "bun.lockb").exists() or (cwd / "bun.lock").exists():
            info["nodeManager"] = "bun"

        pkg = cwd / "package.json"
        if pkg.is_file():
            info["hasPackageJson"] = True
            try:
                data = json.loads(pkg.read_text(encoding="utf-8", errors="replace"))
                scripts = data.get("scripts") if isinstance(data.get("scripts"), dict) else {}
                info["scripts"] = sorted(str(k) for k in scripts.keys())[:16]
                deps: dict[str, Any] = {}
                for sec in ("dependencies", "devDependencies"):
                    if isinstance(data.get(sec), dict):
                        deps.update(data[sec])
                if "next" in deps:
                    info["framework"] = "Next.js"
                elif "vite" in deps:
                    info["framework"] = "Vite"
                elif "astro" in deps:
                    info["framework"] = "Astro"
                elif "@sveltejs/kit" in deps or "svelte" in deps:
                    info["framework"] = "Svelte"
                elif "react" in deps:
                    info["framework"] = "React"
                for cand in ("dev", "start", "preview"):
                    if cand in scripts:
                        info["devScript"] = cand
                        break
                if "test" in scripts:
                    info["testCmd"] = f"{info['nodeManager']} test"
            except (OSError, json.JSONDecodeError):
                pass

        if (cwd / "vercel.json").is_file() or (cwd / ".vercel").is_dir():
            info["hasVercel"] = True

        for html_cand in ("index.html", "public/index.html", "src/index.html"):
            if (cwd / html_cand).is_file():
                info["hasStaticHtml"] = True
                info["staticEntry"] = html_cand
                break

        if (cwd / "pyproject.toml").is_file() or (cwd / "pytest.ini").is_file():
            info["hasPython"] = True
            if not info["testCmd"] and shutil.which("pytest"):
                info["testCmd"] = "pytest"
        if (cwd / "go.mod").is_file():
            info["hasGo"] = True
            if not info["testCmd"]:
                info["testCmd"] = "go test ./..."
        if (cwd / "Cargo.toml").is_file():
            info["hasRust"] = True
            if not info["testCmd"]:
                info["testCmd"] = "cargo test"
    except OSError:
        pass
    return info


def build_run_command(file_path: str, cwd: Path) -> list[str] | None:
    """Return a safe argv command to run the active file, or None if unsupported."""
    if not file_path or not os.path.isfile(file_path):
        return None
    p = Path(file_path)
    ext = p.suffix.lower()
    if ext == ".py":
        return ["python3", str(p)]
    if ext == ".lua":
        return ["nvim", "--headless", "-l", str(p)]
    if ext in (".js", ".mjs", ".cjs"):
        return ["node", str(p)]
    if ext in (".ts", ".tsx"):
        if shutil.which("tsx"):
            return ["tsx", str(p)]
        if shutil.which("bun"):
            return ["bun", "run", str(p)]
        return ["node", str(p)]
    if ext in (".sh", ".bash"):
        return ["bash", str(p)]
    if ext == ".go":
        return ["go", "run", str(p)]
    if ext == ".rs":
        if (cwd / "Cargo.toml").is_file():
            return ["cargo", "run"]
        return None
    if ext == ".c" and shutil.which("gcc"):
        return ["bash", "-lc", f'out=/tmp/neochud-run-$$; gcc "{p}" -o "$out" && "$out"; rc=$?; rm -f "$out"; exit $rc']
    if ext in (".cpp", ".cc", ".cxx") and shutil.which("g++"):
        return ["bash", "-lc", f'out=/tmp/neochud-run-$$; g++ "{p}" -o "$out" && "$out"; rc=$?; rm -f "$out"; exit $rc']
    if ext == ".qml" and shutil.which("qml6"):
        return ["qml6", str(p)]
    return None


def open_url_in_browser(url: str) -> bool:
    """Open an http:// or https:// URL safely in the default browser."""
    u = url.strip()
    if not (u.startswith("http://") or u.startswith("https://")):
        return False
    opener = shutil.which("xdg-open")
    if not opener:
        return False
    try:
        subprocess.Popen(
            [opener, u],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            start_new_session=True,
        )
        return True
    except OSError:
        return False


def format_file_on_disk(file_path: str) -> tuple[bool, str]:
    """Run an installed formatter for `file_path` in-place."""
    if not file_path or not os.path.isfile(file_path):
        return False, "No saved file to format"
    ext = Path(file_path).suffix.lower()
    cmd: list[str] | None = None
    if ext == ".py" and shutil.which("ruff"):
        cmd = ["ruff", "format", file_path]
    elif ext == ".lua" and shutil.which("stylua"):
        cmd = ["stylua", file_path]
    elif ext == ".go" and shutil.which("gofmt"):
        cmd = ["gofmt", "-w", file_path]
    elif ext == ".rs" and shutil.which("rustfmt"):
        cmd = ["rustfmt", file_path]
    elif ext in (".js", ".jsx", ".ts", ".tsx", ".json", ".css", ".html", ".md") and shutil.which("prettier"):
        cmd = ["prettier", "--write", file_path]
    elif ext in (".c", ".cpp", ".h", ".hpp") and shutil.which("clang-format"):
        cmd = ["clang-format", "-i", file_path]
    if not cmd:
        return False, f"No formatter installed for {ext or 'this file'}"
    try:
        res = subprocess.run(cmd, capture_output=True, text=True, timeout=10.0, check=False)
        if res.returncode == 0:
            return True, f"Formatted with {cmd[0]}"
        return False, (res.stderr or res.stdout or "Format failed").strip()[:120]
    except (OSError, subprocess.SubprocessError) as exc:
        return False, str(exc)


def detect_agents() -> dict[str, dict[str, Any]]:
    """Detect installed Claude Code and Antigravity binaries."""
    home = Path.home()

    def find_bin(candidates: list[str], extra_paths: list[Path]) -> str:
        for name in candidates:
            hit = shutil.which(name)
            if hit:
                return hit
        for p in extra_paths:
            if p.exists() or p.is_symlink():
                # In sandboxed environments a symlink target may be unmounted, still report path
                return str(p)
        return ""

    claude_path = find_bin(["claude"], [home / ".local" / "bin" / "claude"])
    agy_path = find_bin(["agy"], [home / ".local" / "bin" / "agy"])
    ag_app_path = find_bin(["antigravity"], [Path("/usr/bin/antigravity")])

    return {
        "claude": {
            "available": bool(claude_path),
            "path": claude_path,
            "mode": "cli",
            "label": "Claude Code",
        },
        "antigravity": {
            "available": bool(agy_path or ag_app_path),
            "path": agy_path or ag_app_path,
            "mode": "cli" if agy_path else ("app" if ag_app_path else "missing"),
            "label": "Antigravity",
        },
    }


def extract_outline(file_path: str, filetype: str) -> list[dict[str, Any]]:
    if not file_path or not os.path.isfile(file_path):
        return []
    ft = (filetype or "").lower()
    if ft in ("", "text"):
        ft = EXT_TO_LANG.get(Path(file_path).suffix.lower(), "")
    active = [(pat, kind) for lang, pat, kind in OUTLINE_PATTERNS if lang == ft]
    if not active:
        return []
    items: list[dict[str, Any]] = []
    try:
        with open(file_path, "r", encoding="utf-8", errors="replace") as f:
            for idx, line in enumerate(f, start=1):
                if idx > 5000:
                    break
                for pat, kind in active:
                    m = pat.match(line)
                    if m:
                        name = f"{m.group(1)} {m.group(2)}" if kind == "heading" else m.group(1)
                        items.append({"line": idx, "name": name, "kind": kind})
                        break
    except OSError:
        return []
    return items[:250]


def git_status_map(cwd: Path) -> tuple[str, dict[str, str]]:
    branch = ""
    statuses: dict[str, str] = {}
    try:
        b = subprocess.run(
            ["git", "-C", str(cwd), "branch", "--show-current"],
            capture_output=True, text=True, timeout=1.5, check=False,
        )
        if b.returncode == 0 and b.stdout.strip():
            branch = b.stdout.strip()
        else:
            b2 = subprocess.run(
                ["git", "-C", str(cwd), "rev-parse", "--short", "HEAD"],
                capture_output=True, text=True, timeout=1.5, check=False,
            )
            if b2.returncode == 0:
                branch = b2.stdout.strip()
        s = subprocess.run(
            ["git", "-C", str(cwd), "status", "--porcelain", "-uall"],
            capture_output=True, text=True, timeout=2.0, check=False,
        )
        if s.returncode == 0:
            root_res = subprocess.run(
                ["git", "-C", str(cwd), "rev-parse", "--show-toplevel"],
                capture_output=True, text=True, timeout=1.5, check=False,
            )
            repo_root = Path(root_res.stdout.strip()) if root_res.returncode == 0 else cwd
            for raw in s.stdout.splitlines():
                if len(raw) < 4:
                    continue
                code = raw[:2]
                rel = raw[3:].strip()
                if " -> " in rel:
                    rel = rel.split(" -> ", 1)[1]
                abs_p = str((repo_root / rel.strip('"')).resolve())
                if code == "??":
                    statuses[abs_p] = "U"
                elif "M" in code:
                    statuses[abs_p] = "M"
                elif "A" in code:
                    statuses[abs_p] = "A"
                elif "D" in code:
                    statuses[abs_p] = "D"
                else:
                    statuses[abs_p] = "M"
    except (OSError, subprocess.SubprocessError):
        pass
    return branch, statuses


def _fuzzy_score(query: str, text: str) -> int:
    if not query:
        return 1
    if query in text:
        base = 200 + (80 if text.endswith(query) or ("/" + query) in text else 0)
        return base - len(text)
    qi = score = streak = 0
    for ch in text:
        if qi < len(query) and ch == query[qi]:
            qi += 1
            streak += 1
            score += 5 + streak * 2
        else:
            streak = 0
    return score if qi == len(query) else 0


class NvimGrid:
    """Maintains Neovim ext_linegrid state and builds compact render spans."""

    def __init__(self, cols: int = 100, rows: int = 34) -> None:
        self.cols = cols
        self.rows = rows
        self.default_fg = "#f0dddb"
        self.default_bg = "#14100f"
        self.default_sp = "#fdb1ab"
        self.hl_attrs: dict[int, dict[str, Any]] = {0: {}}
        self.cells: list[list[tuple[str, int]]] = [[(" ", 0) for _ in range(cols)] for _ in range(rows)]
        self.dirty: set[int] = set(range(rows))
        self.cursor_row = 0
        self.cursor_col = 0
        self.mode_info: list[dict[str, Any]] = []
        self.mode_name = "normal"
        self.cursor_shape = "block"
        self.needs_full = True

    def resize(self, cols: int, rows: int) -> None:
        self.cols = max(10, int(cols))
        self.rows = max(4, int(rows))
        self.clear()
        self.needs_full = True

    def clear(self) -> None:
        self.cells = [[(" ", 0) for _ in range(self.cols)] for _ in range(self.rows)]
        self.dirty = set(range(self.rows))

    def set_default_colors(self, fg: int, bg: int, sp: int) -> None:
        if fg >= 0:
            self.default_fg = rgb_int_to_hex(fg, self.default_fg)
        if bg >= 0:
            self.default_bg = rgb_int_to_hex(bg, self.default_bg)
        if sp >= 0:
            self.default_sp = rgb_int_to_hex(sp, self.default_sp)
        self.dirty = set(range(self.rows))
        self.needs_full = True

    def define_hl(self, hl_id: int, rgb_attr: dict[str, Any]) -> None:
        self.hl_attrs[int(hl_id)] = rgb_attr if isinstance(rgb_attr, dict) else {}

    def _resolve_hl(self, hl_id: int) -> tuple[str, str, int]:
        attr = self.hl_attrs.get(hl_id, {})
        fg = rgb_int_to_hex(attr.get("foreground"), self.default_fg)
        bg = rgb_int_to_hex(attr.get("background"), self.default_bg)
        if attr.get("reverse"):
            fg, bg = bg, fg
        flags = (
            (1 if attr.get("bold") else 0)
            | (2 if attr.get("italic") else 0)
            | (4 if attr.get("underline") or attr.get("undercurl") else 0)
            | (8 if attr.get("strikethrough") else 0)
        )
        return fg, bg, flags

    def apply_line(self, row: int, col_start: int, cells: list[list[Any]]) -> None:
        if row < 0 or row >= self.rows:
            return
        line = self.cells[row]
        col = col_start
        hl_id = 0
        for cell in cells:
            text = cell[0] if len(cell) >= 1 else " "
            if isinstance(text, bytes):
                text = text.decode("utf-8", errors="replace")
            if len(cell) >= 2:
                hl_id = int(cell[1])
            repeat = int(cell[2]) if len(cell) >= 3 else 1
            for _ in range(repeat):
                if 0 <= col < self.cols:
                    line[col] = (text, hl_id)
                col += 1
        self.dirty.add(row)

    def apply_scroll(self, top: int, bot: int, left: int, right: int, rows: int, _cols: int) -> None:
        top = max(0, top)
        bot = min(self.rows, bot)
        left = max(0, left)
        right = min(self.cols, right)
        if rows == 0 or bot <= top or right <= left:
            return
        if abs(rows) >= (bot - top):
            return
        if rows > 0:
            for dst in range(top, bot - rows):
                self.cells[dst][left:right] = self.cells[dst + rows][left:right]
                self.dirty.add(dst)
        else:
            for dst in range(bot - 1, top - rows - 1, -1):
                self.cells[dst][left:right] = self.cells[dst + rows][left:right]
                self.dirty.add(dst)

    def set_mode_info(self, mode_info: list[dict[str, Any]]) -> None:
        self.mode_info = mode_info

    def set_mode(self, mode_name: str, mode_idx: int) -> None:
        self.mode_name = mode_name
        if 0 <= mode_idx < len(self.mode_info):
            self.cursor_shape = str(self.mode_info[mode_idx].get("cursor_shape", "block"))

    def build_row_payload(self, row: int) -> dict[str, Any]:
        line = self.cells[row]
        bgs: list[dict[str, Any]] = []
        runs: list[dict[str, Any]] = []

        cur_bg = None
        bg_start = 0
        for c, (_ch, hl_id) in enumerate(line):
            _fg, bg, _flags = self._resolve_hl(hl_id)
            if bg != cur_bg:
                if cur_bg is not None and cur_bg != self.default_bg:
                    bgs.append({"x": bg_start, "w": c - bg_start, "c": cur_bg})
                cur_bg = bg
                bg_start = c
        if cur_bg is not None and cur_bg != self.default_bg:
            bgs.append({"x": bg_start, "w": self.cols - bg_start, "c": cur_bg})

        cur_key: tuple[str, int] | None = None
        run_start = 0
        buf: list[str] = []
        for c, (ch, hl_id) in enumerate(line):
            # Flush run before a wide-character continuation cell so column offsets never drift
            if ch == "":
                if cur_key is not None and buf:
                    text = "".join(buf)
                    if text.strip() != "" or (cur_key[1] & 12):
                        runs.append({"x": run_start, "t": text, "c": cur_key[0], "f": cur_key[1]})
                    cur_key = None
                    buf = []
                continue
            fg, _bg, flags = self._resolve_hl(hl_id)
            key = (fg, flags)
            if cur_key is None:
                cur_key = key
                run_start = c
                buf = [ch]
            elif key == cur_key:
                buf.append(ch)
            else:
                text = "".join(buf)
                if text.strip() != "" or (cur_key[1] & 12):
                    runs.append({"x": run_start, "t": text, "c": cur_key[0], "f": cur_key[1]})
                cur_key = key
                run_start = c
                buf = [ch]
        if cur_key is not None and buf:
            text = "".join(buf)
            if text.strip() != "" or (cur_key[1] & 12):
                runs.append({"x": run_start, "t": text, "c": cur_key[0], "f": cur_key[1]})

        return {"r": row, "bgs": bgs, "runs": runs}

    def drain_frame(self) -> dict[str, Any]:
        rows_to_send = list(range(self.rows)) if self.needs_full else sorted(self.dirty)
        full = self.needs_full
        self.dirty.clear()
        self.needs_full = False
        return {
            "type": "frame",
            "full": full,
            "cols": self.cols,
            "rows": self.rows,
            "defaultBg": self.default_bg,
            "defaultFg": self.default_fg,
            "cursor": {"row": self.cursor_row, "col": self.cursor_col, "shape": self.cursor_shape},
            "mode": self.mode_name,
            "dirtyRows": [self.build_row_payload(r) for r in rows_to_send],
        }


class RyokuNvimBridge:
    def __init__(self, args: argparse.Namespace) -> None:
        self.project_root = Path(args.ide_root).resolve()
        self.cwd = Path(args.cwd).resolve()
        self.socket_path = Path(args.socket)
        self.initial_file = args.file or ""
        self.use_user_config = bool(args.use_user_config)
        self.attach_only = bool(args.attach_only)
        self.extra_nvim_args: list[str] = list(args.nvim_arg or [])
        self.cols = args.cols
        self.rows = args.rows

        self.nvim_proc: subprocess.Popen[bytes] | None = None
        self.reader: asyncio.StreamReader | None = None
        self.writer: asyncio.StreamWriter | None = None
        self.unpacker = msgpack.Unpacker(raw=False, strict_map_key=False)
        self.next_msgid = 1
        self.pending: dict[int, asyncio.Future[Any]] = {}
        self.grid = NvimGrid(cols=self.cols, rows=self.rows)
        self.running = True
        self._state_dirty = False
        self._state_task: asyncio.Task[None] | None = None
        self._git_cache_ts = 0.0
        self._git_branch = ""
        self._git_statuses: dict[str, str] = {}
        self._last_file_path = ""
        self._last_diag_sig = ""
        self._last_buffers: list[dict[str, Any]] = []
        self._session_cursors: dict[str, list[int]] = {}
        self.format_on_save = False
        self.session_restore_enabled = True
        self.terminal: TerminalSession | None = None
        self._session_save_ts = 0.0

    def _spawn_nvim(self) -> None:
        try:
            if self.socket_path.exists():
                self.socket_path.unlink()
        except OSError:
            pass
        self.socket_path.parent.mkdir(parents=True, exist_ok=True)
        state_home = Path(os.environ.get("XDG_STATE_HOME", str(Path.home() / ".local" / "state")))
        try:
            (state_home / "ryoku-neovim-ide").mkdir(parents=True, exist_ok=True)
        except OSError:
            pass

        env = os.environ.copy()
        env["RYOKU_NEOVIM_SOCKET"] = str(self.socket_path)
        env["RYOKU_IDE_ROOT"] = str(self.project_root)
        if self.initial_file:
            env["RYOKU_IDE_FILE"] = self.initial_file

        nvim_bin = os.environ.get("RYOKU_REAL_NVIM", "nvim")
        cmd = [nvim_bin, "--headless", "--listen", str(self.socket_path)]
        if not self.use_user_config:
            cmd.extend(["-u", str(self.project_root / "lua" / "ryoku_ide" / "init.lua")])
        if self.extra_nvim_args:
            cmd.extend(self.extra_nvim_args)
        elif self.initial_file and os.path.isfile(self.initial_file):
            cmd.append(self.initial_file)

        self.nvim_proc = subprocess.Popen(
            cmd,
            cwd=str(self.cwd),
            env=env,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
        )

    async def _connect_socket(self) -> None:
        deadline = time.monotonic() + 8.0
        while time.monotonic() < deadline:
            if self.socket_path.exists():
                try:
                    self.reader, self.writer = await asyncio.open_unix_connection(str(self.socket_path))
                    return
                except (ConnectionRefusedError, FileNotFoundError, OSError):
                    pass
            if self.nvim_proc and self.nvim_proc.poll() is not None:
                stderr = self.nvim_proc.stderr.read().decode("utf-8", errors="replace") if self.nvim_proc.stderr else ""
                raise RuntimeError(f"Neovim exited early: {stderr.strip()}")
            await asyncio.sleep(0.05)
        raise RuntimeError(f"Timed out waiting for Neovim socket {self.socket_path}")

    async def request(self, method: str, params: list[Any]) -> Any:
        if not self.writer:
            raise RuntimeError("Not connected to Neovim")
        msgid = self.next_msgid
        self.next_msgid += 1
        fut: asyncio.Future[Any] = asyncio.get_running_loop().create_future()
        self.pending[msgid] = fut
        self.writer.write(msgpack.packb([0, msgid, method, params], use_bin_type=True))
        await self.writer.drain()
        return await asyncio.wait_for(fut, timeout=5.0)

    def notify(self, method: str, params: list[Any]) -> None:
        if self.writer:
            self.writer.write(msgpack.packb([2, method, params], use_bin_type=True))

    def _schedule_state_push(self) -> None:
        self._state_dirty = True
        if self._state_task is None or self._state_task.done():
            self._state_task = asyncio.create_task(self._debounced_state_push())

    async def _debounced_state_push(self) -> None:
        await asyncio.sleep(0.06)
        if self.running and self._state_dirty:
            self._state_dirty = False
            await self.push_state()

    def _refresh_git(self, force: bool = False) -> tuple[str, dict[str, str]]:
        now = time.monotonic()
        if force or (now - self._git_cache_ts) > 2.5:
            self._git_branch, self._git_statuses = git_status_map(self.cwd)
            self._git_cache_ts = now
        return self._git_branch, self._git_statuses

    async def push_state(self, force_git: bool = False) -> None:
        try:
            state = await self.request("nvim_exec_lua", [STATE_FALLBACK_LUA, []])
            if isinstance(state, dict):
                branch, _ = self._refresh_git(force=force_git)
                state.setdefault("git", {})["branch"] = branch
                state["socket"] = str(self.socket_path)
                file_obj = state.get("file", {})
                file_path = file_obj.get("path", "") if isinstance(file_obj, dict) else ""
                file_ft = file_obj.get("filetype", "") if isinstance(file_obj, dict) else ""
                write_ryoku_status(state, online=True)
                emit({"type": "state", "state": state})

                # Track open buffers & cursor positions for session restore
                if isinstance(state.get("buffers"), list):
                    self._last_buffers = state["buffers"]
                cur = state.get("cursor") or {}
                if file_path and isinstance(cur, dict):
                    self._session_cursors[file_path] = [int(cur.get("line", 1)), int(cur.get("col", 1))]
                if self.session_restore_enabled and (time.monotonic() - self._session_save_ts) > 2.0:
                    ide_services.save_session(self.cwd, self._last_buffers, file_path, self._session_cursors)
                    self._session_save_ts = time.monotonic()

                # Push updated diagnostics list automatically when counts change
                d_counts = state.get("diagnostics") or {}
                d_sig = f"{d_counts.get('errors', 0)}:{d_counts.get('warnings', 0)}:{d_counts.get('info', 0)}:{d_counts.get('hints', 0)}:{file_path}"
                if d_sig != self._last_diag_sig:
                    self._last_diag_sig = d_sig
                    await self._push_diagnostics()

                if file_path != self._last_file_path:
                    self._last_file_path = file_path
                    emit({"type": "outline", "path": file_path, "items": extract_outline(file_path, file_ft)})
        except Exception as exc:
            emit({"type": "log", "level": "warn", "message": f"state error: {exc}"})

    def _handle_redraw(self, batches: list[list[Any]]) -> None:
        flushed = False
        for batch in batches:
            if not batch:
                continue
            event = batch[0]
            for ev_args in batch[1:]:
                if event == "grid_resize":
                    self.grid.resize(ev_args[1], ev_args[2])
                elif event == "grid_clear":
                    self.grid.clear()
                elif event == "default_colors_set":
                    self.grid.set_default_colors(ev_args[0], ev_args[1], ev_args[2])
                elif event == "hl_attr_define":
                    self.grid.define_hl(ev_args[0], ev_args[1])
                elif event == "grid_line":
                    self.grid.apply_line(ev_args[1], ev_args[2], ev_args[3])
                elif event == "grid_scroll":
                    self.grid.apply_scroll(*ev_args[1:])
                elif event == "grid_cursor_goto":
                    self.grid.cursor_row, self.grid.cursor_col = int(ev_args[1]), int(ev_args[2])
                elif event == "mode_info_set" and isinstance(ev_args[1], list):
                    self.grid.set_mode_info(ev_args[1])
                elif event == "mode_change":
                    self.grid.set_mode(str(ev_args[0]), int(ev_args[1]))
                elif event == "flush":
                    flushed = True
        if flushed:
            emit(self.grid.drain_frame())
            self._schedule_state_push()

    async def _read_nvim_loop(self) -> None:
        assert self.reader is not None
        while self.running:
            chunk = await self.reader.read(65536)
            if not chunk:
                break
            self.unpacker.feed(chunk)
            for msg in self.unpacker:
                if not isinstance(msg, list) or len(msg) < 3:
                    continue
                if msg[0] == 1:
                    fut = self.pending.pop(msg[1], None)
                    if fut and not fut.done():
                        fut.set_exception(RuntimeError(str(msg[2]))) if msg[2] is not None else fut.set_result(msg[3])
                elif msg[0] == 2 and msg[1] == "redraw":
                    self._handle_redraw(msg[2])
        if self.running:
            emit({"type": "disconnected"})
            self.running = False

    def _list_dir(self, dir_path: str) -> dict[str, Any]:
        target = safe_resolve_in_root(self.cwd, dir_path or str(self.cwd))
        if not target or not target.is_dir():
            return {"type": "dir", "path": dir_path, "entries": []}
        _branch, statuses = self._refresh_git()
        entries: list[dict[str, Any]] = []
        try:
            for item in sorted(target.iterdir(), key=lambda p: (not p.is_dir(), p.name.lower())):
                if item.name in IGNORED_DIRS:
                    continue
                is_dir = item.is_dir()
                abs_str = str(item)
                git_flag = statuses.get(abs_str, "")
                if is_dir and not git_flag:
                    prefix = abs_str + os.sep
                    if any(k.startswith(prefix) for k in statuses):
                        git_flag = "M"
                try:
                    rel = str(item.relative_to(self.cwd))
                except ValueError:
                    rel = item.name
                entries.append({"name": item.name, "path": abs_str, "rel": rel, "isDir": is_dir, "git": git_flag})
        except OSError:
            pass
        return {"type": "dir", "path": str(target), "entries": entries}

    def _search_files(self, query: str = "") -> dict[str, Any]:
        q = query.strip().lower()
        results: list[dict[str, Any]] = []
        count = 0
        for root, dirs, files in os.walk(self.cwd):
            dirs[:] = sorted(d for d in dirs if d not in IGNORED_DIRS)
            for fname in sorted(files):
                count += 1
                if count > 4000:
                    break
                full = Path(root) / fname
                try:
                    rel = str(full.relative_to(self.cwd))
                except ValueError:
                    continue
                score = _fuzzy_score(q, rel.lower()) if q else 1
                if score > 0:
                    results.append({"name": fname, "rel": rel, "path": str(full), "score": score})
            if count > 4000:
                break
        if q:
            results.sort(key=lambda r: (-r["score"], len(r["rel"]), r["rel"]))
        return {"type": "files", "query": query, "items": results[:80]}

    def _search_in_files(
        self,
        query: str,
        replace_text: str | None = None,
        case_sensitive: bool = False,
        whole_word: bool = False,
        is_regex: bool = False,
    ) -> dict[str, Any]:
        return ide_services.search_in_files(
            self.cwd,
            query,
            replace_text=replace_text,
            case_sensitive=case_sensitive,
            whole_word=whole_word,
            is_regex=is_regex,
        )

    async def _push_diagnostics(self) -> None:
        try:
            res = await self.request("nvim_exec_lua", [DIAGNOSTICS_LUA, []])
            if isinstance(res, dict):
                emit({
                    "type": "diagnostics",
                    "items": res.get("items") or [],
                    "counts": res.get("counts") or {"errors": 0, "warnings": 0, "info": 0, "hints": 0},
                })
        except Exception:
            pass

    async def _save_active_buffer(self) -> None:
        """Save current buffer and optionally run formatter when format_on_save is enabled."""
        try:
            await self.request("nvim_command", ["write"])
            cur_path = await self.request("nvim_call_function", ["expand", ["%:p"]])
            if self.format_on_save and isinstance(cur_path, str) and cur_path and os.path.isfile(cur_path):
                ok, msg = format_file_on_disk(cur_path)
                if ok:
                    await self.request("nvim_command", ["silent! checktime"])
                    await self.request("nvim_command", ["silent! edit!"])
                    emit({"type": "toast", "level": "info", "message": f"Saved & {msg.lower()}"})
                else:
                    emit({"type": "toast", "level": "warn", "message": f"Saved ({msg})"})
            await self.push_state(force_git=True)
            emit({"type": "git_status", "data": ide_services.git_panel_status(self.cwd)})
        except Exception as exc:
            emit({"type": "toast", "level": "error", "message": str(exc)})

    async def _restore_session(self) -> None:
        if not self.session_restore_enabled or self.initial_file or self.extra_nvim_args:
            return
        sess = ide_services.load_session(self.cwd)
        if not sess.get("found"):
            return
        open_files = sess.get("openFiles") or []
        active_file = sess.get("activeFile") or ""
        cursors = sess.get("cursors") or {}
        restored = 0
        for fp in open_files:
            try:
                await self._open_in_nvim(Path(fp))
                cur = cursors.get(fp)
                if cur:
                    await self.request("nvim_command", [f"silent! call cursor({int(cur[0])}, {int(cur[1])})"])
                restored += 1
            except Exception:
                continue
        if active_file:
            try:
                await self._open_in_nvim(Path(active_file))
                cur = cursors.get(active_file)
                if cur:
                    await self.request("nvim_command", [f"silent! call cursor({int(cur[0])}, {int(cur[1])})"])
            except Exception:
                pass
        if restored > 0:
            emit({"type": "toast", "level": "info", "message": f"Restored {restored} tab(s) from last session"})

    async def _open_in_nvim(self, target: Path) -> None:
        escaped = await self.request("nvim_call_function", ["fnameescape", [str(target)]])
        await self.request("nvim_command", [f"edit {escaped}"])

    async def _close_buffer_for_path(self, target: Path) -> None:
        lua = """
local target = ...
local is_prefix = target .. '/'
for _, b in ipairs(vim.api.nvim_list_bufs()) do
  if vim.api.nvim_buf_is_valid(b) then
    local name = vim.api.nvim_buf_get_name(b)
    if name == target or name:sub(1, #is_prefix) == is_prefix then
      pcall(vim.api.nvim_buf_delete, b, { force = true })
    end
  end
end
"""
        await self.request("nvim_exec_lua", [lua, [str(target)]])

    async def _repoint_buffer_for_rename(self, old_path: Path, new_path: Path) -> None:
        lua = """
local old_p, new_p = ...
for _, b in ipairs(vim.api.nvim_list_bufs()) do
  if vim.api.nvim_buf_is_valid(b) then
    local name = vim.api.nvim_buf_get_name(b)
    if name == old_p then
      pcall(vim.api.nvim_buf_set_name, b, new_p)
      if vim.api.nvim_get_current_buf() == b and not vim.bo[b].modified then
        pcall(vim.cmd, 'silent! edit!')
      end
    elseif name:sub(1, #old_p + 1) == old_p .. '/' then
      pcall(vim.api.nvim_buf_set_name, b, new_p .. name:sub(#old_p + 1))
    end
  end
end
"""
        await self.request("nvim_exec_lua", [lua, [str(old_path), str(new_path)]])

    async def _handle_ui_command(self, cmd: dict[str, Any]) -> None:
        ctype = cmd.get("type", "")
        if ctype == "input":
            keys = cmd.get("keys", "")
            if keys:
                self.notify("nvim_input", [keys])
        elif ctype == "mouse":
            self.notify(
                "nvim_input_mouse",
                [
                    str(cmd.get("button", "left")),
                    str(cmd.get("action", "press")),
                    str(cmd.get("mod", "")),
                    0,
                    int(cmd.get("row", 0)),
                    int(cmd.get("col", 0)),
                ],
            )
        elif ctype == "resize":
            self.notify("nvim_ui_try_resize", [max(10, int(cmd.get("cols", 80))), max(4, int(cmd.get("rows", 24)))])
        elif ctype == "open":
            path = str(cmd.get("path", ""))
            if path:
                await self._open_in_nvim(Path(path))
                await self.push_state(force_git=True)
        elif ctype == "goto_line":
            line = max(1, int(cmd.get("line", 1)))
            await self.request("nvim_command", [f"normal! {line}Gzz"])
            await self.push_state()
        elif ctype == "insert_snippet":
            text = str(cmd.get("text", ""))
            if text:
                lines = text.splitlines()
                if text.endswith("\n"):
                    lines.append("")
                linewise = "\n" in text
                lua = "local lines, lw = ...; vim.api.nvim_put(lines, lw and 'l' or 'c', true, true)"
                try:
                    await self.request("nvim_exec_lua", [lua, [lines, linewise]])
                except Exception as exc:
                    emit({"type": "toast", "level": "error", "message": str(exc)})
                await self.push_state()
        elif ctype == "cmd":
            ex_cmd = str(cmd.get("command", "")).strip()
            if ex_cmd:
                try:
                    await self.request("nvim_command", [ex_cmd])
                except Exception as exc:
                    emit({"type": "toast", "level": "error", "message": str(exc)})
                await self.push_state(force_git=(ex_cmd.startswith("w") or ex_cmd.startswith("e")))
        elif ctype == "list_dir":
            emit(self._list_dir(str(cmd.get("path", str(self.cwd)))))
        elif ctype == "search_files":
            emit(self._search_files(str(cmd.get("query", ""))))
        elif ctype == "search_in_files":
            repl = cmd.get("replace")
            emit(
                self._search_in_files(
                    str(cmd.get("query", "")),
                    replace_text=str(repl) if repl is not None else None,
                    case_sensitive=bool(cmd.get("caseSensitive", False)),
                    whole_word=bool(cmd.get("wholeWord", False)),
                    is_regex=bool(cmd.get("isRegex", False)),
                )
            )
        elif ctype == "replace_in_files":
            sel = cmd.get("selectedIds")
            res = ide_services.replace_in_files(
                self.cwd,
                str(cmd.get("query", "")),
                str(cmd.get("replace", "")),
                selected_ids=list(sel) if isinstance(sel, list) else None,
                case_sensitive=bool(cmd.get("caseSensitive", False)),
                whole_word=bool(cmd.get("wholeWord", False)),
                is_regex=bool(cmd.get("isRegex", False)),
            )
            emit({"type": "replace_result", "result": res})
            if res.get("ok"):
                try:
                    await self.request("nvim_command", ["silent! checktime"])
                except Exception:
                    pass
                emit({"type": "toast", "level": "info", "message": f"Replaced {res['replacements']} match(es) in {res['filesChanged']} file(s)"})
                await self.push_state(force_git=True)
                emit({"type": "git_status", "data": ide_services.git_panel_status(self.cwd)})
            else:
                emit({"type": "toast", "level": "error", "message": res.get("error", "Replace failed")})
        elif ctype == "save_file":
            await self._save_active_buffer()
        elif ctype == "set_option":
            key = str(cmd.get("key", ""))
            val = cmd.get("value")
            if key == "formatOnSave":
                self.format_on_save = bool(val)
            elif key == "sessionRestore":
                self.session_restore_enabled = bool(val)
        elif ctype == "get_diagnostics":
            await self._push_diagnostics()
        elif ctype == "lsp_definition":
            lua = "return _G.NeoChudLspDefinition and _G.NeoChudLspDefinition() or { ok = false, message = 'No LSP attached' }"
            try:
                res = await self.request("nvim_exec_lua", [lua, []])
                if isinstance(res, dict):
                    if res.get("ok") and not res.get("jumped"):
                        emit({"type": "lsp_locations", "title": res.get("title", "Definitions"), "items": res.get("items") or []})
                    elif not res.get("ok"):
                        emit({"type": "toast", "level": "warn", "message": res.get("message", "No definition found")})
                await self.push_state()
            except Exception as exc:
                emit({"type": "toast", "level": "warn", "message": str(exc)})
        elif ctype == "lsp_references":
            lua = "return _G.NeoChudLspReferences and _G.NeoChudLspReferences() or { ok = false, message = 'No LSP attached' }"
            try:
                res = await self.request("nvim_exec_lua", [lua, []])
                if isinstance(res, dict):
                    if res.get("ok"):
                        emit({"type": "lsp_locations", "title": res.get("title", "References"), "items": res.get("items") or []})
                    else:
                        emit({"type": "toast", "level": "warn", "message": res.get("message", "No references found")})
            except Exception as exc:
                emit({"type": "toast", "level": "warn", "message": str(exc)})
        elif ctype == "lsp_hover":
            lua = "return _G.NeoChudLspHover and _G.NeoChudLspHover() or { ok = false, message = 'No LSP attached' }"
            try:
                res = await self.request("nvim_exec_lua", [lua, []])
                if isinstance(res, dict):
                    if res.get("ok"):
                        emit({"type": "lsp_hover", "data": res})
                    else:
                        emit({"type": "toast", "level": "warn", "message": res.get("message", "No hover info")})
            except Exception as exc:
                emit({"type": "toast", "level": "warn", "message": str(exc)})
        elif ctype == "lsp_rename":
            new_name = str(cmd.get("newName", "")).strip()
            lua = "local n = ...; return _G.NeoChudLspRename and _G.NeoChudLspRename(n) or { ok = false, message = 'No LSP attached' }"
            try:
                res = await self.request("nvim_exec_lua", [lua, [new_name]])
                if isinstance(res, dict):
                    emit({"type": "toast", "level": "info" if res.get("ok") else "warn", "message": res.get("message", "")})
                await self.push_state()
            except Exception as exc:
                emit({"type": "toast", "level": "error", "message": str(exc)})
        elif ctype == "git_status":
            emit({"type": "git_status", "data": ide_services.git_panel_status(self.cwd)})
        elif ctype == "git_diff":
            emit({"type": "git_diff", "data": ide_services.git_diff(self.cwd, str(cmd.get("path", "")), bool(cmd.get("staged", False)))})
        elif ctype == "git_stage":
            ok, msg = ide_services.git_stage(self.cwd, str(cmd.get("path", "")))
            emit({"type": "toast", "level": "info" if ok else "error", "message": msg})
            emit({"type": "git_status", "data": ide_services.git_panel_status(self.cwd)})
            await self.push_state(force_git=True)
            emit({"type": "refresh_tree"})
        elif ctype == "git_unstage":
            ok, msg = ide_services.git_unstage(self.cwd, str(cmd.get("path", "")))
            emit({"type": "toast", "level": "info" if ok else "error", "message": msg})
            emit({"type": "git_status", "data": ide_services.git_panel_status(self.cwd)})
            await self.push_state(force_git=True)
            emit({"type": "refresh_tree"})
        elif ctype == "git_commit":
            ok, msg = ide_services.git_commit(self.cwd, str(cmd.get("message", "")))
            emit({"type": "git_commit_result", "ok": ok, "message": msg})
            emit({"type": "toast", "level": "info" if ok else "error", "message": msg})
            emit({"type": "git_status", "data": ide_services.git_panel_status(self.cwd)})
            await self.push_state(force_git=True)
            emit({"type": "refresh_tree"})
        elif ctype == "git_push":
            # Only triggered after explicit user confirmation in the UI
            ok, msg = ide_services.git_push(self.cwd)
            emit({"type": "toast", "level": "info" if ok else "error", "message": msg})
            emit({"type": "git_status", "data": ide_services.git_panel_status(self.cwd)})
        elif ctype == "terminal_start":
            if self.terminal:
                self.terminal.start(str(cmd.get("command", "")))
        elif ctype == "terminal_input":
            if self.terminal:
                self.terminal.write(str(cmd.get("data", "")))
        elif ctype == "terminal_resize":
            if self.terminal:
                self.terminal.resize(int(cmd.get("cols", 80)), int(cmd.get("rows", 16)))
        elif ctype == "terminal_stop":
            if self.terminal:
                self.terminal.stop()
        elif ctype == "dap_status":
            lua = "return _G.NeoChudDapStatus and _G.NeoChudDapStatus() or { installed = false, active = false, status = 'nvim-dap not installed', installHint = 'Add mfussenegger/nvim-dap to your Neovim config.', breakpoints = {}, frames = {}, variables = {} }"
            try:
                res = await self.request("nvim_exec_lua", [lua, []])
                if isinstance(res, dict):
                    emit({"type": "dap_status", "data": res})
            except Exception as exc:
                emit({"type": "toast", "level": "warn", "message": str(exc)})
        elif ctype == "dap_action":
            kind = str(cmd.get("action", ""))
            lua = "local k = ...; return _G.NeoChudDapAction and _G.NeoChudDapAction(k) or { ok = false, message = 'nvim-dap not available' }"
            try:
                res = await self.request("nvim_exec_lua", [lua, [kind]])
                if isinstance(res, dict):
                    if res.get("state"):
                        emit({"type": "dap_status", "data": res["state"]})
                    if res.get("message"):
                        emit({"type": "toast", "level": "info" if res.get("ok") else "warn", "message": res["message"]})
            except Exception as exc:
                emit({"type": "toast", "level": "warn", "message": str(exc)})
        elif ctype == "discover_tests":
            emit({"type": "tests_data", "data": ide_services.discover_tests(self.cwd)})
        elif ctype == "run_tests":
            res = await asyncio.get_running_loop().run_in_executor(None, ide_services.run_tests, self.cwd)
            emit({"type": "tests_data", "data": res})
        elif ctype == "template_tools":
            emit({"type": "template_tools", "tools": ide_services.available_template_tools()})
        elif ctype == "create_template":
            ok, msg, entry = ide_services.create_project_template(
                self.cwd, str(cmd.get("template", "")), str(cmd.get("name", ""))
            )
            emit({"type": "toast", "level": "info" if ok else "error", "message": msg})
            if ok:
                emit({"type": "refresh_tree"})
                if entry and os.path.isfile(entry):
                    await self._open_in_nvim(Path(entry))
                await self.push_state(force_git=True)
        elif ctype == "split_v":
            await self.request("nvim_command", ["vsplit"])
            await self.push_state()
        elif ctype == "split_h":
            await self.request("nvim_command", ["split"])
            await self.push_state()
        elif ctype == "split_close":
            try:
                await self.request("nvim_command", ["close"])
            except Exception:
                pass
            await self.push_state()
        elif ctype == "split_equal":
            await self.request("nvim_command", ["wincmd ="])
            await self.push_state()
        elif ctype == "detect_project":
            emit({"type": "project_info", "info": detect_project(self.cwd)})
        elif ctype == "open_url":
            url = str(cmd.get("url", "")).strip()
            if open_url_in_browser(url):
                emit({"type": "toast", "level": "info", "message": f"Opened {url}"})
            else:
                emit({"type": "toast", "level": "warn", "message": "Invalid URL or missing xdg-open"})
        elif ctype == "run_file":
            raw_path = str(cmd.get("path", "")).strip()
            argv = build_run_command(raw_path, self.cwd)
            if not argv:
                emit({"type": "toast", "level": "warn", "message": "No runner configured for this file type"})
            elif shutil.which("kitty"):
                try:
                    subprocess.Popen(
                        ["kitty", "--directory", str(self.cwd), "--hold", *argv],
                        stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                        start_new_session=True,
                    )
                    emit({"type": "toast", "level": "info", "message": f"Running {Path(raw_path).name}"})
                except OSError as exc:
                    emit({"type": "toast", "level": "error", "message": str(exc)})
            else:
                emit({"type": "toast", "level": "warn", "message": "kitty is required to run programs"})
        elif ctype == "format_file":
            raw_path = str(cmd.get("path", "")).strip()
            ok, msg = format_file_on_disk(raw_path)
            if ok:
                try:
                    await self.request("nvim_command", ["silent! checktime"])
                    await self.request("nvim_command", ["silent! edit!"])
                except Exception:
                    pass
                emit({"type": "toast", "level": "info", "message": msg})
                await self.push_state()
            else:
                emit({"type": "toast", "level": "warn", "message": msg})
        elif ctype == "nav_back":
            self.notify("nvim_input", ["<C-o>"])
        elif ctype == "nav_forward":
            self.notify("nvim_input", ["<C-i>"])
        elif ctype == "outline":
            path = str(cmd.get("path", self._last_file_path))
            emit({"type": "outline", "path": path, "items": extract_outline(path, str(cmd.get("filetype", "")))})
        elif ctype == "check_agents":
            emit({"type": "agents", "agents": detect_agents()})
        elif ctype == "new_file":
            rel = str(cmd.get("path", "")).strip()
            target = safe_resolve_in_root(self.cwd, rel)
            if not target or target == self.cwd.resolve() or (target.exists() and target.is_dir()):
                emit({"type": "toast", "level": "error", "message": "Invalid file path"})
                return
            try:
                target.parent.mkdir(parents=True, exist_ok=True)
                if not target.exists():
                    target.touch()
                await self._open_in_nvim(target)
                emit({"type": "refresh_tree"})
                emit(self._list_dir(str(target.parent)))
                emit({"type": "toast", "level": "info", "message": f"Created {target.name}"})
                await self.push_state(force_git=True)
            except OSError as exc:
                emit({"type": "toast", "level": "error", "message": str(exc)})
        elif ctype == "new_dir":
            rel = str(cmd.get("path", "")).strip()
            target = safe_resolve_in_root(self.cwd, rel)
            if not target or target == self.cwd.resolve() or (target.exists() and target.is_file()):
                emit({"type": "toast", "level": "error", "message": "Invalid folder path"})
                return
            try:
                target.mkdir(parents=True, exist_ok=True)
                emit({"type": "refresh_tree"})
                emit(self._list_dir(str(target.parent)))
                emit({"type": "toast", "level": "info", "message": f"Created folder {target.name}"})
            except OSError as exc:
                emit({"type": "toast", "level": "error", "message": str(exc)})
        elif ctype == "rename_path":
            old_p = safe_resolve_in_root(self.cwd, str(cmd.get("oldPath", "")).strip())
            new_p = safe_resolve_in_root(self.cwd, str(cmd.get("newPath", "")).strip())
            root_res = self.cwd.resolve()
            if not old_p or not new_p or old_p == root_res or new_p == root_res or not old_p.exists():
                emit({"type": "toast", "level": "error", "message": "Invalid rename path"})
                return
            if new_p.exists():
                emit({"type": "toast", "level": "error", "message": f"{new_p.name} already exists"})
                return
            try:
                new_p.parent.mkdir(parents=True, exist_ok=True)
                old_p.rename(new_p)
                await self._repoint_buffer_for_rename(old_p, new_p)
                emit({"type": "refresh_tree"})
                emit({"type": "toast", "level": "info", "message": f"Renamed to {new_p.name}"})
                await self.push_state(force_git=True)
            except OSError as exc:
                emit({"type": "toast", "level": "error", "message": str(exc)})
        elif ctype == "delete_path":
            target = safe_resolve_in_root(self.cwd, str(cmd.get("path", "")).strip())
            if not target or target == self.cwd.resolve() or not target.exists():
                emit({"type": "toast", "level": "error", "message": "Invalid delete path"})
                return
            try:
                await self._close_buffer_for_path(target)
                if target.is_dir():
                    shutil.rmtree(target)
                else:
                    target.unlink()
                emit({"type": "refresh_tree"})
                emit({"type": "toast", "level": "info", "message": f"Deleted {target.name}"})
                await self.push_state(force_git=True)
            except OSError as exc:
                emit({"type": "toast", "level": "error", "message": str(exc)})
        elif ctype == "save_as":
            rel = str(cmd.get("path", "")).strip()
            target = safe_resolve_in_root(self.cwd, rel)
            if not target or target == self.cwd.resolve() or (target.exists() and target.is_dir()):
                emit({"type": "toast", "level": "error", "message": "Invalid Save As path"})
                return
            try:
                target.parent.mkdir(parents=True, exist_ok=True)
                escaped = await self.request("nvim_call_function", ["fnameescape", [str(target)]])
                await self.request("nvim_command", [f"saveas! {escaped}"])
                emit({"type": "refresh_tree"})
                emit({"type": "toast", "level": "info", "message": f"Saved as {target.name}"})
                await self.push_state(force_git=True)
            except Exception as exc:
                emit({"type": "toast", "level": "error", "message": str(exc)})
        elif ctype == "copy_path":
            val = str(cmd.get("path", ""))
            if val and shutil.which("wl-copy"):
                try:
                    subprocess.run(["wl-copy", "--", val], check=False, timeout=1.5)
                    emit({"type": "toast", "level": "info", "message": "Copied path to clipboard"})
                except (OSError, subprocess.SubprocessError):
                    pass
        elif ctype == "complete":
            force = bool(cmd.get("force", False))
            lua = """
local force = ...
if _G.NeoChudComplete then
  return _G.NeoChudComplete({ force = force })
end
-- Minimal fallback when running user's native config without NeoChud Lua loaded
local mode = vim.api.nvim_get_mode().mode
if not force and not mode:find('^i') then
  return { prefix = '', items = {}, active = false }
end
local pos = vim.api.nvim_win_get_cursor(0)
local row, col = pos[1], pos[2]
local before = vim.api.nvim_get_current_line():sub(1, col)
local prefix = before:match('([%w_]+)$') or ''
if not force and #prefix < 1 then
  return { prefix = prefix, items = {}, active = false }
end
local pl = prefix:lower()
local seen, items = {}, {}
local lines = vim.api.nvim_buf_get_lines(0, 0, math.min(vim.api.nvim_buf_line_count(0), 1200), false)
for _, l in ipairs(lines) do
  for w in l:gmatch('[%a_][%w_]+') do
    if not seen[w] and w:lower() ~= pl and w:lower():sub(1, #pl) == pl then
      seen[w] = true
      table.insert(items, { word = w, label = w, kind = 'var', detail = 'buffer', source = 'buffer' })
      if #items >= 20 then break end
    end
  end
  if #items >= 20 then break end
end
return { prefix = prefix, items = items, row = row, col = col + 1, active = #items > 0, kind = 'text' }
"""
            try:
                res = await self.request("nvim_exec_lua", [lua, [force]])
                if isinstance(res, dict):
                    emit({"type": "completions", "data": res})
            except Exception:
                emit({"type": "completions", "data": {"prefix": "", "items": [], "active": False}})
        elif ctype == "accept_completion":
            word = str(cmd.get("word", ""))
            prefix = str(cmd.get("prefix", ""))
            if word:
                lua = """
local word, prefix = ...
if _G.NeoChudAcceptCompletion then
  return _G.NeoChudAcceptCompletion(word, prefix)
end
local pos = vim.api.nvim_win_get_cursor(0)
local r0, c = pos[1] - 1, pos[2]
local sc = math.max(0, c - #prefix)
vim.api.nvim_buf_set_text(0, r0, sc, r0, c, { word })
vim.api.nvim_win_set_cursor(0, { r0 + 1, sc + #word })
return true
"""
                try:
                    await self.request("nvim_exec_lua", [lua, [word, prefix]])
                except Exception as exc:
                    emit({"type": "toast", "level": "error", "message": str(exc)})
                await self.push_state()
        elif ctype == "reveal_in_ryofiles":
            raw_path = str(cmd.get("path", "")).strip()
            target = safe_resolve_in_root(self.cwd, raw_path) if raw_path else self.cwd.resolve()
            if not target or not target.exists():
                target = self.cwd.resolve()
            used = open_in_ryofiles(target)
            if used:
                emit({"type": "toast", "level": "info", "message": f"Opened in {used}"})
            else:
                emit({"type": "toast", "level": "warn", "message": "Neither ryofiles nor xdg-open found"})
        elif ctype == "reload_theme":
            try:
                await self.request("nvim_command", ["silent! NeoChudReloadTheme"])
            except Exception:
                pass
        elif ctype == "refresh_state":
            await self.push_state(force_git=True)
        elif ctype == "quit":
            self.running = False

    async def _read_stdin_loop(self) -> None:
        loop = asyncio.get_running_loop()
        reader = asyncio.StreamReader()
        protocol = asyncio.StreamReaderProtocol(reader)
        await loop.connect_read_pipe(lambda: protocol, sys.stdin)
        while self.running:
            line = await reader.readline()
            if not line:
                self.running = False
                break
            raw = line.decode("utf-8", errors="replace").strip()
            if not raw:
                continue
            try:
                cmd = json.loads(raw)
                if isinstance(cmd, dict):
                    await self._handle_ui_command(cmd)
            except Exception as exc:
                emit({"type": "log", "level": "warn", "message": f"command error: {exc}"})

    async def run(self) -> int:
        if not self.attach_only:
            self._spawn_nvim()
        try:
            await self._connect_socket()
            nvim_task = asyncio.create_task(self._read_nvim_loop())
            await self.request("nvim_ui_attach", [self.cols, self.rows, {"ext_linegrid": True, "rgb": True}])

            self.terminal = TerminalSession(self.cwd, asyncio.get_running_loop())
            emit({
                "type": "ready",
                "app": "NeoChud",
                "cwd": str(self.cwd),
                "cwdName": self.cwd.name or str(self.cwd),
                "socket": str(self.socket_path),
                "root": str(self.project_root),
                "ryofiles": bool(shutil.which("ryofiles")),
            })
            emit({"type": "agents", "agents": detect_agents()})
            emit({"type": "project_info", "info": detect_project(self.cwd)})
            emit({"type": "template_tools", "tools": ide_services.available_template_tools()})
            emit(self._list_dir(str(self.cwd)))
            emit({"type": "git_status", "data": ide_services.git_panel_status(self.cwd)})
            await self._restore_session()
            await self.push_state(force_git=True)

            stdin_task = asyncio.create_task(self._read_stdin_loop())
            done, pending = await asyncio.wait({nvim_task, stdin_task}, return_when=asyncio.FIRST_COMPLETED)
            self.running = False
            for task in pending:
                task.cancel()
            for task in done:
                exc = task.exception()
                if exc and not isinstance(exc, asyncio.CancelledError):
                    emit({"type": "log", "level": "error", "message": str(exc)})
            return 0
        except Exception as exc:
            emit({"type": "error", "message": str(exc)})
            return 1
        finally:
            await self.shutdown()

    async def shutdown(self) -> None:
        self.running = False
        if self.session_restore_enabled and self._last_buffers:
            ide_services.save_session(self.cwd, self._last_buffers, self._last_file_path, self._session_cursors)
        if self.terminal:
            self.terminal.stop()
        write_ryoku_status(None, online=False)
        try:
            if self.writer:
                self.notify("nvim_ui_detach", [])
                self.writer.close()
                await self.writer.wait_closed()
        except Exception:
            pass
        if self.nvim_proc and self.nvim_proc.poll() is None:
            self.nvim_proc.terminate()
            try:
                self.nvim_proc.wait(timeout=1.5)
            except subprocess.TimeoutExpired:
                self.nvim_proc.kill()
        if not self.attach_only:
            try:
                if self.socket_path.exists():
                    self.socket_path.unlink()
            except OSError:
                pass


def parse_args() -> argparse.Namespace:
    default_root = str(Path(__file__).resolve().parent.parent)
    p = argparse.ArgumentParser(description="Ryoku Neovim IDE RPC bridge")
    p.add_argument("--ide-root", default=os.environ.get("RYOKU_IDE_ROOT", default_root))
    p.add_argument("--cwd", default=os.environ.get("RYOKU_IDE_CWD", os.getcwd()))
    p.add_argument("--file", default=os.environ.get("RYOKU_IDE_FILE", ""))
    p.add_argument("--socket", default=os.environ.get("RYOKU_NEOVIM_SOCKET", f"/tmp/ryoku-neovim-ide-{os.getpid()}.sock"))
    p.add_argument("--cols", type=int, default=100)
    p.add_argument("--rows", type=int, default=34)
    p.add_argument("--attach-only", action="store_true")
    p.add_argument("--nvim-arg", action="append", default=[])
    p.add_argument("--use-user-config", action="store_true", default=os.environ.get("RYOKU_IDE_USE_USER_CONFIG") == "1")
    return p.parse_args()


def main() -> int:
    bridge = RyokuNvimBridge(parse_args())
    loop = asyncio.new_event_loop()
    asyncio.set_event_loop(loop)
    for sig in (signal.SIGINT, signal.SIGTERM):
        try:
            loop.add_signal_handler(sig, lambda: setattr(bridge, "running", False))
        except NotImplementedError:
            pass
    try:
        return loop.run_until_complete(bridge.run())
    finally:
        loop.close()


if __name__ == "__main__":
    raise SystemExit(main())

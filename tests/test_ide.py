#!/usr/bin/env python3
"""
NeoChud - Comprehensive Debug & Edge-Case Test Suite

Tests:
- Path safety (traversal, escaping symlinks, null bytes, root protection)
- Grid wide chars, extreme scroll bounds, minimum resize clamp
- Outline extraction & fuzzy search edge cases
- Agent detection shape (Claude Code & Antigravity)
- E2E bridge: VS Code file ops, snippets, autocomplete, accept_completion,
  desktop status emitter (online/offline), attach-only preservation
- Lua: NeoChud theme sync (dark/light, shell.json:themePalette, followWallpaper),
  plugin commands + backward-compatible :Ryoku* aliases, :checkhealth ryoku_ide,
  autocomplete keywords/buffers/paths
- Installer / neochud bin / nvim shim / desktop entries / uninstaller
"""

from __future__ import annotations

import json
import os
import select
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "backend"))

import ide_services  # noqa: E402
import nvim_bridge  # noqa: E402


def _close_proc(proc: subprocess.Popen) -> None:
    if proc.poll() is None:
        proc.kill()
        try:
            proc.wait(timeout=2.0)
        except subprocess.TimeoutExpired:
            pass
    for stream in (proc.stdin, proc.stdout, proc.stderr):
        if stream is not None:
            try:
                stream.close()
            except OSError:
                pass


class TestBridgeHelpers(unittest.TestCase):
    def test_safe_resolve_blocks_traversal_and_null(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td) / "ws"
            root.mkdir()
            self.assertIsNotNone(nvim_bridge.safe_resolve_in_root(root, "a/b.lua"))
            self.assertIsNone(nvim_bridge.safe_resolve_in_root(root, "../outside.txt"))
            self.assertIsNone(nvim_bridge.safe_resolve_in_root(root, "/etc/passwd"))
            self.assertIsNone(nvim_bridge.safe_resolve_in_root(root, "bad\x00name"))
            outside = Path(td) / "secret.txt"
            outside.write_text("nope")
            link = root / "escape.txt"
            link.symlink_to(outside)
            self.assertIsNone(nvim_bridge.safe_resolve_in_root(root, str(link)))

    def test_grid_scroll_and_wide_chars(self) -> None:
        g = nvim_bridge.NvimGrid(cols=20, rows=5)
        g.apply_line(0, 0, [["A", 0], ["界", 0], ["", 0], ["B", 0]])
        row = g.build_row_payload(0)
        # Wide char continuation cell must split runs so "B" stays strictly at column 3
        b_runs = [r for r in row["runs"] if "B" in r["t"]]
        self.assertTrue(b_runs and b_runs[0]["x"] == 3, row)
        g.apply_scroll(0, 5, 0, 20, 0, 0)
        g.apply_scroll(0, 5, 0, 20, 99, 0)
        g.apply_scroll(0, 5, 0, 20, -99, 0)
        g.resize(1, 1)
        self.assertEqual((g.cols, g.rows), (10, 4))

    def test_detect_project_and_run_command(self) -> None:
        with tempfile.TemporaryDirectory() as td_str:
            td = Path(td_str)
            (td / "package.json").write_text(json.dumps({
                "scripts": {"dev": "vite", "test": "vitest"},
                "devDependencies": {"vite": "^6.0.0"},
            }))
            (td / "vercel.json").write_text("{}")
            info = nvim_bridge.detect_project(td)
            self.assertTrue(info["hasPackageJson"])
            self.assertEqual(info["framework"], "Vite")
            self.assertEqual(info["devScript"], "dev")
            self.assertTrue(info["hasVercel"])
            self.assertEqual(info["testCmd"], "npm test")

            py_file = td / "demo.py"
            py_file.write_text("print(1)\n")
            self.assertEqual(nvim_bridge.build_run_command(str(py_file), td), ["python3", str(py_file)])
            self.assertIsNone(nvim_bridge.build_run_command(str(td / "missing.py"), td))
            self.assertFalse(nvim_bridge.open_url_in_browser("file:///etc/passwd"))

    def test_outline_and_fuzzy_edge_cases(self) -> None:
        self.assertEqual(nvim_bridge.extract_outline("/nonexistent/file.lua", "lua"), [])
        with tempfile.NamedTemporaryFile("w", suffix=".py", delete=False) as tf:
            tf.write("class Foo:\n    async def bar(self):\n        pass\n")
            p = tf.name
        try:
            out = nvim_bridge.extract_outline(p, "python")
            self.assertEqual([(it["name"], it["kind"], it["line"]) for it in out], [("Foo", "class", 1), ("bar", "fn", 2)])
        finally:
            os.unlink(p)
        self.assertEqual(nvim_bridge._fuzzy_score("xyz", "alpha.lua"), 0)
        self.assertGreater(nvim_bridge._fuzzy_score("al", "dir/alpha.lua"), 0)
        self.assertEqual(nvim_bridge._fuzzy_score("", "anything"), 1)

    def test_detect_agents_shape(self) -> None:
        agents = nvim_bridge.detect_agents()
        for key in ("claude", "antigravity"):
            self.assertIn(key, agents)
            for field in ("available", "path", "mode", "label"):
                self.assertIn(field, agents[key])

    def test_strip_ansi_and_templates(self) -> None:
        self.assertEqual(ide_services.strip_ansi("\x1b[31mERR\x1b[0m\r\nok"), "ERR\nok")
        tools = ide_services.available_template_tools()
        for k in ("python", "cpp", "kotlin"):
            self.assertIn(k, tools)
        with tempfile.TemporaryDirectory() as td_str:
            td = Path(td_str)
            for tpl, rel_entry in (
                ("python", "py_app/src/main.py"),
                ("cpp", "cpp_app/src/main.cpp"),
                ("kotlin", "kt_app/src/Main.kt"),
            ):
                ok, msg, entry = ide_services.create_project_template(td, tpl, rel_entry.split("/")[0])
                self.assertTrue(ok, msg)
                self.assertEqual(Path(entry), td / rel_entry)
                self.assertTrue(Path(entry).is_file())
            # Duplicate & traversal rejections
            self.assertFalse(ide_services.create_project_template(td, "python", "py_app")[0])
            self.assertFalse(ide_services.create_project_template(td, "python", "../escape")[0])
            self.assertFalse(ide_services.create_project_template(td, "python", "")[0])
            self.assertFalse(ide_services.create_project_template(td, "unknown", "demo")[0])

    def test_git_panel_lifecycle(self) -> None:
        with tempfile.TemporaryDirectory() as td_str:
            repo = Path(td_str)
            # Non-repo returns isRepo=False cleanly
            self.assertFalse(ide_services.git_panel_status(repo)["isRepo"])

            subprocess.run(["git", "init", "-b", "main"], cwd=repo, check=True, capture_output=True)
            subprocess.run(["git", "config", "user.email", "test@example.com"], cwd=repo, check=True)
            subprocess.run(["git", "config", "user.name", "NeoChud Test"], cwd=repo, check=True)

            f = repo / "hello.txt"
            f.write_text("line1\n")
            st = ide_services.git_panel_status(repo)
            self.assertTrue(st["isRepo"])
            self.assertEqual(st["branch"], "main")
            self.assertEqual([x["rel"] for x in st["untracked"]], ["hello.txt"])

            # Untracked diff preview
            udiff = ide_services.git_diff(repo, "hello.txt", staged=False)
            self.assertTrue(udiff["ok"])
            self.assertIn("+line1", udiff["diff"])

            # Stage & unstage on unborn branch (before first commit)
            self.assertTrue(ide_services.git_stage(repo, "hello.txt")[0])
            self.assertEqual([x["rel"] for x in ide_services.git_panel_status(repo)["staged"]], ["hello.txt"])
            self.assertTrue(ide_services.git_unstage(repo, "hello.txt")[0])
            self.assertEqual(ide_services.git_panel_status(repo)["staged"], [])

            # Stage, empty commit reject, real commit, modify, diff, unstage with HEAD
            self.assertTrue(ide_services.git_stage(repo, "")[0])
            self.assertFalse(ide_services.git_commit(repo, "   ")[0])
            self.assertTrue(ide_services.git_commit(repo, "init commit")[0])
            f.write_text("line1\nline2\n")
            mdiff = ide_services.git_diff(repo, "hello.txt", staged=False)
            self.assertIn("+line2", mdiff["diff"])
            self.assertTrue(ide_services.git_stage(repo, "hello.txt")[0])
            self.assertTrue(ide_services.git_unstage(repo, "hello.txt")[0])
            self.assertEqual([x["rel"] for x in ide_services.git_panel_status(repo)["unstaged"]], ["hello.txt"])

    def test_search_and_replace_with_preview(self) -> None:
        with tempfile.TemporaryDirectory() as td_str:
            td = Path(td_str)
            a = td / "a.txt"
            b = td / "b.txt"
            a.write_text("foo bar\nFOO baz\nfoobar\n")
            b.write_text("foo only\n")

            # Invalid regex handled gracefully
            bad = ide_services.search_in_files(td, "[unclosed", is_regex=True)
            self.assertIn("Invalid regex", bad["error"])

            # Case-sensitive + whole-word preview
            res = ide_services.search_in_files(td, "foo", replace_text="qux", case_sensitive=True, whole_word=True)
            self.assertEqual([it["id"] for it in res["items"]], ["a.txt:1", "b.txt:1"])
            self.assertEqual(res["items"][0]["preview"], "qux bar")

            # Selective replace touches only chosen line IDs
            rep = ide_services.replace_in_files(
                td, "foo", "qux", selected_ids=["a.txt:1"], case_sensitive=True, whole_word=True
            )
            self.assertTrue(rep["ok"])
            self.assertEqual((rep["filesChanged"], rep["replacements"]), (1, 1))
            self.assertEqual(a.read_text(), "qux bar\nFOO baz\nfoobar\n")
            self.assertEqual(b.read_text(), "foo only\n")

            # Empty replacement deletes matched token
            rep2 = ide_services.replace_in_files(td, " only", "", selected_ids=["b.txt:1"])
            self.assertTrue(rep2["ok"])
            self.assertEqual(b.read_text(), "foo\n")

    def test_session_save_load_filters_deleted(self) -> None:
        with tempfile.TemporaryDirectory() as td_str:
            td = Path(td_str)
            ws = td / "ws"
            ws.mkdir()
            f1 = ws / "one.py"
            f2 = ws / "gone.py"
            f1.write_text("x = 1\n")
            f2.write_text("y = 2\n")
            old_xdg = os.environ.get("XDG_STATE_HOME")
            os.environ["XDG_STATE_HOME"] = str(td / "state")
            try:
                ok = ide_services.save_session(
                    ws,
                    [{"path": str(f1)}, {"path": str(f2)}],
                    str(f2),
                    {str(f1): [1, 3], str(f2): [1, 1]},
                )
                self.assertTrue(ok)
                f2.unlink()
                loaded = ide_services.load_session(ws)
                self.assertTrue(loaded["found"])
                self.assertEqual(loaded["openFiles"], [str(f1)])
                self.assertEqual(loaded["activeFile"], str(f1))
                self.assertEqual(loaded["cursors"], {str(f1): [1, 3]})
            finally:
                if old_xdg is None:
                    os.environ.pop("XDG_STATE_HOME", None)
                else:
                    os.environ["XDG_STATE_HOME"] = old_xdg

    def test_test_explorer_discover_and_run_unittest(self) -> None:
        with tempfile.TemporaryDirectory() as td_str:
            ws = Path(td_str)
            (ws / "test_sample.py").write_text(
                "import unittest\n\n"
                "class TestSample(unittest.TestCase):\n"
                "    def test_ok(self):\n"
                "        self.assertEqual(2 + 2, 4)\n"
                "    def test_bad(self):\n"
                "        self.assertEqual(1, 2)\n"
                "    @unittest.skip('later')\n"
                "    def test_skip(self):\n"
                "        pass\n"
            )
            disc = ide_services.discover_tests(ws)
            self.assertIn(disc["runner"], ("unittest", "pytest"))
            self.assertEqual(len(disc["tests"]), 3)

            res = ide_services.run_tests(ws)
            statuses = {t["name"]: t["status"] for t in res["tests"]}
            self.assertEqual(statuses["TestSample.test_ok"], "pass", res)
            self.assertEqual(statuses["TestSample.test_bad"], "fail", res)
            self.assertEqual(statuses["TestSample.test_skip"], "skip", res)
            self.assertEqual(res["summary"]["pass"], 1)
            self.assertEqual(res["summary"]["fail"], 1)
            self.assertEqual(res["summary"]["skip"], 1)


class TestBridgeEndToEnd(unittest.TestCase):
    def _spawn(self, td: Path, ws: Path, sock: Path, extra: list[str] | None = None):
        env = os.environ.copy()
        env["XDG_STATE_HOME"] = str(td / "state")
        env["XDG_DATA_HOME"] = str(td / "data")
        env["XDG_CACHE_HOME"] = str(td / "cache")
        env["XDG_CONFIG_HOME"] = str(td / "config")
        env["XDG_RUNTIME_DIR"] = str(td / "run")
        (td / "run").mkdir(parents=True, exist_ok=True)
        cmd = [
            sys.executable, str(ROOT / "backend" / "nvim_bridge.py"),
            "--ide-root", str(ROOT), "--cwd", str(ws), "--socket", str(sock),
        ] + (extra or [])
        return subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, env=env)

    def _send(self, proc: subprocess.Popen, obj: dict) -> None:
        assert proc.stdin is not None
        proc.stdin.write(json.dumps(obj) + "\n")
        proc.stdin.flush()

    def _wait_for(self, proc: subprocess.Popen, seen: list[dict], pred, search_seen: bool = True, timeout: float = 5.0) -> dict:
        if search_seen:
            for m in seen:
                if pred(m):
                    return m
        assert proc.stdout is not None
        fd = proc.stdout.fileno()
        deadline = time.monotonic() + timeout
        buf = ""
        while time.monotonic() < deadline:
            remaining = max(0.05, deadline - time.monotonic())
            rlist, _, _ = select.select([fd], [], [], remaining)
            if not rlist:
                continue
            chunk = os.read(fd, 65536)
            if not chunk:
                break
            buf += chunk.decode("utf-8", errors="replace")
            while "\n" in buf:
                line, buf = buf.split("\n", 1)
                line = line.strip()
                if not line:
                    continue
                msg = json.loads(line)
                seen.append(msg)
                if pred(msg):
                    return msg
        raise AssertionError(f"Timed out waiting; recent={[m.get('type') for m in seen[-10:]]}")

    def test_file_ops_autocomplete_snippets_and_status_emitter(self) -> None:
        with tempfile.TemporaryDirectory(prefix="neochud-e2e-") as td_str:
            td = Path(td_str)
            ws = td / "ws"
            ws.mkdir()
            sock = td / "ide.sock"
            proc = self._spawn(td, ws, sock)
            seen: list[dict] = []
            try:
                ready = self._wait_for(proc, seen, lambda m: m.get("type") == "ready")
                self.assertEqual(ready.get("app"), "NeoChud")
                agents_msg = self._wait_for(proc, seen, lambda m: m.get("type") == "agents")
                self.assertIn("claude", agents_msg["agents"])
                self.assertIn("antigravity", agents_msg["agents"])

                # Create nested file & folder
                self._send(proc, {"type": "new_file", "path": "src/app.lua"})
                self._wait_for(proc, seen, lambda m: m.get("type") == "state" and m["state"]["file"]["name"] == "app.lua", False)
                app_file = ws / "src" / "app.lua"
                self.assertTrue(app_file.is_file())

                # Verify desktop status emitter wrote online status JSON
                status_file = td / "cache" / "ryoku" / "ide_status.json"
                self.assertTrue(status_file.is_file(), "ide_status.json not emitted")
                st_data = json.loads(status_file.read_text())
                self.assertEqual(st_data["app"], "NeoChud")
                self.assertTrue(st_data["online"])
                self.assertEqual(st_data["file"], "app.lua")

                self._send(proc, {"type": "new_dir", "path": "src/sub"})
                self._wait_for(proc, seen, lambda m: m.get("type") == "toast" and "Created folder sub" in m["message"], False)
                self.assertTrue((ws / "src" / "sub").is_dir())

                # Insert snippet with special chars & save
                snip = 'local function greet_neochud(name)\n  return "<" .. name .. ">"\nend\n'
                self._send(proc, {"type": "insert_snippet", "text": snip})
                self._wait_for(proc, seen, lambda m: m.get("type") == "frame" and any("greet_neochud" in r["t"] for row in m["dirtyRows"] for r in row["runs"]), False)
                self._send(proc, {"type": "cmd", "command": "write"})
                self._wait_for(proc, seen, lambda m: m.get("type") == "state" and m["state"]["file"]["name"] == "app.lua" and m["state"]["file"]["modified"] is False, False)
                self.assertIn('"<" .. name .. ">"', app_file.read_text())

                # Test VS Code-style autocomplete + accept_completion
                self._send(proc, {"type": "input", "keys": "Gogreet"})
                self._wait_for(proc, seen, lambda m: m.get("type") == "frame" and any("greet" in r["t"] for row in m["dirtyRows"] for r in row["runs"]), False)
                self._send(proc, {"type": "complete", "force": True})
                comp = self._wait_for(proc, seen, lambda m: m.get("type") == "completions", False)
                words = [it["word"] for it in comp["data"]["items"]]
                self.assertIn("greet_neochud", words, comp)
                self._send(proc, {"type": "accept_completion", "word": "greet_neochud", "prefix": comp["data"]["prefix"]})
                self._send(proc, {"type": "input", "keys": "<Esc>"})
                self._send(proc, {"type": "cmd", "command": "write"})
                self._wait_for(proc, seen, lambda m: m.get("type") == "state" and m["state"]["file"]["modified"] is False, False)
                self.assertGreaterEqual(app_file.read_text().count("greet_neochud"), 2)

                # Save As, Rename, duplicate reject, traversal reject, root delete reject, Delete
                self._send(proc, {"type": "search_in_files", "query": "greet_neochud"})
                sres = self._wait_for(proc, seen, lambda m: m.get("type") == "search_results", False)
                self.assertTrue(any(it["name"] == "app.lua" for it in sres["items"]), sres)

                self._send(proc, {"type": "detect_project"})
                pinfo = self._wait_for(proc, seen, lambda m: m.get("type") == "project_info", False)
                self.assertIn("hasVercel", pinfo["info"])

                self._send(proc, {"type": "save_as", "path": "src/app_copy.lua"})
                self._wait_for(proc, seen, lambda m: m.get("type") == "toast" and "Saved as app_copy.lua" in m["message"], False)
                self._send(proc, {"type": "rename_path", "oldPath": str(ws / "src" / "app_copy.lua"), "newPath": str(ws / "src" / "main.lua")})
                self._wait_for(proc, seen, lambda m: m.get("type") == "toast" and "Renamed to main.lua" in m["message"], False)
                self.assertTrue((ws / "src" / "main.lua").is_file())
                self._send(proc, {"type": "rename_path", "oldPath": str(ws / "src" / "main.lua"), "newPath": str(app_file)})
                self._wait_for(proc, seen, lambda m: m.get("type") == "toast" and "already exists" in m["message"], False)
                self._send(proc, {"type": "delete_path", "path": str(ws)})
                self._wait_for(proc, seen, lambda m: m.get("type") == "toast" and "Invalid delete path" in m["message"], False)
                self._send(proc, {"type": "new_file", "path": "../../escape.txt"})
                self._wait_for(proc, seen, lambda m: m.get("type") == "toast" and "Invalid file path" in m["message"], False)
                self._send(proc, {"type": "delete_path", "path": str(ws / "src" / "main.lua")})
                self._wait_for(proc, seen, lambda m: m.get("type") == "toast" and "Deleted main.lua" in m["message"], False)
                self.assertFalse((ws / "src" / "main.lua").exists())
                self._send(proc, {"type": "delete_path", "path": str(ws / "src" / "sub")})
                self._wait_for(proc, seen, lambda m: m.get("type") == "toast" and "Deleted sub" in m["message"], False)
                self.assertFalse((ws / "src" / "sub").exists())

                # Clean quit marks desktop status offline and removes socket
                self._send(proc, {"type": "quit"})
                self.assertEqual(proc.wait(timeout=4.0), 0)
                self.assertFalse(sock.exists())
                self.assertFalse(json.loads(status_file.read_text())["online"])
            finally:
                _close_proc(proc)

    def test_attach_only_preserves_server(self) -> None:
        with tempfile.TemporaryDirectory(prefix="neochud-att-") as td_str:
            td = Path(td_str)
            ws = td / "ws"
            ws.mkdir()
            sock = td / "host.sock"
            env = os.environ.copy()
            env["XDG_STATE_HOME"] = str(td / "state")
            env["XDG_DATA_HOME"] = str(td / "data")
            host = subprocess.Popen(
                ["nvim", "--headless", "--listen", str(sock), "--clean"],
                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, env=env,
            )
            proc = None
            try:
                deadline = time.monotonic() + 5.0
                while not sock.exists() and time.monotonic() < deadline:
                    time.sleep(0.05)
                proc = self._spawn(td, ws, sock, ["--attach-only"])
                seen: list[dict] = []
                self._wait_for(proc, seen, lambda m: m.get("type") == "ready")
                self._send(proc, {"type": "quit"})
                self.assertEqual(proc.wait(timeout=4.0), 0)
                self.assertIsNone(host.poll())
                self.assertTrue(sock.exists())
            finally:
                if proc is not None:
                    _close_proc(proc)
                _close_proc(host)


class TestThemePluginAndInstaller(unittest.TestCase):
    def test_ryoku_system_theme_precedence_and_light_mode(self) -> None:
        with tempfile.TemporaryDirectory() as td_str:
            td = Path(td_str)
            cfg_dir = td / "config" / "ryoku"
            cache_dir = td / "cache" / "ryoku"
            cfg_dir.mkdir(parents=True)
            cache_dir.mkdir(parents=True)
            (cache_dir / "colors.json").write_text(json.dumps({"surface": "#111111", "primary": "#ff0000"}))
            (cfg_dir / "shell.json").write_text(json.dumps({"themePalette": {"surface": "#f5f5f5", "primary": "#0055ff"}}))
            (cfg_dir / "theme.json").write_text(json.dumps({"followWallpaper": True}))

            env = os.environ.copy()
            env["XDG_CONFIG_HOME"] = str(td / "config")
            env["XDG_CACHE_HOME"] = str(td / "cache")
            env["XDG_STATE_HOME"] = str(td / "state")
            env["XDG_DATA_HOME"] = str(td / "data")
            env["XDG_RUNTIME_DIR"] = str(td / "run")
            (td / "run").mkdir(parents=True)

            r = subprocess.run(
                [
                    "nvim", "--headless", "-u", str(ROOT / "lua/ryoku_ide/init.lua"),
                    "-c", "lua local p = require('ryoku_ide.theme').palette(); assert(p.source == 'shell.json:themePalette', p.source); assert(p.is_light == true, 'expected light'); assert(vim.o.background == 'light'); assert(p.primary == '#0055ff'); assert(vim.g.colors_name == 'neochud'); print('THEME_OK')",
                    "-c", "qa!",
                ],
                capture_output=True, text=True, env=env, timeout=5.0,
            )
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("THEME_OK", r.stdout + r.stderr)

    def test_plugin_commands_aliases_and_health(self) -> None:
        with tempfile.TemporaryDirectory() as td_str:
            td = Path(td_str)
            env = os.environ.copy()
            env["XDG_STATE_HOME"] = str(td / "state")
            env["XDG_DATA_HOME"] = str(td / "data")
            r = subprocess.run(
                [
                    "nvim", "--headless", "--clean", "--cmd", f"set rtp+={ROOT}",
                    "-c", "runtime plugin/ryoku_ide.lua",
                    "-c", "lua local cmds = vim.api.nvim_get_commands({}); for _, c in ipairs({'NeoChud','NeoChudStop','NeoChudStatus','NeoChudState','NeoChudReloadTheme','NeoChudOpen','NeoChudReveal','RyokuIDE','RyokuModeStatus'}) do assert(cmds[c] ~= nil, 'missing '..c) end; require('ryoku_ide.health').check(); print('PLUG_OK')",
                    "-c", "qa!",
                ],
                capture_output=True, text=True, env=env, timeout=5.0,
            )
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("PLUG_OK", r.stdout + r.stderr)

    def test_install_default_leaves_nvim_and_desktops_untouched(self) -> None:
        with tempfile.TemporaryDirectory() as td_str:
            home = Path(td_str)
            env = os.environ.copy()
            env["HOME"] = str(home)
            env["XDG_CONFIG_HOME"] = str(home / ".config")
            env["XDG_DATA_HOME"] = str(home / ".local/share")
            env["XDG_STATE_HOME"] = str(home / ".local/state")
            r_in = subprocess.run([str(ROOT / "install.sh")], capture_output=True, text=True, env=env)
            self.assertEqual(r_in.returncode, 0, r_in.stderr)
            self.assertTrue((home / ".local/bin/neochud").is_symlink())
            self.assertTrue((home / ".config/nvim/lua/plugins/neochud.lua").is_file())
            self.assertTrue((home / ".local/share/applications/neochud.desktop").is_file())
            # Must NOT touch `nvim` shim or Neovim desktop entries by default
            self.assertFalse((home / ".local/bin/nvim").exists())
            self.assertFalse((home / ".local/share/applications/ryoku-nvim.desktop").exists())
            self.assertFalse((home / ".local/share/applications/org.neovim.nvim.desktop").exists())
            r_un = subprocess.run([str(ROOT / "uninstall.sh")], capture_output=True, text=True, env=env)
            self.assertEqual(r_un.returncode, 0, r_un.stderr)
            self.assertFalse((home / ".local/bin/neochud").exists())
            self.assertFalse((home / ".local/share/applications/neochud.desktop").exists())

    def test_install_existing_nvim_link_warns_and_completes(self) -> None:
        with tempfile.TemporaryDirectory() as td_str:
            home = Path(td_str)
            bin_dir = home / ".local/bin"
            bin_dir.mkdir(parents=True)
            other = home / "other-nvim"
            other.write_text("#!/bin/sh\necho OTHER\n")
            other.chmod(0o755)
            nvim_link = bin_dir / "nvim"
            nvim_link.symlink_to(other)

            env = os.environ.copy()
            env["HOME"] = str(home)
            env["XDG_CONFIG_HOME"] = str(home / ".config")
            env["XDG_DATA_HOME"] = str(home / ".local/share")
            env["XDG_STATE_HOME"] = str(home / ".local/state")

            # Without --force: must NOT abort early, must keep existing link, must finish desktop install
            r_in = subprocess.run([str(ROOT / "install.sh"), "--with-nvim-shim"], capture_output=True, text=True, env=env)
            self.assertEqual(r_in.returncode, 0, r_in.stderr)
            self.assertIn("keeping existing", r_in.stderr)
            self.assertEqual(os.readlink(nvim_link), str(other))
            self.assertTrue((home / ".local/bin/neochud").is_symlink())
            self.assertTrue((home / ".local/share/applications/neochud.desktop").is_file())
            self.assertIn("NeoChud installed!", r_in.stdout)

            # Broken symlink without --force must also warn and succeed
            nvim_link.unlink()
            nvim_link.symlink_to(home / "does-not-exist")
            r_brk = subprocess.run([str(ROOT / "install.sh"), "--with-nvim-shim"], capture_output=True, text=True, env=env)
            self.assertEqual(r_brk.returncode, 0, r_brk.stderr)
            self.assertIn("keeping existing", r_brk.stderr)
            self.assertEqual(os.readlink(nvim_link), str(home / "does-not-exist"))

            # With --force: replaces existing link cleanly
            r_force = subprocess.run([str(ROOT / "install.sh"), "--with-nvim-shim", "--force"], capture_output=True, text=True, env=env)
            self.assertEqual(r_force.returncode, 0, r_force.stderr)
            self.assertEqual(Path(nvim_link).resolve(), (ROOT / "bin/ryoku-nvim").resolve())

    def test_install_shim_desktop_and_uninstall(self) -> None:
        with tempfile.TemporaryDirectory() as td_str:
            home = Path(td_str)
            env = os.environ.copy()
            env["HOME"] = str(home)
            env["XDG_CONFIG_HOME"] = str(home / ".config")
            env["XDG_DATA_HOME"] = str(home / ".local/share")
            env["XDG_STATE_HOME"] = str(home / ".local/state")
            r_in = subprocess.run(
                [str(ROOT / "install.sh"), "--with-nvim-shim", "--override-nvim-desktop"],
                capture_output=True, text=True, env=env,
            )
            self.assertEqual(r_in.returncode, 0, r_in.stderr)
            self.assertTrue((home / ".local/bin/neochud").is_symlink())
            self.assertTrue((home / ".local/bin/nvim").is_symlink())
            self.assertTrue((home / ".config/nvim/lua/plugins/neochud.lua").is_file())
            for name in ("neochud.desktop", "ryoku-nvim.desktop", "org.neovim.nvim.desktop"):
                df = home / ".local/share/applications" / name
                self.assertTrue(df.is_file(), f"missing {df}")
                txt = df.read_text()
                self.assertIn("Name=NeoChud", txt)
                self.assertIn("Terminal=false", txt)
            r_ver = subprocess.run([str(home / ".local/bin/nvim"), "--version"], capture_output=True, text=True, env=env)
            self.assertIn("NVIM", r_ver.stdout)
            # Symlinked `neochud` must resolve real repo root (not ~/.local/ui/main.qml)
            r_help = subprocess.run([str(home / ".local/bin/neochud"), "--help"], capture_output=True, text=True, env=env)
            self.assertEqual(r_help.returncode, 0, r_help.stderr)
            self.assertIn("Usage: launch.sh", r_help.stdout)
            # Confirm symlinked launch.sh points at the real ui/main.qml
            probe = subprocess.run(
                ["bash", "-c", f'source /dev/null; sp=$(readlink -f "{home / ".local/bin/neochud"}"); pd=$(cd "$(dirname "$sp")/.." && pwd); test -f "$pd/ui/main.qml" && echo "$pd/ui/main.qml"'],
                capture_output=True, text=True, env=env,
            )
            self.assertEqual(probe.returncode, 0, probe.stderr)
            self.assertEqual(probe.stdout.strip(), str(ROOT / "ui" / "main.qml"))
            r_un = subprocess.run([str(ROOT / "uninstall.sh")], capture_output=True, text=True, env=env)
            self.assertEqual(r_un.returncode, 0, r_un.stderr)
            self.assertFalse((home / ".local/bin/neochud").exists())
            self.assertFalse((home / ".local/bin/nvim").exists())
            self.assertFalse((home / ".config/nvim/lua/plugins/neochud.lua").exists())
            for name in ("neochud.desktop", "ryoku-nvim.desktop", "org.neovim.nvim.desktop"):
                self.assertFalse((home / ".local/share/applications" / name).exists())

    def test_new_features_bridge_e2e(self) -> None:
        with tempfile.TemporaryDirectory(prefix="neochud-f11-") as td_str:
            td = Path(td_str)
            ws = td / "ws"
            ws.mkdir()
            sock = td / "ide.sock"
            f1 = ws / "first.lua"
            f2 = ws / "second.lua"
            f1.write_text("local a = 1\nlocal b = 2\nlocal c = 3\n")
            f2.write_text("local x = 10\n")

            helper = TestBridgeEndToEnd()
            proc = helper._spawn(td, ws, sock)
            seen: list[dict] = []
            try:
                helper._wait_for(proc, seen, lambda m: m.get("type") == "ready")

                # 1. Open two files & inject diagnostics across both buffers -> Problems panel
                helper._send(proc, {"type": "open", "path": str(f1)})
                helper._wait_for(proc, seen, lambda m: m.get("type") == "state" and m["state"]["file"]["name"] == "first.lua", False)
                helper._send(proc, {"type": "open", "path": str(f2)})
                helper._wait_for(proc, seen, lambda m: m.get("type") == "state" and m["state"]["file"]["name"] == "second.lua", False)
                diag_cmd = (
                    "lua local ns = vim.api.nvim_create_namespace('neochud_test'); "
                    "for _, b in ipairs(vim.api.nvim_list_bufs()) do "
                    "local n = vim.api.nvim_buf_get_name(b); "
                    "if n:match('first%.lua$') then vim.diagnostic.set(ns, b, {{ lnum=1, col=2, severity=vim.diagnostic.severity.WARN, message='warn one' }}) end; "
                    "if n:match('second%.lua$') then vim.diagnostic.set(ns, b, {{ lnum=0, col=0, severity=vim.diagnostic.severity.ERROR, message='err two' }}) end; "
                    "end"
                )
                helper._send(proc, {"type": "cmd", "command": diag_cmd})
                helper._send(proc, {"type": "get_diagnostics"})
                dm = helper._wait_for(proc, seen, lambda m: m.get("type") == "diagnostics" and m["counts"]["errors"] == 1 and m["counts"]["warnings"] == 1, False)
                # Errors must sort ahead of warnings
                self.assertEqual(dm["items"][0]["severity"], "error")
                self.assertEqual(dm["items"][0]["name"], "second.lua")
                self.assertEqual(dm["items"][1]["severity"], "warning")
                self.assertEqual(dm["items"][1]["name"], "first.lua")

                # 2. LSP navigation graceful fallbacks without server
                for rpc in ("lsp_definition", "lsp_references", "lsp_hover"):
                    helper._send(proc, {"type": rpc})
                    t = helper._wait_for(proc, seen, lambda m: m.get("type") == "toast" and "No LSP" in m["message"], False)
                    self.assertIn("No LSP", t["message"])
                helper._send(proc, {"type": "lsp_rename", "newName": "renamed"})
                helper._wait_for(proc, seen, lambda m: m.get("type") == "toast" and "No LSP" in m["message"], False)

                # 5. Docked PTY terminal start -> command -> output -> stop
                helper._send(proc, {"type": "terminal_start", "command": "echo NEOCHUD_PTY_OK"})
                helper._wait_for(proc, seen, lambda m: m.get("type") == "terminal_output" and "NEOCHUD_PTY_OK" in m["text"], False)
                helper._send(proc, {"type": "terminal_stop"})
                helper._wait_for(proc, seen, lambda m: m.get("type") == "terminal_status" and m["running"] is False, False)

                # 6. Split editor controls (vsplit, split, equalize, close)
                helper._send(proc, {"type": "split_v"})
                s2 = helper._wait_for(proc, seen, lambda m: m.get("type") == "state" and m["state"].get("window_count", 1) >= 2, False)
                self.assertEqual(s2["state"]["window_count"], 2)
                helper._send(proc, {"type": "split_h"})
                s3 = helper._wait_for(proc, seen, lambda m: m.get("type") == "state" and m["state"].get("window_count", 1) >= 3, False)
                self.assertEqual(s3["state"]["window_count"], 3)
                helper._send(proc, {"type": "split_equal"})
                helper._send(proc, {"type": "split_close"})
                s2b = helper._wait_for(proc, seen, lambda m: m.get("type") == "state" and m["state"].get("window_count") == 2, False)
                self.assertEqual(s2b["state"]["window_count"], 2)
                helper._send(proc, {"type": "split_close"})
                helper._wait_for(proc, seen, lambda m: m.get("type") == "state" and m["state"].get("window_count") == 1, False)

                # 8. Format-on-save option + save_file RPC
                helper._send(proc, {"type": "set_option", "key": "formatOnSave", "value": False})
                helper._send(proc, {"type": "save_file"})
                helper._wait_for(proc, seen, lambda m: m.get("type") == "git_status", False)

                # 9. DAP optional wrapper graceful fallback
                helper._send(proc, {"type": "dap_status"})
                dap = helper._wait_for(proc, seen, lambda m: m.get("type") == "dap_status", False)
                self.assertFalse(dap["data"]["installed"])
                helper._send(proc, {"type": "dap_action", "action": "toggle_breakpoint"})
                helper._wait_for(proc, seen, lambda m: m.get("type") == "toast" and "nvim-dap" in m["message"], False)

                # 11. Template tools & creation via bridge
                helper._send(proc, {"type": "template_tools"})
                tt = helper._wait_for(proc, seen, lambda m: m.get("type") == "template_tools", False)
                self.assertIn("python", tt["tools"])
                helper._send(proc, {"type": "create_template", "template": "python", "name": "starter_demo"})
                helper._wait_for(proc, seen, lambda m: m.get("type") == "state" and m["state"]["file"]["name"] == "main.py", False)
                self.assertTrue((ws / "starter_demo" / "src" / "main.py").is_file())

                # Move cursor in starter_demo/src/main.py and quit to test session persistence
                helper._send(proc, {"type": "goto_line", "line": 4})
                helper._wait_for(proc, seen, lambda m: m.get("type") == "state" and m["state"]["cursor"]["line"] == 4, False)
                helper._send(proc, {"type": "quit"})
                self.assertEqual(proc.wait(timeout=4.0), 0)
            finally:
                _close_proc(proc)

            # 4. Restart bridge in same workspace and verify session restore
            proc2 = helper._spawn(td, ws, td / "ide2.sock")
            seen2: list[dict] = []
            try:
                helper._wait_for(proc2, seen2, lambda m: m.get("type") == "ready")
                helper._wait_for(proc2, seen2, lambda m: m.get("type") == "toast" and "Restored" in m["message"], False)
                st = helper._wait_for(proc2, seen2, lambda m: m.get("type") == "state" and m["state"]["file"]["name"] == "main.py", False)
                self.assertEqual(st["state"]["cursor"]["line"], 4)
                helper._send(proc2, {"type": "quit"})
                self.assertEqual(proc2.wait(timeout=4.0), 0)
            finally:
                _close_proc(proc2)

    def test_new_features_bridge_commands_lua(self) -> None:
        with tempfile.TemporaryDirectory() as td_str:
            td = Path(td_str)
            env = os.environ.copy()
            env["XDG_STATE_HOME"] = str(td / "state")
            env["XDG_DATA_HOME"] = str(td / "data")
            r = subprocess.run(
                [
                    "nvim", "--headless", "-u", str(ROOT / "lua/ryoku_ide/init.lua"),
                    "-c", "lua assert(_G.NeoChudDiagnostics ~= nil); assert(_G.NeoChudLspDefinition ~= nil); assert(_G.NeoChudLspReferences ~= nil); assert(_G.NeoChudLspHover ~= nil); assert(_G.NeoChudLspRename ~= nil); assert(_G.NeoChudDapStatus ~= nil); assert(_G.NeoChudDapAction ~= nil); assert(vim.api.nvim_get_commands({})['NeoChudDiagnostics'] ~= nil); local d = _G.NeoChudDapStatus(); assert(type(d) == 'table' and d.installed == false); print('LUA_F11_OK')",
                    "-c", "qa!",
                ],
                capture_output=True, text=True, env=env, timeout=5.0,
            )
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("LUA_F11_OK", r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=2)

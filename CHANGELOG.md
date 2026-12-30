# Changelog

All notable changes to **NeoChud** are documented in this file.

## [1.4.0] - 2026-12-30

### Added
- **Problems panel** (`Ctrl+Shift+M`, `ui/BottomDrawer.qml`, `:NeoChudDiagnostics`): all-buffer diagnostics sorted by severity with filters, click-to-jump navigation, and explicit **Explain** button routing to AI Agents.
- **LSP navigation** (`F12`, `Shift+F12`, `K`, `F2`, right-click menu, `ui/LspOverlay.qml`, `lua/ryoku_ide/lsp.lua`): Go to Definition, Find References, Hover Docs, and Rename Symbol with graceful fallbacks when no LSP server is attached.
- **Git panel** (`ui/GitPanel.qml`, `ui/DiffOverlay.qml`, `backend/ide_services.py`): status lists, color-coded unified diffs (including untracked files), stage/unstage (including unborn branches), commit, and confirmation-gated non-force push.
- **Session restore** (`$XDG_STATE_HOME/neochud/sessions.json`): persists open buffers, active file, and cursor positions per workspace (toggleable via `sessionRestore` in Settings).
- **Docked terminal panel** (``Ctrl+` ``): stdlib-PTY shell in `BottomDrawer.qml` with ANSI stripping, `Ctrl+C`, Clear/Restart, and clickable `file:line(:col)` error paths.
- **Split editor**: vertical, horizontal, equalize, and close split controls in TabBar, editor right-click menu, and Command Palette.
- **Find & Replace across files** (`Ctrl+Shift+H`, `ui/SearchOverlay.qml`): case-sensitive, whole-word, and regex modes, live before/after previews, per-match selection checkboxes, and confirmation dialog before modifying files.
- **Format on save toggle** (`formatOnSave`, default `false`) in Settings wired to the `save_file` RPC handler.
- **Optional Debugger (`nvim-dap`)** (`F9`, `lua/ryoku_ide/dap.lua`): breakpoints, stepping, and variable inspection in the Debug drawer with graceful install hint when absent.
- **Test Explorer**: discovers and runs Python (`unittest`/`pytest`) and Go (`go test -json`) suites with per-test pass/fail/skip results and click-to-jump.
- **Beginner help & project templates** (`ui/TemplatesOverlay.qml`): toggleable Vim-mode hint bar in the status bar, on-demand AI error explanations, and Python, C++, and Kotlin starter project templates.

### Fixed
- Handled unborn Git branches (before the first commit) using `git branch --show-current` and `git rm --cached` for unstaging.
- Fixed missing `QtQuick.Layouts` import in `ui/EditorCanvas.qml`, `anchors.margins` inside a `ColumnLayout` in `ui/BottomDrawer.qml`, and `parent.parent.allChanges` binding in `ui/GitPanel.qml`.
- Guarded `DiffOverlay` against double-prefixing absolute file paths, closed leaked PTY file descriptors on error, and protected `save_file` against stale `_last_file_path`.
- Added strict project name validation in `create_project_template()` and `pcall` guard around `vim.lsp.util.convert_input_to_markdown_lines`.
- Removed duplicate `1.3.2` heading in `CHANGELOG.md`.

## [1.3.2] - 2026-12-30

### Fixed
- Installer no longer stops early when an `nvim` link already exists
- Desktop overrides are now opt-in instead of on by default

## [1.3.1] - 2026-12-29

### Fixed
- Installer no longer aborts early when `~/.local/bin/nvim` already exists during `--with-nvim-shim`; it warns, preserves the existing link unless `--force` is passed, and completes the installation.
- Replaced `eval` in `install.sh` with safe direct argument execution (`run_cmd`) and symlink-safe `PLUGIN_ROOT` resolution.
- Resolved symlinks via `readlink -f` in `backend/launch.sh` and `backend/start.sh` so running `~/.local/bin/neochud` locates `ui/main.qml` reliably from any working directory.
- Tightened editor character spacing in `ui/EditorCanvas.qml` by using exact fractional monospace advance (`fm.advanceWidth("0123456789") / 10.0`) and native ASCII run rendering.

### Changed
- Made overriding `ryoku-nvim.desktop` and `org.neovim.nvim.desktop` strictly opt-in via `--override-nvim-desktop`; default `./install.sh` only installs NeoChud's own `neochud.desktop` entry.

### Added
- Switched default editor font to classic terminal/Neovim `monospace` with live font presets (`monospace`, `DejaVu Sans Mono`, `Noto Sans Mono`, `JetBrainsMono Nerd Font Mono`, `FiraCode Nerd Font Mono`, `Hack Nerd Font Mono`).
- Rebuilt `ui/Settings.qml` as a dedicated VS Code-style **Settings tab** inside the tab strip (`Ctrl+,`), with live search, 8 category tabs, auto-apply persistence, letter-spacing & line-height controls, and Reset Defaults.

## [1.3.0] - 2026-12-29

### Fixed
- Fixed horizontal text/column misalignment in `EditorCanvas.qml` by rendering each glyph at its exact integer cell coordinate and flushing runs before wide-character continuation cells in `nvim_bridge.py`.
- Replaced Neovim's default intro art on empty unnamed buffers with a clean **NeoChud Welcome View** (`NEOCHUD - Everyone's a chud until a real chud walks in`) that disappears automatically when editing begins.

### Added
- **Xcode-inspired UI polish** (toolbar **▶ Run** button, refined rounded controls, calm spacing, zero overlap with Neovim core).
- **VS Code navigation**: Jump-bar **Breadcrumbs** (`ui/Breadcrumbs.qml`), **Back/Forward** (`Alt+Left` / `Alt+Right`), **Go to Line** (`Ctrl+G`), **Find in Files** (`Ctrl+Shift+F`, `ui/SearchOverlay.qml`), and **Command Palette** (`Ctrl+Shift+P`, `ui/CommandPalette.qml`).
- **Developer Tools & Previewers** (`ui/DevToolsOverlay.qml`): **Run Active File** (`Ctrl+Shift+R`), **UI Frontend Previewer** (Vite/Next/Astro/Svelte/React or static HTML), **Vercel App Previewer** (`vercel dev`, deploy preview, live URL opener), test runner, and code formatter.

## [1.2.0] - 2026-12-29

### Added
- Official **NeoChud** branding across UI, window titles, metadata, desktop entries, help docs, and installer scripts (while preserving backward-compatible `:Ryoku*` command aliases and legacy state-file migration).
- **VS Code-style Autocomplete** (`lua/ryoku_ide/complete.lua`, `ui/AutocompletePopup.qml`) with LSP, language keywords, buffer identifiers, and path completion.
- **Focus Mode** (`Ctrl+Shift+Z` / `F11` / TopBar button) hiding all IDE chrome for a pure Neovim typing space.
- **Canonical Ryoku System Theme Sync** mirroring Ryoku's `Scheme.qml` resolution order (`ryoku-wall-preview.json` → `shell.json:themePalette` → `colors.json`) with automatic dark/light mode detection.
- **RyoFiles Integration** (`:NeoChudReveal`, Tools menu, Explorer right-click menu) with `xdg-open` fallback.
- **Live Desktop Status Emitter** writing debounced atomic JSON updates to `$XDG_CACHE_HOME/ryoku/ide_status.json`.
- **Central Configuration Module** (`lua/ryoku_ide/config.lua`) and **Native LSP Auto-Setup** (`lua/ryoku_ide/lsp.lua`).
- **GitHub Release Prep**: `CONTRIBUTING.md`, `CHANGELOG.md`, `.github/workflows/ci.yml`, PR template, and issue templates.

## [1.1.0] - 2026-12-29

### Added
- **VS Code-style File Explorer** actions: New File (`Ctrl+N`), New Folder, inline hover actions, inline rename, Save As, Delete confirmation modal, Copy Path, and Collapse All.
- **AI Agents Hub** (`Ctrl+Shift+A`) integrating **Antigravity** and **Claude Code** with quick prompts and custom prompt forwarding.
- Automated debug & edge-case test suite (`tests/test_ide.py`).

## [1.0.0] - 2026-12-29

### Added
- Working headless Neovim Msgpack-RPC bridge (`backend/nvim_bridge.py`).
- Layered Quickshell QML UI (`ui/main.qml`, `EditorCanvas.qml`, `Sidebar.qml`, `TabBar.qml`, `StatusBar.qml`, `QuickOpen.qml`, `Settings.qml`).
- Top Bar with **Files**, **Tools**, **Keybinds** (`Ctrl+Shift+K`), and persistent **Command Snippets** (`Ctrl+Shift+S`).
- Distributable Neovim plugin layout (`plugin/`, `lua/ryoku_ide/`, `doc/`, `:checkhealth ryoku_ide`).
- Smart `nvim` shim (`bin/ryoku-nvim`), `install.sh`, `uninstall.sh`, and desktop overrides (`Terminal=false`).

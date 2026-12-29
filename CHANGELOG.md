# Changelog

All notable changes to **NeoChud** are documented in this file.

## 1.3.2 - 2026-12-30

### Fixed
- Installer no longer stops early when an `nvim` link already exists
- Desktop overrides are now opt-in instead of on by default

## 1.3.2 - 2026-12-30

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

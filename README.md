![NeoChud](assets/cover.png)


# NeoChud

**NeoChud** is a custom, distributable **Neovim IDE skin** built specifically for **Ryoku Linux**. It pairs a real Neovim engine (preserving your native `~/.config/nvim`, LazyVim plugins, and LSPs) with a fast **Quickshell QML** interface that automatically mirrors your Ryoku desktop theme.

## A. Project Introduction

- **What NeoChud is:** A lightweight IDE layer on top of headless Neovim (`ext_linegrid` + Msgpack-RPC) with a native Ryoku QML UI.
- **Purpose:** Give Ryoku Linux users the approachable visual workflow of VS Code (file explorer, tabs, autocomplete, snippets, menus, AI launchers) without giving up Neovim's modal editing speed.
- **Design philosophy:** Zero Electron bloat, real Neovim underneath, keyboard-first ergonomics, clean modular Lua/Python/QML architecture, and strict adherence to Ryoku's live system palette.
- **Relationship with Neovim & Ryoku:** NeoChud never replaces Neovim—it attaches to it over Msgpack-RPC. It reads Ryoku's canonical theme files (`shell.json`, `theme.json`, `colors.json`, preview) and integrates with **RyoFiles** and desktop status caching.

## B. Features

- **Native Ryoku Theme Sync (Dark & Light):** Resolves colors in Ryoku's exact `Scheme.qml` precedence order:
  1. `$XDG_RUNTIME_DIR/ryoku-wall-preview.json` (live wallpaper preview)
  2. `$XDG_CONFIG_HOME/ryoku/shell.json` → `themePalette` (fixed named themes)
  3. `$XDG_CACHE_HOME/ryoku/colors.json` (live wallpaper palette when `followWallpaper` is not `false`)
  4. Built-in warm Lithic dark/light fallback
- **Top Bar:** **Files**, **Tools**, **Dev** (Run, Frontend & Vercel previewers), **AI Agents** (`Ctrl+Shift+A`), **Keybinds** (`Ctrl+Shift+K`), **Snippets** (`Ctrl+Shift+S`), **▶ Run** (`Ctrl+Shift+R`), **Focus** mode toggle, and a `Ctrl+P` quick-open bar.
- **Welcome Screen:** Clean Xcode-inspired start view (`NEOCHUD  -  Everyone's a chud until a real chud walks in`) over empty unnamed buffers, hiding instantly when you type or open a file.
- **VS Code Navigation:** Jump-bar **Breadcrumbs**, **Back/Forward** (`Alt+Left` / `Alt+Right`), **Go to Line** (`Ctrl+G`), **Find in Files** (`Ctrl+Shift+F`, uses `rg` with Python fallback), and **Command Palette** (`Ctrl+Shift+P`).
- **Developer Tools & Previewers (`Ctrl+Shift+R` / Dev menu):** Auto-detects file runners (Python, Lua, JS/TS, Go, Rust, Bash, C/C++, QML), UI frontend dev servers (Vite, Next.js, Astro, Svelte, React, static HTML), **Vercel App Previewer** (`vercel dev`, preview deploy, custom URL launcher), test suites, and code formatters.
- **VS Code-Style Autocomplete:** Floating popup anchored at the live Neovim cursor combining attached LSP completions, language keywords, open-buffer identifiers, and string file paths. Auto-triggers in Insert mode or manually via `Ctrl+Space`.
- **Focus Mode (`Ctrl+Shift+Z` / `F11`):** Hides top bar, sidebar, tab bar, and status bar so only the pure Neovim editing canvas remains. Shows a brief hint pill that fades automatically.
- **VS Code-Style File Management:** Expandable Explorer tree with filter, inline New File (`Ctrl+N`) & New Folder, hover actions (`+`, Rename `✎`, Delete `×`), right-click context menu (New File/Folder, Rename, Delete with confirmation, Reveal in RyoFiles, Copy Path, Refresh), Save (`Ctrl+S`), Save As, Save All, Collapse All, and git status badges (`M`/`U`/`A`/`D`).
- **RyoFiles Integration:** Open any file's folder or workspace root directly in Ryoku's native `ryofiles` (falls back to `xdg-open` if unavailable), via Tools menu, Explorer right-click menu, or `:NeoChudReveal`.
- **Desktop Status Emitter:** Debounced atomic status snapshots written to `$XDG_CACHE_HOME/ryoku/ide_status.json` for desktop widgets/scripts (fails gracefully when absent or unwritable).
- **AI Agents Launcher (`Ctrl+Shift+A`):** Detects and launches **Antigravity** (`agy` CLI or `/usr/bin/antigravity`) and **Claude Code** (`claude`), with quick prompts (`Review git diff`, `Fix active file`, `Refactor & clean`) and custom prompt input.
- **Command & Code Snippets (`Ctrl+Shift+S`):** Persistent snippet library saved to `$XDG_STATE_HOME/neochud/snippets.json` (with automatic fallback reading legacy `ryoku-neovim-ide/snippets.json`). Insert code verbatim at cursor or execute Neovim Ex / Kitty commands.
- **Built-in Language & LSP Support:** Auto-enables installed language servers (`lua_ls`, `pyright`, `ruff`, `gopls`, `rust_analyzer`, `ts_ls`, `bashls`, `clangd`, `qmlls`, `jsonls`) via Neovim 0.11+'s native `vim.lsp.config` / `vim.lsp.enable` without requiring Mason.
- **Dedicated Settings Tab (`Ctrl+,`):** Full-page VS Code-style `⚙ Settings` tab inside the tab strip with live search, category sidebar (*Commonly Used*, *Editor*, *Appearance*, *Autocomplete*, *Files & Explorer*, *Ryoku Integration*, *Terminal & Dev*, *All Settings*), classic `monospace` default + font presets, letter-spacing & line-height tuning, auto-save persistence, and Reset Defaults.
- **Classic Monospace Rendering:** Exact fractional glyph advance (`monospace` default, matching terminal Neovim) with native ASCII run drawing for tight, crisp typing and per-cell positioning for non-ASCII / Nerd Font symbols.
- **Document Outline & Diagnostics:** Regex-based symbol outline (Lua, Python, QML, JS/TS, Go, Rust, Bash, Markdown), open buffer list, and live status bar error/warning counters.
- **Problems Panel (`Ctrl+Shift+M`):** Clickable error/warning counts in the status bar open a docked Problems tab across all buffers with severity filters (`All` / `Errors` / `Warnings`), click-to-jump navigation, and an explicit user-triggered **Explain** button that opens the AI Agents hub pre-filled with plain-language help.
- **LSP Navigation (`F12`, `Shift+F12`, `K`, `F2`):** Go to Definition, Find References, Hover Docs, and Rename Symbol via shortcuts and the editor right-click menu, with clean toast fallbacks when no LSP server is attached.
- **Git Panel:** Integrated sidebar **Git** tab showing branch, ahead/behind counts, staged/unstaged/untracked lists, color-coded unified diff modal (`ui/DiffOverlay.qml`), stage/unstage (including unborn branches before the first commit), commit, and confirmation-gated non-force push.
- **Session Restore:** Automatically persists open tabs, active file, and cursor positions per workspace in `$XDG_STATE_HOME/neochud/sessions.json` (toggleable in Settings).
- **Docked Terminal Panel (``Ctrl+` ``):** Built-in stdlib-PTY shell inside the bottom drawer with ANSI stripping, `Ctrl+C`, Clear/Restart, and clickable `file:line(:col)` error paths that jump directly in Neovim.
- **Split Editor:** Vertical (`◫`), horizontal (`⬓`), equalize (`=`), and close (`×S`) split controls in the tab bar, right-click menu, and Command Palette, keeping native Neovim split rendering intact.
- **Find & Replace Across Files (`Ctrl+Shift+H`):** Upgraded search overlay with case-sensitive (`Aa`), whole-word (`ab`), regex (`.*/`), live before/after line previews, per-match checkboxes, and a confirmation modal before modifying files.
- **Format on Save Toggle:** Dedicated `formatOnSave` toggle in Settings (default `false`) executed cleanly via the `save_file` RPC handler.
- **Debugger (`nvim-dap`, `F9`):** Optional wrapper (`lua/ryoku_ide/dap.lua`) exposing breakpoint toggling, stepping controls, breakpoints list, and local variables in the docked Debug tab. Fails gracefully with an install hint if `mfussenegger/nvim-dap` is absent.
- **Test Explorer:** Discovers and runs `unittest`, `pytest`, or `go test -json` suites with per-test pass/fail/skip indicators and click-to-jump navigation.
- **Beginner Help & Project Templates:** Toggleable Vim-mode hint bar in the status bar, on-demand plain-language error explanations via AI Agents, and starter project templates (**Python**, **C++**, **Kotlin**) with toolchain readiness checks.

## C. Architecture and Codebase Overview

```
.
├── backend/
│   ├── launch.sh              # Unified launcher (full IDE, --headless, --attach-only)
│   ├── nvim_bridge.py         # Async Python Msgpack-RPC bridge (grid, PTY terminal, session, LSP/DAP/Git RPCs)
│   ├── ide_services.py        # Modular stdlib helpers (Git ops, sessions, search/replace, tests, templates)
│   └── start.sh               # Backwards-compatible wrapper for launch.sh --headless
├── bin/
│   └── ryoku-nvim             # Smart `nvim` shim with terminal fallback & wrapper-terminal detach
├── doc/
│   ├── neochud.txt            # Vim help documentation (:help neochud)
│   └── ryoku-ide.txt          # Legacy redirect to neochud.txt
├── lua/ryoku_ide/
│   ├── config.lua             # Single source of truth for all configurable defaults
│   ├── init.lua               # Dual-mode entrypoint (Neovim plugin + standalone config)
│   ├── theme.lua              # Live Ryoku system theme sync (dark/light aware)
│   ├── complete.lua           # Autocomplete provider (LSP, keywords, buffers, paths)
│   ├── lsp.lua                # Native Neovim LSP auto-enable & navigation helpers
│   ├── dap.lua                # Optional nvim-dap wrapper (breakpoints, stepping, variables)
│   ├── statusline.lua         # Dynamic statusline & mode/git/diagnostic helpers
│   ├── commands.lua           # :NeoChud* commands & backward-compatible :Ryoku* aliases
│   ├── keymaps.lua            # Ergonomic Neovim keymaps
│   └── health.lua             # :checkhealth ryoku_ide diagnostics
├── plugin/
│   └── ryoku_ide.lua          # Auto-loaded plugin entrypoint
├── ui/
│   ├── main.qml               # Root FloatingWindow, Focus Mode, bridge wiring
│   ├── IdeTheme.qml           # Live Ryoku Scheme.qml-compatible palette watcher
│   ├── TopBar.qml             # Files, Tools, AI Agents, Keybinds, Snippets, Focus
│   ├── Sidebar.qml            # Explorer tree + Outline / Open Buffers
│   ├── TabBar.qml             # Buffer tabs + quick actions
│   ├── EditorCanvas.qml       # ext_linegrid canvas renderer + keyboard/mouse router
│   ├── AutocompletePopup.qml  # Cursor-anchored VS Code-style completion menu
│   ├── StatusBar.qml          # Mode badge, git branch, diagnostics, cursor, socket status
│   ├── QuickOpen.qml          # Ctrl+P fuzzy file finder
│   ├── KeybindsOverlay.qml    # Ctrl+Shift+K searchable keybind reference
│   ├── SnippetsOverlay.qml    # Ctrl+Shift+S persistent snippet manager
│   ├── AgentsOverlay.qml      # Ctrl+Shift+A Antigravity & Claude Code hub
│   ├── PromptOverlay.qml      # Save As / Rename / Delete confirmation modal
│   ├── Settings.qml           # Ctrl+, dedicated VS Code-style Settings tab
│   ├── WelcomeView.qml        # Empty-buffer NeoChud start view
│   ├── Breadcrumbs.qml        # Xcode-style jump bar (Back/Forward, path, Format)
│   ├── SearchOverlay.qml      # Ctrl+Shift+F / Ctrl+Shift+H Find & Replace with live preview
│   ├── CommandPalette.qml     # Ctrl+Shift+P searchable command palette
│   ├── DevToolsOverlay.qml    # Run, Frontend & Vercel previewers, tests, formatter
│   ├── BottomDrawer.qml       # Docked Problems, PTY Terminal, Debug (nvim-dap), and Tests drawer
│   ├── GitPanel.qml           # Sidebar Git tab (diff, stage, unstage, commit, push)
│   ├── DiffOverlay.qml        # Color-coded unified Git diff modal
│   ├── LspOverlay.qml         # LSP Hover docs & References/Definitions picker
│   ├── TemplatesOverlay.qml   # Python, C++, and Kotlin starter project wizard
│   └── icons/ide.svg          # Application icon
├── tests/
│   └── test_ide.py            # Automated unit, E2E RPC, security, plugin & installer tests
├── .github/                   # CI workflow, PR template, issue templates
├── install.sh                 # Installer (plugin spec, neochud bin, desktop overrides, optional nvim shim)
├── uninstall.sh               # Clean uninstaller preserving user settings/snippets
├── manifest.json              # Package metadata
├── CONTRIBUTING.md            # Contribution guide
├── CHANGELOG.md               # Release history
└── LICENSE                    # MIT License
```

## D. Installation Guide (Ryoku Linux)

### 1. System Requirements & Dependencies

**Required:**
- `nvim` (0.10+; 0.11+ recommended for native `vim.lsp.config`)
- `quickshell`
- `python3` with `python-msgpack` (`sudo pacman -S python-msgpack`)

**Optional:**
- `ryofiles` (native Ryoku file manager integration)
- `kitty` (integrated terminal & Claude Code launcher)
- `wl-copy` (`wl-clipboard`, for Copy Path)
- `git` (for branch, Explorer status badges, and Git panel)
- `pytest`, `go`, `g++`, `kotlinc`/`gradle` (optional test runners & project template toolchains)
- `mfussenegger/nvim-dap` (optional Neovim plugin for the Debug drawer)
- Any LSP server binaries (e.g. `lua-language-server`, `pyright`, `ruff`, `gopls`, `rust-analyzer`, `clangd`, `qmlls`)

### 2. GitHub Installation (Recommended)

```bash
git clone https://github.com/DaddyisLegit/NeoChud.git ~/Apps/NeoChud
cd ~/Apps/NeoChud
./install.sh
```

By default, `./install.sh` is non-destructive and leaves your existing `nvim` command and Neovim desktop entries untouched:
1. Checks required & optional dependencies.
2. Installs the LazyVim plugin spec to `~/.config/nvim/lua/plugins/neochud.lua`.
3. Links `~/.local/bin/neochud` → `backend/launch.sh`.
4. Installs NeoChud's own launcher entry at `~/.local/share/applications/neochud.desktop`.

Optional opt-in flags:
- `--with-nvim-shim` — links `~/.local/bin/nvim` → `bin/ryoku-nvim` so running `nvim` opens NeoChud in graphical sessions (if an `nvim` link already exists, it warns, keeps it, and finishes installing; pass `--force` to replace it).
- `--override-nvim-desktop` — also overrides `ryoku-nvim.desktop` and `org.neovim.nvim.desktop` with `Terminal=false` so opening Neovim from Ryoku's launcher opens NeoChud without an extra Kitty window.
- `--auto-launch` — sets `auto_launch = true` in the generated LazyVim spec.
- `--no-desktop` — skips installing desktop entries.
- `--dry-run` — previews actions without writing any files.

### 3. Manual `lazy.nvim` Installation (No Shim)

Add to `~/.config/nvim/lua/plugins/neochud.lua`:

```lua
return {
  {
    "DaddyisLegit/NeoChud", -- or `dir = "/path/to/NeoChud"`
    name = "neochud",
    lazy = false,
    opts = {
      auto_launch = false,
      apply_theme = true,
      statusline = false,
      keymaps = false,
      use_user_config = true,
    },
  },
}
```

### 4. Verify Installation

```bash
neochud --help
nvim --tui -c "checkhealth ryoku_ide"
```

### 5. Upgrading & Uninstalling

```bash
# Upgrade
cd ~/Apps/NeoChud && git pull && ./install.sh --with-nvim-shim --force

# Uninstall (keeps your snippets/settings in ~/.local/state/neochud)
./uninstall.sh
```

## E. Usage Guide

```bash
neochud                        # Open NeoChud in current directory
neochud /path/to/project       # Open project folder
neochud path/to/file.lua       # Open file
nvim                           # Launches NeoChud (with --with-nvim-shim)
nvim --tui                     # Force classic terminal Neovim
NEOCHUD_DISABLE=1 nvim         # Bypass NeoChud shim once
./backend/launch.sh --headless # Run RPC server only
```

### Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| `Ctrl+P` | Quick Open fuzzy file finder |
| `Ctrl+Shift+P` | Command Palette |
| `Ctrl+Shift+F` | Find in Files (workspace text search) |
| `Ctrl+Shift+H` | Find and Replace across files (with preview & confirmation) |
| `Ctrl+Shift+M` | Toggle Problems panel |
| ``Ctrl+` `` | Toggle docked Terminal panel |
| `F12` / `Shift+F12` | LSP Go to Definition / Find References |
| `K` / `F2` | LSP Hover Docs / Rename Symbol |
| `F9` | Toggle Debugger Breakpoint (`nvim-dap`) |
| `Ctrl+G` | Go to Line |
| `Alt+Left` / `Alt+Right` | Navigate Back / Forward (Neovim jump list) |
| `Ctrl+Shift+R` | Run Active File |
| `Ctrl+N` | New file in workspace |
| `Ctrl+S` | Save current buffer |
| `Ctrl+Space` | Trigger autocomplete popup |
| `Tab` / `Enter` | Accept selected autocomplete item |
| `Ctrl+Shift+Z` / `F11` | Toggle Focus Mode (pure Neovim typing space) |
| `Ctrl+B` | Toggle Explorer / Outline sidebar |
| `Ctrl+Shift+O` | Show document Outline & open buffers |
| `Ctrl+Shift+A` | Open AI Agents (Antigravity & Claude Code) |
| `Ctrl+Shift+S` | Open Command Snippets manager |
| `Ctrl+Shift+K` | Open Keybinds cheat-sheet |
| `Ctrl+Shift+T` | Open Kitty terminal in workspace |
| `Ctrl+=` / `Ctrl+-` | Zoom editor font size |
| `Ctrl+,` | Open NeoChud settings |

### Neovim Commands

- `:NeoChud [path]` (alias `:RyokuIDE`) — Attach GUI skin to current Neovim
- `:NeoChudStop` (alias `:RyokuIDEStop`) — Detach GUI window
- `:NeoChudReveal [path]` — Reveal current folder in RyoFiles
- `:NeoChudReloadTheme` (alias `:RyokuReloadTheme`) — Reload Ryoku system theme
- `:NeoChudStatus` (alias `:RyokuModeStatus`) — Show mode, file, and cursor
- `:NeoChudDiagnostics` — Print JSON diagnostics across all buffers
- `:NeoChudState` (alias `:RyokuState`) — Print JSON state snapshot
- `:NeoChudOpen <file>` (alias `:RyokuOpen`) — Open file
- `:checkhealth ryoku_ide` — Verify environment and dependencies

## F. Developer Guide

- **Configuration:** Edit defaults in [lua/ryoku_ide/config.lua](lua/ryoku_ide/config.lua).
- **Theme system:** Edit [lua/ryoku_ide/theme.lua](lua/ryoku_ide/theme.lua) and [ui/IdeTheme.qml](ui/IdeTheme.qml) together so Neovim and QML chrome stay in sync.
- **Autocomplete:** Add language keywords or new sources in [lua/ryoku_ide/complete.lua](lua/ryoku_ide/complete.lua) and update the popup styling in [ui/AutocompletePopup.qml](ui/AutocompletePopup.qml).
- **Language / LSP support:** Add server definitions under `lsp.servers` in [lua/ryoku_ide/config.lua](lua/ryoku_ide/config.lua) and outline regexes in `OUTLINE_PATTERNS` inside [backend/nvim_bridge.py](backend/nvim_bridge.py).
- **UI components:** Every QML component in `ui/` is standalone and reads colors exclusively from the `theme` object (`IdeTheme.qml`).
- **Running tests:**
  ```bash
  python3 tests/test_ide.py
  bash -n backend/launch.sh backend/start.sh bin/ryoku-nvim install.sh uninstall.sh
  ```

## G. Troubleshooting

- **`python-msgpack` missing:** Run `sudo pacman -S python-msgpack`.
- **Extra Kitty window opens:** Re-run `./install.sh --with-nvim-shim` to ensure both `ryoku-nvim.desktop` and `org.neovim.nvim.desktop` are overridden with `Terminal=false`.
- **Theme didn't update:** Ensure `~/.cache/ryoku/colors.json` or `~/.config/ryoku/shell.json` is readable, or trigger Tools → Reload Ryoku Theme (`:NeoChudReloadTheme`).
- **Need plain terminal Neovim:** Use `nvim --tui` or `NEOCHUD_DISABLE=1 nvim`.
- **Check diagnostics:** Run `nvim --tui -c "checkhealth ryoku_ide"`.

## H. Contribution Guidelines

See [CONTRIBUTING.md](CONTRIBUTING.md) for branch conventions, testing requirements, and pull request steps.

## I. License and Credits

Licensed under the **MIT License** — see [LICENSE](LICENSE).
Built by Dhanvin for the **Ryoku Linux** community, powered by **Neovim** and **Quickshell**.

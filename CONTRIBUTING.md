# Contributing to NeoChud

Thank you for helping improve NeoChud for Ryoku Linux!

## Getting Started

1. Fork this repository and clone your fork.
2. Create a feature branch:
   ```bash
   git checkout -b feat/your-feature-name
   ```
3. Ensure dependencies are installed: `nvim` (0.10+), `quickshell`, `python3`, `python-msgpack`.

## Architecture Rules

- **Keep internal modules stable:** Preserve `lua/ryoku_ide/` module names and backward-compatible `:Ryoku*` command aliases.
- **No hardcoded colors or personal paths:** Always read colors from `IdeTheme.qml` / `lua/ryoku_ide/theme.lua`, and resolve paths dynamically via XDG env vars or `plugin_root()`.
- **Fail gracefully:** Optional Ryoku tools (`ryofiles`, `kitty`, `wl-copy`, LSP binaries) must degrade cleanly when absent.
- **Document intent:** Comment architectural decisions and integration points rather than trivial lines.

## Testing Before Opening a PR

Run all automated checks:

```bash
bash -n backend/launch.sh backend/start.sh bin/ryoku-nvim install.sh uninstall.sh
python3 -m py_compile backend/nvim_bridge.py tests/test_ide.py
jq -e . manifest.json >/dev/null
python3 tests/test_ide.py
```

If you changed QML files, also verify loading cleanly with:

```bash
QT_QPA_PLATFORM=offscreen quickshell -p ui/main.qml
```

## Submitting a Pull Request

- Keep changes focused on a single feature or fix.
- Update `README.md`, `CHANGELOG.md`, and `doc/neochud.txt` when adding user-facing features or options.
- Include clear test notes describing what you verified and any environment limitations (e.g. offscreen vs. live Wayland).

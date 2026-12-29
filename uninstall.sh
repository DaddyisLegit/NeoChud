#!/usr/bin/env bash
# NeoChud Uninstaller
# Cleanly removes files created by install.sh without touching user data or snippets.

set -euo pipefail

PLUGIN_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
BIN_DIR="$HOME/.local/bin"

PLUGIN_SPEC="$CONFIG_HOME/nvim/lua/plugins/neochud.lua"
LEGACY_PLUGIN_SPEC="$CONFIG_HOME/nvim/lua/plugins/ryoku-ide.lua"
NEOCHUD_BIN="$BIN_DIR/neochud"
SHIM_TARGET="$BIN_DIR/nvim"
DESKTOP_FILES=(
    "$DATA_HOME/applications/neochud.desktop"
    "$DATA_HOME/applications/ryoku-nvim.desktop"
    "$DATA_HOME/applications/org.neovim.nvim.desktop"
)
LEGACY_DESKTOP_FILE="$DATA_HOME/applications/ryoku-neovim-ide.desktop"

if [[ -L "$NEOCHUD_BIN" ]]; then
    TARGET="$(readlink -f "$NEOCHUD_BIN" 2>/dev/null || true)"
    if [[ "$TARGET" == "$PLUGIN_ROOT/backend/launch.sh" ]]; then
        rm -f "$NEOCHUD_BIN"
        echo "Removed command: $NEOCHUD_BIN"
    fi
fi

if [[ -L "$SHIM_TARGET" ]]; then
    TARGET="$(readlink -f "$SHIM_TARGET" 2>/dev/null || true)"
    if [[ "$TARGET" == "$PLUGIN_ROOT/bin/ryoku-nvim" ]]; then
        rm -f "$SHIM_TARGET"
        echo "Removed nvim shim: $SHIM_TARGET"
    else
        echo "Kept $SHIM_TARGET (points to $TARGET, not NeoChud)"
    fi
fi

for spec in "$PLUGIN_SPEC" "$LEGACY_PLUGIN_SPEC"; do
    if [[ -f "$spec" ]] && grep -qE "neochud|ryoku-neovim-ide" "$spec" 2>/dev/null; then
        rm -f "$spec"
        echo "Removed plugin spec: $spec"
    fi
done

for df in "${DESKTOP_FILES[@]}"; do
    if [[ -f "$df" ]] && grep -qE "NeoChud|Ryoku Neovim IDE" "$df" 2>/dev/null; then
        rm -f "$df"
        echo "Removed desktop entry: $df"
    fi
done
if [[ -f "$LEGACY_DESKTOP_FILE" ]]; then
    rm -f "$LEGACY_DESKTOP_FILE"
    echo "Removed legacy desktop entry: $LEGACY_DESKTOP_FILE"
fi
if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$DATA_HOME/applications" 2>/dev/null || true
fi

echo "NeoChud uninstalled. (User settings/snippets in ~/.local/state/neochud were kept.)"

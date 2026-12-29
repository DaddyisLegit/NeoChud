#!/usr/bin/env bash
# NeoChud Installer (Ryoku Linux)
# Installs NeoChud as a Neovim / LazyVim plugin, creates `~/.local/bin/neochud`,
# and installs `neochud.desktop`. Replacing existing Neovim launcher entries
# (`--override-nvim-desktop`) and linking `~/.local/bin/nvim` (`--with-nvim-shim`)
# are strictly opt-in.

set -euo pipefail

SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
PLUGIN_ROOT="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
WITH_SHIM=0
WITH_DESKTOP=1
OVERRIDE_NVIM_DESKTOP=0
DRY_RUN=0
FORCE=0
AUTO_LAUNCH="false"
SHIM_INSTALLED=0
SHIM_SKIPPED=0

usage() {
    cat <<'EOF'
Usage: install.sh [options]

Options:
  --with-nvim-shim         Symlink ~/.local/bin/nvim -> bin/ryoku-nvim so `nvim` launches NeoChud
  --override-nvim-desktop  Opt-in: override ryoku-nvim.desktop and org.neovim.nvim.desktop
                           with Terminal=false so app launchers open NeoChud without Kitty
  --auto-launch            Enable auto_launch = true in the generated LazyVim plugin spec
  --no-desktop             Skip installing desktop entries in ~/.local/share/applications
  --force                  Overwrite existing plugin spec or nvim link if present
  --dry-run                Print actions without writing any files
  -h, --help               Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --with-nvim-shim)        WITH_SHIM=1; shift ;;
        --override-nvim-desktop) OVERRIDE_NVIM_DESKTOP=1; shift ;;
        --auto-launch)           AUTO_LAUNCH="true"; shift ;;
        --no-desktop)            WITH_DESKTOP=0; shift ;;
        --force)                 FORCE=1; shift ;;
        --dry-run)               DRY_RUN=1; shift ;;
        -h|--help)               usage; exit 0 ;;
        *)
            echo "Error: unknown option: $1" >&2
            exit 1
            ;;
    esac
done

CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
BIN_DIR="$HOME/.local/bin"

PLUGIN_SPEC_DIR="$CONFIG_HOME/nvim/lua/plugins"
PLUGIN_SPEC="$PLUGIN_SPEC_DIR/neochud.lua"
LEGACY_PLUGIN_SPEC="$PLUGIN_SPEC_DIR/ryoku-ide.lua"
NEOCHUD_BIN="$BIN_DIR/neochud"
SHIM_TARGET="$BIN_DIR/nvim"
DESKTOP_DIR="$DATA_HOME/applications"
NEOCHUD_DESKTOP="$DESKTOP_DIR/neochud.desktop"
NVIM_OVERRIDE_DESKTOPS=(
    "$DESKTOP_DIR/ryoku-nvim.desktop"
    "$DESKTOP_DIR/org.neovim.nvim.desktop"
)
LEGACY_DESKTOP_FILE="$DESKTOP_DIR/ryoku-neovim-ide.desktop"

run_cmd() {
    if [[ "$DRY_RUN" -eq 1 ]]; then
        printf '[dry-run]'
        printf ' %q' "$@"
        printf '\n'
    else
        "$@"
    fi
}

write_desktop_entry() {
    local dest="$1"
    if [[ "$DRY_RUN" -eq 1 ]]; then
        echo "[dry-run] write $dest"
        return 0
    fi
    cat > "$dest" <<EOF
[Desktop Entry]
Type=Application
Name=NeoChud
GenericName=IDE
Comment=NeoChud — Neovim IDE skin natively integrated with Ryoku Linux
Exec=${PLUGIN_ROOT}/backend/launch.sh --use-user-config %F
Terminal=false
Icon=${PLUGIN_ROOT}/ui/icons/ide.svg
Categories=Utility;TextEditor;Development;IDE;
MimeType=text/plain;text/markdown;text/x-readme;application/json;text/xml;application/xml;text/x-shellscript;application/x-shellscript;text/x-python;text/x-lua;text/css;text/html;text/x-csrc;text/x-chdr;text/x-c++src;text/x-go;application/toml;text/x-toml;application/x-yaml;text/yaml;
Keywords=neochud;editor;vim;neovim;nvim;text;code;ide;ryoku;
EOF
    echo "Installed desktop entry: $dest"
}

echo "Installing NeoChud from: $PLUGIN_ROOT"

# 1. Dependency checks
MISSING_REQ=0
for dep in nvim python3 quickshell; do
    if ! command -v "$dep" >/dev/null 2>&1; then
        echo "Warning: required dependency '$dep' is not in PATH." >&2
        MISSING_REQ=1
    fi
done
if ! python3 -c "import msgpack" >/dev/null 2>&1; then
    echo "Warning: Python 'msgpack' module is missing (install: pacman -S python-msgpack)." >&2
    MISSING_REQ=1
fi
for opt in ryofiles kitty wl-copy git; do
    if ! command -v "$opt" >/dev/null 2>&1; then
        echo "Note: optional tool '$opt' not found in PATH."
    fi
done
if [[ "$MISSING_REQ" -ne 0 ]]; then
    echo "Continuing install, but NeoChud requires the missing dependencies above to launch." >&2
fi

# 2. Ensure executable bits and state directory
run_cmd chmod +x \
    "$PLUGIN_ROOT/bin/ryoku-nvim" \
    "$PLUGIN_ROOT/backend/launch.sh" \
    "$PLUGIN_ROOT/backend/start.sh" \
    "$PLUGIN_ROOT/backend/nvim_bridge.py"
run_cmd mkdir -p "$STATE_HOME/neochud"

# 3. Install LazyVim / Neovim plugin spec
if [[ -e "$PLUGIN_SPEC" && "$FORCE" -ne 1 ]]; then
    echo "Skipping existing plugin spec: $PLUGIN_SPEC (use --force to overwrite)"
else
    if [[ "$DRY_RUN" -eq 1 ]]; then
        echo "[dry-run] write $PLUGIN_SPEC (dir = \"$PLUGIN_ROOT\", auto_launch = $AUTO_LAUNCH)"
    else
        mkdir -p "$PLUGIN_SPEC_DIR"
        if [[ -f "$LEGACY_PLUGIN_SPEC" ]] && grep -q "ryoku-neovim-ide" "$LEGACY_PLUGIN_SPEC" 2>/dev/null; then
            rm -f "$LEGACY_PLUGIN_SPEC"
        fi
        cat > "$PLUGIN_SPEC" <<EOF
-- NeoChud plugin spec (generated by install.sh)
return {
  {
    dir = "${PLUGIN_ROOT}",
    name = "neochud",
    lazy = false,
    opts = {
      auto_launch = ${AUTO_LAUNCH},
      apply_theme = true,
      statusline = false, -- keep your native statusline inside LazyVim
      keymaps = false,    -- keep your native keymaps inside LazyVim
      use_user_config = true,
    },
  },
}
EOF
        echo "Installed Neovim plugin spec: $PLUGIN_SPEC"
    fi
fi

# 4. Install `neochud` launcher command
if [[ -d "$NEOCHUD_BIN" && ! -L "$NEOCHUD_BIN" ]]; then
    echo "Warning: skipping $NEOCHUD_BIN because a directory exists there." >&2
elif [[ -e "$NEOCHUD_BIN" && ! -L "$NEOCHUD_BIN" && "$FORCE" -ne 1 ]]; then
    echo "Warning: skipping existing $NEOCHUD_BIN (use --force to replace)." >&2
else
    run_cmd mkdir -p "$BIN_DIR"
    run_cmd ln -sf "$PLUGIN_ROOT/backend/launch.sh" "$NEOCHUD_BIN"
    [[ "$DRY_RUN" -eq 0 ]] && echo "Installed command: $NEOCHUD_BIN"
fi

# 5. Install optional `nvim` shim (never abort the rest of install on an existing link)
if [[ "$WITH_SHIM" -eq 1 ]]; then
    if [[ -d "$SHIM_TARGET" && ! -L "$SHIM_TARGET" ]]; then
        echo "Warning: skipping nvim shim; $SHIM_TARGET is a directory." >&2
        SHIM_SKIPPED=1
    elif [[ -e "$SHIM_TARGET" || -L "$SHIM_TARGET" ]]; then
        EXISTING_RESOLVED="$(readlink -f "$SHIM_TARGET" 2>/dev/null || true)"
        EXISTING_RAW="$(readlink "$SHIM_TARGET" 2>/dev/null || printf '%s' "$SHIM_TARGET")"
        if [[ "$EXISTING_RESOLVED" == "$PLUGIN_ROOT/bin/ryoku-nvim" ]]; then
            echo "Shim already installed: $SHIM_TARGET -> $PLUGIN_ROOT/bin/ryoku-nvim"
            SHIM_INSTALLED=1
        elif [[ "$FORCE" -ne 1 ]]; then
            echo "Warning: keeping existing $SHIM_TARGET ($EXISTING_RAW); re-run with --with-nvim-shim --force to replace it." >&2
            SHIM_SKIPPED=1
        else
            run_cmd mkdir -p "$BIN_DIR"
            run_cmd ln -sf "$PLUGIN_ROOT/bin/ryoku-nvim" "$SHIM_TARGET"
            [[ "$DRY_RUN" -eq 0 ]] && echo "Replaced nvim shim: $SHIM_TARGET -> $PLUGIN_ROOT/bin/ryoku-nvim"
            SHIM_INSTALLED=1
        fi
    else
        run_cmd mkdir -p "$BIN_DIR"
        run_cmd ln -s "$PLUGIN_ROOT/bin/ryoku-nvim" "$SHIM_TARGET"
        [[ "$DRY_RUN" -eq 0 ]] && echo "Installed nvim shim: $SHIM_TARGET -> $PLUGIN_ROOT/bin/ryoku-nvim"
        SHIM_INSTALLED=1
    fi
fi

# 6. Install NeoChud's own desktop entry; Neovim launcher overrides are strictly opt-in
if [[ "$WITH_DESKTOP" -eq 1 ]]; then
    run_cmd mkdir -p "$DESKTOP_DIR"
    if [[ "$DRY_RUN" -ne 1 && -f "$LEGACY_DESKTOP_FILE" ]] && grep -q "Ryoku Neovim IDE" "$LEGACY_DESKTOP_FILE" 2>/dev/null; then
        rm -f "$LEGACY_DESKTOP_FILE"
    fi
    write_desktop_entry "$NEOCHUD_DESKTOP"
    if [[ "$OVERRIDE_NVIM_DESKTOP" -eq 1 ]]; then
        for df in "${NVIM_OVERRIDE_DESKTOPS[@]}"; do
            write_desktop_entry "$df"
        done
    else
        echo "Note: leaving existing Neovim desktop entries untouched (pass --override-nvim-desktop to replace them)."
    fi
    if [[ "$DRY_RUN" -ne 1 ]] && command -v update-desktop-database >/dev/null 2>&1; then
        update-desktop-database "$DESKTOP_DIR" 2>/dev/null || true
    fi
elif [[ "$OVERRIDE_NVIM_DESKTOP" -eq 1 ]]; then
    echo "Warning: --no-desktop was passed, so --override-nvim-desktop was skipped." >&2
fi

echo
echo "NeoChud installed!"
echo "- Launch directly: \`neochud\` (or \`neochud /path/to/project\`)"
echo "- Inside Neovim: \`:NeoChud\` to attach, \`:checkhealth ryoku_ide\` to verify."
if [[ "$SHIM_INSTALLED" -eq 1 ]]; then
    echo "- \`nvim\` shim is active in graphical sessions; use \`nvim --tui\` or \`NEOCHUD_DISABLE=1 nvim\` for terminal Neovim."
elif [[ "$SHIM_SKIPPED" -eq 1 ]]; then
    echo "- Existing \`$SHIM_TARGET\` was kept unchanged. Re-run with \`--with-nvim-shim --force\` if you want to replace it."
else
    echo "- Existing \`nvim\` command was left untouched (pass \`--with-nvim-shim\` to opt in)."
fi
if [[ "$WITH_DESKTOP" -eq 1 && "$OVERRIDE_NVIM_DESKTOP" -ne 1 ]]; then
    echo "- Existing Neovim desktop entries were left untouched (pass \`--override-nvim-desktop\` to opt in)."
fi

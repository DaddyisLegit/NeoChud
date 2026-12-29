#!/usr/bin/env bash
# Ryoku Neovim IDE Launcher
# Launches the Quickshell custom IDE connected to a real headless Neovim engine,
# attaches to an existing Neovim socket (--attach-only), or runs only the
# headless RPC server (--headless).

set -euo pipefail

SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

SOCKET_PATH="${RYOKU_NEOVIM_SOCKET:-}"
HEADLESS_ONLY=0
ATTACH_ONLY="${RYOKU_IDE_ATTACH_ONLY:-0}"
USE_USER_CONFIG="${RYOKU_IDE_USE_USER_CONFIG:-0}"
TARGET_PATH=""
EXTRA_ARGS=()

usage() {
    cat <<'EOF'
Usage: launch.sh [options] [directory|file] [-- <extra nvim args>...]

Options:
  --headless          Run only the headless Neovim RPC server on the socket
  --attach-only       Attach the IDE UI to an already-running Neovim socket
  --socket <path>     Custom Unix socket path (auto-generated per window by default)
  --use-user-config   Load ~/.config/nvim instead of the bundled lua/ryoku_ide config
  -h, --help          Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --headless)
            HEADLESS_ONLY=1
            shift
            ;;
        --attach-only)
            ATTACH_ONLY=1
            shift
            ;;
        --socket)
            if [[ $# -lt 2 ]]; then
                echo "Error: --socket requires a path" >&2
                exit 1
            fi
            SOCKET_PATH="$2"
            shift 2
            ;;
        --use-user-config)
            USE_USER_CONFIG=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        --)
            shift
            EXTRA_ARGS=("$@")
            break
            ;;
        *)
            if [[ -z "$TARGET_PATH" ]]; then
                TARGET_PATH="$1"
            else
                EXTRA_ARGS+=("$1")
            fi
            shift
            ;;
    esac
done

# Default socket: unique per window unless explicitly set
if [[ -z "$SOCKET_PATH" ]]; then
    if [[ "$HEADLESS_ONLY" -eq 1 ]]; then
        SOCKET_PATH="/tmp/ryoku-neovim-ide.sock"
    else
        SOCKET_PATH="/tmp/ryoku-neovim-ide-$$-$RANDOM.sock"
    fi
fi

# Require core dependencies
if [[ "$ATTACH_ONLY" -ne 1 ]]; then
    if ! command -v nvim >/dev/null 2>&1; then
        echo "Error: 'nvim' is not installed or not in PATH." >&2
        exit 1
    fi
fi

# Resolve target directory and optional initial file
TARGET_DIR="$PWD"
INITIAL_FILE=""
if [[ -n "$TARGET_PATH" ]]; then
    if [[ -d "$TARGET_PATH" ]]; then
        TARGET_DIR="$(cd "$TARGET_PATH" && pwd)"
    elif [[ -f "$TARGET_PATH" ]]; then
        INITIAL_FILE="$(cd "$(dirname "$TARGET_PATH")" && pwd)/$(basename "$TARGET_PATH")"
        TARGET_DIR="$(dirname "$INITIAL_FILE")"
    elif [[ "$HEADLESS_ONLY" -eq 0 ]]; then
        # Allow opening a brand-new file path passed on the CLI
        INITIAL_FILE="$TARGET_PATH"
    fi
fi

# Ensure state dir exists when running in a standard desktop session
STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
mkdir -p "$STATE_HOME/ryoku-neovim-ide" 2>/dev/null || true

export RYOKU_IDE_ROOT="$PROJECT_DIR"
export RYOKU_IDE_CWD="$TARGET_DIR"
export RYOKU_IDE_FILE="$INITIAL_FILE"
export RYOKU_NEOVIM_SOCKET="$SOCKET_PATH"
export RYOKU_IDE_ATTACH_ONLY="$ATTACH_ONLY"
export RYOKU_IDE_USE_USER_CONFIG="$USE_USER_CONFIG"

if [[ "${#EXTRA_ARGS[@]}" -gt 0 ]]; then
    export RYOKU_IDE_NVIM_ARGS="$(python3 -c 'import json, sys; print(json.dumps(sys.argv[1:]))' "${EXTRA_ARGS[@]}")"
else
    export RYOKU_IDE_NVIM_ARGS=""
fi

if [[ "$HEADLESS_ONLY" -eq 1 ]]; then
    rm -f "$SOCKET_PATH"
    mkdir -p "$(dirname "$SOCKET_PATH")"

    NVIM_BIN="${RYOKU_REAL_NVIM:-nvim}"
    NVIM_ARGS=(--headless --listen "$SOCKET_PATH")
    if [[ "$USE_USER_CONFIG" -ne 1 ]]; then
        NVIM_ARGS+=(-u "$PROJECT_DIR/lua/ryoku_ide/init.lua")
    fi
    if [[ "${#EXTRA_ARGS[@]}" -gt 0 ]]; then
        NVIM_ARGS+=("${EXTRA_ARGS[@]}")
    elif [[ -n "$INITIAL_FILE" ]]; then
        NVIM_ARGS+=("$INITIAL_FILE")
    fi

    "$NVIM_BIN" "${NVIM_ARGS[@]}" &
    NVIM_PID=$!

    cleanup() {
        kill "$NVIM_PID" 2>/dev/null || true
        wait "$NVIM_PID" 2>/dev/null || true
        rm -f "$SOCKET_PATH"
    }
    trap cleanup EXIT INT TERM

    echo "Ryoku Neovim IDE backend listening at $SOCKET_PATH (pid $NVIM_PID)"
    wait "$NVIM_PID"
    exit 0
fi

# Full IDE mode checks
for bin in python3 quickshell; do
    if ! command -v "$bin" >/dev/null 2>&1; then
        echo "Error: '$bin' is required for full IDE mode." >&2
        exit 1
    fi
done

if ! python3 -c "import msgpack" >/dev/null 2>&1; then
    echo "Error: Python 'msgpack' module is required (install python-msgpack)." >&2
    exit 1
fi

exec quickshell -p "$PROJECT_DIR/ui/main.qml"

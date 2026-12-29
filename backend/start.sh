#!/usr/bin/env bash
# Backwards-compatible wrapper to start the headless Neovim backend socket server.
set -euo pipefail

SCRIPT_PATH="$(readlink -f "${BASH_SOURCE[0]}")"
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" && pwd)"
exec "$SCRIPT_DIR/launch.sh" --headless "$@"

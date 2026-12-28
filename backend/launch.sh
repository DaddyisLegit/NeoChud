#!/usr/bin/env bash
# Ryoku Neovim IDE Unified Launcher
# Starts headless socket backend and launches the QML UI + interactive editor

SOCKET_PATH="/tmp/ryoku-neovim-ide.sock"
rm -f "$SOCKET_PATH"

# 1. Start headless Neovim engine with socket listener
nvim --headless --embed --listen "$SOCKET_PATH" &
NVIM_PID=$!

# 2. Launch Quickshell QML interface
quickshell -p "$(dirname "$0")/../ui/main.qml" &
QS_PID=$!

# 3. Launch an interactive kitty terminal running nvim so you have immediate functional editing
kitty --class="ryoku-neovim-editor" nvim &
TERMPID=$!

# Cleanup on exit
trap "kill $NVIM_PID $QS_PID $TERMPID 2>/dev/null" EXIT
wait

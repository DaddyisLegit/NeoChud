#!/usr/bin/env bash
SOCKET_PATH="/tmp/ryoku-neovim-ide.sock"
rm -f "$SOCKET_PATH"
mkdir -p "$(dirname "$SOCKET_PATH")"
nvim --headless --embed --listen "$SOCKET_PATH" -u /home/dhanvin/.config/ryoku/plugins/ryoku-neovim-ide/src/backend/init.nvim &
while true; do sleep 60; done

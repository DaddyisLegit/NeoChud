#!/usr/bin/env bash
# Launch backend and quickshell UI together as a single plugin app
cd /home/dhanvin/.config/ryoku/plugins/ryoku-neovim-ide/src
./backend/start.sh &
quickshell -p ./ui/main.qml

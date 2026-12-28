#!/bin/sh
# Usage: WINDOWER_DIR=/path/to/Windower4 tests/run.sh
# Set LIVE=1 to include a real request to api.ffxiah.com (needs LuaSocket and LuaSec for Lua 5.1).
set -e
cd "$(dirname "$0")/.."
: "${WINDOWER_DIR:?set WINDOWER_DIR to your Windower4 folder}"
SCRATCH=$(mktemp -d)
export SCRATCH
trap 'rm -rf "$SCRATCH"' EXIT
mkdir -p "$SCRATCH/addons"
cp -r "$WINDOWER_DIR/addons/libs" "$SCRATCH/addons/libs"
rm -f "$SCRATCH/addons/libs/socket.lua" "$SCRATCH/addons/libs/ssl.lua"
# Windower's Lua accepts 'text':method(), stock LuaJIT does not.
python3 tests/plain_lua.py "$SCRATCH"/addons/libs/*.lua
cp -r "$WINDOWER_DIR/res" "$SCRATCH/res"
cp -r bagcheck "$SCRATCH/addons/bagcheck"
rm -rf "$SCRATCH/addons/bagcheck/data"
luajit "${1:-tests/test_addon.lua}"

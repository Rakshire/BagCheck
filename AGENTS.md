# BagCheck (Windower 4 addon) - project notes for agents

Inventory helper: duplicate stacks, NPC deposits, storage slips, click-to-fetch AH prices.
Source of truth is `bagcheck/`; the game loads a copy from `Windower4/addons/bagcheck`.

## Commands

- Test: `WINDOWER_DIR=/path/to/Windower4 tests/run.sh` (offline; copies Windower's libs to a temp dir)
- `LIVE=1` adds one real request with a bad key. Needs LuaSocket and LuaSec for Lua 5.1
  (Fedora: `lua5.1-socket`, `lua5.1-sec`; can be unpacked and pointed to with LUA_PATH/LUA_CPATH).
- Deploy: `cp bagcheck/*.lua bagcheck/cacert.pem "$WINDOWER_DIR/addons/bagcheck/"` (keeps `data/`), then `//lua reload bagcheck` in game.
- Release zip (from committed files only, so `data/` cannot leak):
  `git archive --format=zip --prefix=bagcheck/ --add-file=README.md --add-file=LICENSE -o bagcheck-X.Y.Z.zip HEAD:bagcheck`.
  Tag `vX.Y.Z` to match `_addon.version`.

## Layout

- `scan.lua` pure analysis, `deposits.lua` NPC table, `ffxiah.lua` API client, `overlay.lua` window,
  `bagcheck.lua` commands and wiring.

## Facts

- Prices come from the official API, `api.ffxiah.com/v1`, with the user's own key in
  `data/ffxiah_key.txt` (never commit or print it). Never fetch without a click or command.
- One lookup is up to three requests: the summary, then the newest single and stack sale (`/sales?limit=1`).
- FFXIAH server ids differ from Windower's `res.servers` ids; pass the server NAME.
- Windower's bundled `ssl.https` blocks the game and skips certificate checks. `ffxiah.lua` uses
  non-blocking sockets in a coroutine and verifies chain and host name. Only DNS lookup can block.
- `cacert.pem` is the Mozilla root bundle; replace it if verification starts failing.
- `res.slips` has 0 placeholders; skip them.
- Windower's Lua accepts `'text':method()` and `function() ... end()`; the tests rewrite these in the libs.
  Do not use them in this addon.
- Deposits list only storage. NPCs that consume the item (Alexandrite, Kinetic Units) stay out.

> **AI disclosure:** this addon's code, tests and documentation were written
> largely by [Devin](https://devin.ai), Cognition's AI software-engineering
> agent, under human direction. The human maintainer set the requirements and
> tries it in game. The addon itself contains no AI features.

# BagCheck

A [Windower 4](https://www.windower.net) addon for Final Fantasy XI that helps you
tidy your inventory:

- **Duplicates:** items split across bags or slots, and how many slots combining them frees.
- **Deposits:** items an NPC will store for you (seals, crests, vouchers, crystals, Rem's Tales
  and more), with the NPC, location and limit.
- **Storage slips:** which items fit on which Porter Moogle slip, and whether you own the slip.
- **Auction prices:** last sale, median and stock on your server, fetched only when you ask.

Results go to the chat log, or to a window you can click, scroll and drag.
BagCheck only reads your inventory. It never moves, trades or sells anything.

## Install

1. Download `bagcheck-<version>.zip` from the [latest release](https://github.com/Rakshire/BagCheck/releases/latest)
   and extract it into `Windower4/addons/`, so you have `Windower4/addons/bagcheck/bagcheck.lua`.
2. In game, run `//lua load bagcheck`.

To load it every time, add `lua load bagcheck` to `Windower4/scripts/init.txt`.

## Auction prices

Prices come from the official [FFXIAH API](https://api.ffxiah.com), which needs your own key:

1. On ffxiah.com, open Account Settings, then Security, and create a key.
2. In game, run `//bc key <your key>`.

The key is saved as plain text in `bagcheck/data/ffxiah_key.txt` and is only sent to
`api.ffxiah.com`. Do not share your `data` folder. Prices are kept for 30 minutes.

Without a key, everything else still works, and right-clicking an item in the window opens its
FFXIAH page.

## Commands

| Command | What it does |
|---|---|
| `//bc` | Show or hide the window |
| `//bc dupes [all]` | List duplicates; `all` includes gear |
| `//bc deposit` | List items an NPC can store |
| `//bc slips [all]` | List items that fit on slips; `all` includes wardrobes |
| `//bc price <item>` | Auction price on your server |
| `//bc ah [text]` | Window with your sellable items, filtered by name |
| `//bc bag <bag>` | The same window for one bag, such as `sack` or `wardrobe2`; `all` for every bag |
| `//bc key <key>` | Save your FFXIAH API key |
| `//bc help` | List the commands in game |

In the window, left-click an item for its price and right-click it for its FFXIAH page. Drag the
window by its title. Font, size and row count are in `bagcheck/data/settings.xml`.

## Limits

- The deposit list covers NPCs that store items or keep a balance. It leaves out trades that use the
  item up, and the older NPCs that store event items and armor sets.
- Only the logged-in character is scanned.

## Tests

`WINDOWER_DIR=/path/to/Windower4 tests/run.sh` runs the addon outside the game against Windower's own
libraries. It needs LuaJIT, Python 3, LuaSocket and LuaSec.

## Credits and license

NPC storage details come from [BG Wiki](https://www.bg-wiki.com).

Copyright (c) 2026 Rakshire. Licensed under the GNU Affero General Public License, version 3 or later
(`AGPL-3.0-or-later`); see [LICENSE](LICENSE). `bagcheck/cacert.pem` is Mozilla's CA certificate list,
under the [MPL 2.0](https://www.mozilla.org/MPL/2.0/).

Not affiliated with Square Enix, Windower or FFXIAH. Final Fantasy XI is a trademark of Square Enix.

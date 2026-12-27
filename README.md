# mod-forever-journal

Fork of [wow-mod-forever-journal](https://github.com/EvilTactician/wow-mod-forever-journal) by EvilTactician, which continues [buildthehomelab's Journal](https://github.com/buildthehomelab/wow-mod-forever-journal): one in-game window with every dungeon, raid, quest, and collectible, and the player's progress. This fork adds tabs and can count progress across a whole account.

<!-- screenshot: The Journal open on its PvP tab (docs/mod-forever-journal.png) -->

- PvP tab with battlegrounds, arena teams, world PvP objectives, and optional vanilla honor ranks 1 to 14.
- Tabs for achievements, challenge runs, gear sets, toys, and professions.
- The Achievements (Y), PvP (H), and Dungeon Finder (I) keys open the matching Journal tab.
- Parts that need playerbots, mod-challenge-modes, or mod-individual-progression turn on only when those are built.

## Install

Clone into your AzerothCore source: `git clone https://github.com/Tofu-Worldview-AzerothCore/mod-tofu-forever-journal modules/mod-forever-journal`, re-run CMake, and rebuild. Copy `conf/mod_forever_journal.conf.dist` to `mod_forever_journal.conf`.

Requires the client addon `addon/Journal` in each player's `Interface/AddOns`.

License: MIT. Maintained for [Tofu Worldview](https://github.com/Tofu-Worldview-AzerothCore).

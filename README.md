# PlunderLog

A farming companion for World of Warcraft: Forever. It shows who drops an item and where, then tracks your kills, luck and loot while you farm it.

I wanted a Dark Whelpling. It drops about once in 885 kills, and nothing in the game tells you how far along you are. So I built something that does, and it now works for anything you farm.

![The Find item screen, with categories and a rarity filter](docs/shot-browse.jpg)

## What it does

- **Find an item.** Browse by category, search, or shift-click an item to see every monster that drops it, with level, zone and drop chance. Your own measured rate is shown next to it.
- **Track up to 8 items.** A small tracker shows your kills on a luck meter, from "just getting started" to "statistically remarkable", with kills per hour and time per drop.
- **See where it spawns.** Click a monster and its spawn points appear on the world map, grouped into numbered areas. Area 1 is the busiest.
- **Just farm.** Without an item in mind, it logs kills, loot value and gold per hour. Sessions are saved and you can open them again later.
- **Follow quest items.** If a quest needs the item you're tracking, you see your quest progress instead.
- **Play in a group.** Your group's kills count, and so do loot you win on rolls and your share of the coins.
- **Celebrate.** A rare drop gets a proper popup, with how long the hunt took.

Kills, sessions and tracked items are kept per character. Settings are shared.

![Dark Whelpling: which monsters drop it, and how often](docs/shot-item.jpg)

![A saved session with time, kills, loot and gold per hour](docs/shot-session.jpg)

## Install

1. On this page, click **Code > Download ZIP** and unzip it.
2. Rename the folder from `PlunderLog-main` to `PlunderLog`. The game won't find the addon otherwise.
3. Move it to `World of Warcraft\_forever_\Interface\AddOns\`, so that you have `AddOns\PlunderLog\PlunderLog.toc`.
4. Restart the game completely and tick **PlunderLog** in the AddOns list on the character screen.

[Auctionator](https://www.curseforge.com/wow/addons/auctionator) is optional. With it, loot is valued at auction prices instead of vendor prices.

## Commands

| Command | What it does |
| --- | --- |
| `/plog` | Open or close the main window |
| `/plog <item name or link>` | Look up an item |
| `/plog farm` | Start a general farming session |
| `/plog start`, `/plog stop` | Start or pause the session |
| `/plog reset` | Save the session and start a new one |
| `/plog end` | Save the session and stop |
| `/plog hunt` | Your hunt so far for the tracked item |
| `/plog hud` | Show or hide the tracker |
| `/plog minimap` | Show or hide the minimap button |
| `/plog clearmap` | Remove the spawn pins from the map |
| `/plog config` | Settings |
| `/plog tour` | The beginner tour |
| `/plog test` | Preview the loot popup |
| `/plog errors` | Errors PlunderLog caught, useful for bug reports |
| `/plog olddata` | Hand data from before 1.9.7 to this character |
| `/plog help` | List the commands in game |

## Updating the drop data

`Tools/update_data.py` rebuilds the WoW Forever drop rates from the newest shared counts. It needs Python 3:

```
pip install lupa scipy
python Tools/update_data.py --data Data
```

## Bugs and ideas

I made this for myself and use it in my own game, so there may be rough edges. If something breaks or you have an idea, open an issue and tell me what you were doing, plus any error text.

## Licence

The addon's code is under the [MIT licence](LICENSE). **The files in `Data/` are not.** They come from other people's work and keep their own terms: see [DATA-LICENSES.md](DATA-LICENSES.md).

The full version history is in [CHANGELOG.txt](CHANGELOG.txt).

# Where the data comes from

The MIT licence in this repository covers PlunderLog's code. It does not cover the data files listed here.

## Measured WoW Forever drop rates

`Data/ForeverRates.lua` and `Data/ForeverNew.lua` are built from the shared counts of the [Forever Drop Tables contributors](https://github.com/valcheffnet/DropTables), under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/). If you share these files or a changed version, credit them and keep the same licence.

Those counts include data from Blackthornes Farmer (MIT), Efficient Games (CC BY 4.0) and Everloot (CC BY-SA 4.0). The full notices, and what PlunderLog changed, are in [`Data/ForeverRates-LICENSE.txt`](Data/ForeverRates-LICENSE.txt).

## Base database

`Items.lua`, `Creatures.lua`, `LootDirect.lua`, `LootRef.lua`, `Zones.lua` and `Spawns.lua` hold Classic Era items, monsters, drop chances and spawn points. `ForeverDelta.lua` adds WoW Forever entries, generated from QuestieDB and Wowhead according to its own header.

These files are not PlunderLog's own work, and no licence is granted for them here.

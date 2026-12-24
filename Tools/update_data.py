#!/usr/bin/env python3
"""
PlunderLog data updater.

Rebuilds PlunderLog's WoW Forever data from the newest Forever Drop Tables
shared counts (CC BY-SA 4.0, https://github.com/valcheffnet/DropTables):

  Data/ForeverNew.lua    monsters and items that exist on WoW Forever but are
                         missing from the base database
  Data/ForeverRates.lua  drop rates measured on WoW Forever: fills unknown ("?")
                         rates, corrects base rates that the counts clearly
                         contradict, adds new drops and skinning results
  Data/DataInfo.lua      when the data was built and how much it rests on

Usage:
  python3 update_data.py --data <PlunderLog/Data folder> [--shared shared.json]
If --shared is omitted, data/shared.json is downloaded from the DropTables
GitHub repository. Needs: pip install lupa scipy
"""
import argparse, json, math, os, sys, time, urllib.request, datetime

SHARED_URL = "https://raw.githubusercontent.com/valcheffnet/DropTables/main/data/shared.json"
MIN_CORPSES = 20        # looted corpses needed before a measured rate is used
MIN_SKINNED = 20        # skinned corpses needed for a skinning rate
P_VALUE = 0.001         # base rate replaced only when the counts clearly contradict it
BASE_FILES = ["Items.lua", "Creatures.lua", "LootDirect.lua", "LootRef.lua", "Zones.lua", "ForeverDelta.lua"]


def load_base(data_dir):
    import lupa
    L = lupa.LuaRuntime(unpack_returned_tuples=True)
    for name in BASE_FILES:
        with open(os.path.join(data_dir, name), encoding="utf-8") as fh:
            src = fh.read()
        L.execute("local f = assert(load(...)); f('PlunderLog', {})", src)
    L.execute(r"""
        BaseChance = function(mob, item)
            local best
            local direct = PlunderLogData_LootByItem[item]
            if direct then
                for _, r in ipairs(direct) do
                    if r[1] == mob then best = r[2] end
                end
            end
            local pools = PlunderLogData_ItemPools[item]
            local links = PlunderLogData_CreaturePools[mob]
            if pools and links then
                local set = {}
                for _, p in ipairs(pools) do set[p] = true end
                for _, link in ipairs(links) do
                    if set[link[1]] then
                        for _, pi in ipairs(PlunderLogData_PoolItems[link[1]] or {}) do
                            if pi[1] == item then
                                local eff = link[2] * pi[2] / 100
                                if not best or math.abs(best) < eff then best = eff end
                            end
                        end
                    end
                end
            end
            return best
        end
        HasItem = function(id) return PlunderLogData_Items[id] ~= nil end
        HasMob = function(id) return PlunderLogData_Creatures[id] ~= nil end
    """)
    g = L.globals()
    return g.BaseChance, g.HasItem, g.HasMob


def load_shared(path):
    if path:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    req = urllib.request.Request(SHARED_URL, headers={"User-Agent": "PlunderLog-updater"})
    with urllib.request.urlopen(req, timeout=120) as resp:
        return json.loads(resp.read().decode("utf-8"))


def incompatible(drops, opened, lootable_share, base_pct):
    """True when the counts clearly contradict the base rate (exact binomial test)."""
    from scipy.stats import binomtest
    q = (base_pct / 100.0) / max(lootable_share, 1e-9)
    q = min(max(q, 1e-9), 1 - 1e-9)
    return binomtest(drops, opened, q).pvalue < P_VALUE


def lua_str(s):
    return '"' + str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


def fmt(x):
    s = ("%.3f" % x).rstrip("0").rstrip(".")
    return s if s else "0"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True, help="PlunderLog Data folder")
    ap.add_argument("--shared", help="local shared.json (default: download)")
    args = ap.parse_args()

    base_chance, has_item, has_mob = load_base(args.data)
    shared = load_shared(args.shared)
    mobs = shared["mobs"]

    add, override, skin, sample = {}, {}, {}, {}
    new_mobs, new_items = {}, set()
    stats = {"kills": 0, "mobs": 0, "filled": 0, "corrected": 0, "added": 0, "skin": 0}

    for nid_s, m in mobs.items():
        nid = int(nid_s)
        kills = lootable = opened = 0
        items = {}
        for b in (m.get("buckets") or {}).values():
            kills += b.get("kills", 0)
            lootable += b.get("lootable", 0)
            opened += b.get("opened", 0)
            for iid, it in (b.get("items") or {}).items():
                items[int(iid)] = items.get(int(iid), 0) + it.get("drops", 0)
        stats["kills"] += kills

        known_mob = has_mob(nid)
        if not known_mob and (opened >= MIN_CORPSES or (m.get("skins") or {}).get("skinned", 0) >= MIN_SKINNED):
            maps = m.get("maps") or {}
            zone = None
            if maps:
                map_id = max(maps, key=lambda k: maps[k])
                x = y = None
                cells = (m.get("spots") or {}).get(map_id)
                if cells:
                    c = int(max(cells, key=lambda k: cells[k]))
                    x, y = (c // 50 + 0.5) * 2, (c % 50 + 0.5) * 2
                zone = (int(map_id), x, y)
            new_mobs[nid] = (m.get("name") or ("NPC #%d" % nid), m.get("minLevel") or 0, m.get("maxLevel") or 0, zone)

        if opened >= MIN_CORPSES and kills > 0:
            stats["mobs"] += 1
            share = min(1.0, lootable / kills)
            for iid, drops in items.items():
                if drops <= 0:
                    continue
                rate = 100.0 * share * drops / opened
                if not has_item(iid):
                    new_items.add(iid)
                base = base_chance(nid, iid) if (known_mob or nid in new_mobs) else None
                key = "%d:%d" % (nid, iid)
                if base is None:
                    add.setdefault(iid, []).append((nid, rate, opened))
                    stats["added"] += 1
                elif base == 0:
                    override[key] = rate
                    stats["filled"] += 1
                elif base > 0 and incompatible(drops, opened, share, base):
                    override[key] = rate
                    stats["corrected"] += 1
                else:
                    continue
                sample[key] = opened

        sk = m.get("skins") or {}
        skinned = sk.get("skinned", 0)
        if skinned >= MIN_SKINNED:
            for iid_s, it in (sk.get("items") or {}).items():
                iid = int(iid_s)
                if it.get("drops", 0) <= 0:
                    continue
                if not has_item(iid):
                    new_items.add(iid)
                skin.setdefault(iid, []).append((nid, 100.0 * it["drops"] / skinned, skinned))
                stats["skin"] += 1

    built = int(shared.get("built") or time.time())
    built_txt = datetime.datetime.fromtimestamp(built, datetime.timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    header = ("-- Generated by PlunderLog Tools/update_data.py on %s\n"
              "-- Data: \"Forever Drop Tables contributors, https://github.com/valcheffnet/DropTables\",\n"
              "-- CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/). This file stays under that license;\n"
              "-- the notices of the data it includes are in ForeverRates-LICENSE.txt.\n"
              "-- Changes: rates per kill = lootable/kills x drops/opened, only for mobs with at least %d looted corpses;\n"
              "-- a base rate is replaced only when the counts contradict it (exact binomial test, p < %g).\n"
              % (datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d"), MIN_CORPSES, P_VALUE))

    # ForeverNew.lua
    out = [header, "-- Counts built %s.\n\n" % built_txt]
    out.append("local D = { Creatures = {}, Zones = {}, Items = {} }\n")
    for nid in sorted(new_mobs):
        name, lo, hi, zone = new_mobs[nid]
        out.append("D.Creatures[%d]={%s,%d,%d,0,0,0}\n" % (nid, lua_str(name), lo, hi))
        if zone:
            mid, x, y = zone
            out.append("D.Zones[%d]={{%d,%s,%s}}\n" % (nid, mid, fmt(x) if x is not None else "nil", fmt(y) if y is not None else "nil"))
    for iid in sorted(new_items):
        out.append("D.Items[%d]={\"\",1,true}\n" % iid)   # name and quality are filled in game
    out.append("for k,v in pairs(D.Creatures) do if PlunderLogData_Creatures[k]==nil then PlunderLogData_Creatures[k]=v end end\n")
    out.append("for k,v in pairs(D.Zones) do if PlunderLogData_Zones[k]==nil then PlunderLogData_Zones[k]=v end end\n")
    out.append("for k,v in pairs(D.Items) do if PlunderLogData_Items[k]==nil then PlunderLogData_Items[k]=v end end\n")
    # Where players killed each monster: per uiMapID, a 50 x 50 grid, cell c = column floor(c/50), row c%50.
    # Kept as {cell, kills, cell, kills, ...}; PlunderLog draws these on the world map.
    out.append("\n-- Kill spots: [npcId] = { [uiMapID] = { cell, kills, cell, kills, ... } }\n")
    out.append("PlunderLogData_Spots = {\n")
    n_spots = 0
    for nid_s in sorted(mobs, key=lambda k: int(k)):
        spots = mobs[nid_s].get("spots") or {}
        parts = []
        for map_id in sorted(spots, key=lambda k: int(k)):
            cells = spots[map_id]
            flat = []
            for c in sorted(cells, key=lambda k: -cells[k]):
                flat.append("%d,%d" % (int(c), int(round(cells[c])) or 1))
            if flat:
                parts.append("[%d]={%s}" % (int(map_id), ",".join(flat)))
        if parts:
            n_spots += 1
            out.append("[%d]={%s},\n" % (int(nid_s), ",".join(parts)))
    out.append("}\n")
    with open(os.path.join(args.data, "ForeverNew.lua"), "w", encoding="utf-8") as fh:
        fh.write("".join(out))

    # ForeverRates.lua
    out = [header, "-- Counts built %s: %d mobs with enough corpses, %d kills.\n\n" % (built_txt, stats["mobs"], stats["kills"])]
    out.append("local Rates = {}\nRates.Add = {\n")
    for iid in sorted(add):
        rows = ",".join("{%d,%s,%d}" % (n, fmt(r), o) for n, r, o in sorted(add[iid]))
        out.append("[%d]={%s},\n" % (iid, rows))
    out.append("}\nRates.Override = {\n")
    for key in sorted(override, key=lambda k: tuple(int(p) for p in k.split(":"))):
        out.append("[\"%s\"]=%s,\n" % (key, fmt(override[key])))
    out.append("}\nRates.Sample = {\n")
    for key in sorted(sample, key=lambda k: tuple(int(p) for p in k.split(":"))):
        out.append("[\"%s\"]=%d,\n" % (key, sample[key]))
    out.append("}\nRates.Skin = {\n")
    for iid in sorted(skin):
        rows = ",".join("{%d,%s,%d}" % (n, fmt(r), o) for n, r, o in sorted(skin[iid]))
        out.append("[%d]={%s},\n" % (iid, rows))
    out.append("}\n")
    out.append(
        "PlunderLogData_Overrides = PlunderLogData_Overrides or {}\n"
        "for key, chance in pairs(Rates.Override) do PlunderLogData_Overrides[key] = chance end\n"
        "PlunderLogData_Measured = Rates.Sample   -- [\"npc:item\"] = looted corpses behind a Forever-measured rate\n"
        "for item, rows in pairs(Rates.Add) do\n"
        "    local t = PlunderLogData_LootByItem[item]\n"
        "    if not t then t = {}; PlunderLogData_LootByItem[item] = t end\n"
        "    local seen = {}\n"
        "    for _, r in ipairs(t) do seen[r[1]] = true end\n"
        "    for _, r in ipairs(rows) do\n"
        "        if not seen[r[1]] then t[#t + 1] = { r[1], r[2], 1 } end\n"
        "    end\n"
        "end\n"
        "PlunderLogData_Skinning = Rates.Skin\n")
    with open(os.path.join(args.data, "ForeverRates.lua"), "w", encoding="utf-8") as fh:
        fh.write("".join(out))

    # License notices for the counts
    lic = ["Forever drop data (Data/ForeverRates.lua, Data/ForeverNew.lua)\n",
           "Data: \"%s\"\n" % shared.get("attribution", "Forever Drop Tables contributors, https://github.com/valcheffnet/DropTables"),
           "Licence: Creative Commons Attribution-ShareAlike 4.0 International (CC BY-SA 4.0)\n",
           "https://creativecommons.org/licenses/by-sa/4.0/\n\n",
           "Changes made by PlunderLog: per-kill drop chances computed from the counts for mobs with at least %d looted\n" % MIN_CORPSES,
           "corpses; base rates replaced only when statistically incompatible with the counts; skinning chances per skinned corpse.\n\n",
           "The shared counts include these imports:\n\n"]
    for imp in shared.get("imports") or []:
        lic.append("- %s (%s)%s\n" % (imp.get("name", "?"), imp.get("license", "?"), (" " + imp["url"]) if imp.get("url") else ""))
        if imp.get("copyright"):
            lic.append("  %s\n" % imp["copyright"])
        if imp.get("notice"):
            lic.append("\n" + imp["notice"].strip() + "\n\n")
    with open(os.path.join(args.data, "ForeverRates-LICENSE.txt"), "w", encoding="utf-8") as fh:
        fh.write("".join(lic))

    # DataInfo.lua
    with open(os.path.join(args.data, "DataInfo.lua"), "w", encoding="utf-8") as fh:
        fh.write("-- Generated by PlunderLog Tools/update_data.py\n")
        fh.write("PlunderLogData_Info = { built = %d, updated = %d, kills = %d, mobs = %d, newMobs = %d, newItems = %d, filled = %d, corrected = %d, added = %d, skinning = %d }\n"
                 % (built, int(time.time()), stats["kills"], stats["mobs"], len(new_mobs), len(new_items),
                    stats["filled"], stats["corrected"], stats["added"], stats["skin"]))

    print("counts built", built_txt)
    print("kills %d, mobs with enough corpses %d" % (stats["kills"], stats["mobs"]))
    print("new monsters %d, new items %d" % (len(new_mobs), len(new_items)))
    print("unknown rates filled %d, base rates corrected %d, new drops %d, skinning rates %d"
          % (stats["filled"], stats["corrected"], stats["added"], stats["skin"]))


if __name__ == "__main__":
    main()

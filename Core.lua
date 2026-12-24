-- PlunderLog - Core.lua
-- Data, kill counting, loot tracking, drop statistics and the farming session.
-- Drop data comes from PlunderLog's own database (Data folder, ns.DB).

local ADDON, ns = ...
PlunderLog = ns -- global handle, handy for /dump PlunderLog.db

local FT = ns.DB
ns.FT = FT
ns.version = "1.11.1"

local CHAT = "|cffe8b04cPlunderLog|r: "
function ns.Print(msg) print(CHAT .. msg) end

----------------------------------------------------------------
-- Small API wrappers (work whether or not C_Item exists)
----------------------------------------------------------------
function ns.GetItemInfo(item)
    if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(item) end
    return GetItemInfo(item)
end

function ns.GetItemCount(id)
    if not id then return 0 end
    if C_Item and C_Item.GetItemCount then return C_Item.GetItemCount(id) or 0 end
    return (GetItemCount and GetItemCount(id)) or 0
end

function ns.ItemIcon(id)
    local icon
    if C_Item and C_Item.GetItemIconByID then icon = C_Item.GetItemIconByID(id) end
    if not icon and GetItemIcon then icon = GetItemIcon(id) end
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

function ns.ItemName(id)
    local name = ns.GetItemInfo(id)
    if name then return name end
    if FT and FT.GetItemDisplayName then
        return FT.GetItemDisplayName(id, FT.Items[id])
    end
    return "Item #" .. id
end

function ns.ItemQuality(id)
    local _, _, q = ns.GetItemInfo(id)
    if q then return q end
    local d = FT.Items[id]
    return (d and d[2]) or 1
end

local QUALITY = { [0] = "ff9d9d9d", "ffffffff", "ff1eff00", "ff0070dd", "ffa335ee", "ffff8000", "ffe6cc80" }
function ns.QualityHex(q) return QUALITY[q or 1] or QUALITY[1] end

-- Quality from an item link's color (works before the item is cached)
local LINK_QUALITY = { ["9d9d9d"] = 0, ["ffffff"] = 1, ["1eff00"] = 2, ["0070dd"] = 3, ["a335ee"] = 4, ["ff8000"] = 5, ["e6cc80"] = 6 }
function ns.QualityFromLink(link)
    local hex = link and link:match("|c%x%x(%x%x%x%x%x%x)")
    return hex and LINK_QUALITY[hex:lower()] or nil
end

function ns.ColoredItemName(id)
    return "|c" .. ns.QualityHex(ns.ItemQuality(id)) .. ns.ItemName(id) .. "|r"
end

function ns.MobName(npc)
    local c = FT.Creatures[npc]
    if c then
        if FT and FT.GetCreatureDisplayName then return FT.GetCreatureDisplayName(npc, c[1]) end
        return c[1]
    end
    return (ns.db and ns.db.mobNames and ns.db.mobNames[npc]) or ("NPC #" .. tostring(npc))
end

function ns.FormatMoney(copper, short)
    copper = math.floor(copper or 0)
    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    local G, S, C = "|cffffd700g|r", "|cffc7c7cfs|r", "|cffeda55fc|r"
    if g > 0 then
        local gs = BreakUpLargeNumbers and BreakUpLargeNumbers(g) or tostring(g)
        if short then return gs .. G .. " " .. s .. S end
        return gs .. G .. " " .. s .. S .. " " .. c .. C
    elseif s > 0 then
        return s .. S .. " " .. c .. C
    end
    return c .. C
end

function ns.FormatTime(sec)
    sec = math.floor(sec or 0)
    local h = math.floor(sec / 3600)
    local m = math.floor((sec % 3600) / 60)
    local s = sec % 60
    if h > 0 then return string.format("%d:%02d:%02d", h, m, s) end
    return string.format("%d:%02d", m, s)
end

-- Drop rates: up to 3 decimals, without trailing zeros (2.5%, 0.012%, 53.061%, 100%)
function ns.FormatRate(rate, zeroText)
    if not rate then return "?" end
    if rate <= 0 then return zeroText or "?" end
    local s = string.format("%.3f", rate):gsub("0+$", ""):gsub("%.$", "")
    if s == "0" then s = "<0.001" end
    return s .. "%"
end

-- Put an item link into chat (shift-click on any PlunderLog item icon)
function ns.LinkItem(id, link)
    if not link then
        local _, l = ns.GetItemInfo(id)
        link = l or ("item:" .. id)
    end
    if ChatEdit_InsertLink and ChatEdit_InsertLink(link) then return true end
    if ChatFrame_OpenChat then ChatFrame_OpenChat(link); return true end
    return false
end

-- Handle a click on an item: shift = link in chat. Returns true when handled.
function ns.ItemClick(id, link)
    if id and IsModifiedClick and IsModifiedClick("CHATLINK") then
        ns.linkingFromPlunderLog = true
        ns.LinkItem(id, link)
        ns.linkingFromPlunderLog = false
        return true
    end
    return false
end

-- Per-hour figure, or nil when the session is too short to say
function ns.PerHour(amount, elapsed)
    if not elapsed or elapsed < 60 then return nil end
    return amount * 3600 / elapsed
end

----------------------------------------------------------------
-- Change notifications (UI listens to these)
----------------------------------------------------------------
local listeners = {}
function ns.OnChange(fn) listeners[#listeners + 1] = fn end
function ns.Fire(what)
    for _, fn in ipairs(listeners) do fn(what) end
end

----------------------------------------------------------------
-- Quest items: how many your quest log asks for, and how many you have
-- ("Crude Flint: 2/10"). Scanned when the quest log changes.
----------------------------------------------------------------
local questObjs, questDirty = {}, true
local function ScanQuests()
    wipe(questObjs)
    questDirty = false
    local n = 0
    if GetNumQuestLogEntries then n = select(1, GetNumQuestLogEntries()) or 0
    elseif C_QuestLog and C_QuestLog.GetNumQuestLogEntries then n = C_QuestLog.GetNumQuestLogEntries() or 0 end
    for i = 1, n do
        local title, isHeader, questID
        if GetQuestLogTitle then
            local t, _, _, h, _, _, _, qid = GetQuestLogTitle(i)
            title, isHeader, questID = t, h, qid
        elseif C_QuestLog and C_QuestLog.GetInfo then
            local info = C_QuestLog.GetInfo(i)
            if info then title, isHeader, questID = info.title, info.isHeader, info.questID end
        end
        if title and not isHeader then
            local objs = {}
            if questID and C_QuestLog and C_QuestLog.GetQuestObjectives then
                local ok, r = pcall(C_QuestLog.GetQuestObjectives, questID)
                if ok and type(r) == "table" then objs = r end
            end
            if #objs == 0 and GetNumQuestLeaderBoards and GetQuestLogLeaderBoard then
                for j = 1, (GetNumQuestLeaderBoards(i) or 0) do
                    local text, typ, fin = GetQuestLogLeaderBoard(j, i)
                    objs[#objs + 1] = { text = text, type = typ, finished = fin }
                end
            end
            for _, o in ipairs(objs) do
                if o.type == "item" and type(o.text) == "string" then
                    local have, need = o.numFulfilled, o.numRequired
                    if not need then
                        local a1, b1 = o.text:match("(%d+)%s*/%s*(%d+)")
                        have, need = tonumber(a1), tonumber(b1)
                    end
                    local name = o.text:gsub("%s*:?%s*%d+%s*/%s*%d+%s*:?%s*", ""):gsub("^%s+", ""):gsub("%s+$", "")
                    if need and need > 0 then
                        questObjs[#questObjs + 1] = { name = name, text = o.text, have = math.min(have or 0, need), need = need, quest = title }
                    end
                end
            end
        end
    end
end

-- The quest objective for an item, if a quest in your log asks for it:
-- { have, need, quest } (the one with the most still to collect), or nil.
function ns.QuestNeed(id)
    if questDirty then
        local ok, err = pcall(ScanQuests)
        if not ok then questDirty = false; if ns.LogError then ns.LogError(err, "quest log") end end
    end
    if not id or #questObjs == 0 then return nil end
    local name = ns.ItemName(id)
    if not name or name:find("^Item #") then return nil end
    local best
    for _, q in ipairs(questObjs) do
        if q.name == name or q.text:find(name, 1, true) then
            if not best or (q.need - q.have) > (best.need - best.have) then best = q end
        end
    end
    return best
end

local questPrev = {}   -- [id..quest] = how many you had at the last scan
local function QuestLogChanged()
    questDirty = true
    if not ns.db then return end
    for _, id in ipairs(ns.db.tracked) do
        local q = ns.QuestNeed(id)
        if q then
            local key = id .. ":" .. q.quest
            local before = questPrev[key]
            questPrev[key] = q.have
            -- Just completed (not already complete when you logged in): the big moment
            if before and before < q.need and q.have >= q.need and ns.OnQuestItemsDone then
                ns.OnQuestItemsDone(id, q)
            end
        end
    end
    ns.Fire("quest")
end
ns.QuestLogChanged = QuestLogChanged

----------------------------------------------------------------
-- Drop lookups (cached per item)
----------------------------------------------------------------
local dropCache = {}

-- Drops you've seen yourself that the database doesn't list ("seen by you")
local function AddDiscoveries(itemId, list)
    local db = ns.db
    if not db then return end
    local have = {}
    for _, r in ipairs(list) do if not r.skinning then have[r.creatureId] = true end end
    for npc, m in pairs(db.mobLoot) do
        local seen = m.i and m.i[itemId]
        if seen and seen > 0 and not have[npc] then
            local info = FT.Creatures[npc]
            list[#list + 1] = {
                creatureId = npc,
                name = info and info[1] or ns.MobName(npc),
                minLevel = info and info[2] or (db.mobLevels and db.mobLevels[npc]) or 0,
                maxLevel = info and info[3] or (db.mobLevels and db.mobLevels[npc]) or 0,
                rank = info and info[4] or 0,
                chance = seen / math.max(1, m.c or 1) * 100,
                discovered = true, seen = seen, corpses = m.c or 0,
            }
        end
    end
end

function ns.GetDrops(itemId)
    if not itemId then return {} end
    if dropCache[itemId] then return dropCache[itemId] end
    local list = {}
    local ok, res = pcall(FT.GetDropsForItem, itemId)
    if ok and type(res) == "table" then
        for _, r in ipairs(res) do list[#list + 1] = r end
    end
    AddDiscoveries(itemId, list)
    for _, r in ipairs(list) do
        local chance = r.chance or 0
        r.isQuest = chance < 0          -- negative = quest-only drop
        r.rate = math.abs(chance)       -- percent; 0 = unknown
        r.zones = FT.GetPrecomputedZones and FT.GetPrecomputedZones(r.creatureId) or nil
        r.zone = r.zones and r.zones[1] and FT.ZoneName(r.zones[1]) or nil
    end
    dropCache[itemId] = list
    return list
end

function ns.InvalidateDrops(itemId)
    if itemId then dropCache[itemId] = nil else wipe(dropCache) end
end

-- Is this monster listed for this item in the database (not counting your own discoveries)?
local function DatabaseHasDrop(itemId, npc)
    for _, r in ipairs(ns.GetDrops(itemId)) do
        if r.creatureId == npc and not r.discovered and not r.skinning then return true end
    end
    return false
end

-- An item the database doesn't know at all: remember it so it shows up in search and browse
local function DiscoverItem(id, link)
    if FT.Items[id] then return end
    local name = link and link:match("%[(.-)%]") or nil
    local _, _, q = ns.GetItemInfo(link or id)
    q = q or ns.QualityFromLink(link)
    ns.db.discoveredItems[id] = { name or "", q or 1 }
    FT.Items[id] = { name or "", q or 1 }
    if FT.ResetSearch then FT.ResetSearch() end
    if FT.AddToIndex then FT.AddToIndex(id) end
end
ns.DiscoverItem = DiscoverItem

function ns.ZoneLabel(row)
    if row.zone then return row.zone end
    if FT.GetTopCapturedZoneLabel then
        local ok, label = pcall(FT.GetTopCapturedZoneLabel, row.creatureId)
        if ok and label then return label end
    end
    return nil
end

----------------------------------------------------------------
-- Saved data
----------------------------------------------------------------
local DEFAULT_OPT = {
    sound = true,        -- play sounds when the tracked item is looted / goal reached
    alert = true,        -- popup window when the tracked item is looted
    chime = 2,           -- little chime for other loot of this quality or better (0 = off, 2 = green, 3 = blue)
    toast = true,        -- small popup for that loot too
    valueToast = -1,     -- popup for any loot worth at least this much copper (0 = off, -1 = by your level)
    chat = true,         -- chat message when the farmed item drops
    autoStart = true,    -- start a session when you pick an item to farm
    useAH = true,        -- value items at Auctionator prices when known
    combat = "show",     -- tracker in combat: "show", "fade" or "hide"
    lockHud = false,
    hudScale = 1,
    mainScale = 1,
}

-- What counts as "valuable" grows with your level (copper). Level 40: 20 silver.
local VALUE_BY_LEVEL = {
    { 9, 100 },      -- level 1-9:   1 silver
    { 19, 300 },     -- level 10-19: 3 silver
    { 29, 700 },     -- level 20-29: 7 silver
    { 39, 1200 },    -- level 30-39: 12 silver
    { 49, 2000 },    -- level 40-49: 20 silver
    { 54, 3500 },    -- level 50-54: 35 silver
    { 59, 5000 },    -- level 55-59: 50 silver
    { 999, 10000 },  -- level 60:    1 gold
}
local function LevelValue(level)
    level = tonumber(level) or (UnitLevel and UnitLevel("player")) or 1
    for _, row in ipairs(VALUE_BY_LEVEL) do if level <= row[1] then return row[2] end end
    return 10000
end
ns.LevelValue = LevelValue
-- The "valuable loot" amount in copper (0 = off)
function ns.ValueThreshold()
    local v = ns.opt and ns.opt.valueToast
    if v == nil or v < 0 then return LevelValue() end
    return v
end

local function NewSession()
    return {
        active = false, elapsed = 0,
        kills = {}, killsTotal = 0,          -- corpses looted
        items = {}, itemsTotal = 0,          -- items picked up
        money = 0,
        targets = {},                        -- [itemId] = { drops, dropEvents, kills, time } per tracked item
        trackSince = {},                     -- [itemId] = session time when tracking started (while tracked)
        uid = tostring(time and time() or 0) .. "-" .. math.random(100000, 999999),
    }
end

----------------------------------------------------------------
-- Per-character data (v1.9.7)
-- PlunderLogDB holds what is the same for all your characters: settings, window
-- positions and what PlunderLog has learnt about the game (monster names, loot seen).
-- Everything about your own farming (kills, tracked items, sessions, history,
-- bookmarks, goals) lives in PlunderLogDB.chars["Name-Realm"].
-- ns.db is a view over both, so the rest of the addon just uses ns.db.<field>.
----------------------------------------------------------------
local ACCOUNT_KEYS = {
    opt = true, hud = true, ui = true, minimap = true,
    seenIntro = true, tourDone = true, optFix1 = true, optFix2 = true, importedFT = true,
    mobLoot = true, mobNames = true, mobLevels = true, discoveredItems = true,
    chars = true, legacy = true, version = true,
}
-- fields that used to be shared and are now per character
local CHAR_KEYS = { "kills", "tracked", "target", "sinceDropBy", "sinceDrop", "bookmarks", "goals",
    "session", "recent", "history", "lastMob" }

local function CharKey()
    local name = UnitName and UnitName("player")
    local realm = GetRealmName and GetRealmName() or ""
    if not name or name == "" or name == UNKNOWNOBJECT or name == "Unknown" then return nil end
    return tostring(name) .. "-" .. tostring(realm)
end
ns.CharKey = CharKey

local function MakeView(account, char)
    return setmetatable({}, {
        __index = function(_, k)
            if ACCOUNT_KEYS[k] then return account[k] end
            return char[k]
        end,
        __newindex = function(_, k, v)
            if ACCOUNT_KEYS[k] then account[k] = v else char[k] = v end
        end,
    })
end

local function InitDB(charKey)
    PlunderLogDB = PlunderLogDB or {}
    local A = PlunderLogDB
    A.chars = A.chars or {}
    -- Upgrading from a version that shared everything between characters: park the
    -- old farming data until a character says it's theirs.
    if A.kills or A.session or A.tracked or A.history then
        local old = {}
        for _, k in ipairs(CHAR_KEYS) do old[k] = A[k]; A[k] = nil end
        if not A.legacy then A.legacy = old end
    end
    local CH = A.chars[charKey]
    if not CH then CH = {}; A.chars[charKey] = CH end
    CH.name = charKey
    local db = MakeView(A, CH)
    ns.charData, ns.accountData = CH, A
    db.kills = db.kills or {}          -- [npcId] = lifetime kills (corpses looted)
    db.hunts = db.hunts or {}          -- [itemId] = all-time hunt ledger (see ns.Hunt)
    db.tracked = db.tracked or {}      -- tracked item ids (several at once)
    db.sinceDropBy = db.sinceDropBy or {} -- [itemId] = { [npcId] = kills since that item last dropped }
    db.bookmarks = db.bookmarks or {}  -- bookmarked item ids, newest first
    db.mobLoot = db.mobLoot or {}      -- [npcId] = { c = corpses, i = { [itemId] = corpses it dropped from } }
    db.goals = db.goals or {}          -- [itemId] = how many you want in your bags
    db.mobNames = db.mobNames or {}
    db.session = db.session or NewSession()
    for k, v in pairs(NewSession()) do if db.session[k] == nil then db.session[k] = v end end

    -- v1.7: from one tracked item to several
    if db.target and #db.tracked == 0 then db.tracked[1] = db.target end
    if db.sinceDrop then
        if db.target and next(db.sinceDrop) then db.sinceDropBy[db.target] = db.sinceDrop end
        db.sinceDrop = nil
    end
    local s = db.session
    if s.targetDrops ~= nil then
        if db.target then
            local t = s.targets[db.target] or { drops = 0, dropEvents = 0, kills = 0, time = 0 }
            t.drops = t.drops + (s.targetDrops or 0)
            t.dropEvents = t.dropEvents + (s.targetDropEvents or 0)
            t.kills = t.kills + (s.targetKills or 0)
            s.targets[db.target] = t
            s.trackSince[db.target] = s.targetSince or 0
        end
        s.targetDrops, s.targetDropEvents, s.targetKills, s.targetSince = nil, nil, nil, nil
    end
    for _, id in ipairs(db.tracked) do
        db.sinceDropBy[id] = db.sinceDropBy[id] or {}
        if s.trackSince[id] == nil then s.trackSince[id] = s.elapsed or 0 end
    end
    db.hud = db.hud or { shown = true }
    db.ui = db.ui or { sort = "rate" }
    db.ui.rarity = db.ui.rarity or {}   -- [quality] = false when hidden in the browser
    db.recent = db.recent or {}         -- recently tracked items, newest first
    db.history = db.history or {}       -- saved sessions, newest first
    db.discoveredItems = db.discoveredItems or {} -- items looted in game that the database didn't know
    db.mobLevels = db.mobLevels or {}
    for id, d in pairs(db.discoveredItems) do
        if not FT.Items[id] then FT.Items[id] = { d[1], d[2] } end
    end
    -- Items from your own loot belong in the browser too
    FT.ExtraItems = function()
        local ids = {}
        for _, m in pairs(db.mobLoot) do for id in pairs(m.i or {}) do ids[#ids + 1] = id end end
        return ids
    end
    db.opt = db.opt or {}
    for k, v in pairs(DEFAULT_OPT) do if db.opt[k] == nil then db.opt[k] = v end end
    -- v1.0.1: combat fading is no longer on by default
    if not db.optFix1 then db.opt.combat = "show"; db.optFix1 = true end
    -- v1.10.3: valuable loot scales with your level (the old fixed default was 20s)
    if not db.optFix2 then
        if db.opt.valueToast == 2000 then db.opt.valueToast = -1 end
        db.optFix2 = true
    end
    ns.db, ns.opt = db, db.opt

    -- One-time import of kill counts recorded by an older farming addon, if present
    if not db.importedFT and FarmTrackerForeverDB and type(FarmTrackerForeverDB.kills) == "table" then
        local n = 0
        for npc, k in pairs(FarmTrackerForeverDB.kills) do
            if not db.kills[npc] then db.kills[npc] = k; n = n + 1 end
        end
        if n > 0 then ns.Print("imported kill counts for " .. n .. (n == 1 and " monster" or " monsters") .. " from your previous farming addon.") end
    end
    db.importedFT = true
end

----------------------------------------------------------------
-- Tracked items (several at once) and goals
-- db.tracked  = ordered list of tracked item ids
-- db.target   = the focused one (shown in the tracker)
----------------------------------------------------------------
ns.MAX_TRACKED = 8
ns.trackMobs = {}    -- [itemId] = { [npcId] = chance as 0..1 (0 = unknown) }
ns.mobToItems = {}   -- [npcId] = { itemId, ... } tracked items that monster can drop
ns.targetMobs = {}   -- monsters of the focused item
ns.goalReached = {}  -- [itemId] = true once its goal was announced
ns.pendingDrop = {}  -- [itemId] = info about a drop seen in the loot window, until it's picked up

local function RebuildTrackMaps()
    wipe(ns.trackMobs); wipe(ns.mobToItems)
    for _, id in ipairs(ns.db.tracked) do
        local m = {}
        for _, r in ipairs(ns.GetDrops(id)) do
            m[r.creatureId] = math.max(m[r.creatureId] or 0, (r.rate or 0) / 100)
        end
        ns.trackMobs[id] = m
        for npc in pairs(m) do
            local l = ns.mobToItems[npc]
            if not l then l = {}; ns.mobToItems[npc] = l end
            l[#l + 1] = id
        end
    end
    ns.targetMobs = (ns.db.target and ns.trackMobs[ns.db.target]) or {}
end
ns.RebuildTrackMaps = RebuildTrackMaps

function ns.IsTracked(id)
    if not id then return false end
    for _, t in ipairs(ns.db.tracked) do if t == id then return true end end
    return false
end

-- Per-item counters in a session: { drops, dropEvents, kills, time }
local function StatsFor(s, id)
    local t = s.targets[id]
    if not t then t = { drops = 0, dropEvents = 0, kills = 0, time = 0 }; s.targets[id] = t end
    return t
end
ns.StatsFor = StatsFor

local function TouchRecent(id)
    local recent = ns.db.recent
    for i = #recent, 1, -1 do if recent[i] == id then table.remove(recent, i) end end
    table.insert(recent, 1, id)
    while #recent > 12 do table.remove(recent) end
end

-- Start tracking an item (or just focus it if it's already tracked)
function ns.Track(id, silent)
    if not id then return end
    local db, s = ns.db, ns.db.session
    if not ns.IsTracked(id) then
        if #db.tracked >= ns.MAX_TRACKED then
            ns.Print("you can track up to " .. ns.MAX_TRACKED .. " items at once - stop tracking one first.")
            return
        end
        table.insert(db.tracked, id)
        db.sinceDropBy[id] = db.sinceDropBy[id] or {}
        s.trackSince[id] = ns.SessionElapsed()
        TouchRecent(id)
        if ns.Hunt then pcall(ns.Hunt, id) end   -- start (or pick up) the hunt ledger
        if not silent then
            ns.Print("now tracking " .. ns.ColoredItemName(id) ..
                (#db.tracked > 1 and (" (" .. #db.tracked .. " items tracked)") or "") .. ".")
        end
    end
    db.target = id
    db.hud.view = "item"
    RebuildTrackMaps()
    if ns.opt.autoStart and not s.active then ns.SessionStart(true) end
    ns.Fire("target")
end

-- Stop tracking an item (defaults to the focused one). Its kill count since
-- the last drop is kept, so tracking it again carries on where you left off.
function ns.Untrack(id)
    local db, s = ns.db, ns.db.session
    id = id or db.target
    if not id then return end
    for i = #db.tracked, 1, -1 do if db.tracked[i] == id then table.remove(db.tracked, i) end end
    if s.trackSince[id] then
        local t = StatsFor(s, id)
        t.time = t.time + math.max(0, ns.SessionElapsed() - s.trackSince[id])
        s.trackSince[id] = nil
        if t.time < 1 and t.kills == 0 and t.drops == 0 then s.targets[id] = nil end
    end
    if db.target == id then db.target = db.tracked[1] end
    ns.goalReached[id] = nil
    RebuildTrackMaps()
    ns.Fire("target")
end

function ns.SetFocus(id)
    if not ns.IsTracked(id) then return end
    ns.db.target = id
    ns.db.hud.view = "item"
    ns.targetMobs = ns.trackMobs[id] or {}
    ns.Fire("target")
end

-- Is the player farming with PlunderLog right now? (an item tracked, or a session running)
function ns.ActivelyFarming()
    return #ns.db.tracked > 0 or ns.db.session.active and true or false
end

-- A farming session without a particular item: every kill, item and coin counts.
-- The tracker switches to its session overview.
function ns.StartGeneralSession()
    local db = ns.db
    db.hud.view = "general"
    db.hud.shown = true
    local was = db.session.active
    if not was then ns.SessionStart(true) end
    ns.Print(was and "showing your farming session in the tracker." or
        "general farming session started - every kill, item and coin counts. Track an item any time to follow it too.")
    ns.Fire("hud")
end

-- Show the session overview or a tracked item in the tracker
function ns.SetTrackerView(view)
    ns.db.hud.view = view
    ns.Fire("hud")
end

function ns.ToggleTrack(id)
    if ns.IsTracked(id) then ns.Untrack(id) else ns.Track(id) end
end

-- Older single-item entry point: SetTarget(id) tracks it, SetTarget(nil) stops the focused one
function ns.SetTarget(id)
    if id then ns.Track(id) else ns.Untrack(ns.db.target) end
end

----------------------------------------------------------------
-- Bookmarks
----------------------------------------------------------------
function ns.IsBookmarked(id)
    for _, b in ipairs(ns.db.bookmarks) do if b == id then return true end end
    return false
end

function ns.ToggleBookmark(id)
    if not id then return end
    local list = ns.db.bookmarks
    for i = #list, 1, -1 do
        if list[i] == id then
            table.remove(list, i)
            ns.Fire("bookmarks")
            return false
        end
    end
    table.insert(list, 1, id)
    ns.Fire("bookmarks")
    return true
end

----------------------------------------------------------------
-- Per-item stats inside a session, and the session history
----------------------------------------------------------------
-- Live stats for one item in the running session
function ns.LiveItemStats(itemId)
    local s = ns.db.session
    local base = s.targets[itemId]
    local t = { drops = 0, dropEvents = 0, kills = 0, time = 0 }
    if base then for k, v in pairs(base) do t[k] = v end end
    if s.trackSince[itemId] then t.time = t.time + math.max(0, ns.SessionElapsed() - s.trackSince[itemId]) end
    return t
end

local function HasData(s)
    return s.killsTotal > 0 or s.itemsTotal > 0 or (s.money or 0) > 0
end

-- Save the current session into the history; returns the record (nil if empty)
function ns.ArchiveSession()
    local s = ns.db.session
    if not HasData(s) then return nil end
    local now = ns.SessionElapsed()
    for id, since in pairs(s.trackSince) do
        local t = StatsFor(s, id)
        t.time = t.time + math.max(0, now - since)
        s.trackSince[id] = now
    end
    local vendor, market, money = ns.SessionTotals()
    local loot = {}
    for id, it in pairs(s.items) do
        loot[#loot + 1] = { id = id, count = it.count, each = it.valueEach or 0 }
    end
    table.sort(loot, function(a, b) return a.each * a.count > b.each * b.count end)
    while #loot > 300 do table.remove(loot) end
    local mobs = {}
    for npc, n in pairs(s.kills) do mobs[#mobs + 1] = { npc = npc, count = n } end
    table.sort(mobs, function(a, b) return a.count > b.count end)
    while #mobs > 100 do table.remove(mobs) end
    local rec = {
        startedAt = s.startedAt or (time() - now),
        endedAt = time(),
        elapsed = now,
        kills = s.killsTotal,
        items = s.itemsTotal,
        money = money,
        vendor = vendor,
        market = market,
        targets = s.targets or {},
        loot = loot,
        mobs = mobs,
    }
    table.insert(ns.db.history, 1, rec)
    while #ns.db.history > 300 do table.remove(ns.db.history) end
    return rec
end

-- End the session for one tracked item while the rest of the session (general
-- farming, other tracked items) keeps running: its part is saved to History as a
-- session of its own, and the item is no longer tracked.
function ns.EndItemSession(id)
    local db, s = ns.db, ns.db.session
    id = id or db.target
    if not id then return nil end
    local now = ns.SessionElapsed()
    local t = s.targets and s.targets[id]
    if s.trackSince[id] then
        t = StatsFor(s, id)
        t.time = t.time + math.max(0, now - s.trackSince[id])
        s.trackSince[id] = nil
    end
    local rec
    if t and (t.kills > 0 or t.drops > 0 or t.time >= 60) then
        local each = 0
        local it = s.items[id]
        if it and it.valueEach then each = it.valueEach else
            local vendor, ah = ns.ItemPrices(nil, id); each = ah or vendor or 0
        end
        rec = {
            startedAt = time() - math.floor(t.time),
            endedAt = time(),
            elapsed = t.time,
            kills = t.kills,
            items = t.drops,
            money = 0,
            vendor = each * t.drops,
            market = each * t.drops,
            targets = { [id] = t },
            loot = t.drops > 0 and { { id = id, count = t.drops, each = each } } or {},
            mobs = {},
            itemOnly = id,
        }
        table.insert(db.history, 1, rec)
        while #db.history > 300 do table.remove(db.history) end
    end
    if s.targets then s.targets[id] = nil end
    ns.Untrack(id)
    ns.Print(string.format("stopped farming %s%s. Your session keeps running.", ns.ColoredItemName(id),
        rec and " - its part is saved to your History" or ""))
    ns.Fire("session")
    return rec
end

-- Every session (saved + the running one) in which an item was tracked
function ns.ItemSessions(itemId)
    local out = {}
    local live = ns.LiveItemStats(itemId)
    if live.kills > 0 or live.drops > 0 or live.time >= 60 then
        out[#out + 1] = { live = true, startedAt = ns.db.session.startedAt or time(), stats = live }
    end
    for _, rec in ipairs(ns.db.history) do
        local t = rec.targets and rec.targets[itemId]
        if t then out[#out + 1] = { rec = rec, startedAt = rec.startedAt, stats = t } end
    end
    return out
end

function ns.DeleteHistory(rec)
    for i, r in ipairs(ns.db.history) do
        if r == rec then table.remove(ns.db.history, i); break end
    end
    ns.Fire("history")
end

function ns.FormatDuration(sec)
    sec = math.floor(sec or 0)
    local h, m = math.floor(sec / 3600), math.floor((sec % 3600) / 60)
    if h > 0 then return string.format("%dh %02dm", h, m) end
    if m > 0 then return string.format("%dm", m) end
    return sec .. "s"
end

function ns.FormatDate(ts)
    if not ts then return "?" end
    return date("%d %b %H:%M", ts)
end

function ns.GetGoal(id) return id and ns.db.goals[id] or nil end

function ns.SetGoal(id, n)
    if not id then return end
    n = math.max(0, math.floor(tonumber(n) or 0))
    ns.db.goals[id] = n > 0 and n or nil
    ns.goalReached[id] = nil
    ns.Fire("goal")
end

local function CheckGoals()
    for _, id in ipairs(ns.db.tracked) do
        local goal = ns.GetGoal(id)
        if goal then
            local have = ns.GetItemCount(id)
            if have >= goal and not ns.goalReached[id] then
                ns.goalReached[id] = true
                ns.Print(string.format("goal reached: %d / %d %s!", have, goal, ns.ColoredItemName(id)))
                if ns.opt.sound and PlaySound then pcall(PlaySound, 888) end
            elseif have < goal then
                ns.goalReached[id] = nil
            end
        end
    end
end

-- Kills since the last drop of an item (default: the focused one), and the
-- chance you'd have seen at least one drop by now.
function ns.TargetOdds(id)
    id = id or ns.db.target
    local since = id and ns.db.sinceDropBy[id]
    if not since then return 0, nil end
    local mobs = ns.trackMobs[id] or {}
    local kills, pNone, known = 0, 1, false
    for npc, k in pairs(since) do
        kills = kills + k
        local p = mobs[npc]
        if p and p > 0 then
            known = true
            pNone = pNone * (1 - math.min(p, 1)) ^ k
        end
    end
    return kills, known and (1 - pNone) or nil
end

-- Odds over a set of kills: the chance of at least one drop, and how many drops
-- you'd expect on average. which = "session" (this session's kills) or "life"
-- (all-time kills) of the monsters that drop the item.
function ns.ItemOdds(id, which)
    id = id or ns.db.target
    if not id then return 0, nil, 0 end
    local mobs = ns.trackMobs[id]
    if not mobs then
        mobs = {}
        for _, r in ipairs(ns.GetDrops(id)) do mobs[r.creatureId] = math.max(mobs[r.creatureId] or 0, (r.rate or 0) / 100) end
    end
    local counts = which == "session" and ns.db.session.kills or ns.db.kills
    local kills, pNone, expected, known = 0, 1, 0, false
    for npc, p in pairs(mobs) do
        local k = counts[npc] or 0
        if k > 0 then
            kills = kills + k
            if p > 0 then
                known = true
                p = math.min(p, 1)
                pNone = pNone * (1 - p) ^ k
                expected = expected + p * k
            end
        end
    end
    return kills, known and (1 - pNone) or nil, expected
end

-- Set "kills since last drop" to an exact number. The kills are put on the
-- last farmable monster you looted (or the best known one) for the odds.
function ns.SetSinceDrop(n, id)
    id = id or ns.db.target
    if not id then return end
    n = math.max(0, math.floor(tonumber(n) or 0))
    local since = ns.db.sinceDropBy[id] or {}
    ns.db.sinceDropBy[id] = since
    wipe(since)
    if n > 0 then
        local mobs = ns.trackMobs[id] or {}
        local npc = ns.db.lastMob
        if not (npc and mobs[npc]) then
            local best = ns.BestTargetMob(id)
            npc = best and best.creatureId
        end
        if npc then since[npc] = n end
    end
    ns.Fire("kill")
end

-- Database drop rate (percent) for an item: the monster you looted last if
-- it drops it, otherwise the best one. Returns rate, npc.
function ns.TargetDbRate(id)
    id = id or ns.db.target
    local mobs = ns.trackMobs[id] or {}
    local npc = ns.db.lastMob
    local p = npc and mobs[npc]
    if p and p > 0 then return p * 100, npc end
    local best = ns.BestTargetMob(id)
    if best and best.rate > 0 then return best.rate, best.creatureId end
    return nil
end

function ns.BestTargetMob(id)
    id = id or ns.db.target
    local best
    for _, r in ipairs(ns.GetDrops(id)) do
        if not best or r.rate > best.rate then best = r end
    end
    return best
end

-- Your own measured drop rate: corpses that had the item / corpses looted
function ns.Observed(npc, itemId)
    local m = ns.db.mobLoot[npc]
    if not m then return 0, 0 end
    return (m.i[itemId] or 0), (m.c or 0)
end

----------------------------------------------------------------
-- Session
----------------------------------------------------------------
function ns.SessionElapsed()
    local s = ns.db.session
    local e = s.elapsed or 0
    if s.active and s.started then e = e + math.max(0, time() - s.started) end
    return e
end

function ns.SessionStarted()
    local s = ns.db.session
    return s.active or (s.elapsed or 0) > 0 or s.killsTotal > 0
end

function ns.SessionStart(silent)
    local s = ns.db.session
    if s.active then return end
    s.active, s.started = true, time()
    s.startedAt = s.startedAt or time()
    if not silent then ns.Print("session started.") end
    ns.Fire("session")
end

function ns.SessionPause(silent)
    local s = ns.db.session
    if not s.active then return end
    s.elapsed = ns.SessionElapsed()
    s.active, s.started = false, nil
    if not silent then ns.Print("session paused.") end
    ns.Fire("session")
end

function ns.SessionToggle()
    if ns.db.session.active then ns.SessionPause() else ns.SessionStart() end
end

-- Save the session to the history and start fresh.
-- startNew = true: the new session starts running (Save & reset)
-- startNew = false: the clock stays stopped until you press Start (Save & stop)
function ns.SessionReset(startNew)
    local rec = ns.ArchiveSession()
    ns.db.session = NewSession()
    for _, id in ipairs(ns.db.tracked) do ns.db.session.trackSince[id] = 0 end
    if startNew then ns.SessionStart(true) end
    local what = startNew and "a new session has started." or "the clock is stopped until you press Start."
    if rec then
        ns.Print("session saved to your history (" .. ns.FormatDuration(rec.elapsed) .. ", " .. rec.kills .. " kills) - " .. what)
    else
        ns.Print(startNew and "new session started." or "session cleared.")
    end
    ns.Fire("session")
end

-- Throw the current session away without saving it to the history.
-- Kills stay in your lifetime totals (they did happen); fix those with - and + if needed.
function ns.SessionDiscard()
    local s = ns.db.session
    local had = ns.SessionStarted() or (s.killsTotal or 0) > 0
    ns.db.session = NewSession()
    for _, id in ipairs(ns.db.tracked) do ns.db.session.trackSince[id] = 0 end
    ns.Print(had and "session deleted - it was not saved to your history." or "session cleared.")
    ns.Fire("session")
end

-- Vendor price and (if Auctionator is installed and enabled in settings) auction price, in copper
function ns.ItemPrices(link, id)
    local vendor = select(11, ns.GetItemInfo(link or id)) or 0
    local ah
    local api = ns.opt.useAH and Auctionator and Auctionator.API and Auctionator.API.v1
    if api then
        local ok, v
        if link and api.GetAuctionPriceByItemLink then
            ok, v = pcall(api.GetAuctionPriceByItemLink, ADDON, link)
            if ok and type(v) == "number" then ah = v end
        end
        if not ah and api.GetAuctionPriceByItemID then
            ok, v = pcall(api.GetAuctionPriceByItemID, ADDON, id)
            if ok and type(v) == "number" then ah = v end
        end
    end
    return vendor, ah
end

function ns.HasAuctionPrices()
    return ns.opt.useAH and Auctionator and Auctionator.API and Auctionator.API.v1 and true or false
end

-- Returns vendorTotal, marketTotal (AH price where known, else vendor), money looted
function ns.SessionTotals()
    local s = ns.db.session
    local vendorTotal, marketTotal = 0, 0
    for id, it in pairs(s.items) do
        local v, ah = ns.ItemPrices(it.link, id)
        it.vendorEach, it.ahEach = v, ah
        it.valueEach = ah or v
        vendorTotal = vendorTotal + v * it.count
        marketTotal = marketTotal + (ah or v) * it.count
    end
    return vendorTotal, marketTotal, s.money or 0
end

----------------------------------------------------------------
-- Hunt ledger: for every tracked item, everything you put into getting it -
-- time with the session clock running while it was tracked, kills of the
-- monsters that drop it, sessions, and the gold and loot you made meanwhile.
-- It's kept separately from History (deleting a session doesn't touch it).
-- "cur" is the hunt since the last time it dropped; the totals are all-time.
----------------------------------------------------------------
local function NewHuntPart() return { started = time(), time = 0, kills = 0, sessions = 0, gold = 0 } end

local function SeedHunt(id)
    -- First time we keep a ledger for this item: start from what History knows
    local h = { started = time(), time = 0, kills = 0, sessions = 0, gold = 0, drops = 0 }
    local first
    for _, e in ipairs(ns.ItemSessions(id)) do
        h.sessions = h.sessions + 1
        h.time = h.time + (e.stats.time or 0)
        if e.rec then
            h.gold = h.gold + (e.rec.market or 0) + (e.rec.money or 0)
            if e.rec.startedAt and (not first or e.rec.startedAt < first) then first = e.rec.startedAt end
        end
    end
    if first then h.started = first end
    h.kills = (ns.ItemOdds(id, "life"))
    for npc in pairs(ns.trackMobs[id] or {}) do
        local m = ns.db.mobLoot[npc]
        h.drops = h.drops + (m and m.i and m.i[id] or 0)
    end
    h.cur = NewHuntPart()
    if h.drops == 0 then
        -- never dropped yet: the current hunt is everything so far
        h.cur.started, h.cur.time, h.cur.kills, h.cur.sessions, h.cur.gold = h.started, h.time, h.kills, h.sessions, h.gold
    else
        h.cur.kills = (ns.TargetOdds(id))
    end
    return h
end

function ns.Hunt(id)
    local hs = ns.db.hunts
    local h = hs[id]
    if not h then h = SeedHunt(id); hs[id] = h end
    h.cur = h.cur or NewHuntPart()
    return h
end

-- Gold and loot value made while hunting (added to every tracked item's hunt)
local function HuntGold(copper)
    if not copper or copper <= 0 then return end
    for _, id in ipairs(ns.db.tracked) do
        local h = ns.Hunt(id)
        h.gold = h.gold + copper
        h.cur.gold = h.cur.gold + copper
    end
end
ns.HuntGold = HuntGold

-- The item dropped: close this hunt and start the next one. Returns the hunt that ended.
function ns.FinishHunt(id)
    local h = ns.Hunt(id)
    h.drops = (h.drops or 0) + 1
    local c = h.cur
    local done = {
        time = c.time, kills = c.kills, sessions = math.max(c.sessions, 1), gold = c.gold, started = c.started,
        drops = h.drops, allTime = h.time, allKills = h.kills, allSessions = h.sessions, allGold = h.gold, since = h.started,
    }
    h.last = done
    h.cur = NewHuntPart()
    h.cur.lastUid = nil
    return done
end

-- Time and sessions: counted every few seconds while the session clock runs
local huntTick, huntAcc, huntLast = CreateFrame("Frame"), 0, nil
huntTick:SetScript("OnUpdate", function(_, e)
    huntAcc = huntAcc + e
    if huntAcc < 5 then return end
    huntAcc = 0
    local now = GetTime()
    local dt = huntLast and math.min(now - huntLast, 15) or 0
    huntLast = now
    local db = ns.db
    if not db or not db.session.active or #db.tracked == 0 then return end
    local s = db.session
    s.uid = s.uid or (tostring(time()) .. "-" .. math.random(100000, 999999))
    for _, id in ipairs(db.tracked) do
        local h = ns.Hunt(id)
        h.time = h.time + dt
        h.cur.time = h.cur.time + dt
        if h.lastUid ~= s.uid then h.lastUid = s.uid; h.sessions = h.sessions + 1 end
        if h.cur.lastUid ~= s.uid then h.cur.lastUid = s.uid; h.cur.sessions = h.cur.sessions + 1 end
        h.lastAt = time()
    end
end)

----------------------------------------------------------------
-- Errors: caught, remembered and reported once (see /plog errors)
----------------------------------------------------------------
ns.errors = {}      -- { msg, where, count }
local errorsShown = 0
function ns.LogError(err, where)
    local msg = tostring(err or "?")
    for _, e in ipairs(ns.errors) do
        if e.msg == msg then e.count = e.count + 1; return end
    end
    if #ns.errors >= 10 then return end
    ns.errors[#ns.errors + 1] = { msg = msg, where = where, count = 1 }
    if errorsShown < 2 then
        errorsShown = errorsShown + 1
        ns.Print("|cffff8040something went wrong (" .. tostring(where) .. ").|r PlunderLog keeps running. " ..
            "Type /plog errors to see the details - a screenshot of that helps fix it.")
    end
end

-- Newer game clients can hide some values from addons during combat ("secret values").
-- Those can't be compared or used as keys, so PlunderLog skips them.
local issecret = rawget(_G, "issecretvalue")
local function Secret(v) return issecret and issecret(v) or false end
ns.Secret = Secret

----------------------------------------------------------------
-- Kills
----------------------------------------------------------------
local function NpcFromGUID(guid)
    if type(guid) ~= "string" then return nil end
    local unitType, _, _, _, _, npcId = strsplit("-", guid)
    if unitType == "Creature" or unitType == "Vehicle" then return tonumber(npcId) end
end
ns.NpcFromGUID = NpcFromGUID

local seenCorpses, seenCount = {}, 0     -- corpses whose loot window you opened
local killedGuids, killedCount = {}, 0   -- monsters already counted as a kill

-- Count one kill of this monster (once per GUID).
local recentNames = {}   -- [name] = { time, ... } kills counted lately, to match "X dies" chat lines

-- Kills survive a /reload or relog for 30 minutes, so a corpse isn't counted twice
local function RememberKill(guid)
    local db = ns.db
    db.recentKills = db.recentKills or {}
    local now = time and time() or 0
    db.recentKills[guid] = now
    killedCount = killedCount + 1
    if killedCount > 500 then
        killedCount = 0
        for g, t in pairs(db.recentKills) do if now - t > 1800 then db.recentKills[g] = nil else killedCount = killedCount + 1 end end
    end
end
function ns.LoadRecentKills()
    wipe(killedGuids); killedCount = 0
    local rk = ns.db and ns.db.recentKills
    if not rk then return end
    local now = time and time() or 0
    for g, t in pairs(rk) do
        if now - t > 1800 then rk[g] = nil else killedGuids[g] = true; killedCount = killedCount + 1 end
    end
end

local function CountKill(guid, unit, how)
    local npc = NpcFromGUID(guid)
    if not npc or killedGuids[guid] then return nil end
    killedGuids[guid] = true
    RememberKill(guid)

    local db = ns.db
    db.kills[npc] = (db.kills[npc] or 0) + 1
    db.lastMob = npc
    FT.RecordLocation(npc)
    if not unit and UnitExists("target") then
        local tg = UnitGUID("target")
        if tg and not Secret(tg) and tg == guid then unit = "target" end
    end
    if unit then
        local n = UnitName(unit)
        if n and not Secret(n) and n ~= "" then db.mobNames[npc] = n end
        local lv = UnitLevel and UnitLevel(unit)
        if lv and not Secret(lv) then db.mobLevels[npc] = lv end
    end
    local s = db.session
    if s.active then
        s.kills[npc] = (s.kills[npc] or 0) + 1
        s.killsTotal = s.killsTotal + 1
    end
    for _, id in ipairs(ns.mobToItems[npc] or {}) do
        local since = db.sinceDropBy[id]
        if not since then since = {}; db.sinceDropBy[id] = since end
        since[npc] = (since[npc] or 0) + 1
        if ns.IsTracked(id) then
            local h = ns.Hunt(id)
            h.kills = h.kills + 1
            h.cur.kills = h.cur.kills + 1
        end
        if s.active then local t = StatsFor(s, id); t.kills = t.kills + 1 end
    end
    local nm = db.mobNames[npc] or ns.MobName(npc)
    if nm then
        local l = recentNames[nm] or {}; recentNames[nm] = l
        l[#l + 1] = GetTime()
    end
    if ns.killDebug then ns.Print("kill: " .. tostring(nm) .. " (" .. (how or "loot") .. ")") end
    ns.Fire("kill")
    return npc
end
ns.CountKill = CountKill

-- A corpse's loot window opened for the first time. Counts the kill (if the
-- death wasn't seen already) and the corpse for "loot seen from this monster".
-- Returns the npc id when this corpse is new, nil otherwise.
local function RegisterCorpse(guid)
    local npc = NpcFromGUID(guid)
    if not npc or seenCorpses[guid] then return nil end
    if seenCount > 1000 then wipe(seenCorpses); seenCount = 0 end
    seenCorpses[guid], seenCount = true, seenCount + 1
    CountKill(guid)
    local db = ns.db
    local m = db.mobLoot[npc]
    if not m then m = { c = 0, i = {} }; db.mobLoot[npc] = m end
    m.c = m.c + 1
    return npc
end

----------------------------------------------------------------
-- Seeing monsters die (groups and dungeons)
-- WoW Forever doesn't let addons read the combat log, and in a group you often
-- don't open the corpse yourself (someone else loots it). So PlunderLog also
-- watches the monsters it can see - your target, focus, mouseover, nameplates,
-- your group's targets - and counts a kill when one that was fighting you or
-- your group dies. Corpses you loot are never counted twice.
----------------------------------------------------------------
local fighting = {}        -- [guid] = { t = last seen alive, name = name } attackable, not someone else's
local WATCH = { "target", "focus", "mouseover", "pettarget", "targettarget" }
for i = 1, 4 do WATCH[#WATCH + 1] = "party" .. i .. "target"; WATCH[#WATCH + 1] = "partypet" .. i .. "target" end
for i = 1, 40 do WATCH[#WATCH + 1] = "raid" .. i .. "target" end
for i = 1, 40 do WATCH[#WATCH + 1] = "nameplate" .. i end

function ns.InGroup()
    return (IsInRaid and IsInRaid()) or (IsInGroup and IsInGroup()) or (GetNumGroupMembers and (GetNumGroupMembers() or 0) > 0) or false
end
local function InDungeon()
    if not IsInInstance then return false end
    local inside, kind = IsInInstance()
    return inside and (kind == "party" or kind == "raid")
end

local function IsDeadUnit(unit)
    local d = UnitIsDead and UnitIsDead(unit)
    if Secret(d) then d = nil end
    if d then return true end
    local hp = UnitHealth and UnitHealth(unit)
    if hp == nil or Secret(hp) then return false end
    return hp <= 0
end

local function WatchUnitRaw(unit, how)
    if not UnitExists or not UnitExists(unit) then return end
    local guid = UnitGUID(unit)
    if not guid or Secret(guid) or type(guid) ~= "string" then return end
    if not NpcFromGUID(guid) or killedGuids[guid] then return end
    local pc = UnitPlayerControlled and UnitPlayerControlled(unit)
    if pc and not Secret(pc) then return end   -- pets, totems
    local dead = IsDeadUnit(unit)
    local theirs = UnitIsTapDenied and UnitIsTapDenied(unit)   -- tagged by someone outside your group
    if Secret(theirs) then theirs = false end
    if dead then
        if theirs then fighting[guid] = nil; return end
        -- Seen alive while fighting, or a fresh corpse in a dungeon with your group
        -- (there every corpse that isn't someone else's is your group's kill).
        if fighting[guid] or (ns.InGroup() and InDungeon() and UnitIsTapDenied) then
            fighting[guid] = nil
            CountKill(guid, unit, how or "seen dying")
        end
    elseif not theirs and UnitCanAttack and UnitCanAttack("player", unit) == true then
        local f = fighting[guid]
        if not f then f = {}; fighting[guid] = f end
        local nm = UnitName(unit)
        f.t, f.name = GetTime(), (not Secret(nm)) and nm or f.name
    end
end

-- If the game keeps refusing, stop watching rather than spam errors
local watchErrors = 0
local function WatchUnit(unit, how)
    if ns.watchOff then return end
    local ok, err = pcall(WatchUnitRaw, unit, how)
    if not ok then
        watchErrors = watchErrors + 1
        ns.LogError(err, "kill watcher")
        if watchErrors >= 25 then
            ns.watchOff = true
            ns.Print("group kill watching is switched off for now after repeated errors - kills from looting still count. /plog errors shows why.")
        end
    end
end
ns.WatchUnit = WatchUnit

local lastSweep = 0
local function Sweep()
    if not ns.db then return end
    local inGroup = ns.InGroup()
    for _, unit in ipairs(WATCH) do
        local pre = unit:sub(1, 4)
        if (pre ~= "part" and pre ~= "raid") or inGroup then WatchUnit(unit) end
    end
    -- forget monsters we haven't seen for a while
    local now = GetTime()
    if now - lastSweep > 30 then
        lastSweep = now
        for g, f in pairs(fighting) do if now - f.t > 300 then fighting[g] = nil end end
        for n, l in pairs(recentNames) do
            for i = #l, 1, -1 do if now - l[i] > 10 then table.remove(l, i) end end
            if #l == 0 then recentNames[n] = nil end
        end
    end
end
ns.SweepUnits = Sweep

-- Is this monster still on screen somewhere (alive)?
local function StillAlive(guid)
    for _, unit in ipairs(WATCH) do
        if UnitExists(unit) then
            local g = UnitGUID(unit)
            if g and not Secret(g) and g == guid then return not IsDeadUnit(unit) end
        end
    end
    return false
end

-- Backup for kills nobody had targeted or on a nameplate: the game says
-- "X dies, you gain N experience" (and on some clients "X dies."). Match the name
-- to a monster we saw fighting that is no longer alive, unless we just counted it.
local function OnDeathMessage(name)
    if not name or Secret(name) or name == "" then return end
    local function check()
        local now = GetTime()
        local l = recentNames[name]
        if l then
            for i = #l, 1, -1 do
                if now - l[i] < 4 then table.remove(l, i); return end   -- already counted
            end
        end
        local best, bestT
        for g, f in pairs(fighting) do
            if f.name == name and not killedGuids[g] and not StillAlive(g) and (not bestT or f.t > bestT) then
                best, bestT = g, f.t
            end
        end
        if best then
            fighting[best] = nil
            CountKill(best, nil, "death message")
            local l2 = recentNames[name]; if l2 then table.remove(l2) end   -- this message is used up
        end
    end
    if C_Timer then C_Timer.After(0.6, check) else check() end
end

local function ToPat(fmt)
    if type(fmt) ~= "string" then return nil end
    local p = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
    return "^" .. p .. "$"
end
local DEATH_PATS = {}
for _, g in ipairs({ "COMBATLOG_XPGAIN_FIRSTPERSON", "COMBATLOG_XPGAIN_EXHAUSTION1", "COMBATLOG_XPGAIN_EXHAUSTION2",
    "COMBATLOG_XPGAIN_EXHAUSTION4", "COMBATLOG_XPGAIN_EXHAUSTION5", "COMBATLOG_XPGAIN_FIRSTPERSON_GROUP",
    "COMBATLOG_XPGAIN_EXHAUSTION1_GROUP", "COMBATLOG_XPGAIN_EXHAUSTION2_GROUP", "COMBATLOG_XPGAIN_EXHAUSTION4_GROUP",
    "COMBATLOG_XPGAIN_EXHAUSTION5_GROUP", "COMBATLOG_XPGAIN_FIRSTPERSON_RAID", "UNITDIESOTHER", "SELFKILLOTHER" }) do
    local pat = ToPat(rawget(_G, g))
    if pat then DEATH_PATS[#DEATH_PATS + 1] = pat:gsub("%$$", "") end   -- allow extra text after
end
if #DEATH_PATS == 0 then DEATH_PATS = { "^(.+) dies, you gain", "^(.+) dies%.", "^You have slain (.+)!" } end
function ns.OnDeathChat(msg)
    if type(msg) ~= "string" or Secret(msg) then return end
    for _, pat in ipairs(DEATH_PATS) do
        local name = msg:match(pat)
        if name then OnDeathMessage(name); return end
    end
end

-- Look around often while fighting, and for a few seconds after
local sweeper = CreateFrame("Frame")
local acc, quietUntil = 0, 0
sweeper:SetScript("OnUpdate", function(_, e)
    acc = acc + e
    if acc < 0.2 then return end
    acc = 0
    if ns.watchOff then return end
    if ns.inCombat or (next(fighting) and (GetTime() < quietUntil or ns.InGroup())) then
        local ok, err = pcall(Sweep)
        if not ok then ns.LogError(err, "kill sweep") end
    end
end)
function ns.AfterCombatSweep() quietUntil = GetTime() + 5 end

-- Manual correction: changes lifetime, session and "since drop" counts
function ns.AdjustKills(npc, delta)
    if not npc or delta == 0 then return end
    local db = ns.db
    db.kills[npc] = math.max(0, (db.kills[npc] or 0) + delta)
    local s = db.session
    if ns.SessionStarted() then
        local before = s.kills[npc] or 0
        local after = math.max(0, before + delta)
        s.kills[npc] = after > 0 and after or nil
        s.killsTotal = math.max(0, s.killsTotal + (after - before))
        for _, id in ipairs(ns.mobToItems[npc] or {}) do
            local t = StatsFor(s, id)
            t.kills = math.max(0, t.kills + (after - before))
        end
    end
    for _, id in ipairs(ns.mobToItems[npc] or {}) do
        local since = db.sinceDropBy[id] or {}
        db.sinceDropBy[id] = since
        local v = math.max(0, (since[npc] or 0) + delta)
        since[npc] = v > 0 and v or nil
    end
    db.lastMob = npc
    ns.Fire("kill")
end

-- Set this session's kill count of a monster (lifetime count is left alone)
function ns.SetSessionKills(npc, n)
    if not npc then return end
    n = math.max(0, math.floor(tonumber(n) or 0))
    local s = ns.db.session
    local before = s.kills[npc] or 0
    local delta = n - before
    if delta == 0 then return end
    s.kills[npc] = n > 0 and n or nil
    s.killsTotal = math.max(0, s.killsTotal + delta)
    for _, id in ipairs(ns.mobToItems[npc] or {}) do
        local t = StatsFor(s, id)
        t.kills = math.max(0, t.kills + delta)
    end
    ns.Fire("kill")
end

-- Set the lifetime kill count of a monster to an exact number
function ns.SetKills(npc, n)
    if not npc then return end
    n = math.max(0, math.floor(tonumber(n) or 0))
    ns.db.kills[npc] = n > 0 and n or nil
    ns.Fire("kill")
end

function ns.GetKills(npc) return ns.db.kills[npc] or 0 end

-- Lifetime kills of every monster
function ns.TotalKills()
    local n = 0
    for _, k in pairs(ns.db.kills) do n = n + k end
    return n
end

-- Lifetime kills of the monsters that can drop the tracked item
function ns.TargetKillsLifetime(id)
    local n = 0
    for npc in pairs(ns.trackMobs[id or ns.db.target] or {}) do n = n + (ns.db.kills[npc] or 0) end
    return n
end

----------------------------------------------------------------
-- Loot
----------------------------------------------------------------
-- The farmed item showed up on a fresh corpse (loot window opened).
-- The celebration waits until you actually pick it up (OnItemLooted).
local function OnTargetDropped(id, link, npc)
    local db, s = ns.db, ns.db.session
    local kills = ns.TargetOdds(id)
    if s.active then local t = StatsFor(s, id); t.dropEvents = t.dropEvents + 1 end
    ns.pendingDrop[id] = { npc = npc, kills = kills, p = npc and (ns.trackMobs[id] or {})[npc] or nil }
    wipe(db.sinceDropBy[id] or {})
end

-- An item was picked up from a loot window
local function OnItemLooted(id, link, qty)
    local db, s = ns.db, ns.db.session
    if s.active then
        local it = s.items[id]
        if not it then it = { count = 0, link = link }; s.items[id] = it end
        it.count = it.count + qty
        s.itemsTotal = s.itemsTotal + qty
        if ns.IsTracked(id) then local t = StatsFor(s, id); t.drops = t.drops + qty end
        if #db.tracked > 0 then
            local vendor, ah = ns.ItemPrices(link, id)
            HuntGold((ah or vendor or 0) * qty)
        end
    end
    if ns.IsTracked(id) then
        local info = ns.pendingDrop[id]
        ns.pendingDrop[id] = nil
        if not info then
            -- Picked up without a fresh drop being seen (e.g. a chest): still celebrate
            local kills = ns.TargetOdds(id)
            info = { kills = kills }
            wipe(db.sinceDropBy[id] or {})
        end
        info.id, info.link, info.qty = id, link, qty
        info.hunt = ns.FinishHunt(id)
        if ns.OnTargetLooted then ns.OnTargetLooted(info) end
    elseif ns.NiceLoot and ns.ActivelyFarming() then
        -- Not the tracked item, but a nice one: chime and a small popup for green / blue / epic loot.
        -- Only while you're farming with PlunderLog (an item tracked or a session running);
        -- for everyday play there's the standalone Nice Loot! addon.
        local q = select(3, ns.GetItemInfo(link or id)) or ns.QualityFromLink(link) or ns.ItemQuality(id)
        ns.NiceLoot(q, id, link, qty)
    end
    ns.Fire("loot")
end

local snapshot          -- [slot] = { id, link, qty } for the open loot window
local lootClosedAt = 0
local lastMoney
local moneyShareAt, pendingMoney, pendingMoneyAt = 0, nil, 0
local windowLoot = {}   -- recent pickups from a loot window: { id, qty, t }

local function AddLootMoney(delta)
    if not ns.db.session.active then return end
    ns.db.session.money = (ns.db.session.money or 0) + delta
    HuntGold(delta)
    ns.Fire("money")
end

-- "You receive loot: [item]x2." - turn the game's own (localized) chat strings into patterns
local function ToPattern(fmt)
    if type(fmt) ~= "string" then return nil end
    local p = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
    return "^" .. p .. "$"
end
local LOOT_MULTI = ToPattern(LOOT_ITEM_SELF_MULTIPLE or "You receive loot: %sx%d.")
local LOOT_ONE = ToPattern(LOOT_ITEM_SELF or "You receive loot: %s.")

-- Items that reach your bags through the loot chat but not through your own loot
-- window: rolls you won (Need / Greed), master loot, round-robin in groups.
-- Pickups from your own loot window are already counted, so those are skipped.
local function OnLootMessage(msg)
    if type(msg) ~= "string" or Secret(msg) or not ns.db then return end
    local link, qty = msg:match(LOOT_MULTI)
    if not link then link = msg:match(LOOT_ONE) end
    if not link then return end
    local id = tonumber(link:match("item:(%d+)"))
    if not id then return end
    qty = tonumber(qty) or 1
    local function check()
        local now = GetTime()
        for i = #windowLoot, 1, -1 do
            local w = windowLoot[i]
            if now - w.t > 5 then table.remove(windowLoot, i)
            elseif w.id == id then table.remove(windowLoot, i); return end   -- already counted
        end
        if snapshot and not ns.InGroup() then
            -- the loot window is still open: maybe the slot-cleared event comes later
            for _, e in pairs(snapshot) do if e.id == id and not e.done then e.done = true; break end end
        end
        OnItemLooted(id, link, qty)
    end
    if C_Timer then C_Timer.After(1, check) else check() end
end

local function TakeSnapshot()
    if snapshot or not GetNumLootItems then return end
    local n = GetNumLootItems()
    if not n or n == 0 then return end
    snapshot = {}
    local fresh = {}   -- [guid] = npc, corpses opened for the first time
    local slotSources = {}
    for slot = 1, n do
        local sources = {}
        if GetLootSourceInfo then
            local src = { GetLootSourceInfo(slot) } -- guid1, qty1, guid2, qty2...
            for k = 1, #src, 2 do
                local guid = src[k]
                if type(guid) == "string" then
                    sources[#sources + 1] = guid
                    local npc = RegisterCorpse(guid)
                    if npc then fresh[guid] = npc end
                end
            end
        end
        slotSources[slot] = sources
    end
    local db = ns.db
    local counted = {} -- one drop per item per corpse
    for slot = 1, n do
        local entry = {}
        if LootSlotHasItem(slot) then
            entry.link = GetLootSlotLink(slot)
            local _, _, qty = GetLootSlotInfo(slot)
            entry.qty = (qty and qty > 0) and qty or 1
            entry.id = entry.link and tonumber(entry.link:match("item:(%d+)"))
            if entry.id then
                for _, guid in ipairs(slotSources[slot]) do
                    local npc = fresh[guid]
                    local key = guid .. ":" .. entry.id
                    if npc and not counted[key] then
                        counted[key] = true
                        local m = db.mobLoot[npc]
                        m.i[entry.id] = (m.i[entry.id] or 0) + 1
                        if not FT.Items[entry.id] then DiscoverItem(entry.id, entry.link) end
                        if m.i[entry.id] == 1 then
                            -- First time this monster dropped this item for you: new to the database?
                            ns.InvalidateDrops(entry.id)
                            local q = select(3, ns.GetItemInfo(entry.link or entry.id)) or ns.QualityFromLink(entry.link) or ns.ItemQuality(entry.id)
                            if q >= 2 and ns.opt.discoveries ~= false and not DatabaseHasDrop(entry.id, npc) then
                                ns.Print(string.format("new discovery: %s drops %s - not in the database, added as \"seen by you\".",
                                    ns.MobName(npc), entry.link or ns.ColoredItemName(entry.id)))
                            end
                        end
                        ns.InvalidateDrops(entry.id)
                        if ns.IsTracked(entry.id) then
                            if m.i[entry.id] == 1 then RebuildTrackMaps() end -- a discovered monster now counts too
                            OnTargetDropped(entry.id, entry.link, npc)
                        end
                    end
                end
            end
        end
        snapshot[slot] = entry
    end
end

----------------------------------------------------------------
-- Auctionator: re-value loot whenever Auctionator saves new prices.
-- Every price Auctionator stores goes through Database:SetPrice, so we hook
-- it and refresh once the burst of writes (a scan) has finished.
----------------------------------------------------------------
local ahHooked, ahLastWrite, ahWrites, ahPending = false, 0, 0, false

local function AfterPriceBurst()
    if GetTime() - ahLastWrite < 1.5 then
        C_Timer.After(1, AfterPriceBurst)
        return
    end
    ahPending = false
    local writes = ahWrites
    ahWrites = 0
    ns.pricesUpdatedAt = time()
    ns.Fire("prices")
    if ns.HasAuctionPrices() and writes >= 50 and next(ns.db.session.items) then
        local _, market = ns.SessionTotals()
        ns.Print("Auctionator scan saved - session loot re-valued at " .. ns.FormatMoney(market, true) .. ".")
    end
end

local function OnAuctionatorPrice()
    ahLastWrite = GetTime()
    ahWrites = ahWrites + 1
    if not ahPending then
        ahPending = true
        C_Timer.After(1, AfterPriceBurst)
    end
end

function ns.HookAuctionator()
    if ahHooked then return true end
    local db = Auctionator and Auctionator.Database
    if type(db) == "table" and type(db.SetPrice) == "function" then
        hooksecurefunc(db, "SetPrice", OnAuctionatorPrice)
        ahHooked = true
    end
    return ahHooked
end

-- Days since Auctionator last saw a price for this item (nil if unknown)
function ns.AuctionAge(link, id)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not api then return nil end
    local ok, v
    if link and api.GetAuctionAgeByItemLink then ok, v = pcall(api.GetAuctionAgeByItemLink, ADDON, link) end
    if (not ok or v == nil) and api.GetAuctionAgeByItemID then ok, v = pcall(api.GetAuctionAgeByItemID, ADDON, id) end
    if ok and type(v) == "number" then return v end
    return nil
end

----------------------------------------------------------------
-- Events
----------------------------------------------------------------
local ev = CreateFrame("Frame")

local function SafeRegister(event)
    pcall(ev.RegisterEvent, ev, event)
end

ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:RegisterEvent("LOOT_OPENED")
ev:RegisterEvent("LOOT_SLOT_CLEARED")
ev:RegisterEvent("LOOT_CLOSED")
ev:RegisterEvent("PLAYER_MONEY")
SafeRegister("LOOT_READY")          -- fires earlier; helps with fast-loot addons
SafeRegister("BAG_UPDATE_DELAYED")
SafeRegister("QUEST_LOG_UPDATE")      -- quest items: how many you still need
SafeRegister("GET_ITEM_INFO_RECEIVED")
SafeRegister("PLAYER_REGEN_DISABLED")
SafeRegister("PLAYER_REGEN_ENABLED")
SafeRegister("AUCTION_HOUSE_SHOW")
SafeRegister("CHAT_MSG_LOOT")          -- loot won in groups (rolls, master loot)
SafeRegister("CHAT_MSG_MONEY")         -- your share of coins someone else looted
SafeRegister("UNIT_HEALTH")            -- seeing monsters die (no combat log on Forever)
SafeRegister("NAME_PLATE_UNIT_REMOVED")
SafeRegister("UNIT_TARGET")
SafeRegister("PLAYER_TARGET_CHANGED")
SafeRegister("UPDATE_MOUSEOVER_UNIT")
SafeRegister("NAME_PLATE_UNIT_ADDED")
SafeRegister("CHAT_MSG_COMBAT_XP_GAIN")      -- "X dies, you gain N experience"
SafeRegister("CHAT_MSG_COMBAT_HOSTILE_DEATH") -- "X dies." (if this client still sends it)

local infoPending = false

local function OnEvent(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then
            if not FT or not next(FT.Creatures) then
                ns.Print("|cffff4040the drop database (Data folder) is missing - please reinstall PlunderLog.|r")
                return
            end
            -- Your character's name is usually known here; if not, wait for PLAYER_LOGIN
            local key = CharKey()
            if key then
                InitDB(key)
                ns.LoadRecentKills()
                RebuildTrackMaps()
                if ns.OnInit then ns.OnInit() end
            else
                ns.waitForName = true
            end
        end

    elseif event == "PLAYER_LOGIN" and ns.waitForName and not ns.db then
        ns.waitForName = nil
        InitDB(CharKey() or "Unknown")
        ns.LoadRecentKills()
        RebuildTrackMaps()
        if ns.OnInit then ns.OnInit() end
        self:GetScript("OnEvent")(self, event, arg1)

    elseif not ns.db then
        return

    elseif event == "AUCTION_HOUSE_SHOW" then
        ns.HookAuctionator()

    elseif event == "PLAYER_LOGIN" then
        lastMoney = GetMoney()
        -- Auctionator builds its price database at login; hook it once it exists
        if Auctionator and C_Timer then
            C_Timer.After(2, ns.HookAuctionator)
            C_Timer.After(15, ns.HookAuctionator)
        end
        -- A session that was running when you logged out picks up again on the same
        -- character. A paused session stays paused (and saved) until you resume it.
        local s = ns.db.session
        local me = CharKey()
        local resume = s.resumeOnLogin == true or (s.resumeOnLogin and s.resumeOnLogin == me)
        s.resumeOnLogin = nil
        if resume then
            ns.SessionStart(true)
            if C_Timer then C_Timer.After(6, function()
                ns.Print("your farming session carries on (" .. ns.FormatDuration(ns.SessionElapsed()) .. ", " .. s.killsTotal .. " kills).")
            end) end
        elseif not s.active and ns.SessionStarted() and (s.killsTotal > 0 or (s.elapsed or 0) >= 60) then
            if C_Timer then C_Timer.After(6, function()
                if ns.db.session == s and not s.active then
                    ns.Print("your paused session is saved (" .. ns.FormatDuration(ns.SessionElapsed()) .. ", " ..
                        s.killsTotal .. " kills) - type /plog start or press Resume to carry on.")
                end
            end) end
        end
        -- Build the item browser in the background shortly after login
        if C_Timer then C_Timer.After(4, function()
            FT.FillUnnamed()
            ns.DB.BuildBrowseIndex(function() ns.Fire("index") end)
        end) end
        -- Old shared data from before 1.9.7 waiting for its owner?
        if ns.accountData.legacy and not ns.charData.legacyAnswered and C_Timer then
            C_Timer.After(ns.db.seenIntro and 4 or 12, function() if ns.OfferLegacyData then ns.OfferLegacyData() end end)
        end
        if not ns.db.seenIntro then
            ns.db.seenIntro = true
            -- First time: a welcome window offering the beginner tour
            if C_Timer then C_Timer.After(5, function() if ns.ShowWelcome then ns.ShowWelcome() end end)
            elseif ns.ShowWelcome then ns.ShowWelcome() end
        end
        ns.Fire("login")

    elseif event == "PLAYER_LOGOUT" then
        -- Don't count time spent logged out
        local s = ns.db.session
        if s.active then ns.SessionPause(true); s.resumeOnLogin = CharKey() end

    elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
        TakeSnapshot()

    elseif event == "LOOT_SLOT_CLEARED" then
        local e = snapshot and snapshot[arg1]
        if e and e.id and not e.done then
            -- In a group, an item leaving the loot window may have gone to someone else
            -- (rolls, round robin); there only the loot chat ("You receive loot") counts.
            if not ns.InGroup() then
                e.done = true
                windowLoot[#windowLoot + 1] = { id = e.id, qty = e.qty, t = GetTime() }
                OnItemLooted(e.id, e.link, e.qty)
            end
        end

    elseif event == "LOOT_CLOSED" then
        snapshot = nil
        lootClosedAt = GetTime()

    elseif event == "PLAYER_MONEY" then
        local now = GetMoney()
        local delta = now - (lastMoney or now)
        lastMoney = now
        -- Only money gained while looting counts (not vendor sales or quest rewards).
        -- In a group your share of coins someone else looted arrives without a loot
        -- window, announced by "Your share of the loot is ..." (CHAT_MSG_MONEY).
        if delta > 0 then
            if snapshot or GetTime() - lootClosedAt < 2 or GetTime() - moneyShareAt < 2 then
                moneyShareAt = 0
                AddLootMoney(delta)
            else
                pendingMoney, pendingMoneyAt = delta, GetTime()
            end
        end

    elseif event == "CHAT_MSG_MONEY" then
        if pendingMoney and GetTime() - pendingMoneyAt < 2 then
            AddLootMoney(pendingMoney)
            pendingMoney = nil
        elseif not snapshot and GetTime() - lootClosedAt >= 2 then
            moneyShareAt = GetTime()
        end

    elseif event == "CHAT_MSG_LOOT" then
        OnLootMessage(arg1)

    elseif event == "CHAT_MSG_COMBAT_XP_GAIN" or event == "CHAT_MSG_COMBAT_HOSTILE_DEATH" then
        ns.OnDeathChat(arg1)

    elseif event == "UNIT_HEALTH" or event == "NAME_PLATE_UNIT_REMOVED" or event == "NAME_PLATE_UNIT_ADDED" or event == "UNIT_TARGET"
        or event == "PLAYER_TARGET_CHANGED" or event == "UPDATE_MOUSEOVER_UNIT" then
        if event == "UNIT_TARGET" then
            if arg1 then WatchUnit(arg1 .. "target") end
        elseif event == "PLAYER_TARGET_CHANGED" then WatchUnit("target")
        elseif event == "UPDATE_MOUSEOVER_UNIT" then WatchUnit("mouseover")
        else WatchUnit(arg1) end

    elseif event == "QUEST_LOG_UPDATE" then
        QuestLogChanged()

    elseif event == "BAG_UPDATE_DELAYED" then
        CheckGoals()
        ns.Fire("bags")

    elseif event == "PLAYER_REGEN_DISABLED" then
        ns.inCombat = true
        Sweep()
        ns.Fire("combat")

    elseif event == "PLAYER_REGEN_ENABLED" then
        ns.inCombat = false
        Sweep()
        ns.AfterCombatSweep()
        ns.Fire("combat")

    elseif event == "GET_ITEM_INFO_RECEIVED" then
        -- Item names arrive from the server in bursts; refresh once shortly after
        if not infoPending and C_Timer then
            infoPending = true
            C_Timer.After(0.3, function()
                infoPending = false
                if FT.FillUnnamed then FT.FillUnnamed() end
                ns.Fire("iteminfo")
            end)
        end
    end
end

-- Any error inside PlunderLog's event handling is caught here: it's written down
-- (/plog errors) and shown once, instead of flooding the game with error popups.
ev:SetScript("OnEvent", function(self, event, ...)
    local ok, err = pcall(OnEvent, self, event, ...)
    if not ok then ns.LogError(err, event) end
end)

----------------------------------------------------------------
-- Slash commands
----------------------------------------------------------------
SLASH_PLUNDERLOG1 = "/plog"
SLASH_PLUNDERLOG2 = "/plunderlog"
SlashCmdList.PLUNDERLOG = function(msg)
    if not ns.db then return end
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd = msg:lower()
    if cmd == "" then
        ns.ToggleMain()
    elseif cmd == "start" then
        if ns.db.session.active then ns.Print("session is already running.") else ns.SessionStart() end
    elseif cmd == "stop" or cmd == "pause" then
        if ns.db.session.active then ns.SessionPause() else ns.Print("no session is running.") end
    elseif cmd == "reset" then
        ns.SessionReset(true)
    elseif cmd == "end" or cmd == "save" then
        ns.SessionReset(false)
    elseif cmd == "config" or cmd == "settings" or cmd == "options" then
        ns.ShowMain("settings")
    elseif cmd == "session" then
        ns.ShowMain("session")
    elseif cmd == "about" then
        ns.ShowMain("about")
    elseif cmd == "minimap" then
        ns.db.minimap.hide = not ns.db.minimap.hide
        ns.Fire("minimap")
        elseif cmd == "hud" or cmd == "tracker" then
        ns.db.hud.shown = not ns.db.hud.shown
        ns.Fire("hud")
    elseif cmd == "hunt" then
        local id = ns.db.target
        if not id then ns.Print("track an item first."); return end
        local h = ns.Hunt(id)
        local c = h.cur
        local N = function(n) return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n) end
        ns.Print(string.format("hunt for %s since %s: %s farmed, %s kills, %d %s, %s made meanwhile.",
            ns.ColoredItemName(id), date("%d %b %Y", c.started), ns.FormatDuration(c.time), N(c.kills),
            c.sessions, c.sessions == 1 and "session" or "sessions", ns.FormatMoney(c.gold, true)))
        if (h.drops or 0) > 0 then
            ns.Print(string.format("all time: %d looted, %s farmed, %s kills.", h.drops, ns.FormatDuration(h.time), N(h.kills)))
        end
    elseif cmd == "errors" then
        if #ns.errors == 0 then ns.Print("no errors caught this session.") end
        for i, e in ipairs(ns.errors) do
            ns.Print(i .. ". [" .. tostring(e.where) .. "] x" .. e.count .. ": " .. e.msg)
        end
    elseif cmd == "killdebug" then
        ns.killDebug = not ns.killDebug
        ns.Print("kill messages " .. (ns.killDebug and "on: every counted kill is shown in chat, with how it was noticed." or "off."))
    elseif cmd == "olddata" then
        ns.OfferLegacyData(true)
    elseif cmd == "tour" or cmd == "tutorial" then
        if ns.StartTour then ns.StartTour() else ns.TourMissing() end
    elseif cmd == "welcome" then
        if ns.ShowWelcome then ns.ShowWelcome() else ns.TourMissing() end
    elseif cmd == "farm" or cmd == "general" then
        ns.StartGeneralSession()
    elseif cmd == "clearmap" or cmd == "clear" then
        if ns.ClearMapPins then ns.ClearMapPins() end
        ns.Print("map pins cleared.")
    elseif cmd == "mapdebug" then
        if ns.MapDebug then ns.MapDebug() end
    elseif cmd == "test chime" or cmd == "chime" then
        if ns.PreviewChime then ns.PreviewChime() end
    elseif cmd == "test" or cmd == "testdrop" then
        if ns.PreviewAlert then ns.PreviewAlert() end
    elseif cmd == "help" or cmd == "?" then
        ns.Print("commands:")
        print("  /plog - toggle the main window")
        print("  /plog start | stop - start or pause the session")
        print("  /plog farm - start a general farming session (no particular item)")
        print("  /plog tour - the beginner tour (/plog welcome shows the welcome window)")
        print("  /plog hunt - your hunt so far for the item in the tracker")
        print("  /plog olddata - hand farming data from before 1.9.7 to this character")
        print("  /plog reset - save the session and start a new one")
        print("  /plog end - save the session and stop")
        print("  /plog config - settings and display options")
        print("  /plog hud - show or hide the tracker")
        print("  /plog minimap - show or hide the minimap button")
        print("  /plog clearmap - remove the spawn pins from the world map")
        print("  /plog test - preview the loot alert")
        print("  /plog <item name or link> - look up an item")
    else
        ns.ShowMain("find", msg)
    end
end


----------------------------------------------------------------
-- Old shared data (from before 1.9.7): ask which character it belongs to
----------------------------------------------------------------
local function LegacySummary(L)
    local kills = 0
    for _, k in pairs(L.kills or {}) do kills = kills + (tonumber(k) or 0) end
    local parts = {}
    parts[#parts + 1] = (BreakUpLargeNumbers and BreakUpLargeNumbers(kills) or kills) .. " kills"
    local h = L.history and #L.history or 0
    if h > 0 then parts[#parts + 1] = h .. (h == 1 and " saved session" or " saved sessions") end
    local names = {}
    for i, id in ipairs(L.tracked or {}) do
        if i > 3 then names[#names + 1] = "..."; break end
        names[#names + 1] = ns.ColoredItemName(id)
    end
    local txt = table.concat(parts, ", ")
    if #names > 0 then txt = txt .. "\ntracking " .. table.concat(names, ", ") end
    return txt
end

-- Move the old shared data onto this character (adding to anything it already has)
function ns.ClaimLegacyData()
    local A, CH = ns.accountData, ns.charData
    local L = A and A.legacy
    if not L then return false end
    CH.kills = CH.kills or {}
    for npc, k in pairs(L.kills or {}) do CH.kills[npc] = (CH.kills[npc] or 0) + k end
    CH.sinceDropBy = CH.sinceDropBy or {}
    for id, t in pairs(L.sinceDropBy or {}) do
        local mine = CH.sinceDropBy[id]
        if not mine then CH.sinceDropBy[id] = t
        else for npc, k in pairs(t) do mine[npc] = (mine[npc] or 0) + k end end
    end
    local function union(dst, src, max)
        local seen = {}
        for _, v in ipairs(dst) do seen[v] = true end
        for _, v in ipairs(src or {}) do
            if not seen[v] and (not max or #dst < max) then dst[#dst + 1] = v; seen[v] = true end
        end
    end
    CH.tracked = CH.tracked or {}; union(CH.tracked, L.tracked, ns.MAX_TRACKED)
    CH.bookmarks = CH.bookmarks or {}; union(CH.bookmarks, L.bookmarks)
    CH.recent = CH.recent or {}; union(CH.recent, L.recent, 20)
    CH.goals = CH.goals or {}
    for id, g in pairs(L.goals or {}) do if CH.goals[id] == nil then CH.goals[id] = g end end
    CH.history = CH.history or {}
    for _, r in ipairs(L.history or {}) do CH.history[#CH.history + 1] = r end   -- older ones go after
    CH.target = CH.target or L.target
    if L.sinceDrop and not CH.sinceDrop then CH.sinceDrop = L.sinceDrop end   -- pre-1.7 data
    local s = CH.session
    local fresh = not s or ((s.killsTotal or 0) == 0 and (s.elapsed or 0) < 60 and not s.active)
    if L.session and fresh then CH.session = L.session; CH.session.active = false end
    A.legacy = nil
    CH.legacyAnswered = true
    return true
end

StaticPopupDialogs["PLUNDERLOG_LEGACY_DATA"] = {
    text = "%s",
    button1 = "Yes, it's mine",
    button2 = "No, start fresh",
    timeout = 0,
    whileDead = true,
    hideOnEscape = false,
    showAlert = true,
    OnAccept = function()
        if ns.ClaimLegacyData() then
            ns.Print("your earlier farming data now belongs to this character. Reloading...")
            if ReloadUI then ReloadUI() end
        end
    end,
    OnCancel = function()
        if ns.charData then ns.charData.legacyAnswered = true end
        ns.Print("this character starts with a clean slate. If the old data belongs to another character, " ..
            "log in there and say yes. Changed your mind? Type /plog olddata")
    end,
}

function ns.OfferLegacyData(force)
    local A, CH = ns.accountData, ns.charData
    if not (A and A.legacy and CH) then
        if force then ns.Print("there's no older shared data left to hand out.") end
        return
    end
    if CH.legacyAnswered and not force then return end
    if InCombatLockdown and InCombatLockdown() then
        local w = CreateFrame("Frame")
        w:RegisterEvent("PLAYER_REGEN_ENABLED")
        w:SetScript("OnEvent", function(self) self:UnregisterAllEvents(); ns.OfferLegacyData(force) end)
        return
    end
    local who = (UnitName and UnitName("player")) or "this character"
    local text = "|cffffd100PlunderLog|r now keeps kills, sessions and history separate for each character.\n\n" ..
        "Before this update all your characters shared one set:\n|cffffffff" .. LegacySummary(A.legacy) .. "|r\n\n" ..
        "Does this belong to |cffffd100" .. who .. "|r?"
    StaticPopup_Show("PLUNDERLOG_LEGACY_DATA", text)
end

-- The tour lives in Tutorial.lua. The game only loads files that are new to an addon
-- after a full restart (a /reload is not enough), so say so instead of doing nothing.
function ns.TourMissing()
    ns.Print("|cffff8040the tour didn't load.|r If you updated PlunderLog while the game was running, " ..
        "close the game completely and start it again (a /reload isn't enough for new files). " ..
        "Still not working? Type /console scriptErrors 1, /reload, and note the error message.")
end

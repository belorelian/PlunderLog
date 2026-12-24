-- PlunderLog - History.lua
-- "History" tab: every farming session you've saved (sessions are saved when you reset).

local ADDON, ns = ...
local UI, C = ns.UI, ns.C
local G, GREEN, BRAND = C.grey, C.green, C.brand
local W, BODY_H = UI.W, UI.BODY_H

local page = UI.NewPage("history", "History")

-- Summary cards
local cards = {}
local defs = {
    { "count", "Sessions" },
    { "time",  "Time farmed" },
    { "kills", "Kills" },
    { "value", "Gold + loot value" },
    { "best",  "Best gold per hour" },
}
local CW = math.floor((W - 20 - (#defs - 1) * 8) / #defs)
for i, d in ipairs(defs) do
    local c = ns.Panel(page)
    c:SetSize(CW, 52)
    c:SetPoint("TOPLEFT", 10 + (i - 1) * (CW + 8), 0)
    c.label = ns.Text(c, "GameFontNormalSmall")
    c.label:SetPoint("TOPLEFT", 10, -9)
    c.label:SetText(d[2])
    c.value = ns.Text(c, "GameFontHighlightLarge")
    c.value:SetPoint("BOTTOMLEFT", 10, 9)
    c.value:SetPoint("RIGHT", -6, 0)
    cards[d[1]] = c
end

local panel = ns.Panel(page)
panel:SetPoint("TOPLEFT", 10, -62)
panel:SetSize(W - 20, BODY_H - 72)

local title = ns.Text(panel, "GameFontNormal")
title:SetPoint("TOPLEFT", 12, -10)
title:SetText("Your sessions")
local hint = ns.Text(panel, "GameFontDisableSmall", "RIGHT")
hint:SetPoint("TOPRIGHT", -12, -12)
hint:SetText("Click a session to open it.  Click the red X (or right-click) to delete it.")

local COLS = {
    { "date",   "Started",        8,   110, "LEFT" },
    { "len",    "Length",         122, 64,  "RIGHT" },
    { "kills",  "Kills",          190, 56,  "RIGHT" },
    { "items",  "Items",          250, 56,  "RIGHT" },
    { "value",  "Gold + loot",    310, 100, "RIGHT" },
    { "gph",    "Per hour",       414, 90,  "RIGHT" },
    { "target", "Tracked",        520, 196, "LEFT" },
}
local header = CreateFrame("Frame", nil, panel)
header:SetPoint("TOPLEFT", 6, -30)
header:SetSize(W - 32, 20)
local hbg = header:CreateTexture(nil, "BACKGROUND")
hbg:SetAllPoints()
hbg:SetColorTexture(1, 1, 1, 0.05)
for _, col in ipairs(COLS) do
    local _, label, x, w, j = unpack(col)
    local t = ns.Text(header, "GameFontNormalSmall", j)
    t:SetPoint("LEFT", x, 0)
    t:SetWidth(w)
    t:SetText(label)
end

local function FirstTarget(rec)
    local best, bestTime
    for id, t in pairs(rec.targets or {}) do
        if not bestTime or (t.time or 0) > bestTime then best, bestTime = id, t.time or 0 end
    end
    return best
end

local function CountTargets(rec)
    local n = 0
    for _ in pairs(rec.targets or {}) do n = n + 1 end
    return n
end

local function RowTooltip(self)
    local d = self.data
    if not d then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(d.live and "Current session" or ("Session of " .. ns.FormatDate(d.startedAt)), 1, 1, 1)
    if d.rec and d.rec.itemOnly then
        GameTooltip:AddLine("Just this item: ended on its own while the rest of the session went on.", 0.6, 0.6, 0.6, true)
    end
    GameTooltip:AddDoubleLine("Length", ns.FormatDuration(d.elapsed), 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Kills / items", d.kills .. " / " .. d.items, 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Gold looted", ns.FormatMoney(d.money or 0, true), 0.8, 0.8, 0.8)
    GameTooltip:AddDoubleLine("Loot value", ns.FormatMoney(d.market or 0, true), 0.8, 0.8, 0.8)
    local targets = d.targets or {}
    if next(targets) then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Tracked items", 0.91, 0.69, 0.30)
        for id, t in pairs(targets) do
            local rate = (t.kills or 0) > 0 and ns.FormatRate(t.dropEvents / t.kills * 100, "0%") or "-"
            GameTooltip:AddDoubleLine(ns.ColoredItemName(id), t.drops .. " looted   " .. t.kills .. " kills   " .. rate, 1, 1, 1, 0.8, 0.8, 0.8)
        end
    end
    if d.loot and #d.loot > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Best loot", 0.91, 0.69, 0.30)
        for i, l in ipairs(d.loot) do
            if i > 6 then break end
            GameTooltip:AddDoubleLine(ns.ColoredItemName(l.id) .. ns.Color(G, " x" .. l.count), ns.FormatMoney(l.each * l.count, true))
        end
    end
    if d.mobs and #d.mobs > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Most killed", 0.91, 0.69, 0.30)
        for i, m in ipairs(d.mobs) do
            if i > 4 then break end
            GameTooltip:AddDoubleLine(ns.MobName(m.npc), m.count, 0.8, 0.8, 0.8, 1, 1, 1)
        end
    end
    if not d.live then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Right-click (or the red X) to delete", 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

local list = ns.List(panel, W - 32, BODY_H - 72 - 60, 24,
    function(l)
        local r = ns.RowButton(l)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.cols = {}
        for _, col in ipairs(COLS) do
            local key, _, x, w, j = unpack(col)
            if key ~= "target" then
                local t = ns.Text(r, "GameFontHighlightSmall", j)
                t:SetPoint("LEFT", x, 0)
                t:SetWidth(w)
                r.cols[key] = t
            end
        end
        r.icon = ns.Icon(r, 18)
        r.icon:SetPoint("LEFT", COLS[7][3], 0)
        r.target = ns.Text(r, "GameFontHighlightSmall")
        r.target:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.target:SetWidth(COLS[7][4] - 24)
        r:SetScript("OnEnter", RowTooltip)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- Red X: delete this session (the running one is thrown away, a saved one leaves the History)
        local del = CreateFrame("Button", nil, r)
        del:SetSize(18, 18)
        del:SetPoint("RIGHT", -4, 0)
        del:SetNormalTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
        del:SetPushedTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Down")
        del:SetHighlightTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Highlight", "ADD")
        del:SetScript("OnClick", function()
            local d = r.data
            if not d then return end
            if d.live then StaticPopup_Show("PLUNDERLOG_DISCARD_SESSION")
            elseif d.rec then UI.ConfirmDeleteSession(d.rec) end
        end)
        del:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(r.data and r.data.live and "Delete the running session" or "Delete this session")
            GameTooltip:AddLine(r.data and r.data.live and "Throws it away without saving it." or "Removes it from your History.", 0.8, 0.8, 0.8, true)
            GameTooltip:Show()
        end)
        del:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r.del = del
        r:SetScript("OnClick", function(self, button)
            local d = self.data
            if not d then return end
            if button == "RightButton" then
                if d.rec then UI.ConfirmDeleteSession(d.rec)
                elseif d.live then StaticPopup_Show("PLUNDERLOG_DISCARD_SESSION") end
                return
            end
            if d.live then
                ns.ShowMain("session")   -- the running session lives on the Session tab
            else
                UI.OpenSession(d.rec)
            end
        end)
        return r
    end,
    function(r, d)
        r.data = d
        r.cols.date:SetText(d.live and (ns.Color(GREEN, "Now") .. ns.Color(G, "  " .. ns.FormatDate(d.startedAt))) or ns.FormatDate(d.startedAt))
        r.cols.len:SetText(ns.FormatDuration(d.elapsed))
        r.cols.kills:SetText(d.kills)
        r.cols.items:SetText(d.items)
        local total = (d.money or 0) + (d.market or 0)
        r.cols.value:SetText(total > 0 and ns.FormatMoney(total, true) or ns.Color(G, "-"))
        local gph = ns.PerHour(total, d.elapsed)
        r.cols.gph:SetText(gph and ns.FormatMoney(gph, true) or ns.Color(G, "-"))
        local id = FirstTarget(d)
        if id then
            r.icon:SetIcon(ns.ItemIcon(id)); r.icon:Show()
            local more = CountTargets(d) - 1
            r.target:SetText(ns.ColoredItemName(id) .. (more > 0 and ns.Color(G, "  +" .. more .. " more") or ""))
        else
            r.icon:Hide()
            r.target:SetText(ns.Color(G, "no item tracked"))
            r.target:ClearAllPoints()
            r.target:SetPoint("LEFT", COLS[7][3], 0)
        end
        if id then
            r.target:ClearAllPoints()
            r.target:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        end
    end)
list:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -2)
list.emptyText = "No saved sessions yet.\n\nA session is saved here every time you reset it (Session tab or /plog reset)."

local function LiveRecord()
    local s = ns.db.session
    if not (s.killsTotal > 0 or s.itemsTotal > 0) then return nil end
    local _, market, money = ns.SessionTotals()
    local targets = {}
    for id in pairs(s.targets or {}) do targets[id] = ns.LiveItemStats(id) end
    for _, id in ipairs(ns.db.tracked) do targets[id] = ns.LiveItemStats(id) end
    local mobs = {}
    for npc, n in pairs(s.kills) do mobs[#mobs + 1] = { npc = npc, count = n } end
    table.sort(mobs, function(a, b) return a.count > b.count end)
    return {
        live = true, startedAt = s.startedAt or time(), elapsed = ns.SessionElapsed(),
        kills = s.killsTotal, items = s.itemsTotal, money = money, market = market,
        targets = targets, mobs = mobs,
    }
end

local function Refresh()
    local rows = {}
    local live = LiveRecord()
    if live then rows[1] = live end
    local T = { time = 0, kills = 0, value = 0, best = nil }
    for _, rec in ipairs(ns.db.history) do
        local d = {}
        for k, v in pairs(rec) do d[k] = v end
        d.rec = rec
        rows[#rows + 1] = d
    end
    for _, d in ipairs(rows) do
        T.time = T.time + (d.elapsed or 0)
        T.kills = T.kills + (d.kills or 0)
        local v = (d.money or 0) + (d.market or 0)
        T.value = T.value + v
        local gph = ns.PerHour(v, d.elapsed)
        if gph and (d.elapsed or 0) >= 600 and (not T.best or gph > T.best) then T.best = gph end
    end
    cards.count.value:SetText(#ns.db.history .. (live and ns.Color(G, " + now") or ""))
    cards.time.value:SetText(ns.FormatDuration(T.time))
    cards.kills.value:SetText(BreakUpLargeNumbers and BreakUpLargeNumbers(T.kills) or T.kills)
    cards.value.value:SetText(ns.FormatMoney(T.value, true))
    cards.best.value:SetText(T.best and ns.FormatMoney(T.best, true) or ns.Color(G, "-"))
    list:SetData(rows, true)
end

----------------------------------------------------------------
-- Session view: one saved session, laid out like the Session tab
----------------------------------------------------------------
local view = CreateFrame("Frame", nil, page)
view:SetAllPoints()
view:Hide()

local backBtn = ns.Button(view, "< All sessions", 110, 24, function() UI.CloseSession() end)
backBtn:SetPoint("TOPLEFT", 10, 0)
local vTitle = view:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
vTitle:SetPoint("LEFT", backBtn, "RIGHT", 14, 0)
local vSub = ns.Text(view, "GameFontHighlightSmall")
vSub:SetPoint("LEFT", vTitle, "RIGHT", 12, 0)
local delBtn = ns.Button(view, "Delete session", 110, 24, function()
    if UI.viewing then UI.ConfirmDeleteSession(UI.viewing) end
end)
delBtn:SetPoint("TOPRIGHT", -10, 0)

local vdefs = {
    { "time",  "Time farmed" }, { "kills", "Kills" }, { "items", "Items looted" },
    { "money", "Gold looted" }, { "value", "Loot value" }, { "rate", "Gold per hour" },
}
local vcards = {}
local VCW = math.floor((W - 20 - (#vdefs - 1) * 8) / #vdefs)
for i, d in ipairs(vdefs) do
    local c = ns.Panel(view)
    c:SetSize(VCW, 52)
    c:SetPoint("TOPLEFT", 10 + (i - 1) * (VCW + 8), -32)
    c.label = ns.Text(c, "GameFontNormalSmall")
    c.label:SetPoint("TOPLEFT", 10, -9)
    c.label:SetText(d[2])
    c.value = ns.Text(c, "GameFontHighlightLarge")
    c.value:SetPoint("BOTTOMLEFT", 10, 9)
    c.value:SetPoint("RIGHT", -6, 0)
    vcards[d[1]] = c
end

-- Tracked items in this session
local tPanel = ns.Panel(view, { 0.12, 0.10, 0.06, 1 }, { 0.45, 0.33, 0.12, 1 })
tPanel:SetPoint("TOPLEFT", 10, -92)
tPanel:SetSize(W - 20, 58)
local tList = ns.List(tPanel, W - 32, 50, 24,
    function(l)
        local r = ns.RowButton(l)
        r.icon = ns.Icon(r, 20)
        r.icon:SetPoint("LEFT", 4, 0)
        r.text = ns.Text(r, "GameFontHighlightSmall")
        r.text:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.text:SetPoint("RIGHT", -8, 0)
        r:SetScript("OnClick", function(self)
            if ns.ItemClick(self.itemId) then return end
            ns.ShowMain("find")
            UI.lastListMode = "home"
            UI.SelectItem(self.itemId, "sessions")
        end)
        r:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink("item:" .. self.itemId)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Click: open this item and all its sessions", 0.91, 0.69, 0.30)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return r
    end,
    function(r, t)
        r.itemId = t.id
        r.icon:SetIcon(ns.ItemIcon(t.id))
        local st = t.stats
        local parts = { ns.ColoredItemName(t.id) }
        parts[#parts + 1] = ns.Color(G, "looted ") .. ns.Color(st.drops > 0 and GREEN or "ffffffff", st.drops)
        parts[#parts + 1] = ns.Color(G, "kills ") .. ns.Color("ffffffff", st.kills)
        if st.kills > 0 then
            parts[#parts + 1] = ns.Color(G, "drop rate ") .. ns.Color(BRAND, ns.FormatRate(st.dropEvents / st.kills * 100, "0%")) ..
                ns.Color(G, string.format(" (%d in %d)", st.dropEvents, st.kills))
        end
        parts[#parts + 1] = ns.Color(G, "time ") .. ns.Color("ffffffff", ns.FormatDuration(st.time))
        r.text:SetText(table.concat(parts, ns.Color(G, "   |   ")))
    end)
tList:SetPoint("TOPLEFT", 6, -4)
tList.emptyText = ""
local tEmpty = ns.Text(tPanel, "GameFontDisableSmall")
tEmpty:SetPoint("LEFT", 12, 0)
tEmpty:SetText("No item was tracked in this session.")

-- Loot and kills
local VTOP = 158
local vHalf = math.floor((W - 30) / 2)
local lootP = ns.Panel(view)
lootP:SetPoint("TOPLEFT", 10, -VTOP)
lootP:SetSize(vHalf, BODY_H - VTOP - 10)
local lootT = ns.Text(lootP, "GameFontNormal")
lootT:SetPoint("TOPLEFT", 10, -9)
local lootH = ns.Text(lootP, "GameFontDisableSmall", "RIGHT")
lootH:SetPoint("TOPRIGHT", -10, -11)
lootH:SetText("value at the time")
local vLoot = ns.List(lootP, vHalf - 8, BODY_H - VTOP - 10 - 34, 22,
    function(l)
        local r = ns.RowButton(l)
        r.icon = ns.Icon(r, 16)
        r.icon:SetPoint("LEFT", 6, 0)
        r.name = ns.Text(r, "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.name:SetPoint("RIGHT", -110, 0)
        r.value = ns.Text(r, "GameFontHighlightSmall", "RIGHT")
        r.value:SetPoint("RIGHT", -8, 0)
        r.value:SetWidth(100)
        r:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink("item:" .. self.itemId)
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine("Looted this session", "x" .. self.count, 0.8, 0.8, 0.8, 1, 1, 1)
            GameTooltip:AddDoubleLine("Value then (each)", ns.FormatMoney(self.each or 0), 0.8, 0.8, 0.8)
            local v, ah = ns.ItemPrices(nil, self.itemId)
            GameTooltip:AddDoubleLine("Value now (each)", ns.FormatMoney(ah or v or 0), 0.8, 0.8, 0.8)
            GameTooltip:AddLine("Click: see who drops it   Shift-click: link", 0.91, 0.69, 0.30)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            if ns.ItemClick(self.itemId) then return end
            ns.ShowMain("find")
            UI.lastListMode = "home"
            UI.SelectItem(self.itemId)
        end)
        return r
    end,
    function(r, l)
        r.itemId, r.count, r.each = l.id, l.count, l.each
        r.icon:SetIcon(ns.ItemIcon(l.id))
        r.name:SetText(ns.ColoredItemName(l.id) .. ns.Color(G, "  x" .. l.count))
        local total = (l.each or 0) * l.count
        r.value:SetText(total > 0 and ns.FormatMoney(total, true) or ns.Color(G, "-"))
        r.sel:SetShown(UI.viewing and UI.viewing.targets and UI.viewing.targets[l.id] ~= nil or false)
    end)
vLoot:SetPoint("TOPLEFT", 4, -30)
vLoot.emptyText = "No loot was recorded for this session."

local killP = ns.Panel(view)
killP:SetPoint("TOPLEFT", lootP, "TOPRIGHT", 10, 0)
killP:SetSize(vHalf, BODY_H - VTOP - 10)
local killT = ns.Text(killP, "GameFontNormal")
killT:SetPoint("TOPLEFT", 10, -9)
local killH = ns.Text(killP, "GameFontDisableSmall", "RIGHT")
killH:SetPoint("TOPRIGHT", -10, -11)
killH:SetText("kills")
local vKills = ns.List(killP, vHalf - 8, BODY_H - VTOP - 10 - 34, 22,
    function(l)
        local r = ns.RowButton(l)
        r.name = ns.Text(r, "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 8, 0)
        r.name:SetPoint("RIGHT", -70, 0)
        r.count = ns.Text(r, "GameFontHighlightSmall", "RIGHT")
        r.count:SetPoint("RIGHT", -8, 0)
        r.count:SetWidth(60)
        return r
    end,
    function(r, m)
        r.name:SetText(ns.MobName(m.npc))
        r.count:SetText(ns.Color("ffffffff", m.count))
    end)
vKills:SetPoint("TOPLEFT", 4, -30)
vKills.emptyText = "No kills were recorded for this session."

local function ShowList(on)
    for _, c in pairs(cards) do c:SetShown(on) end
    panel:SetShown(on)
    view:SetShown(not on)
end

local function RefreshView()
    local rec = UI.viewing
    if not rec then return end
    vTitle:SetText("Session of " .. ns.FormatDate(rec.startedAt))
    vSub:SetText(ns.Color(G, rec.endedAt and ("ended " .. ns.FormatDate(rec.endedAt)) or ""))
    vcards.time.value:SetText(ns.FormatDuration(rec.elapsed))
    vcards.kills.value:SetText(rec.kills or 0)
    vcards.items.value:SetText(rec.items or 0)
    vcards.money.value:SetText(ns.FormatMoney(rec.money or 0, true))
    vcards.value.value:SetText(ns.FormatMoney(rec.market or 0, true))
    local gph = ns.PerHour((rec.money or 0) + (rec.market or 0), rec.elapsed)
    vcards.rate.value:SetText(gph and ns.FormatMoney(gph, true) or ns.Color(G, "-"))

    local targets = {}
    for id, st in pairs(rec.targets or {}) do targets[#targets + 1] = { id = id, stats = st } end
    table.sort(targets, function(a, b) return (a.stats.time or 0) > (b.stats.time or 0) end)
    tList:SetData(targets)
    tEmpty:SetShown(#targets == 0)

    local loot = rec.loot or {}
    local count = 0
    for _, l in ipairs(loot) do count = count + l.count end
    lootT:SetText("Loot  " .. ns.Color(G, (rec.items or count) .. " items"))
    vLoot:SetData(loot)
    killT:SetText("Kills  " .. ns.Color(G, (rec.kills or 0) .. " total"))
    vKills:SetData(rec.mobs or {})
end

function UI.OpenSession(rec)
    if not rec then return end
    UI.viewing = rec
    ns.ShowMain("history")
    ShowList(false)
    RefreshView()
end

function UI.CloseSession()
    UI.viewing = nil
    ShowList(true)
    Refresh()
end

-- A deleted session can't stay open
ns.OnChange(function(what)
    if what == "history" and UI.viewing then
        local still = false
        for _, r in ipairs(ns.db.history) do if r == UI.viewing then still = true end end
        if not still then UI.CloseSession() end
    end
end)

UI.SetPageRefresh("history", function()
    if UI.viewing then RefreshView() else ShowList(true); Refresh() end
end)

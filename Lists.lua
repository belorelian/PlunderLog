-- PlunderLog - Lists.lua
-- The "Tracked" and "Bookmarks" tabs.

local ADDON, ns = ...
local C = ns.C
local G, GREEN, BRAND = C.grey, C.green, C.brand
local UI = ns.UI
local W, BODY_H = UI.W, UI.BODY_H
local WHITE = "ffffffff"

local function OpenItem(id)
    UI.ShowPage("find")
    UI.SelectItem(id)
end

local function OddsText(p)
    if not p then return "" end
    local col = p < 0.6 and WHITE or p < 0.9 and "ffffd100" or "ffff6060"
    return ns.Color(G, " (odds ") .. ns.Color(col, string.format("%d%%", math.floor(p * 100 + 0.5))) .. ns.Color(G, ")")
end

local function BestMobText(id)
    local best = ns.BestTargetMob(id)
    if not best then return ns.Color(G, "no known monster drops it") end
    local zone = ns.ZoneLabel and ns.ZoneLabel(best)
    return ns.Color(G, "best: ") .. ns.Color("ffdddddd", best.name) ..
        (zone and ns.Color(G, " in " .. zone) or "") ..
        (best.rate > 0 and (ns.Color(G, "  ") .. ns.Color(C.gold, ns.FormatRate(best.rate))) or "")
end

-- Header strip with a title and a help line
local function Header(page, title)
    local h = ns.Panel(page)
    h:SetPoint("TOPLEFT", 10, 0)
    h:SetSize(W - 20, 44)
    h.title = ns.Text(h, "GameFontNormalLarge")
    h.title:SetPoint("TOPLEFT", 12, -8)
    h.title:SetText(title)
    h.hint = ns.Text(h, "GameFontHighlightSmall")
    h.hint:SetPoint("TOPLEFT", h.title, "BOTTOMLEFT", 0, -3)
    h.hint:SetPoint("RIGHT", -12, 0)
    return h
end

-- A row with an item icon, two lines of text and up to three buttons on the right
local function MakeItemRow(list, buttons)
    local r = ns.RowButton(list)
    r.icon = ns.Icon(r, 34)
    r.icon:SetPoint("LEFT", 8, 0)
    r.icon:EnableMouse(true)
    r.icon:SetScript("OnEnter", function(self)
        local id = self:GetParent().itemId
        if not id then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink("item:" .. id)
        GameTooltip:AddLine("Shift-click to link it in chat", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    r.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    r.icon:SetScript("OnMouseUp", function(self)
        local id = self:GetParent().itemId
        if id and not ns.ItemClick(id) then OpenItem(id) end
    end)
    r.btns = {}
    local x = -8
    for i = #buttons, 1, -1 do
        local def = buttons[i]
        local b = ns.Button(r, def[1], def[2], 22, function(self) def[3](self:GetParent()) end, def[4])
        b:SetPoint("RIGHT", x, 0)
        b.tip = def[5]
        x = x - def[2] - 4
        r.btns[i] = b
    end
    r.name = ns.Text(r, "GameFontNormal")
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, -1)
    r.name:SetPoint("RIGHT", x - 6, 0)
    r.line = ns.Text(r, "GameFontHighlightSmall")
    r.line:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -4)
    r.line:SetPoint("RIGHT", x - 6, 0)
    r.line2 = ns.Text(r, "GameFontHighlightSmall")
    r.line2:SetPoint("TOPLEFT", r.line, "BOTTOMLEFT", 0, -3)
    r.line2:SetPoint("RIGHT", x - 6, 0)
    r:SetScript("OnClick", function(self)
        if self.itemId and not ns.ItemClick(self.itemId) then OpenItem(self.itemId) end
    end)
    return r
end

----------------------------------------------------------------
-- TRACKED
----------------------------------------------------------------
local tp = UI.trackedPage
local th = Header(tp, "Tracked items")
th.hint:SetText(ns.Color(G, "A kill counts for every tracked item that monster drops. With two or more, switch items with the tracker's icon tabs."))

local trackedList = ns.List(tp, W - 20, BODY_H - 54, 60,
    function(list)
        return MakeItemRow(list, {
            { "Show in tracker", 112, function(r) ns.SetFocus(r.itemId); ns.db.hud.shown = true; ns.Fire("hud") end, nil,
                { "Show in tracker", "Makes this the item the tracker window shows." } },
            { "Open", 60, function(r) OpenItem(r.itemId) end, nil,
                { "Open", "Opens the item: who drops it, drop rates and your past sessions." } },
            { "Stop", 60, function(r) ns.Untrack(r.itemId) end, "danger",
                { "Stop tracking", "Your kills since the last drop are kept, so you can pick it up again later." } },
        })
    end,
    function(r, id)
        r.itemId = id
        r.icon:SetIcon(ns.ItemIcon(id))
        local focused = id == ns.db.target
        r.name:SetText(ns.ColoredItemName(id) .. (focused and ns.Color(BRAND, "   in the tracker") or ""))
        local have, goal = ns.GetItemCount(id), ns.GetGoal(id)
        local kills, odds = ns.TargetOdds(id)
        local t = ns.LiveItemStats(id)
        local parts = {
            ns.Color(G, "In bags ") .. ns.Color(goal and have >= goal and GREEN or WHITE, have .. (goal and (" / " .. goal) or "")),
            ns.Color(G, "kills since drop ") .. ns.Color(WHITE, kills) .. OddsText(odds),
            ns.Color(G, "this session ") .. ns.Color(GREEN, "+" .. t.drops) ..
                (t.kills > 0 and ns.Color(G, string.format(" in %d kills", t.kills)) or ""),
        }
        r.line:SetText(table.concat(parts, ns.Color(G, "   |   ")))
        local rate = ns.TargetDbRate(id)
        r.line2:SetText(BestMobText(id) ..
            (t.kills > 0 and (ns.Color(G, "   |   your rate ") .. ns.Color(BRAND, ns.FormatRate(t.dropEvents / t.kills * 100, "0%"))) or "") ..
            ((not rate) and ns.Color(G, "   (drop rate unknown)") or ""))
        r.btns[1]:SetShown(not focused)
        r.sel:SetShown(focused)
    end)
trackedList:SetPoint("TOPLEFT", 10, -50)
trackedList.emptyText = "You're not tracking anything yet.\n\nOpen an item on the Find item tab and click \"Track this\".\nYou can track up to " .. ns.MAX_TRACKED .. " items at once."

UI.SetPageRefresh("tracked", function()
    th.title:SetText("Tracked items  " .. ns.Color(G, #ns.db.tracked .. " / " .. ns.MAX_TRACKED))
    trackedList:SetData(ns.db.tracked, true)
end)

----------------------------------------------------------------
-- BOOKMARKS
----------------------------------------------------------------
local bp = UI.bookmarksPage
local bh = Header(bp, "Bookmarks")
bh.hint:SetText(ns.Color(G, "Items you want to keep an eye on. Bookmark an item with the \"Bookmark\" button on its page."))

local bookList = ns.List(bp, W - 20, BODY_H - 54, 60,
    function(list)
        return MakeItemRow(list, {
            { "Track", 70, function(r) ns.ToggleTrack(r.itemId) end, "accent",
                { "Track", "Track this item, or stop tracking it." } },
            { "Open", 60, function(r) OpenItem(r.itemId) end, nil,
                { "Open", "Opens the item: who drops it, drop rates and your past sessions." } },
            { "Remove", 70, function(r) ns.ToggleBookmark(r.itemId) end, nil,
                { "Remove bookmark", "Removes the item from your Bookmarks." } },
        })
    end,
    function(r, id)
        r.itemId = id
        r.icon:SetIcon(ns.ItemIcon(id))
        local tracking = ns.IsTracked(id)
        r.name:SetText(ns.ColoredItemName(id) .. (tracking and ns.Color(BRAND, "   tracking") or ""))
        local drops = ns.GetDrops(id)
        r.line:SetText(ns.Color(G, "In bags ") .. ns.Color(WHITE, ns.GetItemCount(id)) .. ns.Color(G, "   |   ") ..
            ns.Color(G, #drops .. (#drops == 1 and " monster drops it" or " monsters drop it")))
        r.line2:SetText(BestMobText(id))
        r.btns[1]:SetLabel(tracking and "Stop" or "Track")
        r.btns[1]:SetStyle(tracking and "danger" or "accent")
        r.sel:SetShown(false)
    end)
bookList:SetPoint("TOPLEFT", 10, -50)
bookList.emptyText = "No bookmarks yet.\n\nOpen an item on the Find item tab and click \"Bookmark\"."

UI.SetPageRefresh("bookmarks", function()
    bh.title:SetText("Bookmarks  " .. ns.Color(G, #ns.db.bookmarks))
    bookList:SetData(ns.db.bookmarks, true)
end)

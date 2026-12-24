-- PlunderLog - MainWindow.lua
-- The main window: "Find item" and "Session" tabs (Settings and About are in Pages.lua).

local ADDON, ns = ...
local C = ns.C
local G, GREEN, GOLD, BRAND = C.grey, C.green, C.gold, C.brand

local W, H = 780, 500
local BODY_H = H - 44

local RANK = {
    [1] = { "Elite", "ffffd100" },
    [2] = { "Rare Elite", "ffc0c0ff" },
    [3] = { "Boss", "ffff6060" },
    [4] = { "Rare", "ffc0c0ff" },
}

local UI = {}
ns.UI = UI
UI.W, UI.BODY_H = W, BODY_H

----------------------------------------------------------------
-- Popups
----------------------------------------------------------------
StaticPopupDialogs["PLUNDERLOG_SET_KILLS"] = {
    text = "Set total kills for %s:",
    button1 = OKAY or "Okay",
    button2 = CANCEL or "Cancel",
    hasEditBox = true,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    OnShow = function(self, data)
        local eb = self.editBox or self.EditBox
        eb:SetNumeric(true)
        eb:SetText(tostring(ns.GetKills(data)))
        eb:HighlightText()
        eb:SetFocus()
    end,
    OnAccept = function(self, data)
        local eb = self.editBox or self.EditBox
        ns.SetKills(data, eb:GetText())
    end,
    EditBoxOnEnterPressed = function(self)
        local p = self:GetParent()
        ns.SetKills(p.data, self:GetText())
        p:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
}

StaticPopupDialogs["PLUNDERLOG_RESET_SESSION"] = {
    text = "Save this farming session to your History?\n\n|cffffd100Save & reset|r - start a new session right away\n|cffffd100Save & stop|r - stop until you start again",
    button1 = "Save & reset",
    button2 = CANCEL or "Cancel",
    button3 = "Save & stop",
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    OnAccept = function() ns.SessionReset(true) end,   -- Save & reset: new session starts running
    OnAlt = function() ns.SessionReset(false) end,     -- Save & stop: new session waits for Start
}

StaticPopupDialogs["PLUNDERLOG_DISCARD_SESSION"] = {
    text = "Delete this session?\n\nIt won't be saved to your History. Your lifetime kill counts stay as they are.",
    button1 = DELETE or "Delete",
    button2 = CANCEL or "Cancel",
    timeout = 0, whileDead = true, hideOnEscape = true, showAlert = true,
    OnAccept = function() ns.SessionDiscard() end,
}

-- "End session" window: save (and start a new one, or stop), or delete
local endDlg
function ns.EndSessionDialog()
    if not endDlg then
        local d = CreateFrame("Frame", "PlunderLogEndSession", UIParent, ns.BD)
        d:SetSize(360, 196)
        d:SetPoint("CENTER", 0, 120)
        d:SetFrameStrata("DIALOG")
        d:SetClampedToScreen(true)
        d:EnableMouse(true)
        d:Hide()
        ns.MakeDialog(d, "End session")
        if UISpecialFrames then table.insert(UISpecialFrames, "PlunderLogEndSession") end
        d.info = ns.Text(d, "GameFontHighlight", "CENTER")
        d.info:SetPoint("TOP", 0, -36)
        d.info:SetWidth(320)
        local function Go(fn) return function() d:Hide(); fn() end end
        local b1 = ns.Button(d, "Save & start new", 150, 26, Go(function() ns.SessionReset(true) end), "accent")
        b1.tip = { "Save & start new", "Saves this session to your History and starts a fresh one right away." }
        b1:SetPoint("TOPRIGHT", d, "TOP", -4, -76)
        local b2 = ns.Button(d, "Save & stop", 150, 26, Go(function() ns.SessionReset(false) end))
        b2.tip = { "Save & stop", "Saves this session to your History. The clock stays stopped until you press Start." }
        b2:SetPoint("TOPLEFT", d, "TOP", 4, -76)
        local b3 = ns.Button(d, "Delete session", 150, 26, Go(function() StaticPopup_Show("PLUNDERLOG_DISCARD_SESSION") end), "danger")
        b3.tip = { "Delete session", "Stops and throws this session away. It won't appear in your History." }
        b3:SetPoint("TOPRIGHT", b1, "BOTTOMRIGHT", 0, -8)
        local b4 = ns.Button(d, CANCEL or "Cancel", 150, 26, function() d:Hide() end)
        b4:SetPoint("TOPLEFT", b2, "BOTTOMLEFT", 0, -8)
        -- Only one tracked item: end its part, keep the rest of the session going
        d.sep = d:CreateTexture(nil, "ARTWORK")
        d.sep:SetColorTexture(1, 0.82, 0, 0.25)
        d.sep:SetHeight(1)
        d.sep:SetPoint("TOPLEFT", b3, "BOTTOMLEFT", 0, -12)
        d.sep:SetPoint("TOPRIGHT", b4, "BOTTOMRIGHT", 0, -12)
        d.itemInfo = ns.Text(d, "GameFontDisableSmall", "CENTER")
        d.itemInfo:SetPoint("TOP", d.sep, "BOTTOM", 0, -6)
        d.itemInfo:SetWidth(320)
        d.itemBtn = ns.Button(d, "End only this item", 308, 26, Go(function()
            if d.itemId then ns.EndItemSession(d.itemId) end
        end))
        d.itemBtn:SetPoint("TOP", d.itemInfo, "BOTTOM", 0, -6)
        d.itemBtn.tip = function()
            return { "End only this item", "Saves this item's part to your History as its own session and stops tracking it.",
                "Your session (general farming and any other tracked items) keeps running." }
        end
        endDlg = d
    end
    -- Offer "end only this item" when there's more going on than just this item
    local id = ns.db.target
    local more = id and (#ns.db.tracked > 1 or ns.db.hud.view == "general" or (ns.db.session.killsTotal or 0) > (ns.LiveItemStats(id).kills or 0))
    endDlg.itemId = more and id or nil
    if more then
        endDlg.itemInfo:SetText("Or stop farming just one item (pick it in the tracker's tabs):")
        local lbl = endDlg.itemBtn.label or (endDlg.itemBtn.GetFontString and endDlg.itemBtn:GetFontString())
        local txt = "End only " .. ns.ColoredItemName(id)
        if lbl then lbl:SetText(txt) elseif endDlg.itemBtn.SetText then endDlg.itemBtn:SetText(txt) end
        endDlg.sep:Show(); endDlg.itemInfo:Show(); endDlg.itemBtn:Show()
        endDlg:SetHeight(196 + 70)
    else
        endDlg.sep:Hide(); endDlg.itemInfo:Hide(); endDlg.itemBtn:Hide()
        endDlg:SetHeight(196)
    end
    local s = ns.db.session
    endDlg.info:SetText("What should happen to this session?\n" ..
        ns.Color(C.grey, ns.FormatDuration(ns.SessionElapsed()) .. ",  " .. (s.killsTotal or 0) .. " kills,  " .. (s.itemsTotal or 0) .. " items"))
    endDlg:Show()
end

local function EditKills(npc)
    StaticPopup_Show("PLUNDERLOG_SET_KILLS", ns.MobName(npc), nil, npc)
end

----------------------------------------------------------------
-- Main frame
----------------------------------------------------------------
-- WoW Forever runs on the modern WoW client, so we use Blizzard's own window
-- and tab templates (metal frame, round portrait, gold-rimmed tabs). If a
-- template is ever missing, we fall back to our hand-built classic look.
local TITLE = ns.Color(BRAND, "Plunder") .. "|cffffffffLog|r"
local okTpl, f = pcall(CreateFrame, "Frame", "PlunderLogFrame", UIParent, "PortraitFrameTemplate")
UI.native = okTpl and f and true or false
if not UI.native then
    f = CreateFrame("Frame", "PlunderLogFrame", UIParent, ns.BD)
    ns.MakeDialog(f, TITLE)
end
f:SetSize(W + 16, H + 20)
f:SetPoint("CENTER", 0, 20)
f:SetFrameStrata("HIGH")
f:SetToplevel(true)
f:SetMovable(true)
f:EnableMouse(true)
f:SetClampedToScreen(true)
f:RegisterForDrag("LeftButton")
f:SetScript("OnDragStart", f.StartMoving)
f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    ns.db.ui.point = { p, rp, x, y }
end)
f:Hide()
tinsert(UISpecialFrames, "PlunderLogFrame") -- Escape closes it
UI.frame = f

local HEADER_X = 16
if UI.native then
    -- Title, portrait and close button come with the template
    if f.SetTitle then pcall(f.SetTitle, f, TITLE)
    elseif f.TitleText then f.TitleText:SetText(TITLE) end
    local coin = "Interface\\Icons\\INV_Misc_Coin_02"
    if f.SetPortraitToAsset then
        pcall(f.SetPortraitToAsset, f, coin)
    elseif f.PortraitContainer and f.PortraitContainer.portrait and SetPortraitToTexture then
        pcall(SetPortraitToTexture, f.PortraitContainer.portrait, coin)
    end
    HEADER_X = 64 -- leave room for the round portrait
    -- Forever twist: warm amber glow along the top of the window
    local glow = f:CreateTexture(nil, "BACKGROUND", nil, 2)
    glow:SetPoint("TOPLEFT", 4, -22)
    glow:SetPoint("TOPRIGHT", -4, -22)
    glow:SetHeight(60)
    glow:SetColorTexture(C.amber[1], C.amber[2], C.amber[3], 0.06)
end

local closeBtn = f.CloseButton
if not closeBtn then
    closeBtn = ns.CloseButton(f, function() f:Hide() end)
    closeBtn:SetPoint("TOPRIGHT", -5, -5)
end

local headerLine = ns.Divider(f, 0.45)
headerLine:SetPoint("TOPLEFT", HEADER_X, -52)
headerLine:SetPoint("TOPRIGHT", -16, -52)

-- Session status under the title bar
local headerStatus = ns.Text(f, "GameFontHighlightSmall")
headerStatus:SetPoint("TOPLEFT", HEADER_X, -34)
UI.headerStatus = headerStatus

local pages, tabs, tabOrder = {}, {}, {}
local pageRefresh = {}
f.Tabs = {}

local function NewTab(key, label, index)
    local click = function()
        -- Clicking "Find item" while already on it goes back to the start page
        if key == "find" and UI.page == "find" and UI.mode ~= "home" and UI.GoHome then UI.GoHome()
        else UI.ShowPage(key) end
        if PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB) or 841) end
    end
    local tab
    if UI.native then
        local ok, t = pcall(CreateFrame, "Button", "PlunderLogFrameTab" .. index, f, "PanelTabButtonTemplate")
        if ok and t then
            tab = t
            tab:SetID(index)
            tab:SetText(label)
            if PanelTemplates_TabResize then pcall(PanelTemplates_TabResize, tab, 0, nil, 80) end
            tab:SetScript("OnClick", click)
            tab.native = true
        end
    end
    if not tab then tab = ns.Tab(f, label, click) end
    local prev = tabOrder[#tabOrder]
    if prev then
        tab:SetPoint("LEFT", tabs[prev], "RIGHT", tab.native and 3 or -2, 0)
    else
        tab:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 12, tab.native and 2 or 4)
    end
    f.Tabs[index] = tab
    return tab
end

function UI.NewPage(key, label, refresh)
    local p = CreateFrame("Frame", nil, f)
    p:SetPoint("TOPLEFT", 8, -58)
    p:SetSize(W, BODY_H)
    p:Hide()
    pages[key] = p
    pageRefresh[key] = refresh
    local index = #tabOrder + 1
    tabs[key] = NewTab(key, label, index)
    tabs[key].pageIndex = index
    tabOrder[index] = key
    if PanelTemplates_SetNumTabs and tabs[key].native then pcall(PanelTemplates_SetNumTabs, f, index) end
    return p
end

function UI.SetPageRefresh(key, fn) pageRefresh[key] = fn end

function UI.ShowPage(key)
    if not pages[key] then key = "find" end
    for k, p in pairs(pages) do p:SetShown(k == key) end
    local t = tabs[key]
    if t and t.native and PanelTemplates_SetTab then
        pcall(PanelTemplates_SetTab, f, t.pageIndex)
    else
        for k, tb in pairs(tabs) do if tb.SetSelected then tb:SetSelected(k == key) end end
    end
    UI.page = key
    UI.Refresh()
end

local trackerBtn = ns.Button(f, "Tracker", 76, 22, function()
    ns.db.hud.shown = not ns.db.hud.shown
    ns.Fire("hud")
end)
trackerBtn:SetPoint("TOPRIGHT", -16, -28)
trackerBtn.tip = { "Tracker", "Show or hide the small tracker window (also /plog hud)." }

----------------------------------------------------------------
-- FIND PAGE
----------------------------------------------------------------
local find = UI.NewPage("find", "Find item")
local DB = ns.DB

-- Left: search, categories and rarity filter
local LW = 210
local left = ns.Panel(find)
left:SetPoint("TOPLEFT", 10, 0)
left:SetSize(LW, BODY_H - 10)

local search = ns.EditBox(left, LW - 22, 26, "Search any item...")
search:SetPoint("TOPLEFT", 12, -10)

local catHeading = ns.Text(left, "GameFontNormalSmall")
catHeading:SetPoint("TOPLEFT", 12, -46)
catHeading:SetText("Categories")
local catLine = ns.Divider(left, 0.3)
catLine:SetPoint("TOPLEFT", 12, -60)
catLine:SetPoint("TOPRIGHT", -12, -60)

local catRows = {}
for i, cat in ipairs(DB.CATEGORIES) do
    local r = ns.RowButton(left)
    r:SetSize(LW - 16, 18)
    r:SetPoint("TOPLEFT", 8, -64 - (i - 1) * 18)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(14, 14)
    r.icon:SetPoint("LEFT", 4, 0)
    r.icon:SetTexture(cat.icon)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.label = ns.Text(r, "GameFontHighlightSmall")
    r.label:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.label:SetText(cat.label)
    r.count = ns.Text(r, "GameFontDisableSmall", "RIGHT")
    r.count:SetPoint("RIGHT", -4, 0)
    r.key = cat.key
    r:SetScript("OnClick", function(self) UI.Browse(self.key) end)
    catRows[i] = r
end

-- Rarity filter: one swatch per quality
local RARITIES = {
    { 0, "Poor" }, { 1, "Common" }, { 2, "Uncommon" }, { 3, "Rare" }, { 4, "Epic" }, { 5, "Legendary" },
}
local rarityTop = -64 - #DB.CATEGORIES * 18 - 10
local rarHeading = ns.Text(left, "GameFontNormalSmall")
rarHeading:SetPoint("TOPLEFT", 12, rarityTop)
rarHeading:SetText("Rarity")
local rarLine = ns.Divider(left, 0.3)
rarLine:SetPoint("TOPLEFT", 12, rarityTop - 14)
rarLine:SetPoint("TOPRIGHT", -12, rarityTop - 14)

local swatches = {}
local SW = math.floor((LW - 24 - 5 * 4) / 6)
for i, rq in ipairs(RARITIES) do
    local q, label = rq[1], rq[2]
    local b = CreateFrame("Button", nil, left, ns.BD)
    b:SetSize(SW, 18)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * (SW + 4), rarityTop - 20)
    ns.SetFlat(b, { 0, 0, 0, 0.6 }, { 0.3, 0.3, 0.3, 1 })
    local hex = ns.QualityHex(q)
    local r, g, bl = tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255
    b.fill = b:CreateTexture(nil, "ARTWORK")
    b.fill:SetPoint("TOPLEFT", 2, -2); b.fill:SetPoint("BOTTOMRIGHT", -2, 2)
    b.fill:SetColorTexture(r, g, bl, 0.85)
    b.q, b.rgb = q, { r, g, bl }
    function b:Update()
        local on = ns.db.ui.rarity[self.q] ~= false
        self.fill:SetAlpha(on and 1 or 0.15)
        self:SetBackdropBorderColor(unpack(on and { self.rgb[1], self.rgb[2], self.rgb[3], 1 } or { 0.3, 0.3, 0.3, 1 }))
    end
    b:SetScript("OnClick", function(self)
        local cur = ns.db.ui.rarity[self.q] ~= false
        ns.db.ui.rarity[self.q] = not cur
        self:Update()
        UI.RefreshBrowse(true)
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("|c" .. hex .. label .. "|r", 1, 1, 1)
        GameTooltip:AddLine("Click to show or hide " .. label:lower() .. " items.", 0.8, 0.8, 0.8)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    swatches[i] = b
end

local leftHint = ns.Text(left, "GameFontDisableSmall")
leftHint:SetPoint("BOTTOMLEFT", 12, 10)
leftHint:SetPoint("RIGHT", -12, 0)
if leftHint.SetWordWrap then leftHint:SetWordWrap(true) end
leftHint:SetText("Tip: shift-click any item icon to link it in chat.")

function UI.RefreshLeft()
    local shown = 0
    for _, r in ipairs(catRows) do
        local n = DB.CategoryCount(r.key)
        -- categories with nothing in them are left out (once the item list is built)
        local visible = not DB.ready or n > 0 or r.key == "all"
        r:SetShown(visible)
        if visible then
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 8, -64 - shown * 18)
            shown = shown + 1
        end
        r.count:SetText(DB.ready and (BreakUpLargeNumbers and BreakUpLargeNumbers(n) or n) or "...")
        r.sel:SetShown(UI.mode ~= "home" and UI.browseKey == r.key and not UI.query)
    end
    for _, b in ipairs(swatches) do b:Update() end
end

local searchToken = 0
search:SetScript("OnTextChanged", function(self, userInput)
    local text = self:GetText()
    self.placeholder:SetShown(text == "")
    if not userInput then return end
    searchToken = searchToken + 1
    local token = searchToken
    C_Timer.After(0.25, function()
        if token == searchToken then UI.Search(self:GetText()) end
    end)
end)
search:SetScript("OnEnterPressed", function(self)
    UI.Search(self:GetText())
    self:ClearFocus()
end)

-- Right: item details and mob table
local RW = W - LW - 30
local right = ns.Panel(find)
right:SetPoint("TOPLEFT", left, "TOPRIGHT", 10, 0)
right:SetSize(RW, BODY_H - 10)


local detail = CreateFrame("Frame", nil, right)
detail:SetAllPoints()
detail:Hide()

local itemIcon = ns.Icon(detail, 40)
itemIcon:SetPoint("TOPLEFT", 12, -12)
itemIcon:EnableMouse(true)
itemIcon:SetScript("OnEnter", function(self)
    if not UI.selectedItem then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. UI.selectedItem)
    GameTooltip:AddLine("Shift-click to link in chat", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
itemIcon:SetScript("OnLeave", function() GameTooltip:Hide() end)
itemIcon:SetScript("OnMouseUp", function() if UI.selectedItem then ns.ItemClick(UI.selectedItem) end end)

local itemName = ns.Text(detail, "GameFontNormalLarge")
itemName:SetPoint("TOPLEFT", itemIcon, "TOPRIGHT", 10, -2)
itemName:SetPoint("RIGHT", -236, 0)

local itemSub = ns.Text(detail, "GameFontHighlightSmall")
itemSub:SetPoint("TOPLEFT", itemName, "BOTTOMLEFT", 0, -6)
itemSub:SetPoint("RIGHT", -236, 0)

local farmBtn = ns.Button(detail, "Track this", 120, 28, function()
    local id = UI.selectedItem
    if not id then return end
    if ns.IsTracked(id) then
        ns.Untrack(id)
    else
        ns.Track(id)
        if ns.IsTracked(id) then
            ns.db.hud.shown = true
            ns.Fire("hud")
        end
    end
end, "accent")
farmBtn:SetPoint("TOPRIGHT", -12, -18)
farmBtn.tip = { "Track this item", "Follows the item in the tracker: bag count, session gains, goal, kills since the last drop and your odds.",
    "You can track up to " .. ns.MAX_TRACKED .. " items at once - see the Tracked tab. Click again to stop tracking it." }

local bookBtn = ns.Button(detail, "Bookmark", 92, 28, function()
    if UI.selectedItem then ns.ToggleBookmark(UI.selectedItem) end
end)
bookBtn:SetPoint("RIGHT", farmBtn, "LEFT", -6, 0)
bookBtn.tip = { "Bookmark", "Saves the item to your Bookmarks tab, so you can find it again without tracking it.", "Click again to remove the bookmark." }

-- Row with "kills since drop" and "goal" (only for the tracked item)
local sinceFind = ns.NumberBox(detail, {
    label = "Kills since drop:", width = 250, boxWidth = 52,
    get = function() return (ns.TargetOdds(UI.selectedItem)) end,
    set = function(v) ns.SetSinceDrop(v, UI.selectedItem) end,
    extra = function()
        local _, p = ns.TargetOdds(UI.selectedItem)
        if not p then return "" end
        local col = p < 0.6 and "ffffffff" or p < 0.9 and "ffffd100" or "ffff6060"
        return ns.Color(G, "odds ") .. ns.Color(col, string.format("%d%%", math.floor(p * 100 + 0.5)))
    end,
    tip = { "Kills since last drop", "Type a number and press Enter to correct it. Escape cancels.",
        "Resets to 0 by itself when the item drops. \"Odds\" is the chance you'd have seen a drop by now." },
})
sinceFind:SetPoint("TOPLEFT", 12, -60)

local goalFind = ns.NumberBox(detail, {
    label = "Goal:", width = 200, boxWidth = 52, placeholder = "none",
    get = function() return ns.GetGoal(UI.selectedItem) end,
    set = function(v) ns.SetGoal(UI.selectedItem, v) end,
    extra = function()
        local goal = ns.GetGoal(UI.selectedItem)
        if not goal then return ns.Color(G, "in bags") end
        local have = ns.GetItemCount(UI.selectedItem)
        return ns.Color(have >= goal and GREEN or "ffffffff", have .. " / " .. goal)
    end,
    tip = { "Farming goal", "How many you want in your bags. The tracker shows a progress bar and tells you when you get there.", "Empty or 0 removes the goal." },
})
goalFind:SetPoint("TOPLEFT", 268, -60)

local sinceHint = ns.Text(detail, "GameFontDisableSmall")
sinceHint:SetPoint("TOPLEFT", 12, -65)
sinceHint:SetText("Click \"Track this\" for kills since the last drop, odds and a farming goal.")

-- Table columns: key, label, x, width, justify
local COLS = {
    { "name",  "Monster",    8,   172, "LEFT" },
    { "zone",  "Zone",       184, 110, "LEFT" },
    { "rate",  "Drop",       296, 56,  "RIGHT" },
    { "yours", "Yours",      356, 58,  "RIGHT" },
    { "kills", "Kills",      418, 58,  "RIGHT" },
    { "avg",   "Avg",        480, 36,  "RIGHT" },
}

local headerRow = CreateFrame("Frame", nil, detail)
headerRow:SetPoint("TOPLEFT", 6, -114)
headerRow:SetSize(RW - 12, 20)
local hbg = headerRow:CreateTexture(nil, "BACKGROUND")
hbg:SetAllPoints()
hbg:SetColorTexture(1, 1, 1, 0.05)

local HEADER_TIPS = {
    rate = { "Drop", "Drop chance per kill. |cffffd100Gold|r = measured on WoW Forever, |cffd8d8d8grey|r = Classic database rate (not yet measured on Forever), |cff55dd88green|r = seen by you, not in the database." },
    yours = { "Yours", "Your own measured rate: corpses that had this item / corpses you looted." },
    kills = { "Kills", "Your lifetime kills. Click a number to change it." },
    avg = { "Avg", "Average number of kills per drop." },
}

local headerBtns = {}
for _, col in ipairs(COLS) do
    local key, label, x, w, j = unpack(col)
    local b = CreateFrame("Button", nil, headerRow)
    b:SetPoint("LEFT", x, 0)
    b:SetSize(w, 20)
    b.text = ns.Text(b, "GameFontNormalSmall", j)
    b.text:SetAllPoints()
    b.text:SetText(label)
    b.key = key == "avg" and "rate" or key
    b.tip = HEADER_TIPS[key]
    b:SetScript("OnClick", function(self)
        ns.db.ui.sort = self.key
        UI.RefreshDetail()
    end)
    b:SetScript("OnEnter", function(self)
        self.text:SetTextColor(1, 1, 1)
        if self.tip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.tip[1], 1, 1, 1)
            GameTooltip:AddLine(self.tip[2], nil, nil, nil, true)
            GameTooltip:AddLine("Click to sort.", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide(); UI.ColorHeaders() end)
    headerBtns[#headerBtns + 1] = b
end

local function ObservedRate(npc, id)
    local d, c = ns.Observed(npc, id)
    if c == 0 then return nil, d, c end
    return d / c * 100, d, c
end

local function SortDrops(list, id)
    local key = ns.db.ui.sort or "rate"
    local cache = {}
    if key == "yours" then
        for _, r in ipairs(list) do cache[r] = ObservedRate(r.creatureId, id) or -1 end
    end
    table.sort(list, function(a, b)
        if key == "name" then return a.name < b.name end
        if key == "zone" then
            local za, zb = ns.ZoneLabel(a) or "~", ns.ZoneLabel(b) or "~"
            if za ~= zb then return za < zb end
            return a.rate > b.rate
        end
        if key == "kills" then
            local ka, kb = ns.GetKills(a.creatureId), ns.GetKills(b.creatureId)
            if ka ~= kb then return ka > kb end
            return a.rate > b.rate
        end
        if key == "yours" then
            if cache[a] ~= cache[b] then return cache[a] > cache[b] end
            return a.rate > b.rate
        end
        if a.rate ~= b.rate then return a.rate > b.rate end
        return a.name < b.name
    end)
end

local function MobTooltip(self)
    local d = self.data
    if not d then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local rank = RANK[d.rank]
    GameTooltip:SetText(d.name .. (rank and ("  |c" .. rank[2] .. rank[1] .. "|r") or ""), 1, 1, 1)
    local lvl = d.minLevel == d.maxLevel and tostring(d.minLevel) or (d.minLevel .. "-" .. d.maxLevel)
    GameTooltip:AddLine("Level " .. lvl, 0.8, 0.8, 0.8)
    local per = d.skinning and "skins" or "kills"
    if d.rate > 0 then
        GameTooltip:AddLine(string.format("%s: %s  (about 1 in %d %s)", d.skinning and "Skinning chance" or "Drop chance",
            ns.FormatRate(d.rate), math.ceil(100 / d.rate), per), 1, 0.82, 0)
    else
        GameTooltip:AddLine("Drop chance unknown (new WoW Forever drop)", 0.7, 0.7, 0.7)
    end
    if d.discovered then
        GameTooltip:AddLine(string.format("Seen by you: dropped from %d of the %d corpses you looted.", d.seen or 0, d.corpses or 0), 0.33, 0.87, 0.53, true)
        GameTooltip:AddLine("This drop isn't in the database - PlunderLog added it from your own loot.", 0.7, 0.7, 0.7, true)
    elseif d.measured then
        GameTooltip:AddLine(string.format("Source: measured on WoW Forever (%d %s)", d.measured,
            d.skinning and "skinned corpses" or "looted corpses"), 0.4, 0.9, 0.5)
    elseif d.rate > 0 then
        GameTooltip:AddLine("Source: Classic database - not yet measured on WoW Forever", 0.7, 0.7, 0.7, true)
    end
    if d.skinning then GameTooltip:AddLine("Comes from skinning the corpse, not from its loot.", 0.8, 0.8, 0.8, true) end
    local yours, dropped, corpses = ObservedRate(d.creatureId, UI.selectedItem)
    if yours then
        GameTooltip:AddLine(string.format("Your rate: %s  (%d drop%s in %d corpses)", ns.FormatRate(yours, "0%"),
            dropped, dropped == 1 and "" or "s", corpses), 0.91, 0.69, 0.30)
        if corpses < 20 then GameTooltip:AddLine("Still a small sample - this gets accurate after more kills.", 0.6, 0.6, 0.6, true) end
    end
    if d.isQuest then GameTooltip:AddLine("Quest item: only drops while you're on the quest.", 1, 0.5, 0.25, true) end
    if d.zones and #d.zones > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Where to find it:", 1, 1, 1)
        for i, z in ipairs(d.zones) do
            if i > 6 then break end
            local zn = ns.DB.ZoneName(z) or "Unknown zone"
            if z[2] and z[3] then
                GameTooltip:AddDoubleLine(zn, string.format("%.0f, %.0f", z[2], z[3]), 0.8, 0.8, 0.8, 0.6, 0.6, 0.6)
            else
                GameTooltip:AddLine(zn, 0.8, 0.8, 0.8)
            end
        end
    end
    if ns.FT.GetCapturedLocations then
        local ok, caps = pcall(ns.FT.GetCapturedLocations, d.creatureId)
        if ok and caps and #caps > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Where you've met it:", 1, 1, 1)
            for i, loc in ipairs(caps) do
                if i > 4 then break end
                GameTooltip:AddDoubleLine(ns.FT.FormatCapturedLocation(loc), (loc.count or 1) .. "x", 0.8, 0.8, 0.8, 0.6, 0.6, 0.6)
            end
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Your kills: " .. ns.GetKills(d.creatureId) .. "   (click the number to change it)", 0.33, 0.87, 0.53)
    if ns.MapHint then
        local hint, ok = ns.MapHint(d.creatureId)
        GameTooltip:AddLine(hint, ok and 0.91 or 0.6, ok and 0.69 or 0.6, ok and 0.30 or 0.6, true)
    end
    GameTooltip:Show()
end

local mobList = ns.List(detail, RW - 12, BODY_H - 10 - 138 - 30, 24,
    function(list)
        local r = ns.RowButton(list)
        r.cols = {}
        for _, col in ipairs(COLS) do
            local key, _, x, w, j = unpack(col)
            if key ~= "kills" then
                local t = ns.Text(r, "GameFontHighlightSmall", j)
                t:SetPoint("LEFT", x, 0)
                t:SetWidth(w)
                r.cols[key] = t
            end
        end
        local kx, kw = COLS[5][3], COLS[5][4]
        local kb = CreateFrame("Button", nil, r, ns.BD)
        kb:SetPoint("LEFT", kx + 12, 0)
        kb:SetSize(kw - 12, 18)
        ns.SetBackdrop(kb, { 1, 1, 1, 0.04 }, { 1, 1, 1, 0.08 })
        kb.text = ns.Text(kb, "GameFontHighlightSmall", "RIGHT")
        kb.text:SetPoint("RIGHT", -5, 0)
        kb:SetScript("OnClick", function(self) EditKills(self:GetParent().data.creatureId) end)
        kb:SetScript("OnEnter", function(self)
            self:SetBackdropBorderColor(unpack(C.hover))
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText("Click to set your kill count", 1, 1, 1)
            GameTooltip:Show()
        end)
        kb:SetScript("OnLeave", function(self)
            self:SetBackdropBorderColor(1, 1, 1, 0.08)
            GameTooltip:Hide()
        end)
        r.killBtn = kb
        r:SetScript("OnClick", function(self)
            if self.data and ns.ShowMobOnMap then ns.ShowMobOnMap(self.data.creatureId, self.data) end
        end)
        r:SetScript("OnEnter", MobTooltip)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        return r
    end,
    function(r, d)
        r.data = d
        local rank = RANK[d.rank]
        local lvl = d.minLevel == d.maxLevel and tostring(d.minLevel) or (d.minLevel .. "-" .. d.maxLevel)
        r.cols.name:SetText("|c" .. (rank and rank[2] or "ffffffff") .. d.name .. "|r " .. ns.Color(G, lvl) ..
            (d.skinning and ns.Color("ffb08850", " skinning") or "") ..
            (d.discovered and ns.Color(GREEN, " seen by you") or ""))
        local zone = ns.ZoneLabel(d)
        r.cols.zone:SetText(zone and ns.Color("ffcccccc", zone) or ns.Color(G, "unknown"))
        if d.rate > 0 then
            -- Gold = measured on WoW Forever, light grey = Classic database rate
            r.cols.rate:SetText(ns.Color(d.isQuest and "ffff8040" or (d.discovered and GREEN) or (d.measured and GOLD or "ffd8d8d8"), ns.FormatRate(d.rate)))
            r.cols.avg:SetText(ns.Color("ffcccccc", "~" .. math.ceil(100 / d.rate)))
        else
            r.cols.rate:SetText(ns.Color(G, "?"))
            r.cols.avg:SetText(ns.Color(G, "-"))
        end
        local yours, _, corpses = ObservedRate(d.creatureId, UI.selectedItem)
        if yours then
            local txt = ns.FormatRate(yours, "0%")
            r.cols.yours:SetText(ns.Color(corpses >= 20 and BRAND or G, txt))
        else
            r.cols.yours:SetText(ns.Color(G, "-"))
        end
        local k = ns.GetKills(d.creatureId)
        r.killBtn.text:SetText(k > 0 and ns.Color("ffffffff", k) or ns.Color(G, "0"))
        r.sel:SetShown(ns.db.lastMob == d.creatureId)
    end)
mobList:SetPoint("TOPLEFT", headerRow, "BOTTOMLEFT", 0, -2)
mobList.emptyText = "No monster is known to drop this item.\nIt may be crafted, sold by a vendor, a quest reward or come from a container."

----------------------------------------------------------------
-- Item page sub-views: "Who drops it" / "My sessions"
----------------------------------------------------------------
UI.itemView = "mobs"
local viewMobs = ns.Button(detail, "Who drops it", 130, 22, function() UI.itemView = "mobs"; UI.RefreshDetail(true) end)
viewMobs:SetPoint("TOPLEFT", 8, -88)
local viewSess = ns.Button(detail, "My sessions", 130, 22, function() UI.itemView = "sessions"; UI.RefreshDetail(true) end)
viewSess:SetPoint("LEFT", viewMobs, "RIGHT", 4, 0)
viewSess.tip = { "My sessions", "Every farming session in which you tracked this item - including after you reset." }

local sessView = CreateFrame("Frame", nil, detail)
sessView:SetPoint("TOPLEFT", 6, -114)
sessView:SetSize(RW - 12, BODY_H - 10 - 114 - 30)
sessView:Hide()

local sumText = ns.Text(sessView, "GameFontHighlightSmall")
sumText:SetPoint("TOPLEFT", 4, -2)
sumText:SetPoint("RIGHT", -4, 0)

local SCOLS = {
    { "date",  "Session",    6,   104, "LEFT" },
    { "time",  "Time",       112, 54,  "RIGHT" },
    { "kills", "Kills",      170, 50,  "RIGHT" },
    { "drops", "Looted",     224, 50,  "RIGHT" },
    { "rate",  "Drop rate",  278, 72,  "RIGHT" },
    { "dph",   "Per hour",   354, 58,  "RIGHT" },
    { "value", "Value",      416, 100, "RIGHT" },
}
local sHeader = CreateFrame("Frame", nil, sessView)
sHeader:SetPoint("TOPLEFT", 0, -20)
sHeader:SetSize(RW - 12, 20)
local shbg = sHeader:CreateTexture(nil, "BACKGROUND")
shbg:SetAllPoints()
shbg:SetColorTexture(1, 1, 1, 0.05)
for _, col in ipairs(SCOLS) do
    local _, label, x, w, j = unpack(col)
    local t = ns.Text(sHeader, "GameFontNormalSmall", j)
    t:SetPoint("LEFT", x, 0)
    t:SetWidth(w)
    t:SetText(label)
end

local function SessionTooltip(self)
    local d = self.data
    if not d then return end
    local rec = d.rec
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(d.live and "Current session" or ("Session of " .. ns.FormatDate(d.startedAt)), 1, 1, 1)
    local st = d.stats
    GameTooltip:AddDoubleLine("Time tracking this item", ns.FormatDuration(st.time), 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Kills of monsters that drop it", st.kills, 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Dropped from", st.dropEvents .. (st.dropEvents == 1 and " corpse" or " corpses"), 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Looted", st.drops, 0.8, 0.8, 0.8, 1, 1, 1)
    if rec then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Whole session", 0.91, 0.69, 0.30)
        GameTooltip:AddDoubleLine("Length", ns.FormatDuration(rec.elapsed), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("Kills / items", rec.kills .. " / " .. rec.items, 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("Gold + loot value", ns.FormatMoney((rec.money or 0) + (rec.market or 0), true), 0.8, 0.8, 0.8)
        if rec.loot and #rec.loot > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Best loot", 0.91, 0.69, 0.30)
            for i, l in ipairs(rec.loot) do
                if i > 6 then break end
                GameTooltip:AddDoubleLine(ns.ColoredItemName(l.id) .. ns.Color(G, " x" .. l.count), ns.FormatMoney(l.each * l.count, true))
            end
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click to open this session.  Right-click to delete it.", 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

StaticPopupDialogs["PLUNDERLOG_DELETE_SESSION"] = {
    text = "Delete the session of %s from your history?\n\nThis can't be undone.",
    button1 = YES or "Yes", button2 = NO or "No",
    timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function(self, rec) ns.DeleteHistory(rec) end,
}
function UI.ConfirmDeleteSession(rec)
    StaticPopup_Show("PLUNDERLOG_DELETE_SESSION", ns.FormatDate(rec.startedAt), nil, rec)
end

local sessList = ns.List(sessView, RW - 12, BODY_H - 10 - 114 - 30 - 44, 22,
    function(list)
        local r = ns.RowButton(list)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.cols = {}
        for _, col in ipairs(SCOLS) do
            local key, _, x, w, j = unpack(col)
            local t = ns.Text(r, "GameFontHighlightSmall", j)
            t:SetPoint("LEFT", x, 0)
            t:SetWidth(w)
            r.cols[key] = t
        end
        r:SetScript("OnEnter", SessionTooltip)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self, button)
            local d = self.data
            if not d then return end
            if button == "RightButton" then
                if d.rec then UI.ConfirmDeleteSession(d.rec) end
            elseif d.rec then
                UI.OpenSession(d.rec)
            else
                ns.ShowMain("session")
            end
        end)
        return r
    end,
    function(r, d)
        r.data = d
        local st = d.stats
        r.cols.date:SetText(d.live and ns.Color(GREEN, "Now") .. ns.Color(G, "  " .. ns.FormatDate(d.startedAt)) or ns.FormatDate(d.startedAt))
        r.cols.time:SetText(ns.FormatDuration(st.time))
        r.cols.kills:SetText(st.kills)
        r.cols.drops:SetText(st.drops > 0 and ns.Color(GREEN, st.drops) or ns.Color(G, "0"))
        r.cols.rate:SetText(st.kills > 0 and ns.Color(BRAND, ns.FormatRate(st.dropEvents / st.kills * 100, "0%")) or ns.Color(G, "-"))
        local dph = ns.PerHour(st.drops, st.time)
        r.cols.dph:SetText(dph and string.format("%.1f", dph) or ns.Color(G, "-"))
        local vendor, ah = ns.ItemPrices(nil, UI.selectedItem)
        local each = ah or vendor or 0
        r.cols.value:SetText(each > 0 and st.drops > 0 and ns.FormatMoney(each * st.drops, true) or ns.Color(G, "-"))
    end)
sessList:SetPoint("TOPLEFT", sHeader, "BOTTOMLEFT", 0, -2)
sessList.emptyText = "No sessions with this item yet.\nClick \"Track this\" and start farming - every session is saved when you reset."

function UI.RefreshItemSessions(id, resetScroll)
    local list = ns.ItemSessions(id)
    local T = { time = 0, kills = 0, drops = 0, ev = 0 }
    for _, d in ipairs(list) do
        T.time = T.time + d.stats.time; T.kills = T.kills + d.stats.kills
        T.drops = T.drops + d.stats.drops; T.ev = T.ev + d.stats.dropEvents
    end
    if #list > 0 then
        sumText:SetText(ns.Color(G, #list .. (#list == 1 and " session   " or " sessions   ")) ..
            ns.Color("ffffffff", ns.FormatDuration(T.time)) .. ns.Color(G, "   kills ") .. ns.Color("ffffffff", T.kills) ..
            ns.Color(G, "   looted ") .. ns.Color(GREEN, T.drops) ..
            (T.kills > 0 and (ns.Color(G, "   overall ") .. ns.Color(BRAND, ns.FormatRate(T.ev / T.kills * 100, "0%"))) or "") ..
            (T.ev > 0 and ns.Color(G, string.format("   ~%d kills per drop", math.floor(T.kills / T.ev + 0.5))) or ""))
    else
        sumText:SetText("")
    end
    viewSess:SetLabel("My sessions (" .. #list .. ")")
    sessList:SetData(list, not resetScroll)
end

local footnote = ns.Text(detail, "GameFontDisableSmall")
footnote:SetPoint("BOTTOMLEFT", 10, 8)
footnote:SetPoint("RIGHT", -10, 0)
footnote:SetText("Drop = database rate.  Yours = your own rate.  Hover a monster for where to find it.")

----------------------------------------------------------------
-- Home and browse views (right panel)
----------------------------------------------------------------
UI.mode = "home"
UI.browseKey = "all"
local CARD_COLS = 3
local CARD_W = math.floor((RW - 24 - (CARD_COLS - 1) * 6) / CARD_COLS)
local CARD_H = 44

local function QualityRGB(q)
    local hex = ns.QualityHex(q)
    return tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255
end

local function ItemCard(parent)
    local c = CreateFrame("Button", nil, parent, ns.BD)
    c:SetSize(CARD_W, CARD_H - 4)
    ns.SetBackdrop(c, { 0.07, 0.06, 0.05, 0.9 }, { 0.35, 0.3, 0.22, 1 })
    local hl = c:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
    hl:SetColorTexture(C.amber[1], C.amber[2], C.amber[3], 0.12)
    c.icon = ns.Icon(c, 30)
    c.icon:SetPoint("LEFT", 6, 0)
    c.name = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 7, -1)
    c.name:SetPoint("RIGHT", -6, 0)
    c.name:SetJustifyH("LEFT")
    if c.name.SetWordWrap then c.name:SetWordWrap(true) end
    if c.name.SetMaxLines then c.name:SetMaxLines(2) end
    c.sub = ns.Text(c, "GameFontDisableSmall")
    c.sub:SetPoint("BOTTOMLEFT", c.icon, "BOTTOMRIGHT", 7, 0)
    c.sub:SetPoint("RIGHT", -6, 0)
    c:SetScript("OnClick", function(self)
        if ns.ItemClick(self.itemId) then return end
        UI.SelectItem(self.itemId)
    end)
    c:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(unpack(C.hover))
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink("item:" .. self.itemId)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click: see who drops it", 0.91, 0.69, 0.30)
        GameTooltip:AddLine("Shift-click: link in chat", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(self.br, self.bg, self.bb, 0.8)
        GameTooltip:Hide()
    end)
    function c:SetItem(id)
        self.itemId = id
        self.quality = ns.ItemQuality(id)
        self.icon:SetIcon(ns.ItemIcon(id))
        self.name:SetText(ns.ColoredItemName(id))
        local r, g, b = QualityRGB(self.quality)
        self.br, self.bg, self.bb = r * 0.7, g * 0.7, b * 0.7
        self:SetBackdropBorderColor(self.br, self.bg, self.bb, 0.8)
        local extra = {}
        if ns.IsTracked(id) then extra[#extra + 1] = ns.Color(BRAND, "tracking") end
        local have = ns.GetItemCount(id)
        if have > 0 then extra[#extra + 1] = ns.Color(G, "in bags " .. have) end
        if #extra == 0 and ns.db.discoveredItems[id] then extra[1] = ns.Color(GREEN, "seen by you") end
        if #extra == 0 then
            local cat = DB.CATEGORY_BY_KEY[DB.catOf[id] or ""]
            extra[1] = ns.Color(G, cat and cat.label or "")
        end
        self.sub:SetText(table.concat(extra, ns.Color(G, "  -  ")))
    end
    return c
end

-- HOME --------------------------------------------------------
local home = CreateFrame("Frame", nil, right)
home:SetAllPoints()

local homeTitle = home:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
homeTitle:SetPoint("TOPLEFT", 18, -16)
homeTitle:SetText("What are you farming today?")
local dataDate = ns.Text(home, "GameFontDisableSmall", "RIGHT")
dataDate:SetPoint("BOTTOMRIGHT", -14, 10)
do
    local info = DB.Info or {}
    if info.built then
        dataDate:SetText(string.format("Forever drop data: %s  -  %s kills measured", date("%d %b %Y", info.built),
            BreakUpLargeNumbers and BreakUpLargeNumbers(info.kills or 0) or (info.kills or 0)))
    end
end
local generalBtn = ns.Button(home, "Start general farming", 170, 24, function()
    if ns.db.session.active and ns.db.hud.view == "general" then UI.ShowPage("session") else ns.StartGeneralSession() end
end, "accent")
generalBtn:SetPoint("TOPRIGHT", -16, -12)
generalBtn.tip = { "General farming", "Not after one item? Start a session and the tracker shows your whole farm: kills, loot, gold per hour and your best finds.",
    "Track an item any time to follow it too (also /plog farm)." }
UI.generalBtn = generalBtn

local homeSub = ns.Text(home, "GameFontHighlightSmall")
homeSub:SetPoint("TOPLEFT", homeTitle, "BOTTOMLEFT", 0, -5)
homeSub:SetText(ns.Color(G, "Pick a category, search on the left, or shift-click any item you own."))

local TILE_COLS = 4
local TILE_W = math.floor((RW - 36 - (TILE_COLS - 1) * 6) / TILE_COLS)
local TILE_H = 52
local tiles = {}
for i, cat in ipairs(DB.CATEGORIES) do
    local t = CreateFrame("Button", nil, home, ns.BD)
    t:SetSize(TILE_W, TILE_H)
    local col, row = (i - 1) % TILE_COLS, math.floor((i - 1) / TILE_COLS)
    t:SetPoint("TOPLEFT", 18 + col * (TILE_W + 6), -62 - row * (TILE_H + 6))
    ns.SetBackdrop(t, { 0.08, 0.065, 0.045, 0.95 }, { 0.5, 0.42, 0.28, 1 })
    local hl = t:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", 4, -4); hl:SetPoint("BOTTOMRIGHT", -4, 4)
    hl:SetColorTexture(C.amber[1], C.amber[2], C.amber[3], 0.15)
    t.icon = ns.Icon(t, 32)
    t.icon:SetPoint("LEFT", 8, 0)
    t.icon:SetIcon(cat.icon)
    t.label = ns.Text(t, "GameFontNormalSmall")
    t.label:SetPoint("TOPLEFT", t.icon, "TOPRIGHT", 8, -2)
    t.label:SetPoint("RIGHT", -6, 0)
    t.label:SetText(cat.label)
    t.count = ns.Text(t, "GameFontDisableSmall")
    t.count:SetPoint("BOTTOMLEFT", t.icon, "BOTTOMRIGHT", 8, 2)
    t.key = cat.key
    t:SetScript("OnClick", function(self) UI.Browse(self.key) end)
    t:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(unpack(C.hover)) end)
    t:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(0.5, 0.42, 0.28, 1) end)
    tiles[i] = t
end

local recentTop = -62 - math.ceil(#DB.CATEGORIES / TILE_COLS) * (TILE_H + 6) - 10
local recentTitle = ns.Text(home, "GameFontNormalSmall")
recentTitle:SetPoint("TOPLEFT", 18, recentTop)
recentTitle:SetText("Recently tracked")
local recentLine = ns.Divider(home, 0.3)
recentLine:SetPoint("TOPLEFT", 18, recentTop - 14)
recentLine:SetPoint("TOPRIGHT", -18, recentTop - 14)
local recentEmpty = ns.Text(home, "GameFontDisableSmall")
recentEmpty:SetPoint("TOPLEFT", 18, recentTop - 26)
recentEmpty:SetText("Items you track show up here for quick access.")
local recentIcons = {}
for i = 1, 12 do
    local b = ns.Icon(home, 34)
    b:SetPoint("TOPLEFT", 18 + (i - 1) * 40, recentTop - 22)
    b:EnableMouse(true)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetHyperlink("item:" .. self.itemId)
        GameTooltip:AddLine("Click: see who drops it   Shift-click: link", 0.91, 0.69, 0.30)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:SetScript("OnMouseUp", function(self) if not ns.ItemClick(self.itemId) then UI.SelectItem(self.itemId) end end)
    b:Hide()
    recentIcons[i] = b
end

function UI.RefreshHome()
    if ns.db.session.active and ns.db.hud.view == "general" then
        generalBtn:SetLabel("Farming - open session"); generalBtn:SetStyle(nil)
    else
        generalBtn:SetLabel("Start general farming"); generalBtn:SetStyle("accent")
    end
    local shown = 0
    for _, t in ipairs(tiles) do
        local n = DB.CategoryCount(t.key)
        local visible = not DB.ready or n > 0 or t.key == "all"
        t:SetShown(visible)
        if visible then
            local col, row = shown % TILE_COLS, math.floor(shown / TILE_COLS)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", 18 + col * (TILE_W + 6), -62 - row * (TILE_H + 6))
            shown = shown + 1
        end
        t.count:SetText(DB.ready and ((BreakUpLargeNumbers and BreakUpLargeNumbers(n) or n) .. " items") or "loading...")
    end
    local recent = ns.db.recent or {}
    for i, b in ipairs(recentIcons) do
        local id = recent[i]
        if id then b.itemId = id; b:SetIcon(ns.ItemIcon(id)); b:Show() else b:Hide() end
    end
    recentEmpty:SetShown(#recent == 0)
end

-- BROWSE ------------------------------------------------------
local browse = CreateFrame("Frame", nil, right)
browse:SetAllPoints()
browse:Hide()

local homeBtn = ns.Button(browse, "< Home", 70, 22, function() UI.ShowMode("home") end)
homeBtn:SetPoint("TOPLEFT", 12, -12)
local browseIcon = ns.Icon(browse, 26)
browseIcon:SetPoint("LEFT", homeBtn, "RIGHT", 10, 0)
local browseTitle = browse:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
browseTitle:SetPoint("LEFT", browseIcon, "RIGHT", 8, 6)
local browseSub = ns.Text(browse, "GameFontHighlightSmall")
browseSub:SetPoint("TOPLEFT", browseTitle, "BOTTOMLEFT", 0, -2)

local SORTS = { { "rarity", "Rarity" }, { "name", "Name" } }
local sortBtn = ns.Button(browse, "Sort: Rarity", 110, 22, function()
    ns.db.ui.browseSort = (ns.db.ui.browseSort == "name") and "rarity" or "name"
    UI.RefreshBrowse(true)
end)
sortBtn:SetPoint("TOPRIGHT", -12, -12)
sortBtn.tip = { "Sort", "Rarity: best quality first.  Name: A to Z." }

local browseLine = ns.Divider(browse, 0.3)
browseLine:SetPoint("TOPLEFT", 12, -46)
browseLine:SetPoint("TOPRIGHT", -12, -46)

local grid = ns.List(browse, RW - 16, BODY_H - 10 - 56 - 10, CARD_H,
    function(list)
        local row = CreateFrame("Frame", nil, list)
        row.noStripe = true
        row.cards = {}
        for c = 1, CARD_COLS do
            local card = ItemCard(row)
            card:SetPoint("TOPLEFT", (c - 1) * (CARD_W + 6), -2)
            row.cards[c] = card
        end
        return row
    end,
    function(row, items)
        for c = 1, CARD_COLS do
            local id = items[c]
            if id then row.cards[c]:SetItem(id); row.cards[c]:Show() else row.cards[c]:Hide() end
        end
    end)
grid:SetPoint("TOPLEFT", 10, -54)

local function Sorted(ids)
    local out = {}
    for _, id in ipairs(ids) do
        local d = DB.Items[id]
        local q = d and d[2] or 1
        if ns.db.ui.rarity[q] ~= false then out[#out + 1] = id end
    end
    local byName = ns.db.ui.browseSort == "name"
    table.sort(out, function(a, b)
        local da, db_ = DB.Items[a], DB.Items[b]
        local na, nb = da and da[1] or "", db_ and db_[1] or ""
        if not byName then
            local qa, qb = da and da[2] or 1, db_ and db_[2] or 1
            if qa ~= qb then return qa > qb end
        end
        if na ~= nb then return na < nb end
        return a < b
    end)
    return out
end

local function Rows(ids)
    local rows = {}
    for i = 1, #ids, CARD_COLS do
        local r = {}
        for c = 0, CARD_COLS - 1 do r[c + 1] = ids[i + c] end
        rows[#rows + 1] = r
    end
    return rows
end

function UI.RefreshBrowse(resetScroll)
    UI.RefreshLeft()
    if UI.mode ~= "browse" then return end
    sortBtn:SetLabel("Sort: " .. (ns.db.ui.browseSort == "name" and "Name" or "Rarity"))
    local ids
    if UI.query then
        browseIcon:SetIcon("Interface\\Icons\\INV_Misc_Spyglass_02")
        browseTitle:SetText("\"" .. UI.query .. "\"")
        local linkId = UI.query:match("item:(%d+)")
        ids = linkId and { tonumber(linkId) } or ((#UI.query >= 2) and DB.FindItemsByName(UI.query) or {})
    else
        local cat = DB.CATEGORY_BY_KEY[UI.browseKey] or DB.CATEGORIES[1]
        browseIcon:SetIcon(cat.icon)
        browseTitle:SetText(cat.label)
        if not DB.ready then
            browseSub:SetText(ns.Color(G, "Building the item index..."))
            grid.emptyText = ""
            grid:SetData({})
            DB.BuildBrowseIndex(function() UI.RefreshBrowse(true) end)
            return
        end
        ids = DB.byCat[cat.key] or {}
    end
    local shown = Sorted(ids)
    if #shown > 1500 then
        local cut = {}
        for i = 1, 1500 do cut[i] = shown[i] end
        browseSub:SetText(ns.Color(G, "Showing 1,500 of " .. #shown .. " items - narrow it down with search or rarity"))
        shown = cut
    else
        local hidden = #ids - #shown
        browseSub:SetText(ns.Color(G, #shown .. (#shown == 1 and " item" or " items") ..
            (hidden > 0 and ("  (" .. hidden .. " hidden by rarity filter)") or "")))
    end
    grid.emptyText = UI.query and ((#UI.query < 2) and "Type at least 2 letters." or "Nothing matches - check the rarity filter or the spelling.")
        or "No items here with the current rarity filter."
    grid:SetData(Rows(shown), not resetScroll)
end

function UI.Browse(key)
    UI.query = nil
    UI.browseKey = key or "all"
    search:SetText("")
    search.placeholder:Show()
    UI.ShowMode("browse")
    UI.RefreshBrowse(true)
end

function UI.Search(text)
    text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then UI.query = nil; UI.ShowMode("home"); return end
    UI.query = text
    UI.ShowMode("browse")
    UI.RefreshBrowse(true)
end

-- Back button on the item page
local backBtn = ns.Button(detail, "< Back", 70, 20, function()
    UI.ShowMode(UI.lastListMode or "home")
end)
backBtn:SetPoint("BOTTOMLEFT", 8, 8)
footnote:ClearAllPoints()
footnote:SetPoint("LEFT", backBtn, "RIGHT", 10, 0)
footnote:SetPoint("RIGHT", detail, "RIGHT", -10, 0)

function UI.ShowMode(mode)
    if mode ~= "detail" then UI.lastListMode = mode end
    UI.mode = mode
    home:SetShown(mode == "home")
    browse:SetShown(mode == "browse")
    detail:SetShown(mode == "detail")
    if mode == "home" then UI.RefreshHome() elseif mode == "browse" then UI.RefreshBrowse() end
    UI.RefreshLeft()
end

-- The start page: Find item tab, home view (search cleared)
function UI.GoHome()
    UI.query = nil
    search:SetText("")
    search.placeholder:Show()
    search:ClearFocus()
    UI.ShowPage("find")
    UI.ShowMode("home")
end

function ns.ShowHome()
    if not ns.db then return end
    f:Show()
    UI.GoHome()
end

function UI.SelectItem(id, view)
    if not id then return end
    UI.selectedItem = id
    UI.itemView = view or "mobs"
    UI.ShowMode("detail")
    UI.RefreshDetail(true)
end

function UI.ColorHeaders()
    local sortKey = ns.db.ui.sort or "rate"
    for _, b in ipairs(headerBtns) do
        if b.key == sortKey then b.text:SetTextColor(1, 0.82, 0) else b.text:SetTextColor(0.7, 0.7, 0.75) end
    end
end

function UI.RefreshDetail(resetScroll)
    local id = UI.selectedItem
    if not id or UI.mode ~= "detail" then return end

    itemIcon:SetIcon(ns.ItemIcon(id))
    itemName:SetText(ns.ColoredItemName(id))
    local list = {}
    for i, r in ipairs(ns.GetDrops(id)) do list[i] = r end
    SortDrops(list, id)
    itemSub:SetText("In your bags: " .. ns.Color("ffffffff", ns.GetItemCount(id)) .. "    " ..
        ns.Color(G, #list .. (#list == 1 and " monster drops it" or " monsters drop it")))

    local tracking = ns.IsTracked(id)
    farmBtn:SetLabel(tracking and "Stop tracking" or "Track this")
    farmBtn:SetStyle(tracking and "danger" or "accent")
    local marked = ns.IsBookmarked(id)
    bookBtn:SetLabel(marked and "Bookmarked" or "Bookmark")
    bookBtn:SetStyle(marked and "accent" or nil)
    sinceFind:SetShown(tracking)
    goalFind:SetShown(tracking)
    sinceHint:SetShown(not tracking)
    if tracking then sinceFind:Update(); goalFind:Update() end

    UI.ColorHeaders()
    local showMobs = UI.itemView ~= "sessions"
    headerRow:SetShown(showMobs)
    mobList:SetShown(showMobs)
    sessView:SetShown(not showMobs)
    viewMobs:SetStyle(showMobs and "accent" or nil)
    viewSess:SetStyle(showMobs and nil or "accent")
    if showMobs then mobList:SetData(list, not resetScroll) end
    UI.RefreshItemSessions(id, resetScroll)
end

UI.SetPageRefresh("find", function()
    if UI.mode == "detail" then UI.RefreshDetail()
    elseif UI.mode == "browse" then UI.RefreshBrowse()
    else UI.RefreshHome() end
    UI.RefreshLeft()
end)

----------------------------------------------------------------
-- TRACKED and BOOKMARKS tabs (filled in by Lists.lua)
----------------------------------------------------------------
UI.trackedPage = UI.NewPage("tracked", "Tracked")
UI.bookmarksPage = UI.NewPage("bookmarks", "Bookmarks")

----------------------------------------------------------------
-- SESSION PAGE
----------------------------------------------------------------
local sess = UI.NewPage("session", "Session")

local cards = {}
local cardDefs = {
    { "time",  "Time farmed" },
    { "kills", "Kills" },
    { "items", "Items looted" },
    { "money", "Gold looted" },
    { "value", "Item value" },
    { "rate",  "Gold per hour" },
}
local CARD_W = math.floor((W - 20 - (#cardDefs - 1) * 8) / #cardDefs)
for i, def in ipairs(cardDefs) do
    local c = ns.Panel(sess)
    c:SetSize(CARD_W, 56)
    c:SetPoint("TOPLEFT", 10 + (i - 1) * (CARD_W + 8), 0)
    c.label = ns.Text(c, "GameFontNormalSmall")
    c.label:SetPoint("TOPLEFT", 10, -9)
    c.label:SetText(def[2])
    c.value = ns.Text(c, "GameFontHighlightLarge")
    c.value:SetPoint("BOTTOMLEFT", 10, 10)
    c.value:SetPoint("RIGHT", -6, 0)
    c:EnableMouse(true)
    c:SetScript("OnEnter", ns.ShowTip)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cards[def[1]] = c
end
cards.value.tip = function()
    local vendor, market = ns.SessionTotals()
    local t = { "Item value", "Vendor value: " .. ns.FormatMoney(vendor) }
    if ns.HasAuctionPrices() then
        t[3] = "Auction value: " .. ns.FormatMoney(market) .. "  (Auctionator prices, vendor price where unknown)"
    elseif Auctionator then
        t[3] = "Auction prices are turned off in Settings."
    else
        t[3] = "Install Auctionator and scan the auction house to see auction prices here."
    end
    return t
end
cards.rate.tip = { "Gold per hour", "Gold looted plus item value, per hour of session time." }
cards.kills.tip = function()
    local per = ns.PerHour(ns.db.session.killsTotal, ns.SessionElapsed())
    return { "Kills", "Corpses you looted this session.", per and string.format("%.0f kills per hour", per) or nil }
end
cards.items.tip = function()
    local per = ns.PerHour(ns.db.session.itemsTotal, ns.SessionElapsed())
    return { "Items looted", "Every item picked up this session.", per and string.format("%.0f items per hour", per) or nil }
end

local startBtn = ns.Button(sess, "Start", 100, 26, function() ns.SessionToggle() end, "accent")
startBtn:SetPoint("TOPLEFT", 10, -66)
local resetBtn = ns.Button(sess, "End session", 100, 26, function() ns.EndSessionDialog() end)
resetBtn.tip = { "End session", "Save this session to your History (then start a fresh one, or stop), or delete it.", "Past sessions per item: open the item and pick \"My sessions\"." }
resetBtn:SetPoint("LEFT", startBtn, "RIGHT", 6, 0)
local statusText = ns.Text(sess, "GameFontHighlightSmall")
statusText:SetPoint("LEFT", resetBtn, "RIGHT", 14, 0)
statusText:SetPoint("RIGHT", -270, 0)

local sinceSess = ns.NumberBox(sess, {
    label = "Kills since drop:", width = 250, boxWidth = 52,
    get = function() return (ns.TargetOdds()) end,
    set = function(v) ns.SetSinceDrop(v) end,
    extra = function()
        local _, p = ns.TargetOdds()
        if not p then return "" end
        local col = p < 0.6 and "ffffffff" or p < 0.9 and "ffffd100" or "ffff6060"
        return ns.Color(G, "odds ") .. ns.Color(col, string.format("%d%%", math.floor(p * 100 + 0.5)))
    end,
    tip = { "Kills since last drop", "Type a number and press Enter to correct it. Escape cancels." },
})
sinceSess:SetPoint("TOPRIGHT", -10, -68)

-- Tracked item strip
local targetStrip = ns.Panel(sess, { 0.12, 0.10, 0.06, 1 }, { 0.45, 0.33, 0.12, 1 })
targetStrip:SetPoint("TOPLEFT", 10, -100)
targetStrip:SetSize(W - 20, 30)
local stripIcon = ns.Icon(targetStrip, 20)
stripIcon:SetPoint("LEFT", 6, 0)
stripIcon:EnableMouse(true)
stripIcon:SetScript("OnEnter", function(self)
    if not ns.db.target then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. ns.db.target)
    GameTooltip:AddLine("Shift-click to link in chat", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
stripIcon:SetScript("OnLeave", function() GameTooltip:Hide() end)
stripIcon:SetScript("OnMouseUp", function()
    local id = ns.db.target
    if not id or ns.ItemClick(id) then return end
    UI.ShowPage("find"); UI.SelectItem(id)
end)
local stripText = ns.Text(targetStrip, "GameFontHighlightSmall")
stripText:SetPoint("LEFT", stripIcon, "RIGHT", 8, 0)
stripText:SetPoint("RIGHT", -8, 0)

local LIST_TOP = 140
local halfW = math.floor((W - 30) / 2)

-- Loot list
local lootPanel = ns.Panel(sess)
lootPanel:SetPoint("TOPLEFT", 10, -LIST_TOP)
lootPanel:SetSize(halfW, BODY_H - LIST_TOP - 10)
local lootTitle = ns.Text(lootPanel, "GameFontNormal")
lootTitle:SetPoint("TOPLEFT", 10, -9)
local lootHint = ns.Text(lootPanel, "GameFontDisableSmall", "RIGHT")
lootHint:SetPoint("TOPRIGHT", -10, -11)
lootHint:SetText("value")

local lootList = ns.List(lootPanel, halfW - 8, BODY_H - LIST_TOP - 10 - 34, 22,
    function(list)
        local r = ns.RowButton(list)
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
            GameTooltip:SetHyperlink(self.link or ("item:" .. self.itemId))
            local vendor, ah = ns.ItemPrices(self.link, self.itemId)
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("PlunderLog value", 0.91, 0.69, 0.30)
            GameTooltip:AddDoubleLine("Vendor (each)", ns.FormatMoney(vendor or 0), 0.8, 0.8, 0.8)
            if ah then
                local age = ns.AuctionAge(self.link, self.itemId)
                GameTooltip:AddDoubleLine("Auction (each)", ns.FormatMoney(ah), 0.8, 0.8, 0.8)
                if age then
                    GameTooltip:AddLine(age == 0 and "Auctionator price from today's scan" or
                        ("Auctionator price is " .. age .. (age == 1 and " day" or " days") .. " old"), 0.6, 0.6, 0.6)
                end
            elseif Auctionator then
                GameTooltip:AddLine(ns.opt.useAH and "No Auctionator price yet - scan the auction house" or "Auction prices are off in Settings", 0.6, 0.6, 0.6, true)
            end
            GameTooltip:AddDoubleLine("Total (x" .. self.count .. ")", ns.FormatMoney((ah or vendor or 0) * self.count), 1, 1, 1)
            GameTooltip:AddLine("Shift-click to link in chat", 0.6, 0.6, 0.6)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        r:SetScript("OnClick", function(self)
            if ns.ItemClick(self.itemId, self.link) then return end
            UI.ShowPage("find")
            UI.SelectItem(self.itemId)
        end)
        return r
    end,
    function(r, d)
        r.itemId, r.link, r.count = d.id, d.link, d.count
        r.icon:SetIcon(ns.ItemIcon(d.id))
        r.name:SetText(ns.ColoredItemName(d.id) .. ns.Color(G, "  x" .. d.count))
        local total = (d.valueEach or 0) * d.count
        r.value:SetText(total > 0 and ns.FormatMoney(total, true) or ns.Color(G, "-"))
        r.sel:SetShown(ns.IsTracked(d.id))
    end)
lootList:SetPoint("TOPLEFT", 4, -30)
lootList.emptyText = "Nothing looted yet this session."

-- Kills list with +/- buttons
local killPanel = ns.Panel(sess)
killPanel:SetPoint("TOPLEFT", lootPanel, "TOPRIGHT", 10, 0)
killPanel:SetSize(halfW, BODY_H - LIST_TOP - 10)
local killTitle = ns.Text(killPanel, "GameFontNormal")
killTitle:SetPoint("TOPLEFT", 10, -9)
local killHintS = ns.Text(killPanel, "GameFontDisableSmall", "RIGHT")
killHintS:SetPoint("TOPRIGHT", -112, -11)
killHintS:SetWidth(92)
killHintS:SetJustifyH("CENTER")
killHintS:SetText("session")
local killHintL = ns.Text(killPanel, "GameFontDisableSmall", "RIGHT")
killHintL:SetPoint("TOPRIGHT", -12, -11)
killHintL:SetWidth(92)
killHintL:SetJustifyH("CENTER")
killHintL:SetText("lifetime")

StaticPopupDialogs["PLUNDERLOG_SET_SESSION_KILLS"] = {
    text = "Set this session's kills for %s:",
    button1 = OKAY or "Okay",
    button2 = CANCEL or "Cancel",
    hasEditBox = true,
    timeout = 0, whileDead = true, hideOnEscape = true,
    OnShow = function(self, npc)
        local eb = self.editBox or self.EditBox
        eb:SetNumeric(true)
        eb:SetText(tostring(ns.db.session.kills[npc] or 0))
        eb:HighlightText()
        eb:SetFocus()
    end,
    OnAccept = function(self, npc)
        local eb = self.editBox or self.EditBox
        ns.SetSessionKills(npc, eb:GetText())
    end,
    EditBoxOnEnterPressed = function(self)
        local p = self:GetParent()
        ns.SetSessionKills(p.data, self:GetText())
        p:Hide()
    end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
}

-- A small clickable number box
local function CountBox(parent, width, onClick, tipTitle, tipText)
    local b = CreateFrame("Button", nil, parent, ns.BD)
    b:SetSize(width, 18)
    ns.SetBackdrop(b, { 1, 1, 1, 0.04 }, { 0.5, 0.42, 0.28, 0.6 })
    b.text = ns.Text(b, "GameFontHighlightSmall", "RIGHT")
    b.text:SetPoint("RIGHT", -6, 0)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(unpack(C.hover))
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(tipTitle, 1, 1, 1)
        GameTooltip:AddLine(tipText, nil, nil, nil, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self)
        self:SetBackdropBorderColor(0.5, 0.42, 0.28, 0.6)
        GameTooltip:Hide()
    end)
    return b
end

local killList = ns.List(killPanel, halfW - 8, BODY_H - LIST_TOP - 10 - 34, 24,
    function(list)
        local r = CreateFrame("Frame", nil, list)
        r.name = ns.Text(r, "GameFontHighlightSmall")
        r.name:SetPoint("LEFT", 8, 0)
        r.name:SetPoint("RIGHT", -214, 0)
        -- [-] [count] [+] for this session, and the same for lifetime; each only changes its own number
        local function PlusMinus(box, onDelta, what)
            local minus = ns.Button(r, "-", 18, 18, function() onDelta(r.npc, -1) end)
            minus:SetPoint("RIGHT", box, "LEFT", -2, 0)
            minus.tip = { "One less", "Removes one kill from " .. what .. "." }
            local plus = ns.Button(r, "+", 18, 18, function() onDelta(r.npc, 1) end)
            plus:SetPoint("LEFT", box, "RIGHT", 2, 0)
            plus.tip = { "One more", "Adds one kill to " .. what .. "." }
        end
        r.sessBox = CountBox(r, 52, function(self)
            local npc = self:GetParent().npc
            StaticPopup_Show("PLUNDERLOG_SET_SESSION_KILLS", ns.MobName(npc), nil, npc)
        end, "This session", "Click to type the number of kills for this session, or use - and +. Your lifetime total is not changed.")
        r.sessBox:SetPoint("RIGHT", -132, 0)
        PlusMinus(r.sessBox, function(npc, d) ns.SetSessionKills(npc, (ns.db.session.kills[npc] or 0) + d) end, "this session (lifetime stays the same)")
        r.lifeBox = CountBox(r, 52, function(self)
            EditKills(self:GetParent().npc)
        end, "Lifetime", "Click to type your all-time kill count, or use - and +. This session's count is not changed.")
        r.lifeBox:SetPoint("RIGHT", -32, 0)
        PlusMinus(r.lifeBox, function(npc, d) ns.SetKills(npc, ns.GetKills(npc) + d) end, "your lifetime total (this session stays the same)")
        return r
    end,
    function(r, d)
        r.npc = d.npc
        local isTarget = ns.mobToItems[d.npc] ~= nil
        r.name:SetText(isTarget and ns.Color(BRAND, ns.MobName(d.npc)) or ns.MobName(d.npc))
        r.sessBox.text:SetText(ns.Color("ffffffff", d.count))
        r.lifeBox.text:SetText(ns.Color("ffcfcfcf", BreakUpLargeNumbers and BreakUpLargeNumbers(ns.GetKills(d.npc)) or ns.GetKills(d.npc)))
    end)
killList:SetPoint("TOPLEFT", 4, -30)
killList.emptyText = "No kills yet this session.\nKills are counted when you loot a corpse.\nClick a number to correct it."

function UI.RefreshSession()
    local s = ns.db.session
    local elapsed = ns.SessionElapsed()
    local _, market, money = ns.SessionTotals()
    cards.time.value:SetText(ns.FormatTime(elapsed))
    cards.kills.value:SetText(s.killsTotal)
    cards.items.value:SetText(s.itemsTotal)
    cards.money.value:SetText(ns.FormatMoney(money, true))
    cards.value.value:SetText(ns.FormatMoney(market, true))
    cards.value.label:SetText(ns.HasAuctionPrices() and "Item value (AH)" or "Item value (vendor)")
    local perHour = ns.PerHour(money + market, elapsed)
    cards.rate.value:SetText(perHour and ns.FormatMoney(perHour, true) or ns.Color(G, "-"))

    startBtn:SetLabel(s.active and "Pause" or (ns.SessionStarted() and "Resume" or "Start"))
    startBtn:SetStyle(s.active and nil or "accent")
    statusText:SetText(s.active and ns.Color(GREEN, "Running") or ns.Color(G, ns.SessionStarted() and "Paused" or "Not started"))

    local id = ns.db.target
    sinceSess:SetShown(id ~= nil)
    if id then
        sinceSess:Update()
        stripIcon:SetIcon(ns.ItemIcon(id))
        local have = ns.GetItemCount(id)
        local goal = ns.GetGoal(id)
        local parts = { ns.ColoredItemName(id) }
        parts[#parts + 1] = ns.Color(G, "in bags ") .. have .. (goal and ns.Color(G, " / " .. goal) or "")
        local t = ns.LiveItemStats(id)
        local dph = ns.PerHour(t.drops, t.time)
        parts[#parts + 1] = ns.Color(G, "this session ") .. ns.Color(GREEN, "+" .. t.drops) ..
            (dph and ns.Color(G, string.format(" (%.1f/h)", dph)) or "")
        if t.kills > 0 then
            parts[#parts + 1] = ns.Color(G, "drop rate ") .. ns.Color(BRAND, ns.FormatRate(t.dropEvents / t.kills * 100, "0%")) ..
                ns.Color(G, string.format(" (%d in %d kills)", t.dropEvents, t.kills))
        end
        local more = #ns.db.tracked - 1
        if more > 0 then parts[#parts + 1] = ns.Color(G, "+" .. more .. " more on the Tracked tab") end
        stripText:SetText(table.concat(parts, ns.Color(G, "   |   ")))
    else
        stripIcon:SetIcon("Interface\\Icons\\INV_Misc_Bag_10")
        stripText:SetText(ns.Color(G, "No item tracked. Use \"Track this\" on the Find item tab to follow a drop."))
    end

    local loot = {}
    for itemId, it in pairs(s.items) do
        loot[#loot + 1] = { id = itemId, link = it.link, count = it.count, valueEach = it.valueEach }
    end
    table.sort(loot, function(a, b)
        local va, vb = (a.valueEach or 0) * a.count, (b.valueEach or 0) * b.count
        if va ~= vb then return va > vb end
        return a.id < b.id
    end)
    lootTitle:SetText("Loot  " .. ns.Color(G, s.itemsTotal .. " items"))
    lootList:SetData(loot, true)

    local kills = {}
    for npc, n in pairs(s.kills) do kills[#kills + 1] = { npc = npc, count = n } end
    table.sort(kills, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.npc < b.npc
    end)
    killTitle:SetText("Kills  " .. ns.Color(G, s.killsTotal .. " total"))
    killList:SetData(kills, true)
end

UI.SetPageRefresh("session", UI.RefreshSession)

----------------------------------------------------------------
-- Public API
----------------------------------------------------------------
local function UpdateHeaderStatus()
    local s = ns.db.session
    local state
    if s.active then state = ns.Color(GREEN, "running")
    elseif ns.SessionStarted() then state = ns.Color("ffff8040", "paused")
    else state = ns.Color(G, "not started") end
    headerStatus:SetText(ns.Color(G, "Session ") .. ns.FormatTime(ns.SessionElapsed()) .. ns.Color(G, "  -  ") .. state)
end

function UI.Refresh()
    if not f:IsShown() or not ns.db then return end
    local fn = pageRefresh[UI.page]
    if fn then fn() end
    trackerBtn:SetStyle(ns.db.hud.shown and "accent" or nil)
    UpdateHeaderStatus()
end

function ns.ShowMain(page, query)
    if not ns.db then return end
    f:Show()
    UI.ShowPage(page or UI.page or "find")
    if query and query ~= "" then
        search:SetText(query)
        search.placeholder:Hide()
        UI.Search(query)
    end
end

function ns.ToggleMain()
    if f:IsShown() then f:Hide() else ns.ShowMain() end
end

function UI.ApplyScale()
    f:SetScale(ns.opt.mainScale or 1)
end

-- Shift-clicking an item while the window is open sends it to the search
local function OnInsertLink(link)
    if ns.linkingFromPlunderLog then return end -- our own shift-click: just link it in chat
    if not (f:IsShown() and type(link) == "string") then return end
    local id = link:match("item:(%d+)")
    if not id then return end
    if UI.page ~= "find" then UI.ShowPage("find") end
    search:SetText(link:match("%[(.-)%]") or "")
    search.placeholder:Hide()
    search:ClearFocus()
    UI.query = link:match("%[(.-)%]")
    UI.lastListMode = "browse"
    UI.SelectItem(tonumber(id))
end
if type(ChatEdit_InsertLink) == "function" then hooksecurefunc("ChatEdit_InsertLink", OnInsertLink) end

-- Update the session clock once a second while visible
local acc = 0
f:SetScript("OnUpdate", function(self, el)
    acc = acc + el
    if acc < 1 then return end
    acc = 0
    if ns.db.session.active then
        UpdateHeaderStatus()
        if UI.page == "session" then UI.RefreshSession() end
    end
end)

f:SetScript("OnShow", function() UI.Refresh() end)

ns.OnChange(function() UI.Refresh() end)

local prevInit = ns.OnInit
function ns.OnInit()
    if prevInit then prevInit() end
    local p = ns.db.ui.point
    if p then f:ClearAllPoints(); f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) end
    UI.ApplyScale()
    UI.page = "find"
end

-- Parts of the window the beginner tour points at (Tutorial.lua)
UI.tour = {
    frame = UI.frame, left = left, right = right, search = search,
    farmBtn = farmBtn, bookBtn = bookBtn, mobList = mobList,
    startBtn = startBtn, killPanel = killPanel, lootPanel = lootPanel,
}

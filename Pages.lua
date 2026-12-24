-- PlunderLog - Pages.lua
-- Settings and About tabs.

local ADDON, ns = ...
local UI, C = ns.UI, ns.C
local G, BRAND = C.grey, C.brand
local W, BODY_H = UI.W, UI.BODY_H

local function Heading(parent, text, x, y)
    local t = ns.Text(parent, "GameFontNormal")
    t:SetPoint("TOPLEFT", x, y)
    t:SetText(ns.Color(BRAND, text))
    return t
end

----------------------------------------------------------------
-- SETTINGS
----------------------------------------------------------------
local settings = UI.NewPage("settings", "Settings")
local controls = {}

local leftCol = ns.Panel(settings)
leftCol:SetPoint("TOPLEFT", 10, 0)
leftCol:SetSize(math.floor((W - 30) / 2), BODY_H - 10)
local rightCol = ns.Panel(settings)
rightCol:SetPoint("TOPLEFT", leftCol, "TOPRIGHT", 10, 0)
rightCol:SetSize(math.floor((W - 30) / 2), BODY_H - 10)

local function Opt(key) return function() return ns.opt and ns.opt[key] end end
local function SetOpt(key) return function(v) ns.opt[key] = v; ns.Fire("options") end end

local y = -14
local function Add(parent, ctrl, gap)
    ctrl:SetPoint("TOPLEFT", 16, y)
    y = y - (gap or 30)
    controls[#controls + 1] = ctrl
    return ctrl
end

-- Left column: tracking
Heading(leftCol, "Tracking", 16, y); y = y - 26
Add(leftCol, ns.Check(leftCol, {
    label = "Auto-start a session when tracking an item",
    tip = { "Auto-start", "Picking \"Track this\" starts the session clock if it isn't running." },
    get = Opt("autoStart"), set = SetOpt("autoStart"),
}))
Add(leftCol, ns.Check(leftCol, {
    label = "Chat message when the tracked item drops",
    tip = { "Drop message", "Prints which monster dropped it and after how many kills." },
    get = Opt("chat"), set = SetOpt("chat"),
}))
Add(leftCol, ns.Check(leftCol, {
    label = "Sounds (big DING, chimes)",
    tip = { "Sound", "The level-up ding when you loot the tracked item, and the chimes for nice loot. The ding plays on the Master channel." },
    get = Opt("sound"), set = SetOpt("sound"),
}))
Add(leftCol, ns.Choice(leftCol, {
    label = "Nice loot",
    tip = { "Rare-loot chime", "A small chime when you loot a good item that isn't the one you're tracking.",
        "Green+: uncommon and better.  Blue+: rare and better.  Uses the sound setting above. Preview: /plog chime" },
    choices = { { 2, "Green+" }, { 3, "Blue+" }, { 0, "Off" } },
    get = Opt("chime"), set = SetOpt("chime"),
    buttonWidth = 90,
}), 32)
Add(leftCol, ns.Check(leftCol, {
    label = "Small popup for that loot too",
    tip = { "Nice-loot popup", "A small popup with the item and its value when you loot something of the quality above.",
        "Smaller than the big popup for your tracked item. Preview: /plog chime" },
    get = function() return ns.opt and ns.opt.toast ~= false end,
    set = function(v) ns.opt.toast = v; ns.Fire("options") end,
}))
Add(leftCol, ns.Check(leftCol, {
    label = "Popup window when you loot it",
    tip = { "Loot popup", "Shows the item, how many kills it took, session count, value and goal progress." },
    get = Opt("alert"), set = SetOpt("alert"),
}))
Add(leftCol, ns.Check(leftCol, {
    label = "Tell me about new drop discoveries",
    tip = { "Discoveries", "A chat line when a monster drops something the database doesn't list. It's added as \"seen by you\" either way." },
    get = function() return ns.opt and ns.opt.discoveries ~= false end,
    set = function(v) ns.opt.discoveries = v; ns.Fire("options") end,
}))
Add(leftCol, ns.Check(leftCol, {
    label = "Use auction prices (Auctionator)",
    tip = { "Auction prices", "Values loot at Auctionator's last scanned price, falling back to the vendor price.",
        "Turn off to value everything at vendor price." },
    get = Opt("useAH"), set = SetOpt("useAH"),
}), 34)

Heading(leftCol, "Session", 16, y); y = y - 26
local previewBtn = ns.Button(leftCol, "Preview loot alert", 170, 24, function() ns.PreviewAlert() end, "accent")
previewBtn.tip = { "Preview", "Shows the popup and plays the sound, using your tracked item (also /plog test)." }
Add(leftCol, previewBtn, 30)
local sessBtn = ns.Button(leftCol, "Start / pause session", 170, 24, function() ns.SessionToggle() end)
Add(leftCol, sessBtn, 30)
local resetBtn = ns.Button(leftCol, "End session", 170, 24, function() ns.EndSessionDialog() end, "danger")
resetBtn.tip = { "End session", "Save this session to your History, or delete it." }
Add(leftCol, resetBtn, 30)

-- Right column: display
y = -14
Heading(rightCol, "Display", 16, y); y = y - 26
Add(rightCol, ns.Check(rightCol, {
    label = "Show the tracker window",
    tip = { "Tracker", "The small window with your tracked item and session stats (also /plog hud)." },
    get = function() return ns.db and ns.db.hud.shown end,
    set = function(v) ns.db.hud.shown = v; ns.Fire("hud") end,
}))
Add(rightCol, ns.Check(rightCol, {
    label = "Show the minimap button",
    tip = { "Minimap button", "Left-click opens PlunderLog, shift-click starts or pauses the session, right-click opens settings. Drag it around the minimap.",
        "Also collected by MinimapButtonButton." },
    get = function() return ns.db and not ns.db.minimap.hide end,
    set = function(v) ns.db.minimap.hide = not v; ns.Fire("minimap") end,
}))
Add(rightCol, ns.Check(rightCol, {
    label = "Lock the tracker in place",
    tip = { "Lock tracker", "Stops the tracker from being dragged by accident." },
    get = Opt("lockHud"), set = SetOpt("lockHud"),
}))
Add(rightCol, ns.Choice(rightCol, {
    label = "Tracker during combat",
    tip = { "During combat", "Show: always visible.  Fade: see-through while fighting.  Hide: hidden until combat ends." },
    choices = { { "show", "Show" }, { "fade", "Fade" }, { "hide", "Hide" } },
    get = Opt("combat"), set = SetOpt("combat"),
}), 34)
local SCALES = { { 0.8, "80%" }, { 0.9, "90%" }, { 1, "100%" }, { 1.1, "110%" }, { 1.25, "125%" }, { 1.5, "150%" } }
Add(rightCol, ns.Choice(rightCol, {
    label = "Tracker size",
    choices = SCALES,
    get = Opt("hudScale"), set = SetOpt("hudScale"),
}), 34)
Add(rightCol, ns.Choice(rightCol, {
    label = "Main window size",
    choices = SCALES,
    get = Opt("mainScale"),
    set = function(v) ns.opt.mainScale = v; UI.ApplyScale() end,
}), 34)
Add(rightCol, ns.Choice(rightCol, {
    label = "Popup for valuable loot",
    tip = function()
        local lv = UnitLevel and UnitLevel("player") or 1
        return { "Valuable loot", "A small popup for any item worth at least this much when you loot it (auction price where known, else vendor price), whatever its quality.",
            "By level: grows as you level. Right now (level " .. lv .. "): " .. ns.FormatMoney(ns.LevelValue(lv)) .. ".",
            "Level 1-9: 1s, 10-19: 3s, 20-29: 7s, 30-39: 12s, 40-49: 20s, 50-54: 35s, 55-59: 50s, 60: 1g." }
    end,
    choices = { { -1, "By level" }, { 2000, "20s+" }, { 10000, "1g+" }, { 0, "Off" } },
    get = function() local v = ns.opt and ns.opt.valueToast; if v == nil or v < 0 then return -1 end; return v end,
    set = SetOpt("valueToast"),
}), 34)
local resetPos = ns.Button(rightCol, "Reset window positions", 170, 24, function()
    ns.db.hud.point, ns.db.ui.point = nil, nil
    UI.frame:ClearAllPoints(); UI.frame:SetPoint("CENTER")
    if ns.ResetTrackerPosition then ns.ResetTrackerPosition() end
end)
Add(rightCol, resetPos, 40)

local note = ns.Text(rightCol, "GameFontDisableSmall")
note:SetPoint("BOTTOMLEFT", 16, 14)
note:SetPoint("RIGHT", -16, 0)
if note.SetWordWrap then note:SetWordWrap(true) end
note:SetText("Tip: drag the tracker by its background. Type /plog help in chat for all commands.")

UI.SetPageRefresh("settings", function()
    for _, c in ipairs(controls) do if c.Update then c:Update() end end
end)

----------------------------------------------------------------
-- ABOUT
----------------------------------------------------------------
local about = UI.NewPage("about", "About")
local panel = ns.Panel(about)
panel:SetPoint("TOPLEFT", 10, 0)
panel:SetSize(W - 20, BODY_H - 10)

local TEXT_W = W - 20 - 60
local blocks = {} -- laid out when the page is shown (text heights are known then)

local function Para(text, font, gapAfter, color)
    local t = panel:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    t:SetJustifyH("LEFT")
    if t.SetWordWrap then t:SetWordWrap(true) end
    t:SetWidth(TEXT_W)
    t:SetText(color and ns.Color(color, text) or text)
    blocks[#blocks + 1] = { t = t, x = 30, gap = gapAfter or 10 }
    return t
end

local function Gap(n) blocks[#blocks + 1] = { gap = n } end

local logo = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
logo:SetText(ns.Color(BRAND, "Plunder") .. "|cffffffffLog|r")
blocks[#blocks + 1] = { t = logo, x = 30, gap = 14, h = 28 }
local ver = ns.Text(panel, "GameFontDisableSmall")
ver:SetPoint("BOTTOMLEFT", logo, "BOTTOMRIGHT", 10, 3)
ver:SetText("v" .. ns.version .. "   |cffcfcfcfby|r |cffe8b04cBelorelian|r |cffcfcfcf<Order of the Lightforged>|r")

Para("Created by |cffe8b04cBelorelian|r of |cffffd100<Order of the Lightforged>|r.", "GameFontNormal", 10)
Para("PlunderLog is a lightweight, real-time mob-farming tracker for World of Warcraft built to log your loot, measure drop rates, and track session efficiency without cluttering your screen.", nil, 8)
Para("Whether you are grinding primals, farming rare recipes, chasing mount drops, or stocking up on crafting materials, PlunderLog automatically records every kill and looted item so you can see exactly how productive your farm actually is.", nil, 16)

Para("Core Features", "GameFontNormalLarge", 8, BRAND)
local FEATURES = {
    { "Live Drop & Kill Metrics:", "Track total kills, items looted, real-time drop percentages, and drops per hour across your active session." },
    { "Track Several Items:", "Follow up to 8 drops at once - bag count, session gains, goals and kills since the last drop - and bookmark the rest." },
    { "Spawn Map:", "Click any monster to see every spawn point on the world map, with a waypoint on the busiest spot." },
    { "Minimalist, Zero-Lag UI:", "Designed for negligible memory and CPU footprint, featuring a clean, movable frame that stays out of your way during combat." },
}
for _, feat in ipairs(FEATURES) do
    Para("|cffe8b04c-|r  |cffffffff" .. feat[1] .. "|r " .. ns.Color("ffcfcfcf", feat[2]), "GameFontHighlightSmall", 6)
end
Gap(10)

Para("Slash Commands", "GameFontNormalLarge", 8, BRAND)
local CMDS = {
    { "/plog", "Toggle the main PlunderLog window" },
    { "/plog start  |  /plog stop", "Manually start or pause your current farming session" },
    { "/plog reset  |  /plog end", "Save the session, then start a new one (reset) or stop (end)" },
    { "/plog config", "Open settings and display options" },
}
for _, c in ipairs(CMDS) do
    local key = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    key:SetText(ns.Color("ffffffff", c[1]))
    local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    desc:SetText(ns.Color("ffcfcfcf", c[2]))
    blocks[#blocks + 1] = { t = key, x = 40, gap = 4, h = 14, pair = desc }
end

local function Layout()
    local y = -20
    for _, b in ipairs(blocks) do
        if b.t then
            b.t:ClearAllPoints()
            b.t:SetPoint("TOPLEFT", b.x, y)
            if b.pair then b.pair:ClearAllPoints(); b.pair:SetPoint("TOPLEFT", 250, y) end
            local h = b.h or (b.t.GetStringHeight and b.t:GetStringHeight()) or 14
            if not h or h < 10 then h = 14 end
            y = y - h - b.gap
        else
            y = y - b.gap
        end
    end
end
UI.SetPageRefresh("about", Layout)

local go = ns.Button(panel, "Start farming", 130, 28, function() UI.ShowPage("find") end, "accent")
go:SetPoint("BOTTOMRIGHT", -16, 12)
local tourBtn = ns.Button(panel, "Take the tour", 120, 28, function() if ns.StartTour then ns.StartTour() else ns.TourMissing() end end)
tourBtn:SetPoint("RIGHT", go, "LEFT", -8, 0)
tourBtn.tip = { "Beginner tour", "A one-minute walk through PlunderLog's main features. Also: /plog tour" }

-- Two short credit lines that stop before the button
local credit = ns.Text(panel, "GameFontDisableSmall")
credit:SetPoint("BOTTOMLEFT", 30, 14)
credit:SetPoint("RIGHT", tourBtn, "LEFT", -16, 0)
if credit.SetWordWrap then credit:SetWordWrap(true) end
if credit.SetSpacing then credit:SetSpacing(3) end
credit:SetText("PlunderLog by Belorelian <Order of the Lightforged>.\nWoW Forever drop rates: Forever Drop Tables contributors (CC BY-SA 4.0).")

-- PlunderLog - Tracker.lua
-- Small movable window shown while farming.
--
-- Layout, top to bottom:
--   header     item icon, name, bags / goal, gains this session
--   hero       luck meter: your kills on the curve of how long players take to get it
--   stats      two columns of label / value pairs on striped rows
--   luck strip "should it have dropped by now?" - an icon and a plain verdict
--   buttons    Home / Session / Pause

local ADDON, ns = ...
local C = ns.C
local G, GREEN, BRAND = C.grey, C.green, C.brand
local W = "ffffffff"

local HUD_W = 300
local PAD = 12
local ROW_H = 18

local hud = CreateFrame("Frame", "PlunderLogTracker", UIParent, ns.BD)
hud:SetSize(HUD_W, 240)
hud:SetPoint("RIGHT", UIParent, "RIGHT", -260, 60)
ns.SetBackdrop(hud, { 0.02, 0.02, 0.03, 0.9 }, C.border)
-- Forever twist: warm band behind the header
local band = hud:CreateTexture(nil, "BORDER")
band:SetPoint("TOPLEFT", 4, -4)
band:SetPoint("TOPRIGHT", -4, -4)
band:SetHeight(48)
band:SetColorTexture(C.amber[1], C.amber[2], C.amber[3], 0.08)
hud:SetMovable(true)
hud:EnableMouse(true)
hud:SetClampedToScreen(true)
hud:RegisterForDrag("LeftButton")
hud:SetScript("OnDragStart", function(self) if not ns.opt.lockHud then self:StartMoving() end end)
hud:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rp, x, y = self:GetPoint()
    ns.db.hud.point = { p, rp, x, y }
end)
hud:Hide()

function ns.ResetTrackerPosition()
    hud:ClearAllPoints()
    hud:SetPoint("RIGHT", UIParent, "RIGHT", -260, 60)
end

local function Pct(p)
    if not p then return ns.Color(G, "?") end
    local col = p < 0.6 and W or p < 0.9 and "ffffd100" or "ffff6060"
    return ns.Color(col, string.format("%d%%", math.floor(p * 100 + 0.5)))
end

----------------------------------------------------------------
-- Header
----------------------------------------------------------------
local icon = ns.Icon(hud, 34)
icon:SetPoint("TOPLEFT", PAD - 2, -10)
icon:EnableMouse(true)
icon:SetScript("OnEnter", function(self)
    if not ns.db.target then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetHyperlink("item:" .. ns.db.target)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click: open it in PlunderLog", 0.91, 0.69, 0.30)
    GameTooltip:AddLine("Shift-click: link it in chat", 0.91, 0.69, 0.30)
    GameTooltip:Show()
end)
icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
icon:SetScript("OnMouseUp", function()
    if ns.db.target and ns.ItemClick(ns.db.target) then return end
    ns.ShowMain("find")
    if ns.db.target then ns.UI.SelectItem(ns.db.target) end
end)

local name = ns.Text(hud, "GameFontNormal")
name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 9, -1)
name:SetPoint("RIGHT", -26, 0)

local sub = ns.Text(hud, "GameFontHighlightSmall")
sub:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
sub:SetPoint("RIGHT", -10, 0)

local close = ns.CloseButton(hud, function() ns.db.hud.shown = false; ns.Fire("hud") end)
close:SetSize(24, 24)
close:SetPoint("TOPRIGHT", 1, 1)

-- Goal progress bar (thin, under the header)
local bar = CreateFrame("Frame", nil, hud, ns.BD)
bar:SetPoint("TOPLEFT", PAD, -52)
bar:SetPoint("RIGHT", -PAD, 0)
bar:SetHeight(6)
ns.SetFlat(bar, { 0, 0, 0, 0.7 }, { 0.35, 0.28, 0.16, 1 })
local fill = bar:CreateTexture(nil, "ARTWORK")
fill:SetPoint("TOPLEFT", 1, -1)
fill:SetPoint("BOTTOMLEFT", 1, 1)
fill:SetTexture(ns.ART.statusBar)
fill:SetVertexColor(0.91, 0.69, 0.30)

----------------------------------------------------------------
-- Luck strip: "should it have dropped by now?"
----------------------------------------------------------------
local luck = CreateFrame("Frame", nil, hud, ns.BD)
luck:SetHeight(46)
luck:SetPoint("LEFT", PAD - 4, 0)
luck:SetPoint("RIGHT", -(PAD - 4), 0)
ns.SetFlat(luck, { 1, 1, 1, 0.035 }, { 0.5, 0.42, 0.28, 0.5 })
luck.tint = luck:CreateTexture(nil, "BACKGROUND", nil, 1)
luck.tint:SetPoint("TOPLEFT", 1, -1)
luck.tint:SetPoint("BOTTOMLEFT", 1, 1)
luck.tint:SetWidth(44)
luck.tint:SetColorTexture(1, 1, 1, 0.06)
luck.icon = ns.Icon(luck, 30)
luck.icon:SetPoint("LEFT", 8, 0)
luck.title = ns.Text(luck, "GameFontNormal")
luck.title:SetPoint("TOPLEFT", luck, "TOPLEFT", 48, -7)
luck.title:SetPoint("RIGHT", -6, 0)
luck.text = ns.Text(luck, "GameFontHighlightSmall")
luck.text:SetPoint("TOPLEFT", luck.title, "BOTTOMLEFT", 0, -3)
luck.text:SetPoint("RIGHT", -6, 0)
if luck.text.SetWordWrap then luck.text:SetWordWrap(true) end
if luck.text.SetMaxLines then luck.text:SetMaxLines(2) end
luck:EnableMouse(true)

-- Drops of the item you've looted yourself, across all monsters that drop it
local function LifetimeDrops(id)
    local n = 0
    for npc in pairs(ns.trackMobs[id] or {}) do
        local m = ns.db.mobLoot[npc]
        n = n + (m and m.i and m.i[id] or 0)
    end
    return n
end

-- The verdict: icon, colour, title and a short explanation
local function LuckVerdict(id)
    local kills, odds, expected = ns.ItemOdds(id, "life")
    if not odds or kills == 0 then
        return "Interface\\Icons\\INV_Misc_QuestionMark", "ffbbbbbb", "No verdict yet",
            kills == 0 and "Kill a few of the monsters that drop it first." or "The drop rate for this item isn't known."
    end
    local got = LifetimeDrops(id)
    local I = "Interface\\Icons\\"
    -- Already looted it: how your luck compares with the average
    if got > 0 then
        local ratio = got / math.max(expected, 0.01)
        local facts = string.format("%d looted in %s kills (%.1f expected).", got, BreakUpLargeNumbers and BreakUpLargeNumbers(kills) or kills, expected)
        if ratio >= 2 then
            return I .. "INV_Misc_Coin_02", "ff55dd88", "Blessed by the loot gods", facts
        elseif ratio >= 1.3 then
            return I .. "INV_Misc_Coin_01", "ff55dd88", "Lucky so far", facts
        elseif ratio >= 0.7 then
            return I .. "INV_Misc_Dice_02", "ffffffff", "Right on average", facts
        else
            return I .. "Spell_Holy_BorrowedTime", "ffffd100", "Your luck owes you one", facts
        end
    end
    -- Not yet: a stepped ladder from "just started" to "statistically remarkable"
    local pct = math.floor(odds * 100 + 0.5)
    if odds < 0.10 then
        return I .. "INV_Misc_PocketWatch_01", "ff55dd88", "Just getting started",
            string.format("Only %d%% would have it after %d kills. Settle in.", pct, kills)
    elseif odds < 0.30 then
        return I .. "INV_Misc_PocketWatch_02", "ff55dd88", "Warming up",
            string.format("Most farmers are still at it too - %d%% have it.", pct)
    elseif odds < 0.50 then
        return I .. "INV_Misc_Dice_01", "ffffffff", "Could drop any kill now",
            string.format("%d%% of players would have it by now.", pct)
    elseif odds < 0.632 then
        return I .. "INV_Misc_Dice_02", "ffffffff", "Any kill now...",
            string.format("Past halfway: %d%% have it. Fortune favours the stubborn.", pct)
    elseif odds < 0.80 then
        return I .. "Spell_Holy_BorrowedTime", "ffffd100", "It's due (not that it knows)",
            string.format("Past the average. Every kill is still a fresh roll.")
    elseif odds < 0.90 then
        return I .. "INV_Misc_Food_15", "ffffd100", "Hang in there",
            string.format("%d%% would have it by now. Snack break?", pct)
    elseif odds < 0.95 then
        return I .. "Spell_Shadow_Curse", "ffff8040", "The RNG gods are testing you",
            "9 in 10 players would have it by now. Stay strong."
    elseif odds < 0.99 then
        return I .. "Spell_Holy_DivineSpirit", "ffff8040", "Legendary patience",
            string.format("Only 1 in %d go this long. Tell the guild!", math.floor(1 / (1 - odds) + 0.5))
    else
        return I .. "Ability_Rogue_FeignDeath", "ffff5050", "Statistically remarkable",
            "Fewer than 1 in 100 get this unlucky. It has to drop... eventually."
    end
end

local function BestLoot(n)
    local list = {}
    for itemId, it in pairs(ns.db.session.items) do
        local v = (it.valueEach or 0) * it.count
        if v > 0 then list[#list + 1] = { id = itemId, link = it.link, count = it.count, value = v, each = it.valueEach or 0 } end
    end
    table.sort(list, function(a, b) return a.value > b.value end)
    while #list > (n or 5) do table.remove(list) end
    return list
end

luck:SetScript("OnEnter", function(self)
    if self.mode == "best" then
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Best loot this session", 1, 1, 1)
        for _, l in ipairs(BestLoot(8)) do
            GameTooltip:AddDoubleLine((l.link or ns.ColoredItemName(l.id)) .. (l.count > 1 and (" x" .. l.count) or ""), ns.FormatMoney(l.value, true), 1, 1, 1, 1, 1, 1)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Click: open the Session tab", 0.91, 0.69, 0.30)
        GameTooltip:Show()
        return
    end
    local id = ns.db.target
    if not id then return end
    local kills, odds, expected = ns.ItemOdds(id, "life")
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Should it have dropped by now?", 1, 1, 1)
    GameTooltip:AddLine("Based on all your kills of the monsters that drop it and their drop rates.", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("All-time kills", kills, 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Chance of at least one by now", odds and string.format("%d%%", math.floor(odds * 100 + 0.5)) or "?", 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Expected drops", string.format("%.2f", expected or 0), 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("You looted", LifetimeDrops(id), 0.8, 0.8, 0.8, 0.33, 0.87, 0.53)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Every kill is a fresh roll - bad luck doesn't make the next kill any more likely.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end)
luck:SetScript("OnLeave", function() GameTooltip:Hide() end)
luck:SetScript("OnMouseUp", function(self) if self.mode == "best" then ns.ShowMain("session") end end)

----------------------------------------------------------------
-- Hero: kills since the last drop, the one number you look at most
----------------------------------------------------------------
local hero = CreateFrame("Frame", nil, hud)
hero:SetHeight(34)
hero.num = hero:CreateFontString(nil, "OVERLAY", "GameFontHighlightHuge")
if not hero.num:GetFont() then hero.num:SetFontObject("GameFontHighlightLarge") end
hero.num:SetPoint("LEFT", 0, 0)
hero.label = ns.Text(hero, "GameFontNormalSmall")
hero.label:SetPoint("TOPLEFT", hero.num, "TOPRIGHT", 8, -1)
hero.label2 = ns.Text(hero, "GameFontDisableSmall")
hero.label2:SetPoint("TOPLEFT", hero.label, "BOTTOMLEFT", 0, -2)
hero.odds = hero:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
hero.odds:SetPoint("TOPRIGHT", 0, -1)
hero.oddsLabel = ns.Text(hero, "GameFontDisableSmall", "RIGHT")
hero.oddsLabel:SetPoint("TOPRIGHT", hero.odds, "BOTTOMRIGHT", 0, -1)
-- the left-hand lines stop before the odds on the right (long names get "...")
hero.label:SetPoint("RIGHT", hero.odds, "LEFT", -10, 0)
hero.label2:SetPoint("RIGHT", hero.oddsLabel, "LEFT", -10, 0)
for _, fs in ipairs({ hero.label, hero.label2 }) do
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    if fs.SetMaxLines then fs:SetMaxLines(1) end
end
-- Luck meter: a bar from 0 kills to well past the point where 9 in 10
-- players have the item, with ticks where half and 9 in 10 have it, and a
-- marker for your own kills.
local meter = CreateFrame("Frame", nil, hero)
meter:SetPoint("TOPLEFT", 0, -30)
meter:SetPoint("TOPRIGHT", 0, -30)
meter:SetHeight(10)
meter.bg = meter:CreateTexture(nil, "BACKGROUND")
meter.bg:SetAllPoints()
meter.bg:SetColorTexture(0, 0, 0, 0.55)
-- Colours along the meter: yellow, turning green right around the "half have
-- it" mark, green until the "9 in 10" mark, turning red right around it.
local YEL, GRN, RED = { 1, 0.82, 0.2 }, { 0.33, 0.87, 0.53 }, { 1, 0.27, 0.22 }
local function Lerp(c1, c2, t)
    t = math.max(0, math.min(1, t))
    return { c1[1] + (c2[1] - c1[1]) * t, c1[2] + (c2[2] - c1[2]) * t, c1[3] + (c2[3] - c1[3]) * t }
end
local function Gradient(tex, c1, c2, a)
    if CreateColor and tex.SetGradient and pcall(tex.SetGradient, tex, "HORIZONTAL",
        CreateColor(c1[1], c1[2], c1[3], a), CreateColor(c2[1], c2[2], c2[3], a)) then return end
    if tex.SetGradientAlpha and pcall(tex.SetGradientAlpha, tex, "HORIZONTAL", c1[1], c1[2], c1[3], a, c2[1], c2[2], c2[3], a) then return end
    tex:SetVertexColor(c2[1], c2[2], c2[3], a)
end
-- The bar is drawn from many thin slices of plain colour, so the colours
-- flow smoothly; a soft gloss on top makes it look polished.
local SLICES = 64
meter.zones, meter.fills = {}, {}
for i = 1, SLICES do
    local z = meter:CreateTexture(nil, "BORDER")
    z:SetPoint("TOP"); z:SetPoint("BOTTOM")
    meter.zones[i] = z
    local f = meter:CreateTexture(nil, "ARTWORK")
    f:SetPoint("TOP"); f:SetPoint("BOTTOM")
    meter.fills[i] = f
end
meter.gloss = meter:CreateTexture(nil, "ARTWORK", nil, 3)
meter.gloss:SetPoint("TOPLEFT"); meter.gloss:SetPoint("TOPRIGHT")
meter.gloss:SetHeight(4)
meter.gloss:SetColorTexture(1, 1, 1, 1)
Gradient(meter.gloss, { 1, 1, 1 }, { 1, 1, 1 }, 0)
if CreateColor and meter.gloss.SetGradient then
    pcall(meter.gloss.SetGradient, meter.gloss, "VERTICAL", CreateColor(1, 1, 1, 0), CreateColor(1, 1, 1, 0.28))
end
meter.shade = meter:CreateTexture(nil, "ARTWORK", nil, 3)
meter.shade:SetPoint("BOTTOMLEFT"); meter.shade:SetPoint("BOTTOMRIGHT")
meter.shade:SetHeight(3)
meter.shade:SetColorTexture(0, 0, 0, 0.25)

-- Colour at a kill count: yellow, easing into green around "half have it",
-- green, easing into red around "9 in 10"
local function Smooth(t) t = math.max(0, math.min(1, t)); return t * t * (3 - 2 * t) end
local function ColorAt(k, n50, n90, max)
    local w = max * 0.09
    local c = Lerp(YEL, GRN, Smooth((k - (n50 - w)) / (2 * w)))
    return Lerp(c, RED, Smooth((k - (n90 - w)) / (2 * w)))
end
meter.marker = meter:CreateTexture(nil, "OVERLAY")
meter.marker:SetSize(3, 16)
meter.marker:SetColorTexture(1, 1, 1, 1)
meter.ticks = {}
for i = 1, 2 do
    local t = meter:CreateTexture(nil, "OVERLAY")
    t:SetSize(1, 14)
    t:SetColorTexture(1, 1, 1, 0.6)
    local l = ns.Text(hero, "GameFontDisableSmall", "CENTER")
    meter.ticks[i] = { tex = t, label = l }
end

local function MeterX(v, max) return math.max(0, math.min(1, v / max)) * (meter:GetWidth() or 1) end

local function SetMeter(kills, p)
    local w = meter:GetWidth() or 0
    if not p or p <= 0 or w <= 0 then meter:Hide(); for _, t in ipairs(meter.ticks) do t.label:Hide() end; return end
    meter:Show()
    local function N(q) return math.log(1 - q) / math.log(1 - p) end
    local n30, n50, n63, n90 = N(0.3), N(0.5), 1 / p, N(0.9)
    local max = math.max(n90 * 1.25, kills * 1.06)
    local fx = MeterX(kills, max)
    local sw = w / SLICES
    for i = 1, SLICES do
        local x1 = (i - 1) * sw
        local kMid = (i - 0.5) / SLICES * max
        local c = ColorAt(kMid, n50, n90, max)
        local z = meter.zones[i]
        z:ClearAllPoints()
        z:SetPoint("TOPLEFT", meter, "TOPLEFT", x1, 0)
        z:SetPoint("BOTTOMLEFT", meter, "BOTTOMLEFT", x1, 0)
        z:SetWidth(sw + 0.5)
        z:SetColorTexture(c[1], c[2], c[3], 0.18)
        -- bright fill up to your kills
        local f = meter.fills[i]
        if fx > x1 then
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", meter, "TOPLEFT", x1, 0)
            f:SetPoint("BOTTOMLEFT", meter, "BOTTOMLEFT", x1, 0)
            f:SetWidth(math.max(0.5, math.min(sw + 0.5, fx - x1)))
            f:SetColorTexture(c[1], c[2], c[3], 0.95)
            f:Show()
        else
            f:Hide()
        end
    end
    meter.marker:ClearAllPoints()
    meter.marker:SetPoint("CENTER", meter, "LEFT", fx, 0)
    -- whole kills, rounded up (you can't have it "by 0 kills")
    local function Num(v) v = math.max(1, math.ceil(v - 0.001)); return BreakUpLargeNumbers and BreakUpLargeNumbers(v) or tostring(v) end
    local marks = { { n50, "half have it by " .. Num(n50) }, { n90, "9 in 10 by " .. Num(n90) } }
    -- Place the two labels under their ticks without overlapping: if they would
    -- touch, push them apart; if there's no room for both, show one combined label.
    local pos = {}
    for i, m in ipairs(marks) do
        local t = meter.ticks[i]
        local x = MeterX(m[1], max)
        t.tex:ClearAllPoints()
        t.tex:SetPoint("CENTER", meter, "LEFT", x, 0)
        t.label:ClearAllPoints()
        t.label:SetText(m[2])
        pos[i] = { x = x, hw = (t.label:GetStringWidth() or 60) / 2 }
    end
    local GAP = 8
    local a, b = pos[1], pos[2]
    local function clamp(p) p.c = math.max(p.hw, math.min(w - p.hw, p.c)) end
    a.c, b.c = a.x, b.x
    clamp(a); clamp(b)
    if a.c + a.hw + GAP > b.c - b.hw then
        -- push apart around the middle of the two ticks
        local mid = (a.x + b.x) / 2
        a.c, b.c = mid - GAP / 2 - a.hw, mid + GAP / 2 + b.hw
        if a.c < a.hw then local d = a.hw - a.c; a.c, b.c = a.c + d, b.c + d end
        if b.c > w - b.hw then local d = b.c - (w - b.hw); a.c, b.c = a.c - d, b.c - d end
    end
    if a.c - a.hw < -1 or a.c + a.hw + GAP > b.c - b.hw + 1 then
        -- not enough room: one label for both
        local t = meter.ticks[1]
        local same = Num(n50) == Num(n90)
        t.label:SetText(same and ("half, and 9 in 10, have it by " .. Num(n90))
            or ("half have it by " .. Num(n50) .. ",  9 in 10 by " .. Num(n90)))
        local hw = (t.label:GetStringWidth() or 120) / 2
        local c = math.max(hw, math.min(w - hw, (a.x + b.x) / 2))
        t.label:SetPoint("TOP", meter, "BOTTOMLEFT", c, -4)
        t.label:Show()
        meter.ticks[2].label:Hide()
        return
    end
    for i, p2 in ipairs(pos) do
        local t = meter.ticks[i]
        t.label:SetPoint("TOP", meter, "BOTTOMLEFT", p2.c, -4)
        t.label:Show()
    end
end

-- Quest mode: the meter shows how many you have of what your quest needs
local function SetQuestMeter(have, need, p)
    local w = meter:GetWidth() or 0
    if w <= 0 then return end
    meter:Show()
    local frac = math.max(0, math.min(1, have / need))
    local fx = w * frac
    local sw = w / SLICES
    for i = 1, SLICES do
        local x1 = (i - 1) * sw
        local c = Lerp(YEL, GRN, Smooth((i - 0.5) / SLICES * 1.4))
        local z = meter.zones[i]
        z:ClearAllPoints()
        z:SetPoint("TOPLEFT", meter, "TOPLEFT", x1, 0)
        z:SetPoint("BOTTOMLEFT", meter, "BOTTOMLEFT", x1, 0)
        z:SetWidth(sw + 0.5)
        z:SetColorTexture(c[1], c[2], c[3], 0.15)
        local f = meter.fills[i]
        if fx > x1 then
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", meter, "TOPLEFT", x1, 0)
            f:SetPoint("BOTTOMLEFT", meter, "BOTTOMLEFT", x1, 0)
            f:SetWidth(math.max(0.5, math.min(sw + 0.5, fx - x1)))
            if frac >= 1 then f:SetColorTexture(GRN[1], GRN[2], GRN[3], 0.95) else f:SetColorTexture(c[1], c[2], c[3], 0.95) end
            f:Show()
        else
            f:Hide()
        end
    end
    meter.marker:ClearAllPoints()
    meter.marker:SetPoint("CENTER", meter, "LEFT", math.max(1, math.min(w - 1, fx)), 0)
    -- one tick per item when it fits (up to 20), so you can count them
    meter.ticks[1].tex:Hide(); meter.ticks[2].tex:Hide()
    if type(meter.qticks) ~= "table" then meter.qticks = {} end
    local showTicks = need > 1 and need <= 20
    for i = 1, 19 do
        local t = meter.qticks[i]
        if not t and showTicks and i < need then
            t = meter:CreateTexture(nil, "OVERLAY")
            t:SetSize(1, 10)
            t:SetColorTexture(0, 0, 0, 0.55)
            meter.qticks[i] = t
        end
        if t then
            if showTicks and i < need then
                t:ClearAllPoints()
                t:SetPoint("CENTER", meter, "LEFT", w * i / need, 0)
                t:Show()
            else
                t:Hide()
            end
        end
    end
    local left = need - have
    local label
    if left <= 0 then
        label = ns.Color("ff55de88", "All collected - turn in your quest!")
    elseif p and p > 0 then
        label = string.format("%d more to go  -  about %d more %s", left, math.max(1, math.ceil(left / p - 0.001)),
            math.ceil(left / p - 0.001) == 1 and "kill" or "kills")
    else
        label = left .. " more to go"
    end
    local t1 = meter.ticks[1].label
    t1:ClearAllPoints()
    t1:SetText(label)
    t1:SetPoint("TOP", meter, "BOTTOM", 0, -4)
    t1:Show()
    meter.ticks[2].label:Hide()
end

local function HideQuestTicks()
    meter.ticks[1].tex:Show(); meter.ticks[2].tex:Show()
    if type(meter.qticks) == "table" then for _, t in pairs(meter.qticks) do t:Hide() end end
end

local function TipQuest(self)
    local id = ns.db.target
    local q = id and ns.QuestNeed(id)
    if not q then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Quest progress", 1, 1, 1)
    GameTooltip:AddLine(q.quest, 1, 0.82, 0)
    GameTooltip:AddDoubleLine("You have", q.have .. " / " .. q.need, 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddLine("Read from your quest log. Abandon or finish the quest and the tracker goes back to the luck meter.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

local function TipMeter(self)
    local id = ns.db.target
    if not id then return end
    local kills, odds, expected = ns.ItemOdds(id, "life")
    local p = kills > 0 and expected / kills or nil
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Luck meter", 1, 1, 1)
    GameTooltip:AddLine("Your kills of the monsters that drop it, on the curve of how long it takes players to get one.", 0.8, 0.8, 0.8, true)
    if p and p > 0 then
        local function N(q) return math.floor(math.log(1 - q) / math.log(1 - p) + 0.5) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine("Your kills", kills, 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("A third of players have it by", N(0.3), 0.8, 0.8, 0.8, 0.33, 0.87, 0.53)
        GameTooltip:AddDoubleLine("Half of players have it by", N(0.5), 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("On average one per", math.floor(1 / p + 0.5), 0.8, 0.8, 0.8, 1, 0.82, 0.2)
        GameTooltip:AddDoubleLine("9 in 10 players have it by", N(0.9), 0.8, 0.8, 0.8, 1, 0.5, 0.25)
        GameTooltip:AddDoubleLine("99 in 100 have it by", N(0.99), 0.8, 0.8, 0.8, 1, 0.31, 0.31)
    end
    GameTooltip:Show()
end

hero:EnableMouse(true)
hero:SetScript("OnEnter", function(self) if self.tip then self.tip(self) end end)
hero:SetScript("OnLeave", function() GameTooltip:Hide() end)

----------------------------------------------------------------
-- Stats grid: two columns of "label  value"
----------------------------------------------------------------
local grid = CreateFrame("Frame", nil, hud)
grid:SetPoint("LEFT", PAD, 0)
grid:SetPoint("RIGHT", -PAD, 0)
local COL_W = math.floor((HUD_W - PAD * 2 - 12) / 2)

local divider = ns.Divider(hud, 0.35)
divider:SetPoint("LEFT", PAD, 0)
divider:SetPoint("RIGHT", -PAD, 0)

-- Faint stripes on alternate rows and a thin line between the columns
local stripes = {}
for r = 1, 5 do
    local t = grid:CreateTexture(nil, "BACKGROUND")
    t:SetPoint("TOPLEFT", -6, -(r - 1) * ROW_H)
    t:SetPoint("TOPRIGHT", 6, -(r - 1) * ROW_H)
    t:SetHeight(ROW_H)
    t:SetColorTexture(1, 0.85, 0.55, r % 2 == 1 and 0.045 or 0)
    stripes[r] = t
end
local colLine = grid:CreateTexture(nil, "BORDER")
colLine:SetPoint("TOP", 0, -3)
colLine:SetWidth(1)
colLine:SetColorTexture(1, 0.85, 0.55, 0.12)

local cells = {}
local function Cell(row, col)
    local c = CreateFrame("Frame", nil, grid)
    c:SetSize(COL_W, ROW_H)
    c:SetPoint("TOPLEFT", (col - 1) * (COL_W + 12), -(row - 1) * ROW_H)
    c.label = ns.Text(c, "GameFontNormalSmall")
    c.label:SetPoint("LEFT", 0, 0)
    c.label:SetTextColor(0.78, 0.66, 0.46)
    c.value = ns.Text(c, "GameFontHighlightSmall", "RIGHT")
    c.value:SetPoint("RIGHT", 0, 0)
    c:EnableMouse(true)
    c:SetScript("OnEnter", function(self) if self.tip then self.tip(self) end end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    cells[#cells + 1] = c
    return c
end
local ROWS = 4
for r = 1, ROWS do for col = 1, 2 do Cell(r, col) end end
grid:SetHeight(ROWS * ROW_H)
colLine:SetHeight(ROWS * ROW_H - 6)
for r = ROWS + 1, #stripes do stripes[r]:Hide() end

local function SetCell(i, label, value, tip)
    local c = cells[i]
    c.label:SetText(label or "")
    c.value:SetText(value or "")
    c.tip = tip
end

-- Tooltips for the cells
local function TipSince(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Kills since last drop", 1, 1, 1)
    GameTooltip:AddLine("The odds are the chance you'd have seen a drop by now, from the drop rates of the monsters you killed since the last one.", nil, nil, nil, true)
    GameTooltip:AddLine("Change the number in the main window (/plog).", 0.91, 0.69, 0.30, true)
    GameTooltip:Show()
end

local function TipRate(self)
    local id = ns.db.target
    if not id then return end
    local rate, npc = ns.TargetDbRate(id)
    local t = ns.LiveItemStats(id)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Drop rate", 1, 1, 1)
    if rate then
        GameTooltip:AddDoubleLine("Database (" .. ns.MobName(npc) .. ")", ns.FormatRate(rate), 0.8, 0.8, 0.8, 1, 0.82, 0)
    else
        GameTooltip:AddLine("Database rate unknown for this drop.", 0.6, 0.6, 0.6)
    end
    if t.kills > 0 then
        GameTooltip:AddDoubleLine("This session", ns.FormatRate(t.dropEvents / t.kills * 100, "0%") ..
            string.format("  (%d in %d)", t.dropEvents, t.kills), 0.8, 0.8, 0.8, 0.91, 0.69, 0.30)
    end
    GameTooltip:AddLine("Database rate is for the monster you looted last (or the best one).", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

local function TipKills(self)
    local db, s = ns.db, ns.db.session
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Kills", 1, 1, 1)
    GameTooltip:AddDoubleLine("This session (all monsters)", s.killsTotal, 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("All-time (all monsters)", ns.TotalKills(), 0.8, 0.8, 0.8, 1, 1, 1)
    if db.target then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Monsters that drop " .. ns.ItemName(db.target) .. ":", 0.91, 0.69, 0.30)
        local rows = {}
        for npc in pairs(ns.trackMobs[db.target] or {}) do
            local life = db.kills[npc] or 0
            if life > 0 then rows[#rows + 1] = { npc = npc, life = life, sess = s.kills[npc] or 0 } end
        end
        table.sort(rows, function(a, b) return a.life > b.life end)
        for i, r in ipairs(rows) do
            if i > 8 then break end
            GameTooltip:AddDoubleLine(ns.MobName(r.npc), r.sess .. " / " .. r.life, 0.8, 0.8, 0.8, 1, 1, 1)
        end
        if #rows == 0 then GameTooltip:AddLine("None killed yet.", 0.6, 0.6, 0.6) end
        GameTooltip:AddLine("(session / all-time)", 0.5, 0.5, 0.5)
    end
    GameTooltip:Show()
end

local function TipOdds(self)
    local id = ns.db.target
    if not id then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Odds", 1, 1, 1)
    GameTooltip:AddLine("The chance you'd have seen at least one " .. ns.ItemName(id) .. ", from the drop rates of the monsters you killed.", nil, nil, nil, true)
    local t = ns.LiveItemStats(id)
    for _, which in ipairs({ "session", "life" }) do
        local kills, odds, expected = ns.ItemOdds(id, which)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(which == "session" and "This session" or "All-time", 0.91, 0.69, 0.30)
        GameTooltip:AddDoubleLine("Kills of monsters that drop it", kills, 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("Chance of at least one", odds and string.format("%d%%", math.floor(odds * 100 + 0.5)) or "?", 0.8, 0.8, 0.8, 1, 1, 1)
        GameTooltip:AddDoubleLine("Expected drops", string.format("%.2f", expected), 0.8, 0.8, 0.8, 1, 1, 1)
        if which == "session" then GameTooltip:AddDoubleLine("You got", t.drops, 0.8, 0.8, 0.8, 0.33, 0.87, 0.53) end
    end
    GameTooltip:Show()
end

local function TipPace(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Time per drop", 1, 1, 1)
    GameTooltip:AddLine("How long one drop takes on average at the pace you're killing this session (kills per hour and the drop rate).", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine("It's an average: a drop can come any kill.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

local function TipValue(self)
    local vendor, market = ns.SessionTotals()
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Loot value", 1, 1, 1)
    GameTooltip:AddLine("Gold looted plus the value of the items, this session.", 0.8, 0.8, 0.8, true)
    GameTooltip:AddDoubleLine("Items at vendor price", ns.FormatMoney(vendor), 0.8, 0.8, 0.8, 1, 1, 1)
    if ns.HasAuctionPrices() then
        GameTooltip:AddDoubleLine("Items at auction price", ns.FormatMoney(market), 0.8, 0.8, 0.8, 1, 1, 1)
    end
    GameTooltip:Show()
end

----------------------------------------------------------------
-- Buttons
----------------------------------------------------------------
local homeBtn = ns.Button(hud, "Home", 80, 22, function() ns.ShowHome() end)
homeBtn:SetPoint("BOTTOMLEFT", PAD - 2, 10)
homeBtn.tip = { "Home", "Opens PlunderLog on its start page (also /plog)." }
local openBtn = ns.Button(hud, "Session", 80, 22, function() ns.ShowMain("session") end)
openBtn:SetPoint("BOTTOM", 0, 10)
openBtn.tip = { "Session", "Opens the Session tab: loot, kills and gold per hour." }
local startBtn = ns.Button(hud, "Pause", 80, 22, function() ns.SessionToggle() end, "accent")
startBtn:SetPoint("BOTTOMRIGHT", -(PAD - 2), 10)

----------------------------------------------------------------
-- Item tabs along the top edge: only when 2 or more items are tracked.
-- Click a tab to show that item in the tracker.
----------------------------------------------------------------
local tabs = {}
local UpdateTabs
local function TabTooltip(self)
    if self.general then
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Farming session", 1, 1, 1)
        GameTooltip:AddLine("Your whole farm: kills, loot, gold per hour and your best finds.", 0.8, 0.8, 0.8, true)
        if ns.db.hud.view ~= "general" then GameTooltip:AddLine("Click: show it in the tracker", 0.91, 0.69, 0.30) end
        GameTooltip:Show()
        return
    end
    local id = self.itemId
    if not id then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetHyperlink("item:" .. id)
    local kills, odds = ns.TargetOdds(id)
    local t = ns.LiveItemStats(id)
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine("Kills since drop", kills .. (odds and string.format("  (odds %d%%)", math.floor(odds * 100 + 0.5)) or ""), 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("This session", "+" .. t.drops, 0.8, 0.8, 0.8, 0.33, 0.87, 0.53)
    GameTooltip:AddLine(" ")
    if id ~= ns.db.target then GameTooltip:AddLine("Click: show it in the tracker", 0.91, 0.69, 0.30) end
    GameTooltip:AddLine("Shift-click: link it in chat", 0.91, 0.69, 0.30)
    GameTooltip:AddLine("Right-click or the X: stop tracking it", 0.91, 0.69, 0.30)
    GameTooltip:Show()
end

-- Closing an item tab = stop tracking it (its part of the session goes to History)
StaticPopupDialogs["PLUNDERLOG_CLOSE_TAB"] = {
    text = "Stop tracking %s?\n\nIts part of this session is saved to your History. Your session keeps running.",
    button1 = "Stop tracking",
    button2 = CANCEL or "Cancel",
    timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function(self, id) if id then ns.EndItemSession(id) end end,
}
local function CloseTab(id)
    if not id then return end
    StaticPopup_Show("PLUNDERLOG_CLOSE_TAB", ns.ColoredItemName(id), nil, id)
end

local function GetTab(i)
    local b = tabs[i]
    if b then return b end
    b = CreateFrame("Button", nil, hud, ns.BD)
    b:SetSize(28, 28)
    ns.SetBackdrop(b, { 0.02, 0.02, 0.03, 0.92 }, C.border)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 4, -4)
    b.icon:SetPoint("BOTTOMRIGHT", -4, 4)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.glow = b:CreateTexture(nil, "OVERLAY")
    b.glow:SetPoint("BOTTOMLEFT", 3, 2)
    b.glow:SetPoint("BOTTOMRIGHT", -3, 2)
    b.glow:SetHeight(2)
    b.glow:SetColorTexture(0.91, 0.69, 0.30, 1)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnClick", function(self, button)
        if self.general then ns.SetTrackerView("general"); return end
        if button == "RightButton" then CloseTab(self.itemId); return end
        if ns.ItemClick(self.itemId) then return end
        ns.SetFocus(self.itemId)
    end)
    -- small X in the corner while you hover an item tab
    local x = CreateFrame("Button", nil, b)
    x:SetSize(14, 14)
    x:SetPoint("CENTER", b, "TOPRIGHT", -3, -3)
    x:SetFrameLevel(b:GetFrameLevel() + 3)
    x:SetNormalTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
    x:SetHighlightTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Highlight", "ADD")
    x:Hide()
    x:SetScript("OnClick", function() CloseTab(b.itemId) end)
    b.close = x
    local function HideLater()
        if C_Timer then
            C_Timer.After(0.15, function()
                if not (b:IsMouseOver() or x:IsMouseOver()) then x:Hide() end
            end)
        else
            x:Hide()
        end
    end
    x:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Stop tracking", 1, 1, 1)
        GameTooltip:AddLine("Its part of this session is saved to your History.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    x:SetScript("OnLeave", function() GameTooltip:Hide(); HideLater() end)
    b:SetScript("OnEnter", function(self)
        TabTooltip(self)
        if self.itemId then x:Show() end
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide(); HideLater() end)
    tabs[i] = b
    return b
end

-- Is the tracker showing the session overview rather than an item?
local function GeneralView()
    return ns.db.hud.view == "general" or not ns.db.target
end

UpdateTabs = function(show)
    -- Tabs: the farming session (when one has started) plus every tracked item
    local list = {}
    if ns.SessionStarted() and #ns.db.tracked > 0 then list[1] = "general" end
    for _, id in ipairs(ns.db.tracked) do list[#list + 1] = id end
    local n = (show and #list >= 2) and #list or 0
    local general = GeneralView()
    for i = 1, math.max(n, #tabs) do
        if i <= n then
            local b = GetTab(i)
            local id = list[i]
            local focused
            if id == "general" then
                b.general, b.itemId = true, nil
                b.close:Hide()
                focused = general
                b.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
            else
                b.general, b.itemId = false, id
                focused = not general and id == ns.db.target
                b.icon:SetTexture(ns.ItemIcon(id))
            end
            b.icon:SetDesaturated(not focused)
            b.icon:SetAlpha(focused and 1 or 0.75)
            b.glow:SetShown(focused)
            b:SetBackdropBorderColor(unpack(focused and { 0.91, 0.69, 0.30, 1 } or C.border))
            b:ClearAllPoints()
            b:SetPoint("BOTTOMLEFT", hud, "TOPLEFT", 6 + (i - 1) * 31, focused and -2 or -4)
            b:Show()
        elseif tabs[i] then
            tabs[i]:Hide()
        end
    end
end

----------------------------------------------------------------
-- Resize grip (bottom-right corner): drag to make the tracker bigger or smaller
----------------------------------------------------------------
local grip = CreateFrame("Button", nil, hud)
grip:SetSize(16, 16)
grip:SetPoint("BOTTOMRIGHT", -2, 2)
grip:SetFrameLevel(hud:GetFrameLevel() + 10)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Resize", 1, 1, 1)
    GameTooltip:AddLine("Drag to make the tracker bigger or smaller.", 0.8, 0.8, 0.8)
    GameTooltip:Show()
end)
grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
grip:SetScript("OnMouseDown", function(self)
    local s0 = hud:GetScale()
    local l, t = hud:GetLeft(), hud:GetTop()
    if not (l and t) then return end
    local cx, cy = GetCursorPosition()
    self.drag = { s0 = s0, l = l * s0, t = t * s0, cx = cx, cy = cy, ui = UIParent:GetEffectiveScale() }
    -- keep the top-left corner where it is while resizing
    hud:ClearAllPoints()
    hud:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
end)
grip:SetScript("OnMouseUp", function(self)
    if not self.drag then return end
    self.drag = nil
    local p, _, rp, x, y = hud:GetPoint()
    ns.db.hud.point = { p, rp, x, y }
    ns.Fire("options")
end)
grip:SetScript("OnUpdate", function(self)
    local d = self.drag
    if not d then return end
    local cx, cy = GetCursorPosition()
    local dx, dy = (cx - d.cx) / d.ui, (d.cy - cy) / d.ui
    local grow = (dx / HUD_W + dy / (hud:GetHeight() or 240)) / 2
    local sc = math.max(0.6, math.min(2, d.s0 * (1 + grow / d.s0)))
    ns.opt.hudScale = sc
    hud:SetScale(sc)
    hud:ClearAllPoints()
    hud:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", d.l / sc, d.t / sc)
end)

local function ApplyLook()
    grip:SetShown(not ns.opt.lockHud)
    hud:SetScale(ns.opt.hudScale or 1)
    local mode = ns.opt.combat
    hud:SetAlpha((ns.inCombat and mode == "fade") and 0.35 or 1)
end

-- Stack the sections from the top; the window grows or shrinks to fit
local function Layout(hasGoal, hasLuck, heroH)
    heroH = heroH or 34
    hero:SetHeight(heroH)
    local y = -52
    bar:SetShown(hasGoal)
    y = y - (hasGoal and 14 or 6)
    hero:ClearAllPoints()
    hero:SetPoint("TOPLEFT", PAD, y)
    hero:SetPoint("TOPRIGHT", -PAD, y)
    y = y - heroH - 8
    divider:ClearAllPoints()
    divider:SetPoint("TOPLEFT", PAD, y)
    divider:SetPoint("TOPRIGHT", -PAD, y)
    y = y - 7
    grid:ClearAllPoints()
    grid:SetPoint("TOPLEFT", PAD, y)
    grid:SetPoint("TOPRIGHT", -PAD, y)
    y = y - ROWS * ROW_H - 10
    luck:SetShown(hasLuck)
    if hasLuck then
        luck:ClearAllPoints()
        luck:SetPoint("TOPLEFT", PAD - 4, y)
        luck:SetPoint("TOPRIGHT", -(PAD - 4), y)
        y = y - 46 - 10
    end
    hud:SetHeight(-y + 22 + 10)
end

local function Money(v) return ns.FormatMoney(v or 0, true) end

local function Update()
    local db = ns.db
    if not db then return end
    local show = (db.hud.shown and (db.target ~= nil or ns.SessionStarted())) or ns.tourShowHud
    UpdateTabs(show)
    if show and ns.inCombat and ns.opt.combat == "hide" then show = false end
    hud:SetShown(show and true or false)
    ApplyLook()
    if not show then return end

    local s = db.session
    local elapsed = ns.SessionElapsed()
    local paused = not s.active
    local timeTxt = ns.Color(W, ns.FormatTime(elapsed)) .. (paused and ns.Color("ffff8040", " (paused)") or "")
    local _, market, money = ns.SessionTotals()
    local total = market + money
    local perHour = ns.PerHour(total, elapsed)
    local id = db.target
    local general = GeneralView()

    if id and not general then
        icon:SetIcon(ns.ItemIcon(id))
        name:SetText(ns.ColoredItemName(id))
        local have, goal = ns.GetItemCount(id), ns.GetGoal(id)
        local t = ns.LiveItemStats(id)
        local gains = ns.Color(G, "   this session ") .. ns.Color(t.drops > 0 and GREEN or W, "+" .. t.drops)
        if goal then
            sub:SetText(ns.Color(G, "In bags ") .. ns.Color(have >= goal and GREEN or W, have .. " / " .. goal) .. gains)
            local w = (bar:GetWidth() or 0) - 2
            local pct = math.min(1, have / goal)
            if pct <= 0 or w <= 0 then fill:Hide() else fill:Show(); fill:SetWidth(math.max(1, w * pct)) end
            if have >= goal then fill:SetVertexColor(0.33, 0.87, 0.53) else fill:SetVertexColor(0.91, 0.69, 0.30) end
        else
            sub:SetText(ns.Color(G, "In bags ") .. ns.Color(W, have) .. gains)
        end

        luck.mode = nil
        local ic, col, title, text = LuckVerdict(id)
        luck.icon:SetIcon(ic)
        luck.title:SetText(ns.Color(col, title))
        luck.text:SetText(ns.Color("ffcfcfcf", text))
        luck:SetBackdropBorderColor(tonumber(col:sub(3, 4), 16) / 255, tonumber(col:sub(5, 6), 16) / 255, tonumber(col:sub(7, 8), 16) / 255, 0.55)
        Layout(goal ~= nil, true, 62)

        local since, sinceOdds = ns.TargetOdds(id)
        local dbRate = ns.TargetDbRate(id)
        local _, sOdds = ns.ItemOdds(id, "session")
        local _, lOdds = ns.ItemOdds(id, "life")
        local lifeKills = ns.TargetKillsLifetime(id)
        local dph = ns.PerHour(t.drops, t.time)
        -- Luck meter: all-time kills of its monsters on the "how long it takes" curve
        local lk, _, lexp = ns.ItemOdds(id, "life")
        local p = (lk > 0 and lexp > 0) and (lexp / lk) or (dbRate and dbRate / 100) or nil
        -- Once it has dropped for you, the question is how long since the last one:
        -- the meter then counts kills since your last drop instead of all kills.
        local sinceLast = LifetimeDrops(id) > 0 and since < lk

        -- which monsters these kills are of
        local killed = {}
        for npc in pairs(ns.trackMobs[id] or {}) do
            local k = db.kills[npc] or 0
            if k > 0 then killed[#killed + 1] = { npc = npc, k = k } end
        end
        table.sort(killed, function(a, b) return a.k > b.k end)
        local who = killed[1] and ns.MobName(killed[1].npc) or "no kills yet"
        if #killed > 1 then who = who .. " + " .. (#killed - 1) .. " more" end
        local shown = sinceLast and since or lk
        hero.num:SetText(BreakUpLargeNumbers and BreakUpLargeNumbers(shown) or shown)
        if sinceLast then
            hero.label:SetText(shown == 1 and "kill since your last one" or "kills since your last one")
            hero.label2:SetText((BreakUpLargeNumbers and BreakUpLargeNumbers(lk) or lk) .. " in total - " .. who)
        else
            hero.label:SetText(lk == 1 and "kill so far" or "kills so far")
            hero.label2:SetText(who)
        end
        if p and p >= 0.5 then
            -- "1 in 1" means nothing for very common drops: say how often instead
            hero.odds:SetText(ns.Color("ffffd100", math.floor(p * 100 + 0.5) .. "%"))
            hero.oddsLabel:SetText("of kills drop it")
        else
            local avgN = p and math.floor(1 / p + 0.5)
            hero.odds:SetText(p and ns.Color("ffffd100", "1 in " .. (BreakUpLargeNumbers and BreakUpLargeNumbers(avgN) or avgN)) or "")
            hero.oddsLabel:SetText(p and "kills drop it, on average" or "")
        end
        hero.odds:SetFontObject("GameFontHighlight")
        hero.num:ClearAllPoints(); hero.num:SetPoint("TOPLEFT", 0, 2)
        local q = ns.QuestNeed(id)
        if q then
            -- A quest wants several of these: show progress towards that instead
            hero.num:SetText(q.have .. "/" .. q.need)
            hero.label:SetText(q.have >= q.need and ns.Color("ff55de88", "quest objective done!") or "for your quest")
            hero.label2:SetText(q.quest)
            hero.tip = TipQuest
            SetQuestMeter(q.have, q.need, p)
        else
            HideQuestTicks()
            hero.tip = TipMeter
            SetMeter(shown, p)
        end

        -- Time per drop at your current pace
        local kph = ns.PerHour(t.kills, t.time)
        local perDrop = (p and kph and kph > 0) and (3600 / (p * kph)) or nil
        SetCell(1, "Time", timeTxt, nil)
        SetCell(2, "Kills / hour", kph and ns.Color(W, string.format("%.0f", kph)) or ns.Color(G, "-"), TipKills)
        SetCell(3, "Kills session", ns.Color(W, t.kills), TipKills)
        SetCell(4, "Odds session", Pct(sOdds), TipOdds)
        SetCell(5, "Drop rate", dbRate and ns.Color(C.gold, ns.FormatRate(dbRate)) or ns.Color(G, "?"), TipRate)
        SetCell(6, "Time per drop", perDrop and ns.Color(W, ns.FormatDuration(perDrop)) or ns.Color(G, "-"), TipPace)
        SetCell(7, "Loot value", Money(total), TipValue)
        SetCell(8, "Loot / hour", perHour and Money(perHour) or ns.Color(G, "-"), TipValue)
    else
        icon:SetIcon("Interface\\Icons\\INV_Misc_Coin_02")
        name:SetText(ns.Color(BRAND, "General farming"))
        local nt = #db.tracked
        sub:SetText(ns.Color(G, nt > 0 and ("Also tracking " .. nt .. (nt == 1 and " item" or " items") .. " - see the tabs")
            or "Every kill, item and coin counts"))
        -- Bottom strip: your best find this session
        local best = BestLoot(1)[1]
        luck.mode = best and "best" or nil
        if best then
            local worth, valuable = 0, 0
            local vmin = ns.ValueThreshold()
            for _, it in pairs(s.items) do
                if vmin > 0 and (it.valueEach or 0) * it.count >= vmin then valuable = valuable + 1 end
            end
            luck.icon:SetIcon(ns.ItemIcon(best.id))
            luck.title:SetText(ns.Color(G, "Best loot: ") .. (best.link or ns.ColoredItemName(best.id)))
            luck.text:SetText(ns.Color("ffcfcfcf", (best.count > 1 and ("x" .. best.count .. ", ") or "") .. "worth ") ..
                ns.FormatMoney(best.value, true) ..
                (valuable > 1 and ns.Color("ffcfcfcf", string.format("  -  %d finds worth %s+", valuable, ns.FormatMoney(vmin, true))) or ""))
            luck:SetBackdropBorderColor(1, 0.82, 0, 0.55)
        end
        Layout(false, best ~= nil)
        local iph = ns.PerHour(s.itemsTotal, elapsed)
        local kph = ns.PerHour(s.killsTotal, elapsed)
        meter:Hide(); for _, tk in ipairs(meter.ticks) do tk.label:Hide() end
        hero.num:ClearAllPoints(); hero.num:SetPoint("LEFT", 0, 0)
        hero.odds:SetFontObject("GameFontHighlightLarge")
        hero.num:SetText(ns.FormatTime(elapsed))
        hero.label:SetText(paused and ns.Color("ffff8040", "session paused") or "session time")
        hero.label2:SetText(s.killsTotal .. " kills, " .. s.itemsTotal .. " items")
        hero.odds:SetText(perHour and Money(perHour) or ns.Color(G, "-"))
        hero.oddsLabel:SetText("per hour")
        hero.tip = TipValue
        SetCell(1, "Kills session", ns.Color(W, s.killsTotal), TipKills)
        SetCell(2, "Kills / hour", kph and ns.Color(W, string.format("%.0f", kph)) or ns.Color(G, "-"), nil)
        SetCell(3, "Items looted", ns.Color(W, s.itemsTotal), nil)
        SetCell(4, "Items / hour", iph and ns.Color(W, string.format("%.0f", iph)) or ns.Color(G, "-"), nil)
        SetCell(5, "Gold looted", Money(money), nil)
        SetCell(6, "Item value", Money(market), TipValue)
        SetCell(7, "Loot value", Money(total), TipValue)
        SetCell(8, "Loot / hour", perHour and Money(perHour) or ns.Color(G, "-"), TipValue)
    end

    startBtn:SetLabel(s.active and "Pause" or (ns.SessionStarted() and "Resume" or "Start"))
    startBtn:SetStyle(s.active and nil or "accent")
end
ns.UpdateTracker = Update

local acc = 0
hud:SetScript("OnUpdate", function(self, el)
    acc = acc + el
    if acc >= 1 then acc = 0; if ns.db and ns.db.session.active then Update() end end
end)

ns.OnChange(Update)

local prevInit = ns.OnInit
function ns.OnInit()
    if prevInit then prevInit() end
    local p = ns.db.hud.point
    if p then hud:ClearAllPoints(); hud:SetPoint(p[1], UIParent, p[2], p[3], p[4]) end
    Update()
end

-- PlunderLog - Alert.lua
-- The big celebration when you loot the item you're tracking (the level-up
-- ding and a festive popup), plus the smaller popups for nice and valuable loot.

local ADDON, ns = ...
local C = ns.C
local G, GREEN, BRAND = C.grey, C.green, C.brand
local W = "ffffffff"

----------------------------------------------------------------
-- Sound
----------------------------------------------------------------
local function SoundID(name, fallback)
    return (SOUNDKIT and SOUNDKIT[name]) or fallback
end

local function PlayDing()
    if not (ns.opt.sound and PlaySound) then return end
    -- Level-up "DING" on the Master channel so it's heard even with sound effects low
    pcall(PlaySound, SoundID("LEVELUPSOUND", 888), "Master")
end
ns.PlayDing = PlayDing

----------------------------------------------------------------
-- Rare-loot chime: a small "nice!" sound for green, blue and epic loot
----------------------------------------------------------------
local CHIMES = {
    -- quality = { SOUNDKIT names to try, fallback sound kit id }
    [2] = { { "MAP_PING" }, 3175 },                                         -- uncommon: soft ping
    [3] = { { "UI_EPICLOOT_TOAST", "MAP_PING" }, 31578 },                    -- rare: loot-toast chime
    [4] = { { "UI_LEGENDARY_LOOT_TOAST", "UI_EPICLOOT_TOAST" }, 63971 },     -- epic and up: big toast
}
local lastChime, lastQ = 0, 0

local function PlayChime(q)
    local def = CHIMES[math.min(q, 4)]
    if not def or not PlaySound then return end
    local id
    for _, name in ipairs(def[1]) do
        if SOUNDKIT and SOUNDKIT[name] then id = SOUNDKIT[name]; break end
    end
    local ok, willPlay = pcall(PlaySound, id or def[2], "SFX")
    if (not ok or willPlay == false) and q >= 3 then
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.MAP_PING) or 3175, "SFX") -- fallback that always exists
    end
end

function ns.RareChime(q)
    local min = ns.opt.chime or 2
    if min == 0 or not q or q < min or not ns.opt.sound then return end
    -- One chime per loot window: the best quality wins
    local now = GetTime()
    if now - lastChime < 0.8 and q <= lastQ then return end
    lastChime, lastQ = now, q
    PlayChime(q)
end

----------------------------------------------------------------
-- Nice-loot popup: a smaller cousin of the big tracked-item popup.
-- Slides in near the top of the screen, glows in the item's colour,
-- shows the value, and fades out by itself. Up to three stack.
----------------------------------------------------------------
local TOASTS, TW, TH = {}, 390, 78
local HEAD = { [2] = "Nice drop!", [3] = "Rare drop!", [4] = "Epic drop!", [5] = "Legendary drop!" }
local HOLD_FOR = { [2] = 4.5, [3] = 6, [4] = 8, [5] = 10 }

local function QualityRGB(q)
    local hex = ns.QualityHex(q)
    return tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255, tonumber(hex:sub(7, 8), 16) / 255
end

local function MakeToast(i)
    local t = CreateFrame("Button", "PlunderLogLootToast" .. i, UIParent, ns.BD)
    t:SetSize(TW, TH)
    t:SetFrameStrata("HIGH")
    t:SetClampedToScreen(true)
    ns.SetBackdrop(t, { 0.03, 0.03, 0.04, 0.94 }, C.border)
    t.glow = t:CreateTexture(nil, "BACKGROUND", nil, 1)
    t.glow:SetPoint("TOPLEFT", 3, -3)
    t.glow:SetPoint("BOTTOMRIGHT", -3, 3)
    t.glow:SetTexture(ns.ART.statusBar)
    t.glow:SetBlendMode("ADD")
    t.band = t:CreateTexture(nil, "ARTWORK")
    t.band:SetPoint("TOPLEFT", 4, -4)
    t.band:SetPoint("BOTTOMLEFT", 4, 4)
    t.band:SetWidth(4)
    t.icon = ns.Icon(t, 54)
    t.icon:SetPoint("LEFT", 16, 0)
    t.qty = t:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
    t.qty:SetPoint("BOTTOMRIGHT", t.icon, "BOTTOMRIGHT", -2, 2)
    t.head = ns.Text(t, "GameFontNormal")
    t.head:SetPoint("TOPLEFT", t.icon, "TOPRIGHT", 12, 1)
    t.head:SetPoint("RIGHT", -12, 0)
    t.name = ns.Text(t, "GameFontNormalLarge")
    t.name:SetPoint("TOPLEFT", t.head, "BOTTOMLEFT", 0, -3)
    t.name:SetPoint("RIGHT", -12, 0)
    t.value = ns.Text(t, "GameFontHighlight")
    t.value:SetPoint("TOPLEFT", t.name, "BOTTOMLEFT", 0, -3)
    t.value:SetPoint("RIGHT", -12, 0)
    t:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    t:SetScript("OnClick", function(self, button)
        if button == "LeftButton" and self.link and ns.ItemClick(self.itemId, self.link) then return end
        self:Hide()
    end)
    t:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetHyperlink(self.link or ("item:" .. self.itemId))
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Shift-click: link it in chat.  Click: close.", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    t:SetScript("OnLeave", function() GameTooltip:Hide() end)
    t:SetScript("OnUpdate", function(self, el)
        self.t = self.t + el
        local tt = self.t
        if tt < 0.25 then
            local p = tt / 0.25
            self:SetAlpha(p)
            self:SetScale(0.85 + 0.15 * p)
        elseif not self.fading then
            self:SetAlpha(1); self:SetScale(1)
        end
        -- a soft pulse in the item's colour for the first two seconds
        local pulse = tt < 2 and (0.5 + 0.5 * math.sin(tt * 6)) or 0.25
        self.glow:SetAlpha(0.10 + 0.22 * pulse)
        if tt > self.hold and not self:IsMouseOver() then self.fading = (self.fading or 0) + el end
        if self.fading then
            if self:IsMouseOver() then self.fading = nil; self.t = self.hold - 1.5
            else
                local a = 1 - self.fading / 0.8
                if a <= 0 then self:Hide() else self:SetAlpha(a) end
            end
        end
    end)
    t:SetScript("OnHide", function(self) self.shownAt = nil end)
    t:Hide()
    return t
end

local function LayoutToasts()
    local list = {}
    for _, t in ipairs(TOASTS) do if t:IsShown() then list[#list + 1] = t end end
    table.sort(list, function(a, b) return a.shownAt > b.shownAt end)
    for i, t in ipairs(list) do
        t:ClearAllPoints()
        t:SetPoint("TOP", UIParent, "TOP", 0, -150 - (i - 1) * (TH + 6))
    end
end

local function ShowToast(q, id, link, qty, valuable, tracked)
    -- tracked = { head, value }: a common tracked item (shown even with these popups off)
    if not tracked and not (ns.opt and ns.opt.toast ~= false) then return end
    -- Same item again within a few seconds: just add to its count
    for _, t in ipairs(TOASTS) do
        if t:IsShown() and t.itemId == id and GetTime() - t.shownAt < 4 then
            t.count = t.count + (qty or 1)
            t.qty:SetText(t.count > 1 and t.count or "")
            t.t = math.min(t.t, 0.3)
            return
        end
    end
    local slot
    for i = 1, 4 do
        TOASTS[i] = TOASTS[i] or MakeToast(i)
        if not TOASTS[i]:IsShown() then slot = TOASTS[i]; break end
    end
    if not slot then -- all three busy: reuse the oldest
        slot = TOASTS[1]
        for _, t in ipairs(TOASTS) do if t.shownAt < slot.shownAt then slot = t end end
    end
    local t = slot
    q = math.min(q or 2, 5)
    local r, g, b = QualityRGB(q)
    t.itemId, t.link, t.count = id, link, qty or 1
    t.icon:SetIcon(ns.ItemIcon(id))
    t.qty:SetText(t.count > 1 and t.count or "")
    if tracked then
        t.head:SetText(tracked.head)
        r, g, b = 1, 0.82, 0
    elseif valuable then
        t.head:SetText(ns.Color("ffffd100", "Valuable loot!"))
        r, g, b = 1, 0.82, 0
    else
        t.head:SetText(ns.Color(ns.QualityHex(q), HEAD[q] or HEAD[2]))
    end
    t.name:SetText(link or ns.ColoredItemName(id))
    local vendor, ah = ns.ItemPrices(link, id)
    local each = ah or vendor or 0
    if tracked then
        t.value:SetText(tracked.value)
    elseif each > 0 then
        t.value:SetText(ns.Color(G, "Worth ") .. ns.FormatMoney(each * t.count, true) .. ns.Color(G, ah and "  (auction)" or "  (vendor)"))
    else
        t.value:SetText(ns.Color(G, "No known price"))
    end
    t:SetBackdropBorderColor(r, g, b, 1)
    t.glow:SetVertexColor(r, g, b)
    t.band:SetColorTexture(r, g, b, 1)
    t.t, t.fading, t.hold = 0, nil, math.max(HOLD_FOR[q] or 4.5, valuable and 5 or 0)
    t.shownAt = GetTime()
    t:SetScale(ns.opt.mainScale or 1)
    t:SetAlpha(0)
    t:Show()
    LayoutToasts()
end

-- Loot that isn't a tracked item but is worth a moment: the chosen quality or
-- better (green / blue / epic), or anything worth at least the value setting
-- (by default an amount that grows with your level; auction price where known).
function ns.NiceLoot(q, id, link, qty)
    -- The standalone Nice Loot! addon takes over these popups when it's installed
    local nl = rawget(_G, "NiceLoot")
    if type(nl) == "table" and nl.db then return end
    local min = ns.opt.chime or 2
    local byQuality = min ~= 0 and q and q >= min
    local vmin = ns.ValueThreshold()
    local byValue = false
    if vmin > 0 and id then
        local vendor, ah = ns.ItemPrices(link, id)
        byValue = ((ah or vendor or 0) * (qty or 1)) >= vmin
    end
    if not (byQuality or byValue) then return end
    if byQuality then
        ns.RareChime(q)
    elseif ns.opt.sound and PlaySound then
        -- coins for a valuable find
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND) or 120, "SFX")
        if C_Timer then C_Timer.After(0.15, function() pcall(PlaySound, (SOUNDKIT and SOUNDKIT.MAP_PING) or 3175, "SFX") end) end
    end
    if id then ShowToast(q or 1, id, link, qty, byValue and not byQuality) end
end

function ns.PreviewChime()
    PlayChime(2)
    ShowToast(2, 2589, nil, 1)
    if C_Timer then
        C_Timer.After(0.9, function() PlayChime(3); ShowToast(3, 4306, nil, 1) end)
        C_Timer.After(1.9, function() PlayChime(4); ShowToast(4, 14047, nil, 1) end)
        C_Timer.After(2.9, function()
            if ns.opt.sound and PlaySound then
                pcall(PlaySound, (SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND) or 120, "SFX")
                C_Timer.After(0.15, function() pcall(PlaySound, (SOUNDKIT and SOUNDKIT.MAP_PING) or 3175, "SFX") end)
            end
            ShowToast(1, 4338, nil, 20, true) -- a stack of Mageweave Cloth: valuable loot
        end)
    end
    ns.Print("nice-loot preview: |cff1eff00uncommon|r, |cff0070ddrare|r, |cffa335eeepic|r and |cffffd100valuable loot|r.")
end

----------------------------------------------------------------
-- The big moment: popup for the item you're tracking.
-- A storybook window: gold-framed, a ribbon with a cheer, the item on a
-- slowly turning sunburst, sparkles drifting up and confetti raining down.
----------------------------------------------------------------
local AW, AH = 410, 206
local a = CreateFrame("Frame", "PlunderLogLootAlert", UIParent, ns.BD)
a:SetSize(AW, AH)
a:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
a:SetFrameStrata("DIALOG")
a:SetToplevel(true)
a:SetClampedToScreen(true)
a:EnableMouse(true)
a:SetMovable(true)
a:RegisterForDrag("LeftButton")
a:SetScript("OnDragStart", a.StartMoving)
a:SetScript("OnDragStop", a.StopMovingOrSizing)
a:Hide()

local function Gradient(tex, orient, c1, c2)
    if CreateColor and tex.SetGradient and pcall(tex.SetGradient, tex, orient,
        CreateColor(c1[1], c1[2], c1[3], c1[4]), CreateColor(c2[1], c2[2], c2[3], c2[4])) then return end
    if tex.SetGradientAlpha and pcall(tex.SetGradientAlpha, tex, orient, c1[1], c1[2], c1[3], c1[4], c2[1], c2[2], c2[3], c2[4]) then return end
    tex:SetVertexColor(c2[1], c2[2], c2[3], c2[4])
end

-- Night-sky background: deep violet at the top fading to near black
ns.SetBackdrop(a, { 0.03, 0.02, 0.05, 0.97 }, { 1, 0.82, 0.32, 1 })
local sky = a:CreateTexture(nil, "BACKGROUND", nil, 1)
sky:SetPoint("TOPLEFT", 4, -4)
sky:SetPoint("BOTTOMRIGHT", -4, 4)
sky:SetColorTexture(1, 1, 1, 1)
Gradient(sky, "VERTICAL", { 0.03, 0.02, 0.04, 0.9 }, { 0.20, 0.09, 0.26, 0.9 })
-- warm glow rising from the bottom
local warm = a:CreateTexture(nil, "BACKGROUND", nil, 2)
warm:SetPoint("BOTTOMLEFT", 4, 4)
warm:SetPoint("BOTTOMRIGHT", -4, 4)
warm:SetHeight(110)
warm:SetColorTexture(1, 1, 1, 1)
Gradient(warm, "VERTICAL", { 0.95, 0.6, 0.15, 0.22 }, { 0.95, 0.6, 0.15, 0 })

-- Thin inner gold line
local function Line(p1, p2, x1, y1, x2, y2, horiz)
    local t = a:CreateTexture(nil, "BORDER")
    t:SetColorTexture(1, 0.82, 0.32, 0.45)
    t:SetPoint(p1, x1, y1); t:SetPoint(p2, x2, y2)
    if horiz then t:SetHeight(1) else t:SetWidth(1) end
end
Line("TOPLEFT", "TOPRIGHT", 8, -8, -8, -8, true)
Line("BOTTOMLEFT", "BOTTOMRIGHT", 8, 8, -8, 8, true)
Line("TOPLEFT", "BOTTOMLEFT", 8, -8, 8, 8, false)
Line("TOPRIGHT", "BOTTOMRIGHT", -8, -8, -8, 8, false)

-- Gold gems in the corners
for _, c in ipairs({ { "TOPLEFT", 8, -8 }, { "TOPRIGHT", -8, -8 }, { "BOTTOMLEFT", 8, 8 }, { "BOTTOMRIGHT", -8, 8 } }) do
    local d = a:CreateTexture(nil, "OVERLAY")
    d:SetSize(18, 18)
    d:SetPoint("CENTER", a, c[1], c[2], c[3])
    d:SetTexture("Interface\\AddOns\\PlunderLog\\Media\\gem")
end

-- Ribbon across the top (our own high-resolution art in Media\ribbon.tga)
local MEDIA = "Interface\\AddOns\\PlunderLog\\Media\\"
local ribbon = CreateFrame("Frame", nil, a)
ribbon:SetSize(330, 82)
ribbon:SetPoint("TOP", 0, 30)
local rb = ribbon:CreateTexture(nil, "ARTWORK")
rb:SetAllPoints()
rb:SetTexture(MEDIA .. "ribbon")
local cheer = ribbon:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
cheer:SetPoint("CENTER", 0, 5)
-- Dark lettering on the gold band reads best; WoW's standard font in a bigger size
do
    local ok, set = pcall(cheer.SetFont, cheer, "Fonts\\FRIZQT__.TTF", 17, "")
    if not ok or set == false or not cheer:GetFont() then cheer:SetFontObject("GameFontNormalLarge") end
end
cheer:SetTextColor(0.24, 0.11, 0.01)
cheer:SetShadowColor(1, 0.93, 0.68, 0.7)
if cheer.SetShadowOffset then cheer:SetShadowOffset(1, -1) end

-- The item on a turning sunburst
local iconHolder = CreateFrame("Frame", nil, a)
iconHolder:SetSize(56, 56)
iconHolder:SetPoint("TOPLEFT", 34, -52)

local rays = iconHolder:CreateTexture(nil, "BACKGROUND")
rays:SetTexture("Interface\\Cooldown\\starburst")
rays:SetBlendMode("ADD")
rays:SetVertexColor(1, 0.8, 0.3)
rays:SetSize(170, 170)
rays:SetPoint("CENTER")
local rays2 = iconHolder:CreateTexture(nil, "BACKGROUND")
rays2:SetTexture("Interface\\Cooldown\\starburst")
rays2:SetBlendMode("ADD")
rays2:SetVertexColor(0.85, 0.5, 1)
rays2:SetSize(124, 124)
rays2:SetPoint("CENTER")
local halo = iconHolder:CreateTexture(nil, "BORDER")
halo:SetTexture("Interface\\Cooldown\\star4")
halo:SetBlendMode("ADD")
halo:SetVertexColor(1, 0.9, 0.55)
halo:SetSize(110, 110)
halo:SetPoint("CENTER")

local frameRing = iconHolder:CreateTexture(nil, "ARTWORK")
frameRing:SetPoint("TOPLEFT", -3, 3)
frameRing:SetPoint("BOTTOMRIGHT", 3, -3)
frameRing:SetColorTexture(1, 0.82, 0.32, 1)

local icon = ns.Icon(iconHolder, 56)  -- close to the icon's own size, so it stays sharp
icon:SetPoint("CENTER")
icon:SetFrameLevel(iconHolder:GetFrameLevel() + 2)
icon:EnableMouse(true)
icon:SetScript("OnEnter", function(self)
    if not a.itemId then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. a.itemId)
    GameTooltip:AddLine("Shift-click to link in chat", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
icon:SetScript("OnMouseUp", function() if a.itemId then ns.ItemClick(a.itemId, a.itemLink) end end)

local qtyText = icon:CreateFontString(nil, "OVERLAY", "NumberFontNormalLarge")
qtyText:SetPoint("BOTTOMRIGHT", -3, 3)

-- Text block
local TX = 116
local headline = ns.Text(a, "GameFontHighlightSmall")
headline:SetPoint("TOPLEFT", TX, -42)
headline:SetPoint("RIGHT", -26, 0)
headline:SetTextColor(0.9, 0.82, 1)

local nameText = a:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
nameText:SetJustifyH("LEFT")
nameText:SetPoint("TOPLEFT", headline, "BOTTOMLEFT", 0, -5)
nameText:SetPoint("RIGHT", -26, 0)

local line1 = ns.Text(a, "GameFontHighlightSmall")
line1:SetPoint("TOPLEFT", nameText, "BOTTOMLEFT", 0, -7)
line1:SetPoint("RIGHT", -26, 0)
local line2 = ns.Text(a, "GameFontHighlightSmall")
line2:SetPoint("TOPLEFT", line1, "BOTTOMLEFT", 0, -5)
line2:SetPoint("RIGHT", -26, 0)
local line3 = ns.Text(a, "GameFontHighlightSmall")
line3:SetPoint("TOPLEFT", line2, "BOTTOMLEFT", 0, -4)
line3:SetPoint("RIGHT", -26, 0)

-- Goal bar
local bar = CreateFrame("Frame", nil, a, ns.BD)
bar:SetPoint("TOPLEFT", line3, "BOTTOMLEFT", 0, -6)
bar:SetPoint("RIGHT", -26, 0)
bar:SetHeight(8)
ns.SetFlat(bar, { 0, 0, 0, 0.7 }, { 0.45, 0.35, 0.18, 1 })
local fill = bar:CreateTexture(nil, "ARTWORK")
fill:SetPoint("TOPLEFT", 1, -1)
fill:SetPoint("BOTTOMLEFT", 1, 1)
fill:SetTexture(ns.ART.statusBar)

-- "Your hunt": the numbers behind a rare drop (5% or lower), shown above the buttons
local hunt = CreateFrame("Frame", nil, a)
hunt:SetPoint("BOTTOMLEFT", 22, 52)
hunt:SetPoint("BOTTOMRIGHT", -22, 52)
hunt:SetHeight(58)
local huntBg = hunt:CreateTexture(nil, "BACKGROUND", nil, 3)
huntBg:SetAllPoints()
huntBg:SetColorTexture(1, 0.82, 0.32, 0.06)
local huntTop = hunt:CreateTexture(nil, "BORDER")
huntTop:SetPoint("TOPLEFT"); huntTop:SetPoint("TOPRIGHT"); huntTop:SetHeight(1)
huntTop:SetColorTexture(1, 0.82, 0.32, 0.45)
local huntTitle = ns.Text(hunt, "GameFontNormalSmall", "CENTER")
huntTitle:SetPoint("TOP", 0, -5)
local huntTiles = {}
for i = 1, 4 do
    local tile = CreateFrame("Frame", nil, hunt)
    tile:SetSize(1, 34)
    tile.value = tile:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    tile.value:SetPoint("TOP", 0, 0)
    tile.label = ns.Text(tile, "GameFontDisableSmall", "CENTER")
    tile.label:SetPoint("TOP", tile.value, "BOTTOM", 0, -2)
    huntTiles[i] = tile
end
hunt:SetScript("OnSizeChanged", function(self, w)
    local cw = (w or self:GetWidth() or 360) / 4
    for i, tile in ipairs(huntTiles) do
        tile:ClearAllPoints()
        tile:SetPoint("TOP", self, "TOPLEFT", cw * (i - 0.5), -20)
        tile:SetWidth(cw)
    end
end)
hunt:GetScript("OnSizeChanged")(hunt, AW - 44)
hunt:Hide()

-- All-time numbers for an item: time farmed, sessions, kills, gold earned while farming it
local function HuntStats(id)
    local timeFarmed, sessions, gold = 0, 0, 0
    for _, e in ipairs(ns.ItemSessions(id)) do
        sessions = sessions + 1
        timeFarmed = timeFarmed + (e.stats.time or 0)
        if e.live then
            local _, market, money = ns.SessionTotals()
            gold = gold + market + money
        elseif e.rec then
            gold = gold + (e.rec.market or 0) + (e.rec.money or 0)
        end
    end
    local kills = ns.ItemOdds(id, "life")
    local drops = 0
    for npc in pairs(ns.trackMobs[id] or {}) do
        local m = ns.db.mobLoot[npc]
        drops = drops + (m and m.i and m.i[id] or 0)
    end
    return { time = timeFarmed, sessions = sessions, kills = kills, gold = gold, drops = drops }
end

local function Ordinal(n)
    local s = { "st", "nd", "rd" }
    local m = n % 100
    return n .. ((m >= 11 and m <= 13) and "th" or s[n % 10] or "th")
end

-- Buttons
local keepBtn = ns.Button(a, "Keep farming", 120, 24, function() a:Hide() end, "accent")
keepBtn:SetPoint("BOTTOMRIGHT", a, "BOTTOM", -5, 18)
local stopBtn = ns.Button(a, "Stop tracking", 120, 24, function()
    if a.itemId then ns.Untrack(a.itemId) end
    a:Hide()
end)
stopBtn:SetPoint("BOTTOMLEFT", a, "BOTTOM", 5, 18)
stopBtn.tip = { "Stop tracking", "Stops tracking this item. The session keeps running." }

local close = ns.CloseButton(a, function() a:Hide() end)
close:SetPoint("TOPRIGHT", -8, -8)

----------------------------------------------------------------
-- Sparkles (drift up from the item) and confetti (rains down)
----------------------------------------------------------------
local SPARKLES, CONFETTI = {}, {}
for i = 1, 16 do
    local s = a:CreateTexture(nil, "ARTWORK")
    s:SetTexture("Interface\\Cooldown\\star4")
    s:SetBlendMode("ADD")
    s:Hide()
    SPARKLES[i] = s
end
local CONF_COLS = { { 1, 0.82, 0.2 }, { 0.75, 0.45, 1 }, { 0.35, 0.9, 0.55 }, { 0.35, 0.65, 1 }, { 1, 0.45, 0.65 }, { 1, 1, 1 } }
for i = 1, 36 do
    local c = a:CreateTexture(nil, "BACKGROUND", nil, 7) -- behind the text, over the sky
    c:SetColorTexture(1, 1, 1, 1)
    c:Hide()
    CONFETTI[i] = c
end

local function ResetSparkle(s, t0)
    s.t0 = t0
    s.life = 1.2 + math.random() * 1.2
    s.x = 62 + (math.random() - 0.5) * 46
    s.y = -80 + (math.random() - 0.5) * 30
    s.vx = (math.random() - 0.5) * 50
    s.vy = 30 + math.random() * 45
    s.size = 8 + math.random() * 10
    local warmTint = math.random() < 0.7
    s:SetVertexColor(warmTint and 1 or 0.8, warmTint and 0.85 or 0.6, warmTint and 0.45 or 1)
end

local function ResetConfetto(c, t0)
    c.t0 = t0
    c.x = 14 + math.random() * (AW - 28)
    c.y = -10 - math.random() * 40
    c.vy = 55 + math.random() * 60
    c.sway = 8 + math.random() * 14
    c.phase = math.random() * 6.28
    c.spin = (math.random() - 0.5) * 8
    c.w, c.h = 4 + math.random() * 4, 7 + math.random() * 5
    local col = CONF_COLS[math.random(#CONF_COLS)]
    c:SetVertexColor(col[1], col[2], col[3], 0.95)
    c:SetSize(c.w, c.h)
end

----------------------------------------------------------------
-- Animation: pop in, turn the sunburst, sparkle, confetti, fade out
----------------------------------------------------------------
local HOLD = 14      -- seconds before fading out (paused while hovered)
local CONFETTI_FOR = 4
local t, fadeT = 0, nil
a:SetScript("OnShow", function(self)
    t, fadeT = 0, nil
    self:SetAlpha(0)
    for i, s in ipairs(SPARKLES) do ResetSparkle(s, i * 0.12); s:Hide() end
    for i, c in ipairs(CONFETTI) do ResetConfetto(c, math.random() * 1.2); c:Hide() end
end)
a:SetScript("OnUpdate", function(self, el)
    t = t + el
    -- Pop-in with a little bounce
    if t < 0.4 then
        local p = t / 0.4
        local s = 0.6 + 0.5 * math.sin(p * math.pi * 0.8)
        self:SetScale(math.max(0.6, math.min(1.1, s)) * (ns.opt.mainScale or 1))
        self:SetAlpha(math.min(1, p * 2.5))
    elseif not fadeT then
        self:SetScale(ns.opt.mainScale or 1)
        self:SetAlpha(1)
    end
    -- Sunburst turns, halo breathes
    if rays.SetRotation then rays:SetRotation(t * 0.35); rays2:SetRotation(-t * 0.5) end
    local pulse = 0.5 + 0.5 * math.sin(t * 3)
    rays:SetAlpha(0.35 + 0.25 * pulse)
    rays2:SetAlpha(0.25 + 0.2 * (1 - pulse))
    halo:SetAlpha(0.45 + 0.4 * pulse)
    frameRing:SetAlpha(0.75 + 0.25 * pulse)
    ribbon:SetScale(1 + 0.02 * math.sin(t * 2.2))
    -- Sparkles drift up from the item (fewer after the first seconds)
    for _, s in ipairs(SPARKLES) do
        local age = t - s.t0
        if age >= 0 then
            if age > s.life then
                if t < 8 or math.random() < 0.3 then ResetSparkle(s, t) else s:Hide(); s.t0 = t + 1 end
            else
                local p = age / s.life
                s:ClearAllPoints()
                s:SetPoint("CENTER", self, "TOPLEFT", s.x + s.vx * age, s.y + s.vy * age)
                s:SetSize(s.size * (1 - p * 0.5), s.size * (1 - p * 0.5))
                s:SetAlpha(math.sin(p * math.pi) * 0.9)
                s:Show()
            end
        end
    end
    -- Confetti rains down for the first few seconds
    for _, c in ipairs(CONFETTI) do
        local age = t - c.t0
        if age >= 0 and t < CONFETTI_FOR + 3 then
            local y = c.y - c.vy * age
            if y < -((self:GetHeight() or AH) - 12) then
                if t < CONFETTI_FOR then ResetConfetto(c, t) else c:Hide() end
            else
                c:ClearAllPoints()
                c:SetPoint("CENTER", self, "TOPLEFT", c.x + math.sin(age * 3 + c.phase) * c.sway, y)
                if c.SetRotation then c:SetRotation(age * c.spin) end
                c:SetAlpha(t > CONFETTI_FOR and math.max(0, 1 - (t - CONFETTI_FOR) / 2) or 1)
                c:Show()
            end
        else
            c:Hide()
        end
    end
    -- Fade out
    if not fadeT and t > HOLD and not self:IsMouseOver() then fadeT = 0 end
    if fadeT then
        fadeT = fadeT + el
        local alpha = 1 - fadeT / 1.2
        if self:IsMouseOver() then fadeT = nil; t = HOLD - 3; self:SetAlpha(1)
        elseif alpha <= 0 then self:Hide()
        else self:SetAlpha(alpha) end
    end
end)

----------------------------------------------------------------
-- Fill and show
----------------------------------------------------------------
local lastShownAt, lastQty = 0, 0
local lastHunt

local COMMON_DROP = 0.30   -- drop chance from which a tracked item gets the small popup
ns.COMMON_DROP = COMMON_DROP

local function Show(info, preview)
    local id = info.id
    local elapsed = ns.SessionElapsed()

    -- Several stacks from one loot window: add them up instead of re-popping
    local now = GetTime()
    local merge = a:IsShown() and (now - lastShownAt) < 3 and a.itemId == id
    lastShownAt = now
    lastQty = merge and (lastQty + (info.qty or 1)) or (info.qty or 1)
    a.itemId, a.itemLink = id, info.link

    icon:SetIcon(ns.ItemIcon(id))
    qtyText:SetText(lastQty > 1 and lastQty or "")
    nameText:SetText(info.link or ns.ColoredItemName(id))

    -- Kills it took vs. expected
    local kills = info.kills or 0
    local p = info.p
    if not p or p <= 0 then
        local best = ns.BestTargetMob(id)
        p = best and best.rate > 0 and best.rate / 100 or nil
    end
    local expected = p and math.floor(1 / p + 0.5) or nil

    -- Common drops (30% or more): a small gold popup instead of the big moment.
    -- Getting one is expected, so the fanfare is saved for the rare finds.
    local quest = info.quest
    if p and p >= COMMON_DROP and not preview and not quest then
        lastShownAt = 0
        local st = ns.LiveItemStats(id)
        local goal = ns.GetGoal(id)
        local bits = {}
        bits[#bits + 1] = kills > 0 and string.format("after %d %s", kills, kills == 1 and "kill" or "kills") or nil
        if st.drops > 0 then bits[#bits + 1] = st.drops .. " this session" end
        if goal then
            local have = ns.GetItemCount(id)
            bits[#bits + 1] = (have >= goal and ns.Color(GREEN, "goal " .. have .. "/" .. goal) or ("goal " .. have .. "/" .. goal))
        end
        ShowToast(ns.ItemQuality and ns.ItemQuality(id) or 1, id, info.link, info.qty or 1, false, {
            head = ns.Color("ffffd100", "Tracked item looted"),
            value = ns.Color(G, table.concat(bits, "  -  ")),
        })
        if ns.opt.sound and PlaySound then
            pcall(PlaySound, (SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND) or 120, "SFX")
        end
        if ns.opt.chat then
            ns.Print(string.format("%s looted after %d kill%s.", info.link or ns.ColoredItemName(id), kills, kills == 1 and "" or "s"))
        end
        return
    end

    -- The facts: how many kills it took, and how that compares with other players
    if quest then
        cheer:SetText("Quest items complete!")
    elseif not merge then
        cheer:SetText(kills > 0 and string.format("Dropped after %s %s", BreakUpLargeNumbers and BreakUpLargeNumbers(kills) or kills, kills == 1 and "kill" or "kills")
            or "It dropped!")
    end
    local compare
    if p and kills > 0 then
        local faster = (1 - p) ^ kills  -- share of players who'd still be farming after this many kills
        if faster >= 0.5 then
            compare = string.format("Faster than %d%% of players", math.floor(faster * 100 + 0.5))
        else
            compare = string.format("It took longer than for %d%% of players", math.floor((1 - faster) * 100 + 0.5))
        end
    end
    if quest then
        qtyText:SetText(quest.need > 1 and quest.need or "")
        headline:SetText(string.format("All %d collected!", quest.need))
        line1:SetText(ns.Color(G, "For ") .. ns.Color("ffffd100", quest.quest) .. ns.Color(G, "  -  time to turn it in"))
    else
        headline:SetText((preview and "Preview  -  " or "") .. (compare or "You looted the item you've been farming!"))
        local from = info.npc and (ns.Color(G, "From ") .. ns.MobName(info.npc)) or ""
        line1:SetText(from .. (expected and ns.Color(G, (from ~= "" and "  -  " or "") .. "1 in " .. (BreakUpLargeNumbers and BreakUpLargeNumbers(expected) or expected) .. " kills on average") or ""))
    end

    -- Value and session
    local vendor, ah = ns.ItemPrices(info.link, id)
    local each = ah or vendor
    local worthQty = quest and quest.need or lastQty
    local worth = (each and each > 0) and (ns.Color(G, "Worth ") .. ns.FormatMoney(each * worthQty, true) ..
        ns.Color(G, ah and "  (auction price)" or "  (vendor price)")) or ns.Color(G, "Soulbound or no known price")
    line2:SetText(worth)
    local st = ns.LiveItemStats(id)
    line3:SetText(ns.Color(G, "This session: ") .. ns.Color(GREEN, st.drops) .. ns.Color(G, " looted  -  ") ..
        ns.Color(W, ns.FormatTime(elapsed)) .. ns.Color(G, " farmed"))

    -- Goal
    local goal = ns.GetGoal(id)
    if goal then
        local have = ns.GetItemCount(id)
        bar:Show()
        local pct = math.min(1, have / goal)
        local w = AW - TX - 26 - 2
        fill:SetWidth(math.max(1, w * pct))
        if have >= goal then fill:SetVertexColor(0.33, 0.87, 0.53) else fill:SetVertexColor(0.91, 0.69, 0.30) end
        line3:SetText(line3:GetText() .. ns.Color(G, "   goal ") .. ns.Color(have >= goal and GREEN or W, have .. "/" .. goal))
    else
        bar:Hide()
    end

    -- Rare drops (5% or lower): the whole hunt in numbers, from the hunt ledger
    if p and p <= 0.05 and not quest then
        local h
        if info.hunt then
            local d = info.hunt
            h = { time = d.time, kills = d.kills, sessions = d.sessions, gold = d.gold, drops = d.drops,
                  started = d.started, allTime = d.allTime, allKills = d.allKills }
        else
            h = HuntStats(id)
        end
        if preview and h.kills == 0 then h.kills = kills end
        local sub = ""
        if h.drops and h.drops > 1 then
            sub = "  -  your " .. Ordinal(h.drops) .. " one"
        elseif h.started and h.started > 0 then
            local days = math.floor((time() - h.started) / 86400)
            sub = days >= 2 and ("  -  " .. days .. " days in the making") or (days == 1 and "  -  since yesterday" or "  -  all today")
        end
        huntTitle:SetText(ns.Color("ffffd100", "Your hunt") .. ns.Color(G, sub))
        local function Num(n) return BreakUpLargeNumbers and BreakUpLargeNumbers(n) or tostring(n) end
        local vals = {
            { ns.FormatDuration(h.time), "farmed" },
            { Num(h.kills), "kills" },
            { Num(h.sessions), h.sessions == 1 and "session" or "sessions" },
            { ns.FormatMoney(h.gold, true), "earned meanwhile" },
        }
        for i, v in ipairs(vals) do
            huntTiles[i].value:SetText(v[1])
            huntTiles[i].label:SetText(v[2])
        end
        hunt:Show()
        a:SetHeight(AH + 66)
        lastHunt = h
    else
        hunt:Hide()
        a:SetHeight(AH)
        lastHunt = nil
    end

    if not merge then
        if ns.opt.alert then
            if a:IsShown() then a:Hide() end
            a:Show()
        end
        if lastHunt and not preview and ns.opt.chat then
            local h = lastHunt
            ns.Print(string.format("your hunt for %s: %s farmed over %d %s, %s kills, %s earned along the way.",
                info.link or ns.ColoredItemName(id), ns.FormatDuration(h.time), h.sessions, h.sessions == 1 and "session" or "sessions",
                BreakUpLargeNumbers and BreakUpLargeNumbers(h.kills) or h.kills, ns.FormatMoney(h.gold, true)))
            if h.drops and h.drops > 1 and h.allTime then
                ns.Print(string.format("all time: %d looted, %s farmed, %s kills.", h.drops, ns.FormatDuration(h.allTime),
                    BreakUpLargeNumbers and BreakUpLargeNumbers(h.allKills or 0) or (h.allKills or 0)))
            end
        end
        PlayDing()
        if ns.opt.chat and not preview then
            if quest then
                ns.Print(string.format("quest items complete: %d/%d %s for \"%s\". You can stop tracking it with the X on its tab.",
                    quest.have, quest.need, ns.ColoredItemName(id), quest.quest))
            else
                ns.Print(string.format("%s looted after %d kill%s%s!", info.link or ns.ColoredItemName(id),
                    kills, kills == 1 and "" or "s", info.npc and (" from " .. ns.MobName(info.npc)) or ""))
            end
        end
    end
end

-- Quest items: the drop that completes the quest objective gets the big moment
-- (once the quest log has caught up), not the usual drop popup.
local pendingQuest, questShownAt = {}, {}
ns.OnTargetLooted = function(info)
    local id = info.id
    if questShownAt[id] and GetTime() - questShownAt[id] < 6 then return end   -- already celebrated
    local q = ns.QuestNeed and ns.QuestNeed(id)
    if q and q.have < q.need and q.have + (info.qty or 1) >= q.need then
        pendingQuest[id] = info
        if C_Timer then
            C_Timer.After(3, function()
                -- the quest log never confirmed it: show the normal popup after all
                if pendingQuest[id] == info then pendingQuest[id] = nil; Show(info) end
            end)
        end
        return
    end
    Show(info)
end

function ns.OnQuestItemsDone(id, q)
    local info = pendingQuest[id]
    pendingQuest[id] = nil
    if not info then
        local best = ns.BestTargetMob(id)
        info = { id = id, qty = 1, kills = (ns.TargetOdds(id)), p = best and best.rate > 0 and best.rate / 100 or nil }
    end
    info.quest = q
    questShownAt[id] = GetTime()
    lastShownAt = 0   -- never merge into an earlier popup
    Show(info)
end

-- /plog test and the Settings "Preview" button
function ns.PreviewAlert()
    local id = ns.db.target or 2589 -- Linen Cloth if nothing is tracked
    local best
    for _, r in ipairs(ns.GetDrops(id)) do if not best or r.rate > best.rate then best = r end end
    Show({
        id = id,
        qty = 1,
        kills = 23,
        npc = best and best.creatureId,
        p = best and best.rate > 0 and best.rate / 100 or nil,
    }, true)
    if not ns.opt.alert then a:Show() end
end

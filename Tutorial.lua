-- PlunderLog - Tutorial.lua
-- First-time welcome window and a short beginner tour of the addon.
-- /plog tour, the About page and the Options page can start it again.

local ADDON, ns = ...
local C = ns.C
local UI = ns.UI

local GOLD, GREY, WHITE = "ffffd100", "ff9a968c", "ffffffff"
local DEMO_ITEM = 10822   -- Dark Whelpling: where it all started

local function col(hex, t) return "|c" .. hex .. t .. "|r" end
local function T() return UI and UI.tour or {} end

----------------------------------------------------------------
-- Highlight: a pulsing gold frame around whatever a step talks about
----------------------------------------------------------------
local glow = CreateFrame("Frame", nil, UIParent, ns.BD)
glow:SetFrameStrata("FULLSCREEN_DIALOG")
glow:SetFrameLevel(40)
glow:EnableMouse(false)
glow:Hide()
if glow.SetBackdrop then
    glow:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16 })
    glow:SetBackdropBorderColor(1, 0.82, 0, 1)
end
local glowFill = glow:CreateTexture(nil, "BACKGROUND")
glowFill:SetPoint("TOPLEFT", 4, -4)
glowFill:SetPoint("BOTTOMRIGHT", -4, 4)
glowFill:SetColorTexture(1, 0.82, 0, 0.08)
glow.t = 0
glow:SetScript("OnUpdate", function(self, e)
    self.t = self.t + e
    local a = 0.55 + 0.45 * math.sin(self.t * 4)
    if self.SetBackdropBorderColor then self:SetBackdropBorderColor(1, 0.82, 0, a) end
    glowFill:SetAlpha(0.5 + 0.5 * a)
end)

local function HighlightOn(target, pad)
    if not target or not target.IsShown or not target:IsShown() then glow:Hide(); return end
    pad = pad or 6
    glow:ClearAllPoints()
    glow:SetPoint("TOPLEFT", target, "TOPLEFT", -pad, pad)
    glow:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", pad, -pad)
    glow:Show()
end

----------------------------------------------------------------
-- The step card
----------------------------------------------------------------
local card = CreateFrame("Frame", "PlunderLogTourCard", UIParent, ns.BD)
card:SetSize(330, 210)
card:SetFrameStrata("FULLSCREEN_DIALOG")
card:SetFrameLevel(50)
card:SetClampedToScreen(true)
card:EnableMouse(true)
card:Hide()
ns.SetBackdrop(card, { 0.06, 0.05, 0.04, 0.97 }, { 1, 0.82, 0, 0.9 })

local cardGlow = card:CreateTexture(nil, "BORDER")
cardGlow:SetPoint("TOPLEFT", 5, -5)
cardGlow:SetPoint("TOPRIGHT", -5, -5)
cardGlow:SetHeight(34)
cardGlow:SetColorTexture(C.amber[1], C.amber[2], C.amber[3], 0.12)

local stepIcon = ns.Icon(card, 26)
stepIcon:SetPoint("TOPLEFT", 14, -12)

local stepTitle = card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
stepTitle:SetPoint("LEFT", stepIcon, "RIGHT", 8, 0)
stepTitle:SetPoint("RIGHT", card, "RIGHT", -40, 0)
stepTitle:SetJustifyH("LEFT")

local counter = card:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
counter:SetPoint("TOPRIGHT", -14, -18)

local div = ns.Divider(card, 0.4)
div:SetPoint("TOPLEFT", 14, -46)
div:SetPoint("TOPRIGHT", -14, -46)

local body = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
body:SetPoint("TOPLEFT", 16, -56)
body:SetPoint("RIGHT", card, "RIGHT", -16, 0)
body:SetJustifyH("LEFT")
body:SetJustifyV("TOP")
if body.SetWordWrap then body:SetWordWrap(true) end
if body.SetSpacing then body:SetSpacing(2) end

-- Dots that show how far along you are
local dots = {}

local Tour = { i = 0 }
ns.Tour = Tour

local backBtn = ns.Button(card, "Back", 70, 24, function() Tour.Go(Tour.i - 1) end)
backBtn:SetPoint("BOTTOMLEFT", 12, 12)
local nextBtn = ns.Button(card, "Next", 90, 24, function() Tour.Go(Tour.i + 1) end, "accent")
nextBtn:SetPoint("BOTTOMRIGHT", -12, 12)
local skipBtn = ns.Button(card, "Skip tour", 80, 24, function() Tour.Stop() end)
skipBtn:SetPoint("RIGHT", nextBtn, "LEFT", -6, 0)

-- Optional extra button some steps use (for example "Show me")
local extraBtn = ns.Button(card, "Show me", 110, 24, function() if Tour.extra then Tour.extra() end end)
extraBtn:SetPoint("BOTTOMLEFT", backBtn, "TOPLEFT", 0, 8)
local extraBtn2 = ns.Button(card, "Show me", 110, 24, function() if Tour.extra2 then Tour.extra2() end end)
extraBtn2:SetPoint("LEFT", extraBtn, "RIGHT", 8, 0)

local function SetLabel(b, text)
    if b.label then b.label:SetText(text) elseif b.SetText then b:SetText(text) end
end

----------------------------------------------------------------
-- Steps
----------------------------------------------------------------
local function MainShown() return UI.frame and UI.frame:IsShown() end
local function OpenFind()
    if ns.ShowHome then ns.ShowHome() end
end
local function OpenDemoItem()
    if not MainShown() and ns.ShowHome then ns.ShowHome() end
    UI.ShowPage("find")
    UI.SelectItem(DEMO_ITEM)
end
local function OpenSession()
    if not MainShown() and ns.ShowHome then ns.ShowHome() end
    UI.ShowPage("session")
end

local STEPS = {
    {
        icon = "Interface\\Icons\\INV_Misc_Coin_02",
        title = "Welcome to PlunderLog",
        text = "PlunderLog helps you farm: it tells you " .. col(GOLD, "who drops an item") .. ", " ..
            col(GOLD, "where they are") .. ", and keeps count of your " .. col(GOLD, "kills, loot and gold") ..
            " while you play.\n\nThis tour takes about a minute. You can leave at any time.",
        open = OpenFind,
        anchor = "main",
    },
    {
        icon = "Interface\\Icons\\INV_Misc_Spyglass_03",
        title = "Find an item",
        text = "Type any item name in the " .. col(GOLD, "search box") .. ", or browse the categories on the left.\n\n" ..
            "Tip: you can also shift-click an item from your bags or chat to look it up.",
        open = OpenFind,
        target = function() return T().left end,
        anchor = "main",
    },
    {
        icon = "Interface\\Icons\\INV_Misc_Head_Dragon_Black",
        title = "Who drops it",
        text = "Here is an example: the " .. col(GOLD, "Dark Whelpling") .. ".\n\n" ..
            "This list shows every monster that drops it and how often. " ..
            col(GOLD, "Click a monster") .. " to see where it spawns on your world map.",
        open = OpenDemoItem,
        target = function() return T().mobList end,
        anchor = "main",
    },
    {
        icon = "Interface\\Icons\\INV_Misc_Note_01",
        title = "Track it",
        text = col(GOLD, "Track this") .. " starts counting kills and odds for the item. You can track up to 8 items at once.\n\n" ..
            col(GOLD, "Bookmark") .. " just saves it for later, without tracking.",
        open = OpenDemoItem,
        target = function() return T().farmBtn end,
        anchor = "main",
    },
    {
        icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
        title = "The tracker",
        text = "While you farm, this small window stays on screen. The " .. col(GOLD, "luck meter") ..
            " shows how your kill count compares with other players, and the bottom line tells you how it's going.\n\n" ..
            "Drag it to move it, and drag the bottom-right corner to resize it.",
        open = function()
            ns.tourShowHud = true
            if ns.UpdateTracker then ns.UpdateTracker() end
        end,
        target = function() return _G.PlunderLogTracker end,
        anchor = "tracker",
    },
    {
        icon = "Interface\\Icons\\Spell_Holy_BorrowedTime",
        title = "Farming sessions",
        text = col(GOLD, "Start") .. " a session to time your farming: kills per hour, loot value and gold per hour.\n\n" ..
            "Pause when you take a break. A paused session is kept, even after you log out.",
        open = OpenSession,
        target = function() return T().startBtn end,
        anchor = "main",
    },
    {
        icon = "Interface\\Icons\\Ability_DualWield",
        title = "Your kills",
        text = "Every monster you loot is counted here.\n\n" ..
            "Forgot to start counting, or counted too much? Use " .. col(GOLD, "- and +") ..
            " to fix the numbers for this session or for all time.",
        open = OpenSession,
        target = function() return T().killPanel end,
        anchor = "main",
    },
    {
        icon = "Interface\\Icons\\INV_Misc_Coin_01",
        title = "Just farming?",
        text = "No special item in mind? " .. col(GOLD, "Start general farming") ..
            " tracks your gold, loot value and best drops without picking an item.\n\n" ..
            "It's on the home page, and in the Options menu.",
        open = OpenFind,
        target = function() return UI.generalBtn end,
        anchor = "main",
    },
    {
        icon = "Interface\\Icons\\INV_Misc_Gem_Variety_01",
        title = "Celebrations",
        text = "When your tracked item finally drops, you get a big celebration window.\n\n" ..
            "Good loot (greens and up, or anything valuable for your level) gets a small popup while you're farming. " ..
            "Try them:",
        open = function() if MainShown() then UI.frame:Hide() end end,
        anchor = "center",
        extra = { "Big moment", function() if ns.PreviewAlert then ns.PreviewAlert() end end },
        extra2 = { "Nice loot", function() if ns.PreviewChime then ns.PreviewChime() end end },
    },
    {
        icon = "Interface\\Icons\\Spell_Holy_HolyBolt",
        title = "You're ready!",
        text = "Type " .. col(GOLD, "/plog") .. " any time to open PlunderLog, or use the minimap button.\n\n" ..
            "Want to see this tour again? It's on the " .. col(GOLD, "About") .. " tab, or type " ..
            col(GOLD, "/plog tour") .. ".\n\nGood luck out there!",
        open = OpenFind,
        anchor = "main",
        last = true,
    },
}
Tour.steps = STEPS

for n = 1, #STEPS do
    local d = card:CreateTexture(nil, "ARTWORK")
    d:SetSize(7, 7)
    d:SetColorTexture(1, 1, 1, 1)
    d:SetPoint("BOTTOM", card, "BOTTOM", (n - (#STEPS + 1) / 2) * 12, 44)
    dots[n] = d
end

local function PlaceCard(step)
    card:ClearAllPoints()
    if step.anchor == "tracker" and _G.PlunderLogTracker and _G.PlunderLogTracker:IsShown() then
        local tr = _G.PlunderLogTracker
        local x = tr:GetCenter() or 0
        if x > (UIParent:GetWidth() or 0) / 2 then
            card:SetPoint("TOPRIGHT", tr, "TOPLEFT", -18, 0)
        else
            card:SetPoint("TOPLEFT", tr, "TOPRIGHT", 18, 0)
        end
    elseif step.anchor == "main" and MainShown() then
        local m = UI.frame
        local right = (m:GetRight() or 0) * (m:GetEffectiveScale() or 1)
        local screen = (UIParent:GetRight() or 0) * (UIParent:GetEffectiveScale() or 1)
        if screen - right > 350 then
            card:SetPoint("TOPLEFT", m, "TOPRIGHT", 12, -40)
        else
            card:SetPoint("TOP", m, "BOTTOM", 0, -8)
        end
    else
        card:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
    end
end

function Tour.Go(i)
    if i < 1 then i = 1 end
    if i > #STEPS then Tour.Stop(true); return end
    Tour.i = i
    local step = STEPS[i]
    if step.anchor ~= "tracker" and ns.tourShowHud then
        ns.tourShowHud = nil
        if ns.UpdateTracker then ns.UpdateTracker() end
    end
    if step.open then pcall(step.open) end

    stepIcon:SetIcon(step.icon)
    stepTitle:SetText(step.title)
    counter:SetText(i .. " / " .. #STEPS)
    body:SetText(step.text)
    for n, d in ipairs(dots) do
        if n == i then d:SetVertexColor(1, 0.82, 0, 1) elseif n < i then d:SetVertexColor(0.6, 0.5, 0.25, 1)
        else d:SetVertexColor(0.3, 0.3, 0.3, 1) end
    end
    backBtn:SetShown(i > 1)
    SetLabel(nextBtn, step.last and "Finish" or (i == 1 and "Let's go" or "Next"))
    skipBtn:SetShown(not step.last)

    Tour.extra, Tour.extra2 = step.extra and step.extra[2], step.extra2 and step.extra2[2]
    extraBtn:SetShown(step.extra ~= nil)
    extraBtn2:SetShown(step.extra2 ~= nil)
    if step.extra then SetLabel(extraBtn, step.extra[1]) end
    if step.extra2 then SetLabel(extraBtn2, step.extra2[1]) end

    -- size the card around its text
    local th = body:GetStringHeight() or 60
    if type(th) ~= "number" then th = 60 end
    card:SetHeight(math.max(170, 56 + th + 64 + (step.extra and 32 or 0)))

    PlaceCard(step)
    card:Show()
    local target = step.target and step.target()
    HighlightOn(target, step.anchor == "tracker" and 4 or 6)
    if PlaySound and SOUNDKIT then pcall(PlaySound, i == 1 and SOUNDKIT.IG_QUEST_LOG_OPEN or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON) end
end

function Tour.Stop(finished)
    card:Hide()
    glow:Hide()
    Tour.i = 0
    if ns.tourShowHud then
        ns.tourShowHud = nil
        if ns.UpdateTracker then ns.UpdateTracker() end
    end
    if ns.db then ns.db.tourDone = true end
    if finished then
        print(ns.Color(C.brand, "PlunderLog:") .. " Tour finished. See it again any time with " .. ns.Color(GOLD, "/plog tour") .. ".")
    end
end

-- Escape closes the tour too
if UISpecialFrames then table.insert(UISpecialFrames, "PlunderLogTourCard") end
card:SetScript("OnHide", function()
    glow:Hide()
    if Tour.i > 0 then Tour.Stop() end
end)

function ns.StartTour()
    if not ns.db then return end
    if ns.HideWelcome then ns.HideWelcome() end
    Tour.Go(1)
end

----------------------------------------------------------------
-- First-time welcome window
----------------------------------------------------------------
local wel = CreateFrame("Frame", "PlunderLogWelcome", UIParent, ns.BD)
wel:SetSize(400, 260)
wel:SetPoint("CENTER", 0, 120)
wel:SetFrameStrata("DIALOG")
wel:SetClampedToScreen(true)
wel:EnableMouse(true)
wel:SetMovable(true)
wel:RegisterForDrag("LeftButton")
wel:SetScript("OnDragStart", wel.StartMoving)
wel:SetScript("OnDragStop", wel.StopMovingOrSizing)
wel:Hide()
ns.MakeDialog(wel, "PlunderLog")
if UISpecialFrames then table.insert(UISpecialFrames, "PlunderLogWelcome") end

local rays = wel:CreateTexture(nil, "BORDER")
rays:SetTexture("Interface\\Cooldown\\star4")
rays:SetBlendMode("ADD")
rays:SetVertexColor(1, 0.8, 0.3, 0.45)
rays:SetSize(150, 150)
rays:SetPoint("TOP", 0, -10)

local coin = ns.Icon(wel, 52)
coin:SetPoint("TOP", 0, -44)
coin:SetIcon("Interface\\Icons\\INV_Misc_Coin_02")

local wTitle = wel:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
wTitle:SetPoint("TOP", coin, "BOTTOM", 0, -10)
wTitle:SetText("Welcome, adventurer!")

local wText = wel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
wText:SetPoint("TOP", wTitle, "BOTTOM", 0, -10)
wText:SetWidth(340)
wText:SetJustifyH("CENTER")
if wText.SetSpacing then wText:SetSpacing(2) end
wText:SetText("PlunderLog finds who drops your item, shows where they spawn,\n" ..
    "and counts your kills, loot and gold while you farm.\n\n" ..
    col(GREY, "New here? A quick tour shows you around."))

local wGo = ns.Button(wel, "Take the tour", 140, 28, function() ns.StartTour() end, "accent")
wGo:SetPoint("BOTTOMRIGHT", wel, "BOTTOM", -6, 22)
local wLater = ns.Button(wel, "Maybe later", 140, 28, function()
    wel:Hide()
    print(ns.Color(C.brand, "PlunderLog:") .. " No problem. Type " .. ns.Color(GOLD, "/plog tour") ..
        " or use the About tab whenever you like.")
end)
wLater:SetPoint("BOTTOMLEFT", wel, "BOTTOM", 6, 22)

wel.t = 0
wel:SetScript("OnUpdate", function(self, e)
    self.t = self.t + e
    if rays.SetRotation then rays:SetRotation(self.t * 0.4) end
    rays:SetAlpha(0.35 + 0.15 * math.sin(self.t * 2))
end)

function ns.ShowWelcome()
    if InCombatLockdown and InCombatLockdown() then
        -- wait until combat ends
        local w = CreateFrame("Frame")
        w:RegisterEvent("PLAYER_REGEN_ENABLED")
        w:SetScript("OnEvent", function(self) self:UnregisterAllEvents(); ns.ShowWelcome() end)
        return
    end
    wel.t = 0
    wel:Show()
    if PlaySound and SOUNDKIT then pcall(PlaySound, SOUNDKIT.IG_QUEST_LOG_OPEN) end
end

function ns.HideWelcome() wel:Hide() end

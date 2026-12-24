-- PlunderLog - OptionsPanel.lua
-- PlunderLog's page in the game's Options > AddOns list, and its entry in the
-- minimap's AddOns button (addon compartment).

local ADDON, ns = ...
local C = ns.C

local panel = CreateFrame("Frame", "PlunderLogOptionsPanel")
panel.name = "PlunderLog"
panel:Hide()

local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
title:SetPoint("TOPLEFT", 18, -18)
title:SetText(ns.Color(C.brand, "Plunder") .. "|cffffffffLog|r")
local sub = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 2, -4)
sub:SetText("v" .. ns.version .. "  -  by Belorelian <Order of the Lightforged>")
local desc = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
desc:SetPoint("TOPLEFT", sub, "BOTTOMLEFT", 0, -12)
desc:SetWidth(560)
desc:SetJustifyH("LEFT")
if desc.SetWordWrap then desc:SetWordWrap(true) end
desc:SetText("Find out who drops an item, track it kill by kill with a luck meter, see where monsters spawn, and know what your farm is worth.")

local function Button(text, w, onClick)
    local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    b:SetSize(w, 26)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

-- Close the game menu/options before opening our own window
local function CloseOptions()
    if SettingsPanel and SettingsPanel:IsShown() and HideUIPanel then pcall(HideUIPanel, SettingsPanel) end
    if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() and HideUIPanel then pcall(HideUIPanel, InterfaceOptionsFrame) end
    if GameMenuFrame and GameMenuFrame:IsShown() and HideUIPanel then pcall(HideUIPanel, GameMenuFrame) end
end

local b1 = Button("Open PlunderLog", 160, function() CloseOptions(); ns.ShowHome() end)
b1:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", 0, -16)
local b2 = Button("All settings", 140, function() CloseOptions(); ns.ShowMain("settings") end)
b2:SetPoint("LEFT", b1, "RIGHT", 8, 0)
local b3 = Button("Start general farming", 180, function() CloseOptions(); ns.StartGeneralSession() end)
b3:SetPoint("LEFT", b2, "RIGHT", 8, 0)
local b4 = Button("Take the tour", 130, function() CloseOptions(); if ns.StartTour then ns.StartTour() else ns.TourMissing() end end)
b4:SetPoint("LEFT", b3, "RIGHT", 8, 0)

local checks = {}
local y = -150
local function Check(text, get, set, tip)
    local ok, c = pcall(CreateFrame, "CheckButton", nil, panel, "UICheckButtonTemplate")
    if not ok then return end
    c:SetSize(26, 26)
    c:SetPoint("TOPLEFT", 16, y)
    local label = (type(c.Text) == "table" and c.Text) or (type(c.text) == "table" and c.text)
        or c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    label:ClearAllPoints()
    label:SetPoint("LEFT", c, "RIGHT", 4, 1)
    label:SetFontObject("GameFontHighlight")
    label:SetText(text)
    c:SetScript("OnClick", function(self) set(self:GetChecked() and true or false) end)
    if tip then
        c:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(text, 1, 1, 1)
            GameTooltip:AddLine(tip, nil, nil, nil, true)
            GameTooltip:Show()
        end)
        c:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    checks[#checks + 1] = function() c:SetChecked(get() and true or false) end
    y = y - 30
end

local function Opt(key) return function() return ns.opt and ns.opt[key] end end
local function SetOpt(key) return function(v) ns.opt[key] = v; ns.Fire("options") end end

local head = panel:CreateFontString(nil, "OVERLAY", "GameFontNormal")
head:SetPoint("TOPLEFT", 18, y + 22)
head:SetText("Quick settings")
Check("Show the tracker window", function() return ns.db and ns.db.hud.shown end,
    function(v) ns.db.hud.shown = v; ns.Fire("hud") end)
Check("Show the minimap button", function() return ns.db and not ns.db.minimap.hide end,
    function(v) ns.db.minimap.hide = not v; ns.Fire("minimap") end)
Check("Sounds (big DING, chimes)", Opt("sound"), SetOpt("sound"))
Check("Auto-start a session when tracking an item", Opt("autoStart"), SetOpt("autoStart"))
Check("Use auction prices (Auctionator)", Opt("useAH"), SetOpt("useAH"))
Check("Lock the tracker in place", Opt("lockHud"), SetOpt("lockHud"))

local note = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
note:SetPoint("TOPLEFT", 18, y - 6)
note:SetWidth(560)
note:SetJustifyH("LEFT")
if note.SetWordWrap then note:SetWordWrap(true) end
note:SetText("More settings (Nice Loot popups, tracker size, combat behaviour) are on the Settings tab in PlunderLog. Type /plog help in chat for all commands.")

panel:SetScript("OnShow", function() for _, c in ipairs(checks) do c() end end)

local category
if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
    local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, panel, "PlunderLog")
    if ok and cat then
        category = cat
        pcall(Settings.RegisterAddOnCategory, cat)
    end
elseif InterfaceOptions_AddCategory then
    pcall(InterfaceOptions_AddCategory, panel)
end
ns.settingsCategory = category

-- The AddOns button on the minimap (addon compartment), if the game has one
function PlunderLog_OnAddonCompartmentClick(_, button)
    if not ns.db then return end
    if button == "RightButton" then ns.ShowMain("settings") else ns.ToggleMain() end
end
function PlunderLog_OnAddonCompartmentEnter(_, frame)
    GameTooltip:SetOwner(frame, "ANCHOR_LEFT")
    GameTooltip:SetText(ns.Color(C.brand, "Plunder") .. "Log", 1, 1, 1)
    GameTooltip:AddLine("Left-click: open / close", 0.91, 0.69, 0.30)
    GameTooltip:AddLine("Right-click: settings", 0.91, 0.69, 0.30)
    GameTooltip:Show()
end
function PlunderLog_OnAddonCompartmentLeave() GameTooltip:Hide() end

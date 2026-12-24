-- PlunderLog - Minimap.lua
-- Classic minimap button. Named "...MinimapButton" so button-collector
-- addons (MinimapButtonButton and similar) pick it up automatically.

local ADDON, ns = ...
local C = ns.C
local G, GREEN, BRAND = C.grey, C.green, C.brand

local btn = CreateFrame("Button", "PlunderLogMinimapButton", Minimap)
btn:SetSize(31, 31)
btn:SetFrameStrata("MEDIUM")
btn:SetFrameLevel(8)
btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
btn:RegisterForDrag("LeftButton")
btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

local bg = btn:CreateTexture(nil, "BACKGROUND")
bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
bg:SetSize(20, 20)
bg:SetPoint("TOPLEFT", 7, -5)

local icon = btn:CreateTexture(nil, "ARTWORK")
icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02")
icon:SetSize(17, 17)
icon:SetPoint("TOPLEFT", 7, -6)
icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
btn.icon = icon

local border = btn:CreateTexture(nil, "OVERLAY")
border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
border:SetSize(53, 53)
border:SetPoint("TOPLEFT")

-- Position on the minimap edge (round or square minimaps)
local function UpdatePosition()
    local angle = math.rad(ns.db and ns.db.minimap.angle or 200)
    local x, y = math.cos(angle), math.sin(angle)
    local w = (Minimap:GetWidth() / 2) + 5
    local h = (Minimap:GetHeight() / 2) + 5
    local shape = GetMinimapShape and GetMinimapShape() or "ROUND"
    if shape == "SQUARE" then
        -- push out to the square's edge
        local m = math.max(math.abs(x), math.abs(y))
        x, y = x / m, y / m
        x = math.max(-1, math.min(1, x * 1.0))
        y = math.max(-1, math.min(1, y * 1.0))
    end
    btn:ClearAllPoints()
    btn:SetPoint("CENTER", Minimap, "CENTER", x * w, y * h)
end
ns.UpdateMinimapButton = UpdatePosition

local function OnDragUpdate()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    ns.db.minimap.angle = math.deg(math.atan2(cy - my, cx - mx)) % 360
    UpdatePosition()
end

btn:SetScript("OnDragStart", function(self)
    if not ns.db then return end
    self:SetScript("OnUpdate", OnDragUpdate)
    icon:SetTexCoord(0, 1, 0, 1)
end)
btn:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
end)

btn:SetScript("OnMouseDown", function() icon:SetPoint("TOPLEFT", 8, -7) end)
btn:SetScript("OnMouseUp", function() icon:SetPoint("TOPLEFT", 7, -6) end)

btn:SetScript("OnClick", function(self, button)
    if not ns.db then return end
    if button == "RightButton" then
        ns.ShowMain("settings")
    elseif IsShiftKeyDown() then
        ns.SessionToggle()
    else
        ns.ToggleMain()
    end
end)

btn:SetScript("OnEnter", function(self)
    if not ns.db then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText(ns.Color(BRAND, "Plunder") .. "Log", 1, 1, 1)
    local s = ns.db.session
    local state = s.active and ns.Color(GREEN, "running") or (ns.SessionStarted() and ns.Color("ffff8040", "paused") or ns.Color(G, "not started"))
    GameTooltip:AddDoubleLine("Session", ns.FormatTime(ns.SessionElapsed()) .. "  " .. state, 0.8, 0.8, 0.8, 1, 1, 1)
    GameTooltip:AddDoubleLine("Kills", s.killsTotal .. " session / " .. ns.TotalKills() .. " all-time", 0.8, 0.8, 0.8, 1, 1, 1)
    if #ns.db.tracked > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(#ns.db.tracked == 1 and "Tracking" or ("Tracking " .. #ns.db.tracked .. " items"), 0.91, 0.69, 0.30)
        for _, id in ipairs(ns.db.tracked) do
            local kills = ns.TargetOdds(id)
            GameTooltip:AddDoubleLine(ns.ColoredItemName(id), kills .. " since drop", 0.8, 0.8, 0.8, 1, 1, 1)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Left-click: open / close", 0.91, 0.69, 0.30)
    GameTooltip:AddLine("Shift-click: start / pause session", 0.91, 0.69, 0.30)
    GameTooltip:AddLine("Right-click: settings", 0.91, 0.69, 0.30)
    GameTooltip:AddLine("Drag: move around the minimap", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

local function Apply()
    if not ns.db then return end
    if ns.db.minimap.hide then btn:Hide() else btn:Show() end
end

ns.OnChange(function(what) if what == "minimap" then Apply() end end)

local prevInit = ns.OnInit
function ns.OnInit()
    if prevInit then prevInit() end
    ns.db.minimap = ns.db.minimap or { angle = 200, hide = false }
    UpdatePosition()
    Apply()
end

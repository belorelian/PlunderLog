-- PlunderLog - Map.lua
-- Click a monster in PlunderLog to see where it spawns: every known spawn
-- point is drawn on the world map, and a waypoint marks the busiest spot.
--
-- Two sources:
--   Data/Spawns.lua   spawn points in world coordinates (EK and Kalimdor);
--                     turned into zone map positions here with C_Map.
--   PlunderLogData_Spots (Data/ForeverNew.lua)  where players killed the
--                     monster on WoW Forever (Forever Drop Tables contributors,
--                     CC BY-SA 4.0), drawn as green pins next to the spawn
--                     points; on new Forever zones they're all there is.

local ADDON, ns = ...
local DB = ns.DB

local CONTINENT_MAP = { [0] = 1415, [1] = 1414 } -- Eastern Kingdoms, Kalimdor

----------------------------------------------------------------
-- Spawn points per monster, grouped by zone map
-- result = { maps = { [uiMapID] = { {x, y, w, spot}, ... } }, total = { [uiMapID] = weight },
--            best = uiMapID, count = points, inside = dungeon name }
----------------------------------------------------------------
local cache = {}

-- World position -> zone map position, the way HereBeDragons does it: read
-- each zone's corners in world coordinates once, then it's simple arithmetic.
local rects = {}
local function ZoneRect(map)
    if rects[map] ~= nil then return rects[map] end
    local r = false
    if C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
        local ok1, inst, tl = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(0, 0))
        -- the middle of the map, doubled out (more reliable than the far corner)
        local ok2, _, mid = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(0.5, 0.5))
        if ok1 and ok2 and tl and mid then
            local tx, ty = tl:GetXY()   -- world X (north) and world Y (west)
            local mx, my = mid:GetXY()
            local bx, by = tx + (mx - tx) * 2, ty + (my - ty) * 2
            local w, h = ty - by, tx - bx
            if w ~= 0 and h ~= 0 then r = { inst = inst, left = ty, top = tx, w = w, h = h } end
        end
    end
    rects[map] = r
    return r
end

-- How world coordinates turn into map coordinates. Checked against where the
-- game says you are (see Calibrate); "swap" flips the axes if that's needed.
local orient = { swap = false, flip = false, checked = false }

local function Raw(r, worldX, worldY)
    if orient.swap then worldX, worldY = worldY, worldX end
    local x, y = (r.left - worldY) / r.w, (r.top - worldX) / r.h
    if orient.flip then return y, x end
    return x, y
end

-- Compare our maths with where the game puts you on the map, and keep the
-- variant that matches (there are four ways the axes could be read).
local function Calibrate()
    if orient.checked then return orient end
    if not (UnitPosition and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition) then return orient end
    local okM, map = pcall(C_Map.GetBestMapForUnit, "player")
    local okP, pos = pcall(C_Map.GetPlayerMapPosition, map, "player")
    local okU, wx, wy = pcall(UnitPosition, "player")
    local r = okM and map and ZoneRect(map)
    if not (r and okP and pos and okU and wx and wy) then return orient end
    local px, py = pos:GetXY()
    local best, bestErr
    for _, v in ipairs({ { false, false }, { true, false }, { false, true }, { true, true } }) do
        orient.swap, orient.flip = v[1], v[2]
        local x, y = Raw(r, wx, wy)
        local err = math.abs(x - px) + math.abs(y - py)
        if not bestErr or err < bestErr then best, bestErr = v, err end
    end
    orient.swap, orient.flip = best[1], best[2]
    orient.checked, orient.err, orient.map = true, bestErr, map
    return orient
end

local function ToZone(map, worldX, worldY)
    local r = ZoneRect(map)
    if not r then return nil end
    Calibrate()
    local x, y = Raw(r, worldX, worldY)
    if x < 0 or x > 1 or y < 0 or y > 1 then return nil end
    return x, y, r.inst
end

-- The zones of a continent, with a name index
local zonesOf = {}
local function ContinentZones(contMap)
    if zonesOf[contMap] then return zonesOf[contMap] end
    local list, byName = {}, {}
    local zoneType = (Enum and Enum.UIMapType and Enum.UIMapType.Zone) or 3
    local ok, kids = pcall(C_Map.GetMapChildrenInfo, contMap, zoneType, true)
    if ok and type(kids) == "table" then
        for _, info in ipairs(kids) do
            if info.mapID and (not info.mapType or info.mapType == zoneType) then
                list[#list + 1] = info.mapID
                if info.name then byName[info.name:lower()] = info.mapID end
            end
        end
    end
    zonesOf[contMap] = { list = list, byName = byName }
    return zonesOf[contMap]
end

local function ZoneIdByName(name)
    if type(name) ~= "string" then return nil end
    name = name:lower()
    for _, contMap in pairs(CONTINENT_MAP) do
        local id = ContinentZones(contMap).byName[name]
        if id then return id end
    end
end

local function SpawnPoints(npc)
    if cache[npc] then return cache[npc] end
    local res = { maps = {}, total = {}, count = 0, spawns = 0, kills = 0 }
    local function add(map, x, y, w, spot)
        local l = res.maps[map]
        if not l then l = {}; res.maps[map] = l; res.total[map] = 0 end
        l[#l + 1] = { x = x, y = y, w = w, spot = spot }
        res.total[map] = res.total[map] + (spot and 0 or w)
        res.count = res.count + 1
        if spot then res.kills = res.kills + 1 else res.spawns = res.spawns + 1 end
    end

    -- Zones this monster is known to live in: tried first, because zone maps overlap
    local preferred, seen = {}, {}
    local function prefer(map) if map and not seen[map] then seen[map] = true; preferred[#preferred + 1] = map end end
    for map in pairs(DB.Spots[npc] or {}) do prefer(map) end
    for _, z in ipairs(DB.Zones[npc] or {}) do
        prefer(type(z[1]) == "number" and z[1] or ZoneIdByName(z[1]))
    end

    -- 1) Spawn points (world coordinates)
    local sp = DB.Spawns[npc]
    if sp and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
        for cont, list in pairs(sp) do
            local contMap = CONTINENT_MAP[cont]
            if contMap then
                local zones = ContinentZones(contMap).list
                for i = 1, #list - 1, 2 do
                    local wx, wy = list[i], list[i + 1]
                    local placed = false
                    for _, map in ipairs(preferred) do
                        local x, y, inst = ToZone(map, wx, wy)
                        if x and (inst == nil or inst == cont) then add(map, x, y, 1); placed = true; break end
                    end
                    if not placed then
                        -- Not in a known zone: the zone whose centre it's closest to
                        local bestMap, bx, by, bd
                        for _, map in ipairs(zones) do
                            local x, y, inst = ToZone(map, wx, wy)
                            if x and (inst == nil or inst == cont) then
                                local d = (x - 0.5) ^ 2 + (y - 0.5) ^ 2
                                if not bd or d < bd then bestMap, bx, by, bd = map, x, y, d end
                            end
                        end
                        if bestMap then add(bestMap, bx, by, 1) end
                    end
                end
            else
                local m = DB.Maps[cont]
                res.inside = res.inside or (m and m[1])
            end
        end
    end

    -- 2) Spots where WoW Forever players killed it, merged with the list above
    res.classicHidden = {}
    for map, cells in pairs(DB.Spots[npc] or {}) do
        for i = 1, #cells - 1, 2 do
            local c = cells[i]
            add(map, (math.floor(c / 50) + 0.5) / 50, (c % 50 + 0.5) / 50, cells[i + 1] or 1, true)
        end
    end

    -- 3) Last resort: the one spot the database lists for it
    if res.count == 0 then
        for _, z in ipairs(DB.Zones[npc] or {}) do
            local map = type(z[1]) == "number" and z[1] or ZoneIdByName(z[1])
            if map and z[2] and z[3] then add(map, z[2] / 100, z[3] / 100, 1) end
        end
    end

    -- Best map: most spawn points; maps with only kill spots go by their kills
    local bestW = -1
    for map, l in pairs(res.maps) do
        local w = res.total[map]
        if w == 0 then for _, p in ipairs(l) do w = w + p.w * 0.001 end end
        if w > bestW then res.best, bestW = map, w end
    end
    cache[npc] = res
    return res
end
ns.SpawnPoints = SpawnPoints

local function MapName(map)
    local info = C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
    return info and info.name or ("map " .. tostring(map))
end

-- The busiest spot: the 10% x 10% square holding the most spawns (or kills),
-- returned as the weighted centre of the points around it.
-- Group the points into areas (camps): repeatedly take the densest spot and
-- everything near it. Returns the areas biggest first.
local AREA_R = 0.06
local function Areas(points)
    local left = {}
    for i, p in ipairs(points) do left[i] = p end
    local areas = {}
    while #left > 0 and #areas < 8 do
        local best, bestW
        for _, p in ipairs(left) do
            local w = 0
            for _, q in ipairs(left) do
                if math.abs(p.x - q.x) <= AREA_R and math.abs(p.y - q.y) <= AREA_R then w = w + q.w end
            end
            if not bestW or w > bestW then best, bestW = p, w end
        end
        -- members: near the densest point, then re-centred once
        local cx, cy = best.x, best.y
        for _ = 1, 2 do
            local sx, sy, sw = 0, 0, 0
            for _, q in ipairs(left) do
                if math.abs(q.x - cx) <= AREA_R * 1.5 and math.abs(q.y - cy) <= AREA_R * 1.5 then
                    sx, sy, sw = sx + q.x * q.w, sy + q.y * q.w, sw + q.w
                end
            end
            if sw > 0 then cx, cy = sx / sw, sy / sw end
        end
        local a = { x = cx, y = cy, n = 0, w = 0, x1 = 1, x2 = 0, y1 = 1, y2 = 0 }
        for i = #left, 1, -1 do
            local q = left[i]
            if math.abs(q.x - cx) <= AREA_R * 1.5 and math.abs(q.y - cy) <= AREA_R * 1.5 then
                a.n, a.w = a.n + 1, a.w + q.w
                a.x1, a.x2 = math.min(a.x1, q.x), math.max(a.x2, q.x)
                a.y1, a.y2 = math.min(a.y1, q.y), math.max(a.y2, q.y)
                table.remove(left, i)
            end
        end
        if a.n == 0 then break end
        areas[#areas + 1] = a
    end
    table.sort(areas, function(p, q) return p.w > q.w end)
    -- Lone stragglers only count as an area when there's nothing bigger
    local out = {}
    for _, a in ipairs(areas) do
        if a.n >= 2 or #out == 0 then out[#out + 1] = a end
    end
    for i, a in ipairs(out) do a.index = i end
    return out
end

local function BusiestSpot(points)
    local grid, bestKey, bestW = {}, nil, -1
    for _, p in ipairs(points) do
        local key = math.floor(p.x * 10) * 16 + math.floor(p.y * 10)
        grid[key] = (grid[key] or 0) + p.w
        if grid[key] > bestW then bestKey, bestW = key, grid[key] end
    end
    local bx, by = math.floor(bestKey / 16), bestKey % 16
    local sx, sy, sw = 0, 0, 0
    for _, p in ipairs(points) do
        local gx, gy = math.floor(p.x * 10), math.floor(p.y * 10)
        if math.abs(gx - bx) <= 1 and math.abs(gy - by) <= 1 then
            sx, sy, sw = sx + p.x * p.w, sy + p.y * p.w, sw + p.w
        end
    end
    if sw == 0 then return points[1].x, points[1].y end
    return sx / sw, sy / sw
end

-- One line for the monster tooltip. Returns text, clickable
function ns.MapHint(npc)
    local ok, res = pcall(SpawnPoints, npc)
    if not ok or not res then return "Click to show it on the world map.", true end
    if res.best then
        return string.format("Click to show its %d spawn %s on the world map.", res.count, res.count == 1 and "point" or "points"), true
    end
    if res.inside then return "Found inside " .. res.inside .. ".", false end
    return "No known spawn points for this monster.", false
end

----------------------------------------------------------------
-- World map pins
-- Plain frames placed straight on the map canvas (no pin templates), redrawn
-- whenever the map changes zone or zoom. Each pin is drawn on its own, so one
-- problem can never stop the rest from showing.
----------------------------------------------------------------
local pool, used = {}, 0
local hooked = false
ns.mapDrawn = 0

local function PinEnter(self)
    local npc = ns.mapMob
    if not npc then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.MobName(npc), 1, 1, 1)
    local c = DB.Creatures[npc]
    if c and c[2] then
        GameTooltip:AddLine("Level " .. (c[2] == c[3] and c[2] or (c[2] .. "-" .. c[3])), 0.8, 0.8, 0.8)
    end
    local p = self.point
    if p then
        GameTooltip:AddLine(string.format("%.1f, %.1f", p.x * 100, p.y * 100), 0.6, 0.6, 0.6)
        if self.isWaypoint then
            GameTooltip:AddLine("Busiest spot - your waypoint", 1, 0.82, 0)
        else
            GameTooltip:AddLine("Spawn point", 1, 0.78, 0.25)
        end
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(ns.Color(ns.C.brand, "Plunder") .. "Log  -  shift-click a pin (or \"Clear\" at the top of the map) to remove them", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

local function GetPin(canvas)
    used = used + 1
    local f = pool[used]
    if not f then
        f = CreateFrame("Button", nil, canvas)
        -- Plain colour textures: nothing to load, so they always show
        f.cell = f:CreateTexture(nil, "BACKGROUND")   -- shaded map cell for kill spots
        f.cell:SetPoint("CENTER")
        f.border = f:CreateTexture(nil, "ARTWORK", nil, 1)
        f.border:SetAllPoints()
        f.border:SetColorTexture(0.08, 0.05, 0.01, 1)
        f.fill = f:CreateTexture(nil, "ARTWORK", nil, 2)
        f.fill:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2)
        f.fill:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 2)
        f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        -- Right-click or shift-click clears. Some map addons (OpenMap) take the
        -- right click for themselves, hence shift-click and the bar on the map.
        f:SetScript("OnClick", function(_, button)
            if button == "RightButton" or IsShiftKeyDown() then ns.ClearMapPins() end
        end)
        f:SetScript("OnEnter", PinEnter)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
        pool[used] = f
    end
    if f:GetParent() ~= canvas then f:SetParent(canvas) end
    return f
end

local function HideAll()
    for i = 1, #pool do pool[i]:Hide() end
    used = 0
end

local function Place(canvas, w, h, scale, p, isWaypoint, maxW)
    local f = GetPin(canvas)
    f.point, f.isWaypoint = p, isWaypoint
    local size = (isWaypoint and 16 or 11) / scale
    f:SetSize(size, size)
    local inset = math.max(1, 2 / scale)
    f.fill:ClearAllPoints()
    f.fill:SetPoint("TOPLEFT", f, "TOPLEFT", inset, -inset)
    f.fill:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -inset, inset)
    if isWaypoint then
        f.border:SetColorTexture(1, 1, 1, 1)
        f.fill:SetColorTexture(1, 0.82, 0.1, 1)
    else
        f.border:SetColorTexture(0.12, 0.07, 0.01, 1)
        f.fill:SetColorTexture(1, 0.8, 0.15, 1)
    end
    -- Kill spots also shade their whole map cell (2% x 2%), brighter where more were killed
    if p.spot and not isWaypoint then
        local a = 0.18 + 0.32 * math.min(1, (p.w or 1) / math.max(1, maxW or 1))
        f.cell:SetColorTexture(1, 0.8, 0.15, a * 0.8)
        f.cell:SetSize(w / 50, h / 50)
        f.cell:Show()
    else
        f.cell:Hide()
    end
    f:SetFrameStrata(canvas:GetFrameStrata())
    f:SetFrameLevel(math.min(9000, canvas:GetFrameLevel() + (isWaypoint and 2100 or 2000)))
    f:ClearAllPoints()
    f:SetPoint("CENTER", canvas, "TOPLEFT", p.x * w, -p.y * h)
    f:Show()
end

-- Spawn points with weights: 1 each, Forever kill cells a little more where many were killed
local function WeightedPoints(points)
    local maxK = 1
    for _, p in ipairs(points) do if p.spot and p.w > maxK then maxK = p.w end end
    local all = {}
    for _, p in ipairs(points) do
        all[#all + 1] = { x = p.x, y = p.y, w = p.spot and (1 + 2 * p.w / maxK) or 1 }
    end
    return all
end

-- Area markers: a shaded box over each camp and a numbered marker in its middle.
-- Click a marker to put your waypoint there.
local areaPool, areaUsed = {}, 0

local function AreaEnter(self)
    local a = self.area
    if not a then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText((ns.mapMob and ns.MobName(ns.mapMob) or "") .. " - area " .. a.index, 1, 1, 1)
    GameTooltip:AddLine(string.format("%d spawn %s around %.0f, %.0f", a.n, a.n == 1 and "point" or "points", a.x * 100, a.y * 100), 1, 0.82, 0.2)
    if a.index == 1 then GameTooltip:AddLine("The busiest area", 0.33, 0.87, 0.53) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click: set your waypoint here", 0.91, 0.69, 0.30)
    GameTooltip:AddLine("Shift-click: clear PlunderLog's pins", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

local function GetArea(canvas)
    areaUsed = areaUsed + 1
    local f = areaPool[areaUsed]
    if not f then
        f = CreateFrame("Button", nil, canvas)
        f.box = f:CreateTexture(nil, "BACKGROUND")
        f.edgeT = f:CreateTexture(nil, "BORDER"); f.edgeB = f:CreateTexture(nil, "BORDER")
        f.edgeL = f:CreateTexture(nil, "BORDER"); f.edgeR = f:CreateTexture(nil, "BORDER")
        f.border = f:CreateTexture(nil, "ARTWORK", nil, 1)
        f.border:SetAllPoints()
        f.fill = f:CreateTexture(nil, "ARTWORK", nil, 2)
        f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f.label:SetPoint("CENTER", 0, 0)
        f.label:SetTextColor(0.1, 0.06, 0)
        f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        f:SetScript("OnClick", function(self, button)
            if IsShiftKeyDown() or button == "RightButton" then ns.ClearMapPins(); return end
            if self.area and ns.SetAreaWaypoint then ns.SetAreaWaypoint(self.map, self.area) end
        end)
        f:SetScript("OnEnter", AreaEnter)
        f:SetScript("OnLeave", function() GameTooltip:Hide() end)
        areaPool[areaUsed] = f
    end
    if f:GetParent() ~= canvas then f:SetParent(canvas) end
    return f
end

local function PlaceArea(canvas, w, h, scale, map, a, isWaypoint)
    local f = GetArea(canvas)
    f.area, f.map = a, map
    local size = 20 / scale
    f:SetSize(size, size)
    f:SetFrameStrata(canvas:GetFrameStrata())
    f:SetFrameLevel(math.min(9100, canvas:GetFrameLevel() + 2200))
    f:ClearAllPoints()
    f:SetPoint("CENTER", canvas, "TOPLEFT", a.x * w, -a.y * h)
    local inset = math.max(1, 2 / scale)
    f.fill:ClearAllPoints()
    f.fill:SetPoint("TOPLEFT", inset, -inset)
    f.fill:SetPoint("BOTTOMRIGHT", -inset, inset)
    f.border:SetColorTexture(isWaypoint and 1 or 0.1, isWaypoint and 1 or 0.06, isWaypoint and 1 or 0.01, 1)
    f.fill:SetColorTexture(1, 0.8, 0.15, 1)
    f.label:SetText(a.index)
    f.label:SetScale(1 / scale)
    -- shaded box around the area (a little bigger than its points)
    local pad = 0.02
    local bw, bh = (a.x2 - a.x1 + pad * 2) * w, (a.y2 - a.y1 + pad * 2) * h
    local bx, by = ((a.x1 + a.x2) / 2 - a.x) * w, -((a.y1 + a.y2) / 2 - a.y) * h
    f.box:ClearAllPoints()
    f.box:SetPoint("CENTER", f, "CENTER", bx, by)
    f.box:SetSize(bw, bh)
    f.box:SetColorTexture(1, 0.75, 0.1, 0.16)
    local t = math.max(1, 1.5 / scale)
    f.edgeT:ClearAllPoints(); f.edgeT:SetPoint("BOTTOMLEFT", f.box, "TOPLEFT"); f.edgeT:SetPoint("BOTTOMRIGHT", f.box, "TOPRIGHT"); f.edgeT:SetHeight(t)
    f.edgeB:ClearAllPoints(); f.edgeB:SetPoint("TOPLEFT", f.box, "BOTTOMLEFT"); f.edgeB:SetPoint("TOPRIGHT", f.box, "BOTTOMRIGHT"); f.edgeB:SetHeight(t)
    f.edgeL:ClearAllPoints(); f.edgeL:SetPoint("TOPRIGHT", f.box, "TOPLEFT"); f.edgeL:SetPoint("BOTTOMRIGHT", f.box, "BOTTOMLEFT"); f.edgeL:SetWidth(t)
    f.edgeR:ClearAllPoints(); f.edgeR:SetPoint("TOPLEFT", f.box, "TOPRIGHT"); f.edgeR:SetPoint("BOTTOMLEFT", f.box, "BOTTOMRIGHT"); f.edgeR:SetWidth(t)
    for _, e in ipairs({ f.edgeT, f.edgeB, f.edgeL, f.edgeR }) do e:SetColorTexture(1, 0.8, 0.2, 0.7) end
    f:Show()
end

local function Draw()
    HideAll()
    for i = 1, #areaPool do areaPool[i]:Hide() end
    areaUsed = 0
    ns.mapDrawn = 0
    local npc = ns.mapMob
    if not (npc and WorldMapFrame and WorldMapFrame:IsShown()) then return end
    local canvas = WorldMapFrame.GetCanvas and WorldMapFrame:GetCanvas() or (WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.Child)
    local map = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
    if not (canvas and map) then return end
    local res = SpawnPoints(npc)
    local points = res.maps[map]
    if not points then return end
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    if not w or w <= 0 or not h or h <= 0 then return end
    local scale = WorldMapFrame.GetCanvasScale and WorldMapFrame:GetCanvasScale() or 1
    if not scale or scale <= 0 then scale = 1 end
    local maxW = 1
    for _, p in ipairs(points) do if p.spot and p.w > maxW then maxW = p.w end end
    for _, p in ipairs(points) do
        if pcall(Place, canvas, w, h, scale, p, false, maxW) then ns.mapDrawn = ns.mapDrawn + 1 end
    end
    -- Areas on this map, each with its numbered marker
    res.areas = res.areas or {}
    if not res.areas[map] then res.areas[map] = Areas(WeightedPoints(points)) end
    local wp = ns.mapWaypoint
    for _, a in ipairs(res.areas[map]) do
        local isWp = wp and wp.map == map and math.abs(wp.x - a.x) < 0.001 and math.abs(wp.y - a.y) < 0.001
        pcall(PlaceArea, canvas, w, h, scale, map, a, isWp)
    end
end
ns.DrawMapPins = Draw

-- A small bar at the top of the map: which monster is shown, and a Clear button
local bar
local function UpdateBar()
    if not bar then return end
    local npc = ns.mapMob
    if npc and WorldMapFrame and WorldMapFrame:IsShown() then
        local map = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
        local res = SpawnPoints(npc)
        local here = map and res.maps[map] and #res.maps[map] or 0
        bar.text:SetText(ns.Color(ns.C.brand, "Plunder") .. "Log: " .. ns.Color("ffffffff", ns.MobName(npc)) ..
            ns.Color(ns.C.grey, here > 0 and ("  " .. here .. " pins") or "  (no pins on this map)"))
        bar:SetWidth(math.max(220, (bar.text:GetStringWidth() or 160) + 96))
        bar:Show()
    else
        bar:Hide()
    end
end

local function MakeBar()
    if bar or not WorldMapFrame then return end
    local sc = WorldMapFrame.ScrollContainer
    local anchor = (type(sc) == "table" and sc.GetFrameLevel) and sc or WorldMapFrame
    bar = CreateFrame("Frame", "PlunderLogMapBar", WorldMapFrame, ns.BD)
    bar:SetHeight(26)
    bar:SetPoint("TOP", anchor, "TOP", 0, -6)
    bar:SetFrameStrata(WorldMapFrame:GetFrameStrata())
    bar:SetFrameLevel(math.min(9500, (anchor:GetFrameLevel() or 1) + 2500))
    ns.SetBackdrop(bar, { 0.02, 0.02, 0.03, 0.88 }, ns.C.border)
    bar.text = ns.Text(bar, "GameFontHighlightSmall")
    bar.text:SetPoint("LEFT", 10, 0)
    local clear = ns.Button(bar, "Clear", 64, 20, function() ns.ClearMapPins() end)
    clear:SetPoint("RIGHT", -4, 0)
    clear.tip = { "Clear", "Removes PlunderLog's pins and its waypoint from the map (also /plog clearmap)." }
    bar:Hide()
end

local function EnsureProvider()
    if not WorldMapFrame then
        local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
        if load then pcall(load, "Blizzard_WorldMap") end
    end
    if not WorldMapFrame then return false end
    if not hooked then
        hooked = true
        MakeBar()
        local function redraw() if ns.mapMob then Draw() else HideAll() end; UpdateBar() end
        if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", redraw) end
        if WorldMapFrame.OnCanvasScaleChanged then hooksecurefunc(WorldMapFrame, "OnCanvasScaleChanged", redraw) end
        if WorldMapFrame.SetMapID then hooksecurefunc(WorldMapFrame, "SetMapID", redraw) end
        WorldMapFrame:HookScript("OnShow", redraw)
        WorldMapFrame:HookScript("OnSizeChanged", redraw)
        WorldMapFrame:HookScript("OnHide", function() if bar then bar:Hide() end end)
    end
    return true
end

function ns.ClearMapPins()
    ns.mapMob = nil
    HideAll()
    for i = 1, #areaPool do areaPool[i]:Hide() end
    UpdateBar()
    -- Remove the waypoint too, if it's still the one PlunderLog set
    local wp = ns.mapWaypoint
    ns.mapWaypoint = nil
    if wp and C_Map and C_Map.HasUserWaypoint and C_Map.HasUserWaypoint() and C_Map.GetUserWaypoint and C_Map.ClearUserWaypoint then
        local ok, cur = pcall(C_Map.GetUserWaypoint)
        local cx, cy
        if ok and cur and cur.position then cx, cy = cur.position:GetXY() end
        if cur and cur.uiMapID == wp.map and cx and math.abs(cx - wp.x) < 0.002 and math.abs(cy - wp.y) < 0.002 then
            pcall(C_Map.ClearUserWaypoint)
        end
    end
end

local function SetWaypoint(map, x, y)
    if not (C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates) then return false end
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(map) then return false end
    local ok = pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(map, x, y))
    if ok then ns.mapWaypoint = { map = map, x = x, y = y } end
    if ok and C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
    end
    return ok
end

local function OpenMap(map)
    if not WorldMapFrame then return false end
    if not WorldMapFrame:IsShown() then
        if ToggleWorldMap then pcall(ToggleWorldMap)
        elseif ShowUIPanel then pcall(ShowUIPanel, WorldMapFrame) end
    end
    if WorldMapFrame:IsShown() and WorldMapFrame.SetMapID then
        pcall(WorldMapFrame.SetMapID, WorldMapFrame, map)
        return true
    end
    return false
end

function ns.SetAreaWaypoint(map, a)
    if SetWaypoint(map, a.x, a.y) then
        ns.Print(string.format("waypoint moved to area %d (%.0f, %.0f).", a.index, a.x * 100, a.y * 100))
    else
        ns.Print(string.format("area %d is around %.0f, %.0f.", a.index, a.x * 100, a.y * 100))
    end
    Draw()
end

-- Show every known spawn point of a monster on the world map
function ns.ShowMobOnMap(npc)
    if not npc then return end
    local name = ns.MobName(npc)
    -- Check the axes where you stand now; if that changes anything, work the pins out again
    local before = (orient.swap and 1 or 0) + (orient.flip and 2 or 0)
    orient.checked = false
    pcall(Calibrate)
    if (orient.swap and 1 or 0) + (orient.flip and 2 or 0) ~= before then wipe(cache) end
    local ok, res = pcall(SpawnPoints, npc)
    if not ok or not res or not res.best then
        if ok and res and res.inside then
            ns.Print(name .. " is found inside " .. res.inside .. ".")
        else
            ns.Print("no known spawn points for " .. name .. ".")
        end
        return
    end
    local map = res.best
    local points = res.maps[map]
    local spawnsHere, killsHere = {}, {}
    for _, p in ipairs(points) do if p.spot then killsHere[#killsHere + 1] = p else spawnsHere[#spawnsHere + 1] = p end end
    res.areas = res.areas or {}
    res.areas[map] = res.areas[map] or Areas(WeightedPoints(points))
    local areas = res.areas[map]


    ns.mapMob, ns.lastMapMob = npc, npc
    local shown = EnsureProvider() and OpenMap(map)
    Draw()
    UpdateBar()
    -- No automatic waypoint: the numbered areas show where to go, and clicking
    -- one of them sets a waypoint only if you want one.

    local others = {}
    for m in pairs(res.maps) do if m ~= map then others[#others + 1] = MapName(m) end end
    table.sort(others)
    local n = #points
    local list = {}
    for i, a in ipairs(areas) do
        if i > 5 then break end
        list[#list + 1] = string.format("%d) %.0f, %.0f (%d)", i, a.x * 100, a.y * 100, a.n)
    end
    ns.Print(string.format("%s: %d %s in %d %s in %s: %s.", name, n, n == 1 and "spawn point" or "spawn points",
        #areas, #areas == 1 and "area" or "areas", MapName(map), table.concat(list, ", ")))
    ns.Print(#areas > 1 and "area 1 is the busiest. Click a numbered marker on the map if you want a waypoint there."
        or "click the marker on the map if you want a waypoint there.")
    if #others > 0 then ns.Print("also found in: " .. table.concat(others, ", ") .. ".") end
    if not shown then ns.Print("couldn't open the world map - press M to see the pins.") end
end

-- /plog mapdebug: what the map code found for the last monster shown
function ns.MapDebug()
    local npc = ns.mapMob or ns.lastMapMob
    if not npc then ns.Print("click a monster first, then type /plog mapdebug.") return end
    local res = SpawnPoints(npc)
    ns.Print(string.format("map debug for %s (#%d): %d spawn points, %d kill spots, best map %s",
        ns.MobName(npc), npc, res.spawns, res.kills, tostring(res.best)))
    for map, l in pairs(res.maps) do
        local r = ZoneRect(map)
        print(string.format("  %s (%d): %d pins, rect %s", MapName(map), map, #l,
            r and string.format("inst %s left %.0f top %.0f w %.0f h %.0f", tostring(r.inst), r.left, r.top, r.w, r.h) or "none"))
    end
    local sp = DB.Spawns[npc]
    print("  raw spawn data: " .. (sp and "yes" or "none") .. ", kill spot data: " .. (DB.Spots[npc] and "yes" or "none"))
    orient.checked = false
    local o = Calibrate()
    print(string.format("  axis check: %s, swap %s, flip %s, error %s", o.checked and ("done on " .. MapName(o.map)) or "not possible here",
        tostring(o.swap), tostring(o.flip), o.err and string.format("%.3f", o.err) or "-"))
    local l = res.best and res.maps[res.best]
    if l then
        local sx, sy, sn, kx, ky, kn = 0, 0, 0, 0, 0, 0
        for _, p in ipairs(l) do
            if p.spot then kx, ky, kn = kx + p.x, ky + p.y, kn + 1 else sx, sy, sn = sx + p.x, sy + p.y, sn + 1 end
        end
        if sn > 0 then print(string.format("  spawn points centre %.0f, %.0f", sx / sn * 100, sy / sn * 100)) end
        if kn > 0 then print(string.format("  kill spots centre %.0f, %.0f", kx / kn * 100, ky / kn * 100)) end
    end
end

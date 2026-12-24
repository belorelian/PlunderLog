-- PlunderLog - Widgets.lua
-- Classic WoW panel look with a "Forever" amber twist, built only from
-- Blizzard's own interface art (no external media).

local ADDON, ns = ...

local FLAT = "Interface\\Buttons\\WHITE8X8"
local BD = BackdropTemplateMixin and "BackdropTemplate" or nil
ns.BD = BD

local ART = {
    dialogBg     = "Interface\\DialogFrame\\UI-DialogBox-Background",
    dialogEdge   = "Interface\\DialogFrame\\UI-DialogBox-Border",
    header       = "Interface\\DialogFrame\\UI-DialogBox-Header",
    tipBg        = "Interface\\Tooltips\\UI-Tooltip-Background",
    tipEdge      = "Interface\\Tooltips\\UI-Tooltip-Border",
    btnUp        = "Interface\\Buttons\\UI-Panel-Button-Up",
    btnDown      = "Interface\\Buttons\\UI-Panel-Button-Down",
    btnHi        = "Interface\\Buttons\\UI-Panel-Button-Highlight",
    closeUp      = "Interface\\Buttons\\UI-Panel-MinimizeButton-Up",
    closeDown    = "Interface\\Buttons\\UI-Panel-MinimizeButton-Down",
    closeHi      = "Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight",
    checkUp      = "Interface\\Buttons\\UI-CheckBox-Up",
    checkDown    = "Interface\\Buttons\\UI-CheckBox-Down",
    checkHi      = "Interface\\Buttons\\UI-CheckBox-Highlight",
    checkMark    = "Interface\\Buttons\\UI-CheckBox-Check",
    input        = "Interface\\Common\\Common-Input-Border",
    tabActive    = "Interface\\PaperDollInfoFrame\\UI-Character-ActiveTab",
    tabInactive  = "Interface\\PaperDollInfoFrame\\UI-Character-InActiveTab",
    tabHi        = "Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight",
    rowHi        = "Interface\\QuestFrame\\UI-QuestTitleHighlight",
    statusBar    = "Interface\\TargetingFrame\\UI-StatusBar",
}
ns.ART = ART

ns.C = {
    panel   = { 0.05, 0.04, 0.03, 0.80 },   -- inner panel fill
    border  = { 0.80, 0.66, 0.42, 1 },      -- warm "Forever" border tint
    hover   = { 1, 0.82, 0.25, 1 },
    green   = "ff55dd88",
    grey    = "ff9a968c",
    gold    = "ffffd100",
    brand   = "ffe8b04c",
    amber   = { 0.91, 0.69, 0.30 },
}
local C = ns.C

-- Tooltip-style inner panel (thin classic border)
function ns.SetBackdrop(f, bg, border)
    if not f.SetBackdrop then return end
    f:SetBackdrop({
        bgFile = ART.tipBg, edgeFile = ART.tipEdge, tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(unpack(bg or C.panel))
    f:SetBackdropBorderColor(unpack(border or C.border))
end

-- 1px flat edge (icons)
function ns.SetFlat(f, bg, border)
    if not f.SetBackdrop then return end
    f:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    f:SetBackdropColor(unpack(bg or { 0, 0, 0, 1 }))
    f:SetBackdropBorderColor(unpack(border or { 0, 0, 0, 1 }))
end

-- The big classic dialog frame with a title plate on top
function ns.MakeDialog(f, titleText)
    f:SetBackdrop({
        bgFile = ART.dialogBg, edgeFile = ART.dialogEdge, tile = true, tileSize = 32, edgeSize = 32,
        insets = { left = 11, right = 12, top = 12, bottom = 11 },
    })
    f:SetBackdropColor(1, 1, 1, 1)
    f:SetBackdropBorderColor(1, 1, 1, 1)

    -- Forever twist: a warm glow along the top of the panel
    local glow = f:CreateTexture(nil, "BORDER")
    glow:SetPoint("TOPLEFT", 12, -12)
    glow:SetPoint("TOPRIGHT", -12, -12)
    glow:SetHeight(46)
    glow:SetColorTexture(C.amber[1], C.amber[2], C.amber[3], 0.07)

    local header = f:CreateTexture(nil, "ARTWORK")
    header:SetTexture(ART.header)
    header:SetSize(300, 64)
    header:SetPoint("TOP", 0, 12)
    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", header, "TOP", 0, -14)
    title:SetText(titleText)
    f.header, f.title = header, title
    return title
end

-- Amber divider line
function ns.Divider(parent, alpha)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(C.amber[1], C.amber[2], C.amber[3], alpha or 0.35)
    t:SetHeight(1)
    return t
end

function ns.Panel(parent, bg, border)
    local f = CreateFrame("Frame", nil, parent, BD)
    ns.SetBackdrop(f, bg, border)
    return f
end

function ns.Text(parent, font, justify)
    local t = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    t:SetJustifyH(justify or "LEFT")
    if t.SetWordWrap then t:SetWordWrap(false) end
    return t
end

function ns.Color(hex, text) return "|c" .. hex .. tostring(text) .. "|r" end

local function ShowTip(self)
    if not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    local tip = type(self.tip) == "function" and self.tip(self) or self.tip
    if type(tip) == "table" then
        GameTooltip:SetText(tip[1], 1, 1, 1)
        for i = 2, #tip do GameTooltip:AddLine(tip[i], nil, nil, nil, true) end
    else
        GameTooltip:SetText(tip, 1, 1, 1, 1, true)
    end
    GameTooltip:Show()
end
ns.ShowTip = ShowTip

----------------------------------------------------------------
-- Classic red panel button (three-slice so any width looks right).
-- Styles: nil = classic red, "accent" = Forever amber/gold, "danger" = red.
----------------------------------------------------------------
local function ThreeSlice(b, layer)
    local l = b:CreateTexture(nil, layer)
    l:SetPoint("TOPLEFT"); l:SetPoint("BOTTOMLEFT"); l:SetWidth(12)
    l:SetTexCoord(0, 0.09375, 0, 0.6875)
    local r = b:CreateTexture(nil, layer)
    r:SetPoint("TOPRIGHT"); r:SetPoint("BOTTOMRIGHT"); r:SetWidth(12)
    r:SetTexCoord(0.53125, 0.625, 0, 0.6875)
    local m = b:CreateTexture(nil, layer)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
    m:SetTexCoord(0.09375, 0.53125, 0, 0.6875)
    return { l, m, r }
end

-- Native button: Blizzard's UIPanelButtonTemplate (the client's own art)
local function NativeButton(parent, text, w, h, onClick, style)
    local ok, b = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
    if not ok or not b or not (b.Left and b.Middle and b.Right) then return nil end
    b:SetSize(w, h or 22)
    b:SetText(text or "")
    b.label = b:GetFontString() or b.Text
    b.parts = { b.Left, b.Middle, b.Right }
    function b:SetLabel(t) self:SetText(t or "") end
    function b:SetStyle(st)
        self.style = st
        for _, t in ipairs(self.parts) do
            if st == "accent" then
                t:SetDesaturated(true); t:SetVertexColor(1.0, 0.78, 0.34)
            else
                t:SetDesaturated(false); t:SetVertexColor(1, 1, 1)
            end
        end
        if self.label then
            self.label:SetTextColor(st == "accent" and 1 or 1, st == "accent" and 1 or 0.82, st == "accent" and 1 or 0)
        end
    end
    b:SetStyle(style)
    b:HookScript("OnMouseUp", function(self) self:SetStyle(self.style) end)
    b:SetScript("OnEnter", function(self)
        if self.label then self.label:SetTextColor(1, 1, 1) end
        ShowTip(self)
    end)
    b:SetScript("OnLeave", function(self)
        self:SetStyle(self.style)
        GameTooltip:Hide()
    end)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

function ns.Button(parent, text, w, h, onClick, style)
    local native = NativeButton(parent, text, w, h, onClick, style)
    if native then return native end
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h or 22)
    b.parts = ThreeSlice(b, "BACKGROUND")
    local hi = b:CreateTexture(nil, "HIGHLIGHT")
    hi:SetTexture(ART.btnHi)
    hi:SetTexCoord(0, 0.625, 0, 0.6875)
    hi:SetAllPoints()
    hi:SetBlendMode("ADD")

    b.label = ns.Text(b, "GameFontNormalSmall", "CENTER")
    b.label:SetPoint("LEFT", 6, 1)
    b.label:SetPoint("RIGHT", -6, 1)
    b.label:SetText(text)

    local function Paint(self, file)
        for _, t in ipairs(self.parts) do
            t:SetTexture(file)
            if self.style == "accent" then
                t:SetDesaturated(true)
                t:SetVertexColor(1.0, 0.78, 0.34)
            else
                t:SetDesaturated(false)
                t:SetVertexColor(1, 1, 1)
            end
        end
    end
    function b:SetLabel(t) self.label:SetText(t) end
    function b:SetStyle(st)
        self.style = st
        Paint(self, self.pushed and ART.btnDown or ART.btnUp)
        if st == "accent" then self.label:SetFontObject("GameFontHighlightSmall") else self.label:SetFontObject("GameFontNormalSmall") end
    end
    b:SetStyle(style)

    b:SetScript("OnEnter", function(self)
        if self.style ~= "accent" then self.label:SetTextColor(1, 1, 1) end
        ShowTip(self)
    end)
    b:SetScript("OnLeave", function(self)
        self:SetStyle(self.style)
        GameTooltip:Hide()
    end)
    b:SetScript("OnMouseDown", function(self)
        self.pushed = true
        Paint(self, ART.btnDown)
        self.label:SetPoint("LEFT", 7, 0); self.label:SetPoint("RIGHT", -5, 0)
    end)
    b:SetScript("OnMouseUp", function(self)
        self.pushed = false
        Paint(self, ART.btnUp)
        self.label:SetPoint("LEFT", 6, 1); self.label:SetPoint("RIGHT", -6, 1)
    end)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

-- Classic round "X" close button
function ns.CloseButton(parent, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(32, 32)
    b:SetNormalTexture(ART.closeUp)
    b:SetPushedTexture(ART.closeDown)
    b:SetHighlightTexture(ART.closeHi, "ADD")
    b:SetScript("OnClick", onClick)
    return b
end

----------------------------------------------------------------
-- Fallback tab (only used if the client has no PanelTabButtonTemplate):
-- a dark plate hanging under the frame, gold-trimmed when selected.
----------------------------------------------------------------
function ns.Tab(parent, text, onClick)
    local b = CreateFrame("Button", nil, parent, BD)
    b:SetSize(100, 28)
    ns.SetBackdrop(b, { 0.06, 0.05, 0.04, 0.95 }, { 0.45, 0.38, 0.26, 1 })
    local hi = b:CreateTexture(nil, "HIGHLIGHT")
    hi:SetPoint("TOPLEFT", 4, -4); hi:SetPoint("BOTTOMRIGHT", -4, 4)
    hi:SetColorTexture(C.amber[1], C.amber[2], C.amber[3], 0.12)
    local bar = b:CreateTexture(nil, "ARTWORK")
    bar:SetPoint("TOPLEFT", 5, -4); bar:SetPoint("TOPRIGHT", -5, -4)
    bar:SetHeight(2)
    bar:SetColorTexture(C.amber[1], C.amber[2], C.amber[3], 1)
    b.label = ns.Text(b, "GameFontNormalSmall", "CENTER")
    b.label:SetPoint("CENTER", 0, -1)
    b.label:SetText(text)
    function b:SetSelected(on)
        bar:SetShown(on)
        self:SetBackdropBorderColor(unpack(on and C.border or { 0.45, 0.38, 0.26, 1 }))
        self.label:SetFontObject(on and "GameFontHighlightSmall" or "GameFontNormalSmall")
    end
    b:SetSelected(false)
    b:SetScript("OnClick", onClick)
    return b
end

----------------------------------------------------------------
-- Classic input box (InputBoxTemplate art)
----------------------------------------------------------------
function ns.EditBox(parent, w, h, placeholder)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(w, h or 22)
    local l = e:CreateTexture(nil, "BACKGROUND")
    l:SetTexture(ART.input); l:SetSize(8, h or 22); l:SetPoint("LEFT", -2, 0)
    l:SetTexCoord(0, 0.0625, 0, 0.625)
    local r = e:CreateTexture(nil, "BACKGROUND")
    r:SetTexture(ART.input); r:SetSize(8, h or 22); r:SetPoint("RIGHT", 2, 0)
    r:SetTexCoord(0.9375, 1, 0, 0.625)
    local m = e:CreateTexture(nil, "BACKGROUND")
    m:SetTexture(ART.input); m:SetHeight(h or 22)
    m:SetPoint("LEFT", l, "RIGHT"); m:SetPoint("RIGHT", r, "LEFT")
    m:SetTexCoord(0.0625, 0.9375, 0, 0.625)
    e.parts = { l, m, r }
    e:SetFontObject(ChatFontNormal)
    e:SetTextInsets(6, 6, 0, 0)
    e:SetAutoFocus(false)
    e.placeholder = ns.Text(e, "GameFontDisableSmall")
    e.placeholder:SetPoint("LEFT", 7, 0)
    e.placeholder:SetText(placeholder or "")
    -- Focus glow: tint the frame art amber
    function e:SetBackdropBorderColor(r2, g2, b2)
        local hot = (r2 == C.hover[1] and g2 == C.hover[2] and b2 == C.hover[3])
        for _, t in ipairs(self.parts) do
            if hot then t:SetVertexColor(1, 0.85, 0.45) else t:SetVertexColor(1, 1, 1) end
        end
    end
    e:SetScript("OnEscapePressed", e.ClearFocus)
    e:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(unpack(C.hover)) end)
    e:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(unpack(C.border)) end)
    return e
end

-- An icon with a thin dark edge
function ns.Icon(parent, size)
    local holder = CreateFrame("Frame", nil, parent, BD)
    holder:SetSize(size, size)
    ns.SetFlat(holder)
    local tex = holder:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", 1, -1)
    tex:SetPoint("BOTTOMRIGHT", -1, 1)
    tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    holder.tex = tex
    function holder:SetIcon(t) self.tex:SetTexture(t) end
    return holder
end

----------------------------------------------------------------
-- Scrolling list that reuses a fixed number of rows.
-- makeRow(list) -> row frame; fillRow(row, data, index)
----------------------------------------------------------------
function ns.List(parent, width, height, rowH, makeRow, fillRow)
    local list = CreateFrame("Frame", nil, parent)
    list:SetSize(width, height)
    list.rowH, list.rows, list.data, list.offset = rowH, {}, {}, 0
    list.visible = math.floor(height / rowH)

    for i = 1, list.visible do
        local r = makeRow(list)
        r:SetSize(width - 8, rowH)
        r:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        if i % 2 == 0 and not r.noStripe then
            local stripe = r:CreateTexture(nil, "BACKGROUND")
            stripe:SetAllPoints()
            stripe:SetColorTexture(1, 0.9, 0.7, 0.03)
        end
        list.rows[i] = r
    end

    local track = list:CreateTexture(nil, "BACKGROUND")
    track:SetColorTexture(0, 0, 0, 0.4)
    track:SetWidth(4)
    track:SetPoint("TOPRIGHT", 0, 0)
    track:SetPoint("BOTTOMRIGHT", 0, 0)
    list.track = track
    local thumb = list:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(ART.statusBar)
    thumb:SetVertexColor(C.amber[1], C.amber[2], C.amber[3], 0.9)
    thumb:SetWidth(4)
    list.thumb = thumb

    list.empty = ns.Text(list, "GameFontDisable", "CENTER")
    list.empty:SetPoint("TOP", 0, -30)
    list.empty:SetWidth(width - 30)
    if list.empty.SetWordWrap then list.empty:SetWordWrap(true) end

    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(self, delta) self:Scroll(-delta * 3) end)

    function list:SetData(data, keepOffset)
        self.data = data or {}
        if not keepOffset then self.offset = 0 end
        self:Scroll(0)
    end

    function list:Scroll(delta)
        local maxOff = math.max(0, #self.data - self.visible)
        self.offset = math.min(maxOff, math.max(0, self.offset + (delta or 0)))
        self:Refresh()
    end

    function list:Refresh()
        for i, r in ipairs(self.rows) do
            local d = self.data[self.offset + i]
            if d then r:Show(); fillRow(r, d, self.offset + i) else r:Hide() end
        end
        local total = #self.data
        self.empty:SetShown(total == 0 and (self.emptyText or "") ~= "")
        self.empty:SetText(self.emptyText or "")
        if total > self.visible then
            local h = self:GetHeight()
            local size = math.max(16, h * self.visible / total)
            local pos = (h - size) * self.offset / (total - self.visible)
            self.thumb:ClearAllPoints()
            self.thumb:SetPoint("TOPRIGHT", 0, -pos)
            self.thumb:SetHeight(size)
            self.thumb:Show(); self.track:Show()
        else
            self.thumb:Hide(); self.track:Hide()
        end
    end

    return list
end

-- A row button with the classic quest-log highlight
function ns.RowButton(parent)
    local r = CreateFrame("Button", nil, parent)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture(ART.rowHi)
    hl:SetBlendMode("ADD")
    hl:SetAllPoints()
    hl:SetAlpha(0.6)
    local sel = r:CreateTexture(nil, "BORDER")
    sel:SetTexture(ART.rowHi)
    sel:SetBlendMode("ADD")
    sel:SetVertexColor(1, 0.75, 0.25)
    sel:SetAllPoints()
    sel:Hide()
    r.sel = sel
    return r
end

----------------------------------------------------------------
-- Number box: "Label: [ 34 ]  extra text". Type, Enter saves,
-- Escape cancels, clicking away saves.
-- opts = { label, width, get = fn() -> number, set = fn(n), tip = {lines}, extra = fn() -> text }
----------------------------------------------------------------
function ns.NumberBox(parent, opts)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(opts.width or 220, 22)
    local label = ns.Text(holder, "GameFontNormalSmall")
    label:SetPoint("LEFT")
    label:SetText(opts.label)
    local e = ns.EditBox(holder, opts.boxWidth or 56, 20, opts.placeholder or "")
    e:SetPoint("LEFT", label, "RIGHT", 10, 0)
    e:SetNumeric(true)
    e:SetMaxLetters(6)
    local extra = ns.Text(holder, "GameFontHighlightSmall")
    extra:SetPoint("LEFT", e, "RIGHT", 10, 0)

    local function Commit(self) opts.set(self:GetText()) end
    e:SetScript("OnTextChanged", function(self) self.placeholder:SetShown(self:GetText() == "") end)
    e:SetScript("OnEnterPressed", function(self)
        Commit(self)
        self.skip = true
        self:ClearFocus()
    end)
    e:SetScript("OnEscapePressed", function(self)
        self.skip = true
        self:ClearFocus()
        holder:Update()
    end)
    e:SetScript("OnEditFocusGained", function(self)
        self:SetBackdropBorderColor(unpack(C.hover))
        self:HighlightText()
    end)
    e:SetScript("OnEditFocusLost", function(self)
        self:SetBackdropBorderColor(unpack(C.border))
        self:HighlightText(0, 0)
        if not self.skip then Commit(self) end
        self.skip = nil
    end)
    e:SetScript("OnEnter", function(self)
        if not opts.tip then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(opts.tip[1], 1, 1, 1)
        for i = 2, #opts.tip do GameTooltip:AddLine(opts.tip[i], nil, nil, nil, true) end
        GameTooltip:Show()
    end)
    e:SetScript("OnLeave", function() GameTooltip:Hide() end)

    function holder:Update()
        if not e:HasFocus() then
            local v = opts.get()
            e:SetText(v and tostring(v) or "")
        end
        extra:SetText(opts.extra and opts.extra() or "")
    end
    holder.edit = e
    return holder
end

----------------------------------------------------------------
-- Classic checkbox: opts = { label, tip, get, set }
----------------------------------------------------------------
function ns.Check(parent, opts)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(opts.width or 330, 26)
    local box = CreateFrame("Frame", nil, b)
    box:SetSize(26, 26)
    box:SetPoint("LEFT", -4, 0)
    local up = box:CreateTexture(nil, "ARTWORK"); up:SetAllPoints(); up:SetTexture(ART.checkUp)
    local hi = box:CreateTexture(nil, "OVERLAY"); hi:SetAllPoints(); hi:SetTexture(ART.checkHi); hi:SetBlendMode("ADD"); hi:Hide()
    local mark = box:CreateTexture(nil, "OVERLAY"); mark:SetAllPoints(); mark:SetTexture(ART.checkMark)
    local t = ns.Text(b, "GameFontHighlight")
    t:SetPoint("LEFT", box, "RIGHT", 2, 1)
    t:SetText(opts.label)
    b.tip = opts.tip
    b:SetScript("OnEnter", function(self) hi:Show(); t:SetTextColor(1, 0.82, 0); ShowTip(self) end)
    b:SetScript("OnLeave", function() hi:Hide(); t:SetTextColor(1, 1, 1); GameTooltip:Hide() end)
    b:SetScript("OnMouseDown", function() up:SetTexture(ART.checkDown) end)
    b:SetScript("OnMouseUp", function() up:SetTexture(ART.checkUp) end)
    b:SetScript("OnClick", function(self)
        opts.set(not opts.get())
        self:Update()
        if PlaySound then pcall(PlaySound, 856) end -- checkbox click
    end)
    function b:Update() mark:SetShown(opts.get() and true or false) end
    return b
end

----------------------------------------------------------------
-- Choice: "Label  [ current value ]" - click to cycle.
-- opts = { label, tip, choices = { {value, text}, ... }, get, set }
----------------------------------------------------------------
function ns.Choice(parent, opts)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(opts.width or 330, 24)
    local t = ns.Text(holder, "GameFontHighlight")
    t:SetPoint("LEFT")
    t:SetText(opts.label)
    local btn = ns.Button(holder, "", opts.buttonWidth or 110, 22)
    btn:SetPoint("RIGHT")
    btn.tip = opts.tip
    local function IndexOf(v)
        for i, c in ipairs(opts.choices) do if c[1] == v then return i end end
        return 1
    end
    function holder:Update() btn:SetLabel(opts.choices[IndexOf(opts.get())][2]) end
    btn:SetScript("OnClick", function()
        local i = IndexOf(opts.get()) % #opts.choices + 1
        opts.set(opts.choices[i][1])
        holder:Update()
    end)
    return holder
end

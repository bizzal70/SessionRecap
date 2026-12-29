local _, ns = ...

-- Which button does what, for the controller in your hands. One file, the
-- same in every addon that has it.
--
--   * Pictures: the game keeps its own for Xbox, PlayStation and Nintendo
--     style controllers and picks the set itself. A hint is written with the
--     button's place, "{A} Choose  {B} Close", and shows the game's picture:
--     on a PlayStation controller, Cross and Circle.
--   * Names, where there can be no picture (chat, or no picture found).
--   * A bar under a window that says what the buttons do right now: A for
--     what the cursor is on, Y for the green button, B to close.
--
-- Read only: nothing of the game's is changed, and nothing shows without a
-- controller.

local Hints = {}
ns.PadHints = Hints

-- Written by the button's place on an Xbox controller.
local KEYS = {
    A = "PAD1", B = "PAD2", X = "PAD3", Y = "PAD4",
    LB = "PADLSHOULDER", RB = "PADRSHOULDER", LT = "PADLTRIGGER", RT = "PADRTRIGGER",
    DPAD = "DIRPAD",
}
local NAMES = {
    xbox = { DPAD = "D-pad" },
    ps = { A = "Cross", B = "Circle", X = "Square", Y = "Triangle", LB = "L1", RB = "R1", LT = "L2", RT = "R2", DPAD = "D-pad" },
    -- The same places, with Nintendo's letters on them.
    switch = { A = "B", B = "A", X = "Y", Y = "X", LB = "L", RB = "R", LT = "ZL", RT = "ZR", DPAD = "D-pad" },
}

function Hints.PadUI()
    if not (InputUtil and InputUtil.IsGamepadUIEnabled) then return false end
    local ok, yes = pcall(InputUtil.IsGamepadUIEnabled)
    return ok and yes and true or false
end

-- The game's picture for a button now (nil when it has none), by its name
-- here ("A") or the game's ("PAD1").
local known = {}
function Hints.Atlas(key)
    local util = InputIconTextureSetUtility
    if type(util) ~= "table" or type(util.GetNormalActiveInputIconButtonTexture) ~= "function" then return nil end
    local ok, atlas = pcall(util.GetNormalActiveInputIconButtonTexture, KEYS[key] or key)
    if not ok or type(atlas) ~= "string" or atlas == "" then return nil end
    if known[atlas] == nil then
        local info = false
        if C_Texture and C_Texture.GetAtlasInfo then
            local okInfo, found = pcall(C_Texture.GetAtlasInfo, atlas)
            info = okInfo and found and true or false
        end
        known[atlas] = info
    end
    return known[atlas] and atlas or nil
end

-- "xbox", "ps" or "switch": told by the picture the game would show.
local function Pictures()
    local atlas = Hints.Atlas("A") or ""
    return atlas:find("^gamepad%-ps") and "ps" or atlas:find("^gamepad%-switch") and "switch" or "xbox"
end

-- With its controller menus off, the game shows the plain set for every
-- controller. Then the controller itself is asked, as the game does.
local LABELS = { Shapes = "ps", Reverse = "switch" }
function Hints.Style()
    local style = Pictures()
    if style ~= "xbox" or not (C_GamePad and C_GamePad.GetActiveDeviceID and C_GamePad.GetDeviceMappedState) then return style end
    local ok, device = pcall(function() return C_GamePad.GetDeviceMappedState(C_GamePad.GetActiveDeviceID()) end)
    return ok and type(device) == "table" and LABELS[device.labelStyle or ""] or style
end

function Hints.Name(key)
    return NAMES[Hints.Style()][key] or key
end

-- "{A} Choose" with pictures (size: how tall, for the text it's in).
function Hints.Fill(text, size)
    size = size or 26
    local right = Pictures() == Hints.Style()   -- else the name: no picture of another controller
    return (text:gsub("{(%u+)}", function(key)
        if not KEYS[key] then return nil end
        local atlas = right and Hints.Atlas(key)
        return atlas and ("|A:%s:%d:%d:0:0|a"):format(atlas, size, size) or Hints.Name(key)
    end))
end

-- The same with names, for chat.
function Hints.Say(text)
    return (text:gsub("{(%u+)}", function(key) return KEYS[key] and Hints.Name(key) or nil end))
end

---------------------------------------------------------------------------
-- What the buttons do right now
---------------------------------------------------------------------------

local MAX = 26

-- A button's own words, plain and short; nil when it has none that fit.
local function Words(button)
    if type(button.padDoes) == "function" then
        local ok, words = pcall(button.padDoes, button)
        return ok and type(words) == "string" and words or nil
    elseif type(button.padDoes) == "string" then return button.padDoes end
    local text
    local label = type(button.label) == "table" and button.label or nil
    for _, from in ipairs({ label or false, button }) do
        if from and not text then
            local ok, words = pcall(function() return from.GetText and from:GetText() end)
            if ok and type(words) == "string" and words ~= "" then text = words end
        end
    end
    if not text then return nil end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|A.-|a", ""):gsub("|T.-|t", ""):gsub("^[%s<]+", ""):gsub("%s+$", "")
    if text:lower() == "x" then return "Close" end
    if #text < 2 or #text > MAX or text:find("\n", 1, true) then return nil end
    return text
end
Hints.Words = Words

local function Is(button, kind)
    local ok, yes = pcall(function() return button:IsObjectType(kind) end)
    return ok and yes and true or false
end

local function Enabled(button)
    local ok, yes = pcall(function() return not button.IsEnabled or button:IsEnabled() end)
    return not ok or yes ~= false
end

-- The button the game's cursor is on, and whether it is in `window`.
function Hints.Current(window)
    local nav = SmartNavigation
    if type(nav) ~= "table" or type(nav.GetCurrentButton) ~= "function" then return nil, false end
    local ok, button = pcall(nav.GetCurrentButton, nav)
    if not ok or type(button) ~= "table" then return nil, false end
    local up, steps = button, 0
    while up and up ~= window and steps < 30 do
        local okUp, parent = pcall(up.GetParent, up)
        up, steps = okUp and parent or nil, steps + 1
    end
    return button, up == window
end

-- The hint for a window, still with {A}; nil when its buttons aren't in
-- use (no controller, a fight, or the cursor is in another window).
-- options: go (the green button Y presses), front and back (hints of its
-- own, before and after), close (what B does; "Close").
function Hints.Line(window, options)
    options = options or {}
    if not Hints.PadUI() or (InCombatLockdown and InCombatLockdown()) then return nil end
    local button, mine = Hints.Current(window)
    if button and not mine then return nil end
    local parts = {}
    if options.front then parts[#parts + 1] = options.front end
    local close = options.close or "Close"
    if button and Enabled(button) then
        local does = Words(button) or Is(button, "EditBox") and "Type" or "Choose"
        -- On the x (or a Back button) A and B do the same: said once.
        if does ~= close then parts[#parts + 1] = "{A} " .. does end
    end
    local go = options.go
    if go and go ~= button and go.allowed ~= false and Enabled(go) then parts[#parts + 1] = "{Y} " .. (Words(go) or "Green button") end
    if options.back then parts[#parts + 1] = options.back end
    parts[#parts + 1] = "{B} " .. close
    return table.concat(parts, "    ")
end

-- Runs `refresh` a few times a second while `window` is open.
function Hints.Watch(window, refresh)
    local watch = CreateFrame("Frame", nil, window)
    local since = 0
    watch:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 0.2 then return end
        since = 0
        if ns.Try then ns.Try("hints", refresh) else pcall(refresh) end
    end)
    return watch
end

---------------------------------------------------------------------------
-- The bar: under the window, or over it where there is no room
---------------------------------------------------------------------------

local HEIGHT = 30

local function Place(bar, window)
    local ok, bottom = pcall(window.GetBottom, window)
    local over = ok and type(bottom) == "number" and bottom < HEIGHT + 4
    if bar.over == over then return end
    bar.over = over
    bar:ClearAllPoints()
    if over then bar:SetPoint("BOTTOM", window, "TOP", 0, 2) else bar:SetPoint("TOP", window, "BOTTOM", 0, -2) end
end

-- window.padHints (optional): options for Hints.Line, or a function giving
-- them.
function Hints.Bar(window)
    if window.padBar then return window.padBar end
    local bar = CreateFrame("Frame", nil, window)
    window.padBar = bar
    bar:SetHeight(HEIGHT)
    if bar.EnableMouse then bar:EnableMouse(false) end
    local fill = bar:CreateTexture(nil, "BACKGROUND")
    fill:SetAllPoints()
    fill:SetColorTexture(0.05, 0.05, 0.06, 0.97)
    bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    bar.text:SetPoint("CENTER")
    if bar.text.SetWordWrap then bar.text:SetWordWrap(false) end
    bar:Hide()
    local function Refresh()
        local options = window.padHints
        if type(options) == "function" then options = options() end
        local with = {}
        for key, value in pairs(options or {}) do with[key] = value end
        if with.go == nil and ns.DPad and ns.DPad.GoTarget then
            local go = ns.DPad.GoTarget()
            -- Only this window's own green button.
            local up, steps = go, 0
            while up and up ~= window and steps < 30 do up, steps = up:GetParent(), steps + 1 end
            with.go = up and go or nil
        end
        -- With the cursor put away (a tap on the world does that) the game's B
        -- does its usual job: only a window that borrows B itself
        -- (PadClose.lua) still closes with it.
        local reach = Hints.Current(window) or window.padCloseName or window.padClose
        local line = reach and Hints.Line(window, with)
        if not line then bar:Hide() return end
        local text = Hints.Fill(line)
        if bar.words ~= text then
            bar.words = text
            bar.text:SetText(text)
            local ok, width = pcall(bar.text.GetStringWidth, bar.text)
            bar:SetWidth((ok and tonumber(width) or 300) + 28)
        end
        Place(bar, window)
        bar:Show()
    end
    bar.Refresh = Refresh
    Hints.Watch(window, Refresh)
    return bar
end

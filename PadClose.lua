local _, ns = ...

-- The controller's B button (PAD2) closes this addon's windows, as Escape
-- and their X do: while a window is shown, B is bound to closing it, and it
-- gets its usual job back once the window hides. When a fight starts B is
-- handed back at once, and borrowed again once the fight is over. The same
-- happens while the loot window is open, which uses A, X and B itself.
-- B is the only button borrowed unless a window asks for others (keys
-- below). A window with pages laid over it can have B shut the page first
-- (window.padBack). One file, the same in every addon that has it.

local padWindows = {}
local padFrame = CreateFrame("Frame")

local inFight = false
local lootOpen = false
local function PadApply(window)
    if not (SetOverrideBinding and ClearOverrideBindings) then return end
    if InCombatLockdown and InCombatLockdown() then return end
    ClearOverrideBindings(window)
    if window:IsShown() and not inFight and not lootOpen then
        SetOverrideBinding(window, true, "PAD2", "CLICK " .. window.padCloseName .. ":LeftButton")
        for key, buttonName in pairs(window.padKeys or {}) do
            SetOverrideBinding(window, true, key, "CLICK " .. buttonName .. ":LeftButton")
        end
    end
end

padFrame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" or event == "LOOT_OPENED" then
        -- A fight is starting: the buttons go back to their usual jobs now,
        -- the last moment the game allows a change, even with a window open.
        -- Likewise while the loot window is open, so B closes that.
        if event == "LOOT_OPENED" then lootOpen = true else inFight = true end
        -- Looting mid-fight: the buttons were already handed back when the
        -- fight started, and the game refuses binding changes now
        -- ("Interface action failed").
        if event == "LOOT_OPENED" and InCombatLockdown and InCombatLockdown() then return end
        for _, window in ipairs(padWindows) do
            if ClearOverrideBindings then pcall(ClearOverrideBindings, window) end
        end
    else
        if event == "LOOT_CLOSED" then lootOpen = false else inFight = false end
        for _, window in ipairs(padWindows) do ns.Try("PadApply", PadApply, window) end
    end
end)
for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "LOOT_OPENED", "LOOT_CLOSED" }) do
    pcall(padFrame.RegisterEvent, padFrame, event)
end

-- window: the frame; name: its global name; keys: optional { PADDUP = fn, ... }
-- for other buttons to borrow while it is shown.
-- window.padBack (optional, set by the window): returns true when it shut
-- a page over the window, and then B leaves the window open.
function ns.CloseWithPadB(window, name, keys)
    if not window or type(name) ~= "string" or window.padCloseName then return end
    -- Invisible buttons for the bindings to press: never placed on screen,
    -- and not clickable with the mouse.
    window.padCloseName = name .. "PadClose"
    local close = CreateFrame("Button", window.padCloseName, UIParent)
    close:EnableMouse(false)
    close:SetScript("OnClick", function()
        if window.padBack and window.padBack() then return end
        window:Hide()
    end)
    window.padClose = close
    window.padKeys = {}
    for key, action in pairs(type(keys) == "table" and keys or {}) do
        local buttonName = name .. "Pad" .. key
        local button = CreateFrame("Button", buttonName, UIParent)
        button:EnableMouse(false)
        button:SetScript("OnClick", function() action() end)
        window.padKeys[key] = buttonName
    end
    padWindows[#padWindows + 1] = window
    window:HookScript("OnShow", function(self) ns.Try("PadApply", PadApply, self) end)
    window:HookScript("OnHide", function(self) ns.Try("PadApply", PadApply, self) end)
    -- The controller's cursor goes into the window too (DPad.lua), unless
    -- the D-pad has jobs of its own there.
    local own = false
    for key in pairs(type(keys) == "table" and keys or {}) do
        if tostring(key):find("^PADD") then own = true end
    end
    if ns.DPad and not own then ns.DPad.Window(window) end
end

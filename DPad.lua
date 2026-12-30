local addonName, ns = ...

-- Where the controller's D-pad goes next. The game's own cursor jumps to the
-- nearest middle point within 45 degrees, so from a wide row it lands on
-- something off to the side, and in the bags it counts slots instead of
-- looking. This works it out the way the eye does and tells the game, button
-- by button, as the cursor arrives on each:
--   * Down and Up keep to the same column: what is straight below or above
--     wins, then the nearest to the side.
--   * Left and Right keep to the same row, and only cross to another part of
--     the window when nothing is level.
--   * Back the way you came goes back to where you were.
--   * In a list, Up and Down go row by row, scrolling as needed.
-- Only the game's own settings for this are used (made safe for addons), and
-- never in a fight; in a fight the game's own cursor takes over again.

local H = ns.H or {}
local Pad = {}
H.Pad = Pad
ns.DPad = Pad

local BACK = { UP = "DOWN", DOWN = "UP", LEFT = "RIGHT", RIGHT = "LEFT" }
local WAYS = { "UP", "DOWN", "LEFT", "RIGHT" }
Pad.WAYS = WAYS

local function Fighting() return InCombatLockdown and InCombatLockdown() and true or false end

function Pad.Allowed()
    return type(SMART_NAV_INPUT_DIRECTION) == "table" and type(SmartNavigation_AddJumpNavigationOverride) == "function" and not Fighting()
end

-- A box: l, r, b, t and its middle, from a frame (nil when not on screen).
function Pad.Box(frame)
    local get = frame.GetScaledRect or frame.GetRect
    if not get then return nil end
    local ok, l, b, w, h = pcall(get, frame)
    if not (ok and type(l) == "number" and type(b) == "number" and type(w) == "number" and type(h) == "number") then return nil end
    if w <= 0 or h <= 0 then return nil end
    return { l = l, b = b, r = l + w, t = b + h, w = w, h = h, cx = l + w / 2, cy = b + h / 2, frame = frame }
end

-- The best of `boxes` to go to from `from`, going `way`. strict: Left and
-- Right only go to what is level (for the bags, a grid).
function Pad.Best(from, boxes, way, strict)
    local best, bestScore
    local vertical = way == "UP" or way == "DOWN"
    for _, c in ipairs(boxes) do
        if c ~= from and c.frame ~= from.frame then
            local ahead, gap
            if way == "DOWN" then ahead, gap = c.cy < from.b + 1 and c.t < from.cy, from.b - c.t
            elseif way == "UP" then ahead, gap = c.cy > from.t - 1 and c.b > from.cy, c.b - from.t
            elseif way == "RIGHT" then ahead, gap = c.cx > from.r - 1 and c.l > from.cx, c.l - from.r
            else ahead, gap = c.cx < from.l + 1 and c.r < from.cx, from.l - c.r end
            if ahead then
                gap = math.max(0, gap)
                local side, diff
                if vertical then
                    side = math.max(0, c.l - from.r, from.l - c.r)
                    diff = math.abs(c.cx - from.cx)
                    -- From a wide row, what lines up with its left end.
                    if from.w > 2 * c.w then diff = math.min(diff, math.abs(c.l - from.l)) end
                else
                    side = math.max(0, c.b - from.t, from.b - c.t)
                    diff = math.abs(c.cy - from.cy)
                end
                local fine = side == 0 or vertical
                    or (not strict and (from.part == nil or c.part == from.part))
                if fine then
                    local score = gap + 3 * side + 0.15 * diff
                    -- What is level (or in line, going Up and Down) always first;
                    -- else what is nearest that way, however far across.
                    if side > 0 then score = 100000 + 3 * side + 0.2 * gap end
                    if not bestScore or score < bestScore then best, bestScore = c, score end
                end
            end
        end
    end
    return best
end

-- Tells the game where `way` goes from `button` (nil: the game decides).
local function Set(button, way, to)
    button.padSet = button.padSet or {}
    if button.padSet[way] == to then return end
    local ok = pcall(SmartNavigation_AddJumpNavigationOverride, button, SMART_NAV_INPUT_DIRECTION[way], to)
    if ok then button.padSet[way] = to end
end
Pad.Set = Set

function Pad.Clear(button)
    if not (type(button) == "table" and button.padSet and Pad.Allowed()) then return end
    for _, way in ipairs(WAYS) do Set(button, way, nil) end
end

----------------------------------------------------------------------------
-- The add-on's own window
----------------------------------------------------------------------------

local function Ignored(frame)
    if frame.padSkip then return true end
    if type(SmartNavigation_IsFrameIgnored) == "function" then
        local ok, yes = pcall(SmartNavigation_IsFrameIgnored, frame)
        if ok and yes then return true end
    end
    return false
end

local function Focusable(frame)
    local ok, yes = pcall(function()
        if frame:IsObjectType("Button") or frame:IsObjectType("EditBox") then return true end
        return frame:GetScript("OnMouseUp") ~= nil or frame:GetScript("OnMouseDown") ~= nil
    end)
    return ok and yes
end

local function Inside(box, x, y) return x > box.l and x < box.r and y > box.b and y < box.t end

-- Everything the cursor can stop on, as boxes. Each knows which part of the
-- window it is in (the top bar, the page, the bottom bar) and the cover
-- (a panel shown over the rest) it is in, if any.
function Pad.Collect(root)
    local found, covers = {}, {}
    local function Walk(frame, part, clip, cover)
        if not frame:IsVisible() or Ignored(frame) then return end
        if frame.padCover then
            local box = Pad.Box(frame)
            if box then covers[#covers + 1] = box; cover = box end
        end
        if frame ~= root and Focusable(frame) then
            local box = Pad.Box(frame)
            if box and (not clip or Inside(clip, box.cx, box.cy)) then
                box.part, box.cover = part, cover
                found[#found + 1] = box
            end
        end
        local scrolls = frame.IsObjectType and frame:IsObjectType("ScrollFrame")
        if scrolls then clip = Pad.Box(frame) or clip end
        for _, child in ipairs({ frame:GetChildren() }) do
            Walk(child, part or (frame == root and child) or nil, clip, cover)
        end
    end
    Walk(root, nil, nil, nil)
    Pad.covered = #covers > 0 and covers or nil
    -- What a shown panel covers can't be reached.
    if #covers > 0 then
        local open = {}
        for _, box in ipairs(found) do
            local hidden = false
            if not box.cover then
                for _, cover in ipairs(covers) do if Inside(cover, box.cx, box.cy) then hidden = true end end
            end
            if not hidden then open[#open + 1] = box end
        end
        found = open
    end
    return found
end

-- The row before or after in the same list, also when scrolled out of sight.
local function NextRow(row, by)
    local rows = row.padList and row.padList.rows
    if not rows then return nil end
    local index = row.padIndex + by
    while rows[index] do
        local other = rows[index]
        if not other:IsShown() then return nil end
        if not other.padSkip then return other end
        index = index + by
    end
end

local last, cameBack
local recent = {}         -- the last buttons the cursor was on
function Pad.Work(button, root)
    if not (button and root and Pad.Allowed()) then return end
    local boxes = Pad.Collect(root)
    local from
    for _, box in ipairs(boxes) do if box.frame == button then from = box end end
    from = from or Pad.Box(button)
    if not from then return end
    -- A cover (a page laid over the window) can be gone into from the rest
    -- of the window: what it hides is already left out, and the top bar
    -- above it stays reachable. On a cover, its own buttons come first; the
    -- cursor steps out to the rest of the window only where the cover has
    -- nothing more that way (Up from its top row reaches the title bar's
    -- Options and close), so it is never trapped on it. As AuctionMate's
    -- Pad.lua does for its Buy filters.
    local outside
    if from.cover then
        local mine = {}
        outside = {}
        for _, box in ipairs(boxes) do
            if box.cover and box.cover.frame == from.cover.frame then mine[#mine + 1] = box
            elseif not box.cover then outside[#outside + 1] = box end
        end
        boxes = mine
    end
    for _, way in ipairs(WAYS) do
        local to
        local pin = button.padPins and button.padPins[way]
        if pin and pin:IsVisible() then to = pin end
        if not to and cameBack and cameBack.button == button and cameBack.way == way and cameBack.to:IsVisible() then to = cameBack.to end
        if not to and button.padList and (way == "UP" or way == "DOWN") then to = NextRow(button, way == "UP" and -1 or 1) end
        if not to then
            local best = Pad.Best(from, boxes, way) or (outside and Pad.Best(from, outside, way))
            to = best and best.frame
        end
        Set(button, way, to)
    end
end

-- The cursor has come to `button` (the game says so).
function Pad.Arrived(button, root)
    if last and last ~= button and last.padSet then
        for _, way in ipairs(WAYS) do
            if last.padSet[way] == button then cameBack = { button = button, way = BACK[way], to = last } end
        end
    end
    if cameBack and cameBack.button ~= button then cameBack = nil end
    last = button
    recent[#recent + 1] = button
    if #recent > 8 then table.remove(recent, 1) end
    if button.padList and button.padList.Reveal then pcall(button.padList.Reveal, button.padList, button) end
    Pad.Work(button, root)
end

-- A button gone from under the cursor (its page was closed, or another page
-- lies over it): the game leaves its cursor hanging there until the D-pad is
-- pressed. It goes back to the last button you were on that is still there,
-- else to where the window says it starts, else to the first one.

local function Under(frame, root)
    local steps = 0
    while frame and frame ~= root and steps < 40 do frame, steps = frame.GetParent and frame:GetParent() or nil, steps + 1 end
    return frame == root
end

function Pad.Land(root, button)
    if not Under(button, root) or Fighting() then return false end
    if not (SmartNavigation and SmartNavigation.SetTargetButtonForFrame) then return false end
    local open, first = {}, nil
    for _, box in ipairs(Pad.Collect(root)) do open[box.frame] = true; first = first or box.frame end
    if button:IsVisible() then
        -- Only lost when a page lies over it; a row scrolled away is not.
        if open[button] or button.padList or not Pad.covered then return false end
        local box, over = Pad.Box(button), false
        for _, cover in ipairs(Pad.covered) do
            if box and Inside(cover, box.cx, box.cy) and not Under(button, cover.frame) then over = true end
        end
        if not over then return false end
    end
    local to
    for index = #recent, 1, -1 do
        if not to and recent[index] ~= button and open[recent[index]] then to = recent[index] end
    end
    if not to and root.padFirst then
        local ok, start = pcall(root.padFirst)
        if ok and start and open[start] then to = start end
    end
    to = to or first
    if not to then return false end
    pcall(SmartNavigation.RefreshButtonGroups, SmartNavigation, root)
    pcall(SmartNavigation.SetTargetButtonForFrame, SmartNavigation, root, to)
    return true
end

-- Follows the game's cursor on `root` (the add-on's window).
function Pad.Follow(root)
    root.SmartNavigationOnSelect = function(_, button)
        if ns.Try then ns.Try("pad", Pad.Arrived, button, root) else pcall(Pad.Arrived, button, root) end
    end
    -- Things move under the cursor (a list fills in, a panel opens): look again now and then.
    -- Only with the controller in use; on the same button, once a second
    -- (a new button is worked out as the cursor arrives on it).
    local since, sameFor, lastButton = 0, 0, nil
    local watch = CreateFrame("Frame", nil, root)
    watch:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 0.25 then return end
        sameFor = sameFor + since
        since = 0
        if not (SmartNavigation and SmartNavigation.GetCurrentButton and Pad.Allowed()) then return end
        if Pad.PadUI and not Pad.PadUI() then return end
        local ok, button = pcall(SmartNavigation.GetCurrentButton, SmartNavigation)
        if not (ok and button and button.IsVisible) then return end
        if not button:IsVisible() then pcall(Pad.Land, root, button) return end
        if button == lastButton and sameFor < 1 then return end
        if Pad.covered and select(2, pcall(Pad.Land, root, button)) == true then return end
        lastButton, sameFor = button, 0
        local up = button
        while up and up ~= root do up = up:GetParent() end
        if up == root then pcall(Pad.Work, button, root) end
    end)
end

-- The same, for a fixed grid of boxes (the bags): worked out once, all at
-- once, so it holds in a fight too.
function Pad.Grid(boxes)
    if not Pad.Allowed() then return end
    for _, from in ipairs(boxes) do
        for _, way in ipairs(WAYS) do
            local best = Pad.Best(from, boxes, way, true)
            Set(from.frame, way, best and best.frame or nil)
        end
    end
end

----------------------------------------------------------------------------
-- Any other window of the add-on: the controller's cursor goes into it
-- while it is open (A presses, B closes, the D-pad moves as above).
----------------------------------------------------------------------------

local function PadUI()
    if not (InputUtil and InputUtil.IsGamepadUIEnabled) then return false end
    local ok, yes = pcall(InputUtil.IsGamepadUIEnabled)
    return ok and yes and true or false
end
Pad.PadUI = PadUI

local function Manager() return type(GamepadMode) == "table" and GamepadMode.FrameControlsManager or nil end

-- The game's yellow pointer can stay up after a window has gone, holding the
-- stick and D-pad until the screen is tapped (seen 4 Dec 2026). With no
-- window of the game's left open, it is put away with the game's own
-- HideCursor.
function Pad.PointerLeftOver()
    if Fighting() then return false end
    local manager, nav = Manager(), SmartNavigation
    if not (manager and manager.GetShownFrameCount and type(nav) == "table" and nav.HideCursor and nav.IsShown and nav.GetAlpha) then return false end
    local ok, count = pcall(manager.GetShownFrameCount, manager)
    if not ok or count ~= 0 then return false end
    local okShown, shown = pcall(nav.IsShown, nav)
    local okAlpha, alpha = pcall(nav.GetAlpha, nav)
    if not (okShown and shown and okAlpha and type(alpha) == "number" and alpha > 0.5) then return false end
    pcall(nav.HideCursor, nav)
    return true
end

local function TidyLater()
    if C_Timer and C_Timer.After then C_Timer.After(0.2, function() pcall(Pad.PointerLeftOver) end) end
end

-- True while the game still counts this window as open on the controller.
local function Held(manager, window)
    if not (manager and type(manager.shownFrames) == "table") then return false end
    for _, frame in ipairs(manager.shownFrames) do if frame == window then return true end end
    return false
end

local windows, late = {}, nil

-- A window closed by touch or mouse: the game ignores FrameHidden while the
-- controller is put down, but keeps its list of windows. Back on the
-- controller, the closed window still had A, B, X and Y (seen 21 Dec 2026).
-- So any window no longer on screen is let go again here.
local function LetGo()
    local manager = Manager()
    for frame, info in pairs(windows) do
        if not frame:IsShown() and Held(manager, frame) then pcall(info.detach, true) end
    end
end

-- Where the cursor starts when a window opens: window.padFirst() gives the
-- button (nil: the game picks). Left alone the game takes the first button it
-- finds, unless another is both higher and further left.
function Pad.Start(window)
    if not (window.padFirst and SmartNavigation and SmartNavigation.SetTargetButtonForFrame and C_Timer and C_Timer.After) then return end
    C_Timer.After(0, function()
        if not window:IsVisible() or Fighting() or not PadUI() then return end
        local ok, first = pcall(window.padFirst)
        if not (ok and first and first:IsVisible()) then return end
        pcall(SmartNavigation.RefreshButtonGroups, SmartNavigation, window)
        pcall(SmartNavigation.SetTargetButtonForFrame, SmartNavigation, window, first)
    end)
end

function Pad.Window(window)
    if not window or windows[window] then return end
    windows[window] = { on = false }
    local state = windows[window]
    local function Attach()
        if state.on or not window:IsShown() or Fighting() or not PadUI() then return end
        local manager = Manager()
        if not (manager and manager.FrameShown and manager.FrameHidden) then return end
        state.on = pcall(manager.FrameShown, manager, window)
        if state.on and state.fresh then state.fresh = false; Pad.Start(window) end
    end
    local function Detach(held)
        if not state.on and not held then return end
        if Fighting() then state.stale = true; return end   -- let go once the fight is over
        local manager = Manager()
        if manager then pcall(manager.FrameHidden, manager, window) end
        state.on, state.stale = false, false
        TidyLater()
    end
    state.attach, state.detach = Attach, Detach
    -- The game's own B/close: a page over the window is shut first when the
    -- window says so (window.padBack, as in PadClose.lua).
    window.SmartNavigationCloseHandler = function()
        if window.padBack and window.padBack() then return true end
        window:Hide(); return true
    end
    window:HookScript("OnShow", function()
        state.fresh = true
        if C_Timer and C_Timer.After then C_Timer.After(0, function() pcall(Attach) end) else pcall(Attach) end
    end)
    window:HookScript("OnHide", function() pcall(Detach, Held(Manager(), window)) end)
    Pad.Follow(window)
    if ns.PadHints and not window.padNoBar then ns.PadHints.Bar(window) end   -- what the buttons do
    -- What is on the window changes (rows fill in, tabs switch): let the
    -- game's cursor see it again now and then.
    local since = 0
    local look = CreateFrame("Frame", nil, window)
    look:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 1 then return end
        since = 0
        if state.on and not Fighting() and SmartNavigation and SmartNavigation.RefreshButtonGroups then
            pcall(SmartNavigation.RefreshButtonGroups, SmartNavigation, window)
        end
    end)
    if not late then
        late = CreateFrame("Frame")
        pcall(late.RegisterEvent, late, "PLAYER_REGEN_ENABLED")
        pcall(late.RegisterEvent, late, "GAME_PAD_ACTIVE_CHANGED")
        late:SetScript("OnEvent", function(_, event, active)
            if event == "GAME_PAD_ACTIVE_CHANGED" then
                -- Back on the controller: let go of windows closed in the
                -- meantime, and hand over the ones still open.
                for _, info in pairs(windows) do info.on = false end
                if not active then return end
                pcall(LetGo)
                if not (C_Timer and C_Timer.After) then return end
                C_Timer.After(0.3, function()
                    pcall(LetGo)
                    for frame, info in pairs(windows) do
                        if frame:IsShown() then pcall(info.attach) end
                    end
                end)
                return
            end
            pcall(LetGo)   -- the end of a fight
            for frame, info in pairs(windows) do
                if info.stale and not frame:IsShown() then pcall(info.detach)
                elseif frame:IsShown() then pcall(info.attach) end
            end
        end)
    end
    if window:IsShown() then pcall(Attach) end
end

-- Y presses the main button: Pad.Go(button, rank) marks a button as one Y
-- may press. Of those on screen, the one with the lowest rank (1 = the main
-- thing to do there) shows the controller's Y and is pressed by Y. While one
-- is on screen, Y is bound to an invisible button (and bound back whenever
-- the game's controller menus take it); the game's own tables are never
-- touched. Never in a fight.
local goButtons, goWatch, goOwner = {}, nil, nil
local GO_NAME = (addonName or "Pad") .. "PadGo"

local function GoTarget()
    local best
    for _, button in ipairs(goButtons) do
        -- A greyed-out button is passed over: Y pressing it did nothing,
        -- and the game took the press for its own.
        local enabled = not button.IsEnabled or button:IsEnabled()
        if enabled and button:IsVisible() and (not best or button.yRank < best.yRank) then best = button end
    end
    return best
end
Pad.GoTarget = GoTarget

local function Glyph(button)
    local height = button:GetHeight() or 0
    if height < 10 then height = 22 end   -- not sized yet
    local size = math.max(14, math.min(26, math.floor(height - 4)))
    local glyph = CreateFrame("Frame", nil, button)
    glyph:SetSize(size, size)
    glyph:SetPoint("LEFT", 4, 0)
    local art = glyph:CreateTexture(nil, "ARTWORK")
    art:SetAllPoints()
    local atlas
    local util = InputIconTextureSetUtility
    if type(util) == "table" and type(util.GetNormalActiveInputIconButtonTexture) == "function" then
        for _, key in ipairs({ GAMEPAD_FACE_TOP or false, "PAD4" }) do
            if key and not atlas then
                local ok, found = pcall(util.GetNormalActiveInputIconButtonTexture, key)
                if ok and type(found) == "string" and found ~= "" then atlas = found end
            end
        end
    end
    local known = false
    if atlas and C_Texture and C_Texture.GetAtlasInfo then
        local ok, info = pcall(C_Texture.GetAtlasInfo, atlas)
        known = ok and info and true or false
    end
    if known and pcall(art.SetAtlas, art, atlas) then
        Pad.glyphFrom = "game: " .. atlas
    else
        art:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
        art:SetVertexColor(0.98, 0.78, 0.12, 1)
        local ring = glyph:CreateTexture(nil, "BACKGROUND")
        ring:SetPoint("TOPLEFT", -1, 1)
        ring:SetPoint("BOTTOMRIGHT", 1, -1)
        ring:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
        ring:SetVertexColor(0.05, 0.05, 0.05, 0.9)
        local letter = glyph:CreateFontString(nil, "OVERLAY", size >= 22 and "GameFontNormalLarge" or "GameFontNormal")
        letter:SetPoint("CENTER", 0, 0)
        letter:SetText("Y")
        letter:SetTextColor(0.12, 0.09, 0.02)
        Pad.glyphFrom = "drawn"
    end
    glyph:Hide()
    glyph.art, glyph.atlas = art, known and atlas or nil
    return glyph, size
end

-- The Y picture on the button Y will press only; its words move over.
local function MarkGo(target)
    for _, button in ipairs(goButtons) do
        local on = button == target
        -- The picture follows the controller in use: made before one was,
        -- it stayed an Xbox Y on a PlayStation controller.
        local glyph = button.yGlyph
        if on and glyph.atlas and ns.PadHints then
            local atlas = ns.PadHints.Atlas("Y")
            if atlas and atlas ~= glyph.atlas and pcall(glyph.art.SetAtlas, glyph.art, atlas) then glyph.atlas = atlas end
        end
        if button.glyphOn ~= on then
            button.glyphOn = on
            button.yGlyph:SetShown(on)
            local label = button.label or (button.GetFontString and button:GetFontString())
            if label and label.GetNumPoints and label.GetPoint then
                -- Where the words sat, kept the first time: centred words
                -- move over by half the Y, words held at the left edge clear it.
                if not button.yPoints then
                    button.yPoints = {}
                    for i = 1, label:GetNumPoints() do button.yPoints[i] = { label:GetPoint(i) } end
                end
                label:ClearAllPoints()
                local size = button.yGlyphSize
                for _, at in ipairs(button.yPoints) do
                    local point, relativeTo, relativePoint, x, y = at[1], at[2], at[3], at[4] or 0, at[5] or 0
                    if on and point:find("LEFT") then x = math.max(x, size + 8)
                    elseif on and not point:find("RIGHT") then x = x + math.floor(size / 2) end
                    label:SetPoint(point, relativeTo, relativePoint, x, y)
                end
            end
        end
    end
end

local function BindY(want)
    if not (SetOverrideBindingClick and ClearOverrideBindings) or Fighting() then return end
    if not want then
        if goOwner.bound then ClearOverrideBindings(goOwner); goOwner.bound = false end
        return
    end
    local ok, action = pcall(GetBindingAction, "PAD4", true)
    if ok and type(action) == "string" then
        if action == "CLICK " .. GO_NAME .. ":LeftButton" then return end
        -- Another addon's window has Y for its own green button: leave it.
        if action:match("^CLICK %w+Go:LeftButton$") then return end
    end
    ClearOverrideBindings(goOwner)
    SetOverrideBindingClick(goOwner, true, "PAD4", GO_NAME)
    goOwner.bound = true
end

function Pad.Go(button, rank)
    if not button or button.yRank then return end
    button.yRank = rank or 1
    button.yGlyph, button.yGlyphSize = Glyph(button)
    goButtons[#goButtons + 1] = button
    if goWatch then return end
    goOwner = CreateFrame("Frame")
    local press = CreateFrame("Button", GO_NAME, UIParent)
    press:EnableMouse(false)
    press:RegisterForClicks("AnyDown")
    press:SetScript("OnClick", function()
        local go = GoTarget()
        if not (go and go:IsEnabled()) then return end
        -- One press, even if two routes carried it here.
        local now = GetTime and GetTime() or 0
        if press.at and now - press.at < 0.25 then return end
        press.at = now
        go:Click()
    end)
    goWatch = CreateFrame("Frame")
    local since = 1
    goWatch:SetScript("OnUpdate", function(_, elapsed)
        since = since + (elapsed or 0)
        if since < 0.5 then return end
        since = 0
        local target = PadUI() and GoTarget() or nil
        MarkGo(target)
        BindY(target ~= nil)
    end)
    -- A fight: Y goes back to its usual job at once.
    pcall(goWatch.RegisterEvent, goWatch, "PLAYER_REGEN_DISABLED")
    goWatch:SetScript("OnEvent", function()
        if ClearOverrideBindings then pcall(ClearOverrideBindings, goOwner) end
        goOwner.bound = false
    end)
end

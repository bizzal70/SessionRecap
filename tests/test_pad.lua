-- Where the D-pad goes (Pad.lua), on made-up layouts. Pure geometry: no
-- game needed. Boxes are given as left, top, width, height (y grows upward).

local ns = { H = {} }
local chunk = assert(loadfile(ADDON_DIR .. "/DPad.lua"))
chunk("Test", ns)
local Pad = ns.H.Pad

local failed = 0
local function check(ok, what)
    print((ok and "pass  " or "FAIL  ") .. what)
    if not ok then failed = failed + 1 end
end

local function B(name, l, t, w, h, part)
    return { l = l, t = t, r = l + w, b = t - h, w = w, h = h, cx = l + w / 2, cy = t - h / 2, frame = name, part = part }
end
local function Go(from, boxes, way, strict)
    local best = Pad.Best(from, boxes, way, strict)
    return best and best.frame
end

-- The bags as in the screenshot: groups side by side, slots 42 apart.
do
    local S = 37
    local quest1, quest2 = B("quest1", 8, 500, S, S), B("quest2", 50, 500, S, S)
    local gear = B("gear", 134, 500, S, S)
    local cons1, cons2 = B("cons1", 218, 500, S, S), B("cons2", 260, 500, S, S)
    local mat1, mat2 = B("mat1", 8, 441, S, S), B("mat2", 50, 441, S, S)
    local other = B("other", 134, 441, S, S)
    local free = {}
    for i = 1, 10 do free[i] = B("free" .. i, 8 + (i - 1) * 42, 382, S, S) end
    local search = B("search", 50, 560, 360, 20)
    local all = { quest1, quest2, gear, cons1, cons2, mat1, mat2, other, search }
    for _, f in ipairs(free) do all[#all + 1] = f end
    check(Go(mat2, all, "RIGHT", true) == "other", "bags: Right from the second material goes to Other, level with it")
    check(Go(other, all, "RIGHT", true) == nil, "bags: Right from the last of a row stays put (the game's own then decides)")
    check(Go(other, all, "DOWN", true) == "free4", "bags: Down from Other goes to the free slot straight below")
    check(Go(cons2, all, "DOWN", true) == "free7", "bags: Down from the second consumable skips the empty gap to the slot below it")
    check(Go(other, all, "UP", true) == "gear", "bags: Up from Other goes to Gear above it")
    check(Go(free[1], all, "UP", true) == "mat1", "bags: Up from the first free slot goes to the first material")
    check(Go(quest2, all, "UP", true) == "search", "bags: Up from the top row goes to the search box")
    check(Go(search, all, "DOWN", true) == "quest2", "bags: Down from the search box goes to the slot under its left end")
    check(Go(gear, all, "LEFT", true) == "quest2", "bags: Left from Gear goes to the quest item level with it")
end

-- A window: a list on the left, buttons on the right, a bar on top.
do
    local tabs = { B("tab1", 10, 600, 88, 30, "head"), B("tab2", 104, 600, 88, 30, "head"), B("close", 700, 600, 36, 30, "head") }
    local rows = {}
    for i = 1, 8 do rows[i] = B("row" .. i, 10, 550 - (i - 1) * 40, 400, 40, "page") end
    local post = B("post", 450, 300, 200, 40, "page")
    local price = B("price", 450, 500, 200, 30, "page")
    local all = { tabs[1], tabs[2], tabs[3], post, price }
    for _, r in ipairs(rows) do all[#all + 1] = r end
    check(Go(rows[1], all, "UP", false) == "tab1", "window: Up from a wide row goes to the tab over its left end, not the middle")
    check(Go(tabs[2], all, "DOWN", false) == "row1", "window: Down from a tab goes to the list under it")
    check(Go(rows[2], all, "RIGHT", false) == "price", "window: Right from a row goes to what is level with it")
    check(Go(rows[7], all, "RIGHT", false) == "post", "window: Right from a lower row goes to the button level with it")
    check(Go(post, all, "LEFT", false) == "row7", "window: Left from a button goes to the row level with it")
    check(Go(price, all, "DOWN", false) == "post", "window: Down from the price box goes to Post below it")
    check(Go(tabs[3], all, "DOWN", false) == "price", "window: Down from the close button reaches the right-hand panel")
    check(Go(tabs[3], all, "LEFT", false) == "tab2", "window: Left along the top bar stays on it")
    local foot = B("foot", 10, 100, 120, 30, "foot")
    local more = { post, foot }
    check(Go(post, more, "LEFT", false) == nil, "window: Left never jumps to a lower bar that isn't level")
end

-- The bank's Deposit tab: kinds on the left, a short list top right and
-- the big button bottom right.
do
    local kinds = {}
    for i = 1, 12 do kinds[i] = B("kind" .. i, 8, 600 - (i - 1) * 33, 280, 33, "page") end
    local items = { B("item1", 330, 590, 410, 33, "page"), B("item2", 330, 557, 410, 33, "page") }
    local put = B("put", 577, 250, 180, 36, "page")
    local all = { put, items[1], items[2] }
    for _, k in ipairs(kinds) do all[#all + 1] = k end
    check(Go(kinds[9], all, "RIGHT", false) == "put", "deposit: Right from a low kind goes to the button nearest its height, not the list far above")
    check(Go(kinds[2], all, "RIGHT", false) == "item2", "deposit: Right from a high kind goes to the list row level with it")
    check(Go(items[2], all, "DOWN", false) == "put", "deposit: Down from the list's last row reaches the button")
    check(Go(put, all, "LEFT", false) == "kind12", "deposit: Left from the button goes to the kind level with it")
end

-- Y: the main button on screen gets the Y, and Y is bound to press it.
do
    local made = {}
    local function Frame(_, name)
        local f = { shown = true, enabled = true, scripts = {}, kids = {} }
        function f:SetSize() end
        function f:SetPoint(point, rel, relPoint, x, y)
            self.points = self.points or {}
            self.points[#self.points + 1] = { point, rel, relPoint or point, x or 0, y or 0 }
        end
        function f:ClearAllPoints() self.points = {} end
        function f:GetNumPoints() return #(self.points or {}) end
        function f:GetPoint(i) return unpack(self.points[i]) end
        function f:SetAllPoints() end; function f:SetTexture() end; function f:SetVertexColor() end
        function f:SetText() end; function f:SetTextColor() end; function f:SetAtlas() end
        function f:GetHeight() return 22 end
        function f:CreateTexture() return Frame() end
        function f:CreateFontString() return Frame() end
        function f:Hide() self.shown = false end; function f:Show() self.shown = true end
        function f:SetShown(on) self.shown = on and true or false end
        function f:IsVisible() return self.shown end
        function f:IsEnabled() return self.enabled end
        function f:EnableMouse() end; function f:RegisterForClicks() end; function f:RegisterEvent() end
        function f:SetScript(k, fn) self.scripts[k] = fn end
        function f:Click() self.clicked = (self.clicked or 0) + 1 end
        made[#made + 1] = f
        if name then _G[name] = f end
        return f
    end
    CreateFrame = Frame
    InputUtil = { IsGamepadUIEnabled = function() return true end }
    local bound = {}
    SetOverrideBindingClick = function(owner, _, key, name) bound[key] = name end
    ClearOverrideBindings = function() bound = {} end
    GetBindingAction = function(key) return bound[key] and ("CLICK " .. bound[key] .. ":LeftButton") or "" end
    local main, other = Frame(), Frame()
    main.label, other.label = Frame(), Frame()
    main.label:SetPoint("CENTER")
    other.label:SetPoint("LEFT", other, "LEFT", 8, 0); other.label:SetPoint("RIGHT", other, "RIGHT", -8, 0)
    Pad.Go(main, 1)
    Pad.Go(other, 2)
    local function Tick() for _, f in ipairs(made) do if f.scripts.OnUpdate then f.scripts.OnUpdate(f, 1) end end end
    Tick()
    check(Pad.GoTarget() == main and main.yGlyph.shown and not other.yGlyph.shown, "Y: the main button on screen shows the Y")
    check(bound.PAD4 == "TestPadGo" and _G.TestPadGo, "Y: Y is bound to press it")
    _G.TestPadGo.scripts.OnClick()
    check(main.clicked == 1 and not other.clicked, "Y: and pressing Y presses it")
    main:Hide(); Tick()
    check(Pad.GoTarget() == other and other.yGlyph.shown, "Y: when it goes, the next one takes the Y")
    check(main.label.points[1][4] == 0 and other.label.points[1][4] == 26 and other.label.points[2][4] == -8,
        "Y: the words go back, or move clear of the Y")
    bound.PAD4 = "SomeoneElse"; Tick()
    check(bound.PAD4 == "TestPadGo", "Y: taken back when the game's menus take it")
    bound.PAD4 = "BagMateHouseGo"; Tick()
    check(bound.PAD4 == "BagMateHouseGo", "Y: but left alone while another addon's window has it")
    other:Hide(); bound.PAD4 = "TestPadGo"; Tick()
    check(bound.PAD4 == nil, "Y: let go when no such button is on screen")
    main:Show(); other:Show(); main.enabled = false; Tick()
    check(Pad.GoTarget() == other and other.yGlyph.shown and not main.yGlyph.shown, "Y: a grayed-out button is passed over")
    main.enabled = true
    local put = false
    GamepadMode = { FrameControlsManager = { GetShownFrameCount = function() return 0 end } }
    SmartNavigation = { IsShown = function() return true end, GetAlpha = function() return 1 end, HideCursor = function() put = true end }
    check(Pad.PointerLeftOver() and put, "the game's pointer left up with no window open is put away")
    GamepadMode.FrameControlsManager.GetShownFrameCount = function() return 1 end
    put = false
    check(not Pad.PointerLeftOver() and not put, "while a game window is open the pointer is left alone")
    GamepadMode, SmartNavigation = nil, nil
    CreateFrame, InputUtil, SetOverrideBindingClick, ClearOverrideBindings, GetBindingAction = nil, nil, nil, nil, nil
end

-- A page laid over the window (a cover, like the Options page): the cursor
-- can go into it from the title bar and step back out where the cover has
-- nothing more that way, so it is never trapped on it.
do
    local function F(name, l, t, w, h, parent, kind)
        local f = { name = name, children = {}, kind = kind or "Button", parent = parent }
        if parent then parent.children[#parent.children + 1] = f end
        function f:IsVisible() return true end
        function f:IsObjectType(k) return k == self.kind end
        function f:GetScript() return nil end
        function f:GetChildren() return unpack(self.children) end
        function f:GetParent() return self.parent end
        function f:GetRect() if not w then return nil end return l, t - h, w, h end
        return f
    end
    local root = F("window", 0, 700, 800, 500, nil, "Frame")
    local head = F("head", 0, 700, 800, 40, root, "Frame")
    local spec = F("spec", 500, 695, 90, 30, head)
    local options = F("options", 600, 695, 84, 30, head)
    local close = F("close", 700, 695, 36, 30, head)
    local body = F("body", 0, 660, 800, 460, root, "Frame")
    local row1 = F("row1", 10, 650, 400, 30, body)
    local row2 = F("row2", 10, 610, 400, 30, body)
    local cover = F("cover", 0, 660, 800, 460, body, "Frame")
    cover.padCover = true
    local first = F("first", 20, 640, 200, 30, cover)
    local second = F("second", 20, 600, 200, 30, cover)
    local done = F("done", 680, 240, 100, 30, cover)
    local sets = {}
    SMART_NAV_INPUT_DIRECTION = { UP = 1, DOWN = 2, LEFT = 3, RIGHT = 4 }
    SmartNavigation_AddJumpNavigationOverride = function(button, way, to) sets[button.name .. way] = to and to.name end
    local inHead = { spec = true, options = true, close = true }
    local onCover = { first = true, second = true, done = true }
    Pad.Work(first, root)
    check(sets["first2"] == "second", "cover: Down on the cover goes to its next button")
    check(inHead[sets["first1"] or ""], "cover: Up from its top row steps out to the title bar, not trapped")
    Pad.Work(options, root)
    check(onCover[sets["options2"] or ""], "cover: Down from the title bar goes into the cover")
    Pad.Work(second, root)
    check(sets["second1"] == "first", "cover: Up inside the cover stays on it while it has more that way")
    local hidden = false
    for _, to in pairs(sets) do if to == "row1" or to == "row2" then hidden = true end end
    check(not hidden, "cover: the rows under the cover can't be reached")
    SMART_NAV_INPUT_DIRECTION, SmartNavigation_AddJumpNavigationOverride = nil, nil
end

-- B (PadClose.lua, in the addons that have it): handed back while the loot
-- window is open, other borrowed buttons, and a page shut before the window.
do
    local file = io.open(ADDON_DIR .. "/PadClose.lua", "r")
    if file then
        file:close()
        local events, named = nil, {}
        local saved = { CreateFrame = CreateFrame, UIParent = UIParent, SetOverrideBinding = SetOverrideBinding,
            ClearOverrideBindings = ClearOverrideBindings, InCombatLockdown = InCombatLockdown }
        local function Frame(_, name)
            local f = { shown = false, scripts = {}, hooks = {} }
            function f:SetScript(k, fn) self.scripts[k] = fn end
            function f:HookScript(k, fn) self.hooks[k] = self.hooks[k] or {}; table.insert(self.hooks[k], fn) end
            function f:RegisterEvent() events = self end
            function f:EnableMouse() end
            function f:IsShown() return self.shown end
            function f:Show() self.shown = true; for _, fn in ipairs(self.hooks.OnShow or {}) do fn(self) end end
            function f:Hide() self.shown = false; for _, fn in ipairs(self.hooks.OnHide or {}) do fn(self) end end
            if name then named[name] = f end
            return f
        end
        CreateFrame, UIParent = Frame, {}
        local bound = {}
        SetOverrideBinding = function(owner, _, key, command) bound[owner] = bound[owner] or {}; bound[owner][key] = command end
        ClearOverrideBindings = function(owner) bound[owner] = nil end
        local fighting = false
        InCombatLockdown = function() return fighting end
        local pns = { Try = function(_, fn, ...) return pcall(fn, ...) end }
        assert(loadfile(ADDON_DIR .. "/PadClose.lua"))("Test", pns)
        local function Fire(event) events.scripts.OnEvent(events, event) end
        local function B(w) return bound[w] and bound[w].PAD2 end

        local w = Frame()
        pns.CloseWithPadB(w, "TestPadWin")
        w:Show()
        check(B(w) == "CLICK TestPadWinPadClose:LeftButton", "B: with a window open, B closes it")
        Fire("LOOT_OPENED")
        check(B(w) == nil, "B: while the loot window is open, B is the loot window's")
        w:Hide(); w:Show()
        check(B(w) == nil, "B: even for a window opened while looting")
        Fire("LOOT_CLOSED")
        check(B(w) ~= nil, "B: borrowed again once the loot window closes")
        Fire("PLAYER_REGEN_DISABLED")
        check(B(w) == nil, "B: handed back at once when a fight starts")
        fighting = true; Fire("LOOT_OPENED"); Fire("LOOT_CLOSED"); fighting = false
        check(B(w) == nil, "B: looting mid-fight doesn't take it back")
        Fire("PLAYER_REGEN_ENABLED")
        check(B(w) ~= nil, "B: borrowed again once the fight is over")

        local shut = 0
        w.padBack = function() if shut == 0 then shut = 1; return true end return false end
        named.TestPadWinPadClose.scripts.OnClick()
        check(shut == 1 and w:IsShown(), "B: shuts a page over the window first (padBack)")
        named.TestPadWinPadClose.scripts.OnClick()
        check(not w:IsShown() and B(w) == nil, "B: then closes the window and lets go")

        local pressed = 0
        local k = Frame()
        pns.CloseWithPadB(k, "TestPadKeys", { PADRSHOULDER = function() pressed = pressed + 1 end })
        k:Show()
        check(bound[k] and bound[k].PADRSHOULDER == "CLICK TestPadKeysPadPADRSHOULDER:LeftButton", "B: a window can borrow other buttons")
        named.TestPadKeysPadPADRSHOULDER.scripts.OnClick()
        check(pressed == 1, "B: and pressing one does its job")
        Fire("LOOT_OPENED")
        check(bound[k] == nil, "B: those are handed back while looting too")
        Fire("LOOT_CLOSED"); k:Hide()

        for _, key in ipairs({ "CreateFrame", "UIParent", "SetOverrideBinding", "ClearOverrideBindings", "InCombatLockdown" }) do
            _G[key] = saved[key]
        end
    end
end

-- A window closed by touch, with the controller put down, must not keep the
-- controller's buttons when it is picked up again.
do
    local saved = {}
    for _, key in ipairs({ "CreateFrame", "InCombatLockdown", "InputUtil", "GamepadMode", "C_Timer" }) do saved[key] = _G[key] end
    local frames, padOn, fighting, timers = {}, true, false, {}
    local function Frame()
        local f = { shown = false, scripts = {}, hooks = {}, events = {} }
        function f:IsShown() return self.shown end
        function f:IsVisible() return self.shown end
        function f:Show() self.shown = true; for _, fn in ipairs(self.hooks.OnShow or {}) do fn(self) end end
        function f:Hide() self.shown = false; for _, fn in ipairs(self.hooks.OnHide or {}) do fn(self) end end
        function f:SetScript(name, fn) self.scripts[name] = fn end
        function f:HookScript(name, fn) self.hooks[name] = self.hooks[name] or {}; table.insert(self.hooks[name], fn) end
        function f:RegisterEvent(event) self.events[event] = true end
        setmetatable(f, { __index = function() return function() end end })
        frames[#frames + 1] = f
        return f
    end
    CreateFrame = Frame
    InCombatLockdown = function() return fighting end
    InputUtil = { IsGamepadUIEnabled = function() return padOn end }
    C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
    -- As the game does it: both calls do nothing while the controller is put
    -- down, and the list of windows is kept.
    local list = {}
    local manager = { shownFrames = list }
    function manager:FrameShown(f) if not padOn then return end for _, x in ipairs(list) do if x == f then return false end end list[#list + 1] = f end
    function manager:FrameHidden(f) if not padOn then return end for i, x in ipairs(list) do if x == f then table.remove(list, i); return true end end return false end
    function manager:GetShownFrameCount() return #list end
    GamepadMode = { FrameControlsManager = manager }
    local function Run() local now = timers; timers = {}; for _, fn in ipairs(now) do fn() end end
    local function Fire(event, ...)
        for _, f in ipairs(frames) do
            local events = rawget(f, "events")
            if events and events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
        end
    end
    local function Switch(on) padOn = on; Fire("GAME_PAD_ACTIVE_CHANGED", on) end

    local fresh = { H = {} }
    assert(loadfile(ADDON_DIR .. "/DPad.lua"))("Test", fresh)
    local w = Frame()
    fresh.H.Pad.Window(w)
    w:Show(); Run()
    check(#list == 1, "touch: open on the controller, the window has it")
    w:Hide(); Run()
    check(#list == 0, "touch: closed on the controller, let go")
    w:Show(); Run(); Switch(false); w:Hide(); Run()
    check(#list == 1, "touch: closed by touch, the game still lists it")
    Switch(true)
    check(#list == 0, "touch: back on the controller, let go at once")
    Run(); check(#list == 0, "touch: and it stays let go")
    w:Show(); Run(); Switch(false); Switch(true); Run()
    check(#list == 1, "touch: still open when the controller comes back, it keeps it")
    w:Hide(); Run()
    check(#list == 0, "touch: and lets go when closed after")
    -- Where the cursor starts: once per opening, where the window says.
    do
        local savedNav, put = SmartNavigation, {}
        SmartNavigation = { RefreshButtonGroups = function() end, SetTargetButtonForFrame = function(_, _, button) put[#put + 1] = button end }
        local first = Frame(); first:Show()
        w.padFirst = function() return first end
        w:Show(); Run(); Run()
        check(#put == 1 and put[1] == first, "start: the cursor starts where the window says")
        Switch(false); Switch(true); Run(); Run()
        check(#put == 1, "start: back from touch, the cursor isn't moved again")
        w:Hide(); Run(); w:Show(); Run(); Run()
        check(#put == 2, "start: opened again, it starts there again")
        w:Hide(); Run(); w:Show(); Run(); fighting = true; Run()
        check(#put == 2, "start: never in a fight")
        fighting = false; w:Hide(); Run()
        w.padFirst = function() return nil end
        w:Show(); Run(); Run()
        check(#put == 2, "start: nothing named, the game picks")
        w:Hide(); Run()
        w.padFirst, SmartNavigation = nil, savedNav
    end
    w:Show(); Run(); Switch(false); w:Hide(); fighting = true; Switch(true); Run()
    check(#list == 1, "touch: never let go in the middle of a fight")
    fighting = false; Fire("PLAYER_REGEN_ENABLED"); Run()
    check(#list == 0, "touch: but as soon as the fight is over")
    for key in pairs({ CreateFrame = 1, InCombatLockdown = 1, InputUtil = 1, GamepadMode = 1, C_Timer = 1 }) do _G[key] = saved[key] end
end

-- The cursor left on a button that is gone (seen on the Legion Go, 29 Dec 2026).
do
    local saved = { SmartNavigation, InCombatLockdown }
    local shown, put, fight = {}, nil, false
    InCombatLockdown = function() return fight end
    SmartNavigation = { RefreshButtonGroups = function() end, SetTargetButtonForFrame = function(_, _, to) put = to end }
    local function F(parent, x, y, w, h, kind)
        local f = { kids = {} }
        shown[f] = true
        function f:GetParent() return parent end
        function f:IsVisible() local up = self while up do if not shown[up] then return false end up = up:GetParent() end return true end
        function f:GetScaledRect() return x, y, w, h end
        function f:GetRect() return x, y, w, h end
        function f:GetChildren() return (unpack or table.unpack)(self.kids) end
        function f:IsObjectType(what) return what == (kind or "Button") end
        function f:GetScript() end
        if parent then parent.kids[#parent.kids + 1] = f end
        return f
    end
    local root = F(nil, 0, 0, 800, 600, "Frame")
    local options, row = F(root, 700, 560, 80, 30), F(root, 10, 300, 300, 40)
    local page = F(root, 0, 0, 800, 540, "Frame")
    page.padCover = true
    local done = F(page, 600, 20, 90, 30)
    local function Land(from) put = nil; Pad.Collect(root); return Pad.Land(root, from) end
    Pad.Arrived(options, root); Pad.Arrived(done, root)
    check(not Land(done) and put == nil, "land: a button still there keeps the cursor")
    check(Land(row) and put == done, "land: under a page, the cursor comes up onto it")
    shown[page] = false
    check(Land(done) and put == options, "land: the page closed, back to the button that opened it")
    shown[options] = false
    root.padFirst = function() return row end
    check(Land(done) and put == row, "land: that one gone too, where the window starts")
    fight = true
    check(not Land(done) and put == nil, "land: never in a fight")
    fight, shown[options] = false, true
    check(not Land(F(nil, 0, 0, 10, 10)), "land: another window's button is left alone")
    SmartNavigation, InCombatLockdown = saved[1], saved[2]
end

if failed > 0 then error(failed .. " D-pad test(s) failed") end

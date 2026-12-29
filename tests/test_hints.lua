-- The controller hints (PadHints.lua), against the game's own three sets of
-- pictures (names from Blizzard's InputIconTexture.lua, forever branch).
local failed = 0
local function check(ok, what)
    print((ok and "pass  hints: " or "FAIL  hints: ") .. what)
    if not ok then failed = failed + 1 end
end

local SETS = {
    xbox = { PAD1 = "gamepad-xbox1-buttona-normal", PAD2 = "gamepad-xbox1-buttonb-normal", PAD4 = "gamepad-xbox1-buttony-normal", DIRPAD = "gamepad-xbox1-dpadall-normal" },
    ps = { PAD1 = "gamepad-ps-buttoncrox-normal", PAD2 = "gamepad-ps-buttoncircle-normal", PAD4 = "gamepad-ps-buttontriangle-normal" },
    switch = { PAD1 = "gamepad-switch-128x-face-b-normal", PAD2 = "gamepad-switch-128x-face-a-normal", PAD4 = "gamepad-switch-128x-face-x-normal" },
}
local style, pad, art = "xbox", true, true
InputUtil = { IsGamepadUIEnabled = function() return pad end }
InputIconTextureSetUtility = { GetNormalActiveInputIconButtonTexture = function(key)
    local found = SETS[style][key]
    if not found then error("no such key: " .. tostring(key)) end   -- as the game does
    return found
end }
C_Texture = { GetAtlasInfo = function(atlas) return art and { width = 76 } or nil end }
local fighting = false
InCombatLockdown = function() return fighting end

-- Frames, just enough of them.
local function Frame(kind, parent)
    local f = { kind = kind, parent = parent, shown = true, scripts = {}, points = 0 }
    local any = function() end
    return setmetatable(f, { __index = {
        GetParent = function(self) return self.parent end,
        IsObjectType = function(self, what) return self.kind == what end,
        IsEnabled = function(self) return self.disabled ~= true end,
        GetText = function(self) return self.text end,
        SetText = function(self, text) self.text = text; self.sets = (self.sets or 0) + 1 end,
        GetStringWidth = function(self) return #(self.text or "") * 5 end,
        SetWidth = function(self, w) self.width = w end,
        Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end,
        SetScript = function(self, what, fn) self.scripts[what] = fn end,
        GetBottom = function(self) return self.bottom or 300 end,
        SetPoint = function(self, point) self.point = point end, ClearAllPoints = any,
        CreateTexture = function() return Frame("Texture") end,
        CreateFontString = function() return Frame("FontString") end,
        SetHeight = any, EnableMouse = any, SetAllPoints = any, SetColorTexture = any, SetWordWrap = any,
    } })
end
local made = {}
CreateFrame = function(kind, _, parent) local f = Frame(kind, parent); made[#made + 1] = f; return f end

local ns = {}
assert(loadfile(ADDON_DIR .. "/PadHints.lua"))("Test", ns)
local Hints = ns.PadHints

-- Pictures and names.
check(Hints.Fill("{A} Buy  {B} Close", 20) == "|A:gamepad-xbox1-buttona-normal:20:20:0:0|a Buy  |A:gamepad-xbox1-buttonb-normal:20:20:0:0|a Close", "Xbox: the game's own A and B pictures")
check(Hints.Style() == "xbox" and Hints.Say("Press {Y}.") == "Press Y.", "Xbox: chat says Y")
style = "ps"
check(Hints.Fill("{A}", 20):find("buttoncrox", 1, true) and Hints.Say("Press {Y}, {LB} or {DPAD}.") == "Press Triangle, L1 or D-pad.", "PlayStation: Cross's picture, and chat says Triangle and L1")
style = "switch"
check(Hints.Fill("{A}", 20):find("face-b", 1, true) and Hints.Say("{A} {B} {Y} {RT}") == "B A X ZR", "Nintendo: the letters printed on that controller, in the same places")
style = "xbox"
check(Hints.Fill("{DPAD} {LB}", 20):find("dpadall", 1, true) and Hints.Fill("{LB}", 20) == "LB", "a button with no picture gets its name, without an error")
check(Hints.Fill("Set {this} and {FOO}") == "Set {this} and {FOO}", "other words in braces are left alone")
art = false
Hints = nil; ns = {}; assert(loadfile(ADDON_DIR .. "/PadHints.lua"))("Test", ns); Hints = ns.PadHints
check(Hints.Fill("{A} Buy") == "A Buy", "a picture this game doesn't have: the name instead of a gap")
art = true
ns = {}; assert(loadfile(ADDON_DIR .. "/PadHints.lua"))("Test", ns); Hints = ns.PadHints

-- The game's controller menus off: its pictures are the plain ones, whatever
-- the controller. The controller itself says which it is.
do
    local label
    C_GamePad = { GetActiveDeviceID = function() return 1 end, GetDeviceMappedState = function() return label and { labelStyle = label } or nil end }
    label = "Shapes"
    check(Hints.Style() == "ps" and Hints.Fill("{B} closes, {LB}", 20) == "Circle closes, L1", "menus off, PlayStation: Circle, not a picture of B")
    label = "Reverse"
    check(Hints.Fill("{B} closes", 20) == "A closes", "menus off, Nintendo: the letter on that button")
    label = "Letters"
    check(Hints.Fill("{B}", 20):find("buttonb", 1, true), "menus off, Xbox: the picture as before")
    label = nil
    check(Hints.Style() == "xbox", "no controller: Xbox names")
    C_GamePad.GetDeviceMappedState = function() error("no") end
    check(Hints.Style() == "xbox", "and a surprise from the game is no error")
    C_GamePad = nil
end

-- What the buttons do now.
local window, other = Frame("Frame"), Frame("Frame")
local inner = Frame("Frame", window)
local current
SmartNavigation = { GetCurrentButton = function() return current end }
local buy, row, box, close = Frame("Button", inner), Frame("Button", inner), Frame("EditBox", inner), Frame("Button", window)
buy.label = Frame("FontString"); buy.label.text = "|cffffffffBuy now|r"
close.label = Frame("FontString"); close.label.text = "x"
check(Hints.Line(window) == "{B} Close", "before the cursor is anywhere, only B")
current = buy
check(Hints.Line(window) == "{A} Buy now    {B} Close", "on a button, A says that button's words, without color codes")
current = row
check(Hints.Line(window, { go = buy }) == "{A} Choose    {Y} Buy now    {B} Close", "on a row, A chooses; Y says what the green button does")
current = buy
check(Hints.Line(window, { go = buy }) == "{A} Buy now    {B} Close", "on the green button itself it isn't said twice")
current = box
check(Hints.Line(window):find("{A} Type", 1, true) == 1, "on a text box, A types")
current = close
check(Hints.Words(close) == "Close" and Hints.Line(window) == "{B} Close", "the x is called Close, and Close isn't said twice")
close.label.text = "< Back"
check(Hints.Line(window, { close = "Back" }) == "{B} Back", "a < Back button is the same as B there")
close.label.text = "x"
check(Hints.Line(window, { close = "Back" }) == "{A} Close    {B} Back", "unless B does something else there")
row.padDoes = function() return "Take it" end
current = row
check(Hints.Line(window):find("{A} Take it", 1, true) == 1, "a button can say what it does itself")
row.padDoes = nil; row.text = "A very long name of an item that would fill the bar"
check(Hints.Line(window):find("{A} Choose", 1, true) == 1, "words too long for the bar are left out")
row.text = nil
buy.disabled = true; current = buy
check(Hints.Line(window) == "{B} Close", "a grayed-out button isn't offered")
current = row
check(Hints.Line(window, { go = buy }) == "{A} Choose    {B} Close", "nor is a grayed-out green button")
current = buy
buy.disabled = nil
check(Hints.Line(window, { front = "{LB}{RB} Tabs", back = "{LT}{RT} Bags", close = "Back" }) == "{LB}{RB} Tabs    {A} Buy now    {LT}{RT} Bags    {B} Back", "a window can add hints of its own")
check(Hints.Line(other) == nil, "nothing while the cursor is in another window")
fighting = true
check(Hints.Line(window) == nil, "nor in a fight, when the buttons have their usual jobs")
fighting = false; pad = false
check(Hints.Line(window) == nil, "nor without a controller")
pad = true

-- The bar.
ns.DPad = { GoTarget = function() return buy end }
current = row
local bar = Hints.Bar(window)
check(Hints.Bar(window) == bar and not bar.shown, "one bar for each window, hidden until there is something to say")
local watch = made[#made]
watch.scripts.OnUpdate(watch, 0.1)
check(not bar.shown, "it looks a few times a second, not every frame")
watch.scripts.OnUpdate(watch, 0.15)
check(bar.shown and bar.text.text:find("buttony%-normal:26:26:0:0|a Buy now") and bar.point == "TOP", "it shows under the window: " .. bar.text.text)
for _ = 1, 5 do watch.scripts.OnUpdate(watch, 0.25) end
check(bar.text.sets == 1, "and is only written again when it changes")
style = "ps"; watch.scripts.OnUpdate(watch, 0.25)
check(bar.text.text:find("triangle", 1, true), "another controller: its pictures, at once")
style = "xbox"
window.bottom = 5; watch.scripts.OnUpdate(watch, 0.25)
check(bar.point == "BOTTOM", "no room under the window: it goes over it")
ns.DPad.GoTarget = function() return Frame("Button", other) end
watch.scripts.OnUpdate(watch, 0.25)
check(not bar.text.text:find("Green button", 1, true) and not bar.text.text:find("buttony", 1, true), "another window's green button isn't offered here")
window.padHints = function() return { close = "Back to the list" } end
watch.scripts.OnUpdate(watch, 0.25)
check(bar.text.text:find("Back to the list", 1, true), "B says where it goes")
fighting = true; watch.scripts.OnUpdate(watch, 0.25)
check(not bar.shown, "it goes away in a fight")
fighting = false; current = nil; watch.scripts.OnUpdate(watch, 0.25)
check(not bar.shown, "with the cursor put away it doesn't promise a B that won't work")
window.padCloseName = "X"; watch.scripts.OnUpdate(watch, 0.25)
check(bar.shown and bar.text.text:find("Back to the list", 1, true), "a window that borrows B itself still says so")

if failed > 0 then error(failed .. " failed") end

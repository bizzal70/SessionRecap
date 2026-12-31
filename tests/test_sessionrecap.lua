-- The game's side: one character, and the game's own wording for loot.
ME = { money = 10000, xp = 100, xpMax = 1000, level = 5 }
GetMoney = function() return ME.money end
UnitXP = function() return ME.xp end
UnitXPMax = function() return ME.xpMax end
UnitLevel = function() return ME.level end
GetXPExhaustion = function() return ME.rested end
-- Items: every item has the same made-up icon and is "uncommon" (green).
C_Item = {
    GetItemInfoInstant = function(link) return 123, "Trade Goods", "Metal", "", "icon-123" end,
    GetItemInfo = function(link) return "Copper Ore", link, 2 end,
    GetItemQualityColor = function(quality) return 0.12, 1, 0 end,
}
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
LOOT_ITEM_PUSHED_SELF = "You receive item: %s."
LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d."
C_Spell = { GetSpellName = function(id)
    return ({ [1] = "Mining", [2] = "Herb Gathering", [3] = "Skinning", [4] = "Fireball" })[id]
end }
-- The fake clock the addon reads; tests move it forward.
local clock = 1800000000
time = function() return clock end
local function link(name) return "|cffffffff|Hitem:123::::::::5:::::|h[" .. name .. "]|h|r" end

local ns = LoadAddon(ADDON_DIR, "SessionRecap")
local function check(cond, what) if not cond then error("CHECK FAILED: " .. what, 2) end; io.write("pass  ", what, "\n") end

check(ns.Money(12345) == "1g 23s 45c" and ns.Duration(3725) == "1 h 2 min" and ns.Duration(45) == "45 s" and ns.Number(1234567) == "1,234,567", "money, time and numbers are written plainly")

Fire("PLAYER_LOGIN")
check(SessionRecapCharDB == nil, "before its settings load, nothing is tallied")
Fire("ADDON_LOADED", "SessionRecap"); Fire("PLAYER_LOGIN")
local s = ns.char.current
check(s and s.start == clock and s.earned == 0 and #ns.char.history == 0 and ns.db.greet, "logging in starts a session")

-- money
ME.money = 12500; Fire("PLAYER_MONEY")
ME.money = 12000; Fire("PLAYER_MONEY")
check(s.earned == 2500 and s.spent == 500, "money in and money out are tallied separately")

-- experience, including across a level
ME.xp = 400; Fire("PLAYER_XP_UPDATE")
check(s.xp == 300 and s.levels == 0, "experience gained is tallied")
ME.level, ME.xp, ME.xpMax = 6, 50, 1200; Fire("PLAYER_XP_UPDATE")
check(s.xp == 300 + 600 + 50 and s.levels == 1, "gaining a level counts the rest of the old level and the start of the new")
Fire("PLAYER_LEVEL_UP", 6)
check(s.levels == 1 and s.xp == 950, "and the level-up notice does not count it twice")

-- quests, deaths, gathering
Fire("QUEST_TURNED_IN", 100, 250, 0); Fire("QUEST_TURNED_IN", 101, 250, 0)
Fire("PLAYER_DEAD")
for _, id in ipairs({ 1, 1, 2, 3, 3, 3, 4 }) do Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", id) end
Fire("UNIT_SPELLCAST_SUCCEEDED", "target", "cast", 1)
check(s.quests == 2 and s.deaths == 1, "quests handed in and deaths are counted")
check(s.gathers.ore == 2 and s.gathers.herbs == 1 and s.gathers.skins == 3 and ns.GatherText(s) == "2 nodes mined, 1 plant picked, 3 creatures skinned", "gathering casts are counted by kind, and only the player's own")

-- loot, read from the game's chat lines
Fire("CHAT_MSG_LOOT", "You receive loot: " .. link("Copper Ore") .. "x3.")
Fire("CHAT_MSG_LOOT", "You receive loot: " .. link("Copper Ore") .. ".")
Fire("CHAT_MSG_LOOT", "You receive item: " .. link("Light Leather") .. "x2.")
Fire("CHAT_MSG_LOOT", "Someone receives loot: " .. link("Epic Sword") .. ".")
Fire("CHAT_MSG_LOOT", "You receive loot: " .. link("Rough Stone") .. ".")
check(s.loot["Copper Ore"] == 4 and s.loot["Light Leather"] == 2 and s.loot["Rough Stone"] == 1 and s.loot["Epic Sword"] == nil, "your own loot is tallied by item, with stack sizes, and other people's is ignored")
do
    local RefreshWindow, redraws = ns.RefreshWindow, 0
    ns.RefreshWindow = function(...) redraws = redraws + 1; return RefreshWindow(...) end
    Fire("UNIT_SPELLCAST_SUCCEEDED", "nameplate3", "cast", 1)
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 999)
    Fire("CHAT_MSG_LOOT", "Someone receives loot: " .. link("Epic Sword") .. ".")
    check(redraws == 0, "other people's casts and loot, and casts that count for nothing, don't redraw the window")
    Fire("CHAT_MSG_LOOT", "You receive loot: " .. link("Rough Stone") .. ".")
    check(redraws == 1, "your own loot does")
    s.loot["Rough Stone"] = s.loot["Rough Stone"] - 1
    ns.RefreshWindow = RefreshWindow
end
local top = ns.TopLoot(s, 2)
check(#top == 2 and top[1][1] == "Copper Ore" and top[1][2] == 4 and top[2][1] == "Light Leather", "the most-looted list is in order and cut to length")

-- rates and the one-line summary
clock = clock + 1800
ME.money = 12100; Fire("PLAYER_MONEY")
check(ns.Seconds(s) == 1800 and ns.XPPerHour(s) == 1900, "experience per hour comes from the time played")
check(ns.OneLine(s) == "30 min, up 21s, made 52s an hour, 950 experience, 1 level, 2 quests, 2 nodes mined, 1 plant picked, 3 creatures skinned", "the one-line summary: " .. ns.OneLine(s))
SlashCmdList.SESSIONRECAP("report")
check(PRINTED[#PRINTED]:find("Deaths: 1.", 1, true) ~= nil, "/session report sums the session up in chat")
check(ns.MoneyPerHour(s) == 4200, "money an hour comes from the net over the time played")
local reported = table.concat(PRINTED, " | ")
check(reported:find("Money: 26s in, 5s out, up 42s an hour.", 1, true), "and the report says it")

-- a value the game withholds
local SECRET = {}
issecretvalue = function(v) return v == SECRET end
local earnedBefore = s.earned
ME.money = SECRET; Fire("PLAYER_MONEY")
ME.money = 12100; Fire("PLAYER_MONEY")
check(s.earned == earnedBefore, "a value the game withholds for a moment is not counted as a change")

-- the window
-- "How to use": first, once, for a new player (HowTo.lua).
do
    local page
    local function Heads() local all = {} for _, s in ipairs(page.steps) do local t = s.head:GetText() if t and t ~= "" then all[#all + 1] = t end end return table.concat(all, " / ") end
    local function Close() page:Hide(); page.__scripts.OnHide(page) end      -- the game says so when a window closes
    check(ns.db.howToDue == true, "how to use: due for a new install")
    SlashCmdList.SESSIONRECAP("")
    page = ns.howToPage
    check(page and page:IsShown() and not SessionRecapWindow:IsShown() and not ns.db.howToDue, "how to use: first, before the window")
    check(Heads() == "Play as you always do / How is it going? / Taking a break? / Want to start over? / More than one character?", "how to use: its steps: " .. Heads())
    Close()
    check(SessionRecapWindow:IsShown(), "how to use: Got it goes on to the window")
    SessionRecapWindow.how.__scripts.OnClick(SessionRecapWindow.how)
    check(page:IsShown() and not SessionRecapWindow:IsShown(), "how to use: from its button")
    Close()
    SlashCmdList.SESSIONRECAP("")
    check(not SessionRecapWindow:IsShown() and not page:IsShown(), "how to use: closed, both")
end
SlashCmdList.SESSIONRECAP("")
check(SessionRecapWindow:IsShown(), "/session opens the window")
SessionRecapWindow.__scripts.OnUpdate(SessionRecapWindow, 1.5)
-- Money shows as coin pictures; reading them back as letters keeps the
-- checks readable: "26(silver coin)" in green reads "26s".
local function Plain(text)
    text = text:gsub("|TInterface\\MoneyFrame\\UI%-(%a)%a+Icon:0:0:2:0|t", function(c) return c:lower() end)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local texts, raw = {}, {}
for _, f in ipairs(Frames()) do
    if rawget(f, "__text") then texts[Plain(f.__text)] = f; raw[f.__text] = f end
end
check(texts["30 min"] and texts["26s"] and texts["5s"] and texts["+21s"] and texts["+42s"] and texts["950"] and texts["1,900"] and texts["2 nodes mined, 1 plant picked, 3 creatures skinned"], "it shows the session's figures")
check(raw["|cff50d050+21|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t|r"] and raw["|cffff7060" .. "5|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t|r"], "money shows with coin pictures, money in green and money out red")
check(ns.CoinText(1234567) == "123|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t 45|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 67|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t", "coins are written gold, silver, copper")
local ore = texts["Copper Ore"]
check(ore and texts["x4"] and texts["No earlier sessions on this character yet."], "and what was looted most")
check(ore.__color and math.abs(ore.__color[1] - 0.12) < 0.01 and ore.__color[2] == 1, "looted items are named in their quality color")
local icons = {}
for _, f in ipairs(Frames()) do
    if rawget(f, "__texture") == "icon-123" and f.__shown ~= false then icons[#icons + 1] = f end
end
check(#icons >= 1, "and shown with their icon")
check(texts["Level 6:  50 / 1,200  (4%)"], "the level bar says how far through the level you are")
local pace = nil
for text in pairs(texts) do if text:find("^About .+ to level 7 at this pace$") then pace = text end end
check(pace ~= nil, "and how long the rest will take at this pace: " .. tostring(pace))
ME.rested = 300
SessionRecapWindow.__scripts.OnUpdate(SessionRecapWindow, 1.5)
local restedShown = false
for _, f in ipairs(Frames()) do
    if rawget(f, "__text") and Plain(f.__text) == "Level 6:  50 / 1,200  (4%)  300 rested" then restedShown = true end
end
check(restedShown, "rested experience is shown too")
ME.rested = nil

-- a quick relog carries on; a long break starts afresh
clock = clock + 300
local printedBefore = #PRINTED
Fire("PLAYER_LOGIN")
check(ns.char.current == s and #ns.char.history == 0, "logging back in within a few minutes carries on the same session")
check(#PRINTED == printedBefore + 1 and PRINTED[#PRINTED]:find("Carrying on this session, 30 min so far.", 1, true) ~= nil,
    "and says so in one line at login; the minutes logged out aren't play time: " .. PRINTED[#PRINTED])
clock = clock + 3 * 3600
printedBefore = #PRINTED
Fire("PLAYER_LOGIN")
check(ns.char.current ~= s and #ns.char.history == 1 and ns.char.history[1] == s and ns.char.current.earned == 0, "after a long break a new session starts and the old one is kept")
check(#PRINTED == printedBefore + 1 and PRINTED[#PRINTED]:find("Last session: ", 1, true) ~= nil, "and one line about the last session is said at login")

-- starting a new one by hand; very short sessions are not kept
clock = clock + 30
SlashCmdList.SESSIONRECAP("new")
check(#ns.char.history == 1, "a session of a few seconds is not worth keeping")
clock = clock + 600; ME.money = 20000; Fire("PLAYER_MONEY")
local newButton = SessionRecapWindow.newButton
newButton.__scripts.OnClick(newButton)
check(#ns.char.history == 1, "the New session button asks first")
newButton.__scripts.OnClick(newButton)
check(#ns.char.history == 2 and ns.char.history[1].earned == 7900, "and on the second press files the session in progress")
SessionRecapWindow:Hide()
SlashCmdList.SESSIONRECAP("")
check(SessionRecapWindow:IsShown(), "and the window can be opened again afterwards")
SessionRecapWindow.__scripts.OnUpdate(SessionRecapWindow, 1.5)

-- the history is capped
for i = 1, 14 do clock = clock + 600; Fire("PLAYER_MONEY"); SlashCmdList.SESSIONRECAP("new") end
check(#ns.char.history == 10, "only the last ten sessions are kept")

SlashCmdList.SESSIONRECAP("greet")
clock = clock + 600; Fire("PLAYER_MONEY"); clock = clock + 3 * 3600
printedBefore = #PRINTED
Fire("PLAYER_LOGIN")
check(#PRINTED == printedBefore and not ns.db.greet, "/session greet turns the login line off")
SessionRecap_OnAddonCompartmentClick()
SlashCmdList.SESSIONRECAP("help")

-- the minimap button
check(SessionRecapMinimapButton.__shown, "the minimap button shows by default")
local wasShown = SessionRecapWindow:IsShown()
SessionRecapMinimapButton.__scripts.OnClick(SessionRecapMinimapButton)
check(SessionRecapWindow:IsShown() ~= wasShown, "clicking it opens or closes the window")
SlashCmdList.SESSIONRECAP("button")
check(not SessionRecapMinimapButton.__shown and not ns.db.minimapButton, "/session button hides it")
SlashCmdList.SESSIONRECAP("button")
check(SessionRecapMinimapButton.__shown, "and shows it again")

-- /session debug explains what the game has sent
Fire("CHAT_MSG_LOOT", "Someone else receives loot: [Linen Cloth].")
printedBefore = #PRINTED
SlashCmdList.SESSIONRECAP("debug")
local said = table.concat(PRINTED, " | ", printedBefore + 1)
check(said:find("Money changes seen: ", 1, true) and said:find("Loot lines seen: ", 1, true) and said:find("Someone else receives loot", 1, true), "/session debug reports money and loot events, and the last loot line not counted: " .. said)

-- the game misbehaving must not leave an error on screen
UnitXP = function() error("something this client does differently") end
check(pcall(Fire, "PLAYER_XP_UPDATE"), "a surprise from the game while tallying does not raise an error")

-- The controller's B button closes the addon's windows while they are shown.
do
    local bound = {}
    SetOverrideBinding = function(owner, _, key, command) bound[owner] = { key = key, command = command } end
    ClearOverrideBindings = function(owner) bound[owner] = nil end
    local w = CreateFrame("Frame", "PadCloseTestWindow", UIParent)
    w.HookScript = function(self, event, fn)
        local previous = self.__scripts[event]
        self.__scripts[event] = previous and function(...) previous(...); fn(...) end or fn
    end
    w:Hide()
    ns.CloseWithPadB(w, "PadCloseTestWindow")
    w:Show(); w.__scripts.OnShow(w)
    check(bound[w] and bound[w].key == "PAD2" and bound[w].command == "CLICK PadCloseTestWindowPadClose:LeftButton",
        "while a window is shown, the controller's B button is set to close it")
    w.padClose.__scripts.OnClick(w.padClose)
    check(not w:IsShown(), "pressing B closes it")
    w.__scripts.OnHide(w)
    check(bound[w] == nil, "and B gets its usual job back once it is closed")
end

-- When a fight starts, B is handed back at once, even with the window open.
do
    local bound = {}
    SetOverrideBinding = function(owner, _, key) bound[owner] = key end
    ClearOverrideBindings = function(owner) bound[owner] = nil end
    local w = CreateFrame("Frame", "PadFightTestWindow", UIParent)
    w.HookScript = function(self, event, fn)
        local previous = self.__scripts[event]
        self.__scripts[event] = previous and function(...) previous(...); fn(...) end or fn
    end
    w.GetName = function() return "PadFightTestWindow" end
    w:Hide()
    ns.CloseWithPadB(w, "PadFightTestWindow")
    w:Show(); w.__scripts.OnShow(w)
    check(bound[w] == "PAD2", "with the window open, B closes it")
    Fire("PLAYER_REGEN_DISABLED")
    check(bound[w] == nil, "when a fight starts, B is handed back at once")
    Fire("PLAYER_REGEN_ENABLED")
    check(bound[w] == "PAD2", "and borrowed again once the fight is over")
    w:Hide(); w.__scripts.OnHide(w)
end

-- 0.4.0: away time, a level-up the game shows in two steps, the settings
-- in the window, binding, debug.
UnitXP = function() return ME.xp end
UnitIsAFK = function() return ME.afk end
ME.money = 50000; Fire("PLAYER_MONEY")
ns.StartNewSession()
local fresh = ns.char.current
clock = clock + 600; ns.Touch()
ME.afk = true
for _ = 1, 40 do clock = clock + 30; ns.Touch() end
ME.afk = false
clock = clock + 600; ns.Touch()
check(fresh.away == 1200 and ns.Seconds(fresh) == 1200, "time marked away is not play time: " .. ns.Seconds(fresh))
ME.money = 62000; Fire("PLAYER_MONEY")
check(ns.MoneyPerHour(fresh) == 12000 * 3, "so money and experience an hour use only the time played")

ME.level, ME.xp, ME.xpMax = 10, 900, 1000; Fire("PLAYER_XP_UPDATE")
local xpBefore, levelsBefore = fresh.xp, fresh.levels
-- The new experience shows first; the level number catches up later.
ME.level, ME.xp, ME.xpMax = 10, 40, 1100; Fire("PLAYER_XP_UPDATE")
check(fresh.xp == xpBefore + 100 + 40 and fresh.levels == levelsBefore + 1, "a level-up is counted when the experience starts again")
ME.level, ME.xp = 11, 90; Fire("PLAYER_XP_UPDATE")
check(fresh.xp == xpBefore + 190 and fresh.levels == levelsBefore + 1, "and not again when the level number catches up")
ME.level, ME.xp = 12, 30; Fire("PLAYER_XP_UPDATE")
check(fresh.xp == xpBefore + 190 + 1010 + 30 and fresh.levels == levelsBefore + 2, "the next level counts as usual")

if not SessionRecapWindow:IsShown() then SlashCmdList.SESSIONRECAP("") end
SessionRecapWindow.__scripts.OnUpdate(SessionRecapWindow, 1.5)
local ticks = ns.WindowTicks()
check(#ticks == 2, "the window has the two settings along the bottom")
local greetBefore = ns.db.greet
for _, t in ipairs(ticks) do if t.key == "greet" then t.__scripts.OnClick(t) end end
check(ns.db.greet == not greetBefore, "ticking one changes it")
check(BINDING_NAME_SESSIONRECAP_WINDOW and type(SessionRecap_ToggleWindow) == "function", "a key binding opens the window")
printedBefore = #PRINTED
SlashCmdList.SESSIONRECAP("debug")
check(PRINTED[printedBefore + 1]:find("version", 1, true) and PRINTED[printedBefore + 1]:find("20 min away", 1, true),
    "/session debug starts with the version and the time away: " .. PRINTED[printedBefore + 1])

-- 0.5.0: today, on all your characters.
do
    UnitIsAFK = function() return false end
    UnitGUID = function() return ME.guid end
    UnitName = function() return ME.name end
    UnitClass = function() return "Mage", "MAGE" end
    ME.guid, ME.name, ME.level = "Player-1-A", "Alyssa", 20
    ns.db.days = nil
    ns.Touch()
    for _ = 1, 120 do clock = clock + 30; ns.Touch() end
    ME.money = (type(ME.money) == "number" and ME.money or 0); Fire("PLAYER_MONEY")
    ME.money = ME.money + 5000; Fire("PLAYER_MONEY")
    Fire("QUEST_TURNED_IN", 1, 1, 0)
    local list, total = ns.Today()
    check(#list == 1 and list[1].name == "Alyssa" and list[1].seconds == 3600 and list[1].earned == 5000 and list[1].quests == 1,
        "what this character does today is kept: " .. ns.DayLine(list[1]))
    -- Another character, later the same day (as if logged in on them).
    ME.guid, ME.name, ME.level = "Player-1-B", "Bob", 35
    clock = clock + 60; ns.Touch()
    for _ = 1, 240 do clock = clock + 30; ns.Touch() end
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 1)
    list, total = ns.Today()
    check(#list == 2 and list[1].name == "Bob" and total.seconds == 3600 + 7260 and total.gathered == 1,
        "every character's day adds up, most played first: " .. ns.DayLine(total))
    check(ns.DayLine(total):find("^3 h 1 min, up 50s, 1 quest, gathered 1 time$"), "in one line: " .. ns.DayLine(total))

    -- The window's tab.
    if not SessionRecapWindow:IsShown() then SlashCmdList.SESSIONRECAP("") end
    SessionRecapWindow.todayTab.__scripts.OnClick(SessionRecapWindow.todayTab)
    check(ns.db.historyView == "today", "the Today tab shows all characters")
    local found = false
    for _, f in ipairs(Frames()) do
        if rawget(f, "__text") and f.__text:find("All characters:", 1, true) and f.__text:find("3 h 1 min", 1, true) then found = true end
    end
    check(found, "with the total first")
    SessionRecapWindow.sessionsTab.__scripts.OnClick(SessionRecapWindow.sessionsTab)
    check(ns.db.historyView == "sessions", "and Earlier sessions goes back")
    local before = #PRINTED
    SlashCmdList.SESSIONRECAP("today")
    check(PRINTED[before + 1]:find("Today on all your characters: 3 h 1 min", 1, true) and PRINTED[before + 2]:find("Bob (35)", 1, true),
        "/session today says it in chat")
    -- Only a week is kept.
    ns.db.days["2000-01-01"] = {}
    clock = clock + 86400
    Fire("QUEST_TURNED_IN", 2, 1, 0)
    check(ns.db.days["2000-01-01"] == nil and #ns.Today() == 1, "a new day starts fresh, and days over a week old go")
end

-- 0.6.0: time spent flying.
do
    local ON_TAXI = false
    UnitOnTaxi = function() return ON_TAXI end
    ns.StartNewSession()
    local session = ns.char.current
    for _ = 1, 5 do ns.FlightTick(1) end
    check((session.flying or 0) == 0, "on foot, nothing is counted as flying")
    ON_TAXI = true
    for _ = 1, 90 do ns.FlightTick(1) end
    ON_TAXI = false
    ns.FlightTick(1)
    ON_TAXI = true
    for _ = 1, 30 do ns.FlightTick(1) end
    ON_TAXI = false
    ns.FlightTick(1)
    check(session.flying == 120 and session.flights == 2, "time on flight paths is counted, and each take off is a flight")
    local list, total = ns.Today()
    check(total.flying >= 120 and ns.DayLine(total):find("2 min flying", 1, true), "today's line includes it: " .. ns.DayLine(total))
    local before = #PRINTED
    SlashCmdList.SESSIONRECAP("report")
    check(table.concat(PRINTED, " | ", before + 1):find("Flying: 2 min over 2 flights.", 1, true), "/session report says it")
    if not SessionRecapWindow:IsShown() then SlashCmdList.SESSIONRECAP("") end
    SessionRecapWindow.__scripts.OnUpdate(SessionRecapWindow, 1.5)
    local found = false
    for _, f in ipairs(Frames()) do
        if rawget(f, "__text") and f.__text:find("2 min", 1, true) and f.__text:find("2 flights", 1, true) then found = true end
    end
    check(found, "and the window shows it")
end


-- A German client: the gathering casts have German names. They are found
-- through the spell IDs and counted beside the English names.
do
    local englishGetSpellName = C_Spell.GetSpellName
    C_Spell.GetSpellName = function() error("broken") end
    check(pcall(ns.AddLocalGathers), "a spell lookup that fails is skipped without an error")
    local cached = false
    local GERMAN = { [2575] = "Bergbau", [2366] = "Kräutersammeln", [8613] = "Kürschnerei",
                     [21] = "Bergbau", [22] = "Kräutersammeln", [23] = "Kürschnerei", [24] = "Feuerball" }
    C_Spell.GetSpellName = function(id)
        -- Like the real client, names can be missing until they are cached.
        if not cached and (id == 2575 or id == 2366 or id == 8613) then return nil end
        return GERMAN[id] or englishGetSpellName(id)
    end
    ns.StartNewSession()
    local session = ns.char.current
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 21)
    check((session.gathers.ore or 0) == 0, "a German name the client has not given yet is not counted")
    cached = true
    for _, id in ipairs({ 21, 21, 22, 23, 23, 24 }) do Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", id) end
    check(session.gathers.ore == 2 and session.gathers.herbs == 1 and session.gathers.skins == 2,
        "on a German client, Bergbau, Kräutersammeln and Kürschnerei are counted")
    for _, id in ipairs({ 1, 2, 3 }) do Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", id) end
    check(session.gathers.ore == 3 and session.gathers.herbs == 2 and session.gathers.skins == 3,
        "and the English names still count")
    C_Spell.GetSpellName = englishGetSpellName
end

-- 0.9.0: gathering counts say what they count, the tabs look like tabs,
-- today says when characters don't fit, and the clock alone redraws little.
do
    check(ns.GatherText({ gathers = { ore = 1, herbs = 8, skins = 1 } }) == "1 node mined, 8 plants picked, 1 creature skinned",
        "gathering reads as nodes, plants and creatures, one or many")
    check(ns.DayLine({ seconds = 600, gathered = 12 }) == "10 min, gathered 12 times", "and today's line says how many times")

    if not SessionRecapWindow:IsShown() then SlashCmdList.SESSIONRECAP("") end
    local sessionsTab, todayTab = SessionRecapWindow.sessionsTab, SessionRecapWindow.todayTab
    sessionsTab.__scripts.OnClick(sessionsTab)
    check(sessionsTab.selected and not todayTab.selected, "the open tab is marked as selected")
    todayTab.__scripts.OnClick(todayTab)
    check(todayTab.selected and not sessionsTab.selected, "and the mark moves with a press")
    check(sessionsTab.label.__color == nil or sessionsTab.label.__color[1] < 0.7, "the other tab is dimmed")

    -- Seven characters today: four fit, the other three are counted.
    local key = ns.DayKey()
    ns.db.days[key] = {}
    for index = 1, 7 do
        ns.db.days[key]["Player-1-" .. index] = { name = "Alt" .. index, level = 10, seconds = 1000 - index }
    end
    todayTab.__scripts.OnClick(todayTab)
    local more, alt5 = nil, false
    for _, f in ipairs(Frames()) do
        local text = rawget(f, "__text")
        if text and text:find("+3 more", 1, true) then more = text end
        if text and text:find("Alt5", 1, true) then alt5 = true end
    end
    check(more and more:find("/session today", 1, true) and not alt5, "past the fourth character, a line says how many more and where to see them")

    -- Each second: only the figures that move with time.
    local full, clock = ns.fullRedraws or 0, ns.clockRedraws or 0
    for _ = 1, 3 do SessionRecapWindow.__scripts.OnUpdate(SessionRecapWindow, 1) end
    check(ns.fullRedraws == full and ns.clockRedraws == clock + 3, "the clock redraws only the time figures, not the whole window")
    Fire("QUEST_TURNED_IN", 3, 1, 0)
    check(ns.fullRedraws == full + 1, "something counted redraws the rest")
    SessionRecapWindow:Hide()
    Fire("QUEST_TURNED_IN", 4, 1, 0)
    check(ns.fullRedraws == full + 1, "and a hidden window isn't redrawn at all")
    sessionsTab.__scripts.OnClick(sessionsTab)
end

-- The controller's cursor starts on the open tab, never on New session.
do
    local w = SessionRecapWindow
    check(w.padFirst() == w.sessionsTab, "cursor: starts on Earlier sessions")
    w.todayTab.__scripts.OnClick(w.todayTab)
    check(w.padFirst() == w.todayTab, "cursor: or on Today when that is open")
    w.sessionsTab.__scripts.OnClick(w.sessionsTab)
end

-- 0.12.0: what you made: coins found and what the loot is worth.
do
    UnitOnTaxi = function() return false end
    -- id = { name, quality, stack, vendor, bind }
    local ITEMS = {
        [1] = { "Ore", 1, 20, 5, 0 }, [2] = { "Linen", 1, 20, 13, 0 }, [3] = { "Sword", 2, 1, 300, 2 },
        [4] = { "Scraps", 0, 20, 7, 0 }, [5] = { "Dust", 1, 20, 4, 0 }, [6] = { "Arrow", 1, 200, 1, 0 },
        [7] = { "Relic", 1, 20, 50, 1 }, [8] = { "Token", 1, 20, 0, 0 }, [9] = { "Cheap", 1, 20, 50, 0 },
    }
    local loaded = { true, true, true, true, true, true, true, true, true }
    C_Item.GetItemInfo = function(l)
        local id = tonumber(l:match("item:(%d+)"))
        local i = loaded[id] and ITEMS[id]
        if i then return i[1], l, i[2], 1, 1, "", "", i[3], "", 1, i[4], 7, 0, i[5], 0, nil, true, "" end
    end
    local function L(id) return "|cffffffff|Hitem:" .. id .. "::::::::5:::::|h[" .. ITEMS[id][1] .. "]|h|r" end
    local function Loot(id, count, how)
        Fire("CHAT_MSG_LOOT", ("You receive %s: "):format(how or "loot") .. L(id) .. (count and ("x" .. count) or "") .. ".")
    end
    local function Pay(change) ME.money = ME.money + change; Fire("PLAYER_MONEY") end
    ME.money = 100000; Fire("PLAYER_MONEY")
    ns.StartNewSession()
    local s = ns.char.current

    -- On its own: vendor prices.
    Loot(1, 10); Loot(3); Pay(200)
    local found, worth, made = ns.Made(s)
    check(found == 200 and worth == 350 and made == nil and not s.auction, "made: coins and loot at vendor prices, without any other addon")
    clock = clock + 1800; ns.Touch()
    check(select(3, ns.Made(s)) == 1100, "made: both, an hour")

    -- With auction prices.
    local PRICES = { [1] = 100, [2] = 250000, [3] = 5000, [4] = 90, [7] = 900, [8] = 900, [9] = 20 }
    AuctionMate_PriceOf = function(id) return PRICES[id] end
    ns.PriceLoot(s, true)
    check(ns.LootWorth(s, "Ore") == 1000 and s.auction, "made: a material counts at its auction price")
    check(ns.LootWorth(s, "Sword") == 300, "made: gear at a vendor's")
    Loot(2, 2); Loot(4); Loot(7); Loot(8); Loot(9)
    check(ns.LootWorth(s, "Linen") == 26, "made: an unbelievable listing is left out")
    check(ns.LootWorth(s, "Scraps") == 7 and ns.LootWorth(s, "Relic") == 50 and ns.LootWorth(s, "Token") == 0 and ns.LootWorth(s, "Cheap") == 50,
        "made: gray and bound items at a vendor's, never under a vendor's price")
    JunkMate_AuctionPrice = function(id) return id == 2 and 20 or nil end
    ns.PriceLoot(s, true)
    check(ns.LootWorth(s, "Linen") == 40, "made: the next addon's price is asked when the first can't be believed")
    AuctionMate_PriceOf = function() error("broken") end
    check(pcall(ns.PriceLoot, s, true), "made: another addon's error is not ours")
    AuctionMate_PriceOf = function(id) return PRICES[id] end

    -- Nothing twice: selling, mail, buying.
    for show, closed in pairs({ MERCHANT_SHOW = "MERCHANT_CLOSED", MAIL_SHOW = "MAIL_CLOSED", TRADE_SHOW = "TRADE_CLOSED",
        AUCTION_HOUSE_SHOW = "AUCTION_HOUSE_CLOSED", BANKFRAME_OPENED = "BANKFRAME_CLOSED" }) do
        local before, earned = s.found, s.earned
        Fire(show); Pay(500); Loot(6, 200, "item"); Fire(closed); Pay(70)
        check(s.found == before and s.earned == earned + 570 and s.loot.Arrow == nil, "made: nothing found, nothing looted at " .. show)
        clock = clock + 3; Pay(5)
        check(s.found == before + 5, "made: and found money counts again after it")
    end

    -- Disenchanting what was looted.
    worth = select(2, ns.Made(s))
    Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "c", 13262); clock = clock + 4
    Loot(5, 3); Fire("LOOT_CLOSED")
    check(s.loot.Dust == 3 and select(2, ns.Made(s)) == worth, "made: what disenchanting gives is listed, but adds nothing")
    clock = clock + 5; Loot(5)
    check(ns.LootWorth(s, "Dust") == 4, "made: dust that is looted does count")

    -- An item the game hasn't loaded yet.
    loaded[6] = false; Loot(6, 10)
    check(s.each.Arrow == nil and ns.LootWorth(s, "Arrow") == 0, "made: no price while the game hasn't loaded the item")
    loaded[6] = true; ns.PriceLoot(s)
    check(ns.LootWorth(s, "Arrow") == 10, "made: and priced as soon as it has")

    -- In the window, in chat, in the history.
    local function Texts()
        local all = {}
        for _, f in ipairs(Frames()) do
            local t = rawget(f, "__text")
            if t then all[#all + 1] = (t:gsub("|T.-|t", "$"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
        end
        return " / " .. table.concat(all, " / ") .. " / "
    end
    if SessionRecapWindow:IsShown() then SessionRecapWindow:Hide() end
    SlashCmdList.SESSIONRECAP("")
    local shown = Texts()
    for _, text in ipairs({ "WHAT YOU MADE", "Coins found", "Loot, worth about", "Both, an hour", "Net an hour", "WORTH", "10$",
        "Materials at auction prices, the rest at a vendor's." }) do
        check(shown:find(" / " .. text .. " / ", 1, true), "made: the window says " .. text)
    end
    local before = #PRINTED
    SlashCmdList.SESSIONRECAP("report")
    local said = table.concat(PRINTED, " | ", before + 1)
    check(said:find("You made: 2s 25c in coins and loot worth about ", 1, true), "made: /session report says it: " .. said)
    ns.StartNewSession()
    check(ns.char.history[1] == s and ns.OneLine(s):find(", made %d+s %d+c an hour"), "made: kept with the session: " .. ns.OneLine(s))

    -- A session, and a history, from before 0.12.0.
    ns.char.current = { start = clock - 900, last = clock, earned = 50, spent = 0, xp = 0, levels = 0, quests = 0, deaths = 0, loot = { Ore = 3 }, gathers = {} }
    check(ns.Made(ns.char.current) == nil and ns.OneLine(ns.char.current) == "15 min, up 50c", "made: an older session says nothing about it")
    Loot(1); Pay(10)
    check(ns.char.current.loot.Ore == 4, "made: and still counts as it did")
    ns.RefreshWindow()
    check(Texts():find("Counted from your next session on.", 1, true), "made: and the window says when it starts")
    AuctionMate_PriceOf, JunkMate_AuctionPrice = nil, nil
end

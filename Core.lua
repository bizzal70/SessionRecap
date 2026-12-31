local addonName, ns = ...

-- Keeps a tally of one play session on a character (time, money in and
-- out, experience, quests, deaths, what was looted and gathered) and can
-- show it at any point, with the last few sessions for comparison.
--
-- A session belongs to one character. Logging back in, or reloading the
-- interface, within SESSION_GAP of the last activity carries on the same
-- session; after a longer break a new one starts.

local SESSION_GAP = 15 * 60
local HISTORY_SIZE = 10
-- Sessions shorter than this are not worth keeping in the history.
local MIN_KEPT_SECONDS = 120
local HEARTBEAT_SECONDS = 30

-- Gathering casts, by the name the game gives them, and what to call the
-- result. Confirmed names on this client: "Mining", "Skinning", and
-- "Herb Gathering" for picking herbs.
local GATHERS = {
    ["Mining"] = "ore",
    ["Herb Gathering"] = "herbs",
    ["Herbalism"] = "herbs",
    ["Skinning"] = "skins",
}
ns.GATHER_ORDER = { "ore", "herbs", "skins" }

-- The same casts by spell ID, so a client in another language is counted
-- too: the name the client gives each ID is added beside the English ones
-- (never in their place). The IDs are the original game's and unverified
-- here; an ID the client doesn't know just adds nothing.
local GATHER_IDS = {
    [2575] = "ore",   -- Mining
    [2366] = "herbs", -- Herb Gathering
    [8613] = "skins", -- Skinning
}
local gatherIDsDone = {}

-- Adds the client's own names for GATHER_IDS. Spell names can be missing
-- until the game has them cached, so an ID that gives nothing is tried
-- again next time.
local function AddLocalGathers()
    if not (C_Spell and C_Spell.GetSpellName) then return end
    for id, what in pairs(GATHER_IDS) do
        if not gatherIDsDone[id] then
            local ok, name = pcall(C_Spell.GetSpellName, id)
            if ok and type(name) == "string" and name ~= ""
                and not (issecretvalue and issecretvalue(name)) then
                gatherIDsDone[id] = true
                if GATHERS[name] == nil then GATHERS[name] = what end
            end
        end
    end
end
ns.AddLocalGathers = AddLocalGathers

ns.ISSUES = "github.com/bizzal70/SessionRecap/issues"

local settingsDefaults = {
    -- Whether to say one line about the previous session at login.
    greet = true,
    minimapButton = true,
    minimapAngle = 4.4,
}

-- What the game has sent this login, for /session debug. Kept in memory
-- only: it explains a zero in the window without guessing.
local seen = { money = 0, moneyHidden = 0, loot = 0, lootHidden = 0, lootMatched = 0 }

function ns.Print(msg)
    print("|cffd9a066SessionRecap|r: " .. tostring(msg))
end

-- A value the client may withhold cannot be compared or added up.
local function Usable(value)
    return value ~= nil and not (issecretvalue and issecretvalue(value))
end
ns.Usable = Usable

-- 12345 copper -> "1g 23s 45c"
function ns.Money(copper)
    copper = math.floor(math.abs(copper) + 0.5)
    local gold = math.floor(copper / 10000)
    local silver = math.floor(copper / 100) % 100
    local rest = copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = gold .. "g" end
    if silver > 0 then parts[#parts + 1] = silver .. "s" end
    if rest > 0 or #parts == 0 then parts[#parts + 1] = rest .. "c" end
    return table.concat(parts, " ")
end

-- An estimate, without the small change: no copper from a gold up.
function ns.Round(copper)
    return copper >= 10000 and math.floor(copper / 100 + 0.5) * 100 or copper
end

-- 12345 copper -> "1 (gold coin) 23 (silver coin) 45 (copper coin)", as the
-- game itself shows money.
local COIN = "|TInterface\\MoneyFrame\\UI-%sIcon:0:0:2:0|t"
function ns.CoinText(copper)
    copper = math.floor(math.abs(copper) + 0.5)
    local gold = math.floor(copper / 10000)
    local silver = math.floor(copper / 100) % 100
    local rest = copper % 100
    local parts = {}
    if gold > 0 then parts[#parts + 1] = ns.Number(gold) .. COIN:format("Gold") end
    if silver > 0 then parts[#parts + 1] = silver .. COIN:format("Silver") end
    if rest > 0 or #parts == 0 then parts[#parts + 1] = rest .. COIN:format("Copper") end
    return table.concat(parts, " ")
end

-- 3725 seconds -> "1 h 2 min"
function ns.Duration(seconds)
    seconds = math.max(0, math.floor(seconds))
    local hours = math.floor(seconds / 3600)
    local minutes = math.floor(seconds / 60) % 60
    if hours > 0 then
        return ("%d h %d min"):format(hours, minutes)
    elseif minutes > 0 then
        return ("%d min"):format(minutes)
    end
    return ("%d s"):format(seconds)
end

-- 1234567 -> "1,234,567"
function ns.Number(value)
    local text = tostring(math.floor(value + 0.5))
    local formatted, count = text, 0
    repeat
        formatted, count = formatted:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
    until count == 0
    return formatted
end

---------------------------------------------------------------------------
-- The session
---------------------------------------------------------------------------

local function NewSession()
    local now = time()
    return { start = now, last = now, earned = 0, spent = 0, xp = 0, levels = 0,
        quests = 0, deaths = 0, loot = {}, lootLinks = {}, gathers = {}, flying = 0, flights = 0,
        -- What was made (below): coins found, a price for one of each item
        -- looted, and how many of them are left out of the sum.
        found = 0, each = {}, leftOut = {} }
end

---------------------------------------------------------------------------
-- What you made: coins found, and what the loot is worth
---------------------------------------------------------------------------

-- Loot counts when it is looted, so selling it later doesn't count again:
-- money that comes in at a vendor, the mail, the auction house, a trade or
-- the bank isn't "found", and items that come in there aren't loot (the
-- game says "You receive item" for bought ones too).
local TILLS = {
    MERCHANT_SHOW = "MERCHANT_CLOSED", MAIL_SHOW = "MAIL_CLOSED", TRADE_SHOW = "TRADE_CLOSED",
    AUCTION_HOUSE_SHOW = "AUCTION_HOUSE_CLOSED", BANKFRAME_OPENED = "BANKFRAME_CLOSED",
}
local TILL_GRACE = 2          -- seconds after closing it: the last of it may still come in
local openTills, tillClosed = {}, nil

local function AtTill()
    return next(openTills) ~= nil or (tillClosed ~= nil and time() - tillClosed <= TILL_GRACE)
end

-- What comes out of a disenchanted item was counted as that item.
local DISENCHANT = 13262
local DISENCHANT_LOOT = 30    -- seconds its loot window may stay open
local disenchantUntil

-- An auction price over this many times a vendor's is one seller's joke,
-- not a price (Linen Cloth at 25 gold, seen 30 December 2026).
local BELIEVABLE = 30
local FRESH_DAYS = 30

local function Price(value)
    return Usable(value) and type(value) == "number" and value > 0 and value or nil
end

local function AuctionPrice(id, link)
    local prices = {}
    for _, ask in ipairs({ "AuctionMate_PriceOf", "JunkMate_AuctionPrice" }) do
        if type(_G[ask]) == "function" then
            local ok, each = pcall(_G[ask], id, link)
            prices[#prices + 1] = ok and Price(each) or nil
        end
    end
    local api = type(Auctionator) == "table" and Auctionator.API and Auctionator.API.v1
    if api and api.GetAuctionPriceByItemID then
        local ok, each = pcall(api.GetAuctionPriceByItemID, "SessionRecap", id)
        local okAge, days
        if api.GetAuctionAgeByItemID then okAge, days = pcall(api.GetAuctionAgeByItemID, "SessionRecap", id) end
        if not (okAge and type(days) == "number" and days > FRESH_DAYS) then
            prices[#prices + 1] = ok and Price(each) or nil
        end
    end
    return prices
end

-- Copper for one, and whether that is an auction price. 0 when it can't be
-- sold; nil while the game hasn't loaded the item. Materials and the like
-- count at the auction price; gear, recipes, gray items and what is bound
-- to you at a vendor's, where one odd listing can't bend the figure.
function ns.ItemWorth(link)
    local id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
    if not id then return 0 end
    if not (C_Item and C_Item.GetItemInfo) then return end
    local ok, name, quality, stack, vendor, bind = pcall(function()
        local n, _, q, _, _, _, _, s, _, _, v, _, _, b = C_Item.GetItemInfo(link)
        return n, q, s, v, b
    end)
    if not ok or not Usable(name) then return end
    vendor = Price(vendor)
    if not vendor then return 0 end       -- nothing to check an auction price against
    local sells = Usable(quality) and quality ~= 0 and Usable(bind) and bind ~= 1 and bind ~= 4
        and Usable(stack) and type(stack) == "number" and stack > 1
    if sells then
        for _, each in ipairs(AuctionPrice(id, link)) do
            if each <= vendor * BELIEVABLE then
                if each > vendor then return each, true end
                break
            end
        end
    end
    return vendor
end

-- Prices the loot that has none yet; all of it again with `again` (the
-- window opening). A price the game can't give right now stays as it was.
function ns.PriceLoot(session, again)
    if not session.each then return end
    for name in pairs(session.loot) do
        if again or session.each[name] == nil then
            local each, auction = ns.ItemWorth(session.lootLinks and session.lootLinks[name])
            if each then
                session.each[name] = each
                if auction then session.auction = true end
            end
        end
    end
end

-- What this session's loot of that name is worth: 0 when nothing.
function ns.LootWorth(session, name)
    if not session.each then return 0 end
    local count = (session.loot[name] or 0) - (session.leftOut and session.leftOut[name] or 0)
    return math.max(0, count) * (session.each[name] or 0)
end

-- Coins found, the loot's worth, and both an hour (nil before 5 minutes, or
-- while it's nothing). Nil for a session from before this was counted.
function ns.Made(session)
    if not session.found then return end
    local worth = 0
    for name in pairs(session.loot or {}) do worth = worth + ns.LootWorth(session, name) end
    local seconds, both = ns.Seconds(session), session.found + worth
    return session.found, worth, seconds >= 300 and both > 0 and both / seconds * 3600 or nil
end

-- Time on flight paths: checked once a second (the game says whether the
-- player is on a taxi), counted per session and for today. Each take off
-- is one flight.
local wasFlying = false
function ns.FlightTick(seconds)
    local ok, flying = pcall(UnitOnTaxi, "player")
    flying = ok and Usable(flying) and flying and true or false
    local session = ns.char and ns.char.current
    if flying and session then
        if not wasFlying then
            session.flights = (session.flights or 0) + 1
            ns.AddToday("flights", 1)
        end
        session.flying = (session.flying or 0) + (seconds or 1)
        ns.AddToday("flying", seconds or 1)
    end
    wasFlying = flying
end

-- Time played: from the start to the last activity, less the time spent
-- away (marked away by the game, or logged out between two logins of the
-- same session).
function ns.Seconds(session)
    return math.max(0, (session.last or session.start) - session.start - (session.away or 0))
end

-- Files the session that has ended in the history, if it was long enough
-- to mean anything, and begins a new one. Returns the one that ended.
function ns.StartNewSession()
    local char = ns.char
    local ended = char.current
    if ended and ns.Seconds(ended) >= MIN_KEPT_SECONDS then
        table.insert(char.history, 1, ended)
        for index = #char.history, HISTORY_SIZE + 1, -1 do
            char.history[index] = nil
        end
    else
        ended = nil
    end
    char.current = NewSession()
    return ended
end

-- What the game last reported, so each change can be measured.
local lastMoney, lastXP, lastXPMax, lastLevel

local function ReadBaselines()
    local money, xp, xpMax, level = GetMoney(), UnitXP("player"), UnitXPMax("player"), UnitLevel("player")
    lastMoney = Usable(money) and money or nil
    lastXP = Usable(xp) and xp or nil
    lastXPMax = Usable(xpMax) and xpMax or nil
    lastLevel = Usable(level) and level or nil
end

-- Whether the game has the player marked away (/afk, or by itself after
-- a few idle minutes).
local function IsAway()
    if not UnitIsAFK then return false end
    local ok, away = pcall(UnitIsAFK, "player")
    return ok and Usable(away) and away and true or false
end

---------------------------------------------------------------------------
-- Today, on all your characters
---------------------------------------------------------------------------

-- Account-wide, so every character can see the others:
-- SessionRecapDB.days["2026-11-28"][characterKey] = { name, class, level,
-- seconds, earned, spent, xp, levels, quests, deaths, gathered }.
local KEEP_DAYS = 7

function ns.DayKey(when) return date("%Y-%m-%d", when or time()) end

local function TodayEntry()
    local guid = UnitGUID and UnitGUID("player")
    if not Usable(guid) then return nil end
    ns.db.days = type(ns.db.days) == "table" and ns.db.days or {}
    local key = ns.DayKey()
    local day = ns.db.days[key]
    if not day then
        day = {}
        ns.db.days[key] = day
        -- Only the last week is kept.
        local cutoff = ns.DayKey(time() - KEEP_DAYS * 86400)
        for old in pairs(ns.db.days) do
            if old < cutoff then ns.db.days[old] = nil end
        end
    end
    local entry = day[guid]
    if not entry then
        entry = { seconds = 0, earned = 0, spent = 0, xp = 0, levels = 0, quests = 0, deaths = 0, gathered = 0, flying = 0, flights = 0 }
        day[guid] = entry
    end
    local name, level = UnitName and UnitName("player"), UnitLevel and UnitLevel("player")
    if Usable(name) then entry.name = name end
    if Usable(level) then entry.level = level end
    local _, class = UnitClass and UnitClass("player")
    if Usable(class) then entry.class = class end
    return entry
end

-- Adds to the playing character's figures for today.
function ns.AddToday(field, amount)
    if not ns.db or not amount or amount == 0 then return end
    local entry = TodayEntry()
    if entry then entry[field] = (entry[field] or 0) + amount end
end

-- Today's figures: every character's entry, most played first, and the
-- totals over them (as one entry).
function ns.Today(dayKey)
    local day = ns.db.days and ns.db.days[dayKey or ns.DayKey()] or {}
    local list = {}
    local total = { name = "All characters", seconds = 0, earned = 0, spent = 0, xp = 0, levels = 0, quests = 0, deaths = 0, gathered = 0, flying = 0, flights = 0 }
    for key, entry in pairs(day) do
        list[#list + 1] = entry
        for field in pairs(total) do
            if field ~= "name" then total[field] = total[field] + (entry[field] or 0) end
        end
    end
    table.sort(list, function(a, b) return (a.seconds or 0) > (b.seconds or 0) end)
    return list, total
end

-- One line for a day's figures: "2 h 10 min, up 1g 20s, 4,500 experience, 1 level, 6 quests, gathered 12 times".
function ns.DayLine(entry)
    local parts = { ns.Duration(entry.seconds or 0) }
    local net = (entry.earned or 0) - (entry.spent or 0)
    if (entry.earned or 0) > 0 or (entry.spent or 0) > 0 then
        parts[#parts + 1] = (net >= 0 and "up " or "down ") .. ns.Money(net)
    end
    if (entry.xp or 0) > 0 then parts[#parts + 1] = ns.Number(entry.xp) .. " experience" end
    if (entry.levels or 0) > 0 then parts[#parts + 1] = entry.levels .. (entry.levels == 1 and " level" or " levels") end
    if (entry.quests or 0) > 0 then parts[#parts + 1] = entry.quests .. (entry.quests == 1 and " quest" or " quests") end
    if (entry.gathered or 0) > 0 then
        parts[#parts + 1] = "gathered " .. entry.gathered .. (entry.gathered == 1 and " time" or " times")
    end
    if (entry.flying or 0) >= 60 then parts[#parts + 1] = ns.Duration(entry.flying) .. " flying" end
    return table.concat(parts, ", ")
end

function ns.PrintToday()
    local list, total = ns.Today()
    if #list == 0 then
        ns.Print("Nothing played today yet.")
        return
    end
    ns.Print("Today on all your characters: " .. ns.DayLine(total) .. ".")
    for _, entry in ipairs(list) do
        ns.Print(("  %s%s: %s."):format(entry.name or "?", entry.level and (" (" .. entry.level .. ")") or "", ns.DayLine(entry)))
    end
end

-- Moves the session's end up to now. Time since the last beat while the
-- game has the player marked away is kept apart, so it isn't play time.
local lastBeat
local function Touch()
    local now, session = time(), ns.char.current
    local from = math.max(lastBeat or now, session.start)
    if now > from then
        if IsAway() then
            session.away = (session.away or 0) + (now - from)
        else
            -- Beats come every 30 seconds while playing; a longer gap (the
            -- computer asleep, the game frozen) isn't play time for today.
            ns.AddToday("seconds", math.min(now - from, 120))
        end
    end
    lastBeat = now
    session.last = now
end
ns.Touch = Touch

local handlers = {}

function handlers.PLAYER_MONEY()
    seen.money = seen.money + 1
    local money = GetMoney()
    if not Usable(money) then seen.moneyHidden = seen.moneyHidden + 1; return end
    if lastMoney then
        local change = money - lastMoney
        local session = ns.char.current
        if change > 0 then
            session.earned = session.earned + change
            if session.found and not AtTill() then session.found = session.found + change end
            ns.AddToday("earned", change)
        else
            session.spent = session.spent - change
            ns.AddToday("spent", -change)
        end
    end
    lastMoney = money
end

function handlers.PLAYER_XP_UPDATE()
    local xp, xpMax, level = UnitXP("player"), UnitXPMax("player"), UnitLevel("player")
    if not Usable(xp) or not Usable(xpMax) or not Usable(level) then return end
    local session = ns.char.current
    if lastXP and lastXPMax and lastLevel then
        local gained
        -- A level gained shows as a higher level, or as experience starting
        -- again from near zero. The game can show the new experience a
        -- moment before the new level; whichever shows first counts the
        -- level, and only once.
        local levelUp = level > lastLevel or xp < lastXP
        if levelUp then
            -- The rest of the old level, plus what is already in the new one.
            gained = (lastXPMax - lastXP) + xp
            session.levels = session.levels + math.max(1, level - lastLevel)
            ns.AddToday("levels", math.max(1, level - lastLevel))
        else
            gained = xp - lastXP
        end
        if gained > 0 then
            session.xp = session.xp + gained
            ns.AddToday("xp", gained)
        end
        -- When the experience showed it first, the level is still catching up.
        level = math.max(level, lastLevel + (levelUp and 1 or 0))
    end
    lastXP, lastXPMax, lastLevel = xp, xpMax, level
end

function handlers.QUEST_TURNED_IN()
    ns.char.current.quests = ns.char.current.quests + 1
    ns.AddToday("quests", 1)
end

function handlers.PLAYER_DEAD()
    ns.char.current.deaths = ns.char.current.deaths + 1
    ns.AddToday("deaths", 1)
end

-- A handler returns false when there was nothing to count (someone else's
-- cast or loot): the window isn't redrawn for it.
function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellID)
    if unit ~= "player" or not Usable(spellID) then return false end
    if spellID == DISENCHANT then disenchantUntil = time() + DISENCHANT_LOOT return false end
    AddLocalGathers()
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
    local what = Usable(name) and GATHERS[name]
    if what then
        local gathers = ns.char.current.gathers
        gathers[what] = (gathers[what] or 0) + 1
        ns.AddToday("gathered", 1)
        return true
    end
    return false
end

-- The chat lines for the player's own loot, turned into patterns. The
-- game's wording is in its own text table, so this follows its language.
local lootPatterns

local function BuildLootPatterns()
    lootPatterns = {}
    for _, key in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF" }) do
        local text = _G[key]
        if type(text) == "string" then
            local pattern = text:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
            -- The game's "%s" and "%d" placeholders become captures.
            pattern = pattern:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
            lootPatterns[#lootPatterns + 1] = "^" .. pattern .. "$"
        end
    end
end

function handlers.CHAT_MSG_LOOT(message)
    seen.loot = seen.loot + 1
    if not Usable(message) then seen.lootHidden = seen.lootHidden + 1; return false end
    if not lootPatterns then BuildLootPatterns() end
    for _, pattern in ipairs(lootPatterns) do
        local item, count = message:match(pattern)
        if item then
            -- Bought, or out of the mail: not loot.
            if AtTill() then return false end
            seen.lootMatched = seen.lootMatched + 1
            -- The item arrives as a link; its name is the part in brackets.
            local name = item:match("%[(.-)%]") or item
            local session = ns.char.current
            session.loot[name] = (session.loot[name] or 0) + (tonumber(count) or 1)
            -- The link gives the window the item's icon and quality.
            if item:find("|H", 1, true) then
                session.lootLinks = session.lootLinks or {}
                session.lootLinks[name] = item
            end
            if session.each then
                if disenchantUntil and time() <= disenchantUntil then
                    session.leftOut[name] = (session.leftOut[name] or 0) + (tonumber(count) or 1)
                end
                ns.PriceLoot(session)
            end
            return true
        end
    end
    -- Not the player's own loot, or worded in a way the patterns miss.
    seen.lastUnmatched = message
    return false
end

for show, closed in pairs(TILLS) do
    handlers[show] = function() openTills[closed] = true return false end
    handlers[closed] = function()
        -- The game can say it closed without its having been open.
        if openTills[closed] then openTills[closed], tillClosed = nil, time() end
        return false
    end
end

function handlers.LOOT_CLOSED()
    if disenchantUntil then disenchantUntil = math.min(disenchantUntil, time() + TILL_GRACE) end
    return false
end

-- Says what the game has sent this login, to explain an empty count.
local function PrintDebug()
    if not lootPatterns then BuildLootPatterns() end
    local version = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(addonName, "Version") or "?"
    local session = ns.char.current
    ns.Print(("version %s; this session %s played, %s away; %d earlier sessions; login line %s, minimap button %s."):format(
        tostring(version), ns.Duration(ns.Seconds(session)), ns.Duration(session.away or 0), #ns.char.history,
        ns.db.greet and "on" or "off", ns.db.minimapButton and "on" or "off"))
    ns.Print(("Money changes seen: %d (%d hidden by the game). Money now: %s."):format(
        seen.money, seen.moneyHidden, Usable(GetMoney()) and ns.Money(GetMoney()) or "hidden"))
    ns.Print(("Loot lines seen: %d (%d hidden, %d counted). Loot patterns: %d."):format(
        seen.loot, seen.lootHidden, seen.lootMatched, #lootPatterns))
    if seen.lastUnmatched then
        ns.Print("Last loot line not counted: " .. seen.lastUnmatched)
    end
end

---------------------------------------------------------------------------
-- Reading a session back
---------------------------------------------------------------------------

-- The items looted most, as { name, count } pairs, most first.
function ns.TopLoot(session, limit)
    local list = {}
    for name, count in pairs(session.loot or {}) do
        list[#list + 1] = { name, count }
    end
    table.sort(list, function(a, b)
        if a[2] ~= b[2] then return a[2] > b[2] end
        return a[1] < b[1]
    end)
    for index = #list, (limit or #list) + 1, -1 do
        list[index] = nil
    end
    return list
end

-- What each kind of gathering cast is called, one and many. A cast is one
-- node (or one creature), not the items it gave: "12 ore" read as twelve
-- pieces of ore when it was twelve veins. The items are in Most looted.
local GATHER_WORDS = {
    ore = { "node mined", "nodes mined" },
    herbs = { "plant picked", "plants picked" },
    skins = { "creature skinned", "creatures skinned" },
}

-- "12 nodes mined, 8 plants picked", or nil if nothing was gathered.
function ns.GatherText(session)
    local parts = {}
    for _, what in ipairs(ns.GATHER_ORDER) do
        local count = session.gathers and session.gathers[what]
        if count and count > 0 then
            local words = GATHER_WORDS[what]
            parts[#parts + 1] = count .. " " .. (words and words[count == 1 and 1 or 2] or what)
        end
    end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

-- Experience per hour over the session, or nil when too little time has
-- passed for the figure to mean anything.
function ns.XPPerHour(session)
    local seconds = ns.Seconds(session)
    if seconds < 60 or session.xp <= 0 then return end
    return session.xp / seconds * 3600
end

-- Money gained (or lost, below zero) per hour over the session, or nil
-- before 5 minutes or while it's even.
function ns.MoneyPerHour(session)
    local seconds, net = ns.Seconds(session), session.earned - session.spent
    if seconds < 300 or net == 0 then return end
    return net / seconds * 3600
end

-- Seconds until the next level at this session's pace, or nil while there
-- is no pace yet.
function ns.TimeToLevel(session, xp, xpMax)
    local rate = ns.XPPerHour(session)
    if not rate or not xpMax or xpMax <= 0 or xp >= xpMax then return end
    return (xpMax - xp) / rate * 3600
end

-- One line summing a session up.
function ns.OneLine(session)
    local parts = { ns.Duration(ns.Seconds(session)) }
    local net = session.earned - session.spent
    if session.earned > 0 or session.spent > 0 then
        parts[#parts + 1] = (net >= 0 and "up " or "down ") .. ns.Money(net)
    end
    local _, _, made = ns.Made(session)
    if made then parts[#parts + 1] = "made " .. ns.Money(ns.Round(made)) .. " an hour" end
    if session.xp > 0 then
        parts[#parts + 1] = ns.Number(session.xp) .. " experience"
    end
    if session.levels > 0 then
        parts[#parts + 1] = session.levels .. (session.levels == 1 and " level" or " levels")
    end
    if session.quests > 0 then
        parts[#parts + 1] = session.quests .. (session.quests == 1 and " quest" or " quests")
    end
    local gathered = ns.GatherText(session)
    if gathered then parts[#parts + 1] = gathered end
    return table.concat(parts, ", ")
end

local function PrintReport()
    local session = ns.char.current
    ns.Print("This session: " .. ns.OneLine(session) .. ".")
    if session.earned > 0 or session.spent > 0 then
        local perHour = ns.MoneyPerHour(session)
        ns.Print(("Money: %s in, %s out%s."):format(ns.Money(session.earned), ns.Money(session.spent),
            perHour and ((", %s %s an hour"):format(perHour >= 0 and "up" or "down", ns.Money(perHour))) or ""))
    end
    local found, worth, made = ns.Made(session)
    if found and found + worth > 0 then
        ns.Print(("You made: %s in coins and loot worth about %s%s."):format(ns.Money(found), ns.Money(ns.Round(worth)),
            made and (", " .. ns.Money(ns.Round(made)) .. " an hour") or ""))
    end
    local rate = ns.XPPerHour(session)
    if rate then
        ns.Print(("Experience: %s an hour."):format(ns.Number(rate)))
    end
    local top = ns.TopLoot(session, 5)
    if #top > 0 then
        local items = {}
        for _, entry in ipairs(top) do
            items[#items + 1] = entry[1] .. " x" .. entry[2]
        end
        ns.Print("Most looted: " .. table.concat(items, ", ") .. ".")
    end
    if (session.flying or 0) >= 60 then
        ns.Print(("Flying: %s over %d %s."):format(ns.Duration(session.flying), session.flights or 1,
            (session.flights or 1) == 1 and "flight" or "flights"))
    end
    if session.deaths > 0 then
        ns.Print(("Deaths: %d."):format(session.deaths))
    end
    if (session.away or 0) >= 60 then
        ns.Print(("Away (not counted as play time): %s."):format(ns.Duration(session.away)))
    end
end

SLASH_SESSIONRECAP1 = "/session"
SLASH_SESSIONRECAP2 = "/recap"
SlashCmdList.SESSIONRECAP = function(msg)
    local command = (msg or ""):lower():match("^%s*(%S*)")
    if command == "" then
        ns.ToggleWindow()
    elseif command == "how" or command == "howto" then
        ns.ShowHowTo(SessionRecapWindow and SessionRecapWindow:IsShown() and SessionRecapWindow or nil)
    elseif command == "today" then
        ns.PrintToday()
    elseif command == "report" then
        Touch()
        PrintReport()
    elseif command == "new" then
        ns.StartNewSession()
        ReadBaselines()
        lastBeat = time()
        ns.Print("Started a new session.")
        ns.RefreshWindow()
    elseif command == "button" then
        ns.db.minimapButton = not ns.db.minimapButton
        ns.UpdateMinimapButton()
        ns.Print("Minimap button " .. (ns.db.minimapButton and "shown." or "hidden."))
    elseif command == "debug" then
        PrintDebug()
    elseif command == "greet" then
        ns.db.greet = not ns.db.greet
        ns.Print("The line about your last session at login is " .. (ns.db.greet and "on." or "off."))
    else
        ns.Print("/session - open the session window")
        ns.Print("/session report - sum up this session in chat")
        ns.Print("/session today - today on all your characters, in chat (also a tab in the window)")
        ns.Print("/session new - start a new session now")
        ns.Print("/session greet - a line about your session when you log in, on or off")
        ns.Print("/session button - show or hide the minimap button")
        ns.Print("/session debug - version and what the game has reported this login, for a bug report at " .. ns.ISSUES)
    end
end

-- Key binding (Options > Keybindings > AddOns).
BINDING_HEADER_SESSIONRECAP = "SessionRecap"
BINDING_NAME_SESSIONRECAP_WINDOW = "Open the session window"
function SessionRecap_ToggleWindow()
    ns.ToggleWindow()
end

-- Entry in the minimap's addon list.
function SessionRecap_OnAddonCompartmentClick()
    ns.ToggleWindow()
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= addonName then return end
        if SessionRecapDB == nil then SessionRecapDB = { howToDue = true } end    -- "How to use", once (HowTo.lua)
        for key, value in pairs(settingsDefaults) do
            if SessionRecapDB[key] == nil then
                SessionRecapDB[key] = value
            end
        end
        ns.db = SessionRecapDB
        SessionRecapCharDB = SessionRecapCharDB or {}
        SessionRecapCharDB.history = SessionRecapCharDB.history or {}
        ns.char = SessionRecapCharDB
        self:UnregisterEvent("ADDON_LOADED")
        return
    end
    if not ns.char then return end

    if event == "PLAYER_LOGIN" then
        local current = ns.char.current
        local line
        if not current or time() - (current.last or current.start) > SESSION_GAP then
            local ended = ns.StartNewSession()
            if ended then
                line = "Last session: " .. ns.OneLine(ended) .. ". Starting a new one."
            else
                line = "Counting this session."
            end
        else
            -- Back within a few minutes: the same session carries on. The
            -- minutes logged out weren't play time.
            local now = time()
            if now > (current.last or current.start) then
                current.away = (current.away or 0) + (now - (current.last or current.start))
            end
            lastBeat = now
            Touch()
            line = "Carrying on this session, " .. ns.Duration(ns.Seconds(current)) .. " so far."
        end
        if ns.db.greet then
            ns.Print(line .. " Type /session to see it.")
        end
        ns.UpdateMinimapButton()
        ReadBaselines()
        -- Registering an event this client does not have throws.
        for name in pairs(handlers) do
            -- Only the player's own casts: not everyone's around you.
            if name == "UNIT_SPELLCAST_SUCCEEDED" and self.RegisterUnitEvent then
                pcall(self.RegisterUnitEvent, self, name, "player")
            else
                pcall(self.RegisterEvent, self, name)
            end
        end
        -- Keeps the session's end time fresh even when nothing happens.
        C_Timer.NewTicker(HEARTBEAT_SECONDS, function()
            Touch()
            ns.Try("PriceLoot", ns.PriceLoot, ns.char.current)
        end)
        C_Timer.NewTicker(1, function() ns.Try("FlightTick", ns.FlightTick, 1) end)
        return
    end

    -- Keeping count must never stop the game: a failure is noted in
    -- /session errors instead. Redrawn only when something was counted.
    local ok, counted = ns.Try(event, handlers[event], ...)
    if ok and counted ~= false then
        Touch()
        ns.RefreshWindow()
    end
end)

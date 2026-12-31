local addonName, ns = ...

-- A button on the game's Settings page that closes the Settings window and
-- then does `after`. It presses the Settings window's own Close button as a
-- secure click, so the close is the player's own, as if they had pressed it.
-- Closing it from addon code (HideUIPanel) can leave the controller stuck.
local function CloseSettingsThen(button, after)
    button:RegisterForClicks("AnyUp", "AnyDown")
    local function Arm()
        if InCombatLockdown and InCombatLockdown() then return end
        local close = SettingsPanel and SettingsPanel.CloseButton
        button:SetAttribute("type", close and "click" or nil)
        button:SetAttribute("clickbutton", close)
    end
    Arm()
    button:HookScript("OnShow", Arm)
    local last = -1
    button:SetScript("PostClick", function(...)
        local now = GetTime and GetTime() or 0
        if now - last < 0.3 then return end
        last = now
        after(...)
    end)
end

-- The session window: this session's figures on the left, what was looted
-- most on the right, progress through the level across the middle, and the
-- last few sessions underneath. Drawn from plain colours and the game's own
-- textures, so it ships no image files. The window grows with its history.

local ACCENT_R, ACCENT_G, ACCENT_B = 0.85, 0.63, 0.40
local WIDTH = 650
local HEADER_HEIGHT = 38
local PADDING = 14
local LINE = 20
local LOOT_ROWS, HISTORY_ROWS = 8, 5
local FOOTER = 30           -- the settings along the bottom
local ARM_TIME = 4          -- seconds New session waits for its second press

-- The figures shown for the current session, top to bottom.
local STATS = {
    { key = "time", label = "Time played" },
    { key = "earned", label = "Money in" },
    { key = "spent", label = "Money out" },
    { key = "net", label = "Net" },
    { key = "moneyRate", label = "Net an hour" },
    { key = "xp", label = "Experience" },
    { key = "rate", label = "Experience an hour" },
    { key = "levels", label = "Levels gained" },
    { key = "quests", label = "Quests handed in" },
    { key = "gathered", label = "Gathered" },
    { key = "flying", label = "Flying" },
    { key = "deaths", label = "Deaths" },
}

local GREY = "|cff808080"
local window
local statValues, lootLabels, historyLabels, madeValues = {}, {}, {}, {}
local xpBar, restedBar, levelText, paceText
local historyTop
local sessionsTab, todayTab
local newButton, newLabel, newArmedAt
local ticks = {}

local function Fill(frame, r, g, b, a)
    local texture = frame:CreateTexture(nil, "BACKGROUND")
    texture:SetAllPoints()
    texture:SetColorTexture(r, g, b, a)
    return texture
end

local function Outline(frame, alpha)
    local function Edge(point1, point2, isVertical)
        local edge = frame:CreateTexture(nil, "BORDER")
        edge:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, alpha)
        edge:SetPoint(point1)
        edge:SetPoint(point2)
        if isVertical then edge:SetWidth(1) else edge:SetHeight(1) end
    end
    Edge("TOPLEFT", "TOPRIGHT", false)
    Edge("BOTTOMLEFT", "BOTTOMRIGHT", false)
    Edge("TOPLEFT", "BOTTOMLEFT", true)
    Edge("TOPRIGHT", "BOTTOMRIGHT", true)
end

local function Label(parent, font, justify)
    local label = parent:CreateFontString(nil, "OVERLAY", font)
    label:SetJustifyH(justify or "LEFT")
    label:SetWordWrap(false)
    return label
end

local function Heading(text, x, y)
    local label = Label(window, "GameFontDisableSmall")
    label:SetPoint("TOPLEFT", x, y)
    label:SetText(text)
    label:SetTextColor(ACCENT_R, ACCENT_G, ACCENT_B, 0.9)
    return label
end

-- What each figure reads for a session.
local function StatText(key, session)
    if key == "time" then
        local text = ns.Duration(ns.Seconds(session))
        if (session.away or 0) >= 60 then
            text = text .. GREY .. "  (" .. ns.Duration(session.away) .. " away)|r"
        end
        return text
    elseif key == "moneyRate" then
        local perHour = ns.MoneyPerHour(session)
        if not perHour then return GREY .. "-|r" end
        if perHour > 0 then return "|cff50d050+" .. ns.CoinText(perHour) .. "|r" end
        return "|cffff5050-" .. ns.CoinText(perHour) .. "|r"
    elseif key == "earned" then
        if session.earned == 0 then return GREY .. "0|r" end
        return "|cff50d050" .. ns.CoinText(session.earned) .. "|r"
    elseif key == "spent" then
        if session.spent == 0 then return GREY .. "0|r" end
        return "|cffff7060" .. ns.CoinText(session.spent) .. "|r"
    elseif key == "net" then
        local net = session.earned - session.spent
        if net > 0 then return "|cff50d050+" .. ns.CoinText(net) .. "|r" end
        if net < 0 then return "|cffff5050-" .. ns.CoinText(net) .. "|r" end
        return GREY .. "0|r"
    elseif key == "xp" then
        if session.xp == 0 then return GREY .. "0|r" end
        return ns.Number(session.xp)
    elseif key == "rate" then
        local rate = ns.XPPerHour(session)
        return rate and ns.Number(rate) or (GREY .. "-|r")
    elseif key == "flying" then
        if (session.flying or 0) < 1 then return GREY .. "-|r" end
        local flights = session.flights or 1
        return ("%s  |cff808080(%d %s)|r"):format(ns.Duration(session.flying), flights, flights == 1 and "flight" or "flights")
    elseif key == "gathered" then
        return ns.GatherText(session) or (GREY .. "-|r")
    end
    -- Anything still at zero is dimmed, so the figures that moved stand out.
    local value = session[key] or 0
    if value == 0 then return GREY .. "0|r" end
    return tostring(value)
end

-- An item's icon and quality colour, from the link kept when it was looted.
-- Any of this can be missing (an item the game has not loaded yet, or a
-- session from before links were kept), so each step may give up.
local function ItemLook(link)
    if not link then return end
    local ok, icon, r, g, b = pcall(function()
        local _, _, _, _, itemIcon = C_Item.GetItemInfoInstant(link)
        local quality = select(3, C_Item.GetItemInfo(link))
        local qr, qg, qb
        if quality then qr, qg, qb = C_Item.GetItemQualityColor(quality) end
        return itemIcon, qr, qg, qb
    end)
    if ok then return icon, r, g, b end
end

-- Under the loot: coins found, what the loot is worth, and both an hour.
local function RefreshMade(session)
    local found, worth, made = ns.Made(session)
    local function Coins(copper) return copper and copper > 0 and ns.CoinText(ns.Round(copper)) or (GREY .. "0|r") end
    if not found then
        for _, key in ipairs({ "found", "worth", "made" }) do madeValues[key]:SetText(GREY .. "-|r") end
        madeValues.note:SetText("Counted from your next session on.")
        return
    end
    madeValues.found:SetText(Coins(found))
    madeValues.worth:SetText(Coins(worth))
    madeValues.made:SetText(made and ("|cff50d050" .. ns.CoinText(ns.Round(made)) .. "|r") or (GREY .. "-|r"))
    if not made and ns.Seconds(session) < 300 then
        madeValues.note:SetText("An hour's figure shows after 5 minutes.")
    else
        madeValues.note:SetText(session.auction and "Materials at auction prices, the rest at a vendor's."
            or "Loot at what a vendor pays.")
    end
end

-- Progress through the level, and how long the rest will take at this pace.
local function RefreshLevel(session)
    local ok, xp, xpMax, level, rested = pcall(function()
        return UnitXP("player"), UnitXPMax("player"), UnitLevel("player"), GetXPExhaustion and GetXPExhaustion()
    end)
    if not ok or not ns.Usable(xp) or not ns.Usable(xpMax) or not ns.Usable(level) then
        levelText:SetText("Level progress is not available right now.")
        paceText:SetText("")
        return
    end
    if xpMax <= 0 then
        xpBar:SetMinMaxValues(0, 1); xpBar:SetValue(1)
        restedBar:SetMinMaxValues(0, 1); restedBar:SetValue(0)
        levelText:SetText(("Level %d, the highest there is."):format(level))
        paceText:SetText("")
        return
    end
    xpBar:SetMinMaxValues(0, xpMax); xpBar:SetValue(xp)
    rested = ns.Usable(rested) and rested or 0
    restedBar:SetMinMaxValues(0, xpMax); restedBar:SetValue(math.min(xpMax, xp + rested))
    local text = ("Level %d:  %s / %s  (%d%%)"):format(level, ns.Number(xp), ns.Number(xpMax), math.floor(xp / xpMax * 100))
    if rested > 0 then
        text = text .. "  |cff60a0ff" .. ns.Number(rested) .. " rested|r"
    end
    levelText:SetText(text)
    local seconds = ns.TimeToLevel(session, xp, xpMax)
    if seconds then
        paceText:SetText(("About %s to level %d at this pace"):format(ns.Duration(seconds), level + 1))
    else
        paceText:SetText(GREY .. "Pace shows once you have earned some experience|r")
    end
end

-- The figures that change with the clock alone, redrawn each second while
-- the window is open. Everything else only changes when something is
-- counted, and is redrawn then (ns.RefreshWindow).
local CLOCK_STATS = { "time", "moneyRate", "rate", "flying" }

-- The history lines under the two tabs. Returns how many lines are used.
local function RefreshHistory()
    local shown = 0
    local today = ns.db.historyView == "today"
    sessionsTab.SetSelected(not today)
    todayTab.SetSelected(today)
    if today then
        -- Today on every character: the total, then each, most played first.
        -- Characters past the last row are counted on one more line, so
        -- nobody drops off the list without a word.
        local list, total = ns.Today()
        local lines = {}
        if #list > 0 then
            lines[1] = "|cffffe6bfAll characters:|r  " .. ns.DayLine(total)
            for _, entry in ipairs(list) do
                if #lines >= HISTORY_ROWS then break end
                lines[#lines + 1] = ("%s%s:  %s"):format(entry.name or "?", entry.level and (" (" .. entry.level .. ")") or "", ns.DayLine(entry))
            end
            local hidden = #list - (#lines - 1)
            if hidden > 0 then
                lines[#lines + 1] = ("%s+%d more: type /session today to see everyone.|r"):format(GREY, hidden)
            end
        end
        for index = 1, #historyLabels do
            if lines[index] then shown = index end
            historyLabels[index]:SetText(lines[index] or (index == 1 and (GREY .. "Nothing played today yet.|r") or ""))
        end
    else
        for index = 1, #historyLabels do
            local past = index <= HISTORY_ROWS and ns.char.history[index]
            if past then shown = index end
            historyLabels[index]:SetText(past and (date("%d %b", past.start) .. ":  " .. ns.OneLine(past))
                or (index == 1 and (GREY .. "No earlier sessions on this character yet.|r") or ""))
        end
    end
    return shown
end

local function RefreshClock()
    local session = ns.char.current
    for _, key in ipairs(CLOCK_STATS) do
        statValues[key]:SetText(StatText(key, session))
    end
    RefreshMade(session)
    RefreshLevel(session)
    -- Today's lines carry today's play time.
    if ns.db.historyView == "today" then RefreshHistory() end
    ns.clockRedraws = (ns.clockRedraws or 0) + 1   -- for the tests
end

local function Refresh()
    ns.fullRedraws = (ns.fullRedraws or 0) + 1   -- for the tests
    local session = ns.char.current
    for _, stat in ipairs(STATS) do
        statValues[stat.key]:SetText(StatText(stat.key, session))
    end

    ns.PriceLoot(session)
    RefreshMade(session)
    local top = ns.TopLoot(session, LOOT_ROWS)
    for index = 1, LOOT_ROWS do
        local entry, row = top[index], lootLabels[index]
        if entry then
            local icon, r, g, b = ItemLook(session.lootLinks and session.lootLinks[entry[1]])
            row.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row.icon:Show()
            row.name:SetText(entry[1])
            row.name:SetTextColor(r or 1, g or 1, b or 1)
            row.count:SetText("x" .. entry[2])
            local worth = ns.LootWorth(session, entry[1])
            row.worth:SetText(worth > 0 and ns.CoinText(ns.Round(worth)) or "")
        else
            row.icon:Hide()
            row.name:SetText(index == 1 and (GREY .. "Nothing yet|r") or "")
            row.count:SetText("")
            row.worth:SetText("")
        end
    end

    RefreshLevel(session)

    local shown = RefreshHistory()
    -- The window ends just below the last line of history and the settings.
    local height = -historyTop + 2 + math.max(shown, 1) * LINE + 16 + PADDING + FOOTER
    window:SetHeight(height)
    -- Never bigger than the screen (a handheld's small one, say).
    local screenWidth, screenHeight = UIParent:GetWidth(), UIParent:GetHeight()
    if screenWidth and screenHeight and screenWidth > 0 and screenHeight > 0 then
        -- Set only when it changes: each change lays the window out again.
        local scale = math.min(1, screenWidth * 0.95 / WIDTH, screenHeight * 0.92 / height)
        if scale ~= window.shownScale then
            window.shownScale = scale
            window:SetScale(scale)
        end
    end
    for _, tick in ipairs(ticks) do tick.Refresh() end
end

-- New session: the first press asks, the second starts it.
local function ResetNewButton()
    newArmedAt = nil
    if newLabel then
        newLabel:SetText("New session")
        newLabel:SetTextColor(1, 1, 1)
        newButton:SetWidth(104)
    end
end

function ns.PressNewSession()
    if newArmedAt and time() - newArmedAt <= ARM_TIME then
        ResetNewButton()
        SlashCmdList.SESSIONRECAP("new")
        return true
    end
    newArmedAt = time()
    newLabel:SetText("Press again to start a new one")
    newLabel:SetTextColor(1, 0.82, 0.3)
    newButton:SetWidth(200)
    local armed = newArmedAt
    if C_Timer and C_Timer.After then
        C_Timer.After(ARM_TIME + 0.1, function() if newArmedAt == armed then ResetNewButton() end end)
    end
    return false
end

-- A setting with a tick box along the bottom of the window.
local function Tick(x, text, key, after)
    local row = CreateFrame("Button", nil, window)
    row:SetSize(240, 22)
    row:SetPoint("BOTTOMLEFT", x, 8)
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(1, 1, 1, 0.07)
    local box = CreateFrame("Frame", nil, row)
    box:SetSize(14, 14)
    box:SetPoint("LEFT", 2, 0)
    Fill(box, 0, 0, 0, 0.5)
    Outline(box, 0.7)
    local mark = box:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("TOPLEFT", 3, -3)
    mark:SetPoint("BOTTOMRIGHT", -3, 3)
    mark:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)
    local label = Label(row, "GameFontHighlightSmall")
    label:SetPoint("LEFT", box, "RIGHT", 8, 0)
    label:SetText(text)
    row.key = key
    function row.Refresh() mark:SetShown(ns.db[key] and true or false) end
    row:SetScript("OnClick", function()
        ns.db[key] = not ns.db[key]
        if after then after() end
        row.Refresh()
    end)
    ticks[#ticks + 1] = row
    return row
end

function ns.WindowTicks() return ticks end

local function CreateWindow()
    window = CreateFrame("Frame", addonName .. "Window", UIParent)
    window:SetWidth(WIDTH)
    local position = ns.char.windowPosition
    if position then
        window:SetPoint(position[1], UIParent, position[2], position[3], position[4])
    else
        window:SetPoint("CENTER")
    end
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:EnableMouse(true)
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:Hide()
    Fill(window, 0.05, 0.05, 0.06, 0.97)
    Outline(window, 0.55)
    -- Lets Escape close the window.
    tinsert(UISpecialFrames, addonName .. "Window")

    ns.CloseWithPadB(_G[addonName .. "Window"], addonName .. "Window")
    local header = CreateFrame("Frame", nil, window)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(HEADER_HEIGHT)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() window:StartMoving() end)
    header:SetScript("OnDragStop", function()
        window:StopMovingOrSizing()
        local point, _, relativePoint, x, y = window:GetPoint()
        ns.char.windowPosition = { point, relativePoint, x, y }
    end)
    Fill(header, 0.16, 0.12, 0.08, 1)
    local title = Label(header, "GameFontNormalLarge")
    title:SetPoint("LEFT", PADDING, 0)
    title:SetText("SessionRecap")
    title:SetTextColor(1, 0.9, 0.75)

    local close = CreateFrame("Button", nil, header)
    close:SetSize(HEADER_HEIGHT, HEADER_HEIGHT)
    close:SetPoint("RIGHT")
    local closeHover = close:CreateTexture(nil, "HIGHLIGHT")
    closeHover:SetAllPoints()
    closeHover:SetColorTexture(0.9, 0.2, 0.2, 0.45)
    -- The cross is two drawn strokes, so it needs no font glyph or texture.
    for _, direction in ipairs({ 1, -1 }) do
        local stroke = close:CreateLine(nil, "ARTWORK")
        stroke:SetThickness(2)
        stroke:SetColorTexture(0.9, 0.9, 0.9, 1)
        stroke:SetStartPoint("CENTER", close, -6, 6 * direction)
        stroke:SetEndPoint("CENTER", close, 6, -6 * direction)
    end
    close:SetScript("OnClick", function() window:Hide() end)

    -- Starts a fresh session; the one in progress goes to the history.
    newButton = CreateFrame("Button", nil, header)
    newButton:SetSize(104, 24)
    newButton:SetPoint("RIGHT", close, "LEFT", -4, 0)
    Fill(newButton, 1, 1, 1, 0.07)
    Outline(newButton, 0.35)
    local newHover = newButton:CreateTexture(nil, "HIGHLIGHT")
    newHover:SetAllPoints()
    newHover:SetColorTexture(1, 1, 1, 0.12)
    newLabel = Label(newButton, "GameFontHighlightSmall", "CENTER")
    newLabel:SetPoint("CENTER")
    newLabel:SetText("New session")
    newButton:SetScript("OnClick", function() ns.PressNewSession() end)
    window.newButton = newButton
    window.how = ns.HowToButton(header, "How to use", 92, 24)
    window.how:SetPoint("RIGHT", newButton, "LEFT", -6, 0)
    window.how:SetScript("OnClick", function() ns.ShowHowTo(window) end)

    local top = -(HEADER_HEIGHT + 14)
    Heading("THIS SESSION", PADDING, top)
    for index, stat in ipairs(STATS) do
        local y = top - 4 - index * LINE
        local name = Label(window, "GameFontHighlightSmall")
        name:SetPoint("TOPLEFT", PADDING, y)
        name:SetText(stat.label)
        name:SetTextColor(0.72, 0.72, 0.72)
        local value = Label(window, "GameFontHighlight", "RIGHT")
        value:SetPoint("TOPRIGHT", window, "TOPLEFT", 270, y)
        statValues[stat.key] = value
    end

    local lootLeft = 300
    Heading("MOST LOOTED", lootLeft, top)
    for index = 1, LOOT_ROWS do
        local y = top - 4 - index * LINE
        local icon = window:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16)
        icon:SetPoint("TOPLEFT", lootLeft, y + 2)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local name = Label(window, "GameFontHighlightSmall")
        name:SetPoint("TOPLEFT", lootLeft + 22, y)
        name:SetWidth(WIDTH - lootLeft - PADDING - 22 - 142)
        local count = Label(window, "GameFontHighlightSmall", "RIGHT")
        count:SetPoint("TOPRIGHT", -PADDING - 96, y)
        count:SetTextColor(0.72, 0.72, 0.72)
        local worth = Label(window, "GameFontHighlightSmall", "RIGHT")
        worth:SetPoint("TOPRIGHT", -PADDING, y)
        lootLabels[index] = { icon = icon, name = name, count = count, worth = worth }
    end
    local worthHeading = Heading("WORTH", 0, top)
    worthHeading:ClearAllPoints()
    worthHeading:SetPoint("TOPRIGHT", -PADDING, top)

    -- What you made, in the room under the loot.
    Heading("WHAT YOU MADE", lootLeft, top - 4 - (LOOT_ROWS + 1) * LINE - 2)
    for index, line in ipairs({ { "found", "Coins found" }, { "worth", "Loot, worth about" }, { "made", "Both, an hour" } }) do
        local y = top - 4 - (LOOT_ROWS + 1 + index) * LINE
        local name = Label(window, "GameFontHighlightSmall")
        name:SetPoint("TOPLEFT", lootLeft, y)
        name:SetText(line[2])
        name:SetTextColor(0.72, 0.72, 0.72)
        local value = Label(window, "GameFontHighlight", "RIGHT")
        value:SetPoint("TOPRIGHT", -PADDING, y)
        madeValues[line[1]] = value
    end
    madeValues.note = Label(window, "GameFontDisableSmall")
    madeValues.note:SetPoint("TOPLEFT", lootLeft, top - 4 - (LOOT_ROWS + 5) * LINE)

    -- Progress through the level: experience in purple over rested in blue,
    -- as on the game's own experience bar.
    local levelTop = top - 4 - (#STATS + 1) * LINE - 10
    Heading("LEVEL PROGRESS", PADDING, levelTop)
    restedBar = CreateFrame("StatusBar", nil, window)
    restedBar:SetPoint("TOPLEFT", PADDING, levelTop - 20)
    restedBar:SetPoint("TOPRIGHT", -PADDING, levelTop - 20)
    restedBar:SetHeight(12)
    restedBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    restedBar:SetStatusBarColor(0.0, 0.39, 0.88, 0.55)
    Fill(restedBar, 1, 1, 1, 0.06)
    Outline(restedBar, 0.4)
    -- A child is drawn above its parent, so experience covers rested.
    xpBar = CreateFrame("StatusBar", nil, restedBar)
    xpBar:SetAllPoints()
    xpBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    xpBar:SetStatusBarColor(0.58, 0.0, 0.55, 1)
    levelText = Label(window, "GameFontHighlightSmall")
    levelText:SetPoint("TOPLEFT", PADDING, levelTop - 38)
    -- On its own line: beside the level it ran into "612 rested".
    paceText = Label(window, "GameFontHighlightSmall")
    paceText:SetPoint("TOPLEFT", PADDING, levelTop - 38 - LINE)
    paceText:SetTextColor(1, 0.9, 0.75)

    historyTop = levelTop - 64 - LINE
    -- Two tabs: this character's earlier sessions, or today on every
    -- character. They look like tabs (a box with an edge, lighter on hover),
    -- and the one showing is filled in and underlined in the accent colour,
    -- so it's plain they can be pressed and which one is open.
    local function Tab(text, x, view)
        local tab = CreateFrame("Button", nil, window)
        tab:SetPoint("TOPLEFT", x, historyTop + 6)
        tab:SetSize(190, 22)
        local fill = Fill(tab, 1, 1, 1, 0.04)
        Outline(tab, 0.35)
        local underline = tab:CreateTexture(nil, "ARTWORK")
        underline:SetPoint("BOTTOMLEFT", 1, 1)
        underline:SetPoint("BOTTOMRIGHT", -1, 1)
        underline:SetHeight(2)
        underline:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, 1)
        local label = Heading(text, x, historyTop)
        label:SetParent(tab)
        label:ClearAllPoints()
        label:SetPoint("CENTER", tab, "CENTER", 0, 0)
        local hover = tab:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetColorTexture(1, 1, 1, 0.10)
        tab:SetScript("OnClick", function()
            ns.db.historyView = view
            Refresh()
        end)
        function tab.SetSelected(selected)
            tab.selected = selected and true or false
            fill:SetColorTexture(ACCENT_R, ACCENT_G, ACCENT_B, selected and 0.22 or 0.04)
            underline:SetShown(tab.selected)
            if selected then
                label:SetTextColor(1, 0.9, 0.75, 1)
            else
                label:SetTextColor(0.6, 0.6, 0.6, 1)
            end
        end
        tab.label = label
        return tab
    end
    sessionsTab = Tab("EARLIER SESSIONS", PADDING, "sessions")
    todayTab = Tab("TODAY, ALL CHARACTERS", PADDING + 200, "today")
    window.sessionsTab, window.todayTab = sessionsTab, todayTab
    -- The controller's cursor starts on the open tab, not on New session.
    window.padFirst = function() return ns.db.historyView == "today" and todayTab or sessionsTab end
    -- One row more than the history shows: "+N more" under today's list.
    for index = 1, HISTORY_ROWS + 1 do
        local line = Label(window, "GameFontHighlightSmall")
        line:SetPoint("TOPLEFT", PADDING, historyTop - 2 - index * LINE)
        line:SetWidth(WIDTH - PADDING * 2)
        line:SetTextColor(0.8, 0.8, 0.8)
        historyLabels[index] = line
    end

    Tick(PADDING, "A line in chat when you log in", "greet")
    Tick(PADDING + 260, "Minimap button", "minimapButton", function() ns.UpdateMinimapButton() end)

    -- The clock keeps running while the window is open: once a second only
    -- the figures that move with time are redrawn (the loot list and the
    -- earlier sessions don't change with it). A hidden window runs nothing.
    local elapsedTotal = 0
    window:SetScript("OnUpdate", function(_, elapsed)
        elapsedTotal = elapsedTotal + elapsed
        if elapsedTotal < 1 then return end
        elapsedTotal = 0
        ns.Touch()
        RefreshClock()
    end)
end

function ns.ToggleWindow()
    if not window then CreateWindow() end
    if window:IsShown() then
        window:Hide()
    elseif not ns.HowToFirst(window) then
        ns.Touch()
        ResetNewButton()
        ns.PriceLoot(ns.char.current, true)      -- at today's prices
        Refresh()
        window:Show()
    end
end

-- The steps "How to use" shows (HowTo.lua).
ns.HOWTO = {
    title = "How to use SessionRecap",
    back = "To see this again: How to use, at the top of SessionRecap's window.",
    toggle = "ToggleWindow",
    shown = function() return window ~= nil and window:IsShown() end,
    steps = function()
        local steps = {}
        local function Step(icon, head, text)
            steps[#steps + 1] = { icon = "Interface\\Icons\\" .. icon, head = head, text = text }
        end
        Step("INV_Misc_PocketWatch_01", "Play as you always do",
            "SessionRecap counts your time, gold, experience, quests and loot by itself, from when you log in.")
        Step("INV_Misc_Coin_02", "How is it going?",
            "Open SessionRecap's window any time. You'll see what you made an hour: the coins you found, and what your loot is worth, sold or not.")
        Step("INV_Misc_PocketWatch_02", "Taking a break?",
            "Log back in within 15 minutes and your session carries on. After that, a new one starts by itself.")
        Step("INV_Misc_Note_01", "Want to start over?",
            "Press New session, then press it again to be sure. The old one is kept under Earlier sessions.")
        Step("INV_Misc_GroupLooking", "More than one character?",
            "Press the tab Today, all characters, to see what they all did today, added up.")
        return steps
    end,
}

-- Called when the tally changes.
function ns.RefreshWindow()
    if window and window:IsShown() then
        Refresh()
    end
end

-- Listed in the game's own Options > AddOns, with a button that opens the
-- window, where the settings are: that's where many players look first.
local function RegisterSettings()
    if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
    local panel = CreateFrame("Frame")
    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("SessionRecap")
    local text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    text:SetWidth(520)
    text:SetJustifyH("LEFT")
    text:SetText("A running tally of your play session: time, money, experience, quests, loot and gathering. The settings are along the bottom of its window.")
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate,SecureActionButtonTemplate")
    open:SetSize(220, 26)
    -- A secure button can't be anchored to a line of text (the game refuses
    -- and the page is never listed): to the page, just below the text.
    open:SetPoint("TOPLEFT", text:GetParent(), "TOPLEFT", 16, -58 - math.max(15, text.GetStringHeight and tonumber((text:GetStringHeight())) or 30))
    open:SetText("Open SessionRecap")
    CloseSettingsThen(open, function()
        if not (window and window:IsShown()) then ns.ToggleWindow() end
    end)
    local category = Settings.RegisterCanvasLayoutCategory(panel, "SessionRecap")
    Settings.RegisterAddOnCategory(category)
end
ns.Try("RegisterSettings", RegisterSettings)

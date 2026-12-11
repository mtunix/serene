local _, ns = ...
local Safe, Clean = ns.Safe, ns.Clean

-- A flight's time.                                                             (/serene flight on|off: at once)
-- * On a flight: a band of the top bar's glass under it, where you fly to and the time left, its gold rule lit as
--   far as you have flown, a small mark where it will stop. It keeps the top bar in view, through rest mode too, and
--   slides down under the menu's words while they show. Or where your cast bar sits (flightAt), staying while the
--   rest of the interface rests.
-- * On the flight map: a destination's time in its tooltip ("about" while it is a sum of the route's hops).
-- * The times are learned from your own flights, each route as flown: the flight points it passes, which depend on
--   those you know. A route not flown yet is the sum of its hops, each from your flights or from classic's times
--   (FlightTimes.lua); with a hop known by neither, the first flight is timed ("first flight", counting up).
-- * A /reload on a flight keeps it: the band comes back with the time left, and the flight is still learned.

local SOFT, MUTED, GOLD_TEXT = ns.SOFT_RGB, ns.MUTED, ns.GOLD_TEXT
local GOLD = { 1, 0.82, 0.35 }
local HEIGHT, FADE, PAD, SIZE = 20, 36, 6, 11 -- the top bar's band: its height, each fading end, room, the words
local DARK, RULE = 0.62, 0.4                  -- the glass, the rule under it
local GOAL, GOAL_ALPHA = 4, 0.8              -- the mark where the flight ends: its height, how bright
local DOT = "  |cff8a7234·|r  "              -- (the top bar's dot between two words: its gold, half seen)
local SHORTEST, LONGEST = 8, 3600   -- seconds a flight takes (other: not a flight, or one cut short)
local KEEP = 10                     -- flights a learned time is the average of, at most
local CHOSEN_FOR = 15               -- seconds a destination picked on the map waits for the flight to start
local TICK = 0.25                   -- seconds between two looks at whether you fly
local CONTINENT = 2                 -- (Enum.UIMapType.Continent)

local function G(name) return rawget(_G, name) end

local routes = {}  -- the flight map's destinations, by its slots: { name, points, key, byName }
local chosen       -- picked on the map, the flight not begun: { route, at }
local flight       -- under way: { route, started, estimate, how, whole }
local bar, ticker
local hooked = {}  -- the flight map's buttons whose tooltip has the time (the game makes them as it needs them)

local function Wanted() return ns.On("flight") end

-- "2:31"
local function Clock(seconds)
	seconds = math.max(0, math.floor(seconds + 0.5))
	return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

-- The times ----------------------------------------------------------------------------------------------------------

-- SereneDB.flightTimes: a route's key ("7>6", the points it passes) -> { s = seconds, n = flights }.
local function Times()
	if type(ns.db.flightTimes) ~= "table" then ns.db.flightTimes = {} end
	return ns.db.flightTimes
end

local function Learned(key)
	local time = Times()[key]
	return type(time) == "table" and tonumber(time.s) or nil
end

local function Classic(from, to)
	local times = type(from) == "number" and ns.FlightTimes and ns.FlightTimes[from]
	return times and times[to] or nil
end

-- How long a route takes, and how that is known: "flown" (this route, as you flew it), "hops" (the sum of its hops,
-- each flown or classic's); nil when a hop is known by neither.
local function Estimate(route)
	local own = Learned(route.key)
	if own then return own, "flown" end
	local total = 0
	for index = 1, #route.points - 1 do
		local from, to = route.points[index], route.points[index + 1]
		local hop = Learned(from .. ">" .. to) or Classic(from, to)
		if not hop then return nil end
		total = total + hop
	end
	return total, "hops"
end

-- The average of the last flights of this route (at most KEEP), this one with them.
local function Learn(route, seconds)
	local times = Times()
	local old = type(times[route.key]) == "table" and times[route.key] or nil
	local count = old and tonumber(old.n) or 0
	local weight = math.min(count, KEEP - 1)
	local average = ((old and tonumber(old.s) or seconds) * weight + seconds) / (weight + 1)
	times[route.key] = { s = math.floor(average * 10 + 0.5) / 10, n = count + 1 }
end

-- The flight map -----------------------------------------------------------------------------------------------------

-- The game's flight point ids by the map's slots, from the open map's continent (an empty list on a client without
-- them: names stand in).
local function Ids()
	local ids = {}
	local all = C_TaxiMap and C_TaxiMap.GetAllTaxiNodes
	if not all then return ids end
	local maps = {}
	local taxi = Clean(Safe(G("GetTaxiMapID")))
	if taxi then maps[#maps + 1] = taxi end
	local map = C_Map and Clean(Safe(C_Map.GetBestMapForUnit, "player"))
	for _ = 1, 8 do
		if not map then break end
		local info = Safe(C_Map.GetMapInfo, map)
		if type(info) ~= "table" then break end
		local kind = Clean(info.mapType)
		if kind == CONTINENT then maps[#maps + 1] = map break end
		map = Clean(info.parentMapID)
	end
	for _, at in ipairs(maps) do
		local nodes = Safe(all, at)
		for _, node in ipairs(type(nodes) == "table" and nodes or {}) do
			local slot, id = Clean(node.slotIndex), Clean(node.nodeID)
			if type(slot) == "number" and type(id) == "number" then ids[slot] = id end
		end
		if next(ids) then break end
	end
	return ids
end

-- A destination's route: the slots of the points it passes, from where you stand.
local function Path(slot)
	local hops = Clean(Safe(G("GetNumRoutes"), slot)) or 0
	local path = {}
	for hop = 1, hops do
		if hop == 1 then path[1] = Clean(Safe(G("TaxiGetNodeSlot"), slot, hop, true)) end
		path[#path + 1] = Clean(Safe(G("TaxiGetNodeSlot"), slot, hop, false))
	end
	return path
end

-- The open map's destinations and their routes, each point by its id (by its name where an id is missing). Kept as
-- they were when the map gives nothing (it fills in a moment after it opens).
local function Read()
	local count = Clean(Safe(G("NumTaxiNodes"))) or 0
	local ids = Ids()
	local found, list = 0, {}
	for slot = 1, count do
		if Clean(Safe(G("TaxiNodeGetType"), slot)) == "REACHABLE" then
			local path = Path(slot)
			local points, byName = {}, false
			for index, at in ipairs(path) do
				points[index] = at and ids[at]
				if not points[index] then byName = true end
			end
			if byName then
				for index, at in ipairs(path) do points[index] = at and Clean(Safe(G("TaxiNodeName"), at)) end
			end
			if #points >= 2 and #points == #path then
				local name = Clean(Safe(G("TaxiNodeName"), slot))
				list[slot] = { name = name, points = points, key = table.concat(points, ">"), byName = byName }
				found = found + 1
			end
		end
	end
	if found == 0 then return false end
	routes = list
	return true
end

-- A destination's time in its tooltip on the flight map.
local function OnButtonEnter(button)
	if not Wanted() then return end
	local route = routes[button:GetID()]
	if not route or not GameTooltip:IsOwned(button) then return end
	local seconds, how = Estimate(route)
	if seconds then
		GameTooltip:AddLine(MUTED .. (how == "hops" and "about" or "flight") .. "|r " .. Clock(seconds), SOFT[1], SOFT[2],
			SOFT[3])
	else
		GameTooltip:AddLine(MUTED .. "not flown yet: timed this time|r")
	end
	GameTooltip:Show()
end

local function HookButtons()
	for slot = 1, (Clean(Safe(G("NumTaxiNodes"))) or 0) do
		local button = G("TaxiButton" .. slot)
		if button and not hooked[button] then
			hooked[button] = true
			button:HookScript("OnEnter", OnButtonEnter)
		end
	end
end

-- The band -------------------------------------------------------------------------------------------------------------

local function MakeBar()
	bar = CreateFrame("Frame", "SereneFlight", UIParent)
	bar:SetHeight(HEIGHT)
	bar:EnableMouse(false)
	bar:Hide()
	local rule = ns.Band(bar, DARK, RULE, FADE)
	-- (the gold rule along its foot is the flight: lit from the left as far as you have flown)
	bar.fill = bar:CreateTexture(nil, "ARTWORK")
	bar.fill:SetHeight(1)
	bar.fill:SetPoint("BOTTOMLEFT", rule[1], "BOTTOMLEFT")
	bar.fill:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
	-- (the rule fades out at its ends, so a short upright mark shows where the lit part will stop: the landing)
	bar.goal = bar:CreateTexture(nil, "ARTWORK")
	bar.goal:SetHeight(GOAL)
	bar.goal:SetPoint("BOTTOMRIGHT", rule[1], "BOTTOMRIGHT")
	bar.goal:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], GOAL_ALPHA)
	bar.text = bar:CreateFontString(nil, "OVERLAY")
	bar.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", SIZE, "")
	bar.text:SetShadowOffset(1, -1)
	bar.text:SetShadowColor(0, 0, 0, 0.9)
	bar.text:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
	bar.text:SetPoint("CENTER", bar, "CENTER", 0, 0)
end

-- Under the top bar (when it is on), else where your cast bar sits.
local function Top()
	local top = G("SereneTopBar")
	if ns.db.flightAt == "top" and ns.On("top") and top and top:IsShown() then return top end
end

-- (a flight keeps the top bar through rest mode, which fades everything through UIParent: the bar's, not the rest's)
local kept
local function Keep(top)
	if kept and kept ~= top then kept:SetIgnoreParentAlpha(false) end
	if top and kept ~= top then top:SetIgnoreParentAlpha(true) end
	kept = top
end

-- Where it sits now: under the top bar, and under the menu's words as far as they have come in (sliding down as they
-- fade in, back up as they fade away); or on the cast bar's place (nothing is cast on a flight), or above the middle
-- of the screen's foot without one.
local placed
local function Place()
	local top = Top()
	local where
	if top then
		local words, below = G("SereneMenuBar"), 0
		if words and words:IsShown() then below = words:GetHeight() * words:GetAlpha() end
		where = math.floor(below + 0.5)
	else
		where = "cast"
	end
	if where == placed then return end
	placed = where
	bar:ClearAllPoints()
	if top then
		bar:SetParent(top)
		bar:SetFrameStrata("LOW")
		bar:SetIgnoreParentAlpha(false)
		bar:SetPoint("TOP", top, "BOTTOM", 0, -where)
	else
		bar:SetParent(UIParent)
		bar:SetFrameStrata("MEDIUM")
		-- (rest mode fades the whole interface through UIParent's alpha; a flight's time stays)
		bar:SetIgnoreParentAlpha(true)
		local cast = G("PlayerCastingBarFrame") or G("CastingBarFrame")
		if cast then bar:SetPoint("CENTER", cast, "CENTER", 0, 0) else bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 220) end
	end
	Keep(top)
end

local function Draw()
	if not (flight and Wanted()) then
		if bar then bar:Hide() end
		Keep(nil)
		placed = nil
		return
	end
	if not bar then MakeBar() end
	local passed = GetTime() - flight.started
	local share, time = 0, nil
	if flight.estimate then
		local left = flight.estimate - passed
		time = left > 0 and (GOLD_TEXT .. Clock(left) .. "|r") or (MUTED .. "landing|r")
		share = math.min(1, passed / math.max(1, flight.estimate))
	else
		time = MUTED .. "first flight|r " .. GOLD_TEXT .. Clock(passed) .. "|r"
	end
	bar.text:SetText((flight.route.name or "") .. DOT .. time)
	-- (as wide as what it says, never narrowing as the time's digits change)
	local width = math.ceil(bar.text:GetStringWidth()) + (FADE + PAD) * 2
	if width > (flight.width or 0) then
		flight.width = width
		bar:SetWidth(width)
	end
	bar.fill:SetWidth(math.max(1, (flight.width - FADE * 2) * share))
	bar.fill:SetShown(share > 0)
	bar.goal:SetWidth(ns.Pixel(bar))
	bar.goal:SetShown(flight.estimate ~= nil)
	Place()
	bar:Show()
end

-- (the top bar asks: a flight under it keeps it in view)
function ns.FlightOnTop() return bar ~= nil and bar:IsShown() and kept ~= nil end

-- A flight --------------------------------------------------------------------------------------------------------------

-- The flight under way, kept in SereneDB.flightNow too, for a /reload on the way.
local function Fly(now)
	flight = now
	ns.db.flightNow = now
end

-- After a /reload on a flight: the flight as it was (GetTime() counts on through a reload, so the time left is
-- exact). Let go otherwise: at a login the time between isn't the flight's, and landed during the reload, it's over.
local function Resume(reloading)
	local saved = ns.db.flightNow
	ns.db.flightNow = nil
	if not (reloading and type(saved) == "table" and Clean(Safe(UnitOnTaxi, "player"))) then return end
	local route, started = saved.route, tonumber(saved.started)
	if type(route) ~= "table" or type(route.key) ~= "string" or type(route.points) ~= "table" or not started then return end
	local passed = GetTime() - started
	if passed < 0 or passed >= LONGEST then return end
	saved.estimate = tonumber(saved.estimate)
	Fly(saved)
	ticker:Show()
	Draw()
end

local function Depart()
	local route = chosen.route
	chosen = nil
	local estimate, how = Estimate(route)
	Fly({ route = route, started = GetTime(), estimate = estimate, how = how, whole = true })
	Draw()
end

-- Landed: the time learned, unless the flight was cut short or wasn't watched from its start.
local function Arrive()
	local seconds = GetTime() - flight.started
	if flight.whole and seconds >= SHORTEST and seconds < LONGEST then Learn(flight.route, seconds) end
	Fly(nil)
	Draw()
end

-- (each frame: the line; every TICK: whether you fly)
local waited = 0
local function Tick(self, elapsed)
	if flight then Draw() end
	waited = waited + elapsed
	if waited < TICK then return end
	waited = 0
	local flying = Clean(Safe(UnitOnTaxi, "player")) and true or false
	if chosen and not flight then
		if flying then Depart() elseif GetTime() - chosen.at > CHOSEN_FOR then chosen = nil end
	end
	if flight and not flying then Arrive() end
	if not (chosen or flight) then self:Hide() end
end

-- A destination taken on the map: its route waits for the flight to start.
local function OnTake(slot)
	if not Wanted() then return end
	local route = routes[slot]
	if not route then return end
	chosen = { route = route, at = GetTime() }
	ticker:Show()
end

local reads = 0 -- (the map opened again: the reads of the last opening stop)
local function OnEvent(_, event, isInitialLogin, isReloadingUi)
	if event == "TAXIMAP_OPENED" then
		if not Wanted() then return end
		reads = reads + 1
		local this = reads
		local function Look()
			if this ~= reads then return end
			Read()
			HookButtons()
		end
		Look()
		-- (the map fills in a moment after it opens)
		for _, delay in ipairs({ 0.1, 0.5, 1.5 }) do C_Timer.After(delay, Look) end
	elseif event == "TAXIMAP_CLOSED" then
		reads = reads + 1
	elseif event == "PLAYER_ENTERING_WORLD" then
		if isInitialLogin or isReloadingUi then
			Resume(isReloadingUi)
		elseif flight then
			-- (a loading screen on the way: the time isn't the flight's)
			flight.whole = false
		end
	end
end

local function Init()
	ticker = CreateFrame("Frame")
	ticker:Hide()
	ticker:SetScript("OnUpdate", Tick)
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "TAXIMAP_OPENED", "TAXIMAP_CLOSED", "PLAYER_ENTERING_WORLD" }) do
		pcall(events.RegisterEvent, events, event)
	end
	events:SetScript("OnEvent", OnEvent)
	if G("TakeTaxiNode") then hooksecurefunc("TakeTaxiNode", OnTake) end
end

-- (switched off on a flight: the line goes and nothing is learned from it)
local function Refresh()
	if not Wanted() then
		chosen = nil
		Fly(nil)
		if ticker then ticker:Hide() end
	end
	Draw()
end

-- (/serene debug: the map read, the ids found, a flight)
function ns.FlightDebug()
	local learned = 0
	for _ in pairs(Times()) do learned = learned + 1 end
	local count, byName, now = 0, 0, 0
	for _, route in pairs(routes) do
		count = count + 1
		if route.byName then byName = byName + 1 end
	end
	for _ in pairs(Ids()) do now = now + 1 end
	ns.Print(("flight: %s; last map: %d destinations (%d by ids, %d by names), %d ids now; %d routes learned; %s")
		:format(Wanted() and "on" or "off", count, count - byName, byName, now, learned, flight and ("flying to %s, %s, %s"):format(tostring(flight.route.name), flight.route.key,
			flight.estimate and (Clock(flight.estimate) .. " (" .. flight.how .. ")") or "first flight")
			or chosen and ("chosen: " .. tostring(chosen.route.name)) or "not flying"))
	for _, route in pairs(routes) do
		local seconds, how = Estimate(route)
		ns.Print(("  %s: %s, %s"):format(tostring(route.name), route.key, seconds and (Clock(seconds) .. " " .. how) or "not known"))
	end
end

table.insert(ns.modules, { init = Init, refresh = Refresh })

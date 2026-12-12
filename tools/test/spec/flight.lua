-- Flight.lua: a flight's time, learned as you fly; the time in the flight map's tooltips.

local ns = wow.load()

-- The flight map at Menethil Harbor (7): Ironforge (6) one hop away, Lakeshire (5) by Ironforge and Stormwind (2),
-- and Farholde Keep (no classic time) one hop away.
local function Map()
	wow.taxiMap = {
		{ name = "Menethil Harbor", type = "CURRENT", id = 7 },
		{ name = "Ironforge", type = "REACHABLE", id = 6, route = { 1, 2 } },
		{ name = "Stormwind", type = "DISTANT", id = 2 },
		{ name = "Lakeshire", type = "REACHABLE", id = 5, route = { 1, 2, 3, 4 } },
		{ name = "Farholde Keep", type = "REACHABLE", id = 900, route = { 1, 5 } },
	}
	for slot = 1, #wow.taxiMap do
		local button = _G["TaxiButton" .. slot] or CreateFrame("Button", "TaxiButton" .. slot, UIParent)
		button:SetID(slot)
	end
	wow.fire("TAXIMAP_OPENED")
end

-- What the tooltip of a destination on the map says.
local function Tip(slot)
	local button = _G["TaxiButton" .. slot]
	GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
	GameTooltip:AddLine(wow.taxiMap[slot].name)
	button:_Fire("OnEnter")
	local lines = {}
	for index = 1, GameTooltip:NumLines() do lines[#lines + 1] = _G["GameTooltipTextLeft" .. index]:GetText() end
	return table.concat(lines, " / "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
end

-- Flown: taken on the map, up a moment later, down after so many seconds.
-- (the long middle a second a step: a flight's time is the clock's, not a count of frames)
local function Fly(slot, seconds, between)
	TakeTaxiNode(slot)
	wow.advance(0.5)
	wow.taxi = true
	wow.advance(0.5)
	if between then between() end
	wow.advance(seconds - 0.5, 1)
	wow.taxi = false
	wow.advance(0.5)
end

-- What the band says, without its colours.
local function Says()
	for _, region in ipairs({ SereneFlight:GetRegions() }) do
		if region.GetText and region:GetText() then
			return (region:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+", " "))
		end
	end
end

test("a hop classic knows: its time on the map; on the flight a band under the top bar counting down; then learned", function()
	wow.login({})
	Map()
	eq(Tip(2), "Ironforge / about 1:29", "classic's time, not flown yet")
	Fly(2, 80, function() -- (and the 10 seconds looked at in it: 90)
		ok(SereneFlight:IsShown(), "the band")
		eq(Says(), "Ironforge · 1:29", "just up: the whole flight left")
		ok(SereneFlight.goal:IsShown(), "the landing marked at the rule's end")
		wow.advance(10)
		eq(Says(), "Ironforge · 1:19", "counting down")
		local _, under = SereneFlight:GetPoint(1)
		eq(under, SereneTopBar, "under the top bar")
		ok(SereneTopBar:IsIgnoringParentAlpha(), "the top bar stays through rest mode")
		ok(ns.TopNeeded(false), "the top bar in view")
	end)
	no(SereneFlight:IsShown(), "landed: gone")
	no(SereneTopBar:IsIgnoringParentAlpha(), "the top bar rests again")
	local learned = ns.db.flightTimes["7>6"]
	ok(learned and learned.n == 1 and math.abs(learned.s - 90) < 1, "learned")
	eq(Tip(2), "Ironforge / flight 1:30", "your own time now")
	clean()
end)

test("the menu's words coming in under the top bar: the band slides down with them, and back up", function()
	wow.login({})
	Map()
	Fly(2, 60, function()
		local function Y() local _, _, _, _, y = SereneFlight:GetPoint(1) return y end
		local words = SereneMenuBar
		wow.advance(4)
		eq(Y(), 0, "words away: right under the top bar")
		wow.hover(SereneTopBar)
		wow.advance(0.1)
		local y = Y()
		ok(y < 0 and y > -words:GetHeight(), "coming in: on the way down")
		wow.advance(0.5)
		eq(Y(), -words:GetHeight(), "in: under them")
		wow.hover(nil)
		wow.advance(4)
		eq(Y(), 0, "away again: back up")
	end)
	clean()
end)

test("at the cast bar (or with the top bar off): there, staying while the rest rests; the top bar left alone", function()
	for _, saved in ipairs({ { flightAt = "cast" }, { top = false } }) do
		wow.login(saved)
		Map()
		Fly(2, 60, function()
			local _, at = SereneFlight:GetPoint(1)
			eq(at, PlayerCastingBarFrame, "on the cast bar's place")
			ok(SereneFlight:IsIgnoringParentAlpha(), "not faded by rest mode")
			no(SereneTopBar and SereneTopBar:IsIgnoringParentAlpha(), "the top bar rests as ever")
		end)
		clean()
	end
end)

test("a route of several hops: the sum of its hops, 'about', until flown; flown, its own time", function()
	wow.login({ flightTimes = { ["6>2"] = { s = 200, n = 3 } } })
	Map()
	-- (Menethil to Ironforge 89 from classic, Ironforge to Stormwind 200 flown, Stormwind to Lakeshire 113 from classic)
	eq(Tip(4), "Lakeshire / about 6:42")
	Fly(4, 390)
	ok(ns.db.flightTimes["7>6>2>5"], "the route learned as flown")
	eq(Tip(4), "Lakeshire / flight 6:30")
	clean()
end)

test("a hop nobody knows: timed as a first flight, counting up; learned for the next", function()
	wow.login({})
	Map()
	eq(Tip(5), "Farholde Keep / not flown yet: timed this time")
	Fly(5, 120, function()
		eq(Says(), "Farholde Keep · first flight 0:00", "just up")
		no(SereneFlight.goal:IsShown(), "no landing to mark")
		wow.advance(5)
		eq(Says(), "Farholde Keep · first flight 0:05", "counting up")
	end)
	eq(Tip(5), "Farholde Keep / flight 2:05", "(and the 5 seconds looked at in it)")
	clean()
end)

test("no ids from the client: the points by name; a loading screen on the way: nothing learned", function()
	wow.login({})
	wow.taxiIds = false
	Map()
	eq(Tip(2), "Ironforge / not flown yet: timed this time", "no classic time without ids")
	Fly(2, 60, function() wow.fire("PLAYER_ENTERING_WORLD", false, false) end)
	eq(next(ns.db.flightTimes), nil, "a flight with a loading screen isn't learned")
	Fly(2, 60)
	ok(ns.db.flightTimes["Menethil Harbor>Ironforge"], "by name")
	wow.taxiIds = nil
	clean()
end)

-- The flight to Ironforge as saved 30 seconds into it.
local function Saved()
	return { flightNow = { route = { name = "Ironforge", points = { 7, 6 }, key = "7>6", byName = false },
		started = wow.now - 30, estimate = 89, how = "hops", whole = true } }
end

test("a flight kept in SereneDB while under way, for a /reload", function()
	wow.login({})
	Map()
	Fly(2, 60, function()
		eq(ns.db.flightNow and ns.db.flightNow.route.key, "7>6", "kept")
	end)
	eq(ns.db.flightNow, nil, "landed: let go")
	clean()
end)

test("a /reload on a flight: the band again with the time left, the flight still learned", function()
	wow.taxi = true
	wow.login(Saved(), true)
	wow.advance(0.1)
	ok(SereneFlight and SereneFlight:IsShown(), "the band again")
	eq(Says(), "Ironforge · 0:59", "the time left")
	wow.advance(60)
	wow.taxi = false
	wow.advance(0.5)
	no(SereneFlight:IsShown(), "landed: gone")
	local learned = ns.db.flightTimes["7>6"]
	ok(learned and math.abs(learned.s - 90) < 1, "learned, from take-off")
	clean()
end)

test("a login on a flight: the saved flight let go (the time between isn't the flight's)", function()
	wow.taxi = true
	wow.login(Saved())
	no(SereneFlight and SereneFlight:IsShown(), "no band")
	eq(ns.db.flightNow, nil)
	clean()
end)

test("landed during the reload: the saved flight let go", function()
	wow.login(Saved(), true)
	no(SereneFlight and SereneFlight:IsShown(), "landed already: no band")
	eq(ns.db.flightNow, nil)
	clean()
end)

test("/serene flight off: no line, nothing learned, no time in the tooltip", function()
	wow.login({})
	wow.slash("/serene flight off")
	Map()
	eq(Tip(2), "Ironforge")
	Fly(2, 60, function() no(SereneFlight and SereneFlight:IsShown(), "no line") end)
	eq(next(ns.db.flightTimes or {}), nil)
	wow.slash("/serene flight on")
	clean()
end)

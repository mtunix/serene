-- The whole addon loaded and run against the stub: login, every module's refresh, every switch and setting, the
-- debug commands and a storm of the game's events (in a fight: secrets.lua). Nothing may error.
--
-- Catches: a local used above its definition (nil at call time), a typo in an ns.* export, a module that breaks on a
-- setting nobody tried, a script that errors on an event's arguments. It can't see whether anything *looks* right.

local world = dofile(wow.root .. "/tools/test/spec/lib/world.lua")
local World, Storm = world.World, world.Storm
local ns = wow.load()

-- Every boolean setting and every word setting, read from Core.lua's DEFAULTS (a word setting's choices are the
-- quoted words in its comment: castText = "in", -- "in" the bar, "under" it, or "none").
local function Choices()
	local choices = {}
	for line in io.lines(wow.root .. "/Core.lua") do
		local key, value, comment = line:match('^%s+([%w_]+)%s*=%s*"([%w_]+)",?%s*%-%-(.*)$')
		if key and ns.DEFAULTS[key] == value then
			local words = {}
			for word in comment:gmatch('"([%w_]+)"') do words[#words + 1] = word end
			if #words > 0 then choices[key] = words end
		end
	end
	return choices
end

local function Refreshes()
	-- (called directly: Core's Refresh() runs each in pcall and drops the error)
	for index, module in ipairs(ns.modules) do
		if module.refresh then wow.call("module " .. index .. " refresh", module.refresh) end
	end
end

test("a new player logs in (no saved settings)", function()
	wow.login(nil)
	wow.advance(5)
	clean()
	ok(ns.db, "ns.db set at ADDON_LOADED")
	for key, value in pairs(ns.DEFAULTS) do
		if type(value) ~= "table" then eq(ns.db[key], value, "default " .. key) end
	end
end)

test("every module's refresh runs after login", function()
	World()
	wow.login(nil)
	wow.advance(2)
	Refreshes()
	wow.advance(2)
	clean()
end)

test("every switch turned off and on again with /serene", function()
	World()
	wow.login(nil)
	wow.advance(1)
	local core = assert(io.open(wow.root .. "/Core.lua")):read("*a")
	local count = 0
	for word in core:match("local ORDER = (%b{})"):gmatch('"([%w_]+)"') do
		count = count + 1
		wow.slash("/serene " .. word .. " off")
		Refreshes()
		wow.advance(0.5)
		wow.slash("/serene " .. word .. " on")
		Refreshes()
		wow.advance(0.5)
	end
	ok(count > 40, "the words were read from Core.lua (" .. count .. ")")
	clean()
end)

test("every boolean setting the other way round from login", function()
	World()
	local saved = {}
	for key, value in pairs(ns.DEFAULTS) do
		if type(value) == "boolean" then saved[key] = not value end
	end
	wow.login(saved)
	wow.advance(2)
	Refreshes()
	Storm()
	clean()
end)

test("every word setting through each of its choices", function()
	World()
	wow.login(nil)
	wow.advance(1)
	local tried = 0
	for key, words in pairs(Choices()) do
		for _, word in ipairs(words) do
			ns.db[key] = word
			Refreshes()
			wow.advance(0.3)
			tried = tried + 1
		end
		ns.db[key] = ns.DEFAULTS[key]
	end
	ok(tried > 40, "the choices were read from Core.lua (" .. tried .. ")")
	clean()
end)

test("each word setting's choices at login", function()
	World()
	for key, words in pairs(Choices()) do
		for _, word in ipairs(words) do
			-- (each ADDON_LOADED migrates the value set the turn before; init runs only at the login below)
			local saved = { [key] = word }
			wow.fire("ADDON_LOADED", "Serene")
			SereneDB = saved
		end
	end
	wow.login({ barStyle = "round", auraFrame = "game", castText = "under", auraTime = "plate", compass = "world",
		edge = "square", topShow = "always", bankAt = "free", merchantAt = "game", auraDebuffAt = "free",
		hintReveal = "bars", barCooldown = "line", barCooldownText = "always", auraShape = "square", auraRing = "none" })
	wow.advance(2)
	Storm()
	clean()
end)

test("the slash command's other words", function()
	World()
	wow.login(nil)
	wow.advance(1)
	for _, line in ipairs({ "help", "rest 40", "lines 60", "idle 300", "compass world", "top calm", "border none",
		"edge square", "barstyle glass", "swingsize 150", "auratime plate", "castheight 12", "castwidth 200",
		"columns 12", "fade bars off", "fade bars on", "sets", "sets save Test", "sets load Test", "sets delete Test",
		"review", "supply food", "ping", "toasts test", "aurasmove", "aurasmove", "nonsense words" }) do
		wow.slash("/serene " .. line)
		wow.advance(0.3)
	end
	eq(ns.db.rest, 40)
	eq(ns.db.castWidth, 200)
	eq(ns.db.groups.bars, true)
	clean()
end)

test("/serene debug and its special words", function()
	World()
	wow.login(nil)
	wow.advance(1)
	for _, word in ipairs({ "", " menu", " mouse", " auras", " glow", " units", " units PlayerFrame", " taint" }) do
		wow.slash("/serene debug" .. word)
	end
	-- (the game's answer, as the stub has none: every key written by Serene)
	issecurevariable = function() return false, "Serene" end
	wow.slash("/serene debug taint PlayerFrame")
	ok(#SereneDB.probeTaint > 0, "what addons wrote kept")
	clean()
end)

test("the game blocking Serene: said and kept, the last 20; another addon's block: not", function()
	World()
	wow.login(nil)
	for i = 1, 22 do wow.fire("ADDON_ACTION_FORBIDDEN", "Serene", "UNKNOWN()") end
	wow.fire("ADDON_ACTION_BLOCKED", "Questie", "CastSpell()")
	eq(#SereneDB.probeBlocked, 20, "the last 20")
	ok(SereneDB.probeBlocked[20]:find("forbidden UNKNOWN%(%)"), "the action named")
	clean()
end)

test("the mouse over each of Serene's own frames", function()
	World()
	wow.login(nil)
	wow.advance(2)
	for _, f in ipairs(wow.frames) do
		local name = f:GetName()
		if name and name:find("^Serene") and f:IsObjectType("Frame") then
			wow.hover(f)
			wow.advance(0.2)
		end
	end
	wow.hover(nil)
	clean()
end)

test("idle: nothing done for a long while, then back", function()
	World()
	wow.login(nil)
	wow.advance(ns.db.idleAfter + 30, 1)
	wow.cursorX = 10
	wow.advance(2)
	clean()
end)

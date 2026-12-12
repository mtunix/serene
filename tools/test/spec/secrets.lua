-- Fights with secret values (wow.secretFight): the client hides auras, health, cooldowns... from addons in a fight.
-- Serene must never do arithmetic on them or compare them; on the client that is a Lua error, here too.

local world = dofile(wow.root .. "/tools/test/spec/lib/world.lua")
local World, Storm, Through = world.World, world.Storm, world.Through
local ns = wow.load()

test("a whole fight with secret values, every event in it, out again", function()
	World()
	wow.login(nil)
	wow.advance(2)
	wow.secretFight(true)
	Through()
	Storm()
	wow.advance(3)
	wow.secretFight(false)
	wow.advance(2)
	Through()
	clean()
end)

test("a fight with secrets, every boolean setting the other way round", function()
	World()
	local saved = {}
	for key, value in pairs(ns.DEFAULTS) do
		if type(value) == "boolean" then saved[key] = not value end
	end
	wow.login(saved)
	wow.advance(2)
	wow.secretFight(true)
	Through()
	wow.secretFight(false)
	clean()
end)

test("a fight with secrets, the other looks (glass, round, Serene's aura frame off)", function()
	World()
	wow.login({ barStyle = "round", auraFrame = "game", auraTime = "plate", barCooldown = "line", barCooldownText = "always",
		auraTimeWhen = "always", auraRing = "debuffs", castText = "under" })
	wow.advance(2)
	wow.secretFight(true)
	Through()
	wow.secretFight(false)
	clean()
end)

test("the mouse over Serene's frames in a fight with secrets", function()
	World()
	wow.login(nil)
	wow.advance(2)
	wow.secretFight(true)
	for _, f in ipairs(wow.frames) do
		local name = f:GetName()
		if name and name:find("^Serene") and f:IsObjectType("Frame") then
			wow.hover(f)
			wow.advance(0.2)
		end
	end
	for index = 1, 12 do
		wow.hover(_G["ActionButton" .. index])
		wow.advance(0.1)
	end
	wow.hover(nil)
	wow.secretFight(false)
	clean()
end)

test("/serene debug in a fight with secrets", function()
	World()
	wow.login(nil)
	wow.advance(1)
	wow.secretFight(true)
	wow.slash("/serene debug")
	wow.secretFight(false)
	clean()
end)

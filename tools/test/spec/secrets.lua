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

-- Unknown is never a fact ------------------------------------------------------------------------------------------
-- (what can't be read in a fight dims nothing, lights nothing and counts as nothing missing)

-- The player as a mage, Arcane Intellect on Action Bar 1 and not on them: out of a fight, it glows.
local function Mage()
	wow.player.class, wow.player.classFile = "Mage", "MAGE"
	for id, name in pairs({ [1459] = "Arcane Intellect", [23028] = "Arcane Brilliance", [7302] = "Ice Armor",
		[6117] = "Mage Armor", [168] = "Frost Armor" }) do
		wow.spells[id] = { name = name, known = true }
	end
	wow.actions[4] = { kind = "spell", id = 1459 }
end

local function Lit(button)
	for _, b in ipairs(ns.HintButtons()) do if b == button then return true end end
	return false
end

test("in a fight with secrets: no button faint for a cooldown, power or range it can't read", function()
	World()
	-- (the plain answers: Fireball on a long cooldown, Battle Shout short of power, the water out of range)
	GetActionCooldown = function(slot) if slot == 1 then return wow.now, 30, 1 end return 0, 0, 1 end
	IsUsableAction = function(slot) if slot == 2 then return false, true end return HasAction(slot), false end
	IsActionInRange = function(slot) if slot == 3 then return 0 end end
	wow.login(nil)
	wow.advance(2)
	for index = 1, 3 do ok(_G["ActionButton" .. index]:GetAlpha() < 0.5, "read: ActionButton" .. index .. " faint") end
	wow.secretFight(true)
	Through()
	wow.advance(1)
	for index = 1, 3 do eq(_G["ActionButton" .. index]:GetAlpha(), 1, "ActionButton" .. index) end
	wow.secretFight(false)
	clean()
end)

test("in a fight with secrets: your buffs read nothing, and nothing glows or is a missing buff for it", function()
	World()
	Mage()
	wow.login(nil)
	wow.advance(6)
	ok(Lit(ActionButton4), "out of a fight, the missing Intellect glows")
	wow.secretFight(true)
	Through()
	wow.advance(6)
	no(Lit(ActionButton4), "in the fight: no glow")
	no(ns.HintGlow(ActionButton4):IsShown(), "the glow put out")
	eq(ns.MissingClassBuffs(), nil, "nothing read is not 'every buff missing'")
	wow.secretFight(false)
	wow.advance(6)
	ok(Lit(ActionButton4), "the fight over, read again: it glows")
	clean()
end)

test("in a fight with secrets: a party member's buffs, secret or not given, are unknown, not missing", function()
	World()
	Mage()
	wow.units.party1 = { name = "Ally", exists = true, player = true, classFile = "PRIEST", powerType = 0,
		buffs = { { name = "Renew", spellId = 139, duration = 15, expirationTime = wow.now + 10 } } }
	wow.units.party2 = { name = "Other", exists = true, player = true, classFile = "PRIEST", powerType = 0, buffs = {} }
	wow.login(nil)
	wow.advance(1)
	eq(#ns.MissingGroupBuffs("party1"), 1, "out of a fight: the Intellect they lack")
	wow.secretFight(true)
	eq(ns.MissingGroupBuffs("party1"), nil, "their buffs secret")
	eq(ns.MissingGroupBuffs("party2"), nil, "nothing given back in a fight")
	wow.secretFight(false)
	clean()
end)

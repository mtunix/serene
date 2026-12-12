-- Regen.lua: the five-second rule as a gold line under your mana bar. It starts when a cast of yours and a drop in
-- your mana come together (within half a second, either first), grows over five seconds with a notch at each, and
-- fades away. Not for a drain or a free cast, not while the bar shows no mana; where the mana can't be read, the
-- spell's cost tells.

-- (your power bar, as the game makes it under PlayerFrame)
PlayerFrame.manabar = CreateFrame("StatusBar", nil, PlayerFrame)
PlayerFrame.manabar:SetPoint("TOPLEFT", PlayerFrame, "TOPLEFT", 60, -40)
PlayerFrame.manabar:SetSize(120, 10)

local ns = wow.load({ "Core.lua", "Units.lua", "Regen.lua" })

wow.player.powerType, wow.player.powerToken, wow.player.power, wow.player.powerMax = 0, "MANA", 800, 1000
wow.spells[133] = { name = "Fireball", known = true }
local costs = { [133] = { { type = 0, cost = 30 } } }
C_Spell.GetSpellPowerCost = function(spell) return costs[spell] or {} end

local function Login(saved)
	wow.login(saved or { units = false })
	wow.advance(0.2)
end

-- (Serene's line: a frame on the mana bar with its fill and its notches)
local function Line()
	for _, child in ipairs({ PlayerFrame.manabar:GetChildren() }) do
		if child.fill and child.ticks then return child end
	end
end

local function Cast(spell) wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", spell or 133) end
local function Drop(amount)
	wow.player.power = wow.player.power - (amount or 30)
	wow.fire("UNIT_POWER_UPDATE", "player", "MANA")
end

local function Shown() local line = Line() return line:IsShown() and line:GetAlpha() > 0 end

test("a cast and the mana it took: the line comes, grows over five seconds, then goes", function()
	Login()
	local line = ok(Line(), "made under the mana bar")
	no(line:IsShown(), "regenerating: no line")
	Cast()
	Drop()
	wow.advance(0.3)
	ok(Shown(), "the line")
	local early = line.fill:GetWidth()
	wow.advance(2)
	ok(line.fill:GetWidth() > early, "growing")
	near(line.fill:GetWidth(), 120 * 2.3 / 5, 3, "as far as the time gone")
	eq(line.ticks[1]:GetAlpha(), 0.9, "the first second's notch passed: bright")
	eq(line.ticks[4]:GetAlpha(), 0.35, "the fourth's still to come: faint")
	wow.advance(3.5)
	no(Shown(), "five seconds on: faded away")
	clean()
end)

test("the mana's drop heard first, then the cast: the same", function()
	Login()
	Drop()
	wow.advance(0.2)
	Cast()
	wow.advance(0.2)
	ok(Shown())
	clean()
end)

test("a drain by someone else (no cast), or a free cast (no drop): no line", function()
	Login()
	Drop()
	wow.advance(1)
	no(Line():IsShown(), "a drain")
	Cast()
	wow.advance(1)
	no(Line():IsShown(), "a cast long after the drop: not its cost")
	Cast()
	wow.advance(1)
	no(Line():IsShown(), "a cast with nothing taken")
	clean()
end)

test("another's cast and another power's drop don't count", function()
	Login()
	wow.fire("UNIT_SPELLCAST_SUCCEEDED", "target", "Cast-2", 133)
	Drop()
	wow.advance(0.5)
	no(Line():IsShown(), "the target's cast")
	wow.advance(1)
	wow.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3", 133)
	wow.player.power = wow.player.power - 10
	wow.fire("UNIT_POWER_UPDATE", "player", "ENERGY")
	wow.advance(0.5)
	no(Line():IsShown(), "another power")
	clean()
end)

test("the mana full again before the five seconds: the line goes", function()
	Login()
	Cast()
	Drop()
	wow.advance(1)
	ok(Shown())
	wow.player.power = 1000
	wow.advance(1)
	no(Shown())
	clean()
end)

test("the bar showing no mana (a bear): no line; a power type that can't be read is taken as mana", function()
	Login()
	wow.player.powerType = 1
	Cast()
	Drop()
	wow.advance(0.5)
	no(Shown(), "rage on the bar")
	wow.player.powerType = 0
	wow.advance(0.5)
	ok(Shown(), "mana again, within the five seconds")
	UnitPowerType = function() return wow.secret(1) end
	wow.advance(0.2)
	ok(Shown(), "unknown: mana")
	clean()
end)

test("the mana hidden in a fight: the spell's own cost tells", function()
	Login()
	UnitPower = function() return wow.secret(700) end
	UnitPowerMax = function() return wow.secret(1000) end
	wow.secretFight(true)
	wow.fire("UNIT_POWER_UPDATE", "player", "MANA")
	costs[133] = {}
	Cast()
	wow.advance(0.5)
	no(Line():IsShown(), "a spell costing no mana")
	costs[133] = { { type = 0, cost = 30 } }
	Cast()
	wow.advance(0.5)
	ok(Shown(), "a spell costing mana")
	Cast(wow.secret(133))
	wow.advance(0.2)
	wow.secretFight(false)
	clean()
end)

test("from your portrait's rim, where one is shown; from the bar's start without", function()
	Login()
	Cast()
	Drop()
	wow.advance(0.3)
	local line = Line()
	eq({ line:GetPoint(1) }, { "TOPLEFT", PlayerFrame.manabar, "BOTTOMLEFT", 0, 0 }, "no portrait")
	local portrait = PlayerFrame:CreateTexture()
	-- (beside the bar, its middle level with the line: in the stub's layout, the bar's bottom is 60 up)
	portrait:SetPoint("TOPLEFT", PlayerFrame, "TOPLEFT", 0, -64)
	portrait:SetSize(48, 48)
	ns.PlayerPortrait = function() return portrait end
	wow.advance(0.2)
	local _, _, _, x = line:GetPoint(1)
	near(x, -(160 - (124 + math.sqrt(25 ^ 2 - 1))), 0.5, "reaching back to the portrait's rim")
	clean()
end)

test("manaRegen off: no line, and the one shown goes at once", function()
	Login()
	Cast()
	Drop()
	wow.advance(0.3)
	ok(Shown())
	ns.db.manaRegen = false
	ns.Refresh()
	no(Line():IsShown())
	Cast()
	Drop()
	wow.advance(0.3)
	no(Line():IsShown(), "off: not started")
	clean()
end)

test("no power bar at login: found on entering the world", function()
	local bar = PlayerFrame.manabar
	PlayerFrame.manabar = nil
	wow.login({ units = false })
	PlayerFrame.manabar = bar
	wow.fire("PLAYER_ENTERING_WORLD", false, false)
	ok(Line(), "made then")
	clean()
end)

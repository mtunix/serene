-- BarCooldowns.lua: a button's cooldown in its bar's look (Classic the game's sweep, Glass a gold line along the
-- icon's foot, Round the ring darkened and given back), its numbers, and the global cooldown left off every button
-- and drawn once as a line under Action Bar 1. Nothing timed is read: the game's duration objects are handed on.

-- (the newer action calls: Actions.lua and BarCooldowns.lua read C_ActionBar once, as they load)
local running = {} -- slot -> its own cooldown (a duration object), the global one left out
local lost = {}    -- slot -> a loss of control shown in its cooldown's place
C_ActionBar = {
	GetActionCooldownDuration = function(slot) return running[slot] or wow.duration(0) end,
	GetActionLossOfControlCooldownInfo = function(slot) return { shouldReplaceNormalCooldown = lost[slot] or false } end,
}
-- (the global cooldown: the game's own spell for it, active while it runs)
local GCD = 61304
local gcd -- its duration object while it runs
local cooldown = C_Spell.GetSpellCooldown
C_Spell.GetSpellCooldown = function(id)
	if id == GCD then
		local on = gcd ~= nil and not gcd.IsZero()
		return { startTime = 0, duration = on and 1.5 or 0, isEnabled = true, isActive = on, modRate = 1 }
	end
	return cooldown(id)
end
C_Spell.GetSpellCooldownDuration = function(id) if id == GCD then return gcd end end
-- (the game's own update of a button's cooldown, which Serene hooks)
function ActionButton_UpdateCooldown(button) end
function ActionButton_UpdateCooldownNumberHidden(button) end

local ns = wow.load({ "Core.lua", "Actions.lua", "ActionBars.lua", "BarCooldowns.lua" })

wow.spells[133] = { name = "Fireball", known = true }
wow.spells[122] = { name = "Frost Nova", known = true }
wow.put(1, "spell", 133)
wow.put(2, "spell", 122)

local MEDIA = "Interface\\AddOns\\Serene\\Media\\"

local function Login(saved)
	wow.login(saved or {})
	wow.advance(0.5)
end

local function Look(button) return wow.state(button.cooldown) end

-- (the gold line along a button's icon: a status bar of Serene's on the button)
local function Line(button)
	for _, child in ipairs({ button:GetChildren() }) do
		if child:GetObjectType() == "StatusBar" and child.track then return child end
	end
end

-- (a cooldown starting on slot 1: the game updates the button)
local function Start(slot, seconds)
	running[slot] = wow.duration(seconds)
	ActionButton_UpdateCooldown(_G["ActionButton" .. slot])
	wow.fire("ACTIONBAR_UPDATE_COOLDOWN")
	wow.advance(0.2)
end

test("Classic with the look's own: the game's sweep, left to the game", function()
	Login({ barStyle = "classic" })
	local look = Look(ActionButton1)
	eq(look.swipeTexture, nil, "its texture the game's")
	eq(look.swipeColor, nil, "its colour the game's")
	eq(Line(ActionButton1), nil, "no line")
	clean()
end)

test("Glass: no sweep, a gold line along the icon's foot while the cooldown runs", function()
	Login({ barStyle = "glass" })
	local look = Look(ActionButton1)
	eq(look.drawSwipe, false, "no sweep")
	local line = ok(Line(ActionButton1), "a line made")
	no(line:IsShown(), "ready: no line")
	Start(1, 30)
	ok(line:IsShown(), "running: the line")
	eq(wow.state(line).timer[1], running[1], "timed on the slot's own cooldown, handed on as it is")
	eq(wow.state(line).timer[3], Enum.StatusBarTimerDirection.ElapsedTime, "filling with the time gone")
	eq((select(2, line:GetPoint(1))), ActionButton1.icon, "along the icon")
	eq((line:GetPoint(1)), "BOTTOMLEFT")
	wow.advance(30)
	no(line:IsShown(), "ready again: gone, without an event")
	clean()
end)

test("Round: the ring darkened over the rim, the gold given back as it runs", function()
	Login({ barStyle = "round" })
	local look = Look(ActionButton1)
	eq(look.swipeTexture, MEDIA .. "Ring")
	eq(look.circular, true)
	eq(look.drawSwipe, true)
	eq(look.drawBling, false)
	eq({ look.swipeColor[1], look.swipeColor[2], look.swipeColor[3] }, { ns.INK[1], ns.INK[2], ns.INK[3] }, "in the glass's dark")
	local _, to, _, x, y = ActionButton1.cooldown:GetPoint(1)
	eq(to, ActionButton1.icon)
	ok(x < 0 and y > 0, "over the rim, outside the icon")
	eq(Line(ActionButton1), nil, "no line")
	clean()
end)

test("barCooldown: the sweep, the line or nothing on every look; a ring only on a round icon", function()
	Login({ barStyle = "glass", barCooldown = "sweep" })
	eq(Look(ActionButton1).drawSwipe, true, "sweep on Glass")
	eq(Look(ActionButton1).swipeTexture, "Interface\\Buttons\\WHITE8X8", "square on a square icon")
	ns.db.barCooldown = "none"
	ns.Refresh()
	eq(Look(ActionButton1).drawSwipe, false, "none: no sweep")
	Start(1, 30)
	local line = Line(ActionButton1)
	ok(not line or not line:IsShown(), "none: no line")
	ns.db.barStyle, ns.db.barCooldown = "classic", "ring"
	ns.Refresh()
	eq(Look(ActionButton1).drawSwipe, true, "a ring asked on Classic: the sweep")
	eq(Look(ActionButton1).circular, false)
	ns.db.barStyle, ns.db.barCooldown = "round", "sweep"
	ns.Refresh()
	eq(Look(ActionButton1).swipeTexture, MEDIA .. "AuraDisc", "the sweep round on a round icon")
	eq(Look(ActionButton1).circular, true)
	clean()
end)

test("the pet's and the stances' buttons have no slot to time a line: the sweep", function()
	Login({ barStyle = "glass", barCooldown = "line" })
	eq(Look(PetActionButton1).drawSwipe, true, "the pet's")
	eq(Line(PetActionButton1), nil)
	eq(Look(ActionButton1).drawSwipe, false, "an action button's line")
	clean()
end)

test("the game painting its sweep again is painted back a frame later", function()
	Login({ barStyle = "round" })
	ActionButton1.cooldown:SetSwipeColor(1, 1, 1, 1)
	ActionButton1.cooldown:SetSwipeTexture("game")
	wow.advance(0.1)
	eq(Look(ActionButton1).swipeTexture, MEDIA .. "Ring")
	eq(Look(ActionButton1).swipeColor[1], ns.INK[1])
	clean()
end)

test("barCooldownText: the game's setting, always, never", function()
	Login({ barCooldownText = "game", barStyle = "glass" })
	eq(Look(ActionButton1).hideNumbers, false, "the game's setting on")
	wow.cvars.countdownForCooldowns = "0"
	ns.Refresh()
	eq(Look(ActionButton1).hideNumbers, true, "the game's setting off")
	ns.db.barCooldownText = "always"
	ns.Refresh()
	eq(Look(ActionButton1).hideNumbers, false, "always")
	ns.db.barCooldownText = "never"
	ns.Refresh()
	eq(Look(ActionButton1).hideNumbers, true, "never")
	ActionButton_UpdateCooldownNumberHidden(ActionButton1)
	eq(Look(ActionButton1).hideNumbers, true, "the game's own word followed by Serene's")
	clean()
end)

test("barCooldownText soon: the numbers only in the last 3 seconds, sampled by the game", function()
	Login({ barCooldownText = "soon", barStyle = "glass" })
	eq(Look(ActionButton1).hideNumbers, false)
	local text = ActionButton1.cooldown:GetCountdownFontString()
	Start(1, 10)
	wow.advance(0.2)
	eq(text:GetAlpha(), 0, "10 s left: hidden")
	wow.advance(7.5)
	eq(text:GetAlpha(), 1, "2 s left: shown")
	ns.db.barCooldownText = "always"
	ns.Refresh()
	eq(text:GetAlpha(), 1, "always: shown whatever is left")
	clean()
end)

test("the global cooldown left off the buttons, timed on what the game gives without it", function()
	Login({ barStyle = "classic", barGcd = true })
	running[1] = wow.duration(8)
	ActionButton_UpdateCooldown(ActionButton1)
	eq(Look(ActionButton1).durationObject, running[1], "set again from the slot's own cooldown")
	lost[2] = true
	running[2] = wow.duration(8)
	ActionButton_UpdateCooldown(ActionButton2)
	eq(Look(ActionButton2).durationObject, nil, "a loss of control: the game's")
	clean()
end)

test("barGcd off: the buttons keep the game's cooldown", function()
	Login({ barStyle = "classic", barGcd = false })
	running[1] = wow.duration(8)
	ActionButton_UpdateCooldown(ActionButton1)
	eq(Look(ActionButton1).durationObject, nil)
	clean()
end)

test("the global cooldown line: under Action Bar 1, faded with it, shown while it runs", function()
	Login({ barGcd = true })
	local bar = ok(SereneGlobalCooldown, "made")
	eq(bar:GetParent(), MainMenuBar, "on the main bar, so it fades with it")
	eq({ bar:GetPoint(1) }, { "TOPLEFT", ActionButton1, "BOTTOMLEFT", 0, select(5, bar:GetPoint(1)) })
	ok(select(5, bar:GetPoint(1)) < 0, "under it")
	eq((select(2, bar:GetPoint(2))), ActionButton12, "as wide as the bar")
	eq(bar:GetAlpha(), 0, "nothing running")
	gcd = wow.duration(1.5)
	wow.fire("SPELL_UPDATE_COOLDOWN")
	wow.advance(0.3)
	eq(bar:GetAlpha(), 1, "the global cooldown running")
	eq(wow.state(bar).timer[1], gcd, "timed on its duration")
	wow.advance(1.5)
	eq(bar:GetAlpha(), 0, "over, without an event")
	ns.db.barGcd = false
	gcd = wow.duration(1.5)
	ns.Refresh()
	wow.advance(0.3)
	eq(bar:GetAlpha(), 0, "switched off")
	clean()
end)

test("a new look waits for the fight's end", function()
	Login({ barStyle = "glass", barCooldown = "style" })
	wow.fight(true)
	ns.db.barCooldown = "sweep"
	ns.Refresh()
	eq(Look(ActionButton1).drawSwipe, false, "in the fight: as it was")
	wow.fight(false)
	wow.advance(0.2)
	eq(Look(ActionButton1).drawSwipe, true, "after it")
	clean()
end)

test("in a fight with secrets: the durations handed on unread, the line hidden on what can't be told", function()
	Login({ barStyle = "glass", barCooldownText = "soon", barGcd = true })
	local line = Line(ActionButton1)
	wow.secretFight(true)
	Start(1, 2)
	no(line:IsShown(), "unknown never shows a cooldown")
	ok(wow.isSecret(Look(ActionButton1).durationObject.IsZero()), "the button's cooldown set from the hidden one")
	local alpha = ActionButton1.cooldown:GetCountdownFontString():GetAlpha()
	ok(wow.isSecret(alpha), "the numbers' alpha handed on secret")
	eq(wow.reveal(alpha), 1, "2 s left: the game shows them")
	gcd = wow.duration(1.5)
	wow.fire("SPELL_UPDATE_COOLDOWN")
	wow.advance(2)
	wow.secretFight(false)
	clean()
end)

test("Serene's action bars off: nothing of this", function()
	Login({ actionBars = false })
	eq(SereneGlobalCooldown, nil, "no global cooldown line")
	eq(Look(ActionButton1).swipeTexture, nil, "the game's sweep untouched")
	running[1] = wow.duration(8)
	ActionButton_UpdateCooldown(ActionButton1)
	eq(Look(ActionButton1).durationObject, nil, "the game's cooldown kept")
	clean()
end)

test("/serene debug's line for the cooldowns runs", function()
	Login({ barStyle = "round" })
	ns.CooldownsDebug()
	ok(said("cooldowns: style"))
	clean()
end)

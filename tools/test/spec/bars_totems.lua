-- Totems.lua: the shaman's totem bar in the bars' look, each element's button telling whether its totem stands and how
-- long it has left; the pickers on glass, opened by resting the mouse; the game's row of standing totems put away;
-- Ranks.lua choosing a new totem rank on the bar the game's way.

dofile(wow.root .. "/tools/test/spec/lib/actions_world.lua")

-- The game's totem bar as this client builds it (MultiCastActionBarFrame.xml): four element buttons over twelve
-- totem buttons, three pages of four, each button's id its page's offset plus its element's totem slot.
local EARTH, FIRE, WATER, AIR = 2, 1, 3, 4
local ORDER = { EARTH, FIRE, WATER, AIR } -- (the game's order for a shaman: SHAMAN_TOTEM_PRIORITIES)
local bar = CreateFrame("Frame", "MultiCastActionBarFrame", UIParent)
bar.currentPage, bar.numActiveSlots = 1, 4
local fly = CreateFrame("Frame", "MultiCastFlyoutFrame", bar)
fly.top, fly.middle, fly.buttons = fly:CreateTexture(), fly:CreateTexture(), {}
fly:Hide()
CreateFrame("Button", "MultiCastFlyoutFrameCloseButton", fly):SetSize(28, 18)
CreateFrame("Button", "MultiCastFlyoutFrameOpenButton", bar)
local call = CreateFrame("CheckButton", "MultiCastSummonSpellButton", bar, "SecureFrameTemplate")
call.icon = call:CreateTexture("MultiCastSummonSpellButtonIcon")
call.flyoutButton = CreateFrame("Button", nil, call)
for index = 1, 4 do
	local element = CreateFrame("CheckButton", "MultiCastSlotButton" .. index, bar)
	element:SetSize(30, 30)
	element:SetID(ORDER[index])
	element.background, element.overlayTex = element:CreateTexture(), element:CreateTexture()
end
for index = 1, 12 do
	local page, place = math.ceil(index / 4), (index - 1) % 4 + 1
	local b = CreateFrame("CheckButton", "MultiCastActionButton" .. index, bar, "SecureActionButtonTemplate")
	b:SetSize(30, 30)
	b:SetID((page - 1) * 4 + ORDER[place])
	b.buttonType = "MULTICASTACTIONBUTTON"
	b.icon = b:CreateTexture("MultiCastActionButton" .. index .. "Icon")
	b.HotKey = b:CreateFontString("MultiCastActionButton" .. index .. "HotKey")
	b.cooldown = CreateFrame("Cooldown", nil, b)
	b.overlayTex = b:CreateTexture()
	b.action = 132 + b:GetID()
	if page == 1 then _G["MultiCastSlotButton" .. place].actionButton = b else b:Hide() end
end
CreateFrame("Frame", "TotemFrame", UIParent)

-- Totems standing: element -> { left = seconds left }, read back secret in a secret fight.
wow.totems = {}
local secretTotems = false
function GetTotemInfo(element)
	local have = wow.totems[element] ~= nil
	if secretTotems then return wow.secret(have) end
	return have
end
-- (the game's duration object: its time left sampled through a curve, never read by the addon)
function GetTotemDuration(element)
	return {
		HasSecretValues = function() return secretTotems end,
		EvaluateRemainingDuration = function(_, curve)
			local t = wow.totems[element] -- (live, as the game's own: the time left now)
			local left = t and t.left or 0
			local points = wow.state(curve).points
			local value = 0
			for _, point in ipairs(points) do if left >= point[1] then value = point[2] end end
			return secretTotems and wow.secret(value) or value
		end,
	}
end
C_CurveUtil.CreateCurve = function()
	local c = wow.NewWidget("Frame")
	wow.state(c).points = {}
	function c:AddPoint(x, y) table.insert(wow.state(self).points, { x, y }) end
	return c
end

-- The game's pickers: an element's totems, or Call's pages.
function MultiCastFlyoutFrame_ToggleFlyout(self, kind, parent)
	self.type, self.parent = kind, parent
	if not self.buttons[1] then
		for index = 1, 3 do
			local b = CreateFrame("CheckButton", "MultiCastFlyoutButton" .. index, self)
			b:SetSize(24, 24)
			b.icon = b:CreateTexture()
			self.buttons[index] = b
		end
	end
	self.buttons[1].spellId, self.buttons[2].spellId, self.buttons[3].spellId = 0, 8075, 8071
	self:Show()
end
function MultiCastFlyoutFrame_Hide(self) self:Hide() end
wow.multiCast = {}
function SetMultiCastSpell(slot, id)
	table.insert(wow.multiCast, { slot, id })
	wow.actions[slot] = { kind = "spell", id = id }
end

local ns = wow.load({ "Core.lua", "Actions.lua", "ActionBars.lua", "Ranks.lua", "Totems.lua" })
local A = ns.Actions
local EARTH_SLOT = 132 + EARTH -- (MultiCastActionButton1: earth on the first page)

local function Shaman(saved)
	wow.player.class, wow.player.classFile = "Shaman", "SHAMAN"
	wow.login(saved or {})
	wow.advance(0.2)
end

local function Near(a, b) return math.abs(a - b) < 0.01 end

-- The bar's buttons ----------------------------------------------------------------------------------------------------

test("the twelve element buttons are the totem bar's, each with its slot; Call is on the bar with no slot", function()
	Shaman()
	eq(A.BarOf(MultiCastActionButton1), "totem")
	eq(A.Slot(MultiCastActionButton1), EARTH_SLOT)
	eq(A.Slot(MultiCastActionButton6), 132 + 4 + FIRE, "the second page's fire")
	eq(A.BarOf(MultiCastSummonSpellButton), "totem")
	eq(A.Slot(MultiCastSummonSpellButton), nil)
	clean()
end)

test("Glass: each element's own colour on its line, the game's coloured frames away, faint sockets instead", function()
	Shaman({ barStyle = "glass" })
	local earth, fire = ns.TotemTint(MultiCastActionButton1), ns.TotemTint(MultiCastActionButton2)
	ok(earth and fire and earth[1] ~= fire[1], "a colour per element")
	eq(ns.TotemTint(MultiCastSummonSpellButton), nil, "Call keeps the gold")
	eq(MultiCastActionButton1.overlayTex:GetAlpha(), 0)
	eq(MultiCastSlotButton1.background:GetAlpha(), 0, "the game's grey totem")
	eq(MultiCastSlotButton1.overlayTex:GetAlpha(), 0)
	clean()
end)

test("Classic keeps the game's coloured frames and grey totems", function()
	Shaman({ barStyle = "classic" })
	eq(MultiCastActionButton1.overlayTex:GetAlpha(), 1)
	eq(MultiCastSlotButton1.background:GetAlpha(), 1)
	clean()
end)

test("a totem standing: its line shown, no veil; none standing: veiled, no line", function()
	wow.put(EARTH_SLOT, "spell", 8075)
	Shaman({ barStyle = "glass" })
	local p = ns.TotemParts(MultiCastActionButton1)
	eq(p.line.track:GetAlpha(), 0, "nothing standing yet")
	eq(p.veil:GetAlpha(), 1)
	wow.totems[EARTH] = { left = 100 }
	wow.fire("PLAYER_TOTEM_UPDATE", EARTH)
	wow.advance(0.1)
	eq(p.line.track:GetAlpha(), 1)
	eq(p.fill:GetAlpha(), 1, "the line's fill too")
	eq(p.veil:GetAlpha(), 0)
	wow.totems[EARTH] = nil
	wow.fire("PLAYER_TOTEM_UPDATE", EARTH)
	wow.advance(0.1)
	eq(p.line.track:GetAlpha(), 0)
	eq(p.veil:GetAlpha(), 1)
	clean()
end)

test("Round: the time left drains round the ring, no line across the icon", function()
	wow.put(EARTH_SLOT, "spell", 8075)
	wow.totems[EARTH] = { left = 100 }
	Shaman({ barStyle = "round" })
	local p = ns.TotemParts(MultiCastActionButton1)
	eq(p.line.track:GetAlpha(), 0)
	eq(p.fill:GetAlpha(), 0)
	ok(#wow.calls(p.arc, "SetCooldownFromDurationObject") > 0)
	clean()
end)

test("nothing chosen for an element: neither veil nor line over its empty socket", function()
	Shaman({ barStyle = "glass" })
	local p = ns.TotemParts(MultiCastActionButton3)
	eq(p.veil:GetAlpha(), 0)
	eq(p.line.track:GetAlpha(), 0)
	clean()
end)

test("a totem's last seconds: a faint glow, sampled from its time left", function()
	wow.put(EARTH_SLOT, "spell", 8075)
	wow.totems[EARTH] = { left = 60 }
	Shaman({ barStyle = "glass" })
	local p = ns.TotemParts(MultiCastActionButton1)
	wow.advance(0.2)
	eq(p.glow.texture:GetAlpha(), 0, "a minute left")
	wow.totems[EARTH].left = 6
	wow.advance(0.2)
	ok(Near(p.glow.texture:GetAlpha(), 0.4), "six seconds left")
	clean()
end)

test("in a fight with the totems secret: handed to the game as they come, no error", function()
	wow.put(EARTH_SLOT, "spell", 8075)
	Shaman({ barStyle = "round" })
	local p = ns.TotemParts(MultiCastActionButton1)
	secretTotems = true
	wow.secretFight(true)
	wow.totems[EARTH] = { left = 5 }
	wow.fire("PLAYER_TOTEM_UPDATE", EARTH)
	wow.advance(0.3)
	eq(p.veil:GetAlpha(), 0)
	ok(#wow.calls(p.arc, "SetCooldownFromDurationObject") > 0, "the ring's arc timed")
	ok(Near(wow.reveal(p.glow.texture:GetAlpha()), 0.4), "the glow's strength handed on secret")
	secretTotems = false
	wow.secretFight(false)
	clean()
end)

test("the game's row of standing totems under the portrait is put away", function()
	Shaman()
	eq(TotemFrame:GetAlpha(), 0)
	clean()
end)

-- The pickers ----------------------------------------------------------------------------------------------------------

test("resting the mouse on an element opens its picker; leaving closes it again", function()
	wow.put(EARTH_SLOT, "spell", 8075)
	Shaman({ barStyle = "glass" })
	wow.hover(MultiCastActionButton1)
	wow.advance(0.2)
	no(MultiCastFlyoutFrame:IsShown(), "not yet")
	wow.advance(0.4)
	ok(MultiCastFlyoutFrame:IsShown(), "open")
	eq(MultiCastFlyoutFrame.parent, MultiCastSlotButton1, "the element's own picker")
	eq(MultiCastFlyoutFrame.type, "slot")
	wow.hover(nil)
	wow.advance(1)
	no(MultiCastFlyoutFrame:IsShown(), "closed once the mouse left")
	clean()
end)

test("the picker's totems each on their own, spaced apart, the current choice's line in gold", function()
	wow.put(EARTH_SLOT, "spell", 8075)
	Shaman({ barStyle = "glass" })
	wow.hover(MultiCastActionButton1)
	wow.advance(0.6)
	eq(MultiCastFlyoutFrame.top:GetAlpha(), 0, "the game's pane away")
	eq(MultiCastFlyoutFrame.middle:GetAlpha(), 0)
	-- (the colour of a totem's hairline: on the frame Serene hangs round its mat)
	local function Line(button)
		for _, child in ipairs({ button:GetChildren() }) do
			for _, region in ipairs({ child:GetRegions() }) do
				local c = wow.state(region).color
				if c then return c end
			end
		end
	end
	local gold, plain = Line(MultiCastFlyoutFrame.buttons[2]), Line(MultiCastFlyoutFrame.buttons[3])
	ok(gold and plain and gold[1] ~= plain[1], "the current one marked apart")
	local _, below, _, _, gap = MultiCastFlyoutFrame.buttons[2]:GetPoint(1)
	eq(below, MultiCastFlyoutFrame.buttons[1], "on the one below")
	eq(gap, 8, "with room between")
	eq(MultiCastFlyoutFrame:GetHeight(), 3 * (24 + 8) + 2 + 18, "as tall as its totems need")
	clean()
end)

test("Round: the picker's totems round as the bar's, glass's square again on Glass", function()
	wow.put(EARTH_SLOT, "spell", 8075)
	Shaman({ barStyle = "round" })
	wow.hover(MultiCastActionButton1)
	wow.advance(0.6)
	local icon = MultiCastFlyoutFrame.buttons[2].icon
	eq(icon:GetNumMaskTextures(), 1, "a disc on the icon")
	ns.db.barStyle = "glass"
	ns.Refresh()
	eq(icon:GetNumMaskTextures(), 0, "square on Glass")
	clean()
end)

test("in a fight no picker opens by itself", function()
	Shaman()
	wow.fight(true)
	wow.hover(MultiCastActionButton1)
	wow.advance(1)
	no(MultiCastFlyoutFrame:IsShown())
	wow.fight(false)
	clean()
end)

test("Call's pages open the same way", function()
	Shaman()
	wow.hover(MultiCastSummonSpellButton)
	wow.advance(0.6)
	ok(MultiCastFlyoutFrame:IsShown())
	eq(MultiCastFlyoutFrame.type, "page")
	clean()
end)

-- Ranks, and other classes -------------------------------------------------------------------------------------------

test("a new totem rank is chosen on the totem bar the game's way, on every page", function()
	wow.book = { { id = 8075, name = "Strength of Earth Totem" } }
	wow.spells[8075] = { name = "Strength of Earth Totem", known = true }
	wow.spells[8160] = { name = "Strength of Earth Totem", known = true }
	wow.put(EARTH_SLOT, "spell", 8075)
	wow.put(EARTH_SLOT + 4, "spell", 8075) -- (the second page)
	Shaman()
	wow.advance(4)
	wow.book = { { id = 8160, name = "Strength of Earth Totem" } }
	wow.fire("LEARNED_SPELL_IN_TAB", 8160, 1)
	wow.advance(1)
	eq(wow.actions[EARTH_SLOT].id, 8160)
	eq(wow.actions[EARTH_SLOT + 4].id, 8160)
	eq(#wow.multiCast, 2, "through SetMultiCastSpell")
	clean()
end)

test("not a shaman: the bar and the row left to the game", function()
	wow.login({ barStyle = "glass" })
	wow.advance(0.2)
	eq(ns.TotemTint(MultiCastActionButton1), nil)
	eq(TotemFrame:GetAlpha(), 1)
	eq(ns.TotemParts(MultiCastActionButton1), nil)
	clean()
end)

test("off: the bar left to the game", function()
	Shaman({ barStyle = "glass", barTotems = false })
	eq(ns.TotemTint(MultiCastActionButton1), nil)
	eq(TotemFrame:GetAlpha(), 1)
	clean()
end)

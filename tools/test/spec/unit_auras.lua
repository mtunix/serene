-- UnitAuras.lua: the target's and focus's auras on Serene's own aura containers, above each card: your debuffs on it,
-- then the others' debuffs, then its buffs. The stub's containers fill nothing themselves; they record what Serene asks
-- of them (groups, filters, unit), and a test makes icons the way the game would, through a group's initializeFrame.

-- (the game's own holder of the target's icons, where this client keeps it; the focus has none found)
TargetFrame.name = TargetFrame:CreateFontString()
TargetFrame.name:SetPoint("TOPLEFT", TargetFrame, "TOPLEFT", 30, -10)
TargetFrame.TargetFrameContent = CreateFrame("Frame", nil, TargetFrame)
TargetFrame.TargetFrameContent.TargetFrameContentContextual = CreateFrame("Frame", nil, TargetFrame.TargetFrameContent)
local holder = CreateFrame("Frame", nil, TargetFrame.TargetFrameContent.TargetFrameContentContextual)
TargetFrame.TargetFrameContent.TargetFrameContentContextual.Auras = holder

-- (a client refusing a filter: its containers' AddAuraGroup errors on it)
local refused
local create = CreateFrame
CreateFrame = function(kind, ...)
	local frame = create(kind, ...)
	if kind == "AuraContainer" then
		local add = frame.AddAuraGroup
		frame.AddAuraGroup = function(self, key, filter, ...)
			if refused and filter:find(refused, 1, true) then error("unknown filter " .. filter) end
			return add(self, key, filter, ...)
		end
	end
	return frame
end

local ns = wow.load({ "Core.lua", "Auras.lua", "AuraFrame.lua", "UnitAuras.lua" })

local MEDIA = "Interface\\AddOns\\Serene\\Media\\"

local function Login(saved)
	wow.login(saved or {})
	wow.advance(0.2)
end

-- Each group the container was given: key -> { filter, opts }, and their order.
local function Groups(container)
	local by, order = {}, {}
	for _, call in ipairs(wow.calls(container, "AddAuraGroup")) do
		by[call[2]] = { filter = call[3], opts = call[4] }
		order[#order + 1] = call[2]
	end
	return by, order
end

-- Icons of a group, made as the game makes them when auras arrive.
local function Make(container, key, n)
	local maker = Groups(container)[key].opts.initializeFrame
	local list = {}
	for index = 1, n or 1 do
		local button = CreateFrame("Button", nil, container)
		maker(button)
		list[index] = button
	end
	return list
end

-- (what the icon handed the game as its picture, and the ring the game colours by the debuff's kind)
local function Picture(button) return wow.calls(button, "SetIcon")[1][2] end
local function Rings(button) return wow.calls(button, "AddDispelTypeTexture") end

test("one container above each card, the target's and the focus's, each set to its unit", function()
	Login()
	ok(SereneTargetAuras, "the target's")
	ok(SereneFocusAuras, "the focus's")
	eq(SereneTargetAuras:GetParent(), TargetFrame)
	eq(SereneFocusAuras:GetParent(), FocusFrame)
	ok(SereneTargetAuras.sereneOwn, "marked Serene's: Auras.lua leaves its icons alone")
	eq(wow.calls(SereneTargetAuras, "SetUnit")[1][2], "target")
	eq(wow.calls(SereneFocusAuras, "SetUnit")[1][2], "focus")
	eq(SereneTargetAuras:IsEnabled(), true, "switched on")
	clean()
end)

test("three groups: your debuffs on it, the others' debuffs, its buffs", function()
	Login()
	local groups, order = Groups(SereneTargetAuras)
	eq(order, { "mine", "debuffs", "buffs" })
	eq(groups.mine.filter, "HARMFUL|PLAYER|INCLUDE_NAME_PLATE_ONLY")
	eq(groups.debuffs.filter, "HARMFUL|!PLAYER|INCLUDE_NAME_PLATE_ONLY")
	eq(groups.buffs.filter, "HELPFUL")
	eq({ groups.mine.opts.maxFrameCount, groups.debuffs.opts.maxFrameCount, groups.buffs.opts.maxFrameCount },
		{ 16, 16, 32 }, "as many as the game shows")
	eq({ groups.mine.opts.layout.layoutIndex, groups.debuffs.opts.layout.layoutIndex, groups.buffs.opts.layout.layoutIndex },
		{ 1, 2, 3 })
	eq(Groups(SereneFocusAuras).debuffs.filter, groups.debuffs.filter, "the focus's the same")
	clean()
end)

test("a client refusing !PLAYER: every debuff in the second group (yours then twice)", function()
	refused = "!PLAYER"
	Login()
	local groups, order = Groups(SereneTargetAuras)
	eq(order, { "mine", "debuffs", "buffs" })
	eq(groups.debuffs.filter, "HARMFUL|INCLUDE_NAME_PLATE_ONLY")
	clean()
end)

test("a group the client refuses outright: no container, the game's own icons left in sight", function()
	refused = "HELPFUL"
	Login()
	eq(SereneTargetAuras:IsShown(), false, "the half-made container put away")
	eq(holder:GetAlpha(), 1, "the game's holder untouched")
	ns.UnitAurasDebug()
	ok(said("target auras: the game's .*buffs: .*unknown filter"), "/serene debug says why")
	clean()
end)

test("above the card's name, growing right and up", function()
	Login()
	local point, to, relative, x, y = SereneTargetAuras:GetPoint(1)
	eq({ point, to, relative }, { "BOTTOMLEFT", TargetFrame.name, "TOPLEFT" })
	ok(y > 0, "above it")
	eq((SereneFocusAuras:GetPoint(1)), "BOTTOMLEFT")
	eq((select(2, SereneFocusAuras:GetPoint(1))), FocusFrame, "no name found: above the card")
	local grow = wow.calls(SereneTargetAuras, "SetFlowLayoutGrowthDirection")[1]
	eq({ grow[2], grow[3] }, { AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Up })
	clean()
end)

test("the game's own icons silenced; the focus's holder not found is left alone", function()
	Login()
	eq(holder:GetAlpha(), 0)
	eq(holder:GetScale(), 0.01, "too small to catch the mouse")
	holder:SetAlpha(1)
	eq(holder:GetAlpha(), 0, "again when the game shows it")
	clean()
end)

test("a new target or focus: its container asked to start over", function()
	Login()
	eq(#wow.calls(SereneTargetAuras, "UpdateAllAuras"), 0)
	wow.fire("PLAYER_TARGET_CHANGED")
	eq(#wow.calls(SereneTargetAuras, "UpdateAllAuras"), 1, "the target's")
	eq(#wow.calls(SereneFocusAuras, "UpdateAllAuras"), 0, "not the focus's")
	wow.fire("PLAYER_FOCUS_CHANGED")
	eq(#wow.calls(SereneFocusAuras, "UpdateAllAuras"), 1, "the focus's")
	clean()
end)

test("each icon: your debuffs larger, round, its picture and count handed to the game, darkened by its swirl", function()
	Login()
	local mine, other, buff = Make(SereneTargetAuras, "mine")[1], Make(SereneTargetAuras, "debuffs")[1],
		Make(SereneTargetAuras, "buffs")[1]
	local px = ns.Pixel(mine)
	near(mine:GetWidth(), 23 + 2 * px, 0.01, "yours: 23 and its ring")
	near(other:GetWidth(), 18 + 2 * px, 0.01, "others': 18")
	near(buff:GetWidth(), 18 + 2 * px, 0.01)
	ok(Picture(mine), "its picture handed over")
	eq(#wow.calls(mine, "SetApplicationCount"), 1, "its count")
	eq(wow.state(Picture(mine)).masks[1] ~= nil, true, "round")
	eq(#wow.calls(mine, "SetDurationCooldown"), 1, "the game's swirl darkens what has passed")
	eq(#Rings(mine), 1, "a debuff's ring coloured by its kind, by the game")
	eq(#Rings(other), 1)
	eq(#Rings(buff), 0, "a buff's ring stays gold")
	clean()
end)

test("the look changed: every icon laid out again; in a fight, once it is over", function()
	Login()
	local icon = Make(SereneTargetAuras, "debuffs")[1]
	local picture = Picture(icon)
	ns.db.auraShape = "square"
	ns.Refresh()
	eq(#wow.state(picture).masks, 0, "square now")
	ns.db.auraShape = "round"
	wow.fight(true)
	ns.Refresh()
	eq(#wow.state(picture).masks, 0, "in the fight: as it was")
	wow.fight(false)
	eq(#wow.state(picture).masks, 1, "the fight over: round again")
	clean()
end)

test("no rings (auraRing none): a debuff's ring not handed to the game", function()
	Login({ auraRing = "none" })
	local icon = Make(SereneTargetAuras, "mine")[1]
	eq(#Rings(icon), 0)
	eq(icon:GetWidth(), 23, "no room for one")
	clean()
end)

test("auraUnits or auras off: no containers, the game's icons left", function()
	Login({ auraUnits = false })
	eq(SereneTargetAuras, nil)
	eq(holder:GetAlpha(), 1)
	ns.UnitAurasDebug()
	ok(said("target auras: the game's %(Serene's are off%)"))
	clean()
end)

test("in a fight with secrets: the units changing, icons made, no error", function()
	wow.units.target = { name = "Thug", enemy = true,
		debuffs = { { name = "Rend", spellId = 772, duration = 15, expirationTime = wow.now + 10, mine = true } } }
	Login()
	wow.secretFight(true)
	wow.fire("PLAYER_TARGET_CHANGED")
	wow.fire("UNIT_AURA", "target", { isFullUpdate = true })
	Make(SereneTargetAuras, "mine", 2)
	Make(SereneTargetAuras, "buffs", 1)
	wow.fire("PLAYER_FOCUS_CHANGED")
	wow.advance(0.5)
	wow.secretFight(false)
	clean()
end)

test("/serene debug's line for the target's auras runs", function()
	Login()
	Make(SereneTargetAuras, "mine", 2)
	ns.UnitAurasDebug()
	ok(said("target auras: the game's containers for focus, target; 2 icons made"))
	clean()
end)

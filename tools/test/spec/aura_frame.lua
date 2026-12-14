-- AuraFrame.lua: Serene's own frame for your buffs and debuffs, built on the game's aura containers. The stub's
-- containers fill nothing themselves; they record what Serene asks of them (its groups, their filters, which are on),
-- and a test makes icons the way the game would, through each group's initializeFrame.
-- Covered: the groups and their filters, what your class can remove, the short buffs learned out of a fight, settings
-- applied without a reload (and after a fight), the missing buffs placed beside the top row, the way Edit Mode's buff
-- frame grows followed (up, to the right, changed while Edit Mode is open), rows as wide as its box, the debuffs at
-- Edit Mode's debuff frame, the world buffs folded and spread out
-- under the mouse, a full raid's auras drawn while Edit Mode is open, the game's frames put away.

local ns = wow.load({ "Core.lua", "Auras.lua", "AuraFrame.lua" })

local GAP, SMALL_GAP = 5, 4

-- (Hints.lua's answer, stubbed: one class buff missing)
local missing = { { name = "Battle Shout", spell = 6673, icon = 132333 } }
ns.MissingClassBuffs = function() return missing end

-- (the game's buff frame holds a container of its own; the debuff frame here doesn't)
BuffFrame.AuraContainer = CreateFrame("Frame", nil, BuffFrame)
-- (Edit Mode sets which way the buff frame grows on that container, through these; its Icon Limit sizes the frame)
function BuffFrame:UpdateSystemSettingIconWrap() end
function BuffFrame:UpdateSystemSettingIconDirection() end
function BuffFrame:UpdateSystemSettingIconLimit() end

-- Each group the container was given: kind -> { filter, opts }, and their order.
local function Groups(container)
	local by, order = {}, {}
	for _, call in ipairs(wow.calls(container, "AddAuraGroup")) do
		by[call[2]] = { filter = call[3], opts = call[4] }
		order[#order + 1] = call[2]
	end
	return by, order
end

-- What was last asked of a container for a group (nil: never).
local function Last(container, method, kind)
	local found
	for _, call in ipairs(wow.calls(container, method)) do
		if call[2] == kind then found = { call[3] } end
	end
	return found and found[1]
end

-- Icons of a kind, made as the game makes them when auras arrive.
local function Make(container, kind, n)
	local maker = Groups(container)[kind].opts.initializeFrame
	local list = {}
	for index = 1, n do
		local button = CreateFrame("Button", nil, container)
		maker(button)
		list[index] = button
	end
	return list
end

-- Where the missing buffs sit: their row's right edge, from the buffs' top right.
local function GhostOffset()
	local point, relative, relativePoint, x = SereneAuraGhosts:GetPoint(1)
	eq({ point, relative, relativePoint }, { "TOPRIGHT", SereneAuras, "TOPRIGHT" }, "the missing buffs' anchor")
	return x
end

-- The groups ---------------------------------------------------------------------------------------------------------

test("buffs in four groups (kept, world, full, small), debuffs in two (removable, other)", function()
	wow.login({})
	local buffs, order = Groups(SereneAuras)
	eq(order, { "kept", "world", "full", "small" }, "buff groups")
	eq(buffs.full.filter, "HELPFUL")
	local _, debuffOrder = Groups(SereneDebuffs)
	eq(debuffOrder, { "removable", "other" }, "debuff groups")
	-- (the charges and the world shelf on the enchants' line; the short buffs and the small row each on a new one)
	no(buffs.kept.opts.layout.forceNewLine, "kept")
	no(buffs.world.opts.layout.forceNewLine, "world")
	ok(buffs.full.opts.layout.forceNewLine, "full")
	ok(buffs.small.opts.layout.forceNewLine, "small")
	clean()
end)

test("full holds what is short and not a world buff; the world shelf holds the world buffs", function()
	wow.login({ auraShort = 120 })
	local buffs = Groups(SereneAuras)
	eq(buffs.full.opts.candidateFilters.maxDuration, 120, "short: up to auraShort")
	ok(buffs.full.opts.candidateFilters.excludeSpellIDs[22888], "Rallying Cry kept out of full")
	ok(buffs.world.opts.candidateFilters.includeSpellIDs[22888], "Rallying Cry on the shelf")
	ok(buffs.world.opts.candidateFilters.includeSpellIDs[460939], "Might of Stormwind on the shelf")
	ok(buffs.world.opts.candidateFilters.includeSpellIDs[460940], "and its melee one")
	ok(buffs.small.opts.candidateFilters.excludeSpellIDs[22888], "and out of the small row")
	clean()
end)

test("Lightning Shield keeps full size, its charges in sight: in its own group, out of full and the small row", function()
	wow.login({})
	local buffs = Groups(SereneAuras)
	for _, id in ipairs({ 324, 10432 }) do -- (its first rank and its last)
		ok(buffs.kept.opts.candidateFilters.includeSpellIDs[id], "kept")
		ok(buffs.full.opts.candidateFilters.excludeSpellIDs[id], "not twice")
		ok(buffs.small.opts.candidateFilters.excludeSpellIDs[id], "never a small ring")
	end
	local kept = Make(SereneAuras, "kept", 1)[1]
	local full = Make(SereneAuras, "full", 1)[1]
	eq(kept:GetWidth(), full:GetWidth(), "as large as the short buffs")
	clean()
end)

test("with tiers and world buffs off, full holds every buff and the other groups are switched off", function()
	wow.login({ auraTiers = false, auraWorld = false })
	local buffs = Groups(SereneAuras)
	eq(buffs.full.opts.candidateFilters, {}, "full: everything")
	eq(Last(SereneAuras, "SetAuraGroupEnabled", "kept"), false, "kept off: full holds the charges too")
	eq(Last(SereneAuras, "SetAuraGroupEnabled", "small"), false, "small off")
	eq(Last(SereneAuras, "SetAuraGroupEnabled", "world"), false, "world off")
	clean()
end)

test("a warrior removes nothing: no removable group, every debuff in other", function()
	wow.login({})
	eq(Last(SereneDebuffs, "SetAuraGroupEnabled", "removable"), false, "removable off")
	eq(Groups(SereneDebuffs).other.opts.candidateFilters, {}, "other: every debuff")
	clean()
end)

test("a priest who knows Dispel Magic and Cure Disease: those kinds first, the rest after", function()
	wow.player.class, wow.player.classFile = "Priest", "PRIEST"
	wow.spells[527] = { known = true }
	wow.spells[528] = { known = true }
	wow.login({})
	local debuffs = Groups(SereneDebuffs)
	eq(debuffs.removable.opts.candidateFilters, { includeDispelTypes = { Magic = true, Disease = true } })
	eq(debuffs.other.opts.candidateFilters, { excludeDispelTypes = { Magic = true, Disease = true } })
	eq(Last(SereneDebuffs, "SetAuraGroupEnabled", "removable"), nil, "removable stays on")
	clean()
end)

test("a priest who can't remove anything yet learns it: the groups change without a reload", function()
	wow.player.class, wow.player.classFile = "Priest", "PRIEST"
	wow.login({})
	eq(Last(SereneDebuffs, "SetAuraGroupEnabled", "removable"), false, "nothing to remove at first")
	wow.spells[527] = { known = true }
	wow.fire("SPELLS_CHANGED")
	wow.advance(0.5)
	eq(Last(SereneDebuffs, "SetAuraGroupEnabled", "removable"), true, "removable on")
	eq(Last(SereneDebuffs, "SetAuraGroupCandidateFilters", "removable"), { includeDispelTypes = { Magic = true } })
	clean()
end)

-- Short buffs, learned -------------------------------------------------------------------------------------------------

test("a buff seen to be short is learned out of a fight and left out of the small row", function()
	wow.player.buffs = { { name = "Power Word: Shield", spellId = 17, duration = 30 },
		{ name = "Fortitude", spellId = 1243, duration = 1800 } }
	wow.login({})
	ok(ns.db.auraShortSpells[17], "the shield: short")
	no(ns.db.auraShortSpells[1243], "Fortitude: long")
	ok(Groups(SereneAuras).small.opts.candidateFilters.excludeSpellIDs[17], "kept out of the small row")
	clean()
end)

test("a spell that turns out long again is let go; in a fight nothing is learned", function()
	wow.player.buffs = { { name = "Shield", spellId = 17, duration = 30 } }
	wow.login({})
	wow.player.buffs = { { name = "Shield", spellId = 17, duration = 3600 } }
	wow.fire("UNIT_AURA", "player")
	wow.advance(0.5)
	no(ns.db.auraShortSpells[17], "long now")
	eq(Last(SereneAuras, "SetAuraGroupCandidateFilters", "small").excludeSpellIDs[17], nil, "the small row takes it again")
	wow.fight(true)
	wow.player.buffs = { { name = "Renew", spellId = 139, duration = 15 } }
	wow.fire("UNIT_AURA", "player")
	wow.advance(0.5)
	no(ns.db.auraShortSpells[139], "not in a fight")
	clean()
end)

test("a reload in a fight learns nothing", function()
	wow.player.buffs = { { name = "Renew", spellId = 139, duration = 15 } }
	wow.combat = true
	wow.login({})
	eq(ns.db.auraShortSpells and ns.db.auraShortSpells[139], nil)
	clean()
end)

-- Settings ---------------------------------------------------------------------------------------------------------------

test("a setting changed applies at once out of a fight, and only after it in one", function()
	wow.login({})
	ns.db.auraShort = 60
	ns.Refresh()
	eq(Last(SereneAuras, "SetAuraGroupCandidateFilters", "full").maxDuration, 60, "out of a fight")
	wow.fight(true)
	ns.db.auraShort = 90
	ns.Refresh()
	eq(Last(SereneAuras, "SetAuraGroupCandidateFilters", "full").maxDuration, 60, "waits in the fight")
	wow.fight(false)
	wow.advance(0.5)
	eq(Last(SereneAuras, "SetAuraGroupCandidateFilters", "full").maxDuration, 90, "after it")
	clean()
end)

test("icons are sized by kind: full, small, and the debuffs", function()
	wow.login({ auraSize = 30, auraSmall = 14, auraDebuffSize = 40 })
	local full, small = Make(SereneAuras, "full", 1)[1], Make(SereneAuras, "small", 1)[1]
	local other = Make(SereneDebuffs, "other", 1)[1]
	ok(full:GetWidth() >= 30 and full:GetWidth() < 32, "full: 30 and its ring")
	ok(small:GetWidth() >= 14 and small:GetWidth() < 16, "small: 14 and its ring")
	ok(other:GetWidth() >= 40 and other:GetWidth() < 42, "a debuff: 40 and its ring")
	ns.db.auraSize = 40
	ns.Refresh()
	ok(full:GetWidth() >= 40, "a new size applied to icons already made")
	clean()
end)

-- The missing buffs, beside the top row ----------------------------------------------------------------------------------

test("the missing buffs sit one gap left of the top row's icons", function()
	wow.login({})
	local full = Make(SereneAuras, "full", 3)
	ns.Refresh()
	local w = full[1]:GetWidth()
	near(GhostOffset(), -(3 * w + 2 * GAP + GAP), 0.001)
	ok(SereneAuraGhosts:IsShown(), "shown")
	eq(SereneAuraGhost1:GetAttribute("spell"), 6673, "a click casts it")
	clean()
end)

test("the top row ends where a row is full", function()
	wow.login({ auraPerRow = 3 })
	local full = Make(SereneAuras, "full", 5)
	ns.Refresh()
	local w = full[1]:GetWidth()
	near(GhostOffset(), -(3 * w + 2 * GAP + GAP), 0.001)
	clean()
end)

test("the top row is the first group shown: the small row and the world shelf start lines of their own", function()
	wow.login({})
	local full = Make(SereneAuras, "full", 2)
	Make(SereneAuras, "small", 3)
	ns.Refresh()
	near(GhostOffset(), -(2 * full[1]:GetWidth() + GAP + GAP), 0.001, "full, then small below")
	local world = Make(SereneAuras, "world", 1)
	ns.Refresh()
	near(GhostOffset(), -(world[1]:GetWidth() + GAP), 0.001, "the world shelf on top, alone")
	clean()
end)

test("Lightning Shield on the top row, the short buffs on the line below", function()
	wow.login({})
	local kept = Make(SereneAuras, "kept", 1)
	Make(SereneAuras, "full", 3)
	ns.Refresh()
	near(GhostOffset(), -(kept[1]:GetWidth() + GAP), 0.001, "the charges alone on top")
	clean()
end)

test("only small icons: the top row is theirs, with their narrower gaps", function()
	wow.login({})
	local small = Make(SereneAuras, "small", 4)
	ns.Refresh()
	near(GhostOffset(), -(4 * small[1]:GetWidth() + 3 * SMALL_GAP + GAP), 0.001)
	clean()
end)

-- Which way they grow, as Edit Mode has the game's buff frame ---------------------------------------------------------------

local function Point(frame) return { frame:GetPoint(1) } end

local function Growth(container)
	local calls = wow.calls(container, "SetFlowLayoutGrowthDirection")
	return { calls[#calls][2], calls[#calls][3] }
end

local function Grown(up, right)
	BuffFrame.AuraContainer.addIconsToTop, BuffFrame.AuraContainer.addIconsToRight = up, right
end

test("set to wrap up (over your frame): the buffs grow up from the frame's foot, the debuffs over them", function()
	Grown(true, false)
	wow.login({})
	local full = Make(SereneAuras, "full", 3)
	ns.Refresh()
	eq(Point(SereneAuras), { "BOTTOMRIGHT", BuffFrame, "BOTTOMRIGHT", -15, 0 },
		"from the buff frame's foot, short of its collapse arrow")
	eq(Growth(SereneAuras), { "Left", "Up" }, "rows added upward")
	local layout = Groups(SereneAuras).full.opts.layout
	local under = layout.elementHeight - full[1]:GetHeight()
	ok(under > 0, "room for the time in each cell")
	local pad = wow.calls(SereneAuras, "SetFlowLayoutPadding")
	near(pad[#pad][5], under, 0.001, "and under the lowest row, for its time (each icon at its cell's foot)")
	eq(Point(SereneDebuffs), { "BOTTOMRIGHT", SereneAuras, "TOPRIGHT", 0, 5 }, "the debuffs over the buffs")
	eq(Growth(SereneDebuffs), { "Left", "Up" })
	-- (the missing ones beside the lowest line, level with its icons, over their time)
	local point, relative, relativePoint, x, y = SereneAuraGhosts:GetPoint(1)
	eq({ point, relative, relativePoint }, { "TOPRIGHT", SereneAuras, "BOTTOMRIGHT" })
	near(x, -(3 * full[1]:GetWidth() + 2 * GAP + GAP), 0.001)
	near(y, under + full[1]:GetHeight(), 0.001)
	Grown(nil, nil)
	clean()
end)

test("set to grow right: from the buff frame's left corner, the missing ones right of the top row", function()
	Grown(false, true)
	wow.login({})
	local full = Make(SereneAuras, "full", 2)
	ns.Refresh()
	eq(Point(SereneAuras), { "TOPLEFT", BuffFrame, "TOPLEFT", 0, 0 }, "the arrow is on the right")
	local pad = wow.calls(SereneAuras, "SetFlowLayoutPadding")
	eq(pad[#pad][5], 0, "growing down, each time hangs in its own cell")
	eq(Growth(SereneAuras), { "Right", "Down" })
	eq(Point(SereneDebuffs), { "TOPLEFT", SereneAuras, "BOTTOMLEFT", 0, -5 }, "the debuffs under them")
	local point, relative, relativePoint, x = SereneAuraGhosts:GetPoint(1)
	eq({ point, relative, relativePoint }, { "TOPLEFT", SereneAuras, "TOPLEFT" })
	near(x, 2 * full[1]:GetWidth() + GAP + GAP, 0.001)
	eq(Point(SereneAuraGhost1)[1], "TOPLEFT", "the missing ones in a row to the right")
	Grown(nil, nil)
	clean()
end)

test("dragged somewhere: down and to the left from there, whatever Edit Mode says", function()
	Grown(true, true)
	wow.login({ auraAt = { -300, -40 } })
	eq(Point(SereneAuras), { "TOPRIGHT", UIParent, "TOPRIGHT", -300, -40 })
	eq(Growth(SereneAuras), { "Left", "Down" })
	Grown(nil, nil)
	clean()
end)

test("changed in Edit Mode: followed a frame later, and after the fight in one", function()
	Grown(false, false)
	wow.login({})
	Grown(true, false)
	BuffFrame:UpdateSystemSettingIconWrap()
	wow.advance(0.1)
	eq(Point(SereneAuras)[1], "BOTTOMRIGHT", "up from the foot now")
	wow.fight(true)
	Grown(false, false)
	BuffFrame:UpdateSystemSettingIconWrap()
	wow.advance(0.1)
	eq(Point(SereneAuras)[1], "BOTTOMRIGHT", "not in the fight")
	wow.fight(false)
	wow.advance(0.5)
	eq(Point(SereneAuras)[1], "TOPRIGHT", "after it")
	Grown(nil, nil)
	clean()
end)

-- (Edit Mode's box for the buff frame, as wide as n icons of this width; the frame's own right 15 is its arrow)
local function Box(n, w)
	BuffFrame:SetWidth(n * (w + GAP) - GAP + 15)
end

test("the rows wrap where Edit Mode's box for the buff frame ends, not at auraPerRow", function()
	wow.login({ auraPerRow = 10 })
	local full = Make(SereneAuras, "full", 5)
	ns.Refresh()
	local w = full[1]:GetWidth()
	Box(3, w)
	ns.Refresh()
	near(GhostOffset(), -(3 * w + 2 * GAP + GAP), 0.001, "three to a row, as the box holds")
	local lines = wow.calls(SereneAuras, "SetFlowLayoutMaximumLineSize")
	near(lines[#lines][2], 3 * (w + GAP) - GAP, 0.001, "the game told the same")
	BuffFrame:SetWidth(0)
	clean()
end)

test("the box changed in Edit Mode (its Icon Limit): followed a frame later", function()
	wow.login({})
	local full = Make(SereneAuras, "full", 5)
	ns.Refresh()
	local w = full[1]:GetWidth()
	Box(4, w)
	BuffFrame:UpdateSystemSettingIconLimit()
	wow.advance(0.1)
	near(GhostOffset(), -(4 * w + 3 * GAP + GAP), 0.001, "four to a row")
	BuffFrame:SetWidth(0)
	clean()
end)

test("dragged somewhere: auraPerRow to a row, whatever the box", function()
	wow.login({ auraPerRow = 3, auraAt = { -300, -40 } })
	local full = Make(SereneAuras, "full", 5)
	ns.Refresh()
	local w = full[1]:GetWidth()
	Box(4, w)
	ns.Refresh()
	near(GhostOffset(), -(3 * w + 2 * GAP + GAP), 0.001)
	BuffFrame:SetWidth(0)
	clean()
end)

-- (Edit Mode's debuff frame, with a container of its own that says which way it grows)
local function DebuffBox(up, right, width)
	DebuffFrame.AuraContainer = CreateFrame("Frame", nil, DebuffFrame)
	DebuffFrame.AuraContainer.addIconsToTop, DebuffFrame.AuraContainer.addIconsToRight = up, right
	DebuffFrame:SetWidth(width)
end

local function NoDebuffBox()
	DebuffFrame.AuraContainer = nil
	DebuffFrame:SetWidth(0)
end

test("debuffs at Edit Mode's debuff frame: from its corner, growing as it is set, wrapping where its box ends", function()
	DebuffBox(true, false, 200)
	wow.login({ auraDebuffAt = "game" })
	eq(Point(SereneDebuffs), { "BOTTOMRIGHT", DebuffFrame, "BOTTOMRIGHT", 0, 0 }, "its foot, no arrow to leave out")
	eq(Growth(SereneDebuffs), { "Left", "Up" })
	local lines = wow.calls(SereneDebuffs, "SetFlowLayoutMaximumLineSize")
	eq(lines[#lines][2], 200, "as wide as its box")
	DebuffFrame.AuraContainer.addIconsToTop, DebuffFrame.AuraContainer.addIconsToRight = false, true
	DebuffFrame:UpdateSystemSettingIconWrap()
	wow.advance(0.1)
	eq(Point(SereneDebuffs), { "TOPLEFT", DebuffFrame, "TOPLEFT", 0, 0 }, "changed in Edit Mode: followed")
	eq(Growth(SereneDebuffs), { "Right", "Down" })
	NoDebuffBox()
	clean()
end)

test("under the buffs (the default), the debuffs stay there and wrap where the buffs' box ends", function()
	DebuffBox(true, false, 200)
	wow.login({})
	local w = Make(SereneDebuffs, "other", 1)[1]:GetWidth()
	Box(3, w)
	ns.Refresh()
	eq(select(2, SereneDebuffs:GetPoint(1)), SereneAuras, "hanging from the buffs, whatever the debuff frame")
	local lines = wow.calls(SereneDebuffs, "SetFlowLayoutMaximumLineSize")
	near(lines[#lines][2], 3 * (w + GAP) - GAP, 0.001)
	BuffFrame:SetWidth(0)
	NoDebuffBox()
	clean()
end)

test("a missing buff's tooltip: owned by the screen, at the mouse (the game won't hang it from the container's row)", function()
	wow.login({})
	wow.hover(SereneAuraGhost1)
	eq(GameTooltip:GetOwner(), UIParent, "not owned by the ghost")
	ok(GameTooltip:IsShown(), "shown")
	wow.hover(nil)
	no(GameTooltip:IsShown(), "gone with the mouse")
	clean()
end)

test("nothing missing: no row of ghosts; a fight hides them before it locks them", function()
	missing = {}
	wow.login({})
	no(SereneAuraGhosts:IsShown(), "nothing missing")
	missing = { { name = "Battle Shout", spell = 6673 } }
	ns.Refresh()
	ok(SereneAuraGhosts:IsShown(), "one missing")
	wow.fight(true)
	no(SereneAuraGhosts:IsShown(), "in a fight")
	clean()
end)

-- World buffs folded --------------------------------------------------------------------------------------------------------

-- (three world buffs: Rallying Cry, Songflower, Spirit of Zandalar)
local function ThreeWorldBuffs()
	wow.player.buffs = { { name = "Rallying Cry of the Dragonslayer", spellId = 22888, duration = 7200 },
		{ name = "Songflower Serenade", spellId = 15366, duration = 3600 },
		{ name = "Spirit of Zandalar", spellId = 24425, duration = 7200 } }
end

local function Most() return Last(SereneAuras, "SetAuraGroupMaxFrameCount", "world") end

test("world buffs folded into one, the others counted on it; the setting off, all of them", function()
	ThreeWorldBuffs()
	wow.login({})
	eq(Most(), 1, "the world shelf shows one")
	local p = ns.AuraParts(Make(SereneAuras, "world", 1)[1])
	eq(p.more:GetText(), "+2", "the two others counted on it")
	ok(p.more:IsShown())
	ns.db.auraWorldFold = false
	ns.Refresh()
	eq(Most(), math.huge, "all of them")
	no(p.more:IsShown(), "nothing counted")
	no(SereneAuraWorld:IsShown(), "no mouse felt")
	clean()
end)

test("a single world buff: nothing counted on it, no mouse felt; the shelf off, nothing folded", function()
	wow.player.buffs = { { name = "Songflower Serenade", spellId = 15366, duration = 3600 } }
	wow.login({})
	local p = ns.AuraParts(Make(SereneAuras, "world", 1)[1])
	no(p.more and p.more:IsShown(), "no count")
	no(SereneAuraWorld:IsShown(), "no mouse felt")
	ns.db.auraWorld = false
	ns.Refresh()
	eq(Most(), math.huge, "with no shelf, nothing to fold")
	clean()
end)

test("the mouse over the folded world buff spreads them out; a moment off them, they fold again", function()
	ThreeWorldBuffs()
	wow.login({})
	local icons = Make(SereneAuras, "world", 1)
	local p = ns.AuraParts(icons[1])
	ok(SereneAuraWorld:IsShown(), "the mouse felt over them")
	wow.hover(SereneAuraWorld)
	wow.advance(0.1)
	eq(Most(), math.huge, "spread out")
	no(p.more:IsShown(), "nothing counted")
	local later = ns.AuraParts(Make(SereneAuras, "world", 2)[1])
	no(later.more and later.more:IsShown(), "an icon made while spread out counts nothing")
	wow.hover(nil)
	wow.advance(0.2)
	eq(Most(), math.huge, "a moment yet")
	wow.advance(0.5)
	eq(Most(), 1, "folded again")
	eq(p.more:GetText(), "+2")
	clean()
end)

test("the mouse felt over where the world buffs stand, all of them once spread out", function()
	ThreeWorldBuffs()
	wow.login({})
	local w = Make(SereneAuras, "world", 1)[1]:GetWidth()
	eq({ SereneAuraWorld:GetPoint(1) }, { "TOPRIGHT", BuffFrame, "TOPRIGHT", -15 + GAP, GAP },
		"the buffs' corner, a gap wider")
	near(SereneAuraWorld:GetWidth(), w + 2 * GAP, 0.001, "one")
	wow.hover(SereneAuraWorld)
	wow.advance(0.1)
	near(SereneAuraWorld:GetWidth(), 3 * w + 2 * GAP + 2 * GAP, 0.001, "all three")
	clean()
end)

test("the missing buffs step aside as the world buffs spread out, and back as they fold", function()
	ThreeWorldBuffs()
	wow.login({})
	local w = Make(SereneAuras, "world", 1)[1]:GetWidth()
	ns.Refresh()
	near(GhostOffset(), -(w + GAP), 0.001, "beyond the one")
	wow.hover(SereneAuraWorld)
	wow.advance(0.1)
	near(GhostOffset(), -(3 * w + 2 * GAP + GAP), 0.001, "beyond all three")
	wow.hover(nil)
	wow.advance(1)
	near(GhostOffset(), -(w + GAP), 0.001, "beyond the one again")
	clean()
end)

test("a fight folds the world buffs and spreads none; after it, the mouse is felt again", function()
	ThreeWorldBuffs()
	wow.login({})
	wow.hover(SereneAuraWorld)
	wow.advance(0.1)
	eq(Most(), math.huge, "spread out")
	wow.fight(true)
	eq(Most(), 1, "folded as the fight starts")
	no(SereneAuraWorld:IsShown(), "no mouse felt in it")
	wow.advance(1)
	eq(Most(), 1, "and kept so")
	wow.fight(false)
	wow.advance(0.5)
	ok(SereneAuraWorld:IsShown(), "felt again after it")
	clean()
end)

test("a world buff gained or lost changes the count, out of a fight", function()
	ThreeWorldBuffs()
	wow.login({})
	local p = ns.AuraParts(Make(SereneAuras, "world", 1)[1])
	table.insert(wow.player.buffs, { name = "Warchief's Blessing", spellId = 16609, duration = 3600 })
	wow.fire("UNIT_AURA", "player")
	wow.advance(0.5)
	eq(p.more:GetText(), "+3")
	clean()
end)

-- Edit Mode: every row full -------------------------------------------------------------------------------------------------

local function EditMode(open) EventRegistry:TriggerEvent(open and "EditMode.Enter" or "EditMode.Exit") end

-- The samples shown on a stand-in: kind -> their icons, in order.
local function Shown(f)
	local by = {}
	for _, icon in ipairs(f.icons) do
		if icon.b:IsShown() then
			by[icon.p.kind] = by[icon.p.kind] or {}
			table.insert(by[icon.p.kind], icon)
		end
	end
	return by
end

local function Count(by, kind) return by[kind] and #by[kind] or 0 end

test("Edit Mode: the containers away, a full raid's auras drawn in their place; all back as it closes", function()
	wow.login({ auraPerRow = 10 })
	EditMode(true)
	no(SereneAuras:IsShown(), "the buffs' container away (the game's few samples with it)")
	no(SereneDebuffs:IsShown(), "and the debuffs'")
	no(SereneAuraGhosts:IsShown(), "the missing ones too: the samples have their own")
	local samples = ns.AuraSamples()
	ok(samples.buffs:IsShown() and samples.debuffs:IsShown(), "the samples shown")
	eq({ samples.buffs:GetPoint(1) }, { SereneAuras:GetPoint(1) }, "where the buffs' container stands, by its anchor")
	local by = Shown(samples.buffs)
	eq({ Count(by, "enchant"), Count(by, "kept"), Count(by, "world"), Count(by, "full"), Count(by, "small") },
		{ 2, 1, 1, 6, 17 }, "both enchants, the charges, the world buffs folded, a few short ones, the rest long")
	eq(by.world[1].p.more:GetText(), "+7", "every world buff one carries, the others counted on it")
	eq(Count(by, "kept") + 8 + Count(by, "full") + Count(by, "small"), 32,
		"as many buffs as the game shows, the enchants beside them")
	local ghosts = 0
	for _, g in ipairs(samples.buffs.ghosts) do if g:IsShown() then ghosts = ghosts + 1 end end
	eq(ghosts, 3, "some missing ones beyond the top row")
	local debuffs = Shown(samples.debuffs)
	eq(Count(debuffs, "other"), 8, "a warrior: a hard fight's debuffs, none removable")
	eq(select(2, samples.debuffs:GetPoint(1)), samples.buffs, "hanging from the buffs' samples, as from the buffs")
	EditMode(false)
	ok(SereneAuras:IsShown() and SereneDebuffs:IsShown(), "the containers back")
	no(samples.buffs:IsShown() or samples.debuffs:IsShown(), "the samples gone")
	ok(SereneAuraGhosts:IsShown(), "the missing ones back")
	clean()
end)

test("Edit Mode's samples stand by the containers' anchors, never asking a container its place (it reads back secret)", function()
	wow.login({})
	for _, c in ipairs({ SereneAuras, SereneDebuffs }) do
		c.GetPoint = function() return wow.secret("TOPRIGHT"), wow.secret(UIParent), wow.secret("TOPRIGHT"), wow.secret(0),
			wow.secret(0) end
	end
	ns.db.auraDebuffAt = "portrait"
	EditMode(true)
	local samples = ns.AuraSamples()
	ok(samples.buffs:IsShown(), "drawn")
	eq({ samples.buffs:GetPoint(1) }, { "TOPRIGHT", BuffFrame, "TOPRIGHT", -15, 0 }, "the buffs' anchor")
	eq({ samples.debuffs:GetPoint(1) }, { "TOPLEFT", PlayerFrame, "BOTTOMLEFT", 8, -6 }, "the debuffs' by your portrait")
	no(SereneAuras:IsShown(), "the containers away")
	clean()
end)

test("Edit Mode heard by its window too: shown, the samples; hidden, the containers back", function()
	wow.login({})
	EditModeManagerFrame:Show()
	no(SereneAuras:IsShown(), "the containers away")
	ok(ns.AuraSamples().buffs:IsShown(), "the samples shown")
	EditMode(true) -- (the callback after it: nothing more)
	ok(ns.AuraSamples().buffs:IsShown())
	EditModeManagerFrame:Hide()
	ok(SereneAuras:IsShown(), "the containers back")
	no(ns.AuraSamples().buffs:IsShown(), "the samples gone")
	clean()
end)

test("Edit Mode's rows laid out as the game would: lines no longer than a row, each group where it starts", function()
	wow.login({ auraPerRow = 10, auraTiers = false })
	EditMode(true)
	local by = Shown(ns.AuraSamples().buffs)
	local full = by.full
	local w = full[1].b:GetWidth()
	local function At(icon) return { select(4, icon.b:GetPoint(1)) } end
	eq(At(by.enchant[1]), { 0, 0 }, "the enchants first, at the corner")
	-- (the enchants' line: two enchants, the charges, then world buffs as long as they fit)
	local first = At(full[1])
	eq(first[1], 0, "the short ones start a line of their own")
	ok(first[2] < 0, "below the first")
	eq(At(full[11])[1], 0, "eleventh: a new line, ten to a row")
	near(At(full[10])[1], -9 * (w + GAP), 0.001, "tenth: the row's end, leftward")
	ok(At(full[11])[2] < At(full[1])[2], "the next line under the first")
	clean()
end)

test("Edit Mode's small row wraps where the box ends, in more rows than one", function()
	wow.login({})
	local w = Make(SereneAuras, "full", 1)[1]:GetWidth()
	Box(5, w)
	EditMode(true)
	local small = Shown(ns.AuraSamples().buffs).small
	local ws, widest, starts = small[1].b:GetWidth(), 0, 0
	for _, icon in ipairs(small) do
		local x = -select(4, icon.b:GetPoint(1))
		widest = math.max(widest, x + ws)
		if x == 0 then starts = starts + 1 end
	end
	ok(widest <= 5 * (w + GAP) - GAP + 0.001, "none beyond the box")
	ok(starts >= 2, "17 small rings in more than one row")
	BuffFrame:SetWidth(0)
	clean()
end)

test("Edit Mode's samples of the debuffs stand at Edit Mode's debuff frame when they're set there", function()
	DebuffBox(true, false, 200)
	wow.login({ auraDebuffAt = "game" })
	EditMode(true)
	local d = ns.AuraSamples().debuffs
	eq({ d:GetPoint(1) }, { "BOTTOMRIGHT", DebuffFrame, "BOTTOMRIGHT", 0, 0 })
	local first = Shown(d).other[1]
	eq(first.b:GetPoint(1), "BOTTOMRIGHT", "laid out from its foot")
	NoDebuffBox()
	clean()
end)

test("Edit Mode, growing up: the samples rise from the buffs' foot, lifted for their time; the debuffs over them", function()
	BuffFrame.AuraContainer.addIconsToTop, BuffFrame.AuraContainer.addIconsToRight = true, false
	wow.login({})
	EditMode(true)
	local samples = ns.AuraSamples()
	eq({ samples.buffs:GetPoint(1) }, { "BOTTOMRIGHT", BuffFrame, "BOTTOMRIGHT", -15, 0 }, "from the buffs' foot")
	local full = Shown(samples.buffs).full
	local layout = Groups(SereneAuras).full.opts.layout
	local under = layout.elementHeight - full[1].b:GetHeight()
	local y = select(5, Shown(samples.buffs).enchant[1].b:GetPoint(1))
	near(y, under, 0.001, "the lowest row over its time")
	eq({ samples.debuffs:GetPoint(1) }, { "BOTTOMRIGHT", samples.buffs, "TOPRIGHT", 0, 5 })
	BuffFrame.AuraContainer.addIconsToTop, BuffFrame.AuraContainer.addIconsToRight = nil, nil
	clean()
end)

test("Edit Mode's samples follow the settings: without tiers and world buffs, all 32 among the short ones", function()
	wow.login({})
	EditMode(true)
	ns.db.auraTiers, ns.db.auraWorld, ns.db.auraGhosts = false, false, false
	ns.Refresh()
	local samples = ns.AuraSamples()
	local by = Shown(samples.buffs)
	eq({ Count(by, "small"), Count(by, "kept"), Count(by, "world"), Count(by, "full") }, { 0, 0, 0, 32 })
	ns.db.auraWorld, ns.db.auraWorldFold = true, false
	ns.Refresh()
	eq(Count(Shown(ns.AuraSamples().buffs), "world"), 8, "unfolded: every world buff")
	for _, g in ipairs(samples.buffs.ghosts) do no(g:IsShown(), "no missing ones") end
	clean()
end)

test("a priest: the removable debuffs' samples in their kinds' colours, the rest grey", function()
	wow.player.class, wow.player.classFile = "Priest", "PRIEST"
	wow.spells[527] = { name = "Dispel Magic", known = true }
	wow.login({})
	EditMode(true)
	local debuffs = Shown(ns.AuraSamples().debuffs)
	eq(Count(debuffs, "removable"), 4, "half of them you can remove")
	eq(Count(debuffs, "other"), 4, "the rest")
	local r, g, b = debuffs.removable[1].p.ring:GetVertexColor()
	local magic = ns.AuraStyle.KINDS.magic
	near(r, magic[1], 0.01) near(g, magic[2], 0.01) near(b, magic[3], 0.01)
	local gr = debuffs.other[1].p.ring:GetVertexColor()
	near(gr, 0.52, 0.01, "the others: grey")
	clean()
end)

test("Edit Mode's samples that can't be drawn: the containers back, never nothing, and why said once", function()
	wow.login({})
	local make = ns.AuraIcon.Make
	ns.AuraIcon.Make = function() error("no parts") end
	EditMode(true)
	ok(SereneAuras:IsShown() and SereneDebuffs:IsShown(), "the containers back, with the game's few samples")
	local said = 0
	for _, line in ipairs(wow.printed) do
		if type(line) == "string" and line:find("samples couldn't be drawn", 1, true) then said = said + 1 end
	end
	eq(said, 1, "said once")
	ns.AuraIcon.Make = make
	clean()
end)

test("a fight ends Edit Mode's samples before it starts, and none start in one", function()
	wow.login({})
	EditMode(true)
	wow.fight(true)
	ok(SereneAuras:IsShown(), "the containers back for the fight")
	no(ns.AuraSamples().buffs:IsShown(), "the samples gone")
	EditMode(false)
	EditMode(true)
	ok(SereneAuras:IsShown(), "not put away in a fight")
	clean()
end)

-- The game's frames ----------------------------------------------------------------------------------------------------

test("the game's buff container is silenced, not hidden, and stays so; a frame without one is put away", function()
	wow.login({})
	local inner = BuffFrame.AuraContainer
	eq(inner:GetAlpha(), 0, "unseen")
	eq(inner:GetScale(), 0.01, "too small to catch the mouse")
	ok(BuffFrame:IsVisible(), "the buff frame itself still shown (Edit Mode places it)")
	inner:SetAlpha(1)
	inner:SetScale(1)
	eq(inner:GetAlpha(), 0, "the game's alpha undone")
	eq(inner:GetScale(), 0.01, "and its scale")
	no(DebuffFrame:IsVisible(), "no container inside: the frame itself put away")
	clean()
end)

test("with the game's buff frame chosen, Serene makes none of its own", function()
	wow.login({ auraFrame = "game" })
	eq(rawget(_G, "SereneAuras"), nil)
	eq(BuffFrame.AuraContainer:GetAlpha(), 1, "the game's left alone")
	clean()
end)

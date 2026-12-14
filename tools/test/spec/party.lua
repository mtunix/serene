-- The party's and the raid's frames: the raid-style tiles as Party.lua dresses them, their auras on Serene's own
-- containers (PartyAuras.lua), and the party's portrait cards (Units.lua). The stub draws nothing: what is read is
-- where each part was put, its colour, and what was handed to the game.
-- The player here: a priest, with Fortitude and Divine Spirit to give, magic and disease to remove.

wow.player.class, wow.player.classFile = "Priest", "PRIEST"
for id, name in pairs({ [1243] = "Power Word: Fortitude", [21562] = "Prayer of Fortitude", [588] = "Inner Fire",
	[14752] = "Divine Spirit", [27681] = "Prayer of Spirit", [527] = "Dispel Magic", [528] = "Cure Disease" }) do
	wow.spells[id] = { name = name, known = true }
end

-- The game's raid-style frame functions, reduced to what Serene hooks: each runs, then Serene's hook after it.
local function Nothing() end
for _, name in ipairs({ "DefaultCompactUnitFrameSetup", "DefaultCompactMiniFrameSetup",
	"CompactUnitFrame_UpdateHealthColor", "CompactUnitFrame_UpdatePowerColor", "CompactUnitFrame_UpdateName",
	"CompactUnitFrame_UpdateStatusText", "CompactUnitFrame_UpdateSelectionHighlight",
	"CompactUnitFrame_UpdateAggroHighlight", "CompactRaidGroup_InitializeForGroup", "CompactUnitFrame_UpdateRoleIcon" }) do
	_G[name] = Nothing
end
function CompactUnitFrame_SetUnit(tile, unit) tile.unit, tile.displayedUnit = unit, unit end

-- A tile as the game makes it: named, its bars, its words, its art (the aggro glow hidden until a mob is after them).
local function Tile(name, unit)
	local tile = CreateFrame("Button", name, UIParent)
	tile:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -300)
	tile:SetSize(72, 36)
	tile.unit, tile.displayedUnit = unit, unit
	tile.healthBar = CreateFrame("StatusBar", nil, tile)
	tile.powerBar = CreateFrame("StatusBar", nil, tile)
	tile.powerBar.background = tile.powerBar:CreateTexture()
	tile.name = tile:CreateFontString()
	tile.roleIcon = tile:CreateTexture()
	tile.roleIcon:Hide()
	tile.statusText = tile:CreateFontString()
	for _, key in ipairs({ "background", "aggroHighlight", "selectionHighlight" }) do tile[key] = tile:CreateTexture() end
	tile.aggroHighlight:Hide()
	return tile
end
local mine = Tile("CompactPartyFrameMember1", "player")
local ally = Tile("CompactPartyFrameMember2", "party1")
CreateFrame("Frame", "CompactPartyFrame", UIParent)
CompactPartyFrame.borderFrame = CreateFrame("Frame", nil, CompactPartyFrame)

-- A party member's portrait frame, as the game's pool makes it (nameless, under PartyFrame).
CreateFrame("Frame", "PartyFrame", UIParent)
local card = CreateFrame("Button", nil, PartyFrame)
PartyFrame.MemberFrame1 = card
card.unit = "party1"
card:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 20, -200)
card:SetSize(120, 50)
card.HealthBarContainer = CreateFrame("Frame", nil, card)
card.HealthBarContainer.HealthBar = CreateFrame("StatusBar", nil, card.HealthBarContainer)
card.HealthBarContainer.HealthBar:SetPoint("TOPLEFT", card, "TOPLEFT", 47, -20)
card.HealthBarContainer.HealthBar:SetSize(70, 10)
card.ManaBar = CreateFrame("StatusBar", nil, card)
card.Portrait = card:CreateTexture()
card.Portrait:SetPoint("TOPLEFT", card, "TOPLEFT", 7, -6)
card.Portrait:SetSize(37, 37)
card.Texture = card:CreateTexture()
card.Name = card:CreateFontString()
card.AuraFrameContainer = CreateFrame("Frame", nil, card)
card.HealthBarContainer.HealthBar.LeftText = card:CreateFontString()
card.PartyMemberOverlay = CreateFrame("Frame", nil, card)
card.PartyMemberOverlay.LeaderIcon = card.PartyMemberOverlay:CreateTexture()
card.PartyMemberOverlay.RoleIcon = card.PartyMemberOverlay:CreateTexture()
card.NotPresentIcon = CreateFrame("Frame", nil, card)

local ns = wow.load()

wow.units.party1 = { name = "Ally", exists = true, player = true, classFile = "PRIEST", powerToken = "MANA", powerType = 0 }
wow.units.party2 = { name = "Other", exists = true, player = true, classFile = "MAGE", powerToken = "MANA", powerType = 0 }

local FLAT = "Interface\\Buttons\\WHITE8X8"
local GREY = { 0.45, 0.45, 0.45 }
local TARGETED = { 1, 0.86, 0.5, 0.95 }
local THREAT = { 0.85, 0.36, 0.3, 0.9 }

local function Login(saved)
	wow.login(saved or {})
	wow.advance(0.5)
end

-- (the class's colour as Serene gives it: the game's, a little quieter)
local function Quiet(class)
	local c = RAID_CLASS_COLORS[class]
	return { c.r * 0.82 + 0.06, c.g * 0.82 + 0.06, c.b * 0.82 + 0.06 }
end

local function Colour(bar) local r, g, b = bar:GetStatusBarColor() return { r, g, b } end

-- Where a region hangs: its point, what from and that one's point; then its offsets.
local function Hung(region, index)
	local point, to, at, x, y = region:GetPoint(index or 1)
	return { point, to, at }, x, y
end

local function Near(a, b, what)
	ok(type(a) == "table" and #a >= 3, (what or "") .. ": a colour (got " .. tostring(a) .. ")")
	for index = 1, 3 do
		ok(math.abs(a[index] - b[index]) < 0.001, ("%s: %s, not %s"):format(what or "colour",
			table.concat(a, ", "), table.concat(b, ", ")))
	end
end

local function Edge(tile)
	return wow.state(ns.PartyTiles()[tile].lines.top).color
end

-- The tiles ----------------------------------------------------------------------------------------------------------------

test("a tile on glass: the game's art away, its bars flat in the member's colour, a hairline of gold", function()
	Login()
	ok(ns.PartyTiles()[ally], "dressed")
	eq(ally.background:GetAlpha(), 0, "the game's background")
	eq(ally.selectionHighlight:GetAlpha(), 0, "the game's target frame")
	eq(ally.powerBar.background:GetAlpha(), 0, "the power bar's background")
	eq(CompactPartyFrame.borderFrame:GetAlpha(), 0, "the group's border")
	eq(wow.state(ally.healthBar:GetStatusBarTexture()).texture, FLAT, "flat")
	Near(Colour(ally.healthBar), Quiet("PRIEST"), "the priest's colour")
	Near(Edge(ally), ns.LINE, "a hairline of soft gold")
	clean()
end)

test("the game painting its own colour or fill again: Serene's again at once", function()
	Login()
	ally.healthBar:SetStatusBarColor(0, 1, 0)
	Near(Colour(ally.healthBar), Quiet("PRIEST"), "after the game's colour")
	ally.healthBar:SetStatusBarTexture("Interface\\RaidFrame\\Raid-Bar-Hp-Fill")
	eq(wow.state(ally.healthBar:GetStatusBarTexture()).texture, FLAT, "after the game's fill")
	clean()
end)

test("a member dead, or offline: grey", function()
	Login()
	wow.units.party1.dead = true
	CompactUnitFrame_UpdateHealthColor(ally)
	Near(Colour(ally.healthBar), GREY, "dead")
	wow.units.party1.dead = false
	CompactUnitFrame_UpdateHealthColor(ally)
	Near(Colour(ally.healthBar), Quiet("PRIEST"), "alive again")
	UnitIsConnected = function(unit) return unit ~= "party1" end
	CompactUnitFrame_UpdateHealthColor(ally)
	Near(Colour(ally.healthBar), GREY, "offline")
	clean()
end)

test("the tile you target: bright gold; a member a mob is after: soft red", function()
	Login()
	wow.units.target = wow.units.party1
	CompactUnitFrame_UpdateSelectionHighlight(ally)
	Near(Edge(ally), TARGETED, "targeted")
	Near(Edge(mine), ns.LINE, "the others not")
	wow.units.target = nil
	ally.aggroHighlight:Show()
	CompactUnitFrame_UpdateAggroHighlight(ally)
	Near(Edge(ally), THREAT, "aggro")
	eq(ally.aggroHighlight:GetAlpha(), 0, "the game's glow stays away")
	ally.aggroHighlight:Hide()
	CompactUnitFrame_UpdateAggroHighlight(ally)
	Near(Edge(ally), ns.LINE, "gold again")
	clean()
end)

test("the bars inside the hairline; the power line under the health, and the health to the edge without it", function()
	Login()
	local _, under = ally.powerBar:GetPoint(1)
	eq(under, ally.healthBar, "power hung under the health")
	local _, _, _, _, low = ally.healthBar:GetPoint(2)
	ok(low > 3, "room for the power line (" .. tostring(low) .. ")")
	ally.powerBar:Hide()
	DefaultCompactUnitFrameSetup(ally)
	_, _, _, _, low = ally.healthBar:GetPoint(2)
	ok(low < 3, "the health down to the glass's edge (" .. tostring(low) .. ")")
	clean()
end)

test("a tile the game makes in a fight keeps its look until the fight is over", function()
	Login()
	wow.fight(true)
	local new = Tile("CompactPartyFrameMember3", "party2")
	DefaultCompactUnitFrameSetup(new)
	no(ns.PartyTiles()[new], "not in the fight")
	eq(new.background:GetAlpha(), 1, "the game's look")
	wow.fight(false)
	wow.advance(0.1)
	ok(ns.PartyTiles()[new], "dressed once it is over")
	eq(new.background:GetAlpha(), 0)
	clean()
end)

test("with /serene party off, the game's tiles and cards", function()
	Login({ party = false })
	no(ns.PartyTiles()[ally], "no tile dressed")
	eq(ally.background:GetAlpha(), 1)
	eq(card.Texture:GetAlpha(), 1, "the card's ring")
	no(next(ns.PartyAurasHolders()), "no auras of Serene's")
	clean()
end)

-- Their auras --------------------------------------------------------------------------------------------------------------

local function Last(frame, method)
	local calls = wow.calls(frame, method)
	return calls[#calls]
end

local function Groups(c)
	local list = {}
	for _, call in ipairs(wow.calls(c, "AddAuraGroup")) do list[#list + 1] = { key = call[2], filter = call[3], options = call[4] } end
	return list
end

-- (a lane's count, how long its row, where it hangs)
local function Most(c) return Groups(c)[1].options.maxFrameCount end
local function Long(c) return Last(c, "SetFlowLayoutMaximumLineSize")[2] end

test("a tile's auras in one lane along its foot: removable, the others after them, your heals from the right", function()
	Login()
	local h = ns.PartyAurasHolders()[ally]
	ok(h, "made")
	local removable, other, own = h.lanes.removable, h.lanes.other, h.lanes.mine
	eq({ Groups(removable)[1].key, Groups(other)[1].key, Groups(own)[1].key }, { "removable", "other", "mine" },
		"a container each: a kind never shares one (its second group would start a new line)")
	eq({ Groups(removable)[1].filter, Groups(own)[1].filter }, { "HARMFUL", "HELPFUL|PLAYER" })
	eq(Groups(own)[1].options.candidateFilters.maxDuration, 60)
	local point, to, at, x = removable:GetPoint(1)
	eq({ point, to, at, x }, { "BOTTOMLEFT", ally, "BOTTOMLEFT", 6 }, "a margin at the left")
	local hung, gap, rise = Hung(other)
	eq(hung, { "BOTTOMLEFT", removable, "BOTTOMRIGHT" }, "the others from the end of those")
	eq(rise, 0, "on their row")
	ok(gap >= 0, "after them, not over them")
	eq((own:GetPoint(1)), "BOTTOMRIGHT")
	eq(select(5, own:GetPoint(1)), select(5, removable:GetPoint(1)), "on one row")
	eq(Long(own), 3 * (h.heals + 1), "the heals' corner: three of them")
	eq(Last(removable, "SetUnit")[2], "party1")
	eq(Last(own, "SetUnit")[2], "party1")
	clean()
end)

test("a tile's lane: one of each kind, then as many as fit before the heals' corner; never a second row", function()
	Login()
	local h = ns.PartyAurasHolders()[ally]
	local removable, other = h.lanes.removable, h.lanes.other
	ok(Most(removable) >= 1 and Most(other) >= 1, "one of each, however narrow")
	eq(Long(removable), Most(removable) * (h.big + 1), "a row as long as its count: no second")
	clean()
end)

test("a wider tile: the lane's full counts", function()
	ally:SetSize(160, 36)
	Login()
	local h = ns.PartyAurasHolders()[ally]
	eq({ Most(h.lanes.removable), Most(h.lanes.other), Most(h.lanes.mine) }, { 3, 2, 3 })
	clean()
end)

test("a second row when full: twice the count, the rows as long; switched without a reload", function()
	ally:SetSize(160, 36)
	Login()
	local h = ns.PartyAurasHolders()[ally]
	local old = h.lanes.removable
	ns.db.partyAuraWrap = true
	ns.Refresh()
	ok(h.lanes.removable ~= old, "made again")
	no(old:IsShown(), "the old put away")
	eq({ Most(h.lanes.removable), Most(h.lanes.other), Most(h.lanes.mine) }, { 6, 4, 6 })
	eq(Long(h.lanes.removable), 3 * (h.big + 1), "a row as long as three: the rest on the next")
	clean()
end)

test("nothing you can remove: the others take the whole lane", function()
	wow.spells[527], wow.spells[528] = nil, nil
	ally:SetSize(160, 36)
	Login()
	local h = ns.PartyAurasHolders()[ally]
	no(h.lanes.removable, "no lane for what you can't remove")
	eq((select(2, h.lanes.other:GetPoint(1))), ally, "from the margin")
	eq(Most(h.lanes.other), 5)
	clean()
end)

test("a tile showing another member: its auras follow", function()
	Login()
	CompactUnitFrame_SetUnit(ally, "party2")
	for _, c in ipairs(ns.PartyAurasHolders()[ally].containers) do
		eq(Last(c, "SetUnit")[2], "party2")
		ok(c:IsShown())
	end
	CompactUnitFrame_SetUnit(ally, nil)
	for _, c in ipairs(ns.PartyAurasHolders()[ally].containers) do no(c:IsShown(), "no member: away") end
	clean()
end)

test("clicks pass through a tile's icons to the tile", function()
	Login()
	local options = Groups(ns.PartyAurasHolders()[ally].containers[1])[1].options
	local icon = CreateFrame("Button", nil, ally)
	options.initializeFrame(icon)
	eq(Last(icon, "SetMouseClickEnabled")[2], false, "clicks through")
	ok(#wow.calls(icon, "SetIcon") > 0, "Serene's icon, handed to the game")
	clean()
end)

test("with their auras off: the tiles dressed, the game's icons left", function()
	Login({ partyAuras = false })
	ok(ns.PartyTiles()[ally])
	no(next(ns.PartyAurasHolders()))
	clean()
end)

test("the game's own icons on the tiles (the client's): its raid-frame options off while Serene's show", function()
	wow.cvars.raidFramesDisplayBuffs, wow.cvars.raidFramesDisplayDebuffs = "1", "1"
	Login()
	eq({ wow.cvars.raidFramesDisplayBuffs, wow.cvars.raidFramesDisplayDebuffs }, { "0", "0" })
	eq(ns.db.partyGameIcons, { raidFramesDisplayBuffs = "1", raidFramesDisplayDebuffs = "1" }, "kept to give back")
	clean()
end)

test("with their auras off, the game's options given back as they were", function()
	wow.cvars.raidFramesDisplayBuffs, wow.cvars.raidFramesDisplayDebuffs = "0", "0"
	Login({ partyAuras = false, partyGameIcons = { raidFramesDisplayBuffs = "1", raidFramesDisplayDebuffs = "1" } })
	eq({ wow.cvars.raidFramesDisplayBuffs, wow.cvars.raidFramesDisplayDebuffs }, { "1", "1" })
	eq(ns.db.partyGameIcons, nil)
	clean()
end)

test("a login in a fight: the game's options changed once it is over", function()
	wow.cvars.raidFramesDisplayBuffs = "1"
	wow.fight(true)
	Login()
	eq(wow.cvars.raidFramesDisplayBuffs, "1", "not in the fight")
	wow.fight(false)
	eq(wow.cvars.raidFramesDisplayBuffs, "0")
	clean()
end)

-- The party's portrait cards --------------------------------------------------------------------------------------------------

test("a party member's portrait frame: a card like the target's, its auras Serene's beside it", function()
	Login()
	eq(card.Texture:GetAlpha(), 0, "the game's ring away")
	local health = card.HealthBarContainer.HealthBar
	eq(wow.state(health:GetStatusBarTexture()).texture, FLAT, "flat")
	Near(Colour(health), Quiet("PRIEST"), "the priest's colour")
	local h = ns.PartyAurasHolders()[card]
	ok(h, "Serene's auras")
	eq(Last(h.containers[1], "SetUnit")[2], "party1")
	eq(card.AuraFrameContainer:GetAlpha(), 0, "the game's out of sight")
	clean()
end)

-- What they lack of yours --------------------------------------------------------------------------------------------------

local function Ghosts(frame)
	local h = ns.PartyAurasHolders()[frame]
	local list = {}
	if h and h.row and h.row:IsShown() then
		for _, b in ipairs(h.ghosts) do
			if b:IsShown() then list[#list + 1] = b end
		end
	end
	return list
end

-- (you with your own buffs, the ally without any)
local function Lacking()
	wow.player.buffs = { { name = "Power Word: Fortitude" }, { name = "Divine Spirit" } }
	wow.units.party1.buffs = {}
	wow.fire("UNIT_AURA", "party1")
	wow.advance(0.5)
end

test("a member without your buffs: faint rings at their tile's bottom right; a click casts one on them", function()
	Login()
	Lacking()
	local list = Ghosts(ally)
	eq(#list, 2, "Fortitude and Divine Spirit")
	eq({ list[1]:GetAttribute("type1"), list[1]:GetAttribute("spell"), list[1]:GetAttribute("unit") },
		{ "spell", "Power Word: Fortitude", "party1" })
	eq(list[2]:GetAttribute("spell"), "Divine Spirit")
	eq(Last(list[1].icon, "SetDesaturated")[2], true, "grey")
	local h = ns.PartyAurasHolders()[ally]
	eq({ h.row:GetPoint(1) }, { "BOTTOMRIGHT", ally, "BOTTOMRIGHT", -3, select(5, h.containers[1]:GetPoint(1)) },
		"on the foot's row, at its right (no heals of yours)")
	eq(#Ghosts(mine), 0, "you have yours")
	eq(#Ghosts(card), 2, "on their card too")
	clean()
end)

test("a buff landing takes its ring away; a fight puts them away before it locks them", function()
	Login()
	Lacking()
	wow.units.party1.buffs = { { name = "Prayer of Fortitude" } }
	wow.fire("UNIT_AURA", "party1")
	wow.advance(0.5)
	eq(#Ghosts(ally), 1, "the group's Fortitude counts")
	wow.fight(true)
	eq(#Ghosts(ally), 0, "away before the fight")
	wow.units.party1.buffs = {}
	wow.fire("UNIT_AURA", "party1")
	wow.advance(0.5)
	eq(#Ghosts(ally), 0, "not in it")
	wow.fight(false)
	wow.advance(0.5)
	eq(#Ghosts(ally), 2, "back once it is over")
	clean()
end)

test("Divine Spirit only to those with mana; nothing for one dead, out of sight, or with the switch off", function()
	Login()
	Lacking()
	wow.units.party1.powerType = 1
	wow.fire("UNIT_DISPLAYPOWER", "party1")
	wow.advance(0.5)
	local list = Ghosts(ally)
	eq(#list, 1, "a warrior: Fortitude only")
	eq(list[1]:GetAttribute("spell"), "Power Word: Fortitude")
	wow.units.party1.dead = true
	wow.fire("UNIT_HEALTH", "party1")
	wow.advance(0.5)
	eq(#Ghosts(ally), 0, "dead")
	wow.units.party1.dead, wow.units.party1.away = false, true
	wow.fire("UNIT_HEALTH", "party1")
	wow.advance(0.5)
	eq(#Ghosts(ally), 0, "out of sight")
	wow.units.party1.away = false
	wow.slash("/serene partyghosts off")
	eq(ns.db.partyGhosts, false)
	wow.advance(0.5)
	eq(#Ghosts(ally), 0, "switched off")
	clean()
end)

test("a tile showing another member: its rings are theirs", function()
	Login()
	Lacking()
	wow.units.party2.buffs = { { name = "Power Word: Fortitude" } }
	CompactUnitFrame_SetUnit(ally, "party2")
	wow.advance(0.5)
	local list = Ghosts(ally)
	eq(#list, 1, "the mage lacks only Divine Spirit")
	eq({ list[1]:GetAttribute("spell"), list[1]:GetAttribute("unit") }, { "Divine Spirit", "party2" })
	clean()
end)

-- (how high a frame stands above the tile's lower edge)
local function Above(frame)
	return select(5, frame:GetPoint(1))
end

test("a tile's lower row stands on the health, above the power line, and down to the edge without one", function()
	Login()
	local h = ns.PartyAurasHolders()[ally]
	local foot = ns.PartyFloor(ally)
	ok(foot > 3, "a power line under the health (" .. tostring(foot) .. ")")
	local px = ns.Pixel(ally)
	ok(Above(h.containers[1]) >= foot + px + 4, "the debuffs, a margin above it (" .. tostring(Above(h.containers[1])) .. ")")
	ally.powerBar:Hide()
	DefaultCompactUnitFrameSetup(ally)
	eq(Above(h.containers[1]), 3, "no power line: by the edge, as the top row: the debuffs lower (" .. tostring(Above(h.containers[1])) .. ")")
	clean()
end)

test("the health text centred on the health bar, over the icons, never covered", function()
	Login()
	local h = ns.PartyAurasHolders()[ally]
	eq({ ally.statusText:GetPoint(1) }, { "CENTER", ally, "CENTER", 0, ns.PartyFloor(ally) / 2 },
		"the middle of the health, above the power line")
	eq(ally.statusText:GetNumPoints(), 1)
	eq(ally.statusText:GetJustifyH(), "CENTER")
	local over = ally.statusText:GetParent()
	ok(over ~= ally and over == h.over, "on Serene's frame over the tile")
	for _, c in ipairs(h.containers) do
		ok(over:GetFrameLevel() > c:GetFrameLevel(), "above the icons")
	end
	ally.powerBar:Hide()
	DefaultCompactUnitFrameSetup(ally)
	eq(select(5, ally.statusText:GetPoint(1)), ns.PartyFloor(ally) / 2, "no power line: the whole tile's middle")
	clean()
end)

test("the missing buffs just left of your heals", function()
	Login()
	local h = ns.PartyAurasHolders()[ally]
	Lacking()
	eq(select(4, h.row:GetPoint(1)), -3, "none of yours: in the corner")
	wow.units.party1.buffs = { { name = "Renew", duration = 15, expirationTime = wow.now + 10, mine = true },
		{ name = "Mark of the Wild", duration = 1800, expirationTime = wow.now + 1500 } }
	wow.fire("UNIT_AURA", "party1")
	wow.advance(0.5)
	eq(select(4, h.row:GetPoint(1)), -3 - (h.heals + 1), "your Renew: one place left (a long buff isn't shown there)")
	wow.units.party1.buffs = {}
	wow.fire("UNIT_AURA", "party1")
	wow.advance(0.5)
	eq(select(4, h.row:GetPoint(1)), -3, "none: at the right")
	clean()
end)

test("the name at the top left, as far in as the debuffs; after the role's icon when it shows one", function()
	Login()
	local debuffs = select(4, ns.PartyAurasHolders()[ally].lanes.removable:GetPoint(1))
	local hung, x, y = Hung(ally.name)
	eq(hung, { "TOPLEFT", ally, "TOPLEFT" })
	eq(x, debuffs, "as far in as the debuffs")
	ok(y <= 0, "inside the tile")
	eq((ally.name:GetPoint(2)), "TOPRIGHT", "short of the game's dispel status")
	eq(ally.name:GetJustifyH(), "LEFT")
	ally.roleIcon:Show()
	CompactUnitFrame_UpdateRoleIcon(ally)
	eq({ ally.roleIcon:GetPoint(1) }, { "TOPLEFT", ally, "TOPLEFT", x, y }, "the role's icon at the margin, in the name's place")
	local after, gap, rise = Hung(ally.name)
	eq(after, { "TOPLEFT", ally.roleIcon, "TOPRIGHT" }, "the name after it")
	eq(rise, 0, "on its row")
	ok(gap >= 0, "not over it")
	clean()
end)

-- (Edit Mode's icon sizes, as the game hands them to a tile: 11 at its 100 percent)
local function EditSizes(tile, debuff, buff)
	tile.GetDebuffAuraSize = function() return debuff end
	tile.GetBuffAuraSize = function() return buff end
end

test("their icons sized by Edit Mode's debuff and buff sizes", function()
	EditSizes(ally, 22, 5.5)
	Login()
	local h = ns.PartyAurasHolders()[ally]
	eq(h.size, 6, "the heals at half: 9 at 100 percent, 5 (6 at the least)")
	local big = Groups(h.containers[1])[1].options.layout.elementWidth
	ok(big >= 24, "the debuffs at twice: 12 at 100 percent (" .. tostring(big) .. ")")
	clean()
end)

test("Edit Mode's sizes changed: new containers, the old ones put away; in a fight, once it is over", function()
	Login()
	local h = ns.PartyAurasHolders()[ally]
	local old = h.containers[1]
	DefaultCompactUnitFrameSetup(ally)
	eq(h.containers[1], old, "the same sizes: the same containers")
	EditSizes(ally, 22, 11)
	wow.fight(true)
	DefaultCompactUnitFrameSetup(ally)
	eq(h.containers[1], old, "not in a fight")
	wow.fight(false)
	ok(h.containers[1] ~= old, "new ones once it is over")
	no(old:IsShown(), "the old put away")
	eq(Last(h.containers[1], "SetUnit")[2], "party1", "set to the member")
	ok(Groups(h.containers[1])[1].options.layout.elementWidth >= 24, "at the new size")
	clean()
end)

-- The party's cards, in the tiles' language ----------------------------------------------------------------------------

local function Card() return ns.UnitsCards()[card] end
local health = card.HealthBarContainer.HealthBar

test("a party card: one longer bar of health, the power a thin line under it; its length a setting", function()
	Login()
	eq({ health:GetWidth(), health:GetHeight() }, { 110, 14 })
	eq(card.ManaBar:GetHeight(), 3)
	eq({ card.ManaBar:GetPoint(1) }, { "TOPLEFT", health, "BOTTOMLEFT", 0, -1 })
	eq(health.LeftText:GetAlpha(), 0, "the game's numbers away")
	clean()
end)

test("a party card's length from Serene's setting", function()
	Login({ partyWidth = 150 })
	eq(health:GetWidth(), 150)
	clean()
end)

test("a party card's one number: the percent, none at full; what is missing; none; dead or offline said", function()
	Login()
	local d = Card()
	local function Health(now, most)
		wow.units.party1.health, wow.units.party1.healthMax = now, most
		wow.fire("UNIT_HEALTH", "party1")
		return d.number:GetText()
	end
	eq(Health(50, 200), "25%")
	eq(Health(200, 200), "", "full: nothing to read")
	ns.db.partyText = "lost"
	eq(Health(1500, 3000), "-1.5k")
	eq(Health(2900, 3000), "-100")
	ns.db.partyText = "none"
	eq(Health(10, 3000), "")
	ns.db.partyText = "percent"
	wow.units.party1.dead = true
	eq(Health(0, 3000), DEAD or "Dead")
	clean()
end)

test("a party card's number with the health secret: the game formats it, unread", function()
	Login()
	local d = Card()
	CurveConstants = { ScaleTo100 = {} }
	UnitHealthPercent = function(_, _, curve) return curve and wow.secret(37) or wow.secret(0.37) end
	wow.secretFight(true)
	wow.fire("UNIT_HEALTH", "party1")
	eq(d.number:GetText(), "37%")
	wow.secretFight(false)
	clean()
end)

test("a party card's edge: bright gold on your target, soft red on one a mob is after", function()
	Login()
	local d = Card()
	wow.units.target = wow.units.party1
	wow.advance(0.3)
	Near(wow.state(d.box.lines.top).color, TARGETED, "targeted")
	wow.units.target = nil
	UnitThreatSituation = function(unit) return unit == "party1" and 3 or nil end
	wow.fire("UNIT_THREAT_SITUATION_UPDATE", "party1")
	Near(wow.state(d.box.lines.top).color, THREAT, "a mob after them")
	UnitThreatSituation = function() return nil end
	wow.advance(0.3)
	Near(wow.state(d.box.lines.top).color, ns.LINE, "calm")
	clean()
end)

test("a party card's crown on the portrait's rim, its role at the name row's end, the not-here sign on the portrait", function()
	Login()
	local leader, role = card.PartyMemberOverlay.LeaderIcon, card.PartyMemberOverlay.RoleIcon
	local point, to = leader:GetPoint(1)
	eq({ point, to }, { "CENTER", card.Portrait })
	ok(select(4, leader:GetPoint(1)) < 0 and select(5, leader:GetPoint(1)) > 0, "up on the outer side")
	local hung, x, y = Hung(role)
	eq(hung, { "BOTTOMRIGHT", health, "TOPRIGHT" }, "the role at the end of the name's row")
	ok(x <= 0 and y > 0, "above the bar, not past its end")
	eq((select(2, card.NotPresentIcon:GetPoint(1))), card.Portrait)
	clean()
end)

test("a party card's two lanes beyond its glass: debuffs level with its bars, your heals above them", function()
	Login()
	local h = ns.PartyAurasHolders()[card]
	local removable, other, own = h.lanes.removable, h.lanes.other, h.lanes.mine
	local hung, out, rise = Hung(removable)
	eq({ hung, rise }, { { "TOPLEFT", health, "TOPRIGHT" }, 0 }, "the debuffs level with the bars")
	ok(out > 0, "beyond the glass")
	local gap
	hung, gap, rise = Hung(other)
	eq({ hung, rise }, { { "TOPLEFT", removable, "TOPRIGHT" }, 0 }, "the others from the end of those")
	ok(gap >= 0, "after them, not over them")
	local x, y
	hung, x, y = Hung(own)
	eq({ hung, x }, { { "BOTTOMLEFT", health, "TOPRIGHT" }, out }, "your heals above, as far out")
	ok(y >= 0, "level with the name, above the bars")
	eq({ Most(removable), Most(other), Most(own) }, { 3, 2, 3 })
	clean()
end)

test("a party card's missing buffs after your heals on the upper lane", function()
	Login()
	local h = ns.PartyAurasHolders()[card]
	Lacking()
	eq({ h.row:GetPoint(1) }, { h.lanes.mine:GetPoint(1) }, "none of yours: from the start, where your heals start")
	local start = select(4, h.row:GetPoint(1))
	wow.units.party1.buffs = { { name = "Renew", duration = 15, expirationTime = wow.now + 10, mine = true } }
	wow.fire("UNIT_AURA", "party1")
	wow.advance(0.5)
	local moved = select(4, h.row:GetPoint(1)) - start
	ok(moved > h.heals and moved < 2 * h.heals, "your Renew: one place on (moved " .. moved .. ")")
	clean()
end)

test("a party card's click as long as its glass", function()
	Login()
	local inset = Last(card, "SetHitRectInsets")
	ok(inset and inset[3] <= 0, "the click reaches on to the glass's end")
	clean()
end)

-- Edit Mode: every lane full ----------------------------------------------------------------------------------------------

local function EditMode(open) EventRegistry:TriggerEvent(open and "EditMode.Enter" or "EditMode.Exit") end

local function Icons(lane)
	local list = {}
	for _, icon in ipairs(lane.sereneSample.icons) do list[#list + 1] = icon end
	return list
end

test("Edit Mode: each lane on a tile drawn full in its place, the containers away; back as it closes", function()
	ally:SetSize(160, 36)
	Login()
	Lacking()
	EditMode(true)
	local h = ns.PartyAurasHolders()[ally]
	for _, c in ipairs(h.containers) do no(c:IsShown(), "the containers away (the game's few samples with them)") end
	no(h.row:IsShown(), "nothing missing beside full lanes")
	local samples = h.sample.lanes
	eq({ #Icons(samples.removable), #Icons(samples.other), #Icons(samples.mine) }, { 3, 2, 3 }, "as many as each shows")
	for _, lane in pairs(samples) do ok(lane:IsShown(), "shown") end
	eq({ samples.removable:GetPoint(1) }, { h.lanes.removable:GetPoint(1) }, "where the container stands")
	eq(Hung(samples.other), { "BOTTOMLEFT", samples.removable, "BOTTOMRIGHT" }, "the others from the end of those")
	near(samples.removable:GetWidth(), 3 * h.big + 2, 0.001, "as wide as its icons")
	eq((samples.mine:GetPoint(1)), "BOTTOMRIGHT", "your heals from the right")
	local last = Icons(samples.mine)[3].b
	near(select(4, last:GetPoint(1)), -2 * (h.heals + 1), 0.001, "leftward")
	EditMode(false)
	for _, c in ipairs(h.containers) do ok(c:IsShown(), "the containers back") end
	for _, lane in pairs(samples) do no(lane:IsShown(), "the samples gone") end
	ok(h.row:IsShown(), "the missing ones back")
	clean()
end)

test("Edit Mode's samples: debuffs you can remove in their kinds' colours, a second row when full, a card too", function()
	ally:SetSize(160, 36)
	Login({ partyAuraWrap = true })
	EditMode(true)
	local h = ns.PartyAurasHolders()[ally]
	local samples = h.sample.lanes
	eq(#Icons(samples.removable), 6, "two rows of three")
	local fourth = Icons(samples.removable)[4].b
	eq({ select(4, fourth:GetPoint(1)) }, { 0, h.big + 1 }, "the second row over the first")
	eq(Icons(samples.removable)[1].kind, "Magic", "magic or disease: what a priest removes")
	eq(Icons(samples.removable)[2].kind, "Disease")
	eq(Icons(samples.other)[1].kind, "Curse", "the rest")
	local cardSamples = ns.PartyAurasHolders()[card].sample.lanes
	eq({ cardSamples.removable:GetPoint(1) }, { ns.PartyAurasHolders()[card].lanes.removable:GetPoint(1) },
		"a card's lanes too, where its containers stand")
	eq(#Icons(cardSamples.removable), 6)
	clean()
end)

test("Edit Mode's sizes changed with it open: the samples made again; a fight ends them", function()
	Login()
	EditMode(true)
	local h = ns.PartyAurasHolders()[ally]
	local old = h.sample.lanes.removable
	ally:SetSize(160, 36)
	ns.PartyAurasPlace(ally)
	ok(h.sample.lanes.removable ~= old, "made again for the wider tile")
	no(old:IsShown(), "the old put away")
	for _, c in ipairs(h.containers) do no(c:IsShown(), "the new containers away too") end
	wow.fight(true)
	for _, c in ipairs(h.containers) do ok(c:IsShown(), "the containers back for the fight") end
	no(h.sample.lanes.removable:IsShown(), "the samples gone")
	clean()
end)

-- In a fight ----------------------------------------------------------------------------------------------------------------

test("in a fight with secret values: the game's updates heard without an error", function()
	Login()
	wow.secretFight(true)
	for _, tile in ipairs({ mine, ally }) do
		CompactUnitFrame_UpdateHealthColor(tile)
		CompactUnitFrame_UpdatePowerColor(tile)
		CompactUnitFrame_UpdateName(tile)
		CompactUnitFrame_UpdateAggroHighlight(tile)
		CompactUnitFrame_UpdateSelectionHighlight(tile)
		DefaultCompactUnitFrameSetup(tile)
	end
	CompactUnitFrame_SetUnit(ally, "party2")
	DefaultCompactUnitFrameSetup(wow.secret(ally))
	CompactUnitFrame_UpdateHealthColor(wow.secret(ally))
	wow.advance(1)
	wow.secretFight(false)
	clean()
end)

test("/serene debug's lines for the party run", function()
	Login()
	wow.slash("/serene debug")
	wow.slash("/serene debug units compactpartyframemember2")
	wow.slash("/serene debug units partyframe.memberframe1")
	ok(type(ns.db.unitsDump) == "table" and #ns.db.unitsDump > 0, "a dump of the card")
	clean()
end)

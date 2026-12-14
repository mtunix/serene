local _, ns = ...
local Safe, Clean, GetVar, SetVar = ns.Safe, ns.Clean, ns.GetVar, ns.SetVar

-- The party's and the raid's auras, drawn by Serene: round icons like the target's (UnitAuras.lua), on the game's aura
-- containers, so the game fills them in a fight too, where nothing of a member's auras may be read.
--   - In lanes: each kind of aura on a container of its own, one after the other along a row, so they pack (the game
--     sizes each container to its icons, and the next hangs from its end), each kind capped to what fits; or, with
--     "A second row when full", the rest on a second row.
--   - On each raid tile (Party.lua), one lane along its foot: from the left the debuffs you can remove, larger, then
--     the others, smaller; from the right your own heals over time and shields (your buffs lasting a minute or less).
--     The top right stays the game's: its dispel status (cursed, diseased...).
--   - On each party card (Units.lua), two lanes beyond its glass's right end: your heals level with its name, the
--     debuffs level with its bars.
--   - A debuff's ring in its kind's colour (the game colours it: the kind may be secret); a buff's in soft gold. The
--     elapsed part of each darkened (the game's own swipe).
--   - What they lack of your class's buffs (Fortitude from a priest, Intellect from a mage...): a faint grey ring of
--     it on a tile's foot, left of your heals (under a card's auras), out of a fight; a click casts it on them.
--   - A tile's health text centred on its health bar, over the icons (with a soft shadow): never covered.
-- The game's own icons there are put out of sight: on a card its holder is silenced; on a tile the client draws them
-- itself, so its raid-frame options for buffs and debuffs are turned off (and given back when Serene's go). A tile's
-- auras let clicks through to the tile (it targets, it casts with a click-casting addon); a card's show the game's
-- tooltip under the mouse.
-- A tile's icons are sized from its height and Edit Mode's "Debuff Size" and "Buff Size", and follow both when they
-- change (out of a fight). Its name moves in to the debuffs' margin.
-- While Edit Mode is open, every lane is shown full (samples, by hand), to see how far it can reach.
--   (on Serene's page: Unit frames, "Their auras", a reload to switch; "What they lack of yours", "A second row when
--   full", live)

local SHORT = 60  -- your own buffs shown: those lasting this long or less (seconds)
local GAP = 1     -- between a tile's icons
local CARD_GAP = 3
local INSET = 3   -- a tile's icons from its edge (its right and top)
local SIDE = 6    -- a tile's debuffs and its name from its left edge
local NATIVE_AURA = 11 -- the game's aura size on a tile at Edit Mode's 100 percent
local FOOT_GAP = 4 -- the lower row's icons above the power line, beyond their dark edge (a margin, not a touch)
local BIG, SMALL = 0.34, 0.26 -- a tile's icons: the larger and the smaller, as parts of its height (at 100 percent)
local CARD_BIG, CARD_SMALL = 18, 14
local CARD_DOCK = 7   -- a card's auras from its bars' end (its glass reaches 3 beyond them)
local GHOST_DIM = 0.8 -- (a missing buff: its own icon in grayscale, a little dimmed)
local TRIM = 0.08     -- the icon's baked-in edge trimmed away, on each side
local LATER = 0.3     -- what changed is looked at once, this long after (auras land in bursts)
local DISC = "Interface\\AddOns\\Serene\\Media\\AuraDisc"
local FLAT = "Interface\\Buttons\\WHITE8X8"
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local GOLD = ns.GOLD_RGB
-- (the game's options that draw its own icons on the tiles)
local GAME_ICONS = { "raidFramesDisplayBuffs", "raidFramesDisplayDebuffs" }
-- How many of each kind a lane shows, on a tile and a card alike (on a tile, as many as fit, up to these); "other"
-- alone when you can remove nothing (then all debuffs are others).
local MOST = { removable = 3, other = 2, mine = 3, alone = 5 }

local SORT_BY = _G.AuraContainerSortMethod and _G.AuraContainerSortMethod.Expiration or nil
local SORT_WAY = _G.AuraContainerSortDirection and _G.AuraContainerSortDirection.Normal or nil
local FLOW = AnchorUtil and AnchorUtil.FlowDirection
local AXIS = AnchorUtil and AnchorUtil.FlowLayoutAxis

-- The kinds: what each shows (the game's filters). Each is a container of its own: a container starts each group
-- after its first on a new line, so two kinds in one never share a row.
local KINDS = { removable = "HARMFUL", other = "HARMFUL", mine = "HELPFUL|PLAYER" }

local active = false
local problem          -- why a container couldn't be made (then the game's icons stay there)
local holders = {}     -- a tile or a card -> { lanes = { kind -> container }, containers = { c, ... }, unit,
                       --   tile = true or nil, most, row, ghosts, size, big, heals, corner, built, over }
local silenced = 0     -- the game's own icon holders put out of sight
local pending = false  -- what you can remove changed in a fight: the filters again once it is over
local iconsLater = false -- the game's tile icons to switch once the fight is over (a reload in a fight)
local due = false      -- the missing buffs to be looked at again
local rebuilt = 0      -- frames given new containers (Edit Mode's sizes, the second row, what you can remove)
local sampling = false -- Edit Mode open: every lane drawn full by hand, the containers put away
local sampleProblem    -- why a frame's samples couldn't be drawn (then its containers stay)
local canRemove = {}

local IsRegion, IsSecret = ns.IsRegion, ns.IsSecret

local function Look()
	return ns.AuraStyle and ns.AuraStyle.Look() or { ring = "all", width = 1 }
end

-- An icon's whole size: its picture and its ring.
local function Element(size, harmful)
	local look = Look()
	local ring = (look.ring == "all" or (look.ring == "debuffs" and harmful)) and (look.width or 1) or 0
	return size + 2 * ring * ns.Pixel(UIParent)
end

-- What each group lets through: what you can remove, the rest, your own short buffs.
local function Filters(key)
	if key == "removable" then return { includeDispelTypes = canRemove } end
	if key == "other" then return next(canRemove) and { excludeDispelTypes = canRemove } or {} end
	return { maxDuration = SHORT }
end

local function Enabled(key)
	if key == "removable" then return next(canRemove) ~= nil end
	return true
end

local function Learn()
	canRemove = ns.AuraCanRemove and ns.AuraCanRemove() or {}
end

-- The containers ---------------------------------------------------------------------------------------------------------

-- An icon made: Serene's icon (UnitAuras.lua), sized; on a tile, clicks pass through it to the tile.
local function Maker(kind, size, onTile)
	local make = ns.AuraIconMaker and ns.AuraIconMaker(kind, size, kind ~= "mine")
	return function(button)
		if make then make(button) end
		if onTile then
			pcall(button.SetMouseClickEnabled, button, false)
			pcall(button.SetPropagateMouseClicks, button, true)
		end
	end
end

local function Flow(c, anchor, across, down, width)
	if not (FLOW and AXIS) then return end
	pcall(c.SetFlowLayoutAnchorPoint, c, anchor)
	pcall(c.SetFlowLayoutGrowthDirection, c, across, down)
	pcall(c.SetFlowLayoutAxis, c, AXIS.Horizontal)
	pcall(c.SetFlowLayoutPadding, c, 0, 0, 0, 0)
	pcall(c.SetFlowLayoutMaximumLineSize, c, width)
end

-- A lane's container: one kind on a frame, set to a unit. most: how many it shows; line: how long a row (the rest
-- on the next).
local function Container(parent, unit, kind, size, most, line, gap, onTile)
	local ok, c = pcall(CreateFrame, "AuraContainer", nil, parent,
		"CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
	if not ok or not c then return nil, tostring(c) end
	c.sereneOwn = true -- (Auras.lua leaves it alone: Serene's own icons)
	pcall(c.SetFrameLevel, c, (Clean(Safe(parent.GetFrameLevel, parent)) or 0) + 4)
	local element = Element(size, kind ~= "mine")
	local added, why = pcall(c.AddAuraGroup, c, kind, KINDS[kind], {
		initializeFrame = Maker(kind, size, onTile),
		maxFrameCount = most,
		candidateFilters = Filters(kind),
		sortMethod = SORT_BY, sortDirection = SORT_WAY,
		layout = { elementWidth = element, elementHeight = element, elementSpacing = gap, lineSpacing = gap,
			groupSpacing = gap, groupLineSpacing = gap, forceNewLine = false, layoutIndex = 1 },
	})
	if not added then
		c:Hide()
		return nil, kind .. ": " .. tostring(why)
	end
	if not Enabled(kind) then pcall(c.SetAuraGroupEnabled, c, kind, false) end
	if unit then pcall(c.SetUnit, c, unit) end
	if c.SetEnabled then pcall(c.SetEnabled, c, true) end
	c:SetShown(unit ~= nil and not sampling)
	c.sereneLine = line -- (the row's length, for the flow set where the lane is placed)
	return c
end

-- Edit Mode's icon sizes for the tile ("Debuff Size", "Buff Size": 0.5 to 2), as a factor: the game hands each tile
-- its aura sizes, 11 times those (and none of its own icons are drawn while Serene's are on).
local function EditMode(tile, getter)
	local size = Clean(Safe(tile[getter], tile))
	if type(size) ~= "number" or size <= 0 then return 1 end
	return math.max(0.5, math.min(2, size / NATIVE_AURA))
end

-- A tile's icons: sized from the tile's height, times Edit Mode's sizes (the debuffs by its debuff size, your heals
-- and the missing buffs by its buff size).
local function SizesFor(tile)
	local height = Clean(Safe(tile.GetHeight, tile))
	height = (type(height) == "number" and height > 10) and height or 36
	local harm, help = EditMode(tile, "GetDebuffAuraSize"), EditMode(tile, "GetBuffAuraSize")
	return {
		removable = math.max(8, math.floor(height * BIG * harm + 0.5)),
		other = math.max(6, math.floor(height * SMALL * harm + 0.5)),
		mine = math.max(6, math.floor(height * SMALL * help + 0.5)),
	}
end

local function WidthOf(tile)
	local width = Clean(Safe(tile.GetWidth, tile))
	return (type(width) == "number" and width > 20) and width or 72
end

-- Where a tile's lower row stands: on its health bar, a margin above the power line (as Party.lua laid it out); with
-- no power line, by the tile's edge. (An icon's dark edge is a pixel outside it: FOOT_GAP beyond that.)
local function Foot(tile)
	if not ns.PartyFloor then return INSET end
	local floor, powered = ns.PartyFloor(tile)
	if type(floor) ~= "number" or not powered then return INSET end
	return floor + ns.Pixel(tile) + FOOT_GAP
end

local function TileUnit(tile)
	local unit = Clean(rawget(tile, "displayedUnit")) or Clean(rawget(tile, "unit"))
	return type(unit) == "string" and unit or nil
end

local function Wrap() return ns.On("partyAuraWrap") end

-- What a frame's lanes hold, for its size now: each kind's icon size, how many in a row, how many in all. A tile's
-- row runs from SIDE in on the left to its heals' corner on the right (as wide as all of them): one of each kind of
-- debuff, then more of those you can remove, then more of the others, as many as fit. A card's lanes are beyond its glass: no limit but
-- the counts. With nothing you can remove, the others take the whole row. With the second row, twice the count.
local function Plan(frame, h)
	local tile, most = h.tile, MOST
	local sizes = tile and SizesFor(frame) or { removable = CARD_BIG, other = CARD_SMALL, mine = CARD_SMALL }
	local gap = tile and GAP or CARD_GAP
	local big, small, heals = Element(sizes.removable, true), Element(sizes.other, true), Element(sizes.mine, false)
	local removable = next(canRemove) ~= nil
	local row = { mine = most.mine }
	local corner = most.mine * (heals + gap)
	if tile then
		-- (one of each kind first, whatever the room: none is ever left out; then more of those you can remove, then
		-- more of the others, while they fit)
		local room = WidthOf(frame) - SIDE - INSET - corner
		row.removable, row.other = removable and 1 or nil, 1
		local used = (removable and big + gap or 0) + small + gap
		while removable and row.removable < most.removable and used + big + gap <= room do
			row.removable, used = row.removable + 1, used + big + gap
		end
		local cap = removable and most.other or most.alone
		while row.other < cap and used + small + gap <= room do
			row.other, used = row.other + 1, used + small + gap
		end
	else
		row.removable = removable and most.removable or nil
		row.other = removable and most.other or most.alone
	end
	local lines = Wrap() and 2 or 1
	local key = ("%d %d %d %d %s %s %s"):format(sizes.removable, sizes.other, sizes.mine,
		tile and math.floor(WidthOf(frame) + 0.5) or 0, tostring(row.removable), tostring(row.other), tostring(lines))
	return { sizes = sizes, gap = gap, big = big, small = small, heals = heals, corner = corner, row = row,
		lines = lines, key = key }
end

-- A frame's lanes made for its plan: a container per kind that shows any.
local function Build(frame, h, plan)
	local lanes, list = {}, {}
	local element = { removable = plan.big, other = plan.small, mine = plan.heals }
	for _, kind in ipairs({ "removable", "other", "mine" }) do
		local count = plan.row[kind]
		if count and count > 0 then
			local c, why = Container(frame, h.unit, kind, plan.sizes[kind], count * plan.lines,
				count * (element[kind] + plan.gap), plan.gap, h.tile)
			if not c then
				problem = problem or ((h.tile and "a tile: " or "a card: ") .. tostring(why))
				for _, made in ipairs(list) do made:Hide() end
				return false
			end
			lanes[kind] = c
			list[#list + 1] = c
		end
	end
	h.lanes, h.containers, h.built = lanes, list, plan.key
	h.size, h.big, h.heals, h.corner, h.most = plan.sizes.mine, plan.big, plan.heals, plan.corner, plan.row.mine
	return true
end

-- A frame's sizes, its second row or what you can remove changed: new containers (a container's sizes and counts are
-- set once, when its group is added), the old ones put away for good. Out of a fight only; in one it waits for the
-- end.
local function Rebuild(frame, h)
	local plan = Plan(frame, h)
	if plan.key == h.built then return end
	if InCombatLockdown() then
		h.stale = true
		return
	end
	h.stale = nil
	local old = h.containers or {}
	if not Build(frame, h, plan) then return end
	for _, c in ipairs(old) do
		if c.SetEnabled then pcall(c.SetEnabled, c, false) end
		c:Hide()
	end
	if #old > 0 then rebuilt = rebuilt + 1 end
end

-- How many of your heals a tile shows now: your buffs on its member that run out within SHORT, as its container's
-- filter lets through (read out of a fight, where they can be: the container's own icons can't say whether they
-- show). Unknown: as many as it may show.
local function Heals(h)
	local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
	local most = h.most or MOST.mine
	if not (get and h.unit) then return most end
	local count = 0
	for index = 1, 40 do
		local aura = Safe(get, h.unit, index, "HELPFUL|PLAYER")
		if aura == nil then break end
		if IsSecret(aura) or type(aura) ~= "table" then return most end
		local duration = Clean(Safe(function() return aura.duration end))
		if duration == nil then return most end
		if duration > 0 and duration <= SHORT then count = count + 1 end
	end
	return math.min(count, most)
end

-- (a region of the tile's that the client reports as protected stays where it is in a fight)
local function Locked(region)
	return InCombatLockdown() and Clean(Safe(region.IsProtected, region)) and true or false
end

-- The game's health text, centred on the health bar and above Serene's icons, with a soft shadow: whatever the
-- icons cover, never the text. (A tile is too short for a band of its own: the name above, the icons' row below.
-- The text is moved onto a frame of Serene's over the icons, once, out of a fight; the game keeps writing it.)
local function Text(tile, h)
	local text = rawget(tile, "statusText")
	if not IsRegion(text) or Locked(text) then return end
	if not h.over and not InCombatLockdown() then
		local over = CreateFrame("Frame", nil, tile)
		over:SetAllPoints(tile)
		over:SetFrameLevel((Clean(Safe(tile.GetFrameLevel, tile)) or 0) + 8)
		if pcall(text.SetParent, text, over) then h.over = over end
		pcall(text.SetShadowColor, text, 0, 0, 0, 0.9)
		pcall(text.SetShadowOffset, text, 1, -1)
	end
	local floor = ns.PartyFloor and ns.PartyFloor(tile)
	pcall(text.ClearAllPoints, text)
	pcall(text.SetPoint, text, "CENTER", tile, "CENTER", 0, (type(floor) == "number" and floor or 0) / 2)
	pcall(text.SetJustifyH, text, "CENTER")
end

-- The name at the top left, as far in as the debuffs (after the role's icon when it shows one), short of the top
-- right, where the client draws the dispel status (cursed, diseased...) at the tile's debuff size.
local function Name(tile)
	local name = rawget(tile, "name")
	if not IsRegion(name) or Locked(name) then return end
	local role = rawget(tile, "roleIcon")
	local status = Clean(Safe(tile.GetDebuffAuraSize, tile))
	status = type(status) == "number" and status or NATIVE_AURA
	pcall(name.ClearAllPoints, name)
	if IsRegion(role) and Clean(Safe(role.IsShown, role)) and not Locked(role) then
		pcall(role.ClearAllPoints, role)
		pcall(role.SetPoint, role, "TOPLEFT", tile, "TOPLEFT", SIDE, -INSET)
		pcall(name.SetPoint, name, "TOPLEFT", role, "TOPRIGHT", 1, 0)
	else
		pcall(name.SetPoint, name, "TOPLEFT", tile, "TOPLEFT", SIDE, -INSET)
	end
	pcall(name.SetPoint, name, "TOPRIGHT", tile, "TOPRIGHT", -INSET - status - 2, -INSET)
	pcall(name.SetJustifyH, name, "LEFT")
end

-- Edit Mode: every lane full ------------------------------------------------------------------------------------------

-- (while Edit Mode is open the game hands the lanes' containers a few samples of its own, yours on every frame: the
-- containers are put away meanwhile, and each lane is drawn full by hand, in its place, as many as it may show. Only a
-- picture: no clicks, no tooltips.)
local DISPEL_KINDS = { "Magic", "Curse", "Disease", "Poison", "None" }

-- The kinds a lane's samples take in turn: those you can remove, the rest (every kind when you can remove none).
local function SampleKinds(kind)
	local list = {}
	for _, k in ipairs(DISPEL_KINDS) do
		local yours = canRemove[k] and true or false
		if (kind == "removable" and yours) or (kind == "other" and not yours) then list[#list + 1] = k end
	end
	return #list > 0 and list or DISPEL_KINDS
end

-- A lane's samples painted and laid out from its corner, rows as long as its own; the lane as large as they reach,
-- as a container is, so the next along its row hangs from its end.
local function Arrange(lane, flow, across, down)
	local s = lane.sereneSample
	local look = Look()
	local colors = ns.AuraKindColors and ns.AuraKindColors(look) or {}
	local step = s.element + s.gap
	local x, y = across == "Right" and 1 or -1, down == "Up" and 1 or -1
	for index, icon in ipairs(s.icons) do
		if icon.p and ns.AuraIcon then
			local c = icon.kind and colors[icon.kind]
			ns.AuraIcon.Sample(icon.p, ns.AuraIcon.Picture(icon.kind or "short", index), c and { c:GetRGBA() } or nil,
				(index * 0.27) % 0.9)
		end
		icon.b:ClearAllPoints()
		icon.b:SetPoint(flow, lane, flow, x * ((index - 1) % s.per) * step, y * math.floor((index - 1) / s.per) * step)
	end
	local across_, rows = math.min(#s.icons, s.per), math.ceil(#s.icons / s.per)
	lane:SetSize(math.max(1, across_ * step - s.gap), math.max(1, rows * step - s.gap))
end

-- A lane's sample: count icons of a kind (Serene's own, UnitAuras' make), per to a row.
local function SampleLane(frame, kind, size, count, per, gap)
	local lane = CreateFrame("Frame", nil, frame)
	lane:SetFrameLevel((Clean(Safe(frame.GetFrameLevel, frame)) or 0) + 4)
	local harmful = kind ~= "mine"
	local make = ns.AuraIconMaker and ns.AuraIconMaker(kind, size, harmful)
	local kinds = harmful and SampleKinds(kind) or nil
	local s = { element = Element(size, harmful), gap = gap, per = math.max(1, per), icons = {} }
	for index = 1, count do
		local b = CreateFrame("Frame", nil, lane)
		s.icons[index] = { b = b, p = make and make(b), kind = kinds and kinds[(index - 1) % #kinds + 1] }
	end
	lane.sereneSample = s
	lane:Hide()
	return lane
end

-- A frame's sample lanes for its plan now (made again when it changes, as its containers are).
local function Samples(frame, h)
	local plan = Plan(frame, h)
	if h.sample and h.sample.key == plan.key then return h.sample.lanes end
	if h.sample then
		for _, lane in pairs(h.sample.lanes) do lane:Hide() end
	end
	local lanes = {}
	for _, kind in ipairs({ "removable", "other", "mine" }) do
		local count = plan.row[kind]
		if count and count > 0 then
			lanes[kind] = SampleLane(frame, kind, plan.sizes[kind], count * plan.lines, count, plan.gap)
		end
	end
	h.sample = { key = plan.key, lanes = lanes }
	return lanes
end

-- (a lane at its place, flowing from that corner, rows as long as its own: a container, laid out by the game, or a
-- sample of one, laid out here the same way)
local function Lane(c, flow, across, down, ...)
	if not c then return end
	c:ClearAllPoints()
	c:SetPoint(...)
	if c.sereneSample then return Arrange(c, flow, across, down) end
	Flow(c, flow, FLOW and FLOW[across], FLOW and FLOW[down], c.sereneLine)
end

-- A party card's lanes, beyond its glass's right end: the debuffs level with its bars (those you can remove, then
-- the others hanging from their end), your heals level with its name above them; the missing buffs after your heals.
local function HealthOf(frame)
	local holder = rawget(frame, "HealthBarContainer")
	local bar = type(holder) == "table" and rawget(holder, "HealthBar") or rawget(frame, "HealthBar")
	return IsRegion(bar) and bar or nil
end

local function CardLanes(health, lanes)
	Lane(lanes.removable, "TOPLEFT", "Right", "Down", "TOPLEFT", health, "TOPRIGHT", CARD_DOCK, 0)
	if lanes.removable then
		Lane(lanes.other, "TOPLEFT", "Right", "Down", "TOPLEFT", lanes.removable, "TOPRIGHT", CARD_GAP, 0)
	else
		Lane(lanes.other, "TOPLEFT", "Right", "Down", "TOPLEFT", health, "TOPRIGHT", CARD_DOCK, 0)
	end
	Lane(lanes.mine, "BOTTOMLEFT", "Right", "Up", "BOTTOMLEFT", health, "TOPRIGHT", CARD_DOCK, 1)
end

local function PlaceCard(frame, h, samples)
	local health = HealthOf(frame)
	if not health then return end
	CardLanes(health, h.lanes)
	if samples then CardLanes(health, samples) end
	if h.row and not InCombatLockdown() then
		h.row:ClearAllPoints()
		h.row:SetPoint("BOTTOMLEFT", health, "TOPRIGHT", CARD_DOCK + Heals(h) * (h.heals + CARD_GAP), 1)
	end
end

-- A frame laid out again (a tile's power line shown or gone, Edit Mode's sizes, a role; the second row; what you can
-- remove): new containers if its plan changed, then its lanes placed. On a tile: the foot's row on the health once
-- more (those you can remove from the left, the others hanging from their end, your heals from the right), the health
-- text centred, the name at the top left. (The row of missing buffs is a secure frame's parent: it moves only out of a
-- fight, when Ghosts draws it again; it goes after your heals.)
local function TileLanes(tile, lanes, foot)
	Lane(lanes.removable, "BOTTOMLEFT", "Right", "Up", "BOTTOMLEFT", tile, "BOTTOMLEFT", SIDE, foot)
	if lanes.removable then
		Lane(lanes.other, "BOTTOMLEFT", "Right", "Up", "BOTTOMLEFT", lanes.removable, "BOTTOMRIGHT", GAP, 0)
	else
		Lane(lanes.other, "BOTTOMLEFT", "Right", "Up", "BOTTOMLEFT", tile, "BOTTOMLEFT", SIDE, foot)
	end
	Lane(lanes.mine, "BOTTOMRIGHT", "Left", "Up", "BOTTOMRIGHT", tile, "BOTTOMRIGHT", -INSET, foot)
end

local function Place(frame)
	if not active or IsSecret(frame) or type(frame) ~= "table" then return end
	local h = holders[frame]
	if not h then return end
	Rebuild(frame, h)
	-- (in Edit Mode its samples too, in the containers' place)
	local samples = sampling and Samples(frame, h) or nil
	if h.sample then
		for _, lane in pairs(h.sample.lanes) do lane:SetShown(samples ~= nil) end
	end
	if not h.tile then return PlaceCard(frame, h, samples) end
	local tile = frame
	local foot = Foot(tile)
	TileLanes(tile, h.lanes, foot)
	if samples then TileLanes(tile, samples, foot) end
	Text(tile, h)
	Name(tile)
	if h.row and not InCombatLockdown() then
		h.row:ClearAllPoints()
		h.row:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -INSET - Heals(h) * (h.heals + GAP), foot)
	end
end

local function Tile(tile)
	if not active or IsSecret(tile) or type(tile) ~= "table" or holders[tile] then return end
	local h = { tile = true, unit = TileUnit(tile) }
	if not Build(tile, h, Plan(tile, h)) then return end
	holders[tile] = h
	Place(tile)
end
ns.PartyAurasTile = Tile -- (Party.lua: each tile it dresses)

local function Card(index)
	local party = _G.PartyFrame
	local frame = type(party) == "table" and rawget(party, "MemberFrame" .. index) or nil
	if type(frame) ~= "table" or holders[frame] or not HealthOf(frame) then return end
	local unit = Clean(rawget(frame, "unit"))
	local h = { unit = type(unit) == "string" and unit or ("party" .. index) }
	if not Build(frame, h, Plan(frame, h)) then return end
	holders[frame] = h
	Place(frame)
	local game = rawget(frame, "AuraFrameContainer")
	if IsRegion(game) and game.SetScale then
		pcall(ns.Silence, game)
		silenced = silenced + 1
	end
end

local function Cards()
	if InCombatLockdown() then return end
	for index = 1, 4 do pcall(Card, index) end
end

ns.PartyAurasPlace = Place -- (Party.lua: each time it lays a tile out)

-- What they lack of your class's buffs: Serene's own buttons on each frame (out of a fight) ----------------------------

-- (each is a secure button of its own with the member as its unit, so a click casts the buff on them; buttons like
-- these can't be shown, hidden or given another unit in a fight, so they are put away before it starts)
local function GhostTip(b)
	local g, h = b.ghost, b.holder
	if not g then return end
	GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
	GameTooltip:SetText(tostring(g.name), GOLD[1], GOLD[2], GOLD[3])
	local who = h and h.unit and Clean(Safe(UnitName, h.unit))
	local muted = ns.MUTED_RGB
	GameTooltip:AddLine(("Missing on %s. Click to cast it."):format(who or "them"), muted[1], muted[2], muted[3])
	GameTooltip:Show()
end

local function GhostButton(h, index)
	local b = h.ghosts[index]
	if b then return b end
	b = CreateFrame("Button", nil, h.row, "SecureActionButtonTemplate")
	b:RegisterForClicks("AnyUp", "AnyDown") -- (both: it acts on whichever the game's key-down setting says)
	b.holder = h
	b.ring = b:CreateTexture(nil, "BACKGROUND", nil, -1)
	b.ring:SetAllPoints()
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.mask = b:CreateMaskTexture()
	pcall(b.mask.SetTexture, b.mask, DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	b.mask:SetAllPoints(b.icon)
	b:SetScript("OnEnter", GhostTip)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	h.ghosts[index] = b
	return b
end

-- A frame's row of them, after your heals: on a tile's foot growing left, on a card's upper lane growing right (Place
-- puts it there).
local function GhostRow(frame, h)
	if h.row then return h.row end
	local row = CreateFrame("Frame", nil, frame)
	row:SetFrameLevel((Clean(Safe(frame.GetFrameLevel, frame)) or 0) + 6)
	if h.tile then
		row:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -INSET, Foot(frame))
	else
		row:SetPoint("BOTTOMLEFT", HealthOf(frame) or frame, "TOPRIGHT", CARD_DOCK, 1) -- (PlaceCard: after the heals)
	end
	row:SetSize(1, 1)
	row:Hide()
	h.row, h.ghosts = row, {}
	return row
end

local function Draw(frame, h, list)
	local row = GhostRow(frame, h)
	local look = Look()
	local ring = (look.ring == "all" and (look.width or 1) or 0) * ns.Pixel(row)
	local element = (h.size or CARD_SMALL) + 2 * ring -- (the size of your heals: they follow them)
	for index, g in ipairs(list) do
		local b = GhostButton(h, index)
		b.ghost = g
		b:SetAttribute("type1", "spell")
		b:SetAttribute("spell", g.spell)
		b:SetAttribute("unit", h.unit)
		b:SetSize(element, element)
		b:ClearAllPoints()
		local step = (index - 1) * (element + GAP)
		if h.tile then
			b:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -step, 0)
		else
			b:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", step, 0)
		end
		b.icon:ClearAllPoints()
		b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", ring, -ring)
		b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -ring, ring)
		b.icon:SetTexture(g.icon or QUESTION)
		b.icon:SetTexCoord(TRIM, 1 - TRIM, TRIM, 1 - TRIM)
		b.icon:SetDesaturated(true)
		b.icon:SetVertexColor(GHOST_DIM, GHOST_DIM, GHOST_DIM)
		if look.round and not b.masked then
			b.masked = pcall(b.icon.AddMaskTexture, b.icon, b.mask)
		elseif not look.round and b.masked then
			pcall(b.icon.RemoveMaskTexture, b.icon, b.mask)
			b.masked = false
		end
		b.ring:SetTexture(look.round and DISC or FLAT)
		b.ring:SetVertexColor(ns.LINE[1], ns.LINE[2], ns.LINE[3], 0.5)
		b.ring:SetShown(ring > 0)
		b:Show()
	end
	for index = #list + 1, #h.ghosts do h.ghosts[index]:Hide() end
	row:SetSize(math.max(1, #list * (element + GAP)), element)
	row:SetShown(#list > 0 and not sampling) -- (in Edit Mode the lanes are samples, full: nothing beside them)
end

local function Ghosts()
	due = false
	if not active or InCombatLockdown() then return end
	local on = ns.On("partyGhosts") and ns.MissingGroupBuffs
	for frame, h in pairs(holders) do
		local list = {}
		if on and h.unit then list = ns.MissingGroupBuffs(h.unit) end
		if list then pcall(Draw, frame, h, list) end -- (nil: their buffs can't be read; what was shown stays)
		pcall(Place, frame)
	end
end

local function Soon()
	if due or not active then return end
	due = true
	C_Timer.After(LATER, Ghosts)
end

-- (before the fight locks them)
local function PutGhostsAway()
	for _, h in pairs(holders) do
		if h.row then h.row:Hide() end
	end
end

local function Watched(unit)
	if type(unit) ~= "string" then return false end
	for _, h in pairs(holders) do
		if h.unit == unit then return true end
	end
	return false
end

-- The game's own icons on the tiles ---------------------------------------------------------------------------------------

-- (the client draws them itself, out of reach of any addon: only the game's raid-frame options for buffs and debuffs
-- take them away. Off while Serene's are on, what they were kept and given back when Serene's go; changed out of a
-- fight only)
local function GameIcons()
	if InCombatLockdown() then
		iconsLater = true
		return
	end
	iconsLater = false
	local saved = ns.db.partyGameIcons
	if ns.On("party") and ns.On("partyAuras") then
		saved = type(saved) == "table" and saved or {}
		local changed = false
		for _, name in ipairs(GAME_ICONS) do
			local value = GetVar(name)
			if value ~= nil and value ~= "0" then
				saved[name] = saved[name] or value
				SetVar(name, "0")
				changed = true
			end
		end
		ns.db.partyGameIcons = next(saved) and saved or nil
		if changed then
			ns.Print("the raid frames' own buff and debuff icons are off while Serene's show (/serene partyauras off "
				.. "gives them back)")
		end
	elseif type(saved) == "table" then
		for name, value in pairs(saved) do SetVar(name, value) end
		ns.db.partyGameIcons = nil
	end
end

-- A tile showing another member now (the game sorts and reuses them): its containers follow.
local function Follow(tile, unit)
	if not active or IsSecret(tile) or type(tile) ~= "table" then return end
	local h = holders[tile]
	if not h then return end
	unit = Clean(unit)
	if type(unit) ~= "string" then unit = nil end
	h.unit = unit
	for _, c in ipairs(h.containers) do
		if unit then
			pcall(c.SetUnit, c, unit)
			pcall(c.UpdateAllAuras, c)
		end
		pcall(c.SetShown, c, unit ~= nil and not sampling)
	end
	Soon()
end

-- What you can remove changed (a new spell, a pet): the lanes' filters again, out of a fight, and the lanes made
-- again where that changes what they hold.
local function Filter()
	if InCombatLockdown() then
		pending = true
		return
	end
	pending = false
	Learn()
	for frame, h in pairs(holders) do
		for kind, c in pairs(h.lanes) do
			pcall(c.SetAuraGroupCandidateFilters, c, kind, Filters(kind))
			pcall(c.SetAuraGroupEnabled, c, kind, Enabled(kind))
		end
		pcall(Place, frame) -- (something removable now, or nothing more: the lanes made again)
	end
end

-- Edit Mode opened (the samples in, the containers and the missing buffs away) or closed (the other way round). Never
-- in a fight.
local function Sampling(open)
	if not active then return end
	open = (open and not InCombatLockdown()) and true or false
	if open == sampling then return end
	sampling = open
	for frame, h in pairs(holders) do
		for _, c in ipairs(h.containers or {}) do pcall(c.SetShown, c, h.unit ~= nil and not open) end
		if open and h.row then h.row:Hide() end
		local ok, why = xpcall(function() Place(frame) end, ns.Traced)
		-- (drawn, or if that fails its containers back, never nothing; why said once)
		if not ok and open then
			for _, c in ipairs(h.containers or {}) do pcall(c.SetShown, c, h.unit ~= nil) end
			why = tostring(why)
			if not sampleProblem then
				ns.Print("party auras: Edit Mode's samples couldn't be drawn: " .. why:match("^[^\n]*"))
				ns.Keep("probeSamples", "party auras: " .. why)
			end
			sampleProblem = why:match("^[^\n]*")
		end
	end
	if not open then Ghosts() end
end

local function Refresh()
	if not active or InCombatLockdown() then return end
	if ns.AuraIconsDress then ns.AuraIconsDress() end
	Ghosts() -- (and each frame placed: made again with the second row switched)
end

-- (a change to one of the frames' members that may change what they lack: their auras, death, a druid's form)
local WATCH = { UNIT_AURA = true, UNIT_HEALTH = true, UNIT_CONNECTION = true, UNIT_FLAGS = true, UNIT_DISPLAYPOWER = true }

local function Init()
	GameIcons()
	if not (ns.On("party") and ns.On("partyAuras")) then
		if iconsLater then -- (a reload in a fight: given back once it is over)
			local wait = CreateFrame("Frame")
			pcall(wait.RegisterEvent, wait, "PLAYER_REGEN_ENABLED")
			wait:SetScript("OnEvent", function(self)
				self:UnregisterAllEvents()
				GameIcons()
			end)
		end
		return
	end
	active = true
	Learn()
	Cards()
	if type(_G.CompactUnitFrame_SetUnit) == "function" then
		hooksecurefunc("CompactUnitFrame_SetUnit", function(tile, unit) pcall(Follow, tile, unit) end)
	end
	-- (the role's icon shown or gone: the name after it, or at the margin)
	if type(_G.CompactUnitFrame_UpdateRoleIcon) == "function" then
		hooksecurefunc("CompactUnitFrame_UpdateRoleIcon", function(tile) pcall(Place, tile) end)
	end
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED",
		"UNIT_PET" }) do
		pcall(events.RegisterEvent, events, event)
	end
	events:SetScript("OnEvent", function(_, event, unit)
		Soon()
		if event == "SPELLS_CHANGED" or (event == "UNIT_PET" and unit == "player") then return Filter() end
		if event == "PLAYER_REGEN_ENABLED" then
			if pending then Filter() end
			if iconsLater then GameIcons() end
			for frame, h in pairs(holders) do
				if h.stale then pcall(Place, frame) end
			end
		end
		Cards()
	end)
	local missing = CreateFrame("Frame")
	for event in pairs(WATCH) do pcall(missing.RegisterEvent, missing, event) end
	for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_MOUNT_DISPLAY_CHANGED" }) do
		pcall(missing.RegisterEvent, missing, event)
	end
	missing:SetScript("OnEvent", function(_, event, unit)
		if event == "PLAYER_REGEN_DISABLED" then
			Sampling(false) -- (Edit Mode's samples gone, the containers back, before the fight)
			return PutGhostsAway()
		end
		if InCombatLockdown() then return end
		if WATCH[event] and not Watched(unit) and unit ~= "player" then return end
		Soon()
	end)
	ns.OnEditMode(Sampling)
end

-- /serene debug: the containers made, the game's holders put away.
function ns.PartyAurasDebug()
	if not active then
		return ns.Print("party auras: the game's" .. (problem and (" — " .. problem) or " (Serene's are off)"))
	end
	local tiles, cards = 0, 0
	for _, h in pairs(holders) do
		if h.tile then tiles = tiles + 1 else cards = cards + 1 end
	end
	local kinds = {}
	for kind in pairs(canRemove) do kinds[#kinds + 1] = kind end
	table.sort(kinds)
	local ghosts = 0
	for _, h in pairs(holders) do
		for _, b in ipairs(h.ghosts or {}) do
			if b:IsShown() and h.row:IsShown() then ghosts = ghosts + 1 end
		end
	end
	local off = {}
	for _, name in ipairs(GAME_ICONS) do off[#off + 1] = name .. " " .. tostring(GetVar(name)) end
	-- (each lane's size as the game made it, on one tile and one card that show someone: an empty lane should be
	-- nothing wide, or the next one along its row starts late)
	local shown = {}
	for frame, h in pairs(holders) do
		local what = h.tile and "tile" or "card"
		if not shown[what] and h.unit and Clean(Safe(frame.IsVisible, frame)) then
			shown[what] = true
			local lanes = {}
			for _, kind in ipairs({ "removable", "other", "mine" }) do
				local c = h.lanes[kind]
				if c then
					local w, ht = Safe(c.GetSize, c)
					local function Say(v) return IsSecret(v) and "secret" or (type(v) == "number" and ("%.1f"):format(v)) or "?" end
					lanes[#lanes + 1] = ("%s %sx%s"):format(kind, Say(w), Say(ht))
				end
			end
			ns.Print(("party auras: a %s's lanes (%s): %s"):format(what, tostring(h.unit), table.concat(lanes, ", ")))
		end
	end
	ns.Print(("party auras: %d tiles (%d rebuilt for Edit Mode's sizes), %d cards, %d of the game's holders away (%s); "
		.. "%d missing buffs shown; you remove %s%s"):format(tiles, rebuilt, cards, silenced, table.concat(off, ", "), ghosts,
		#kinds > 0 and table.concat(kinds, ", ") or "nothing", problem and (" — problem: " .. problem) or ""))
	if sampleProblem then ns.Print("party auras: Edit Mode's samples failed: " .. sampleProblem) end
end

ns.PartyAurasHolders = function() return holders end -- (tests)

table.insert(ns.modules, { init = Init, refresh = Refresh })

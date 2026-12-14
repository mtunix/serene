local _, ns = ...
local Safe, Clean = ns.Safe, ns.Clean

-- Serene's own frame for your buffs and debuffs (the game's put away; Auras.lua dresses the others' auras).
-- Built on the game's aura containers (patch 12.1): Serene makes each icon (round, a ring, a dark edge, the time, the
-- count) and hands its parts to the container; the game itself fills them, in a fight too, where addons may read
-- nothing of your auras. So every icon, time and count is the game's own, always right; Serene never has to guess.
--   - What matters now, full size: what is short (a proc, a shield, a heal over time). What is long and steady (an
--     hour of Fortitude, an aura, Well Fed) in a row of small rings under them.
--     (The containers can't keep an aura out of one group because another took it: so the small row leaves out the
--     buffs Serene has seen to be short, out of a fight. One never seen before may show in both rows, once.)
--     A long buff that counts charges (Lightning Shield) never steps back: its charges are what to watch. It stands
--     at full size first, beside the weapon enchants.
--   - Time as a shape: the icon and its ring darken as the time runs out (the game's own swipe). The number in the
--     last stretch (or always, or never), soft white in the last seconds.
--   - World buffs (Songflower, Rallying Cry, Might of Stormwind, Darkmoon Faire, Dire Maul...) on a shelf of their
--     own, a fuller gold ring, their time always shown. Folded into the one running out soonest, "+7" on it for the
--     others; the mouse over it spreads them all out, and they fold again a moment after it leaves (out of a fight).
--   - Debuffs by what you can do: those you can remove (your class's cleanse, learned) first, in their kind's colour;
--     the rest after them, a quiet grey ring.
--   - What is missing: your class's buffs that have dropped (Hints.lua knows them) as faint grey icons beside the
--     row; a click casts it (out of a fight).
-- Under the mouse the game's tooltip; right click cancels (the game's own button does it, in a fight too).
-- Where Edit Mode puts the game's buff frame, growing as it is set there (Icon Wrap up or down, Icon Direction left or
-- right): over your frame, up from it. Its rows as wide as Edit Mode's box for it (Icon Limit, Icon Size, Padding).
-- The debuffs beyond them, by your portrait, at Edit Mode's debuff frame (as that is set) or where you put them.
-- While Edit Mode is open, a full raid's auras are shown (samples, by hand, as
-- many as the game shows), to see how far the rows reach. Fade.lua fades it with the buffs. Everything on Serene's page ("Buffs");
-- /serene aurasmove to place them.

local MEDIA = "Interface\\AddOns\\Serene\\Media\\"
local DISC = MEDIA .. "AuraDisc" -- (one soft-edged circle: a missing buff's mask and ring)
local FLAT = "Interface\\Buttons\\WHITE8X8"
local GOLD = ns.GOLD_RGB
local SOFT, MUTED, LINE = ns.SOFT_RGB, ns.MUTED_RGB, ns.LINE
local GREY = { 0.52, 0.52, 0.55 }
local TRIM = 0.08                -- the icon's baked-in edge trimmed away, on each side
local GAP = 5                    -- between two icons
local ROW_GAP = 5                -- between two rows
local ARROW = 15                 -- the game's collapse arrow, the buff frame's right 15 (Edit Mode's box leaves it out)
local SMALL_GAP = 4
local TIME_GAP = 2               -- between an icon and its time under it
local ON_EDGE = 1                -- the time on the icon: this far above its lower edge
local COUNT_AT = { 2, -1 }        -- the count from the icon's lower right
local LOW = 10                   -- the last seconds: the time in soft white
local LINGER = 0.5               -- the world buffs spread out this long after the mouse leaves them
local GHOST_DIM = 0.8            -- (a missing buff: its own icon in grayscale, a little dimmed)
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"

-- World buffs (by spell): kept on their own shelf.
local WORLD = {
	[22888] = true, -- Rallying Cry of the Dragonslayer
	[16609] = true, -- Warchief's Blessing
	[460939] = true, [460940] = true, -- Might of Stormwind (the Alliance's, for Rend's head; the second hastes melee only)
	[24425] = true, -- Spirit of Zandalar
	[15366] = true, -- Songflower Serenade
	[22817] = true, [22818] = true, [22820] = true, -- Fengus' Ferocity, Mol'dar's Moxie, Slip'kik's Savvy
	[23735] = true, [23736] = true, [23737] = true, [23738] = true, -- Sayge's Dark Fortunes
	[23766] = true, [23767] = true, [23768] = true, [23769] = true,
	[349981] = true, -- Supercharged Chronoboon Displacer
}
-- Long buffs that count charges, kept at full size whatever their length (the small row shows no count): every rank.
local KEEP = {
	[324] = true, [325] = true, [905] = true, [945] = true, [8134] = true, [10431] = true, [10432] = true, -- Lightning Shield
}
-- What your class can remove, by the spell that does it (any rank; a pet's for the warlock's felhunter).
local DISPELS = {
	PRIEST = { { 527, "Magic" }, { 988, "Magic" }, { 528, "Disease" }, { 552, "Disease" } },
	PALADIN = { { 1152, "Poison", "Disease" }, { 4987, "Magic", "Poison", "Disease" } },
	DRUID = { { 2782, "Curse" }, { 8946, "Poison" }, { 2893, "Poison" } },
	SHAMAN = { { 526, "Poison" }, { 2870, "Disease" } },
	MAGE = { { 475, "Curse" } },
	WARLOCK = { { 19505, "Magic", pet = true }, { 19731, "Magic", pet = true }, { 19734, "Magic", pet = true },
		{ 19736, "Magic", pet = true } },
}

local AuraIcon = ns.AuraIcon -- (each icon's parts and its look, as the target's: Auras.lua)
local active = false
local problem               -- why Serene's frame couldn't be made, or a part of it (then the game's stays)
local buffs, debuffs        -- the two containers (global names, for Fade.lua: SereneAuras, SereneDebuffs)
local ghostRow
local made = setmetatable({}, { __mode = "k" }) -- each icon the containers made -> its parts
local canRemove = {}
local ghosts, ghostIcons = {}, {}
local movers
local pending = false       -- something to apply once out of the fight
local folded = false        -- the world shelf folded into its first icon
local worldCount            -- the world buffs you carry (read out of a fight, kept through one; nil: never read)
local feel                  -- the frame over the world buffs that feels the mouse
local sampling = false      -- Edit Mode open: a full raid's auras drawn by hand, the containers put away
local samples               -- the frames those rows are drawn on
local sampleProblem         -- why they couldn't be drawn (then the containers stay, with the game's few samples)

local function S(key, fallback)
	local value = ns.db and ns.db[key]
	if value == nil then return fallback end
	return value
end

local function Num(key, fallback, low, high)
	local value = tonumber(S(key, fallback)) or fallback
	return math.max(low, math.min(high, math.floor(value + 0.5)))
end

local function Style()
	return ns.AuraStyle and ns.AuraStyle.Look() or { round = true, ring = "all", width = 1, quiet = true,
		time = "outline", on = false, font = 0, edge = true, dim = true }
end

-- (in a fight by either sign: your auras can't be read then, and secure frames can't be touched)
local function Fighting()
	return InCombatLockdown() or Clean(Safe(UnitAffectingCombat, "player")) and true or false
end

-- What the game names its pieces ---------------------------------------------------------------------------------------

local SORT_BY = _G.AuraContainerSortMethod and _G.AuraContainerSortMethod.Expiration or nil
local SORT_WAY = _G.AuraContainerSortDirection and _G.AuraContainerSortDirection.Normal or nil
local FLOW = AnchorUtil and AnchorUtil.FlowDirection
local AXIS = AnchorUtil and AnchorUtil.FlowLayoutAxis
local REMAINING = Enum.DurationTextBindingProperty and Enum.DurationTextBindingProperty.RemainingDuration or 0
local ENCHANT_SLOT = _G.AuraContainerItemEnchantmentSlot
local ENCHANT_PLACE = _G.CustomAuraContainerItemEnchantmentPlacement

-- Sizes ----------------------------------------------------------------------------------------------------------------

local function Debuff(kind) return kind == "removable" or kind == "other" end

-- Each kind of icon: how large its picture, how thick its ring (pixels), whether its time shows.
local function Measure(kind, look)
	local size, width, timed = Num("auraSize", 30, 16, 64), look.width, true
	if kind == "small" then
		size, width, timed = Num("auraSmall", 16, 8, 32), 1, false
	elseif kind == "world" then
		width = look.width + 1
	elseif Debuff(kind) then
		size = Num("auraDebuffSize", 34, 16, 64)
	end
	local ringed = look.ring == "all" or kind == "world" or (Debuff(kind) and look.ring == "debuffs")
	if not ringed then width = 0 end
	return size, width, timed and look.time ~= "none" and S("auraTimeWhen", "soon") ~= "never"
end

-- How much room the time under an icon takes.
local function Under(look, timed)
	if not timed or look.on then return 0 end
	local font = look.font > (ns.AURA_FONT_AUTO or 6) and look.font or 9
	return font + TIME_GAP + 2
end

-- Colours --------------------------------------------------------------------------------------------------------------

-- The time's colour by how long is left (the game samples it, the time itself stays secret): soft white in the last
-- seconds, muted after; shown in its last stretch only, unless always.
local curves = {}
local function TimeCurve(always)
	local key = (always and "always" or S("auraTimeWhen", "soon")) .. ":" .. Num("auraSoon", 60, 5, 1800)
	if curves[key] then return curves[key] end
	if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return nil end
	local ok, curve = pcall(C_CurveUtil.CreateColorCurve)
	if not ok or not curve then return nil end
	if Enum.LuaCurveType and Enum.LuaCurveType.Step then pcall(curve.SetType, curve, Enum.LuaCurveType.Step) end
	pcall(curve.AddPoint, curve, 0, CreateColor(SOFT[1], SOFT[2], SOFT[3], 1))
	pcall(curve.AddPoint, curve, LOW, CreateColor(MUTED[1], MUTED[2], MUTED[3], 1))
	if not always and S("auraTimeWhen", "soon") == "soon" then
		pcall(curve.AddPoint, curve, Num("auraSoon", 60, 5, 1800), CreateColor(MUTED[1], MUTED[2], MUTED[3], 0))
	end
	curves[key] = curve
	return curve
end

-- A debuff's ring in its kind's colour (the game colours it: the kind may be secret).
local function KindColors(look)
	local map = {}
	local kinds = ns.AuraStyle and ns.AuraStyle.KINDS or {}
	for _, kind in ipairs({ "Magic", "Curse", "Disease", "Poison", "Bleed", "Enrage", "None" }) do
		local c
		if look.quiet then
			c = kinds[kind:lower()] or (ns.AuraStyle and ns.AuraStyle.DEBUFF) or { 0.82, 0.34, 0.3 }
		else
			local game = _G.DebuffTypeColor and (_G.DebuffTypeColor[kind] or _G.DebuffTypeColor.none)
			c = game and { game.r, game.g, game.b } or { 0.8, 0.3, 0.3 }
		end
		map[kind] = CreateColor(c[1], c[2], c[3], 0.9)
	end
	return map
end
ns.AuraKindColors = KindColors -- (the target's and focus's debuffs too, UnitAuras.lua)

-- (a debuff's ring coloured by its kind: one you can remove; any, when they aren't told apart)
local function ByKind(kind)
	return kind == "removable" or (kind == "other" and not (S("auraDispel", true) and next(canRemove)))
end

local function RingColor(kind)
	if kind == "world" then return GOLD[1], GOLD[2], GOLD[3], 1 end
	if kind == "enchant" then
		local c = ns.AuraStyle and ns.AuraStyle.ENCHANT or { 0.7, 0.5, 0.92 }
		return c[1], c[2], c[3], 0.9
	end
	if kind == "other" then return GREY[1], GREY[2], GREY[3], 0.9 end
	return GOLD[1], GOLD[2], GOLD[3], LINE[4] or 0.8
end

-- Each icon --------------------------------------------------------------------------------------------------------------

local function TimeFont(text, look)
	local font = Clean(select(1, Safe(GameFontNormalSmall.GetFont, GameFontNormalSmall))) or STANDARD_TEXT_FONT
	local size = look.font > (ns.AURA_FONT_AUTO or 6) and look.font or 9
	pcall(text.SetFont, text, font, size, "OUTLINE")
	pcall(text.SetShadowColor, text, 0, 0, 0, 0.4)
	pcall(text.SetShadowOffset, text, 1, -1)
end

-- An icon laid out for the look chosen (when made, and again when the look changes, out of a fight): Auras.lua's
-- look for Serene's own icons, then the time.
local function Dress(button, p)
	local look = Style()
	local size, width, timed = Measure(p.kind, look)
	AuraIcon.Dress(button, p, look, size, width, { ring = { RingColor(p.kind) }, harmful = Debuff(p.kind),
		byKind = ByKind(p.kind), colors = KindColors, dim = p.kind ~= "small", count = COUNT_AT })
	p.count:SetShown(p.kind ~= "small")
	TimeFont(p.time, look)
	p.time:ClearAllPoints()
	if look.on then
		p.time:SetPoint("BOTTOM", button, "BOTTOM", 0, ON_EDGE)
	else
		p.time:SetPoint("TOP", button, "BOTTOM", 0, -TIME_GAP)
	end
	if timed then
		local curve = TimeCurve(p.kind == "world")
		local options = curve and { textColor = { curve = curve, property = REMAINING } } or nil
		pcall(button.SetDurationText, button, p.time, options)
		p.time:Show()
	else
		pcall(button.ClearDurationText, button)
		p.time:SetText("")
		p.time:Hide()
	end
end

-- (on the folded world buff: how many more it stands for, "+7", gold at its top right; nil or none: hidden)
local function Badge(button, p, more)
	if not p.more then
		if not more or more < 1 then return end
		p.more = p.words:CreateFontString(nil, "OVERLAY")
		local font = Clean(select(1, Safe(GameFontNormalSmall.GetFont, GameFontNormalSmall))) or STANDARD_TEXT_FONT
		pcall(p.more.SetFont, p.more, font, 10, "OUTLINE")
		p.more:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
		p.more:SetPoint("TOPRIGHT", button, "TOPRIGHT", 3, 2)
	end
	local shown = more ~= nil and more >= 1
	p.more:SetText(shown and ("+" .. more) or "")
	p.more:SetShown(shown)
end

-- (how many more the folded world buff stands for: nil when not folded, or not known)
local function More()
	return folded and worldCount and worldCount - 1 or nil
end

-- An icon the container just made: Serene's parts on it, handed to the game (yours: a time, and a right click
-- cancels).
local function Maker(kind)
	return function(button)
		local p = { kind = kind }
		made[button] = p
		AuraIcon.Make(button, p)
		p.time = p.words:CreateFontString(nil, "OVERLAY")
		pcall(button.SetCancelAuraButtons, button, "RightButtonUp")
		pcall(button.SetTooltipAnchorPoint, button, "ANCHOR_BOTTOMLEFT")
		local ok, why = pcall(Dress, button, p)
		if not ok then problem = problem or ("an icon: " .. tostring(why)) end
		if kind == "world" then Badge(button, p, More()) end
	end
end

-- The containers ------------------------------------------------------------------------------------------------------

local function Container(name)
	local ok, c = pcall(CreateFrame, "AuraContainer", name, UIParent,
		"CustomAuraContainerTemplate, DisableUntrustedLayoutScriptsTemplate")
	if not ok or not c then return nil, tostring(c) end
	c:SetFrameStrata("LOW")
	pcall(c.SetUnit, c, "player")
	if c.SetEnabled then pcall(c.SetEnabled, c, true) end
	c:Show()
	return c
end

-- Room under the lowest row for its time, when the rows grow up. (The game sets each icon at its cell's corner, the
-- bottom one then: the time hanging under an icon falls in the empty top of the cell below it, and under the lowest
-- row, out of the container but for this.)
local function Lift()
	local look = Style()
	local _, _, timed = Measure("full", look)
	return Under(look, timed)
end

-- (a container laid out from its corner: from a left one rightward, from a bottom one upward)
local function Flow(c, corner)
	if not (FLOW and AXIS) then return end
	local up = corner:find("BOTTOM") ~= nil
	pcall(c.SetFlowLayoutAnchorPoint, c, corner)
	pcall(c.SetFlowLayoutGrowthDirection, c, corner:find("LEFT") and FLOW.Right or FLOW.Left, up and FLOW.Up or FLOW.Down)
	pcall(c.SetFlowLayoutAxis, c, AXIS.Horizontal)
	pcall(c.SetFlowLayoutPadding, c, 0, 0, 0, up and Lift() or 0)
end

local function Element(kind)
	local size, width = Measure(kind, Style())
	return size + 2 * width * ns.Pixel(UIParent)
end

-- (each cell is tall enough for the time hanging under its icon, so the next row starts below it)
local function Cell(kind)
	local look = Style()
	local _, _, timed = Measure(kind, look)
	return Element(kind) + Under(look, timed)
end

local function Layout(kind, order, newLine)
	local element = Element(kind)
	return { elementWidth = element, elementHeight = Cell(kind),
		elementSpacing = kind == "small" and SMALL_GAP or GAP,
		lineSpacing = ROW_GAP, groupSpacing = GAP, groupLineSpacing = ROW_GAP,
		forceNewLine = newLine and true or false, layoutIndex = order }
end

local function EnchantLayout()
	local element = Element("enchant")
	return { placement = ENCHANT_PLACE and ENCHANT_PLACE.BeforeAuraGroups or nil, elementWidth = element,
		elementHeight = Cell("enchant"), elementSpacing = GAP }
end

-- What each group shows (filters the game applies: by spell, by how long an aura lasts, by its kind).
local function ShortSpells()
	ns.db.auraShortSpells = ns.db.auraShortSpells or {}
	return ns.db.auraShortSpells
end

local function Filters(kind)
	local world, tiers = S("auraWorld", true), S("auraTiers", true)
	if kind == "world" then
		return { includeSpellIDs = WORLD }
	elseif kind == "kept" then
		return { includeSpellIDs = KEEP }
	elseif kind == "full" then
		local f, out = {}, {}
		if world then for id in pairs(WORLD) do out[id] = true end end
		-- (with tiers the charges have their own group; without, full holds them like every buff)
		if tiers then for id in pairs(KEEP) do out[id] = true end end
		if next(out) then f.excludeSpellIDs = out end
		if tiers then f.maxDuration = Num("auraShort", 180, 10, 3600) end
		return f
	elseif kind == "small" then
		local out = {}
		if world then for id in pairs(WORLD) do out[id] = true end end
		for id in pairs(KEEP) do out[id] = true end
		for id in pairs(ShortSpells()) do out[id] = true end
		return next(out) and { excludeSpellIDs = out } or {}
	elseif kind == "removable" then
		return { includeDispelTypes = canRemove }
	elseif kind == "other" then
		return (S("auraDispel", true) and next(canRemove)) and { excludeDispelTypes = canRemove } or {}
	end
	return {}
end

local function Enabled(kind)
	if kind == "world" then return S("auraWorld", true) and true or false end
	if kind == "small" or kind == "kept" then return S("auraTiers", true) and true or false end
	if kind == "removable" then return (S("auraDispel", true) and next(canRemove)) and true or false end
	return true
end

-- Each group: its kind, its place, and whether it starts a line of its own (the game starts one whenever anything, the
-- enchants too, was placed before it). The charges and the world shelf share the enchants' line; the short buffs
-- and the small row each start their own.
local BUFF_GROUPS = { { "kept", 1, false }, { "world", 2, false }, { "full", 3, true }, { "small", 4, true } }
local DEBUFF_GROUPS = { { "removable", 1, false }, { "other", 2, true } }

local function AddGroups(c, filter, list)
	for _, g in ipairs(list) do
		local kind, order, newLine = g[1], g[2], g[3]
		local ok, why = pcall(c.AddAuraGroup, c, kind, filter, {
			initializeFrame = Maker(kind),
			candidateFilters = Filters(kind),
			sortMethod = SORT_BY, sortDirection = SORT_WAY,
			layout = Layout(kind, order, newLine), -- (TopRowWidth counts on this)
		})
		if not ok then
			problem = problem or (kind .. ": " .. tostring(why))
		-- (every group added, the unwanted ones switched off: a setting can bring one back without a reload)
		elseif not Enabled(kind) then
			pcall(c.SetAuraGroupEnabled, c, kind, false)
		end
	end
end

local function UpdateGroups(c, list)
	for _, g in ipairs(list) do
		local kind, order, newLine = g[1], g[2], g[3]
		pcall(c.SetAuraGroupCandidateFilters, c, kind, Filters(kind))
		pcall(c.SetAuraGroupLayout, c, kind, Layout(kind, order, newLine))
		pcall(c.SetAuraGroupEnabled, c, kind, Enabled(kind))
	end
end

-- Placing them ---------------------------------------------------------------------------------------------------------

-- (the buffs dragged somewhere with /serene aurasmove: then Edit Mode's buff frame has no say)
local function Dragged()
	local at = S("auraAt", nil)
	return type(at) == "table" and at[1] ~= nil
end

-- Which way one of Edit Mode's aura frames grows (up, right): its "Icon Wrap" up or down and its "Icon Direction" left
-- or right, which the game keeps on the frame's own container.
local function Ways(frame)
	local inner = type(frame) == "table" and rawget(frame, "AuraContainer")
	if type(inner) ~= "table" then return false, false end
	return Clean(rawget(inner, "addIconsToTop")) == true, Clean(rawget(inner, "addIconsToRight")) == true
end

-- Which way the buffs grow: as Edit Mode's buff frame is set. Where you dragged them, down and to the left from their
-- top right, the corner their mover saves.
local function Grow()
	if Dragged() then return false, false end
	return Ways(_G.BuffFrame)
end

-- The corner rows start from: "TOPRIGHT" for down and to the left.
local function Corner(up, right) return (up and "BOTTOM" or "TOP") .. (right and "LEFT" or "RIGHT") end

-- How wide Edit Mode's box for one of its aura frames is: the game sizes the frame by its Icon Limit, Icon Size and
-- Padding, and the buff frame's right 15 is its collapse arrow, which the box leaves out. nil: unreadable.
local function Box(frame, arrow)
	if type(frame) ~= "table" or type(frame.GetWidth) ~= "function" then return nil end
	local width = Clean(Safe(frame.GetWidth, frame))
	if type(width) ~= "number" or width - arrow <= 0 then return nil end
	return width - arrow
end

-- How long a line may grow: as wide as Edit Mode's box for the buff frame, so the rows (the small one too) wrap where
-- its box ends. Where you dragged them, auraPerRow icons of full size.
local function BuffLine()
	local box = not Dragged() and Box(_G.BuffFrame, ARROW)
	return box or Num("auraPerRow", 12, 3, 30) * (Element("full") + GAP)
end

-- The debuffs' lines: as wide as Edit Mode's box for the debuff frame at it, as the buffs' under them; by your portrait
-- or where you put them, auraPerRow debuffs.
local function DebuffLine()
	local where = S("auraDebuffAt", "buffs")
	local box = (where == "game" and Box(_G.DebuffFrame, 0)) or (where == "buffs" and not Dragged()
		and Box(_G.BuffFrame, ARROW))
	return box or Num("auraPerRow", 12, 3, 30) * (Element("removable") + GAP)
end

-- Where the buffs stand: the anchor of their corner. (Kept apart from the container, whose own place reads back secret:
-- Edit Mode's samples stand by the same anchor.)
local function BuffsAt()
	local up, right = Grow()
	local corner = Corner(up, right)
	local at = S("auraAt", nil)
	if Dragged() then
		return "TOPRIGHT", UIParent, "TOPRIGHT", at[1], at[2]
	elseif _G.BuffFrame then
		-- (the corner the game's own icons start from, so a buff frame set over your frame grows up from it; a right
		-- one short of the collapse arrow, at the edge of Edit Mode's box)
		return corner, _G.BuffFrame, corner, right and 0 or -ARROW, 0
	end
	return "TOPRIGHT", UIParent, "TOPRIGHT", -205, -13 -- (about where the game's buff frame sits)
end

-- Where the debuffs stand: at Edit Mode's debuff frame, from the corner its own icons would start at; by their top left
-- beside your portrait, or where you dragged them. nil: beyond the buffs' last row (under them, or over them when they
-- grow up, your buffs nearest your frame).
local function DebuffsAt()
	local where = S("auraDebuffAt", "buffs")
	local player = _G.PlayerFrame
	if where == "game" and _G.DebuffFrame then
		local corner = Corner(Ways(_G.DebuffFrame))
		return corner, _G.DebuffFrame, corner, 0, 0
	elseif where == "portrait" and player then
		return "TOPLEFT", player, "BOTTOMLEFT", 8, -6
	elseif where == "free" then
		local pos = S("auraDebuffFree", nil)
		local x = type(pos) == "table" and pos[1] or UIParent:GetWidth() / 2
		local y = type(pos) == "table" and pos[2] or -300
		return "TOPLEFT", UIParent, "TOPLEFT", x, y
	end
	return nil
end

-- The corner the debuffs' rows start from: the one they stand by, or the buffs' when they hang from them.
local function DebuffCorner() return DebuffsAt() or Corner(Grow()) end

local function PlaceHolders()
	local up, right = Grow()
	local corner = Corner(up, right)
	buffs:ClearAllPoints()
	buffs:SetPoint(BuffsAt())
	Flow(buffs, corner)
	pcall(buffs.SetFlowLayoutMaximumLineSize, buffs, BuffLine())
	debuffs:ClearAllPoints()
	if DebuffsAt() then
		debuffs:SetPoint(DebuffsAt())
	else
		debuffs:SetPoint(corner, buffs, Corner(not up, right), 0, up and ROW_GAP or -ROW_GAP)
	end
	Flow(debuffs, DebuffCorner())
	pcall(debuffs.SetFlowLayoutMaximumLineSize, debuffs, DebuffLine())
end

-- How many icons of each kind show now (out of a fight; nil: unreadable). The game's own frame count also holds its
-- spare icons, made in batches.
local function Shown()
	local counts = {}
	for button, p in pairs(made) do
		local shown = Clean(Safe(button.IsShown, button))
		if shown == nil then return nil end
		if shown then counts[p.kind] = (counts[p.kind] or 0) + 1 end
	end
	return counts
end

-- The same counts from your buffs themselves (out of a fight they can be read), as the groups' filters sort them: for
-- when the icons' being shown is kept secret (the game does, for some effects). nil: unreadable.
local function Counted()
	local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
	if not get or Fighting() then return nil end
	local counts = {}
	local world, tiers, limit = S("auraWorld", true), S("auraTiers", true), Num("auraShort", 180, 10, 3600)
	local short = ShortSpells()
	for index = 1, 40 do
		local data = Safe(get, "player", index, "HELPFUL")
		if data == nil then break end
		local id = Clean(Safe(function() return data.spellId end))
		local duration = Clean(Safe(function() return data.duration end))
		if type(id) ~= "number" or type(duration) ~= "number" then return nil end
		if world and WORLD[id] then
			counts.world = (counts.world or 0) + 1
		elseif tiers and KEEP[id] then
			counts.kept = (counts.kept or 0) + 1
		else
			if not tiers or (duration > 0 and duration <= limit) then counts.full = (counts.full or 0) + 1 end
			if not short[id] then counts.small = (counts.small or 0) + 1 end
		end
	end
	local main, _, _, _, off = Safe(GetWeaponEnchantInfo)
	main, off = Clean(main), Clean(off)
	counts.enchant = (main and 1 or 0) + (off and 1 or 0)
	return counts
end

-- The game's flow layout, run by hand (its own is out of reach): steps of icons, { kind, how many, the gap between two,
-- the gap before the group, whether it starts a line of its own }, along lines no longer than most. Gives each icon's
-- place ({ kind, x, y }: along its line from the corner the rows start at, and that line's distance from the first)
-- and each line ({ width, tall: its largest icon, cell: its tallest cell, at: its distance from the first }). It has
-- to agree with Layout: a group starts a new line where Layout tells the game to (the game does whenever anything, the
-- enchants too, was placed before it), and a line is as tall as its tallest cell, the time under an icon included. It
-- copies the game's flow-layout rules and would need to follow any change there.
local function Lines(steps, most)
	local places, lines = {}, {}
	local now = { width = 0, tall = 0, cell = 0, at = 0 }
	local line, placed = 0, false
	local function Wrap()
		lines[#lines + 1] = now
		now = { width = 0, tall = 0, cell = 0, at = now.at + now.cell + ROW_GAP }
		line = 0
	end
	for _, step in ipairs(steps) do
		local kind, n, between, before, newLine = step[1], step[2], step[3], step[4], step[5]
		if n > 0 then
			local width, cell = Element(kind), Cell(kind)
			if placed and line > 0 then
				if newLine then
					Wrap()
				elseif before > 0 then
					if line + before > most then Wrap() else line = line + before end
				end
			end
			for _ = 1, n do
				local next_ = line > 0 and line + width or width
				if line > 0 and next_ > most then
					Wrap()
					next_ = width
				end
				places[#places + 1] = { kind = kind, x = next_ - width, y = now.at }
				now.width = next_
				now.tall = math.max(now.tall, width) -- (icons are square)
				now.cell = math.max(now.cell, cell)
				line, placed = next_ + between, true
			end
		end
	end
	if placed then lines[#lines + 1] = now end
	return places, lines
end

-- The buffs' steps for so many of each kind: the enchants, then the groups in their order, those switched off empty.
local function BuffSteps(counts)
	local steps = { { "enchant", counts.enchant or 0, GAP, 0, false } }
	for _, g in ipairs(BUFF_GROUPS) do
		steps[#steps + 1] = { g[1], Enabled(g[1]) and (counts[g[1]] or 0) or 0, g[1] == "small" and SMALL_GAP or GAP, GAP,
			g[3] }
	end
	return steps
end

local function DebuffSteps(counts)
	local steps = {}
	for _, g in ipairs(DEBUFF_GROUPS) do
		steps[#steps + 1] = { g[1], Enabled(g[1]) and (counts[g[1]] or 0) or 0, GAP, GAP, g[3] }
	end
	return steps
end

-- How wide the top row of buffs is, the line they start on, and how tall its icons (out of a fight, when the counts can
-- be read). nil: unknown.
local function TopRow()
	local counts = Shown() or Counted()
	if not counts then return nil end
	-- (the world shelf as it is being folded or spread out: the icons shown may not have caught up yet)
	if folded then
		counts.world = math.min(counts.world or 0, 1)
	elseif worldCount then
		counts.world = worldCount
	end
	local _, lines = Lines(BuffSteps(counts), BuffLine())
	local top = lines[1]
	if not top then return 0, 0 end
	return top.width, top.tall
end

-- (the missing ones just beyond the top row, the line the buffs start on: the container's own size is its widest row
-- and all its lines, and secret. Growing up, that line is the lowest, its icons' tops the room for their time and
-- their own height up.)
local function PlaceGhostRow()
	if not (ghostRow and buffs) or InCombatLockdown() then return end
	ghostRow:ClearAllPoints()
	local up, right = Grow()
	local side = right and 1 or -1
	local width, tall = TopRow()
	if width then
		ghostRow:SetPoint(Corner(false, right), buffs, Corner(up, right), side * (width + (width > 0 and GAP or 0)),
			up and (Lift() + tall) or 0)
	else
		ghostRow:SetPoint(Corner(false, right), buffs, Corner(up, not right), side * GAP,
			up and (Lift() + Element("full")) or 0)
	end
end

-- World buffs folded (out of a fight) -----------------------------------------------------------------------------------

-- (the world shelf folds when it holds more than one; with the shelf off there is none to fold)
local function Folding() return S("auraWorldFold", true) and S("auraWorld", true) and true or false end

-- (how many world buffs you carry, read out of a fight and kept through one: they seldom change in one)
local function Recount()
	local counts = Counted()
	if counts then worldCount = counts.world or 0 end
end

-- The frame that feels the mouse over the world buffs: laid over where they stand, from the buffs' anchor as the game
-- lays them out (the game's icons take no scripts of an addon's, and the container's own place reads back secret),
-- a gap wider all round so the mouse may cross from one to the next. Not under the mouse itself: the game's icons keep
-- their tooltips and their right click. Shown only while there is something to spread out or fold, out of a fight.
local function Feel()
	if not feel then return end
	local counts = Counted()
	if not (counts and Folding() and not sampling and not Fighting() and (worldCount or 0) > 1) then
		feel:Hide()
		return
	end
	counts.world = folded and 1 or worldCount
	local near, far, low, high
	local size = Element("world")
	for _, place in ipairs((Lines(BuffSteps(counts), BuffLine()))) do
		if place.kind == "world" then
			near, far = math.min(near or place.x, place.x), math.max(far or 0, place.x + size)
			low, high = math.min(low or place.y, place.y), math.max(high or 0, place.y + size)
		end
	end
	if not near then
		feel:Hide()
		return
	end
	local up, right = Grow()
	local point, relative, relativePoint, x, y = BuffsAt()
	feel:ClearAllPoints()
	feel:SetPoint(point, relative, relativePoint, x + (right and 1 or -1) * (near - GAP),
		y + (up and (Lift() + low - GAP) or -(low - GAP)))
	feel:SetSize(far - near + 2 * GAP, high - low + 2 * GAP)
	feel:Show()
end

-- Fold the world shelf into its first icon (the one running out soonest), or spread it out: the game's own icons
-- either way, through the most the group may show. Out of a fight only; one starting folds it first.
local function Fold(fold)
	if not active or InCombatLockdown() then return end
	folded = (fold and Folding()) and true or false
	pcall(buffs.SetAuraGroupMaxFrameCount, buffs, "world", folded and 1 or math.huge)
	for button, p in pairs(made) do
		if p.kind == "world" then Badge(button, p, More()) end
	end
	Feel()
	PlaceGhostRow()
end

-- (the mouse looked for every frame while the frame is shown: over it, spread out; off it a moment, folded again)
local lastOver = 0
local function Watch(self)
	if Clean(Safe(self.IsMouseOver, self)) then
		lastOver = GetTime()
		if folded then Fold(false) end
	elseif not folded and GetTime() - lastOver >= LINGER then
		Fold(true)
	end
end

-- What you can remove; which buffs are short (learned out of a fight) ----------------------------------------------------

local function LearnDispels()
	local before = {}
	for kind in pairs(canRemove) do before[#before + 1] = kind end
	canRemove = {}
	local _, class = Safe(UnitClass, "player")
	for _, def in ipairs(DISPELS[Clean(class) or ""] or {}) do
		local id = def[1]
		local known = def.pet and Clean(Safe(IsSpellKnown, id, true)) -- (true: the pet's spellbook)
			or Clean(Safe(IsPlayerSpell, id)) or Clean(Safe(IsSpellKnown, id))
		-- (by name: known at any rank, whatever that rank's id)
		if not known and not def.pet and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellInfo then
			local name = Clean(Safe(C_Spell.GetSpellName, id))
			known = name and type(Clean(Safe(C_Spell.GetSpellInfo, name))) == "table"
		end
		if known then
			for index = 2, #def do canRemove[def[index]] = true end
		end
	end
	local after = {}
	for kind in pairs(canRemove) do after[#after + 1] = kind end
	table.sort(before)
	table.sort(after)
	return table.concat(before, ",") ~= table.concat(after, ",")
end

-- What you can remove, for the party's and the raid's debuffs too (PartyAuras.lua): learned now when this frame is
-- off, as it isn't learning then.
function ns.AuraCanRemove()
	if not active then LearnDispels() end
	return canRemove
end

-- (out of a fight your buffs can be read: each short one's spell remembered, so the small row leaves it out)
local function LearnShort()
	local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
	if not get or Fighting() then return false end
	local short, limit, changed = ShortSpells(), Num("auraShort", 180, 10, 3600), false
	for index = 1, 40 do
		local data = Safe(get, "player", index, "HELPFUL")
		if type(data) ~= "table" then break end
		local id = Clean(Safe(function() return data.spellId end))
		local duration = Clean(Safe(function() return data.duration end))
		if type(id) == "number" and type(duration) == "number" then
			local isShort = duration > 0 and duration <= limit
			if isShort and not short[id] then
				short[id], changed = true, true
			elseif not isShort and short[id] then
				short[id], changed = nil, true
			end
		end
	end
	return changed
end

-- Missing class buffs: Serene's own icons beside the row (out of a fight) ------------------------------------------------

-- (each missing one is a secure button of its own, so a click casts it: the row sits beside the game's container,
-- whose size is secret, so where an icon is can't be read to lay a button over it)
local tipFrom -- (the ghost whose tooltip shows: only it hides it again)
local function Tip(icon)
	local g = icon.ghost
	if not g then return end
	-- (owned by the screen and at the mouse, not by the icon: the row hangs from the game's container, which keeps
	-- addons' layout scripts out, and the game refuses to let the tooltip, which runs them, depend on anything of it,
	-- its owner included)
	GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR")
	tipFrom = icon
	GameTooltip:SetText(tostring(g.name), GOLD[1], GOLD[2], GOLD[3])
	GameTooltip:AddLine(g.spell and "Missing. Click to cast it." or "Nothing on this weapon.", MUTED[1], MUTED[2],
		MUTED[3])
	GameTooltip:Show()
end

-- (a missing one's parts: its ring, its picture, round)
local function GhostParts(b)
	b.ring = b:CreateTexture(nil, "BACKGROUND", nil, -1)
	b.ring:SetAllPoints()
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.mask = b:CreateMaskTexture()
	pcall(b.mask.SetTexture, b.mask, DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	b.mask:SetAllPoints(b.icon)
end

-- (a faint grey copy of its picture in a faint ring, the size of a full one)
local function PaintGhost(b, picture, element, ring, look)
	b:SetSize(element, element)
	b.icon:ClearAllPoints()
	b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", ring, -ring)
	b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -ring, ring)
	b.icon:SetTexture(picture or QUESTION)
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
	b.ring:SetVertexColor(LINE[1], LINE[2], LINE[3], 0.5)
	b.ring:SetShown(ring > 0)
end

-- How large a missing one is, and its ring.
local function GhostSize(look, region)
	local ring = (look.ring == "all" and look.width or 0) * ns.Pixel(region)
	return Num("auraSize", 30, 16, 64) + 2 * ring, ring
end

local function GhostIcon(index)
	local b = ghostIcons[index]
	if b then return b end
	b = CreateFrame("Button", "SereneAuraGhost" .. index, ghostRow, "SecureActionButtonTemplate")
	b:RegisterForClicks("AnyUp", "AnyDown") -- (both: it acts on whichever the game's key-down setting says)
	GhostParts(b)
	b:SetScript("OnEnter", Tip)
	b:SetScript("OnLeave", function(self)
		if tipFrom ~= self then return end
		tipFrom = nil
		GameTooltip:Hide()
	end)
	ghostIcons[index] = b
	return b
end

local function Ghosts()
	if not ghostRow or InCombatLockdown() then return end
	local list = {}
	if S("auraGhosts", true) and ns.MissingClassBuffs and not Fighting() then
		list = ns.MissingClassBuffs()
		if list == nil then return end -- (unreadable: kept)
	end
	ghosts = list
	local look = Style()
	local element, ring = GhostSize(look, ghostRow)
	local _, right = Grow()
	for index, g in ipairs(list) do
		local b = GhostIcon(index)
		b.ghost = g
		b:SetAttribute("type1", g.spell and "spell" or nil)
		b:SetAttribute("spell", g.spell)
		PaintGhost(b, g.icon, element, ring, look)
		b:ClearAllPoints()
		b:SetPoint(Corner(false, right), ghostRow, Corner(false, right),
			(right and 1 or -1) * (index - 1) * (element + GAP), 0)
		b:Show()
	end
	for index = #list + 1, #ghostIcons do ghostIcons[index]:Hide() end
	ghostRow:SetSize(math.max(1, #list * (element + GAP)), element)
	PlaceGhostRow()
	ghostRow:SetShown(#list > 0 and not sampling) -- (in Edit Mode, the samples' own stand in their place)
end

-- Edit Mode: a full raid's auras --------------------------------------------------------------------------------------------

-- (while Edit Mode is open the game hands its containers a few samples of its own, too few to show how far the rows can
-- reach: Serene's containers are put away meanwhile, and a full raid's auras are drawn by hand where the game would lay
-- them out, the debuffs and the missing buffs where they would stand. Only a picture: no clicks, no tooltips.)
local DISPEL_KINDS = { "Magic", "Curse", "Disease", "Poison", "None" }
local SAMPLE_LIST = { full = "short", kept = "charges", small = "long", world = "world", enchant = "enchant" }
local SAMPLE_TIME = { full = { 7, 16, 28, 44, 75, 130 }, kept = { 420 }, world = { 5400 }, enchant = { 1500 },
	removable = { 5, 12, 21 }, other = { 9, 17, 26, 38 } } -- (seconds left, in turn)
-- How many: a full raid night, as many as the game shows (32 buffs, 16 debuffs): every world buff one can carry at
-- once, the charges, a few short ones (heals over time, a shield, procs, a trinket), the rest long (the class buffs,
-- an aura, Well Fed, a flask and elixirs); both enchants beside them, which don't count. Debuffs: a hard fight's.
local MOST_BUFFS = 32
local SAMPLE_WORLD, SAMPLE_KEPT, SAMPLE_SHORT = 8, 1, 6
local SAMPLE_DEBUFFS = 8 -- (half you can remove, when you can remove any)
local SAMPLE_GHOSTS = 3

-- (a time as the game writes it, in its own words where it has them)
local function Clock(seconds)
	local ok, form, value = pcall(ns.G("SecondsToTimeAbbrev"), seconds)
	if ok and type(form) == "string" and value then return form:format(value) end
	if seconds < 60 then return tostring(seconds) end
	if seconds < 3600 then return math.floor(seconds / 60) .. " m" end
	return math.floor(seconds / 3600) .. " h"
end

-- The kinds a debuff group's samples take in turn: those you can remove, the rest (every kind when they aren't told
-- apart).
local function SampleKinds(kind)
	local split = S("auraDispel", true) and next(canRemove)
	local list = {}
	for _, k in ipairs(DISPEL_KINDS) do
		local yours = canRemove[k] and true or false
		if (kind == "removable" and yours) or (kind == "other" and not (split and yours)) then list[#list + 1] = k end
	end
	return #list > 0 and list or DISPEL_KINDS
end

-- An icon showing the index-th sample of its kind: dressed as the container's own, then its picture, a debuff's ring
-- in its kind's colour, some of its time gone, its time and count.
local function Sample(b, p, kind, index, look)
	p.kind = kind
	Dress(b, p)
	local list, color = SAMPLE_LIST[kind], nil
	if Debuff(kind) then
		local kinds = SampleKinds(kind)
		list = kinds[(index - 1) % #kinds + 1]
		local c = ByKind(kind) and KindColors(look)[list]
		if c then color = { c:GetRGBA() } end
	end
	local count = (kind == "kept" and 3) or (kind == "full" and index == 2 and 2) or nil
	AuraIcon.Sample(p, AuraIcon.Picture(list, index), color, (index * 0.27) % 0.9, count)
	local times = SAMPLE_TIME[kind]
	local left = times and times[(index - 1) % #times + 1]
	local _, _, timed = Measure(kind, look)
	if timed and left then
		local shown = kind == "world" or S("auraTimeWhen", "soon") == "always" or left <= Num("auraSoon", 60, 5, 1800)
		p.time:SetText(shown and Clock(left) or "")
		local c = left <= LOW and SOFT or MUTED
		p.time:SetTextColor(c[1], c[2], c[3])
	end
end

local function SampleFrame()
	local f = CreateFrame("Frame", nil, UIParent)
	f:SetFrameStrata("LOW")
	f:SetSize(1, 1)
	f:Hide()
	f.icons, f.ghosts = {}, {}
	return f
end

-- (a container's rows drawn full on its stand-in, from the same corner, a lowest row growing up lifted as far; the
-- stand-in as large as they reach, so what hangs from the container can hang from it. more: what the folded world
-- buff stands for.)
local function Fill(f, places, lines, corner, lift, look, more)
	local up, right = corner:find("BOTTOM") ~= nil, corner:find("LEFT") ~= nil
	local nth = {}
	for index, place in ipairs(places) do
		local icon = f.icons[index]
		if not icon then
			local b = CreateFrame("Frame", nil, f)
			local p = AuraIcon.Make(b, {})
			p.time = p.words:CreateFontString(nil, "OVERLAY")
			icon = { b = b, p = p }
			f.icons[index] = icon
		end
		nth[place.kind] = (nth[place.kind] or 0) + 1
		Sample(icon.b, icon.p, place.kind, nth[place.kind], look)
		Badge(icon.b, icon.p, place.kind == "world" and more or nil)
		icon.b:ClearAllPoints()
		icon.b:SetPoint(corner, f, corner, (right and 1 or -1) * place.x, up and (lift + place.y) or -place.y)
		icon.b:Show()
	end
	for index = #places + 1, #f.icons do f.icons[index].b:Hide() end
	local wide, last = 1, lines[#lines]
	for _, line in ipairs(lines) do wide = math.max(wide, line.width) end
	f:SetSize(wide, last and (lift + last.at + last.cell) or 1)
end

-- How many of each kind: MOST_BUFFS in all, those of a group switched off going where the game would show them (the
-- charges and the long ones among the short without tiers; no world buffs, more long ones).
local function SampleCounts()
	local world = S("auraWorld", true) and SAMPLE_WORLD or 0
	local counts = { enchant = 2, world = world }
	if S("auraTiers", true) then
		counts.kept, counts.full = SAMPLE_KEPT, SAMPLE_SHORT
		counts.small = MOST_BUFFS - world - SAMPLE_KEPT - SAMPLE_SHORT
	else
		counts.full = MOST_BUFFS - world
	end
	local removable = Enabled("removable") and SAMPLE_DEBUFFS / 2 or 0
	return counts, { removable = removable, other = SAMPLE_DEBUFFS - removable }
end

-- A full raid's auras, laid out as the game would: both enchants, the charges, every world buff, the short buffs, the
-- long ones in the small row, the debuffs, and some missing buffs beyond the top row (Ghosts' and PlaceGhostRow's
-- place).
local function DrawSamples()
	samples = samples or { buffs = SampleFrame(), debuffs = SampleFrame() }
	local look = Style()
	local up, right = Grow()
	local corner = Corner(up, right)
	local lift = up and Lift() or 0
	local most = BuffLine()
	local counts, debuffCounts = SampleCounts()
	local more -- (folded as yours are)
	if Folding() and counts.world > 1 then counts.world, more = 1, counts.world - 1 end
	local places, lines = Lines(BuffSteps(counts), most)
	-- (by the container's anchor, not the container: its place reads back secret, and it is hidden meanwhile)
	local f = samples.buffs
	f:ClearAllPoints()
	f:SetPoint(BuffsAt())
	Fill(f, places, lines, corner, lift, look, more)
	local element, ring = GhostSize(look, f)
	local top, side = lines[1], right and 1 or -1
	local count = S("auraGhosts", true) and SAMPLE_GHOSTS or 0
	for index = 1, count do
		local g = f.ghosts[index]
		if not g then
			g = CreateFrame("Frame", nil, f)
			GhostParts(g)
			f.ghosts[index] = g
		end
		PaintGhost(g, AuraIcon.Picture("long", index), element, ring, look)
		g:ClearAllPoints()
		g:SetPoint(Corner(false, right), f, corner,
			side * ((top and (top.width + GAP) or 0) + (index - 1) * (element + GAP)),
			up and (lift + (top and top.tall or 0)) or 0)
		g:Show()
	end
	for index = count + 1, #f.ghosts do f.ghosts[index]:Hide() end
	f:Show()
	-- (the debuffs beyond the buffs' rows when they hang from them, else where their own container stands)
	local d = samples.debuffs
	d:ClearAllPoints()
	local hung = DebuffsAt() == nil
	if hung then
		d:SetPoint(corner, f, Corner(not up, right), 0, up and ROW_GAP or -ROW_GAP)
	else
		d:SetPoint(DebuffsAt())
	end
	local those, theirs = Lines(DebuffSteps(debuffCounts), DebuffLine())
	local from = DebuffCorner()
	Fill(d, those, theirs, from, from:find("BOTTOM") and Lift() or 0, look)
	d:Show()
end

-- (drawn, or if that fails the containers back, never nothing; why said once in the chat and in /serene debug)
local function Samples()
	if not sampling then return end
	local ok, why = xpcall(DrawSamples, ns.Traced)
	if ok then return end
	sampling = false
	pcall(buffs.SetShown, buffs, true)
	pcall(debuffs.SetShown, debuffs, true)
	if samples then
		samples.buffs:Hide()
		samples.debuffs:Hide()
	end
	why = tostring(why)
	if not sampleProblem then
		ns.Print("buff frame: Edit Mode's samples couldn't be drawn: " .. why:match("^[^\n]*"))
		ns.Keep("probeSamples", "buff frame: " .. why)
	end
	sampleProblem = why:match("^[^\n]*")
	Ghosts()
end

-- Edit Mode opened (the samples in, the containers away) or closed (the other way round). Never in a fight.
-- (what Edit Mode's samples came to, kept in probeSamples half a second after Edit Mode opens or closes: whether the
-- containers went away, whether the samples show, where and how many)
local function Probe(open, hid, from)
	-- (each read cleaned: anything of the containers' may be secret, and a secret in the line makes it all secret)
	local function N(v)
		v = Clean(v)
		return type(v) == "number" and ("%.0f"):format(v) or "?"
	end
	local function Seen(frame)
		if not frame then return "none" end
		local visible, shown = Clean(Safe(frame.IsVisible, frame)), Clean(Safe(frame.IsShown, frame))
		if visible == nil or shown == nil then return "unreadable" end
		return visible and "visible" or shown and "shown, unseen" or "hidden"
	end
	local line = ("buff frame: Edit Mode %s (heard by its %s; hiding the containers: %s); containers %s, %s"):format(
		open and "opened" or "closed", tostring(from), tostring(hid), Seen(buffs), Seen(debuffs))
	if samples then
		local f, count = samples.buffs, 0
		for _, icon in ipairs(f.icons) do if icon.b:IsShown() then count = count + 1 end end
		line = line .. ("; samples %s, %d icons, at %s, %s (%s by %s), from %s"):format(Seen(f), count, N(f:GetLeft()),
			N(f:GetTop()), N(f:GetWidth()), N(f:GetHeight()), tostring(Clean((f:GetPoint(1)))))
	end
	ns.Keep("probeSamples", line)
end

local function Sampling(open, from)
	if not active then return end
	open = (open and not InCombatLockdown()) and true or false
	if open == sampling then return end
	sampling = open
	local hid = pcall(buffs.SetShown, buffs, not open)
	pcall(debuffs.SetShown, debuffs, not open)
	Feel() -- (none felt over the samples)
	if open then
		if ghostRow then ghostRow:Hide() end
		Samples()
	else
		if samples then
			samples.buffs:Hide()
			samples.debuffs:Hide()
		end
		Ghosts()
	end
	C_Timer.After(0.5, function() pcall(Probe, open, hid, from) end)
end

-- Moving them --------------------------------------------------------------------------------------------------------------

-- (the containers' sizes are the game's and may be secret: the movers are a fixed size, at the containers' corners)
local function Mover(label, corner, save)
	local m = CreateFrame("Frame", nil, UIParent)
	m:SetFrameStrata("DIALOG")
	m:SetSize(160, 40)
	m:EnableMouse(true)
	m:SetMovable(true)
	m:SetClampedToScreen(true)
	m:RegisterForDrag("LeftButton")
	m.ground = m:CreateTexture(nil, "BACKGROUND")
	m.ground:SetAllPoints()
	m.ground:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.12)
	m.lines = ns.Hairline(m, { GOLD[1], GOLD[2], GOLD[3], 0.8 })
	m.text = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	m.text:SetPoint("CENTER")
	m.text:SetText(label)
	m.corner = corner
	m:SetScript("OnDragStart", function(self) self:StartMoving() end)
	m:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		pcall(self.SetUserPlaced, self, false) -- (not kept by the game's own layout: Serene saves the place)
		save(self)
		PlaceHolders()
	end)
	m:Hide()
	return m
end

local function FitMovers()
	if not movers or not movers[1]:IsShown() then return end
	for _, m in ipairs(movers) do m.lines:Fit() end
end

local function Movers()
	if movers then return movers end
	movers = {
		Mover("Your buffs", "TOPRIGHT", function(m)
			ns.db.auraAt = { (m:GetRight() or 0) - UIParent:GetRight(), (m:GetTop() or 0) - UIParent:GetTop() }
		end),
		Mover("Your debuffs", "TOPLEFT", function(m)
			ns.db.auraDebuffFree = { m:GetLeft() or 0, (m:GetTop() or 0) - UIParent:GetTop() }
			ns.db.auraDebuffAt = "free"
		end),
	}
	movers[1].target, movers[2].target = buffs, debuffs
	return movers
end

function ns.AuraMove()
	if not active then return ns.Print("buffs: Serene's frame is off (the game's is in use)") end
	if InCombatLockdown() then return ns.Print("buffs: after the fight") end
	local list = Movers()
	local on = not list[1]:IsShown()
	if on then
		-- (each mover at its container's corner, then free to move on its own)
		list[2].corner = DebuffCorner()
		for _, m in ipairs(list) do
			m:ClearAllPoints()
			m:SetPoint(m.corner, m.target, m.corner, 0, 0)
			local left, top = m:GetLeft(), m:GetTop()
			if left and top then
				m:ClearAllPoints()
				m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
			end
			m.lines:Fit()
		end
		-- (the debuffs' mover is saved by its top left: the debuffs are placed freely from there)
		list[2].corner = "TOPLEFT"
	end
	for _, m in ipairs(list) do m:SetShown(on) end
	ns.Print(on and "drag your buffs and debuffs where you want them; again to finish" or "buffs placed")
end

function ns.AuraReset()
	if not active then return end
	if InCombatLockdown() then return ns.Print("buffs: after the fight") end
	ns.db.auraAt, ns.db.auraDebuffFree = nil, nil
	if ns.db.auraDebuffAt == "free" then ns.db.auraDebuffAt = "buffs" end
	PlaceHolders()
	if movers and movers[1]:IsShown() then ns.AuraMove() end
end

-- The game's own frames put out of sight -----------------------------------------------------------------------------------

local hidden
local Silence = ns.Silence

-- (the frames stay where Edit Mode put them, so Serene's can sit there; what they show is made unseen)
local function PutGameAway()
	hidden = hidden or CreateFrame("Frame", nil, UIParent)
	hidden:Hide()
	for _, name in ipairs({ "BuffFrame", "DebuffFrame", "TemporaryEnchantFrame" }) do
		local frame = _G[name]
		local inner = type(frame) == "table" and rawget(frame, "AuraContainer")
		if type(inner) == "table" and inner.SetScale then
			pcall(Silence, inner)
			local arrow = rawget(frame, "CollapseAndExpandButton")
			if type(arrow) == "table" then
				pcall(arrow.SetAlpha, arrow, 0)
				pcall(arrow.EnableMouse, arrow, false)
			end
		elseif type(frame) == "table" and frame.SetParent then
			pcall(frame.SetParent, frame, hidden)
		end
	end
end

-- (Edit Mode's way for the buffs or debuffs to grow, or their box's width, changed while it is open: followed a frame
-- later, once the game has set it on its own container and sized its frame)
local regrowing = false
local function Regrow()
	if regrowing or not active then return end
	regrowing = true
	C_Timer.After(0, function()
		regrowing = false
		if InCombatLockdown() then pending = true return end
		PlaceHolders()
		Ghosts()
		Samples()
	end)
end

-- Starting, and the look changed -------------------------------------------------------------------------------------------

local function Apply()
	if not active then return end
	if InCombatLockdown() then
		pending = true
		return
	end
	pending = false
	wipe(curves) -- (curves for settings no longer in use let go)
	PlaceHolders()
	UpdateGroups(buffs, BUFF_GROUPS)
	UpdateGroups(debuffs, DEBUFF_GROUPS)
	if ENCHANT_SLOT then pcall(buffs.SetItemEnchantmentLayout, buffs, EnchantLayout()) end
	for button, p in pairs(made) do pcall(Dress, button, p) end
	Recount()
	Fold(folded) -- (as it is, under the mouse too: spread out with none there, it folds a moment later)
	Ghosts()
	Samples()
	FitMovers()
end

local function Init()
	if not (ns.SereneAuraFrame and ns.SereneAuraFrame()) then return end
	local why
	buffs, why = Container("SereneAuras")
	if not buffs then
		problem = "the game's aura containers aren't there (" .. tostring(why) .. "): its own buff frame stays"
		return
	end
	debuffs, why = Container("SereneDebuffs")
	if not debuffs then
		problem = "no aura container for debuffs (" .. tostring(why) .. "): the game's buff frame stays"
		buffs:Hide()
		return
	end
	active = true
	LearnDispels()
	LearnShort()
	ghostRow = CreateFrame("Frame", "SereneAuraGhosts", UIParent, "DisableUntrustedLayoutScriptsTemplate")
	ghostRow:SetSize(1, 1)
	ghostRow:SetFrameStrata("LOW")
	feel = CreateFrame("Frame", "SereneAuraWorld", UIParent)
	feel:SetSize(1, 1)
	feel:Hide()
	feel:SetScript("OnUpdate", Watch)
	PlaceHolders()
	AddGroups(buffs, "HELPFUL", BUFF_GROUPS)
	AddGroups(debuffs, "HARMFUL", DEBUFF_GROUPS)
	-- (your weapons' enchants: before the buffs, as the game has them)
	if ENCHANT_SLOT then
		for _, slot in ipairs({ ENCHANT_SLOT.MainHand, ENCHANT_SLOT.OffHand }) do
			local ok, problemHere = pcall(buffs.AddItemEnchantment, buffs, slot, { initializeFrame = Maker("enchant") })
			if not ok then problem = problem or ("enchants: " .. tostring(problemHere)) end
		end
		pcall(buffs.SetItemEnchantmentLayout, buffs, EnchantLayout())
	end
	PutGameAway()
	Recount()
	Fold(true)
	Ghosts()
	-- (Edit Mode's buff and debuff frames changed while it is open: which way they grow, and their box's width)
	for _, frame in ipairs({ _G.BuffFrame, _G.DebuffFrame }) do
		for _, name in ipairs({ "UpdateSystemSettingIconWrap", "UpdateSystemSettingIconDirection",
			"UpdateSystemSettingIconLimit", "UpdateSystemSettingIconSize", "UpdateSystemSettingIconPadding",
			"UpdateSystemSettingOrientation" }) do
			if type(frame) == "table" and type(frame[name]) == "function" then pcall(hooksecurefunc, frame, name, Regrow) end
		end
	end
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "SPELLS_CHANGED",
		"LEARNED_SPELL_IN_TAB", "EDIT_MODE_LAYOUTS_UPDATED", "UI_SCALE_CHANGED" }) do
		pcall(events.RegisterEvent, events, event)
	end
	pcall(events.RegisterUnitEvent, events, "UNIT_AURA", "player")
	pcall(events.RegisterUnitEvent, events, "UNIT_PET", "player")
	local waiting = false
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then
			Sampling(false) -- (Edit Mode's samples gone, the containers back, before the fight)
			Fold(true) -- (the world buffs folded before the fight: they can't be spread out or folded in one)
			if feel then feel:Hide() end
			-- (the missing ones put away before the fight locks them)
			if ghostRow and not InCombatLockdown() then ghostRow:Hide() end
			return
		end
		if event == "SPELLS_CHANGED" or event == "LEARNED_SPELL_IN_TAB" or event == "UNIT_PET" then
			if LearnDispels() then pending = true end
		elseif event == "EDIT_MODE_LAYOUTS_UPDATED" or event == "PLAYER_ENTERING_WORLD" or event == "UI_SCALE_CHANGED" then
			PutGameAway()
			pending = true
		end
		if Fighting() or waiting then return end
		-- (out of a fight, once a moment later: what is short learned, what is missing looked at)
		waiting = true
		C_Timer.After(0.3, function()
			waiting = false
			if Fighting() then return end
			if LearnShort() then pending = true end
			if pending then
				Apply()
			else
				Recount()
				Fold(folded) -- (the count on it, and where the mouse is felt)
				Ghosts()
			end
		end)
	end)
	ns.OnEditMode(Sampling)
end

local function Refresh()
	if not active then return end
	Apply()
end

-- /serene debug: how Serene's frame stands.
function ns.AuraFrameDebug()
	if not active then
		return ns.Print("buff frame: the game's" .. (problem and (" — " .. problem) or " (Serene's is off)"))
	end
	local counts = {}
	local shown, from = not Fighting() and Shown(), "shown"
	if not shown and not Fighting() then shown, from = Counted(), "from your buffs (icons secret)" end
	if shown then
		counts[#counts + 1] = from
		for _, g in ipairs(BUFF_GROUPS) do counts[#counts + 1] = g[1] .. " " .. (shown[g[1]] or 0) end
		for _, g in ipairs(DEBUFF_GROUPS) do counts[#counts + 1] = g[1] .. " " .. (shown[g[1]] or 0) end
		counts[#counts + 1] = "enchants " .. (shown.enchant or 0)
	end
	local kinds, short = {}, 0
	for kind in pairs(canRemove) do kinds[#kinds + 1] = kind end
	for _ in pairs(ShortSpells()) do short = short + 1 end
	-- (as Edit Mode is set, and as the container holds it: from which corner, which way new rows go)
	local up, right = Grow()
	local corner = Clean(Safe(buffs.GetFlowLayoutAnchorPoint, buffs))
	local _, rows = Safe(buffs.GetFlowLayoutGrowthDirection, buffs)
	rows = Clean(rows)
	local laid = FLOW and rows ~= nil and (rows == FLOW.Up and "up" or rows == FLOW.Down and "down" or tostring(rows))
	local world = not Folding() and "world buffs spread out"
		or ("world buffs %s (%s carried; the mouse felt %s)"):format(folded and "folded" or "spread out",
			worldCount and tostring(worldCount) or "none read", feel and feel:IsShown() and "over them" or "nowhere")
	ns.Print(("buff frame: the game's containers, growing %s and to the %s (laid out from %s, rows %s); %s; %s;"
		.. " %d missing; %d short buffs known; you remove: %s%s"):format(
		up and "up" or "down", right and "right" or "left", tostring(corner or "?"), tostring(laid or "?"),
		#counts > 0 and table.concat(counts, ", ") or "counts secret in a fight", world, #ghosts, short,
		#kinds > 0 and table.concat(kinds, ", ") or "none", problem and (" — problem: " .. problem) or ""))
	if samples and samples.buffs:IsShown() then
		local count = 0
		for _, f in ipairs({ samples.buffs, samples.debuffs }) do
			for _, icon in ipairs(f.icons) do if icon.b:IsShown() then count = count + 1 end end
		end
		local f = samples.buffs
		local function N(v)
			v = Clean(v)
			return type(v) == "number" and ("%.0f"):format(v) or "?"
		end
		ns.Print(("buff frame: Edit Mode's samples, %d icons; the buffs' at %s, %s (%s by %s), %s"):format(count,
			N(f:GetLeft()), N(f:GetTop()), N(f:GetWidth()), N(f:GetHeight()),
			Clean(f:IsVisible()) and "visible" or "not visible"))
	end
	if sampleProblem then ns.Print("buff frame: Edit Mode's samples failed: " .. sampleProblem) end
end
ns.AuraProbe = ns.AuraFrameDebug -- (/serene debug auras)
ns.AuraSamples = function() return samples end -- (tests)
ns.AuraParts = function(button) return made[button] end -- (tests)

table.insert(ns.modules, { init = Init, refresh = Refresh })

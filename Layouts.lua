local _, ns = ...
local Safe, Clean, G = ns.Safe, ns.Clean, ns.G

-- Layouts: arrangements of the screen, each put in place as an Edit Mode layout of the character's own called
-- "Serene", offered as cards in the setup (/serene layout). Classic: the compass at the top right, your frame and the
-- target's at the top left, the bars along the bottom. The compass in the middle: the compass at the bottom's middle
-- with the bars in blocks either side of it, your frame, the target's and Action Bar 6 in a band above. Mirror: the
-- same compass and blocks, your frame and the target's level either side of the compass, one the other's reflection.
-- Healer: the same, with the party or raid between your frame and the target's, right over the compass. Horizon: all
-- of it low, between the chat and the compass in the bottom right corner.
-- A layout is built on the player's own: only what the template places moves, the rest stays as they had it. Their
-- own layout stays as it was, and so does where they had dragged the top bar and the buffs: Serene remembers both,
-- per character, and gives them back with the "Your own" card. Picking a layout shows it at once; a reload settles it
-- (Serene wrote the game's Edit Mode state, and the game's own code is then left reading what an addon wrote).

local NAME = "Serene"
local CHAT_LEAST = 300 -- (narrower than this, the chat isn't worth having)

-- An anchor: the frame's point, held to the screen's (or another frame's) point at an offset. The templates hold
-- what is near the middle to the bottom's middle, not to a corner, so the group stays together on a narrower screen.
local function At(point, relativePoint, x, y, relativeTo)
	return { point = point, relativeTo = relativeTo or "UIParent", relativePoint = relativePoint, offsetX = x, offsetY = y }
end

local function With(base, more)
	local copy = {}
	for key, value in pairs(base) do copy[key] = value end
	for key, value in pairs(more or {}) do copy[key] = value end
	return copy
end

-- A placement: the system and, for one with several frames, which (the names of the game's EditMode*SystemIndices);
-- where it goes (or "default": where the game's Modern layout puts it, as the game would); and settings by the names
-- of the game's EditMode*Setting, as Edit Mode stores them (a slider's step, not its percent; a value from another of
-- the game's lists by its name, "RaidGroupDisplayType.SeparateGroupsHorizontal"). A later placement of the same
-- frame wins.
local function P(system, index, at, set) return { system = system, index = index, at = at, set = set } end

local function Join(...)
	local all = {}
	for _, list in ipairs({ ... }) do
		for _, p in ipairs(list) do all[#all + 1] = p end
	end
	return all
end

local DEFAULT = "default"

-- The measures the layouts are drawn to, in units at 2560x1440 (where the screen is 2133x1200 of them): a button 45
-- across at 100% and 36 at 80%, 2 apart; your frame's card about 190 by 65; the compass standing at 80, its ring about
-- 200 across with its N about 305 up, and its band of zone, coordinates and time hanging down to about 40.
local BAR = { Orientation = 0, NumRows = 1, NumIcons = 12, IconSize = 5, IconPadding = 2 }
local BLOCK = With(BAR, { NumRows = 2 })                  -- (six to a row)
local SMALL = With(BAR, { NumRows = 3, IconSize = 3 })    -- (four to a row, at 80%)
local UPRIGHT = With(BAR, { Orientation = 1 })
local CHAT = { WidthHundreds = 4, WidthTensAndOnes = 28, HeightHundreds = 2, HeightTensAndOnes = 69 }
local CAST = { BarSize = 0, LockToPlayerFrame = 0 }
local PLAYER = { CastBarUnderneath = 0, FrameSize = 0 }
local TARGET = { BuffsOnTop = 1, FrameSize = 0 }
local FOCUS = { BuffsOnTop = 0, UseLargerFrame = 0, FrameSize = 0 }
local BUFFS = { Orientation = 0, IconWrap = 0, IconDirection = 0, IconLimitBuffFrame = 8, IconSize = 4, IconPadding = 5 }
local DEBUFFS = { Orientation = 0, IconWrap = 1, IconDirection = 0, IconLimitDebuffFrame = 8, IconSize = 4, IconPadding = 5 }
local SWING = { Scale = 2, Width = 60, Height = 7 }
local SWING_OFF = With(SWING, { Height = 2 })

-- What the layouts round the middle share: the end caps away, the game's menu and bags (for those without Serene's
-- menu band) in the corner, the party up the left edge over the chat, the raid at the top left, the durability figure
-- on your frame's corner and the experience bar along the bottom.
local AROUND = {
	P("MainActionBarEndCap", "EndCapLeft", nil, { Hidden = 1 }),
	P("MainActionBarEndCap", "EndCapRight", nil, { Hidden = 1 }),
	P("MicroMenu", nil, At("BOTTOM", "BOTTOMRIGHT", -16, 2), { Orientation = 1, Order = 0, Size = 0 }),
	P("Bags", nil, At("BOTTOMRIGHT", "BOTTOMLEFT", -4, 0, "MicroMenuContainer")),
	P("UnitFrame", "Party", At("TOPLEFT", "BOTTOMLEFT", 34, 700)),
	P("UnitFrame", "Raid", At("TOPLEFT", "TOPLEFT", 27, 0)),
	P("DurabilityFrame", nil, At("TOPLEFT", "TOPRIGHT", -16, -16, "PlayerFrame"), { Size = 3 }),
	P("StatusTrackingBar", "StatusTrackingBar1", At("CENTER", "BOTTOM", 0, 14)),
	P("StatusTrackingBar", "StatusTrackingBar2", At("TOP", "BOTTOM", 0, -2, "MainStatusTrackingBarContainer")),
}

-- The compass at the bottom's middle, standing high enough for its band of words to clear the experience bar, and the
-- bars in blocks of six by two either side of it, 50 from its ring: Action Bars 1 and 3 on the left, 2 and 7 on the
-- right; 8 small further out on the left; the stance and totem bars over the left blocks; the chat at the bottom left.
local HUB = {
	P("ChatFrame", nil, At("BOTTOMLEFT", "BOTTOMLEFT", 34, 34), CHAT),
	P("Minimap", nil, At("BOTTOM", "BOTTOM", 0, 80), { HeaderUnderneath = 0, Size = 5 }),
	P("ActionBar", "MainBar", At("BOTTOMRIGHT", "BOTTOM", -150, 28), With(BLOCK, { HideBarArt = 1, HideBarScrolling = 1 })),
	P("ActionBar", "Bar3", At("BOTTOMRIGHT", "BOTTOM", -150, 124), BLOCK),
	P("ActionBar", "Bar2", At("BOTTOMLEFT", "BOTTOM", 150, 28), BLOCK),
	P("ActionBar", "ExtraBar2", At("BOTTOMLEFT", "BOTTOM", 150, 124), BLOCK),
	P("ActionBar", "ExtraBar3", At("BOTTOMRIGHT", "BOTTOM", -440, 28), SMALL),
	P("ActionBar", "StanceBar", At("BOTTOMLEFT", "TOPLEFT", 0, 4, "MultiBarBottomRight"), { NumRows = 1 }),
	P("TotemActionBar", nil, At("BOTTOMLEFT", "TOPLEFT", 0, 4, "MultiBarBottomRight")),
	P("VehicleLeaveButton", nil, At("BOTTOMRIGHT", "TOPRIGHT", 0, 4, "MultiBarBottomRight")),
}

-- The compass in the middle: Action Bar 6 in two rows between your frame and the target's, which hangs from its side,
-- the focus beyond; the swing timers over it and the cast bar over them, so nothing comes between the band and the
-- compass's ring; your buffs left of your frame with the debuffs over them, the pet under you; the pet's bar small,
-- right of the right blocks.
local BAND = {
	P("ActionBar", "ExtraBar1", At("TOPLEFT", "BOTTOM", -114, 406), With(BAR, { NumRows = 2, IconSize = 3 })),
	P("CastBar", nil, At("TOPLEFT", "BOTTOM", -104, 479), CAST),
	P("UnitFrame", "Player", At("TOPLEFT", "BOTTOM", -330, 414), PLAYER),
	P("UnitFrame", "Target", At("BOTTOMLEFT", "BOTTOMRIGHT", -16, -18, "MultiBar5"), TARGET),
	P("UnitFrame", "Focus", At("TOPLEFT", "BOTTOM", 306, 403), FOCUS),
	P("UnitFrame", "Pet", At("TOPLEFT", "TOPLEFT", 74, -79, "PlayerFrame")),
	P("TotemActionBar", nil, At("BOTTOMLEFT", "TOPLEFT", 20, -12, "PlayerFrame")),
	P("AuraFrame", "BuffFrame", At("TOPLEFT", "BOTTOM", -574, 358), BUFFS),
	P("AuraFrame", "DebuffFrame", At("BOTTOMLEFT", "TOPLEFT", 0, 4, "BuffFrame"), DEBUFFS),
	P("SwingTimer", "MainHand", At("TOPLEFT", "BOTTOM", -96, 451), SWING),
	P("SwingTimer", "OffHand", At("TOPLEFT", "BOTTOM", 104, 425), SWING_OFF),
	P("SwingTimer", "Ranged", At("TOPLEFT", "BOTTOM", -96, 430), SWING),
	P("ActionBar", "PetActionBar", At("BOTTOMLEFT", "BOTTOM", 440, 28), { NumRows = 3 }),
}

-- Mirror and Healer: your frame and the target's either side of the middle, each the other's reflection: the pet's
-- frame outward of yours, the focus outward of the target's, your buffs over your frame as the target's are over its.
-- Action Bar 6 small right of the right blocks, mirroring 8, and the pet's bar over the right blocks, mirroring the
-- stance bar.
local function Pair(x, top)
	return {
		P("UnitFrame", "Player", At("TOPRIGHT", "BOTTOM", -x, top), PLAYER),
		P("UnitFrame", "Target", At("TOPLEFT", "BOTTOM", x, top), TARGET),
		P("UnitFrame", "Pet", At("TOPRIGHT", "TOPLEFT", -12, 0, "PlayerFrame")),
		P("UnitFrame", "Focus", At("TOPLEFT", "TOPRIGHT", 12, 0, "TargetFrame"), FOCUS),
		P("AuraFrame", "BuffFrame", At("BOTTOMRIGHT", "TOPRIGHT", 0, 6, "PlayerFrame"), BUFFS),
		P("AuraFrame", "DebuffFrame", At("BOTTOMLEFT", "TOPLEFT", 0, 4, "BuffFrame"), DEBUFFS),
		P("ActionBar", "ExtraBar1", At("BOTTOMLEFT", "BOTTOM", 440, 28), SMALL),
		P("ActionBar", "PetActionBar", At("BOTTOMLEFT", "TOPLEFT", 0, 4, "MultiBar6"), { NumRows = 1 }),
	}
end

-- Mirror: the frames' inner ends over the blocks' inner ends; between them, over the compass, the swing timers and
-- the cast bar over them.
local MIRROR = Join(Pair(150, 340), {
	P("SwingTimer", "Ranged", At("BOTTOM", "BOTTOM", 0, 318), SWING),
	P("SwingTimer", "MainHand", At("BOTTOM", "BOTTOM", 0, 339), SWING),
	P("SwingTimer", "OffHand", At("BOTTOM", "BOTTOM", 0, 360), SWING_OFF),
	P("CastBar", nil, At("BOTTOM", "BOTTOM", 0, 384), CAST),
})

-- Healer: the party in a row of the game's raid-style frames, or the raid in rows of five, right over the compass,
-- growing upward from there (the game shrinks the raid's frame to the groups there are); your frame and the target's
-- either side of it, their feet on its line; the cast bar between it and the compass; the swing timers under your frame.
local HEALER = Join(Pair(200, 411), {
	P("UnitFrame", "Party", At("BOTTOM", "BOTTOM", 0, 346), { UseRaidStylePartyFrames = 1, UseHorizontalGroups = 1 }),
	P("UnitFrame", "Raid", At("BOTTOM", "BOTTOM", 0, 346),
		{ RaidGroupDisplayType = "RaidGroupDisplayType.SeparateGroupsHorizontal" }),
	P("CastBar", nil, At("BOTTOM", "BOTTOM", 0, 318), CAST),
	P("SwingTimer", "MainHand", At("TOPLEFT", "BOTTOMLEFT", 0, -6, "PlayerFrame"), SWING),
	P("SwingTimer", "Ranged", At("TOPLEFT", "BOTTOMLEFT", 0, -27, "PlayerFrame"), SWING),
	P("SwingTimer", "OffHand", At("TOPLEFT", "BOTTOMLEFT", 0, -48, "PlayerFrame"), SWING_OFF),
})

-- Horizon: as low as it goes. Action Bars 1 and 2 side by side along the bottom; over them Action Bar 3 with your
-- frame and the target's either side, the pet's frame and the focus outward of them; the cast bar, swing timers and
-- the stance, totem and pet bars in a column over the middle; Action Bars 4 to 8 standing up the right edge, small;
-- the compass in the bottom right corner, its band's foot level with the chat's, the chat a little narrower to keep
-- clear of the pet's frame; the game's menu and bags in the top right corner.
local UPRIGHT_SMALL = With(UPRIGHT, { IconSize = 3 })
local HORIZON = {
	P("ActionBar", "MainBar", At("BOTTOMRIGHT", "BOTTOM", -6, 28), With(BAR, { HideBarArt = 1, HideBarScrolling = 1 })),
	P("ActionBar", "Bar2", At("BOTTOMLEFT", "BOTTOM", 6, 28), BAR),
	P("ActionBar", "Bar3", At("BOTTOM", "BOTTOM", 0, 79), BAR),
	P("UnitFrame", "Player", At("BOTTOMRIGHT", "BOTTOM", -293, 79), PLAYER),
	P("UnitFrame", "Target", At("BOTTOMLEFT", "BOTTOM", 293, 79), TARGET),
	P("UnitFrame", "Pet", At("TOPRIGHT", "TOPLEFT", -12, 0, "PlayerFrame")),
	P("UnitFrame", "Focus", At("TOPLEFT", "TOPRIGHT", 12, 0, "TargetFrame"), FOCUS),
	P("AuraFrame", "BuffFrame", At("BOTTOMRIGHT", "TOPRIGHT", 0, 6, "PlayerFrame"), BUFFS),
	P("AuraFrame", "DebuffFrame", At("BOTTOMLEFT", "TOPLEFT", 0, 4, "BuffFrame"), DEBUFFS),
	P("CastBar", nil, At("BOTTOM", "BOTTOM", 0, 136), CAST),
	P("SwingTimer", "Ranged", At("BOTTOM", "BOTTOM", 0, 160), SWING),
	P("SwingTimer", "MainHand", At("BOTTOM", "BOTTOM", 0, 181), SWING),
	P("SwingTimer", "OffHand", At("BOTTOM", "BOTTOM", 0, 202), SWING_OFF),
	-- (one place for the three: no class has more than one of them)
	P("ActionBar", "StanceBar", At("BOTTOM", "BOTTOM", 0, 226), { NumRows = 1 }),
	P("ActionBar", "PetActionBar", At("BOTTOM", "BOTTOM", 0, 226), { NumRows = 1 }),
	P("TotemActionBar", nil, At("BOTTOM", "BOTTOM", 0, 226)),
	P("VehicleLeaveButton", nil, At("BOTTOMLEFT", "BOTTOMRIGHT", 6, 0, "MultiBarBottomLeft")),
	P("ActionBar", "RightBar1", At("RIGHT", "RIGHT", -5, 100), UPRIGHT_SMALL),
	P("ActionBar", "RightBar2", At("RIGHT", "LEFT", -2, 0, "MultiBarRight"), UPRIGHT_SMALL),
	P("ActionBar", "ExtraBar1", At("RIGHT", "LEFT", -2, 0, "MultiBarLeft"), UPRIGHT_SMALL),
	P("ActionBar", "ExtraBar2", At("RIGHT", "LEFT", -2, 0, "MultiBar5"), UPRIGHT_SMALL),
	P("ActionBar", "ExtraBar3", At("RIGHT", "LEFT", -2, 0, "MultiBar6"), UPRIGHT_SMALL),
	P("Minimap", nil, At("BOTTOMRIGHT", "BOTTOMRIGHT", -10, 73), { HeaderUnderneath = 0, Size = 5 }),
	P("MicroMenu", nil, At("TOPRIGHT", "TOPRIGHT", -4, -4), { Orientation = 0, Order = 0, Size = 0 }),
	P("Bags", nil, At("TOPRIGHT", "BOTTOMRIGHT", 0, -4, "MicroMenuContainer")),
	P("ChatFrame", nil, At("BOTTOMLEFT", "BOTTOMLEFT", 34, 34), With(CHAT, { WidthHundreds = 3, WidthTensAndOnes = 60 })),
}

-- The classic corners, every bar placed (the game's own places for Action Bars 6 to 8 are at the top of the screen,
-- one over the other, and the cast bar's in its middle): two rows of two bars at the bottom's middle, the stance,
-- totem and pet bars over them, the cast bar and swing timers above; Action Bars 4, 5, 7 and 8 standing up the right
-- edge; the game's menu and bags in the corner. The compass and the buffs keep the game's places at the top right,
-- where it lays them out together.
local CLASSIC = {
	P("ActionBar", "MainBar", At("BOTTOMRIGHT", "BOTTOM", -3, 40), BAR),
	P("ActionBar", "Bar3", At("BOTTOMLEFT", "BOTTOM", 3, 40), BAR),
	P("ActionBar", "Bar2", At("BOTTOMRIGHT", "BOTTOM", -3, 87), BAR),
	P("ActionBar", "ExtraBar1", At("BOTTOMLEFT", "BOTTOM", 3, 87), BAR),
	P("ActionBar", "RightBar1", At("RIGHT", "RIGHT", -5, -60), UPRIGHT),
	P("ActionBar", "RightBar2", At("RIGHT", "LEFT", -2, 0, "MultiBarRight"), UPRIGHT),
	P("ActionBar", "ExtraBar2", At("RIGHT", "LEFT", -2, 0, "MultiBarLeft"), UPRIGHT),
	P("ActionBar", "ExtraBar3", At("RIGHT", "LEFT", -2, 0, "MultiBar6"), UPRIGHT),
	P("ActionBar", "StanceBar", At("BOTTOMLEFT", "TOPLEFT", 0, 4, "MultiBarBottomLeft"), { NumRows = 1 }),
	P("ActionBar", "PetActionBar", At("BOTTOMRIGHT", "TOPRIGHT", 0, 4, "MultiBar5"), { NumRows = 1 }),
	P("TotemActionBar", nil, At("BOTTOMLEFT", "TOPLEFT", 0, 4, "MultiBarBottomLeft")),
	P("VehicleLeaveButton", nil, At("BOTTOMLEFT", "BOTTOMRIGHT", 6, 0, "MultiBar5")),
	P("MainActionBarEndCap", "EndCapLeft", At("RIGHT", "LEFT", 8, 5, "MainActionBar")),
	P("MainActionBarEndCap", "EndCapRight", At("LEFT", "RIGHT", -8, 5, "MultiBarBottomRight")),
	P("MicroMenu", nil, At("BOTTOMRIGHT", "BOTTOMRIGHT", -4, 4), { Orientation = 0, Order = 0 }),
	P("Bags", nil, At("BOTTOMRIGHT", "TOPRIGHT", 0, 4, "MicroMenuContainer")),
	P("StatusTrackingBar", "StatusTrackingBar1", At("CENTER", "BOTTOM", 0, 20)),
	P("StatusTrackingBar", "StatusTrackingBar2", At("TOP", "BOTTOM", 0, -2, "MainStatusTrackingBarContainer")),
	P("CastBar", nil, At("BOTTOM", "BOTTOM", 0, 190), CAST),
	P("SwingTimer", "MainHand", At("BOTTOM", "BOTTOM", 0, 270)),
	P("SwingTimer", "OffHand", At("BOTTOM", "BOTTOM", 0, 249)),
	P("SwingTimer", "Ranged", At("BOTTOM", "BOTTOM", 0, 228)),
	P("UnitFrame", "Player", At("TOPLEFT", "TOPLEFT", 4, -4), PLAYER),
	P("UnitFrame", "Target", At("TOPLEFT", "TOPLEFT", 250, -4), { BuffsOnTop = 0, FrameSize = 0 }),
	P("UnitFrame", "Focus", At("TOPLEFT", "TOPLEFT", 500, -240), FOCUS),
	P("UnitFrame", "Pet", At("TOPLEFT", "TOPLEFT", 74, -79, "PlayerFrame")),
	P("UnitFrame", "Party", DEFAULT), P("UnitFrame", "Raid", DEFAULT),
	P("DurabilityFrame", nil, At("TOPRIGHT", "TOPRIGHT", -260, -250)),
	P("Minimap", nil, DEFAULT, { HeaderUnderneath = 0 }),
	P("AuraFrame", "BuffFrame", DEFAULT), P("AuraFrame", "DebuffFrame", DEFAULT),
	P("ChatFrame", nil, At("BOTTOMLEFT", "BOTTOMLEFT", 34, 34), CHAT),
}

-- (wing: where the group in the middle ends on the left, from the middle; on a screen too narrow for the chat beside
-- it, the chat narrows)
local TEMPLATES = {
	{ key = "classic", name = "Classic",
		text = "The compass at the top right, your frame and the target's at the top left, the bars along the bottom and up the right edge: the arrangement the game has always had.",
		place = CLASSIC },
	{ key = "compass", name = "The compass in the middle",
		text = "The compass at the bottom in the middle with the action bars either side of it, and the band of your frame, the target's and the cast bar above.",
		wing = -604,
		place = Join(AROUND, HUB, BAND) },
	{ key = "mirror", name = "Mirror",
		text = "The compass in the middle with the bars either side, your frame and the target's level beside it, each the other's reflection.",
		wing = -600,
		place = Join(AROUND, HUB, MIRROR) },
	{ key = "healer", name = "Healer",
		text = "The compass in the middle with the bars either side, your party or raid right above it as tiles, your frame and the target's either side of them.",
		wing = -600,
		place = Join(AROUND, HUB, HEALER) },
	{ key = "horizon", name = "Horizon",
		text = "Everything low and level along the bottom, the chat at one end and the compass at the other, the screen above left free.",
		wing = -660,
		place = Join(AROUND, HORIZON) },
}

local changed = false -- (a layout put in place or left this session: a reload settles it)
local notes = {}      -- (what the last one couldn't place, and a narrowed chat, for /serene debug)

local function Enums(name) return Enum and Enum[name] end

local function Manager()
	local m = G("EditModeManagerFrame")
	return m and rawget(m, "layoutInfo") and m or nil
end

local function Character() return (Enums("EditModeLayoutType") or {}).Character end

-- Whether this client can have Serene's layouts: Edit Mode's layouts loaded and the calls to write them.
function ns.LayoutReady()
	local api = G("C_EditMode")
	return Manager() ~= nil and api ~= nil and api.SaveLayouts ~= nil and api.SetActiveLayout ~= nil
		and Character() ~= nil and Enums("EditModeSystem") ~= nil
end

-- What Serene keeps of this character's layouts (Kept only reads it).
local function Kept() return ns.db.layoutsBy and ns.db.layoutsBy[ns.Who()] or {} end

local function Store()
	ns.db.layoutsBy = ns.db.layoutsBy or {}
	local who = ns.Who()
	ns.db.layoutsBy[who] = ns.db.layoutsBy[who] or {}
	return ns.db.layoutsBy[who]
end

local function Copy(value)
	if type(value) ~= "table" then return value end
	local copy = {}
	for key, each in pairs(value) do copy[key] = Copy(each) end
	return copy
end

local function Find(layouts, name, kind)
	for index, info in ipairs(layouts) do
		if info.layoutName == name and info.layoutType == kind then return index, info end
	end
end

local function Ours(info) return info and info.layoutName == NAME and info.layoutType == Character() end

local function Active(m)
	return Clean(Safe(m.GetActiveLayoutInfo, m))
end

-- The template's key while Serene's layout is the one in use, "own" while the player's own is (nil: not known).
function ns.LayoutNow()
	local m = Manager()
	if not m then return nil end
	local active = Active(m)
	if not active then return nil end
	if Ours(active) then return Kept().pick end
	return "own"
end

function ns.LayoutChanged() return changed end

-- The system's entry in a layout, by the game's numbers.
local function Entry(info, system, index)
	for _, each in ipairs(info.systems or {}) do
		if each.system == system and each.systemIndex == index then return each end
	end
end

-- A setting's value: a number, or one from another of the game's lists by its name ("RaidGroupDisplayType.Name").
local function Value(value)
	if type(value) ~= "string" then return value end
	local list, member = value:match("^(%w+)%.(%w+)$")
	return list and (Enums(list) or {})[member]
end

local function Put(entry, system, set)
	local enum = Enums("EditMode" .. system .. "Setting") or {}
	for name, given in pairs(set) do
		local id, value = enum[name], Value(given)
		if id == nil then
			notes[#notes + 1] = system .. " has no setting " .. name
		elseif value == nil then
			notes[#notes + 1] = system .. " " .. name .. ": no " .. tostring(given)
		else
			entry.settings = entry.settings or {}
			local found = false
			for _, each in ipairs(entry.settings) do
				if each.setting == id then each.value, found = value, true end
			end
			if not found then table.insert(entry.settings, { setting = id, value = value }) end
		end
	end
end

-- The chat's width beside the band, on a screen narrower than the one the template was made on.
local function Fit(template, p)
	if p.system ~= "ChatFrame" or not template.wing or type(p.at) ~= "table" then return p.set end
	local width = Clean(Safe(UIParent.GetWidth, UIParent))
	if type(width) ~= "number" then return p.set end
	local wanted = p.set.WidthHundreds * 100 + p.set.WidthTensAndOnes
	local room = math.floor(width / 2 + template.wing - p.at.offsetX)
	if room >= wanted then return p.set end
	local fit = math.max(CHAT_LEAST, room)
	notes[#notes + 1] = ("the chat narrowed to %d beside the band (the screen is %d wide)"):format(fit, math.floor(width))
	return With(p.set, { WidthHundreds = math.floor(fit / 100), WidthTensAndOnes = fit % 100 })
end

-- The template laid over a copy of the base layout (the game's own tables are never written).
local function Build(template, base)
	local info = Copy(base)
	info.layoutName, info.layoutType, info.layoutIndex = NAME, Character(), nil
	local systems = Enums("EditModeSystem")
	local presets = G("EditModePresetLayoutManager")
	local modern = (Enums("EditModePresetLayouts") or {}).Modern
	for _, p in ipairs(template.place) do
		local system = systems[p.system]
		local indices = Enums("EditMode" .. p.system .. "SystemIndices") or {}
		local index = p.index and indices[p.index]
		local entry = system and (p.index == nil or index) and Entry(info, system, index)
		if not entry then
			notes[#notes + 1] = "no " .. p.system .. (p.index and (" " .. p.index) or "")
		else
			if p.at == DEFAULT then
				local anchor = presets and modern
					and Clean(Safe(presets.GetPresetLayoutSystemAnchorInfo, presets, modern, system, index))
				if anchor then
					entry.anchorInfo, entry.anchorInfo2, entry.isInDefaultPosition = Copy(anchor), nil, true
				else
					notes[#notes + 1] = "no default place for " .. p.system .. (p.index and (" " .. p.index) or "")
				end
			elseif p.at then
				entry.anchorInfo, entry.anchorInfo2, entry.isInDefaultPosition = Copy(p.at), nil, false
			end
			if p.set then Put(entry, p.system, Fit(template, p)) end
		end
	end
	return info
end

-- Why a layout can't be changed now, or nil.
local function Refused(m)
	if InCombatLockdown() then return "not in a fight: the bars can't move until it ends" end
	if not m then return "Edit Mode's layouts aren't there on this client" end
	if Clean(Safe(m.IsShown, m)) then return "close Edit Mode first" end
	return nil
end

-- Serene's layout made from the template and put in place.
function ns.LayoutPick(key)
	local template
	for _, each in ipairs(TEMPLATES) do
		if each.key == key then template = each end
	end
	if not template or not ns.LayoutReady() then return false end
	local m = Manager()
	local why = Refused(m)
	if why then ns.Print(why) return false end
	local layouts = m.layoutInfo.layouts
	local active = Active(m)
	if not active then return false end
	local store = Store()
	-- (the player's own layout, and where they had the top bar and buffs, kept once: until they go back to it)
	if not Ours(active) then
		store.back, store.backType = active.layoutName, active.layoutType
		store.topPos, store.auraAt = Copy(ns.db.topPos), Copy(ns.db.auraAt)
	end
	local _, own = Find(layouts, store.back, store.backType)
	local ours = Find(layouts, NAME, Character())
	local count = 0
	for _, each in ipairs(layouts) do
		if each.layoutType == Character() then count = count + 1 end
	end
	local most = (((G("Constants") or {}).EditModeConsts or {}).EditModeMaxLayoutsPerType) or 5
	if not ours and count >= most then
		ns.Print(("this character has %d Edit Mode layouts already: delete one for Serene's"):format(count))
		return false
	end
	notes = {}
	local info = Build(template, own or active)
	local list = {}
	for index, each in ipairs(layouts) do list[index] = each end
	local index = ours or #list + 1
	list[index] = info
	local api = G("C_EditMode")
	if not pcall(api.SaveLayouts, { layouts = list, activeLayout = m.layoutInfo.activeLayout }) then
		ns.Print("Edit Mode didn't take Serene's layout")
		return false
	end
	if not ours then
		-- (a new layout: the game's own way of adding one, which also makes it the one in use)
		if not (api.OnLayoutAdded and pcall(api.OnLayoutAdded, index, true, false)) then
			Safe(api.SetActiveLayout, index)
		end
	elseif index == m.layoutInfo.activeLayout then
		Safe(m.RevertAllChanges, m) -- (the same layout, changed: read again)
	else
		Safe(api.SetActiveLayout, index)
	end
	store.pick = key
	ns.db.topPos, ns.db.auraAt = nil, nil -- (the top bar and the buffs where the layout has them)
	changed = true
	return true
end

-- The player's own layout in use again, with the top bar and buffs where they had them.
function ns.LayoutBack()
	local m = Manager()
	local store = Kept()
	if not m or ns.LayoutNow() == "own" then return false end
	local why = Refused(m)
	if why then ns.Print(why) return false end
	if not store.back then
		ns.Print("Serene doesn't know which layout was yours: choose it in Edit Mode")
		return false
	end
	local index = Find(m.layoutInfo.layouts, store.back, store.backType)
	if not index then
		ns.Print(("your layout \"%s\" isn't there any more: choose one in Edit Mode"):format(tostring(store.back)))
		return false
	end
	if not pcall(G("C_EditMode").SetActiveLayout, index) then return false end
	ns.db.topPos, ns.db.auraAt = store.topPos, store.auraAt
	ns.db.layoutsBy[ns.Who()] = nil
	changed = true
	return true
end

function ns.LayoutsDebug()
	local width = Clean(Safe(UIParent.GetWidth, UIParent))
	local height = Clean(Safe(UIParent.GetHeight, UIParent))
	local m = Manager()
	local active = m and Active(m)
	local store = Kept()
	ns.Print(("layouts: screen %s x %s, in use \"%s\" (%s), Serene's %s, back to %s%s"):format(
		width and math.floor(width + 0.5) or "?", height and math.floor(height + 0.5) or "?",
		tostring(active and active.layoutName), ns.LayoutReady() and "ready" or "not on this client",
		tostring(store.pick or "none"), tostring(store.back or "nothing"), changed and ", a reload owed" or ""))
	for _, note in ipairs(notes) do ns.Print("  " .. note) end
end

ns.LAYOUTS = TEMPLATES
function ns.LayoutsNotes() return notes end -- (tests)

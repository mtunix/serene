local _, ns = ...
local Safe, Clean, G = ns.Safe, ns.Clean, ns.G

-- Layouts: arrangements of the screen, each put in place as an Edit Mode layout of the character's own called
-- "Serene", offered as cards in the setup (/serene layout). Classic: the compass at the top right, your frame and the
-- target's at the top left, the bars along the bottom. The compass in the middle: the compass small at the bottom's
-- middle, its zone and time on its ring's foot, with the bars in blocks either side of it, your frame, the target's and
-- Action Bar 6 in a band above. Mirror: the same compass and blocks, your frame and the target's on the blocks either
-- side of the compass, one the other's reflection. Healer: the same, with the party or raid right over the compass.
-- Horizon: all of it low, between the chat and the compass in the bottom right corner.
-- A layout is built on the player's own: only what the template places moves, the rest stays as they had it. Their
-- own layout stays as it was, and so does where they had dragged the top bar and the buffs, and where the compass had
-- its zone and time: Serene remembers them, per character, and gives them back with the "Your own" card. Picking a layout shows it at once, and leaves a reload
-- owed, which the setup makes as you leave its page (putting a layout in place runs the game's Edit Mode code from
-- Serene's call, and until a reload the game is left reading what an addon wrote: Edit Mode wouldn't open, and in a
-- fight the bars and frames are refused). A fight before that reload is said as it starts.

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
-- across at 100% and 36 at 80%, 2 apart; your frame about 236 by 108, its card about 190 by 65; the compass's map 198
-- across at 100%, its middle 113 over the foot of the frame Edit Mode places (the game scales both with its Size), its
-- letters about 113 from the middle; at 100% standing at 80, its N is about 305 up and its band of zone, coordinates
-- and time under the ring hangs down to about 40.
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
local BUFFS_UP = With(BUFFS, { IconWrap = 1 }) -- (over your frame: rows added upward, your buffs nearest it)
-- Your buffs on your frame: the foot of the buff frame's box 4 over your frame's, their right edges level. (Edit Mode's
-- box for your frame is 16 under the frame's top and 20 in from its right; the buff frame's right 15 is its collapse
-- arrow, which its box leaves out.)
local OVER_PLAYER = At("BOTTOMRIGHT", "TOPRIGHT", -5, -12, "PlayerFrame")
local DEBUFFS = { Orientation = 0, IconWrap = 1, IconDirection = 0, IconLimitDebuffFrame = 8, IconSize = 4, IconPadding = 5 }
local SWING = { Scale = 2, Width = 60, Height = 7 }
local SWING_OFF = With(SWING, { Height = 2 })

-- What the layouts round the middle share: the end caps away, the game's menu and bags (for those without Serene's
-- menu band) in the corner, the party up the left edge over the chat, held by its foot so taller frames grow up and
-- clear of the chat's tabs (30 over its lines), the raid at the top left, the durability figure on your frame's corner
-- and the experience bar along the bottom.
local AROUND = {
	P("MainActionBarEndCap", "EndCapLeft", nil, { Hidden = 1 }),
	P("MainActionBarEndCap", "EndCapRight", nil, { Hidden = 1 }),
	P("MicroMenu", nil, At("BOTTOM", "BOTTOMRIGHT", -16, 2), { Orientation = 1, Order = 0, Size = 0 }),
	P("Bags", nil, At("BOTTOMRIGHT", "BOTTOMLEFT", -4, 0, "MicroMenuContainer")),
	P("UnitFrame", "Party", At("BOTTOMLEFT", "TOPLEFT", 0, 40, "ChatFrame1")),
	P("UnitFrame", "Raid", At("TOPLEFT", "TOPLEFT", 27, 0)),
	P("DurabilityFrame", nil, At("TOPLEFT", "TOPRIGHT", -16, -16, "PlayerFrame"), { Size = 3 }),
	P("StatusTrackingBar", "StatusTrackingBar1", At("CENTER", "BOTTOM", 0, 14)),
	P("StatusTrackingBar", "StatusTrackingBar2", At("TOP", "BOTTOM", 0, -2, "MainStatusTrackingBarContainer")),
}

-- The compass at the bottom's middle at 90%, standing low enough that its zone and time, on the ring's foot (the
-- templates' band), just clear the experience bar (its middle about 137 up, its N about 244); the bars in blocks of
-- six by two either side of it, side by side, their inner ends 34 clear of its letters: Action Bars 1 and 3 on the
-- left, 2 and 7 on the right; Action Bar 8 small on the left's outer block, the vehicle's leave button beside it; the
-- chat at the bottom left, as wide as the blocks leave room for.
local HUB = {
	P("ChatFrame", nil, At("BOTTOMLEFT", "BOTTOMLEFT", 34, 34), With(CHAT, { WidthHundreds = 3, WidthTensAndOnes = 10 })),
	P("Minimap", nil, At("BOTTOM", "BOTTOM", 0, 35), { HeaderUnderneath = 0, Size = 4 }),
	P("ActionBar", "MainBar", At("BOTTOMRIGHT", "BOTTOM", -140, 28), With(BLOCK, { HideBarArt = 1, HideBarScrolling = 1 })),
	P("ActionBar", "Bar3", At("BOTTOMRIGHT", "BOTTOM", -428, 28), BLOCK),
	P("ActionBar", "Bar2", At("BOTTOMLEFT", "BOTTOM", 140, 28), BLOCK),
	P("ActionBar", "ExtraBar2", At("BOTTOMLEFT", "BOTTOM", 428, 28), BLOCK),
	P("ActionBar", "ExtraBar3", At("BOTTOMLEFT", "TOPLEFT", 0, 4, "MultiBarBottomRight"), SMALL),
	P("VehicleLeaveButton", nil, At("BOTTOMRIGHT", "TOPRIGHT", 0, 4, "MultiBarBottomRight")),
}

-- The compass in the middle: Action Bar 6 in two rows over the compass, between your frame and the target's, which
-- hangs from its side, the focus beyond; the cast bar right over it and the swing timers stacked over that, each hung
-- from the one under it, so nothing comes between the band and the compass's ring and nothing reaches the target's
-- buffs; your buffs left of your frame, their top level with its card's (the frame's top 16 is empty), with the debuffs
-- over them; the pet under you and the totem bar over you; the stance and pet bars on the right's outer block, in one
-- place (no class has both; the pet's in three rows). Action Bar 3 in four rows of three, so the chat beside it is
-- 435 wide; Action Bar 8 on the right's inner block (on Action Bar 3, now taller, it would reach your buffs).
-- (The cast bar's Edit Mode box reaches 12 under the bar, for its time.)
local BAND = {
	P("ChatFrame", nil, At("BOTTOMLEFT", "BOTTOMLEFT", 34, 34), With(CHAT, { WidthHundreds = 4, WidthTensAndOnes = 35 })),
	P("ActionBar", "Bar3", At("BOTTOMRIGHT", "BOTTOM", -428, 28), With(BAR, { NumRows = 4 })),
	P("ActionBar", "ExtraBar3", At("BOTTOMLEFT", "TOPLEFT", 0, 4, "MultiBarBottomLeft"), SMALL),
	P("ActionBar", "ExtraBar1", At("TOPLEFT", "BOTTOM", -114, 339), With(BAR, { NumRows = 2, IconSize = 3 })),
	P("CastBar", nil, At("BOTTOM", "TOP", 0, 16, "MultiBar5"), CAST),
	P("UnitFrame", "Player", At("TOPLEFT", "BOTTOM", -330, 347), PLAYER),
	P("UnitFrame", "Target", At("BOTTOMLEFT", "BOTTOMRIGHT", -16, -18, "MultiBar5"), TARGET),
	P("UnitFrame", "Focus", At("TOPLEFT", "BOTTOM", 306, 336), FOCUS),
	P("UnitFrame", "Pet", At("TOPLEFT", "TOPLEFT", 74, -79, "PlayerFrame")),
	P("TotemActionBar", nil, At("BOTTOMLEFT", "TOPLEFT", 20, -12, "PlayerFrame")),
	P("AuraFrame", "BuffFrame", At("TOPLEFT", "BOTTOM", -574, 331), BUFFS),
	P("AuraFrame", "DebuffFrame", At("BOTTOMLEFT", "TOPLEFT", 0, 4, "BuffFrame"), DEBUFFS),
	P("SwingTimer", "MainHand", At("BOTTOM", "TOP", 0, 4, "PlayerCastingBarFrame"), SWING),
	P("SwingTimer", "OffHand", At("BOTTOM", "TOP", 0, 2, "SwingTimerMainHandFrame"), SWING_OFF),
	P("SwingTimer", "Ranged", At("BOTTOM", "TOP", 0, 2, "SwingTimerOffHandFrame"), SWING),
	P("ActionBar", "StanceBar", At("BOTTOMRIGHT", "TOPRIGHT", 0, 4, "MultiBar6"), { NumRows = 1 }),
	P("ActionBar", "PetActionBar", At("BOTTOMRIGHT", "TOPRIGHT", 0, 4, "MultiBar6"), { NumRows = 3 }),
}

-- Mirror and Healer: your frame and the target's on the inner blocks either side of the compass, each the other's
-- reflection, their feet 16 over the blocks (room for the row the target of target hangs in, under the target's card):
-- the pet's frame outward of yours, the focus outward of the target's, your buffs over your frame as the target's are
-- over its (growing up from it, the debuffs over them).
-- Action Bar 6 small on the right's outer block, mirroring 8.
local function Pair(x, foot)
	return {
		P("UnitFrame", "Player", At("BOTTOMRIGHT", "BOTTOM", -x, foot), PLAYER),
		P("UnitFrame", "Target", At("BOTTOMLEFT", "BOTTOM", x, foot), TARGET),
		P("UnitFrame", "Pet", At("TOPRIGHT", "TOPLEFT", -12, 0, "PlayerFrame")),
		P("UnitFrame", "Focus", At("TOPLEFT", "TOPRIGHT", 12, 0, "TargetFrame"), FOCUS),
		P("AuraFrame", "BuffFrame", OVER_PLAYER, BUFFS_UP),
		P("AuraFrame", "DebuffFrame", At("BOTTOMLEFT", "TOPLEFT", 0, 4, "BuffFrame"), DEBUFFS),
		P("ActionBar", "ExtraBar1", At("BOTTOMRIGHT", "TOPRIGHT", 0, 4, "MultiBar6"), SMALL),
	}
end

-- Over the compass, just clear of its N: the stance, totem and pet bars in one place (no class has more than one).
local function Over(y)
	return {
		P("ActionBar", "StanceBar", At("BOTTOM", "BOTTOM", 0, y), { NumRows = 1 }),
		P("ActionBar", "PetActionBar", At("BOTTOM", "BOTTOM", 0, y), { NumRows = 1 }),
		P("TotemActionBar", nil, At("BOTTOM", "BOTTOM", 0, y)),
	}
end

-- Mirror: the frames' inner ends over the blocks' inner ends; between them, over the compass, the stance, totem and
-- pet bars, the swing timers over them and the cast bar on top.
local MIRROR = Join(Pair(140, 136), Over(249), {
	P("SwingTimer", "Ranged", At("BOTTOM", "BOTTOM", 0, 287), SWING),
	P("SwingTimer", "MainHand", At("BOTTOM", "BOTTOM", 0, 308), SWING),
	P("SwingTimer", "OffHand", At("BOTTOM", "BOTTOM", 0, 329), SWING_OFF),
	P("CastBar", nil, At("BOTTOM", "BOTTOM", 0, 353), CAST),
})

-- Healer: over the compass the stance, totem and pet bars, the cast bar, then the party in a row of the game's
-- raid-style frames, or the raid in rows of five, growing upward from there (the game shrinks the raid's frame to the
-- groups there are); your frame and the target's further out than Mirror's, so your buffs, which start from your
-- frame's inner end, keep clear of the tiles; the swing timers stacked on Action Bar 6.
-- The tiles' width and size are the layout's: five of them are 400 across, and any wider would run under your buffs
-- and the target's.
local TILES = { FrameWidth = 8, FrameSize = 0 } -- (80 across: the slider's units over its least, 72; at 100%)
local HEALER = Join(Pair(190, 136), Over(249), {
	P("CastBar", nil, At("BOTTOM", "BOTTOM", 0, 293), CAST),
	P("UnitFrame", "Party", At("BOTTOM", "BOTTOM", 0, 321),
		With(TILES, { UseRaidStylePartyFrames = 1, UseHorizontalGroups = 1 })),
	P("UnitFrame", "Raid", At("BOTTOM", "BOTTOM", 0, 321),
		With(TILES, { RaidGroupDisplayType = "RaidGroupDisplayType.SeparateGroupsHorizontal" })),
	P("SwingTimer", "MainHand", At("BOTTOMRIGHT", "TOPRIGHT", 0, 4, "MultiBar5"), SWING),
	P("SwingTimer", "OffHand", At("BOTTOMRIGHT", "TOPRIGHT", 0, 2, "SwingTimerMainHandFrame"), SWING_OFF),
	P("SwingTimer", "Ranged", At("BOTTOMRIGHT", "TOPRIGHT", 0, 2, "SwingTimerOffHandFrame"), SWING),
})

-- Horizon: as low as it goes. Action Bars 1 and 2 side by side along the bottom; over them Action Bar 3 with your
-- frame and the target's either side, and outward of those Action Bars 4 and 5 as small blocks, the pet's frame on the
-- one and the focus on the other; the stance, totem and pet bars right over Action Bar 3, the cast bar and swing timers
-- in a column over them; your buffs over your frame, lifted clear of the pet's frame (Serene's row of them is wider
-- than your frame and reaches over it); Action Bars 6 to 8 standing up the right edge, small; the compass in the bottom
-- right corner, its band's foot level with the chat's, the tooltip left of it, its foot over the focus; the chat a
-- little narrower to keep clear of Action Bar 4; the game's menu and bags in the top right corner.
-- (Your frame's and the target's outer 20 are outside their cards, so the blocks hang from their very edges.)
local UPRIGHT_SMALL = With(UPRIGHT, { IconSize = 3 })
local HORIZON = {
	P("ActionBar", "MainBar", At("BOTTOMRIGHT", "BOTTOM", -6, 28), With(BAR, { HideBarArt = 1, HideBarScrolling = 1 })),
	P("ActionBar", "Bar2", At("BOTTOMLEFT", "BOTTOM", 6, 28), BAR),
	P("ActionBar", "Bar3", At("BOTTOM", "BOTTOM", 0, 79), BAR),
	P("UnitFrame", "Player", At("BOTTOMRIGHT", "BOTTOM", -293, 79), PLAYER),
	P("UnitFrame", "Target", At("BOTTOMLEFT", "BOTTOM", 293, 79), TARGET),
	P("ActionBar", "RightBar1", At("BOTTOMRIGHT", "BOTTOMLEFT", 0, 0, "PlayerFrame"), SMALL),
	P("ActionBar", "RightBar2", At("BOTTOMLEFT", "BOTTOMRIGHT", 0, 0, "TargetFrame"), SMALL),
	P("UnitFrame", "Pet", At("BOTTOMRIGHT", "TOPRIGHT", 0, 4, "MultiBarRight")),
	P("UnitFrame", "Focus", At("BOTTOMLEFT", "TOPLEFT", -20, -14, "MultiBarLeft"), FOCUS),
	P("AuraFrame", "BuffFrame", At("BOTTOMRIGHT", "TOPRIGHT", -5, 60, "PlayerFrame"), BUFFS_UP),
	P("AuraFrame", "DebuffFrame", At("BOTTOMLEFT", "TOPLEFT", 0, 4, "BuffFrame"), DEBUFFS),
	-- (one place for the three: no class has more than one of them)
	P("ActionBar", "StanceBar", At("BOTTOM", "TOP", 0, 4, "MultiBarBottomRight"), { NumRows = 1 }),
	P("ActionBar", "PetActionBar", At("BOTTOM", "TOP", 0, 4, "MultiBarBottomRight"), { NumRows = 1 }),
	P("TotemActionBar", nil, At("BOTTOM", "TOP", 0, 4, "MultiBarBottomRight")),
	P("CastBar", nil, At("BOTTOM", "BOTTOM", 0, 176), CAST),
	P("SwingTimer", "Ranged", At("BOTTOM", "BOTTOM", 0, 200), SWING),
	P("SwingTimer", "MainHand", At("BOTTOM", "BOTTOM", 0, 221), SWING),
	P("SwingTimer", "OffHand", At("BOTTOM", "BOTTOM", 0, 242), SWING_OFF),
	P("VehicleLeaveButton", nil, At("BOTTOMLEFT", "BOTTOMRIGHT", 6, 0, "MultiBarBottomLeft")),
	P("ActionBar", "ExtraBar1", At("RIGHT", "RIGHT", -5, 100), UPRIGHT_SMALL),
	P("ActionBar", "ExtraBar2", At("RIGHT", "LEFT", -2, 0, "MultiBar5"), UPRIGHT_SMALL),
	P("ActionBar", "ExtraBar3", At("RIGHT", "LEFT", -2, 0, "MultiBar6"), UPRIGHT_SMALL),
	P("Minimap", nil, At("BOTTOMRIGHT", "BOTTOMRIGHT", -10, 73), { HeaderUnderneath = 0, Size = 5 }),
	P("HudTooltip", nil, At("BOTTOMRIGHT", "BOTTOMRIGHT", -248, 256)),
	P("MicroMenu", nil, At("TOPRIGHT", "TOPRIGHT", -4, -4), { Orientation = 0, Order = 0, Size = 0 }),
	P("Bags", nil, At("TOPRIGHT", "BOTTOMRIGHT", 0, -4, "MicroMenuContainer")),
	P("ChatFrame", nil, At("BOTTOMLEFT", "BOTTOMLEFT", 34, 34), With(CHAT, { WidthHundreds = 3, WidthTensAndOnes = 40 })),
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
-- it, the chat narrows. band: where the compass has its zone and time, compassBand; without one, the player's own)
local TEMPLATES = {
	{ key = "classic", name = "Classic",
		text = "The compass at the top right, your frame and the target's at the top left, the bars along the bottom and up the right edge: the arrangement the game has always had.",
		place = CLASSIC },
	{ key = "compass", name = "The compass in the middle",
		text = "The compass at the bottom in the middle with the action bars either side of it, and the band of your frame, the target's and the cast bar above.",
		wing = -579, band = "foot",
		place = Join(AROUND, HUB, BAND) },
	{ key = "mirror", name = "Mirror",
		text = "The compass in the middle with the bars either side, your frame and the target's level beside it, each the other's reflection.",
		wing = -720, band = "foot",
		place = Join(AROUND, HUB, MIRROR) },
	{ key = "healer", name = "Healer",
		text = "The compass in the middle with the bars either side, your party or raid right above it as tiles, your frame and the target's either side of them.",
		wing = -720, band = "foot",
		place = Join(AROUND, HUB, HEALER) },
	{ key = "horizon", name = "Horizon",
		text = "Everything low and level along the bottom, the chat at one end and the compass at the other, the screen above left free.",
		wing = -690,
		place = Join(AROUND, HORIZON) },
}

local changed = false -- (a layout put in place or left this session: a reload owed)
local notes = {}      -- (what the last one couldn't place, and a narrowed chat, for /serene debug)

local function Enums(name) return Enum and Enum[name] end

local function Manager()
	local m = G("EditModeManagerFrame")
	return m and rawget(m, "layoutInfo") and m or nil
end

local function Character() return (Enums("EditModeLayoutType") or {}).Character end

function ns.LayoutChanged() return changed end

-- A reload owed from here on; a fight while it is still owed is said as it starts (until the reload, the game refuses
-- what Serene's call left it reading: the bars' buttons as they show and hide, the party's and the target's frames).
local fights
local function Owe()
	changed = true
	if fights then return end
	fights = CreateFrame("Frame")
	pcall(fights.RegisterEvent, fights, "PLAYER_REGEN_DISABLED")
	fights:SetScript("OnEvent", function()
		ns.Print("the layout is still waiting for its reload: until you /reload, the game refuses Serene's bars and"
			.. " frames in a fight")
	end)
end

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

-- Serene's layout made from the template and put in place (a reload owed).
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
	-- (the player's own layout, where they had the top bar and buffs and the compass's band, kept once: until they go
	-- back to it)
	if not Ours(active) then
		store.back, store.backType = active.layoutName, active.layoutType
		store.topPos, store.auraAt = Copy(ns.db.topPos), Copy(ns.db.auraAt)
		store.band = ns.db.compassBand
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
	ns.db.compassBand = template.band or store.band or ns.DEFAULTS.compassBand
	Owe()
	return true
end

-- The player's own layout in use again, with the top bar, the buffs and the compass's band as they had them (a reload
-- owed).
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
	ns.db.compassBand = store.band or ns.DEFAULTS.compassBand
	ns.db.layoutsBy[ns.Who()] = nil
	Owe()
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

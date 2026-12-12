-- Layouts.lua: a template made into the character's own Edit Mode layout called Serene, on a copy of the player's own,
-- and put in place; another template replacing it, built on their own again; the way back to their own, with the top
-- bar and buffs where they had them; refused in a fight, with Edit Mode open, with the character's layouts full; the
-- chat narrowing beside the band on a narrow screen; and the setup's page of cards.
-- Edit Mode is imitated as the game's own code drives it: the manager's layouts (the game's presets first), C_EditMode
-- saving them and putting one in place, the Modern layout's default places. The names are this client's
-- (EditModeManagerConstantsDocumentation), so a template naming something the client hasn't fails here.

local ns = wow.load()

local LATEST = ns.Setup.news[#ns.Setup.news][1]

Enum.EditModeSystem = { ActionBar = 0, CastBar = 1, Minimap = 2, UnitFrame = 3, EncounterBar = 4, ExtraAbilities = 5,
	AuraFrame = 6, TalkingHeadFrame = 7, ChatFrame = 8, VehicleLeaveButton = 9, LootFrame = 10, HudTooltip = 11,
	ObjectiveTracker = 12, MicroMenu = 13, Bags = 14, StatusTrackingBar = 15, DurabilityFrame = 16, TimerBars = 17,
	VehicleSeatIndicator = 18, ArchaeologyBar = 19, CooldownViewer = 20, PersonalResourceDisplay = 21,
	EncounterEvents = 22, DamageMeter = 23, RaidWarning = 24, TotemActionBar = 25, MainActionBarEndCap = 26,
	GroupFinder = 27, LossOfControl = 28, SwingTimer = 29, GamepadMainActionBar = 30 }
Enum.EditModeLayoutType = { Preset = 0, Account = 1, Character = 2, Override = 3 }
Enum.EditModePresetLayouts = { Modern = 0, Classic = 1, Gamepad = 2 }
Enum.EditModeActionBarSystemIndices = { MainBar = 1, Bar2 = 2, Bar3 = 3, RightBar1 = 4, RightBar2 = 5, ExtraBar1 = 6,
	ExtraBar2 = 7, ExtraBar3 = 8, StanceBar = 11, PetActionBar = 12, PossessActionBar = 13 }
Enum.EditModeUnitFrameSystemIndices = { Player = 1, Target = 2, Focus = 3, Party = 4, Raid = 5, Boss = 6, Arena = 7,
	Pet = 8 }
Enum.EditModeAuraFrameSystemIndices = { BuffFrame = 1, DebuffFrame = 2, ExternalDefensivesFrame = 3 }
Enum.EditModeStatusTrackingBarSystemIndices = { StatusTrackingBar1 = 1, StatusTrackingBar2 = 2 }
Enum.EditModeSwingTimerSystemIndices = { MainHand = 1, OffHand = 2, Ranged = 3 }
Enum.EditModeMainActionBarEndCapSystemIndices = { EndCapLeft = 1, EndCapRight = 2 }
Enum.EditModeActionBarSetting = { Orientation = 0, NumRows = 1, NumIcons = 2, IconSize = 3, IconPadding = 4,
	VisibleSetting = 5, HideBarArt = 6, DeprecatedSnapToSide = 7, HideBarScrolling = 8, AlwaysShowButtons = 9 }
Enum.EditModeCastBarSetting = { BarSize = 0, LockToPlayerFrame = 1, ShowCastTime = 2 }
Enum.EditModeMinimapSetting = { HeaderUnderneath = 0, RotateMinimap = 1, Size = 2, IconScale = 3 }
Enum.EditModeUnitFrameSetting = { HidePortrait = 0, CastBarUnderneath = 1, BuffsOnTop = 2, UseLargerFrame = 3,
	UseRaidStylePartyFrames = 4, ShowPartyFrameBackground = 5, UseHorizontalGroups = 6, CastBarOnSide = 7,
	ShowCastTime = 8, ViewRaidSize = 9, FrameWidth = 10, FrameHeight = 11, DisplayBorder = 12, RaidGroupDisplayType = 13,
	SortPlayersBy = 14, RowSize = 15, FrameSize = 16, ViewArenaSize = 17, AuraOrganizationType = 18,
	DebuffIconSize = 19, Opacity = 20, BigDefensiveIconSize = 21, BuffIconSize = 22 }
Enum.EditModeAuraFrameSetting = { Orientation = 0, IconWrap = 1, IconDirection = 2, IconLimitBuffFrame = 3,
	IconLimitDebuffFrame = 4, IconSize = 5, IconPadding = 6, DeprecatedShowFull = 7, VisibleSetting = 8, Opacity = 9,
	ShowDispelType = 10 }
Enum.EditModeChatFrameSetting = { WidthHundreds = 0, WidthTensAndOnes = 1, HeightHundreds = 2, HeightTensAndOnes = 3 }
Enum.EditModeMicroMenuSetting = { Orientation = 0, Order = 1, Size = 2, DeprecatedEyeSize = 3 }
Enum.EditModeBagsSetting = { Orientation = 0, Direction = 1, Size = 2, BagSlotPadding = 3 }
Enum.EditModeStatusTrackingBarSetting = { Height = 0, Width = 1, TextSize = 2, Size = 3 }
Enum.EditModeDurabilityFrameSetting = { Size = 0 }
Enum.EditModeSwingTimerSetting = { Scale = 0, Opacity = 1, Visibility = 2, Width = 3, Height = 4, ShowBarTitle = 5,
	ShowTime = 6 }
Enum.EditModeMainActionBarEndCapSetting = { Hidden = 0 }
Enum.RaidGroupDisplayType = { SeparateGroupsVertical = 0, SeparateGroupsHorizontal = 1, CombineGroupsVertical = 2,
	CombineGroupsHorizontal = 3 }
Constants = { EditModeConsts = { EditModeMaxLayoutsPerType = 5 } }

local S = Enum.EditModeSystem

-- Every system, each with its frames, as a layout holds them; a few already carrying settings of the player's.
local function Systems(x)
	local systems = {}
	for name, system in pairs(S) do
		local indices = Enum["EditMode" .. name .. "SystemIndices"]
		local function Add(index)
			systems[#systems + 1] = { system = system, systemIndex = index, isInDefaultPosition = false, settings = {},
				anchorInfo = { point = "CENTER", relativeTo = "UIParent", relativePoint = "CENTER", offsetX = x, offsetY = 0 } }
		end
		if indices then
			for _, index in pairs(indices) do Add(index) end
		else
			Add(nil)
		end
	end
	return systems
end

local function Layout(name, kind, x)
	return { layoutName = name, layoutType = kind, systems = Systems(x) }
end

local function System(info, system, index)
	for _, each in ipairs(info.systems) do
		if each.system == system and each.systemIndex == index then return each end
	end
end

local function Setting(entry, id)
	for _, each in ipairs(entry.settings) do
		if each.setting == id then return each.value end
	end
end

-- The game's side: what is saved, what is in place, and what was asked of it.
local game = { saved = nil, calls = {} }
local manager = EditModeManagerFrame

-- (the manager hears EDIT_MODE_LAYOUTS_UPDATED: its layouts are the presets and then the saved ones)
local function Update(active)
	manager.layoutInfo = { layouts = {}, activeLayout = active }
	for _, each in ipairs(game.saved) do manager.layoutInfo.layouts[#manager.layoutInfo.layouts + 1] = each end
end

local function Fresh(layouts, active)
	game.saved = layouts
	Update(active)
end

local CopyOf
CopyOf = function(t)
	if type(t) ~= "table" then return t end
	local copy = {}
	for k, v in pairs(t) do copy[k] = CopyOf(v) end
	return copy
end

C_EditMode = {
	SaveLayouts = function(info)
		table.insert(game.calls, "save")
		game.saved = CopyOf(info.layouts)
	end,
	SetActiveLayout = function(index)
		table.insert(game.calls, "active " .. index)
		Update(index)
	end,
	OnLayoutAdded = function(index, activate)
		table.insert(game.calls, "added " .. index)
		if activate then Update(index) end
	end,
}
function manager:GetActiveLayoutInfo() return self.layoutInfo.layouts[self.layoutInfo.activeLayout] end
function manager:RevertAllChanges()
	table.insert(game.calls, "read again")
	Update(self.layoutInfo.activeLayout)
end

-- (the Modern layout's places: every default one at the bottom, 7 up)
EditModePresetLayoutManager = {
	GetPresetLayoutSystemAnchorInfo = function(_, layout, system, index)
		assert(layout == Enum.EditModePresetLayouts.Modern, "the Modern layout")
		return { point = "BOTTOM", relativeTo = "UIParent", relativePoint = "BOTTOM", offsetX = system, offsetY = 7 }
	end,
}

-- The game's two presets, then the player's account layout "Mine" in use.
local function Start(extra)
	local layouts = { Layout("Modern", Enum.EditModeLayoutType.Preset, 1), Layout("Classic", Enum.EditModeLayoutType.Preset, 2),
		Layout("Mine", Enum.EditModeLayoutType.Account, 3) }
	for _, each in ipairs(extra or {}) do layouts[#layouts + 1] = each end
	local endCap = System(layouts[3], S.MainActionBarEndCap, 1)
	endCap.settings = { { setting = Enum.EditModeMainActionBarEndCapSetting.Hidden, value = 0 } }
	local main = System(layouts[3], S.ActionBar, 1)
	main.settings = { { setting = Enum.EditModeActionBarSetting.NumRows, value = 2 },
		{ setting = Enum.EditModeActionBarSetting.VisibleSetting, value = 1 } }
	Fresh(layouts, 3)
	game.calls = {}
end

local function Ours()
	local found
	for index, each in ipairs(game.saved) do
		if each.layoutName == "Serene" and each.layoutType == Enum.EditModeLayoutType.Character then
			assert(not found, "one Serene layout")
			found = index
		end
	end
	return found and game.saved[found], found
end

test("every template places systems, frames and settings this client has", function()
	wow.login({ setupSeen = LATEST })
	UIParent:SetSize(2133, 1200) -- (the screen they were made on, at 2560x1440)
	for _, template in ipairs(ns.LAYOUTS) do
		Start()
		ok(ns.LayoutPick(template.key), template.key)
		eq(ns.LayoutsNotes(), {}, template.key .. ": nothing left unplaced")
	end
	clean()
end)

test("a layout is made on the player's own, as the character's, and put in place", function()
	wow.login({ setupSeen = LATEST, topPos = { x = 5, y = 6 }, auraAt = { -10, -20 } })
	Start()
	local mine = game.saved[3]
	ok(ns.LayoutPick("mirror"))
	local info, index = Ours()
	eq(index, 4, "after the player's layouts")
	eq(game.calls, { "save", "added 4" }, "saved, then added the game's way (which puts it in place)")
	eq(manager.layoutInfo.activeLayout, 4, "in place")
	local player = System(info, S.UnitFrame, 1)
	eq(player.anchorInfo, { point = "TOPRIGHT", relativeTo = "UIParent", relativePoint = "BOTTOM", offsetX = -150,
		offsetY = 340 }, "the player's frame held to the bottom's middle")
	eq(player.isInDefaultPosition, false)
	eq(System(info, S.HudTooltip, nil).anchorInfo.offsetX, 3, "what the template doesn't place stays the player's")
	local main = System(info, S.ActionBar, 1)
	eq(Setting(main, Enum.EditModeActionBarSetting.HideBarArt), 1, "a setting the template sets")
	eq(Setting(main, Enum.EditModeActionBarSetting.VisibleSetting), 1, "a setting it doesn't, kept")
	eq(System(mine, S.UnitFrame, 1).anchorInfo.offsetX, 3, "the player's own layout untouched")
	eq(System(mine, S.ActionBar, 1).settings[1].value, 2, "its settings untouched")
	eq(ns.LayoutNow(), "mirror")
	ok(ns.LayoutChanged(), "a reload owed")
	eq(ns.db.topPos, nil, "the top bar where the layout has it")
	eq(ns.db.auraAt, nil, "the buffs on the layout's place")
	clean()
end)

test("another template replaces Serene's layout, built on the player's own again", function()
	wow.login({ setupSeen = LATEST })
	Start()
	ns.LayoutPick("compass")
	local _, index = Ours()
	eq(Setting(System(Ours(), S.MainActionBarEndCap, 1), Enum.EditModeMainActionBarEndCapSetting.Hidden), 1,
		"the layouts round the middle hide the end caps")
	game.calls = {}
	ns.LayoutPick("classic")
	local info, again = Ours()
	eq(again, index, "the same layout")
	eq(game.calls, { "save", "read again" }, "the layout in use, read again")
	eq(Setting(System(info, S.MainActionBarEndCap, 1), Enum.EditModeMainActionBarEndCapSetting.Hidden), 0,
		"on the player's own, not the last one")
	local compass = System(info, S.Minimap, nil)
	eq(compass.anchorInfo, { point = "BOTTOM", relativeTo = "UIParent", relativePoint = "BOTTOM", offsetX = S.Minimap,
		offsetY = 7 }, "a default place is the Modern layout's")
	eq(compass.isInDefaultPosition, true, "and the game's to keep")
	for _, each in ipairs(info.systems) do
		if each.system == S.ActionBar and each.systemIndex ~= Enum.EditModeActionBarSystemIndices.PossessActionBar then
			eq(each.isInDefaultPosition, false, "every bar placed (the game's places for 6 to 8 are at the top)")
		end
	end
	eq(ns.LayoutNow(), "classic")
	clean()
end)

test("back to the player's own: in place again, the top bar and buffs where they were", function()
	wow.login({ setupSeen = LATEST, topPos = { x = 5, y = 6 }, auraAt = { -10, -20 } })
	Start()
	ns.LayoutPick("mirror")
	ns.LayoutPick("compass")
	game.calls = {}
	ok(ns.LayoutBack())
	eq(game.calls, { "active 3" }, "the player's own in place")
	eq(ns.db.topPos, { x = 5, y = 6 }, "the top bar where it was dragged")
	eq(ns.db.auraAt, { -10, -20 }, "the buffs too")
	eq(ns.LayoutNow(), "own")
	ok(Ours(), "Serene's layout stays, for Edit Mode")
	no(ns.LayoutBack(), "nothing to go back from")
	clean()
end)

test("refused in a fight, with Edit Mode open, and with the character's layouts full", function()
	wow.login({ setupSeen = LATEST })
	Start()
	wow.fight(true)
	no(ns.LayoutPick("mirror"), "in a fight")
	ok(said("not in a fight"))
	wow.fight(false)
	manager:Show()
	no(ns.LayoutPick("mirror"), "Edit Mode open")
	ok(said("close Edit Mode first"))
	manager:Hide()
	eq(game.calls, {}, "nothing written")
	local full = {}
	for i = 1, 5 do full[i] = Layout("Alt " .. i, Enum.EditModeLayoutType.Character, 9) end
	Start(full)
	no(ns.LayoutPick("mirror"), "five already")
	ok(said("delete one for Serene's"))
	eq(game.calls, {}, "nothing written")
	eq(ns.LayoutNow(), "own")
	clean()
end)

test("a setting's value from another of the game's lists, by its name", function()
	wow.login({ setupSeen = LATEST })
	UIParent:SetSize(2133, 1200)
	Start()
	ns.LayoutPick("healer")
	local raid = System(Ours(), S.UnitFrame, Enum.EditModeUnitFrameSystemIndices.Raid)
	eq(Setting(raid, Enum.EditModeUnitFrameSetting.RaidGroupDisplayType),
		Enum.RaidGroupDisplayType.SeparateGroupsHorizontal, "the raid in rows of five")
	eq(ns.LayoutsNotes(), {})
	local kept = Enum.RaidGroupDisplayType
	Enum.RaidGroupDisplayType = nil
	Start()
	ns.LayoutPick("healer")
	eq(ns.LayoutsNotes(), { "UnitFrame RaidGroupDisplayType: no RaidGroupDisplayType.SeparateGroupsHorizontal" },
		"a list this client hasn't: left as it was, and said")
	Enum.RaidGroupDisplayType = kept
	UIParent:SetSize(1365, 768)
	clean()
end)

test("the chat narrows beside the band on a narrow screen, never below the least", function()
	wow.login({ setupSeen = LATEST })
	local function Chat(width)
		UIParent:SetSize(width, 900)
		Start()
		ns.LayoutPick("mirror")
		local chat = System(Ours(), S.ChatFrame, nil)
		local F = Enum.EditModeChatFrameSetting
		return Setting(chat, F.WidthHundreds) * 100 + Setting(chat, F.WidthTensAndOnes)
	end
	eq(Chat(2133), 428, "as made, where it fits")
	eq(Chat(1900), 316, "up to the bars at the band's left end")
	eq(Chat(1600), 300, "the least")
	ok(said("the chat narrowed") == nil, "said only in the debug")
	ns.LayoutsDebug()
	ok(said("the chat narrowed to 300"))
	UIParent:SetSize(1365, 768)
	clean()
end)

-- A shown text in the setup containing these words, and the frame holding it.
local function Seen(words)
	local function Walk(frame)
		for _, region in ipairs({ frame:GetRegions() }) do
			local text = region.GetText and region:GetText()
			if type(text) == "string" and text:find(words, 1, true) and region:IsVisible() then return region, frame end
		end
		for _, child in ipairs({ frame:GetChildren() }) do
			local region, owner = Walk(child)
			if region then return region, owner end
		end
	end
	if not (SereneSetup and SereneSetup:IsShown()) then return nil end
	return Walk(SereneSetup)
end

local function Card(key)
	for _, f in ipairs(wow.frames) do
		if rawget(f, "layout") == key and f:IsVisible() then return f end
	end
end

test("the setup's page: the layout in use in gold, picking one owes a reload, /serene layout opens it", function()
	wow.login({ setupSeen = LATEST })
	Start()
	wow.slash("/serene layout")
	ok(Seen("Where things are"), "the page")
	ok(Card("own") and Card("classic") and Card("compass") and Card("mirror")
		and Card("healer") and Card("horizon"), "the cards")
	ok(Card("own").IsOn(), "the player's own in use")
	Card("compass"):Click()
	eq(ns.LayoutNow(), "compass")
	ok(Card("compass").IsOn(), "now that one")
	no(Card("own").IsOn())
	local _, skip = Seen("Skip to the end")
	skip:Click()
	ok(Seen("put in place by a reload"), "the last page says so")
	local _, button = Seen("Reload")
	button:Click()
	ok(wow.reloaded, "reloaded")
	clean()
end)

test("no page for layouts where the client has none", function()
	C_EditMode = nil
	wow.login({ setupSeen = LATEST })
	no(ns.LayoutReady())
	ns.OpenSetup("layout")
	ok(Seen("Welcome to Serene"), "the setup from its first page")
	for _ = 1, 12 do
		no(Seen("Where things are"), "never the layouts' page")
		local _, button = Seen("Next")
		if not button then local _, first = Seen("Set up") button = first end
		if not button then break end
		button:Click()
	end
	ok(Seen("Ready"), "through to the end")
	clean()
end)

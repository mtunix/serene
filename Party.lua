local _, ns = ...
local Safe, Clean = ns.Safe, ns.Clean

-- The raid frames made calm: the game's own raid-style frames (Edit Mode's raid frames, and its party frames when
-- "Use Raid-Style Party Frames" is on), each member's tile restyled, nothing new beside them. Edit Mode still places,
-- sizes and sorts them, a click still targets, the right click still opens the game's menu, the game still fills the
-- bars and fades a member who is out of range. Only looks change:
--   - each tile its own piece of glass in a hairline of the game's soft gold; the game's gradient fill, its
--     background and the groups' ornate borders put away;
--   - health flat, in the member's class colour, a little quieter (grey: dead, a ghost, offline); power a thin line
--     under it in its kind's colour, where Edit Mode shows power bars;
--   - the name in Serene's warm white, the words in the middle (Dead, Offline...) muted, each group's title quiet;
--   - the tile you target: its hairline bright gold; a member a mob is after: soft red.
-- Their auras are Serene's own (PartyAuras.lua). The portrait party frames are cards like the target's (Units.lua).
-- Nothing protected is touched: a tile the game makes in a fight keeps the game's look until the fight is over.
-- Fade.lua fades them as the party group (off unless asked: /serene fade party on).
--   /serene party on|off   (a reload to switch)

local FLAT = "Interface\\Buttons\\WHITE8X8"
local INK, LINE = ns.INK, ns.LINE
local SOFT, MUTED = ns.SOFT_RGB, ns.MUTED_RGB
local GLASS_ALPHA = 0.6
local POWER_HEIGHT = 3  -- the power line under the health
local GREY = { 0.45, 0.45, 0.45 }
local FRIENDLY = { 0.42, 0.68, 0.44 }
local TARGETED = { 1, 0.86, 0.5, 0.95 } -- the hairline of the tile you target
local THREAT = { 0.85, 0.36, 0.3, 0.9 } -- a member a mob is after

-- The tiles, by the names the game gives them: the party's (raid-style), the raid's by group, and the raid's in one
-- list (Edit Mode's "keep groups together" off); the pets' at the end.
local function TileNames()
	local names = {}
	for index = 1, 5 do
		names[#names + 1] = "CompactPartyFrameMember" .. index
		names[#names + 1] = "CompactPartyFramePet" .. index
	end
	for group = 1, 8 do
		for index = 1, 5 do names[#names + 1] = ("CompactRaidGroup%dMember%d"):format(group, index) end
	end
	return names
end
local NAMED = TileNames()
local MOST_LISTED = 80 -- (CompactRaidFrame1 on: the game names them as it makes them, members and pets)

local active = false
local dressed = {}     -- tile -> its parts (a table of Serene's: the tiles are secure, nothing is written on them)
local away = {}        -- region -> true while put away
local hooked = {}      -- region -> true once hooked (hooks can't be taken off: never twice)
local holding = false  -- (Serene's own calls, not heard by its hooks)
local waiting = {}     -- tile -> true: found in a fight, dressed once it is over

local IsRegion, IsSecret = ns.IsRegion, ns.IsSecret

-- (a tile the game names, or a frame in a hook's arguments: secret ones are never looked into)
local function TileOf(frame)
	if IsSecret(frame) or type(frame) ~= "table" then return nil end
	return dressed[frame]
end

local function UnitOf(t)
	local unit = Clean(rawget(t.tile, "displayedUnit")) or Clean(rawget(t.tile, "unit"))
	if type(unit) == "string" then return unit end
end

-- Putting away, kept away ---------------------------------------------------------------------------------------------
-- (the game shows its art again: a new member, the highlight on a new target, a border with Edit Mode)
-- (Hold, PutAway, HookFill, Paint, HookBar and Movable have twins in Units.lua, kept apart: each reads its own
-- file's holding, hooked and active, and a tile's colour is kept in colorOf, not on the secure bar)

-- (twin: Units.lua's Hold)
local function Hold(region)
	holding = true
	pcall(region.SetAlpha, region, 0)
	holding = false
end

-- (twin: Units.lua's PutAway)
local function PutAway(region)
	if not IsRegion(region) then return end
	away[region] = true
	Hold(region)
	if hooked[region] then return end
	hooked[region] = true
	local function Again()
		if holding or not away[region] then return end
		Hold(region)
	end
	hooksecurefunc(region, "SetAlpha", Again)
	if region.Show then hooksecurefunc(region, "Show", Again) end
	if region.SetShown then hooksecurefunc(region, "SetShown", Again) end
end

-- Colours -------------------------------------------------------------------------------------------------------------

local function HealthColor(unit)
	if not unit or not Clean(Safe(UnitExists, unit)) then return GREY end
	-- (an unreadable answer is not "offline")
	if Clean(Safe(UnitIsConnected, unit)) == false then return GREY end
	if ns.UnitHealthColor then return ns.UnitHealthColor(unit) or FRIENDLY end
	return FRIENDLY
end

-- The bars: flat, Serene's colour, again whenever the game puts its own back.
local Paint -- (below)

-- (twin: Units.lua's HookFill, which hooks the fill's SetColorTexture too)
local function HookFill(bar)
	local fill = Safe(bar.GetStatusBarTexture, bar)
	if type(fill) ~= "table" or hooked[fill] then return end
	hooked[fill] = true
	local function Again()
		if holding or not active or Safe(bar.GetStatusBarTexture, bar) ~= fill then return end
		Paint(bar)
	end
	for _, method in ipairs({ "SetAtlas", "SetTexture", "SetVertexColor" }) do
		if type(fill[method]) == "function" then hooksecurefunc(fill, method, Again) end
	end
end

local colorOf = setmetatable({}, { __mode = "k" }) -- bar -> the colour Serene gives it

-- (twin: Units.lua's Paint, which also takes the art's slanted mask off: a tile's fill isn't known to have one)
Paint = function(bar)
	local color = colorOf[bar]
	if not color then return end
	holding = true
	pcall(bar.SetStatusBarTexture, bar, FLAT)
	pcall(bar.SetStatusBarColor, bar, color[1], color[2], color[3], 1)
	holding = false
	HookFill(bar)
end

-- (twin: Units.lua's HookBar)
local function HookBar(bar)
	if hooked[bar] then return end
	hooked[bar] = true
	local function Again()
		if holding or not active then return end
		Paint(bar)
	end
	hooksecurefunc(bar, "SetStatusBarTexture", Again)
	hooksecurefunc(bar, "SetStatusBarColor", Again)
	HookFill(bar)
end

local function Give(bar, color)
	if not bar or not color or colorOf[bar] == color then return end
	colorOf[bar] = color
	Paint(bar)
end

local function Colour(t)
	local unit = UnitOf(t)
	Give(t.health, HealthColor(unit))
	if t.power then Give(t.power, ns.UnitPowerColor and ns.UnitPowerColor(unit) or nil) end
end

-- The words: the name in warm white, the words in the middle muted (the game colours them on each update).
local function Words(t)
	holding = true
	if t.name then
		pcall(t.name.SetVertexColor, t.name, SOFT[1], SOFT[2], SOFT[3])
		pcall(t.name.SetShadowColor, t.name, 0, 0, 0, 0.8)
		pcall(t.name.SetShadowOffset, t.name, 1, -1)
	end
	if t.status then pcall(t.status.SetTextColor, t.status, MUTED[1], MUTED[2], MUTED[3]) end
	holding = false
end

-- The hairline: gold; bright on the tile you target; red on a member a mob is after (as the game's own aggro glow
-- says: shown or not, it decides; an unreadable answer is no aggro).
local function Edge(t)
	local unit = UnitOf(t)
	local color = LINE
	if unit and Clean(Safe(UnitIsUnit, unit, "target")) then
		color = TARGETED
	else
		local aggro = rawget(t.tile, "aggroHighlight")
		if IsRegion(aggro) and Clean(Safe(aggro.IsShown, aggro)) then color = THREAT end
	end
	if t.edgeColor == color then return end
	t.edgeColor = color
	for _, side in ipairs({ "top", "bottom", "left", "right" }) do
		t.lines[side]:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
	end
end

-- Layout --------------------------------------------------------------------------------------------------------------
-- The bars inside the hairline, a pixel of glass around them; the power line under the health, as wide.

-- (twin: Units.lua's Movable, which also notes the part left, for a layout once the fight is over)
local function Movable(region)
	return not (InCombatLockdown() and Clean(Safe(region.IsProtected, region)))
end

local function Layout(t)
	local tile, health, power = t.tile, t.health, t.power
	local px = ns.Pixel(tile)
	local inset = 2 * px
	t.lines:Fit()
	local powered = power and Clean(Safe(power.IsShown, power)) and true or false
	local room = powered and (POWER_HEIGHT + px) or 0
	holding = true
	if Movable(health) then
		pcall(health.ClearAllPoints, health)
		pcall(health.SetPoint, health, "TOPLEFT", tile, "TOPLEFT", inset, -inset)
		pcall(health.SetPoint, health, "BOTTOMRIGHT", tile, "BOTTOMRIGHT", -inset, inset + room)
		t.floor, t.powered = inset + room, powered
	end
	if powered and Movable(power) then
		pcall(power.ClearAllPoints, power)
		pcall(power.SetPoint, power, "TOPLEFT", health, "BOTTOMLEFT", 0, -px)
		pcall(power.SetPoint, power, "BOTTOMRIGHT", tile, "BOTTOMRIGHT", -inset, inset)
	end
	holding = false
	-- (the auras at the tile's foot stand on the health, above the power line)
	if ns.PartyAurasPlace then pcall(ns.PartyAurasPlace, tile) end
end

-- A tile ----------------------------------------------------------------------------------------------------------------

-- (the game's art on a tile: its background under the bar, the gradient's glows, the target's and aggro's frames)
local ART = { "background", "aggroHighlight", "selectionHighlight" }

local function Dress(tile)
	if dressed[tile] then return dressed[tile] end
	local health = rawget(tile, "healthBar")
	if not IsRegion(health) or not health.SetStatusBarTexture then return nil end
	if InCombatLockdown() then
		-- (new textures on a secure frame wait for the fight's end: the game's look until then)
		waiting[tile] = true
		return nil
	end
	waiting[tile] = nil
	local t = { tile = tile, health = health, power = rawget(tile, "powerBar"), name = rawget(tile, "name"),
		status = rawget(tile, "statusText") }
	if not (IsRegion(t.power) and t.power.SetStatusBarTexture) then t.power = nil end
	if not IsRegion(t.name) then t.name = nil end
	if not IsRegion(t.status) then t.status = nil end
	for _, key in ipairs(ART) do PutAway(rawget(tile, key)) end
	if t.power then PutAway(rawget(t.power, "background")) end
	-- (the glass under the bars, on the tile itself: a frame of Serene's would draw over them)
	t.ground = tile:CreateTexture(nil, "BACKGROUND", nil, -8)
	t.ground:SetAllPoints(tile)
	t.ground:SetColorTexture(INK[1], INK[2], INK[3], GLASS_ALPHA)
	t.lines = ns.Hairline(tile, LINE, "OVERLAY")
	t.edgeColor = LINE
	HookBar(health)
	if t.power then HookBar(t.power) end
	dressed[tile] = t
	Layout(t)
	Words(t)
	Colour(t)
	Edge(t)
	if ns.PartyAurasTile then pcall(ns.PartyAurasTile, tile) end
	return t
end

-- The groups' frames: their ornate border away, their title a quiet word.
local chromed = {}
local function Chrome(group)
	if type(group) ~= "table" or chromed[group] then return end
	chromed[group] = true
	PutAway(rawget(group, "borderFrame"))
	local title = rawget(group, "title")
	local text = IsRegion(title) and Safe(title.GetFontString, title)
	if IsRegion(text) then
		pcall(text.SetTextColor, text, MUTED[1], MUTED[2], MUTED[3])
		pcall(text.SetShadowColor, text, 0, 0, 0, 0)
	end
end

local function DressAll()
	if not active then return end
	for _, name in ipairs(NAMED) do
		local tile = _G[name]
		if type(tile) == "table" and not dressed[tile] then pcall(Dress, tile) end
	end
	for index = 1, MOST_LISTED do
		local tile = _G["CompactRaidFrame" .. index]
		if type(tile) ~= "table" then break end
		if not dressed[tile] then pcall(Dress, tile) end
	end
	Chrome(_G.CompactPartyFrame)
	for group = 1, 8 do Chrome(_G["CompactRaidGroup" .. group]) end
	local container = _G.CompactRaidFrameContainer
	if type(container) == "table" then PutAway(rawget(container, "borderFrame")) end
end

local function Refresh()
	if not active then return end
	for _, t in pairs(dressed) do
		pcall(Layout, t)
		pcall(Words, t)
		t.edgeColor = nil
		pcall(Edge, t)
	end
end

-- After the game: each of its updates of a tile, Serene's look again --------------------------------------------------

local function After(name, fn)
	if type(_G[name]) ~= "function" then return end
	hooksecurefunc(name, function(frame)
		if not active then return end
		local t = TileOf(frame)
		if t then pcall(fn, t) end
	end)
end

local function Init()
	if not ns.On("party") then return end
	active = true
	-- (a tile set up, or set up again (Edit Mode, a new member): dressed, or laid out again)
	for _, name in ipairs({ "DefaultCompactUnitFrameSetup", "DefaultCompactMiniFrameSetup" }) do
		if type(_G[name]) == "function" then
			hooksecurefunc(name, function(frame)
				if not active or IsSecret(frame) or type(frame) ~= "table" then return end
				local t = dressed[frame]
				if t then pcall(Layout, t) else pcall(Dress, frame) end
			end)
		end
	end
	After("CompactUnitFrame_UpdateHealthColor", Colour)
	After("CompactUnitFrame_UpdatePowerColor", Colour)
	After("CompactUnitFrame_UpdateName", Words)
	After("CompactUnitFrame_UpdateStatusText", Words)
	After("CompactUnitFrame_UpdateSelectionHighlight", Edge)
	After("CompactUnitFrame_UpdateAggroHighlight", Edge)
	if type(_G.CompactRaidGroup_InitializeForGroup) == "function" then
		hooksecurefunc("CompactRaidGroup_InitializeForGroup", function(group)
			if active and not IsSecret(group) then pcall(Chrome, group) end
		end)
	end
	DressAll()
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
		"PLAYER_TARGET_CHANGED", "UI_SCALE_CHANGED" }) do
		pcall(events.RegisterEvent, events, event)
	end
	local soon = false
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_TARGET_CHANGED" then
			for _, t in pairs(dressed) do pcall(Edge, t) end
			return
		end
		if event == "UI_SCALE_CHANGED" then return Refresh() end
		if event == "PLAYER_REGEN_ENABLED" and not next(waiting) then return end
		-- (on the next frame: the game makes and fills its tiles for the same event first)
		if soon or not C_Timer then return end
		soon = true
		C_Timer.After(0, function()
			soon = false
			DressAll()
		end)
	end)
end

-- /serene debug: the tiles dressed, those waiting for a fight to end.
function ns.PartyDebug()
	if not active then return ns.Print("party: the game's raid frames (/serene party is off)") end
	local count, powered, groups, later = 0, 0, 0, 0
	for _, t in pairs(dressed) do
		count = count + 1
		if t.power and Clean(Safe(t.power.IsShown, t.power)) then powered = powered + 1 end
	end
	for _ in pairs(chromed) do groups = groups + 1 end
	for _ in pairs(waiting) do later = later + 1 end
	ns.Print(("party: %d tiles dressed (%d with power), %d groups%s"):format(count, powered, groups,
		later > 0 and (", " .. later .. " waiting for the fight to end") or ""))
end

-- How high a tile's health bar starts above its lower edge, as Serene laid it out (nil: not laid out by Serene), and
-- whether a power line is under it.
function ns.PartyFloor(tile)
	local t = not IsSecret(tile) and dressed[tile]
	if not t then return nil end
	return t.floor, t.powered
end

ns.PartyTiles = function() return dressed end -- (tests)

table.insert(ns.modules, { init = Init, refresh = Refresh })

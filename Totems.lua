local _, ns = ...
local Safe, Clean = ns.Safe, ns.Clean

-- The shaman's totem bar, still the game's (MultiCastActionBarFrame: placed by Edit Mode, its buttons, Call of the
-- Elements, its pages and its pickers all the game's own), drawn in Serene's look and made to tell what stands:
--   each element's button wears its look (ActionBars.lua), its line or ring in the element's colour: earth ochre,
--   fire ember, water slate, air lavender (Classic keeps the game's coloured frame)
--   the time left of the totem standing for it drains in the element's colour: on Round as an arc of the ring, on
--   Glass as a line on the dark under the icon, on Classic along the icon's foot; with none standing the button is
--   veiled dark, and in a totem's last seconds it glows faintly
--   an element with nothing chosen shows a faint empty socket where the game drew its grey totem (Glass and Round)
--   the pickers (an element's totems, Call's pages) without the game's pane: their totems apart, each square or
--   round as the bar's, the current choice in gold; the game's yellow arrows
--   a small chevron. A picker opens from the chevron, or by resting the mouse on a button for a moment (out of a
--   fight), and closes again once the mouse has left it
--   the game's own row of standing totems under your portrait put away: the bar says it now
-- Timing is never read (secret in a fight): the game's duration object is handed to a status bar's timer, whether a
-- totem stands to SetAlphaFromBoolean, and the last seconds are found by a curve the game samples.
-- Needs Serene's action bars. Settings > Action bars > The totem bar (a reload to switch).

local MEDIA = "Interface\\AddOns\\Serene\\Media\\"
local FLAT = "Interface\\Buttons\\WHITE8X8"
local DISC = MEDIA .. "AuraDisc"
local RING = MEDIA .. "Ring"
local INK = ns.INK
local GOLD = { 1, 0.82, 0.35 }
local SOON = 10        -- a totem's last seconds: its button glows faintly
local FAINT = 0.4      -- that glow's strength (as a class buff running out, ActionBars.lua)
local VEIL = 0.55      -- the dark over a button with no totem standing for it
local SOCKET = 0.55    -- an empty element's socket
local LINE_PX = 2      -- the totem's line, in pixels
local LINGER = 0.4     -- seconds the mouse rests on a button before its picker opens
local LEAVE = 0.6      -- seconds the mouse is away before a picker opened that way closes
local GAP = 8          -- between a picker's totems, and between the first and the button it opened from
local MAT = 2          -- a picker totem's dark mat round its icon (Classic and Glass), in pixels
local INSET = 3 / 45   -- the game's frame covers this much of the icon (as ActionBars.lua)
local GLOW_SCALE = 1.6 -- Glass's and Classic's glow over the button's size (as ActionBars.lua)
local RING_AT = 36 / 128 -- GlowRound's bright line, out from its middle, over its whole size (roundglow.py)

-- The elements by the game's totem slots (fire 1, earth 2, water 3, air 4 on every client so far).
local FIRE, EARTH = _G.FIRE_TOTEM_SLOT or 1, _G.EARTH_TOTEM_SLOT or 2
local WATER, AIR = _G.WATER_TOTEM_SLOT or 3, _G.AIR_TOTEM_SLOT or 4
local TINT = {
	[EARTH] = { 0.76, 0.62, 0.38 }, -- ochre
	[FIRE] = { 0.88, 0.47, 0.30 },  -- ember
	[WATER] = { 0.45, 0.62, 0.82 }, -- slate
	[AIR] = { 0.70, 0.62, 0.88 },   -- lavender
}

local Actions = ns.Actions
local Region = Actions.Region
local active = false
local parts = {}   -- totem button -> { line, veil, glow, mask, element }
local sockets = {} -- the game's element button under it -> { bg, edge, lines, dark, rim }
local dressedFly = {} -- a picker's button -> { lines }
local curve
local opened -- a picker opened by resting the mouse: { parent, away }
local resting = { button = nil, since = 0 }

local function Bar() return rawget(_G, "MultiCastActionBarFrame") end

-- The element a totem button chooses for: its id runs over the pages, four to a page.
local function ElementOf(button)
	local id = Clean(Safe(button.GetID, button))
	if type(id) ~= "number" or id < 1 then return nil end
	return (id - 1) % 4 + 1
end

-- One of the twelve element buttons (not Call or Recall, on the same bar).
local function IsTotemButton(button)
	return Actions.BarOf(button) == "totem" and rawget(button, "buttonType") == "MULTICASTACTIONBUTTON"
end

-- (ActionBars.lua: a totem button's line or ring in its element's colour)
function ns.TotemTint(button)
	if not active or not IsTotemButton(button) then return nil end
	return TINT[ElementOf(button)]
end

local function Mine()
	local style = ns.BarStyleOf and _G.MultiCastActionButton1 and ns.BarStyleOf(_G.MultiCastActionButton1) or "classic"
	return style ~= "classic", style
end

-- The curve for the last seconds: nothing with no time left (no totem), faint below SOON, nothing above.
local function Curve()
	if curve ~= nil then return curve or nil end -- (false: tried, and this client can't make one)
	curve = false
	if not (C_CurveUtil and C_CurveUtil.CreateCurve) then return nil end
	local ok, made = pcall(C_CurveUtil.CreateCurve)
	if not ok or not made then return nil end
	if Enum.LuaCurveType and Enum.LuaCurveType.Step then pcall(made.SetType, made, Enum.LuaCurveType.Step) end
	pcall(made.AddPoint, made, 0, 0)
	pcall(made.AddPoint, made, 0.05, FAINT)
	pcall(made.AddPoint, made, SOON, 0)
	curve = made
	return curve
end

-- A totem button's parts ---------------------------------------------------------------------------------------------

local function Parts(button)
	local p = parts[button]
	if p then return p end
	local icon = Region(button, "icon") or Region(button, "Icon")
	if not icon then return nil end
	p = { icon = icon }
	-- (the veil: dark over the icon, its shape the icon's; round on Round)
	p.veil = button:CreateTexture(nil, "ARTWORK", nil, 7)
	p.veil:SetTexture(FLAT)
	p.veil:SetVertexColor(INK[1], INK[2], INK[3], VEIL)
	p.veil:SetAllPoints(icon)
	p.mask = button:CreateMaskTexture()
	p.mask:SetTexture(DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	p.mask:SetAllPoints(icon)
	-- (the line: a status bar the game times, emptying as the totem's time runs out)
	p.line = CreateFrame("StatusBar", nil, button)
	p.line:SetStatusBarTexture(FLAT)
	p.line:SetMinMaxValues(0, 1)
	p.line:EnableMouse(false)
	p.line.track = p.line:CreateTexture(nil, "BACKGROUND")
	p.line.track:SetAllPoints()
	p.line.track:SetColorTexture(INK[1], INK[2], INK[3], 0.75)
	local level = Clean(Safe(button.GetFrameLevel, button)) or 1
	p.line:SetFrameLevel(level + 1) -- (under the cooldown's own line, BarCooldowns.lua, on the rare totem with one)
	-- (Round's: the ring's arc still to go, in the element's colour, a cooldown frame the game runs)
	p.arc = CreateFrame("Cooldown", nil, button)
	p.arc:EnableMouse(false)
	p.arc:SetFrameLevel(level + 1)
	pcall(p.arc.SetSwipeTexture, p.arc, RING)
	pcall(p.arc.SetUseCircularEdge, p.arc, true)
	pcall(p.arc.SetDrawSwipe, p.arc, true)
	pcall(p.arc.SetDrawEdge, p.arc, false)
	pcall(p.arc.SetDrawBling, p.arc, false)
	pcall(p.arc.SetHideCountdownNumbers, p.arc, true)
	-- (the last seconds' glow, over the button)
	p.glow = CreateFrame("Frame", nil, button)
	p.glow:EnableMouse(false)
	p.glow:SetFrameLevel(level + 5)
	p.glow.texture = p.glow:CreateTexture(nil, "OVERLAY")
	p.glow.texture:SetAllPoints()
	pcall(p.glow.texture.SetBlendMode, p.glow.texture, "ADD")
	p.glow.texture:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
	p.glow.texture:SetAlpha(0)
	p.fill = p.line:GetStatusBarTexture()
	parts[button] = p
	return p
end

-- Placed for the look: the line inside the icon's foot, the veil round on Round, the glow the look's shape.
local function Place(button)
	local p = Parts(button)
	if not p then return end
	local mine, style = Mine()
	local px = ns.Pixel(button)
	local width = Clean(Safe(button.GetWidth, button)) or 30
	local iconWidth = mine and width * (1 - 2 * INSET) or width
	local element = ElementOf(button)
	local tint = TINT[element] or GOLD
	p.round = style == "round"
	p.line:SetStatusBarColor(tint[1], tint[2], tint[3], 0.95)
	p.line:ClearAllPoints()
	if mine then
		-- (Glass: on the dark mat under the icon, never across the picture)
		p.line:SetPoint("TOP", p.icon, "BOTTOM", 0, 0)
		p.line:SetSize(iconWidth, LINE_PX * px)
	else
		-- (Classic: along the icon's foot, inside the game's frame)
		local inset = width * INSET
		p.line:SetPoint("BOTTOM", p.icon, "BOTTOM", 0, inset)
		p.line:SetSize(iconWidth - 2 * inset, LINE_PX * px)
	end
	local rim = ns.BAR_RIM * px
	p.arc:ClearAllPoints()
	p.arc:SetPoint("TOPLEFT", p.icon, "TOPLEFT", -rim, rim)
	p.arc:SetPoint("BOTTOMRIGHT", p.icon, "BOTTOMRIGHT", rim, -rim)
	pcall(p.arc.SetSwipeColor, p.arc, tint[1], tint[2], tint[3], 1)
	pcall(p.veil.RemoveMaskTexture, p.veil, p.mask)
	if style == "round" then pcall(p.veil.AddMaskTexture, p.veil, p.mask) end
	p.glow:ClearAllPoints()
	if style == "round" then
		p.glow.texture:SetTexture(MEDIA .. "GlowRound")
		local ring = (iconWidth / 2 + ns.BAR_RIM * px) / RING_AT
		p.glow:SetPoint("CENTER", p.icon, "CENTER")
		p.glow:SetSize(ring, ring)
	else
		p.glow.texture:SetTexture(MEDIA .. "Glow")
		p.glow:SetPoint("CENTER", button, "CENTER")
		p.glow:SetSize(width * GLOW_SCALE, width * GLOW_SCALE)
	end
	-- (the game's coloured frame round the button: Classic's; Glass and Round colour their own line)
	local frame = rawget(button, "overlayTex")
	if type(frame) == "table" and frame.SetAlpha then pcall(frame.SetAlpha, frame, mine and 0 or 1) end
	-- (the line or ring in the element's colour: the game gives each button its element only as the bar updates)
	if ns.BarsEdge then ns.BarsEdge(button) end
end

-- Whether a totem stands for the element: handed to the game as it comes (secret in a fight), never looked at.
-- (on textures: the game takes a secret there)
local function Show(region, have, whenTrue, whenFalse)
	if region.SetAlphaFromBoolean and pcall(region.SetAlphaFromBoolean, region, have, whenTrue, whenFalse) then return end
	local clean = Clean(have)
	if clean == nil then return region:SetAlpha(0) end -- (can't be told: neither line nor veil)
	region:SetAlpha(clean and whenTrue or whenFalse)
end

-- The line timed, the veil and the line shown by whether a totem stands.
local function Update(button)
	local p = parts[button]
	if not p then return end
	local element = ElementOf(button)
	local slot = Actions.Slot(button)
	-- (nothing chosen for the element: no veil, no line; the empty socket under it says so)
	if not element or not slot or not Clean(Safe(HasAction, slot)) then
		p.veil:SetAlpha(0)
		p.line.track:SetAlpha(0)
		if p.fill then p.fill:SetAlpha(0) end
		p.glow.texture:SetAlpha(0)
		pcall(p.arc.Clear, p.arc)
		p.duration = nil
		return
	end
	local have = Safe(GetTotemInfo, element)
	Show(p.veil, have, 0, 1)
	p.duration = _G.GetTotemDuration and Safe(_G.GetTotemDuration, element) or nil
	if p.round then
		-- (the arc: shown by the game only while time is left, so nothing to hide by hand)
		p.line.track:SetAlpha(0)
		if p.fill then p.fill:SetAlpha(0) end
		if p.duration then pcall(p.arc.SetCooldownFromDurationObject, p.arc, p.duration, true) end
		return
	end
	pcall(p.arc.Clear, p.arc)
	Show(p.line.track, have, 1, 0)
	if p.fill then Show(p.fill, have, 1, 0) end
	if p.duration then
		local interpolation = Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate
		local direction = Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
		pcall(p.line.SetTimerDuration, p.line, p.duration, interpolation, direction)
	end
end

-- The last seconds: the curve sampled by the game on the totem's time left, a faint glow under SOON.
local function Soon(button)
	local p = parts[button]
	if not p or not p.duration then return end
	local shape = Curve()
	if not shape then return end
	local alpha = Safe(p.duration.EvaluateRemainingDuration, p.duration, shape)
	-- (handed on as it comes, secret or not)
	if alpha ~= nil then pcall(p.glow.texture.SetAlpha, p.glow.texture, alpha) end
end

local function EachTotem(fn)
	for index = 1, 12 do
		local button = _G["MultiCastActionButton" .. index]
		if type(button) == "table" and button.CreateTexture then pcall(fn, button) end
	end
end

local function UpdateAll() EachTotem(Update) end

function ns.TotemParts(button) return parts[button] end -- (tests)

-- The empty sockets under the buttons ----------------------------------------------------------------------------------

-- The game's element button under each totem button: its grey totem and coloured frame away on Glass and Round, a
-- faint socket of Serene's there instead (seen where nothing is chosen, the totem button over it see-through).
local function Socket(slotButton)
	local s = sockets[slotButton]
	if not s then
		s = {}
		s.bg = slotButton:CreateTexture(nil, "BACKGROUND", nil, -8)
		s.bg:SetColorTexture(INK[1], INK[2], INK[3], 0.8)
		s.edge = CreateFrame("Frame", nil, slotButton)
		s.edge:EnableMouse(false)
		s.lines = ns.Hairline(s.edge, ns.LINE, "OVERLAY")
		s.dark = slotButton:CreateTexture(nil, "BACKGROUND", nil, -7)
		s.dark:SetTexture(DISC, "CLAMP", "CLAMP")
		s.dark:SetVertexColor(INK[1], INK[2], INK[3], 0.8)
		s.rim = slotButton:CreateTexture(nil, "BACKGROUND", nil, -6)
		s.rim:SetTexture(DISC, "CLAMP", "CLAMP")
		for _, texture in ipairs({ s.dark, s.rim }) do
			if texture.SetSnapToPixelGrid then
				pcall(texture.SetSnapToPixelGrid, texture, false)
				pcall(texture.SetTexelSnappingBias, texture, 0)
			end
		end
		sockets[slotButton] = s
	end
	local mine, style = Mine()
	for _, key in ipairs({ "background", "overlayTex" }) do
		local art = rawget(slotButton, key)
		if type(art) == "table" and art.SetAlpha then pcall(art.SetAlpha, art, mine and 0 or 1) end
	end
	local tint = TINT[Clean(Safe(slotButton.GetID, slotButton))] or GOLD
	local px = ns.Pixel(slotButton)
	local width = Clean(Safe(slotButton.GetWidth, slotButton)) or 30
	local inset = width * INSET
	local glass, round = mine and style == "glass", style == "round"
	s.bg:ClearAllPoints()
	s.bg:SetPoint("TOPLEFT", slotButton, "TOPLEFT", inset - 2 * px, -inset + 2 * px)
	s.bg:SetPoint("BOTTOMRIGHT", slotButton, "BOTTOMRIGHT", -inset + 2 * px, inset - 2 * px)
	s.edge:ClearAllPoints()
	s.edge:SetPoint("TOPLEFT", s.bg, "TOPLEFT", -px, px)
	s.edge:SetPoint("BOTTOMRIGHT", s.bg, "BOTTOMRIGHT", px, -px)
	s.lines:Fit()
	for _, side in ipairs({ "top", "bottom", "left", "right" }) do
		pcall(s.lines[side].SetColorTexture, s.lines[side], tint[1], tint[2], tint[3], 0.8)
	end
	local rim = ns.BAR_RIM * px
	s.rim:ClearAllPoints()
	s.rim:SetPoint("TOPLEFT", slotButton, "TOPLEFT", inset - rim, -inset + rim)
	s.rim:SetPoint("BOTTOMRIGHT", slotButton, "BOTTOMRIGHT", -inset + rim, inset - rim)
	s.rim:SetVertexColor(tint[1], tint[2], tint[3], 0.6)
	s.dark:ClearAllPoints()
	s.dark:SetPoint("TOPLEFT", s.rim, "TOPLEFT", -px, px)
	s.dark:SetPoint("BOTTOMRIGHT", s.rim, "BOTTOMRIGHT", px, -px)
	s.bg:SetAlpha(glass and SOCKET or 0)
	s.edge:SetAlpha(glass and SOCKET or 0)
	s.rim:SetAlpha(round and SOCKET or 0)
	s.dark:SetAlpha(round and SOCKET or 0)
end

local function Sockets()
	for index = 1, 4 do
		local slotButton = _G["MultiCastSlotButton" .. index]
		if type(slotButton) == "table" and slotButton.CreateTexture then pcall(Socket, slotButton) end
	end
end

-- The pickers ----------------------------------------------------------------------------------------------------------

-- A chevron of Serene's in place of the game's yellow arrow on a button that opens or closes a picker.
local function Chevron(button, up)
	if type(button) ~= "table" or not button.CreateTexture or rawget(button, "sereneChevron") then return end
	local normal = button.GetNormalTexture and Safe(button.GetNormalTexture, button)
	if normal then pcall(normal.SetAlpha, normal, 0) end
	local light = button.GetHighlightTexture and Safe(button.GetHighlightTexture, button)
	if light then pcall(light.SetAlpha, light, 0) end
	local chevron = button:CreateTexture(nil, "ARTWORK")
	chevron:SetTexture(MEDIA .. "IconDown")
	if up then chevron:SetTexCoord(0, 1, 1, 0) end
	chevron:SetSize(12, 12)
	chevron:SetPoint("CENTER")
	chevron:SetVertexColor(ns.LINE[1], ns.LINE[2], ns.LINE[3], 0.9)
	button.sereneChevron = chevron
	button:HookScript("OnEnter", function() chevron:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1) end)
	button:HookScript("OnLeave", function() chevron:SetVertexColor(ns.LINE[1], ns.LINE[2], ns.LINE[3], 0.9) end)
end

-- What the element's totem button holds now: the picker's current choice.
local function Chosen(fly)
	local parent = rawget(fly, "parent")
	local action = type(parent) == "table" and rawget(parent, "actionButton")
	local slot = type(action) == "table" and Actions.Slot(action)
	return slot and Actions.SpellOn(slot)
end

-- The picker's totems GAP apart, the first GAP over the button it opened from, the picker as tall as they need (its
-- close chevron at its top).
local function Space(fly)
	local shown, height = {}, 0
	for _, button in ipairs(type(rawget(fly, "buttons")) == "table" and fly.buttons or {}) do
		if Clean(Safe(button.IsShown, button)) then shown[#shown + 1] = button end
	end
	for index, button in ipairs(shown) do
		pcall(button.ClearAllPoints, button)
		if index == 1 then
			pcall(button.SetPoint, button, "BOTTOM", fly, "BOTTOM", 0, GAP)
		else
			pcall(button.SetPoint, button, "BOTTOM", shown[index - 1], "TOP", 0, GAP)
		end
		height = height + GAP + (Clean(Safe(button.GetHeight, button)) or 24)
	end
	if #shown == 0 then return end
	local close = rawget(_G, "MultiCastFlyoutFrameCloseButton")
	local top = type(close) == "table" and Clean(Safe(close.GetHeight, close)) or 18
	pcall(fly.SetHeight, fly, height + 2 + top)
end

-- The picker's totems in the bar's look, each on its own with room round it (the game's pane and its narrow spacing
-- away): cut square on a dark mat in a hairline (Classic and Glass), or round in a thin ring (Round); the current
-- one's line or ring in gold.
local function DressPicker()
	local fly = rawget(_G, "MultiCastFlyoutFrame")
	if type(fly) ~= "table" then return end
	for _, key in ipairs({ "top", "middle" }) do
		local art = rawget(fly, key)
		if type(art) == "table" and art.SetAlpha then pcall(art.SetAlpha, art, 0) end
	end
	Chevron(rawget(_G, "MultiCastFlyoutFrameCloseButton"), false)
	local chosen = Chosen(fly)
	local _, style = Mine()
	local round = style == "round"
	local buttons = rawget(fly, "buttons")
	for _, button in ipairs(type(buttons) == "table" and buttons or {}) do
		local icon = rawget(button, "icon")
		local light = button.GetHighlightTexture and Safe(button.GetHighlightTexture, button)
		local d = dressedFly[button]
		if not d and type(icon) == "table" then
			d = {}
			d.mat = button:CreateTexture(nil, "BACKGROUND", nil, -8)
			d.mat:SetColorTexture(INK[1], INK[2], INK[3], 0.88)
			d.edge = CreateFrame("Frame", nil, button)
			d.edge:EnableMouse(false)
			d.lines = ns.Hairline(d.edge, ns.LINE, "OVERLAY")
			if light then
				pcall(light.SetColorTexture, light, 1, 1, 1, 0.12)
				pcall(light.SetBlendMode, light, "ADD")
			end
			-- (Round's: a disc mask on the icon and its wash, a ring behind and a dark edge behind that, as on the bar;
			-- no "TRILINEAR" filter on these discs: it crashes this client)
			d.mask = button:CreateMaskTexture()
			d.mask:SetTexture(DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			d.mask:SetAllPoints(icon)
			d.dark = button:CreateTexture(nil, "BACKGROUND", nil, -7)
			d.dark:SetTexture(DISC, "CLAMP", "CLAMP")
			d.dark:SetVertexColor(INK[1], INK[2], INK[3], 0.85)
			d.rim = button:CreateTexture(nil, "BACKGROUND", nil, -6)
			d.rim:SetTexture(DISC, "CLAMP", "CLAMP")
			for _, texture in ipairs({ d.dark, d.rim }) do
				if texture.SetSnapToPixelGrid then
					pcall(texture.SetSnapToPixelGrid, texture, false)
					pcall(texture.SetTexelSnappingBias, texture, 0)
				end
			end
			dressedFly[button] = d
		end
		if d then
			local px = ns.Pixel(button)
			local mat = MAT * px
			d.mat:ClearAllPoints()
			d.mat:SetPoint("TOPLEFT", icon, "TOPLEFT", -mat, mat)
			d.mat:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", mat, -mat)
			d.edge:ClearAllPoints()
			d.edge:SetPoint("TOPLEFT", d.mat, "TOPLEFT", -px, px)
			d.edge:SetPoint("BOTTOMRIGHT", d.mat, "BOTTOMRIGHT", px, -px)
			d.lines:Fit()
			local rim = ns.BAR_RIM * px
			d.rim:ClearAllPoints()
			d.rim:SetPoint("TOPLEFT", icon, "TOPLEFT", -rim, rim)
			d.rim:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", rim, -rim)
			d.dark:ClearAllPoints()
			d.dark:SetPoint("TOPLEFT", d.rim, "TOPLEFT", -px, px)
			d.dark:SetPoint("BOTTOMRIGHT", d.rim, "BOTTOMRIGHT", px, -px)
			for _, region in ipairs({ icon, light }) do
				if region and region.RemoveMaskTexture then
					pcall(region.RemoveMaskTexture, region, d.mask)
					if round then pcall(region.AddMaskTexture, region, d.mask) end
				end
			end
			local spell = Clean(rawget(button, "spellId"))
			-- (a totem's icon cut to its picture; the "none" choice keeps the game's grey totem)
			if spell and spell ~= 0 then pcall(icon.SetTexCoord, icon, 0.07, 0.93, 0.07, 0.93) end
			local current = spell and spell ~= 0 and spell == chosen
			local c = current and GOLD or INK
			for _, side in ipairs({ "top", "bottom", "left", "right" }) do
				pcall(d.lines[side].SetColorTexture, d.lines[side], c[1], c[2], c[3], current and 1 or 0.85)
			end
			local ring = current and GOLD or ns.LINE
			d.rim:SetVertexColor(ring[1], ring[2], ring[3], current and 1 or 0.5)
			d.rim:SetAlpha(round and 1 or 0)
			d.dark:SetAlpha(round and 1 or 0)
			d.mat:SetAlpha(round and 0 or 1)
			for _, side in ipairs({ "top", "bottom", "left", "right" }) do
				pcall(d.lines[side].SetAlpha, d.lines[side], round and 0 or 1)
			end
		end
	end
	Space(fly)
end

-- Resting the mouse on a totem button (or on Call) opens its picker; a picker opened that way closes once the mouse
-- has been away from it and its button for a moment. Out of a fight only, and never over the game's own picker.
local function Under()
	for index = 1, 4 do
		local slotButton = _G["MultiCastSlotButton" .. index]
		local action = type(slotButton) == "table" and rawget(slotButton, "actionButton")
		if Clean(Safe(slotButton and slotButton.IsVisible, slotButton))
			and (ns.Over(slotButton) or (type(action) == "table" and ns.Over(action))) then
			return slotButton, "slot"
		end
	end
	local call = rawget(_G, "MultiCastSummonSpellButton")
	if type(call) == "table" and ns.Over(call) then return call, "page" end
end

local function Rest(elapsed)
	local fly = rawget(_G, "MultiCastFlyoutFrame")
	local toggle = rawget(_G, "MultiCastFlyoutFrame_ToggleFlyout")
	if type(fly) ~= "table" or type(toggle) ~= "function" then return end
	local shown = Clean(Safe(fly.IsShown, fly))
	if opened then
		if not shown then
			opened = nil
		elseif ns.Over(fly) or ns.Over(opened.parent) or (rawget(opened.parent, "actionButton")
			and ns.Over(rawget(opened.parent, "actionButton"))) then
			opened.away = 0
		else
			opened.away = opened.away + elapsed
			if opened.away >= LEAVE then
				local hide = rawget(_G, "MultiCastFlyoutFrame_Hide")
				if type(hide) == "function" then pcall(hide, fly, true) else pcall(fly.Hide, fly) end
				opened = nil
			end
		end
	end
	local button, kind = nil, nil
	if not InCombatLockdown() and not (shown and ns.Over(fly)) then button, kind = Under() end
	if button ~= resting.button then
		resting.button, resting.since, resting.done = button, 0, nil
		return
	end
	if not button then return end
	resting.since = resting.since + elapsed
	if resting.since < LINGER or resting.done == button then return end
	resting.done = button
	if shown and rawget(fly, "parent") == button then return end
	if pcall(toggle, fly, kind, button) and Clean(Safe(fly.IsShown, fly)) then
		opened = { parent = button, away = 0 }
	end
end

-- The game's row of standing totems ------------------------------------------------------------------------------------

local function PutAwayRow()
	local row = rawget(_G, "TotemFrame")
	if type(row) == "table" and row.SetAlpha and row.SetScale then ns.Silence(row) end
end

-- Setting up -----------------------------------------------------------------------------------------------------------

-- (ActionBars.lua: a totem button given its look, or a look changed)
function ns.TotemLook(button)
	if not active or not IsTotemButton(button) or InCombatLockdown() then return end
	Place(button)
	Update(button)
	Sockets()
end

local function DressAll()
	if InCombatLockdown() then return end
	EachTotem(function(button)
		Place(button)
		Update(button)
	end)
	Sockets()
	Chevron(rawget(_G, "MultiCastFlyoutFrameOpenButton"), true)
	local call = rawget(_G, "MultiCastSummonSpellButton")
	if type(call) == "table" then Chevron(rawget(call, "flyoutButton"), true) end
	pcall(DressPicker)
end

local function Init()
	if not (ns.On("actionBars") and ns.On("barTotems")) then return end
	local _, class = Safe(UnitClass, "player")
	if class ~= "SHAMAN" or type(Bar()) ~= "table" then return end
	active = true
	PutAwayRow()
	-- (a picker filled again each time it opens: its new buttons dressed, the current choice marked)
	if type(rawget(_G, "MultiCastFlyoutFrame_ToggleFlyout")) == "function" then
		hooksecurefunc("MultiCastFlyoutFrame_ToggleFlyout", function() pcall(DressPicker) end)
	end
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "PLAYER_TOTEM_UPDATE", "PLAYER_ENTERING_WORLD", "UPDATE_MULTI_CAST_ACTIONBAR",
		"ACTIONBAR_SLOT_CHANGED", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED" }) do
		pcall(events.RegisterEvent, events, event)
	end
	events:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then
			-- (a picker opened by resting the mouse goes as the fight starts)
			local fly, hide = rawget(_G, "MultiCastFlyoutFrame"), rawget(_G, "MultiCastFlyoutFrame_Hide")
			if opened and type(fly) == "table" and type(hide) == "function" then pcall(hide, fly, true) end
			opened = nil
			return
		end
		-- (a frame later: the game updates its buttons on the same events)
		C_Timer.After(0, function()
			if event == "PLAYER_TOTEM_UPDATE" then return UpdateAll() end
			if InCombatLockdown() then return UpdateAll() end
			DressAll()
		end)
	end)
	local since = 0
	local watcher = CreateFrame("Frame")
	watcher:SetScript("OnUpdate", function(_, elapsed)
		Rest(elapsed)
		since = since + elapsed
		if since < 0.1 then return end
		since = 0
		local bar = Bar()
		if not Clean(Safe(bar.IsVisible, bar)) then return end
		EachTotem(function(button)
			if Clean(Safe(button.IsVisible, button)) then Soon(button) end
		end)
	end)
	DressAll()
end

local function Refresh()
	if active then DressAll() end
end

function ns.TotemsDebug()
	local _, class = Safe(UnitClass, "player")
	local bar = Bar()
	ns.Print(("totems: %s (%s), bar %s, page %s, elements %s"):format(tostring(active), tostring(class),
		type(bar) == "table" and (Clean(Safe(bar.IsShown, bar)) and "shown" or "hidden") or "not in this game",
		tostring(type(bar) == "table" and Clean(rawget(bar, "currentPage"))),
		tostring(type(bar) == "table" and Clean(rawget(bar, "numActiveSlots")))))
	if type(bar) ~= "table" then return end
	local list = {}
	for index = 1, 12 do
		local button = _G["MultiCastActionButton" .. index]
		local slot = type(button) == "table" and Actions.Slot(button)
		if slot then
			list[#list + 1] = ("%d:%d=%s"):format(index, slot, tostring(Actions.What(slot) or "-"))
		end
	end
	ns.Print("   buttons (index:slot=what): " .. (#list > 0 and table.concat(list, " ") or "none"))
	local standing = {}
	for element = 1, 4 do
		local have = Safe(GetTotemInfo, element)
		local duration = _G.GetTotemDuration and Safe(_G.GetTotemDuration, element)
		standing[#standing + 1] = ("%d %s/%s"):format(element,
			ns.IsSecret(have) and "secret" or tostring(have),
			duration and (Clean(Safe(duration.HasSecretValues, duration)) == false and "duration" or "secret duration")
				or "no duration")
	end
	ns.Print("   standing (element have/time): " .. table.concat(standing, ", "))
	local row = rawget(_G, "TotemFrame")
	ns.Print(("   game's row %s; SetMultiCastSpell %s, GetMultiCastTotemSpells %s"):format(
		type(row) == "table" and "found" or "not found", tostring(type(_G.SetMultiCastSpell) == "function"),
		tostring(type(_G.GetMultiCastTotemSpells) == "function")))
end

table.insert(ns.modules, { init = Init, refresh = Refresh })

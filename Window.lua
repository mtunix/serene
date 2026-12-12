local _, ns = ...

-- What Serene's own windows share (the bags and bank, "make room", the small menu, the merchant's, the mailbox's).
-- Nothing shown by itself.
--   ns.Window.Make(name, width, height) one of Serene's windows: glass, hidden until shown
--   Glass(frame, alpha)                 dark glass over the frame, a soft gold rule along its top
--   FootLine(win, pad, foot)            a faint line across the window, setting its foot (foot: its height) apart
--   Text(parent, font, color)           a line of text
--   Word(parent, text, onClick, tip)    a word to click: muted (gold when on), white under the mouse, a tooltip
--   HideTooltip()                       the game's tooltip put away
--   Scroll(win, width, step)            a list in the window that the mouse wheel moves (step: a row), and its
--                                       thumb (win.thumb); Thumb(win, scroll, child) places it again
--   Wheel(scroll, child, step, after)   the mouse wheel on a frame that scrolls
--   Soon(Draw, Win)                     a draw on the next frame, however many events ask for one in this one
--   Aside(frame, away, home)            one of the game's windows out of sight, still open; or back in its place
--                                       (home: with no place of its own, where the game's left panel opens)
--   Stand(spec)                         a window of the game's that Serene's stands in for through a visit (the
--                                       merchant's, the mailbox's): kept open, out of sight, out of the game's
--                                       panel layout while Serene's is used

local Window = {}
ns.Window = Window

local Safe, Clean = ns.Safe, ns.Clean
local INK, MUTED_RGB = ns.INK, ns.MUTED_RGB
local GOLD = ns.GOLD_RGB
local GLASS = 0.9
local OFF_SCREEN = -10000 -- (the game's window this far left: open, out of sight)

local G = ns.G

-- Serene's windows ---------------------------------------------------------------------------------------------------

-- One of Serene's windows: glass, above the world, kept on the screen, hidden until shown.
function Window.Make(name, width, height)
	local win = CreateFrame("Frame", name, UIParent)
	win:SetFrameStrata("MEDIUM")
	win:SetToplevel(true)
	win:SetClampedToScreen(true)
	win:EnableMouse(true)
	win:SetSize(width, height)
	win:Hide()
	Window.Glass(win)
	return win
end

function Window.Glass(frame, alpha)
	local ground = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
	ground:SetAllPoints()
	ground:SetColorTexture(INK[1], INK[2], INK[3], alpha or GLASS)
	local rule = frame:CreateTexture(nil, "BORDER")
	rule:SetHeight(1)
	rule:SetPoint("TOPLEFT")
	rule:SetPoint("TOPRIGHT")
	rule:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.45)
	return ground, rule
end

function Window.FootLine(win, pad, foot)
	local line = win:CreateTexture(nil, "BORDER")
	line:SetHeight(1)
	line:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", pad, foot - 2)
	line:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -pad, foot - 2)
	line:SetColorTexture(1, 1, 1, 0.06)
	return line
end

function Window.Text(parent, font, color)
	local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	text:SetJustifyH("LEFT")
	if color then text:SetTextColor(color[1], color[2], color[3]) end
	return text
end

-- A word in a header or foot: muted (gold when on), white under the mouse, a tooltip with what a click does.
function Window.Word(parent, text, onClick, tip)
	local word = CreateFrame("Button", nil, parent)
	word:SetHeight(18)
	word:RegisterForClicks("AnyUp")
	word.text = Window.Text(word, "GameFontHighlightSmall", MUTED_RGB)
	word.text:SetPoint("CENTER")
	function word:SetWords(words)
		self.text:SetText(words)
		self:SetWidth(math.ceil(Clean(Safe(self.text.GetStringWidth, self.text)) or 30) + 6)
	end
	function word:Paint()
		local color = self.on and GOLD or MUTED_RGB
		self.text:SetTextColor(color[1], color[2], color[3])
	end
	word:SetWords(text)
	word:SetScript("OnClick", function(self, button) onClick(self, button) end)
	word:SetScript("OnEnter", function(self)
		self.text:SetTextColor(1, 1, 1)
		if tip and ns.ShowTip then ns.ShowTip(self, tip, "ANCHOR_TOP") end
	end)
	word:SetScript("OnLeave", function(self)
		self:Paint()
		if ns.HideTip then ns.HideTip() end
	end)
	return word
end

function Window.HideTooltip()
	local hide = G("GameTooltip_Hide")
	if hide then Safe(hide) else GameTooltip:Hide() end
end

-- (the list longer than its room: a thin gold line tells where)
function Window.Thumb(win, scroll, child)
	local below = math.max(0, (child:GetHeight() or 0) - (scroll:GetHeight() or 0))
	local seen = scroll:GetHeight() or 0
	if below <= 0 or seen <= 0 then return win.thumb:Hide() end
	local length = math.max(24, seen * seen / (below + seen))
	local at = (seen - length) * (scroll:GetVerticalScroll() / below)
	win.thumb:ClearAllPoints()
	win.thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 3, -at)
	win.thumb:SetHeight(length)
	win.thumb:Show()
end

-- (three steps a turn of the wheel; after: once it has moved)
function Window.Wheel(scroll, child, step, after)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local below = math.max(0, (child:GetHeight() or 0) - (self:GetHeight() or 0))
		self:SetVerticalScroll(math.max(0, math.min(below, self:GetVerticalScroll() - delta * step * 3)))
		if after then after() end
	end)
end

-- The list's frame and what it holds (width wide, as tall as its rows), placed by the window.
function Window.Scroll(win, width, step)
	local scroll = CreateFrame("ScrollFrame", nil, win)
	local child = CreateFrame("Frame", nil, scroll)
	child:SetSize(width, 1)
	scroll:SetScrollChild(child)
	win.thumb = win:CreateTexture(nil, "OVERLAY")
	win.thumb:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.5)
	win.thumb:SetWidth(2)
	win.thumb:Hide()
	Window.Wheel(scroll, child, step, function() Window.Thumb(win, scroll, child) end)
	return scroll, child
end

-- (the window's events folded into one draw: Draw on the next frame, only while Win(), the window, shows)
function Window.Soon(Draw, Win)
	local ticker = CreateFrame("Frame")
	ticker:Hide()
	ticker:SetScript("OnUpdate", function(self)
		self:Hide()
		Draw()
	end)
	return function()
		local win = Win()
		if win and win:IsShown() then ticker:Show() end
	end
end

-- The game's windows ---------------------------------------------------------------------------------------------------

local asides = setmetatable({}, { __mode = "k" }) -- frame -> { points (where it stood before), clamped }

-- No opacity, off the screen (clamping would pull it back, so it is let go and given back), or back where it stood.
function Window.Aside(frame, away, home)
	if not frame then return end
	local state = asides[frame]
	if away then
		state = state or {}
		asides[frame] = state
		local _, _, _, x = frame:GetPoint(1)
		-- (already aside: the points kept are still the game's, not overwritten with these; told by being far off to
		-- the left, since the client reads the place back not quite at OFF_SCREEN)
		if not (type(x) == "number" and x < OFF_SCREEN / 2) then
			state.points = {}
			for index = 1, frame:GetNumPoints() do state.points[index] = { frame:GetPoint(index) } end
		end
		if frame.IsClampedToScreen and frame:IsClampedToScreen() then
			state.clamped = true
			frame:SetClampedToScreen(false)
		end
		frame:SetAlpha(0)
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", OFF_SCREEN, 0)
	elseif state and state.points then
		frame:SetAlpha(1)
		frame:ClearAllPoints()
		for _, point in ipairs(state.points) do frame:SetPoint(point[1], point[2], point[3], point[4], point[5]) end
		-- (it had no place of its own: where the game's left panel opens)
		if home and not state.points[1] then frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116) end
		asides[frame] = nil
		if state.clamped then frame:SetClampedToScreen(true) end
	end
end

-- spec: name (the game's window, a global), setting (Serene's window on), home (as Aside's), opens (its showing
-- starts a visit, should the event not have come yet); and the module's own: Open() (at it now), Visit(on),
-- Window() (Serene's, or nil before it is made), Make(), Place(), Draw().
function Window.Stand(spec)
	local stand = { leaving = false } -- (leaving: Serene's window hidden by the visit's end, not by you: nothing to close)
	local function Frame() return G(spec.name) end
	local function Wanted() return ns.On(spec.setting) end

	function stand.Aside(away) Window.Aside(Frame(), away, spec.home) end

	function stand.IsAside()
		local frame = Frame()
		return frame ~= nil and asides[frame] ~= nil
	end

	-- The game's window out of the game's panel layout while Serene's is used, or back in it. As one of the game's
	-- panels it takes the left place, and the windows opened beside it (professions, the spellbook) make room for a
	-- window nobody sees; without a place it just shows and hides. Changed only while it is closed (a window the
	-- layout has placed keeps its place until it closes).
	function stand.Unlist()
		local frame, set, windows = Frame(), G("SetUIPanelAttribute"), G("UIPanelWindows")
		local listed = type(windows) == "table" and windows[spec.name]
		if not (frame and set and listed) or frame:IsShown() then return end
		local area = listed.area
		if Wanted() then area = nil end
		Safe(set, frame, "area", area)
	end

	function stand.Close()
		local win = spec.Window()
		if not (win and win:IsShown()) then return end
		stand.leaving = true
		win:Hide()
		stand.leaving = false
	end

	-- (at login: out of sight before its first frame is drawn, and each time the game places its windows again)
	function stand.Follow()
		local frame = Frame()
		if not frame then return end
		stand.Unlist()
		frame:HookScript("OnShow", function()
			if spec.opens and not spec.Open() then return spec.Visit(true) end
			stand.Aside(Wanted())
		end)
		if G("UpdateUIPanelPositions") then
			hooksecurefunc("UpdateUIPanelPositions", function()
				if spec.Open() and Wanted() then stand.Aside(true) end
			end)
		end
		-- (the game's window put away by itself: the visit ends with it; looked at a frame later, so a hide and show
		-- again at once is no end)
		frame:HookScript("OnHide", function()
			C_Timer.After(0, function()
				if spec.Open() and not frame:IsShown() then spec.Visit(false) end
				stand.Unlist() -- (the setting switched during the visit)
			end)
		end)
	end

	-- (switched in the settings, even in the middle of a visit: the window chosen now is the one shown)
	function stand.Refresh()
		stand.Unlist()
		if not Wanted() then
			stand.Aside(false)
			stand.Close()
		elseif spec.Open() then
			stand.Aside(true)
			if not spec.Window() then spec.Make() end
			if not spec.Window():IsShown() then spec.Window():Show() end
		end
		local win = spec.Window()
		if win and win:IsShown() then
			spec.Place()
			spec.Draw()
		end
	end

	return stand
end

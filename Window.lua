local _, ns = ...
local Safe = ns.Safe

-- What Serene's own windows share (the bags and bank, the merchant's, the mailbox's). Nothing shown by itself.
--   ns.Window.Aside(frame, away, home)  one of the game's windows out of sight, still open; or back in its place
--                                       (home: with no place of its own, where the game's left panel opens)
--   Stand(spec)                         a window of the game's that Serene's stands in for through a visit (the
--                                       merchant's, the mailbox's): kept open, out of sight, out of the game's
--                                       panel layout while Serene's is used

local Window = {}
ns.Window = Window

local OFF_SCREEN = -10000 -- (the game's window this far left: open, out of sight)

local function G(name) return rawget(_G, name) end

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

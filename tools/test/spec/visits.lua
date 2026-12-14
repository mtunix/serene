-- Window.lua's stand: a visit to a merchant and to a mailbox, the same for both. Serene's window shows with the visit
-- and goes with it, the game's stays open out of sight and out of the game's panel layout, and the setting switches
-- in the middle of one.

local ns = wow.load()

-- (the game's panel layout: a window listed in UIPanelWindows takes a place beside the others by its "area")
UIPanelWindows = { MerchantFrame = { area = "left", pushable = 0 }, MailFrame = { area = "left", pushable = 0 } }
SetUIPanelAttribute = function(frame, name, value)
	frame:SetAttribute("UIPanelLayout-defined", true)
	frame:SetAttribute("UIPanelLayout-" .. name, value)
end

local KINDS = {
	{ name = "merchant", setting = "merchant", game = "MerchantFrame", serene = "SereneMerchant", quit = "CloseMerchant",
		starts = "MERCHANT_SHOW", ends = "MERCHANT_CLOSED", interaction = Enum.PlayerInteractionType.Merchant,
		Arrive = function() wow.merchant.open = true end },
	{ name = "mailbox", setting = "mail", game = "MailFrame", serene = "SereneMail", quit = "CloseMail",
		starts = "MAIL_SHOW", ends = "MAIL_CLOSED", interaction = Enum.PlayerInteractionType.MailInfo,
		Arrive = function() wow.mail = {} end },
}

-- (the game's call that ends the visit, counted)
local function Quits(kind)
	local count, was = 0, _G[kind.quit]
	_G[kind.quit] = function(...)
		count = count + 1
		return was(...)
	end
	return function() return count end
end

-- As the game does it: its window shows, then the event.
local function Visit(kind)
	kind.Arrive()
	_G[kind.game]:Show()
	wow.fire(kind.starts)
	wow.advance(0.2)
end

local function Aside(frame)
	local _, _, _, x = frame:GetPoint(1)
	return frame:GetAlpha() == 0 and type(x) == "number" and x < -5000
end

local function Shown(kind)
	local win = rawget(_G, kind.serene)
	return win ~= nil and win:IsShown()
end

for _, kind in ipairs(KINDS) do
	test(kind.name .. ": the visit shows Serene's window, the game's open out of sight", function()
		wow.login()
		Visit(kind)
		ok(Shown(kind), "Serene's window")
		ok(_G[kind.game]:IsShown(), "the game's still open")
		ok(Aside(_G[kind.game]), "out of sight")
		clean()
	end)

	test(kind.name .. ": the visit's end hides Serene's window, nothing closed twice", function()
		wow.login()
		local quits = Quits(kind)
		Visit(kind)
		wow.fire(kind.ends)
		no(Shown(kind), "gone with the visit")
		eq(quits(), 0, "the game's not told again")
		clean()
	end)

	test(kind.name .. ": the interaction manager's hide ends only this kind of visit", function()
		wow.login()
		Visit(kind)
		wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", Enum.PlayerInteractionType.Banker)
		ok(Shown(kind), "a banker's: still here")
		wow.fire("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", kind.interaction)
		no(Shown(kind), "this one's: gone")
		clean()
	end)

	test(kind.name .. ": closing Serene's window ends the visit through the game", function()
		wow.login()
		local quits = Quits(kind)
		Visit(kind)
		_G[kind.serene]:Hide()
		eq(quits(), 1)
		clean()
	end)

	test(kind.name .. ": the game's window put away by itself ends the visit a frame later", function()
		wow.login()
		Visit(kind)
		_G[kind.game]:Hide()
		ok(Shown(kind), "not at once (a hide and show again is no end)")
		wow.advance(0.1)
		no(Shown(kind), "a frame later")
		clean()
	end)

	test(kind.name .. ": switched off in the middle of a visit: the game's window in its own place; on again: Serene's", function()
		wow.login()
		local game = _G[kind.game]
		game:ClearAllPoints()
		game:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
		Visit(kind)
		ns.db[kind.setting] = false
		ns.Refresh()
		no(Shown(kind))
		local point, _, _, x, y = game:GetPoint(1)
		eq({ point, x, y, game:GetAlpha() }, { "TOPLEFT", 16, -116, 1 })
		ns.db[kind.setting] = true
		ns.Refresh()
		ok(Shown(kind), "Serene's again")
		ok(Aside(game))
		clean()
	end)

	test(kind.name .. ": the game's window takes no place in the game's layout, and takes it back once switched off and closed", function()
		wow.login()
		local game = _G[kind.game]
		eq(game:GetAttribute("UIPanelLayout-defined"), true)
		eq(game:GetAttribute("UIPanelLayout-area"), nil, "out of it")
		Visit(kind)
		ns.db[kind.setting] = false
		ns.Refresh()
		eq(game:GetAttribute("UIPanelLayout-area"), nil, "not while the layout doesn't know it")
		game:Hide()
		wow.advance(0.1)
		eq(game:GetAttribute("UIPanelLayout-area"), "left")
		clean()
	end)

	test(kind.name .. ": switched off: the game's window, in sight, and no window of Serene's", function()
		wow.login({ [kind.setting] = false })
		Visit(kind)
		no(Shown(kind))
		eq(_G[kind.game]:GetAlpha(), 1)
		clean()
	end)
end

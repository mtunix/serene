-- Chat.lua: the chat in glass. Its pure parts: words without links or colours, what a message says of you (named,
-- whispered); through the chat's filters: channel names without their zone, friends coming online quietly; each
-- message's backdrop, and the line to write in lined up with the messages.

local ns = wow.load()
local MUTED = ns.MUTED

-- What the game's own handling of a line gets once Serene's filters have run: a filter of the spec's, added last.
local function After(event)
	local got = {}
	ChatFrame_AddMessageEventFilter(event, function(_, _, ...)
		got.args = { ... }
		return false
	end)
	return got
end

test("Strip: links as their words, no colours", function()
	local cases = {
		{ "|cff40ff40|Hplayer:Bob:1|h[Bob]|h|r: |cffffffff|Hitem:1|h[Linen]|h|r", "[Bob]: [Linen]" },
		{ "|Hchannel:GUILD|h[G]|h plain", "[G] plain" },
		{ "nothing to strip", "nothing to strip" },
	}
	for _, case in ipairs(cases) do eq(ns.ChatStrip(case[1]), case[2], case[1]) end
end)

-- What a message says of you --------------------------------------------------------------------------------------------

local function Veil()
	local holder = CreateFrame("Frame")
	return { edge = holder:CreateTexture(), tint = holder:CreateTexture() }
end

test("MarkOf: a whisper, your name said by someone else, or nothing", function()
	wow.login(nil) -- (your name, "Tester", learnt at login)
	local cases = {
		{ "|Hplayer:Bob:2:WHISPER|h[Bob]|h whispers: hi", "whisper" },
		{ "|HBNplayer:Ann:3|h[Ann]|h whispers: hi", "whisper" },
		{ "|Hchannel:GUILD|h[G]|h |Hplayer:Bob:1:GUILD|h[Bob]|h: hey Tester, come", "named" },
		{ "|Hplayer:Bob:1:GUILD|h[Bob]|h: TESTER!", "named" },
		{ "|Hplayer:Tester:4:GUILD|h[Tester]|h: tester here", nil },
		{ "|Hplayer:Bob:1:GUILD|h[Bob]|h: the testers are here", nil },
		{ "|Hplayer:Bob:1:GUILD|h[Bob]|h: nothing about you", nil },
	}
	for _, case in ipairs(cases) do
		local v = Veil()
		eq(ns.ChatMarkOf(v, case[1]), case[2], case[1])
	end
end)

test("MarkOf: read again only when the words change; a secret message marks nothing", function()
	wow.login(nil)
	local v = Veil()
	eq(ns.ChatMarkOf(v, "|Hplayer:Bob:2:WHISPER|h[Bob]|h whispers: hi"), "whisper")
	local edge = wow.state(v.edge).color
	eq(ns.ChatMarkOf(v, "|Hplayer:Bob:2:WHISPER|h[Bob]|h whispers: hi"), "whisper")
	ok(wow.state(v.edge).color == edge, "the same words: nothing painted again")
	eq(ns.ChatMarkOf(v, wow.secret("x")), nil)
	eq(v.text, nil)
	eq(ns.ChatMarkOf(v, nil), nil)
end)

-- Channel names without their zone ----------------------------------------------------------------------------------------

-- A line said in ChatFrame1's channel: the arguments the game gets for it.
local function Channels()
	local got = After("CHAT_MSG_CHANNEL")
	return function(channel, zoneID, base, text)
		got.args = nil
		wow.say("CHAT_MSG_CHANNEL", text or "hello", "Bob", "Common", channel, "", "", zoneID, 2, base, 0, 77)
		return got.args
	end
end

test("ShortChannel: '2. Trade - City' as '2. Trade', when the window knows the channel", function()
	wow.login(nil)
	local Say = Channels()
	ChatFrame1.channelList, ChatFrame1.zoneChannelList = { "General", "Trade" }, { 1, 2 }
	eq(Say("2. Trade - City", 2, "Trade"),
		{ "hello", "Bob", "Common", "2. Trade", "", "", 2, 2, "Trade", 0, 77 }, "found by its zone channel id")
	eq(Say("1. General - Elwynn Forest", 0, "General")[4], "1. General", "found by its base name")
	clean()
end)

test("ShortChannel: left as it is when the window's entry is longer, unknown, or has no zone", function()
	wow.login(nil)
	local Say = Channels()
	ChatFrame1.channelList, ChatFrame1.zoneChannelList = { "Trade - City" }, { 2 }
	eq(Say("2. Trade - City", 2, "Trade")[4], "2. Trade - City", "the window's own name is longer: keep the long one")
	eq(Say("4. MyChannel", 0, "MyChannel")[4], "4. MyChannel", "no zone in the name")
	local secret = wow.secret("2. Trade - City")
	ok(Say(secret, 2, "Trade")[4] == secret, "a secret name")
	ChatFrame1.channelList, ChatFrame1.zoneChannelList = { "General" }, { 1 }
	eq(Say("2. Trade - City", 2, "Trade")[4], "2. Trade - City", "not this window's channel")
	ChatFrame1.channelList, ChatFrame1.zoneChannelList = { "Trade" }, { 2 }
	eq(Say("2. Trade - City", 2, "Trade", "")[4], "2. Trade - City", "no words")
end)

-- Friends coming and going ---------------------------------------------------------------------------------------------------

test("QuietSystem: friends and guild coming online or going offline, quiet and short", function()
	wow.login(nil)
	local got = After("CHAT_MSG_SYSTEM")
	eq(wow.say("CHAT_MSG_SYSTEM", "|Hplayer:Bob|h[Bob]|h has come online.", "", 1),
		MUTED .. "|Hplayer:Bob|hBob|h came online|r")
	eq(got.args, { MUTED .. "|Hplayer:Bob|hBob|h came online|r", "", 1 }, "the line's other arguments passed on")
	eq(wow.say("CHAT_MSG_SYSTEM", "Bob has gone offline."), MUTED .. "Bob went offline|r")
	eq(wow.say("CHAT_MSG_SYSTEM", "You are now Away."), "You are now Away.", "another system line")
	ns.db.quiet = false
	eq(wow.say("CHAT_MSG_SYSTEM", "Bob has gone offline."), "Bob has gone offline.", "quiet off")
	clean()
end)

-- Each message's backdrop ------------------------------------------------------------------------------------------------------

test("a backdrop behind each message seen, none behind an empty or hidden one", function()
	local lines = {}
	for index = 1, 3 do
		local fs = ChatFrame1:CreateFontString()
		fs:SetPoint("BOTTOMLEFT", ChatFrame1, "BOTTOMLEFT", 0, index * 14)
		fs:SetSize(200, 12)
		-- (the stub's layout is crude, and Chat.lua anchors the lines again: each placed inside the window by hand)
		fs.GetBottom = function() return 250 + index * 14 end
		fs.GetTop = function() return 262 + index * 14 end
		lines[index] = fs
	end
	lines[1]:SetText("|Hplayer:Bob:2:WHISPER|h[Bob]|h whispers: hi")
	lines[2]:SetText("")
	lines[3]:SetText("hidden words")
	lines[3]:Hide()
	ChatFrame1.visibleLines = lines
	wow.login(nil)
	wow.advance(0.5)
	local v = ns.ChatVeil(lines[1])
	ok(v, "a veil for the first line")
	ok(v.solid:IsShown(), "its backdrop shown")
	eq(v.mark, "whisper")
	ok(v.edge:IsShown(), "a whisper's edge")
	no(ns.ChatVeil(lines[2]).solid:IsShown(), "no words: no backdrop")
	no(ns.ChatVeil(lines[3]).solid:IsShown(), "hidden: no backdrop")
	-- (the line fading: its backdrop with it)
	lines[1]:SetAlpha(0.5)
	wow.advance(0.1)
	eq(v.solid:GetAlpha(), 0.5)
	clean()
end)

test("the line to write in: its words where the messages' words start, its right end kept, again when moved", function()
	local box = ChatFrame1.editBox
	box:SetPoint("TOPLEFT", ChatFrame1, "BOTTOMLEFT", -5, -2)
	box:SetPoint("TOPRIGHT", ChatFrame1, "BOTTOMRIGHT", 5, -2)
	wow.login(nil)
	wow.advance(0.5)
	-- (no header to measure: its words taken to start 15 in)
	eq(box:GetLeft() + 15, ChatFrame1:GetLeft(), "its words under the messages' words")
	eq(select(4, box:GetPointByName("TOPRIGHT")), 5, "its right end where the game put it")
	eq(select(4, box.sereneGround:GetPoint(1)), 15 - 6, "its glass where the messages' backdrops start")
	-- (the game placing it again)
	box:ClearAllPoints()
	box:SetPoint("TOPLEFT", ChatFrame1, "BOTTOMLEFT", 0, -2)
	wow.advance(0.5)
	eq(box:GetLeft() + 15, ChatFrame1:GetLeft(), "lined up again")
	clean()
end)

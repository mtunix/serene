-- ChatLines.lua: each line's new words (short tags, the hour quiet, one speaker's lines grouped), plain words for
-- copying, web addresses as links, and the public channels held through a fight.

local ns = wow.load()

-- The windows are the stub's ChatFrame1..10, with the game's history buffer (the newest line first): each line added
-- runs the hook ns.LinesPolish put on the window at login.

local function Texts(f)
	local out = {}
	for index = #f.lines, 1, -1 do out[#out + 1] = f.lines[index].message end
	return out
end

-- Short tags ------------------------------------------------------------------------------------------------------

test("ShortTags: the channels' names as short tags, still their own links", function()
	local cases = {
		{ "|Hchannel:channel:1|h[1. General - Elwynn Forest]|h", "|Hchannel:channel:1|h[1]|h" },
		{ "|Hchannel:CHANNEL:2|h[2. Trade - City]|h", "|Hchannel:CHANNEL:2|h[2]|h" },
		{ "|Hchannel:GUILD|h[Guild]|h", "|Hchannel:GUILD|h[G]|h" },
		{ "|Hchannel:OFFICER|h[Officer]|h", "|Hchannel:OFFICER|h[O]|h" },
		{ "|Hchannel:PARTY|h[Party]|h", "|Hchannel:PARTY|h[P]|h" },
		{ "|Hchannel:PARTY|h[Party Leader]|h", "|Hchannel:PARTY|h[PL]|h" },
		{ "|Hchannel:RAID|h[Raid]|h", "|Hchannel:RAID|h[R]|h" },
		{ "|Hchannel:RAID|h[Raid Leader]|h", "|Hchannel:RAID|h[RL]|h" },
		{ "|Hchannel:RAID|h[Raid Warning]|h", "|Hchannel:RAID|h[RW]|h" },
		{ "|Hchannel:INSTANCE_CHAT|h[Instance]|h", "|Hchannel:INSTANCE_CHAT|h[I]|h" },
		{ "|Hchannel:INSTANCE_CHAT|h[Instance Leader]|h", "|Hchannel:INSTANCE_CHAT|h[IL]|h" },
		{ "|Hchannel:WHATEVER|h[Something]|h", "|Hchannel:WHATEVER|h[Something]|h" },
		{ "no channel here [Guild]", "no channel here [Guild]" },
	}
	for _, case in ipairs(cases) do
		eq(ns.ChatShortTags(case[1] .. " |Hplayer:Bob:1|h[Bob]|h: hi"), case[2] .. " |Hplayer:Bob:1|h[Bob]|h: hi", case[1])
	end
end)

-- Each line's new words ----------------------------------------------------------------------------------------------

local GUILD_BOB = "|Hchannel:GUILD|h[Guild]|h |Hplayer:Bob:11:GUILD|h[Bob]|h: "

test("a line added gets short tags in the window's history", function()
	wow.login(nil)
	local f = ChatFrame1
	f:AddMessage(GUILD_BOB .. "hello")
	eq(Texts(f), { "|Hchannel:GUILD|h[G]|h |Hplayer:Bob:11:GUILD|h[Bob]|h: hello" })
	ns.db.tags = false
	f:AddMessage(GUILD_BOB .. "again")
	eq(Texts(f)[2], GUILD_BOB .. "again", "tags off: as the game wrote it")
end)

test("the game's hour at the start of a line, in a quiet grey", function()
	wow.login(nil)
	wow.cvars.showTimestamps = "%H:%M "
	local f = ChatFrame1
	f:AddMessage("21:04 " .. GUILD_BOB .. "hello")
	eq(Texts(f)[1], "|cff7d7d7d21:04 |r|Hchannel:GUILD|h[G]|h |Hplayer:Bob:11:GUILD|h[Bob]|h: hello")
	wow.cvars.showTimestamps = "%I:%M:%S %p "
	f:AddMessage(" 9:04:59 PM System message")
	eq(Texts(f)[2], "|cff7d7d7d 9:04:59 PM |rSystem message")
end)

test("a secret line, or one another addon's AddMessage changed, is left as it is", function()
	-- (another addon's AddMessage under Serene's hook: the window's newest entry holds its words, not the line's)
	local game = ChatFrame2.AddMessage
	ChatFrame2.AddMessage = function(self, _, ...) return game(self, "other", ...) end
	wow.login(nil)
	ChatFrame2:AddMessage(GUILD_BOB .. "x")
	eq(ChatFrame2.lines[1].message, "other")
	local secret = wow.secret(GUILD_BOB .. "x")
	ChatFrame1:AddMessage(secret)
	ok(ChatFrame1.lines[1].message == secret)
	wow.printed[#wow.printed] = nil -- (the stub's scan for red lines can't read a secret)
	clean()
end)

local INDENT = "^ |TInterface\\AddOns\\Serene\\Media\\Blank:1:%d+|t"

test("one speaker's lines in a row: the name on the first only (group on)", function()
	wow.login({ group = true, ungrouped = true, tags = false }) -- (ungrouped: the one-time migration already done)
	local f = ChatFrame1
	f:AddMessage(GUILD_BOB .. "one")
	f:AddMessage(GUILD_BOB .. "two")
	local texts = Texts(f)
	eq(texts[1], GUILD_BOB .. "one")
	ok(texts[2]:find(INDENT .. "two$"), "the second under the first: " .. texts[2])
	-- (another speaker, or the same in another chat: the name again)
	f:AddMessage("|Hchannel:GUILD|h[Guild]|h |Hplayer:Ann:12:GUILD|h[Ann]|h: three")
	f:AddMessage("|Hplayer:Bob:13:WHISPER|h[Bob]|h whispers: four")
	texts = Texts(f)
	ok(texts[3]:find("[Ann]", 1, true), texts[3])
	ok(texts[4]:find("[Bob]", 1, true), "a whisper is another conversation: " .. texts[4])
end)

test("a grouped line keeps the whole group seen as long as itself", function()
	wow.login({ group = true, ungrouped = true })
	local f = ChatFrame1
	f:AddMessage(GUILD_BOB .. "one")
	wow.advance(30)
	f:AddMessage(GUILD_BOB .. "two")
	eq(f.lines[2].timestamp, GetTime(), "the first line's time moved up to the newest's")
end)

test("a speaker's group ends after two minutes, or when another line comes between", function()
	wow.login({ group = true, ungrouped = true })
	local f = ChatFrame1
	f:AddMessage(GUILD_BOB .. "one")
	wow.advance(121)
	f:AddMessage(GUILD_BOB .. "two")
	ok(Texts(f)[2]:find("[Bob]", 1, true), "after 2 minutes: the name again")
	f:AddMessage("System: something")
	f:AddMessage(GUILD_BOB .. "three")
	ok(Texts(f)[4]:find("[Bob]", 1, true), "a line between: the name again")
end)

test("group off (the default): every line keeps its name", function()
	wow.login(nil)
	local f = ChatFrame1
	f:AddMessage(GUILD_BOB .. "one")
	f:AddMessage(GUILD_BOB .. "two")
	ok(Texts(f)[2]:find("[Bob]", 1, true))
end)

test("a new line fades in over 0.3 s, then is left alone", function()
	wow.login(nil)
	local f = ChatFrame1
	f:AddMessage("fresh words")
	local new = Texts(f)[1]
	eq(ns.ChatFadeIn(new), 0.05, "just came: faint")
	wow.advance(0.15)
	local half = ns.ChatFadeIn(new)
	ok(half > 0.4 and half < 0.6, "half way: " .. tostring(half))
	wow.advance(0.2)
	eq(ns.ChatFadeIn(new), 1, "once: full")
	eq(ns.ChatFadeIn(new), nil, "then not ours to touch")
	eq(ns.ChatFadeIn("never added"), nil)
end)

-- Plain words ------------------------------------------------------------------------------------------------------------

test("Plain: links as their words, no colours or pictures", function()
	local cases = {
		{ "|cffffd100|Hplayer:Bob:1|h[Bob]|h|r: look |cff1eff00|Hitem:2589|h[Linen Cloth]|h|r",
			"[Bob]: look [Linen Cloth]" },
		{ "|TInterface\\Icons\\coin:0|t  12  gold", "12 gold" },
		{ "   leading spaces", "leading spaces" },
		{ "|Kq1|k friend", "friend" },
		{ "plain words", "plain words" },
	}
	for _, case in ipairs(cases) do eq(ns.ChatPlain(case[1]), case[2], case[1]) end
end)

-- Web addresses ------------------------------------------------------------------------------------------------------------

local function Url(address) return "|cff6cb4ff|Haddon:Serene:url:" .. address .. "|h" .. address .. "|h|r" end

test("Linkify: web addresses become links of ours; the game's own links are left alone", function()
	local cases = {
		{ "see https://example.com/page now", "see " .. Url("https://example.com/page") .. " now" },
		{ "(http://wowhead.com/item=1).", "(http://wowhead.com/item=1).", "a word starting with a bracket isn't one" },
		{ "go to www.wowhead.com.", "go to " .. Url("www.wowhead.com") .. "." },
		{ "HTTPS://LOUD.ORG!", Url("HTTPS://LOUD.ORG") .. "!" },
		{ "www.x is not", "www.x is not" },
		{ "http:// is too short", "http:// is too short" },
		{ "|Hitem:1|h[www.inside.com]|h and www.outside.com", "|Hitem:1|h[www.inside.com]|h and " .. Url("www.outside.com") },
		{ "nothing here", "nothing here" },
	}
	for _, case in ipairs(cases) do eq(ns.ChatLinkify(case[1]), case[2], case[3] or case[1]) end
end)

test("through the chat's filters: an address said in /say comes as a link", function()
	wow.login(nil)
	local shown = wow.say("CHAT_MSG_SAY", "see https://example.com/page", "Bob")
	eq(shown, "see " .. Url("https://example.com/page"))
	shown = wow.say("CHAT_MSG_SAY", "no address", "Bob")
	eq(shown, "no address")
	clean()
end)

test("a click on an address: the copy box with it", function()
	wow.login(nil)
	SetItemRef("addon:Serene:url:https://example.com", "x", "LeftButton")
	local box = _G.SereneCopyBox
	ok(box and box:IsShown(), "the box is shown")
	eq(box.edit:GetText(), "https://example.com")
	clean()
end)

-- Held through a fight ---------------------------------------------------------------------------------------------------

-- The game's own handling of a chat event on a window, which held lines are replayed through: its filters, then the
-- line added.
local function Handles(f)
	f:SetScript("OnEvent", function(self, event, ...)
		local was = wow.chatFrame
		wow.chatFrame = self
		wow.say(event, ...)
		wow.chatFrame = was
	end)
end

-- A line in a public channel: whether it was shown.
local function Channel(text, author)
	local _, shown = wow.say("CHAT_MSG_CHANNEL", text, author or "Bob", "", "4. LookingForGroup", "", "", 0, 4,
		"LookingForGroup")
	return shown
end

test("in a fight the public channels wait, and come half a second after it ends, in order", function()
	wow.login(nil)
	Handles(ChatFrame1)
	ok(Channel("before"), "not fighting: shown at once")
	wow.fight(true)
	no(Channel("one"), "held")
	no(Channel("two", "Ann"), "held")
	ok(wow.say("CHAT_MSG_GUILD", "hi guild", "Ann"), "the guild always comes at once")
	wow.fight(false)
	eq(Texts(ChatFrame1), { "before", "hi guild" }, "not yet")
	wow.advance(0.2)
	wow.fight(true)
	wow.advance(1)
	eq(Texts(ChatFrame1), { "before", "hi guild" }, "a new fight before the replay: they wait for its end")
	wow.fight(false)
	wow.advance(0.6)
	eq(Texts(ChatFrame1), { "before", "hi guild", "one", "two" })
	wow.fight(true)
	wow.fight(false)
	wow.advance(0.6)
	eq(#Texts(ChatFrame1), 4, "replayed once only")
	clean()
end)

test("a long fight keeps the newest 80 lines of a window", function()
	wow.login(nil)
	Handles(ChatFrame1)
	wow.fight(true)
	for index = 1, 100 do Channel("line " .. index) end
	wow.fight(false)
	wow.advance(0.6)
	local texts = Texts(ChatFrame1)
	eq(#texts, 80)
	eq(texts[1], "line 21")
	eq(texts[80], "line 100")
	clean()
end)

test("nothing waits with calm (or the chat) off", function()
	wow.login({ calm = false })
	wow.fight(true)
	ok(Channel("one"), "calm off")
	ns.db.calm, ns.db.chat = true, false
	ok(Channel("two"), "chat off")
	clean()
end)

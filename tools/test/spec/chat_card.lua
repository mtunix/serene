-- ChatCard.lua: the card shown with the mouse over a player's name in the chat: level, race and class (the name in
-- its class colour), guild and rank, where they are, friend, guild or group. Nothing is asked of the server on hover:
-- it is built from the chat line's sender, your group, guild and friends, and players seen (target, mouse, plates,
-- /who). Only with the chat in glass, which alone asks for it.

local ns = wow.load()

-- The players the game knows by their GUID (the speaker of a chat line).
local guids = { ["Player-1-0042"] = { "Mage", "MAGE", "Gnome" } }
local asked = 0 -- (GetPlayerInfoByGUID calls: the listener's work on each chat line)
function GetPlayerInfoByGUID(guid)
	asked = asked + 1
	local p = guids[guid]
	if p then return p[1], p[2], p[3], p[3], 2, "" end
end
local senders = { [12] = "Player-1-0042" } -- a chat line's id -> its sender's GUID
C_ChatInfo.GetChatLineSenderGUID = function(lineID) return senders[lineID] end

-- Your group: party1 to party4 from wow.units, you included in the count.
function GetNumGroupMembers()
	local count = 0
	for index = 1, 4 do if wow.units["party" .. index] then count = count + 1 end end
	return count > 0 and count + 1 or 0
end

-- Your guild's roster: { name, rank, level, class, classFile, zone, note, online, status }.
local roster = {}
function GetNumGuildMembers() return #roster, #roster end
function GetGuildRosterInfo(index)
	local m = roster[index]
	if m then return m.name, m.rank, 1, m.level, m.class, m.zone, m.note, "", m.online, m.status or 0, m.classFile end
end

-- Your friends, by name.
local friends = {}
C_FriendList.GetFriendInfo = function(name) return friends[name] end
-- A /who answer.
local who = {}
C_FriendList.GetNumWhoResults = function() return #who end
C_FriendList.GetWhoInfo = function(index) return who[index] end

local function Login(saved)
	wow.login(saved or {})
	wow.advance(0.5)
end

-- (the mouse onto a name in the chat, as the game tells the window)
local function Hover(link)
	GameTooltip:ClearLines()
	GameTooltip:Hide()
	ChatFrame1:_Fire("OnHyperlinkEnter", link, "[name]")
	if not GameTooltip:IsShown() then return nil end
	local words = {}
	for _, line in ipairs(tipLines()) do words[#words + 1] = line[1] end
	return words
end

-- (a card's words, colours taken out)
local function Plain(words)
	local out = {}
	for index, text in ipairs(words or {}) do out[index] = (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
	return out
end

local function Has(words, pattern)
	for _, text in ipairs(Plain(words)) do if text:find(pattern) then return text end end
end

local function Colour(class)
	local c = RAID_CLASS_COLORS[class]
	local function B(v) return math.floor(v * 255 + 0.5) end
	return ("|cff%02x%02x%02x"):format(B(c.r), B(c.g), B(c.b))
end

local function Seen(unit, fields)
	local u = { exists = true, player = true }
	for key, value in pairs(fields) do u[key] = value end
	wow.units[unit] = u
end

test("the speaker of a line: their class and race from the game's record, the name in the class's colour", function()
	Login()
	local card = ok(Hover("player:Fizzle:12"), "a card")
	eq(card[1], Colour("MAGE") .. "Fizzle|r", "the name in the mage's colour")
	eq(Plain(card)[2], "Gnome Mage")
	wow.shift = true -- (the how-to lines at once)
	ok(Has(Hover("player:Fizzle:12"), "Shift%-click to look them up"), "no level known: how to ask")
	clean()
end)

test("what is said in the chat is remembered: the card knows the speaker later", function()
	Login()
	wow.fire("CHAT_MSG_SAY", "hello", "Fizzle", "", "", "", "", 0, 0, "", 0, 7, "Player-1-0042")
	eq(Plain(Hover("player:Fizzle"))[2], "Gnome Mage")
	clean()
end)

test("a player you targeted: level, race, class, guild and rank; 'seen' once that is old", function()
	Login()
	Seen("target", { name = "Bruna", level = 42, race = "Dwarf", class = "Warrior", classFile = "WARRIOR",
		guild = "Ironforge Guard", guildRank = "Officer" })
	wow.fire("PLAYER_TARGET_CHANGED")
	wow.units.target = nil
	local card = Plain(Hover("player:Bruna"))
	eq(card[2], "Level 42 Dwarf Warrior")
	eq(card[3], "<Ironforge Guard>  Officer")
	wow.shift = true
	no(Has(Hover("player:Bruna"), "Shift%-click"), "known: nothing to ask")
	wow.shift = false
	no(Has(card, "seen"), "just seen")
	wow.now = wow.now + 9 * 60
	no(Has(Hover("player:Bruna"), "seen"), "nine minutes on: still fresh")
	wow.now = wow.now + 150
	ok(Has(Hover("player:Bruna"), "Level 42 Dwarf Warrior  %(seen 11 min ago%)"), "eleven and a half minutes on")
	clean()
end)

test("the unit under the mouse and a nameplate are remembered too; a level of 0 is not known yet", function()
	Login()
	Seen("mouseover", { name = "Tamsin", level = 0, race = "Human", class = "Priest", classFile = "PRIEST" })
	wow.fire("UPDATE_MOUSEOVER_UNIT")
	eq(Plain(Hover("player:Tamsin"))[2], "Human Priest", "no level")
	Seen("nameplate3", { name = "Orrin", level = 30, race = "Human", class = "Rogue", classFile = "ROGUE" })
	wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate3")
	eq(Plain(Hover("player:Orrin"))[2], "Level 30 Human Rogue")
	clean()
end)

test("in your group: where they are, and Group; never 'seen ... ago'", function()
	Login()
	Seen("party1", { name = "Bruna", level = 42, race = "Dwarf", class = "Warrior", classFile = "WARRIOR" })
	wow.fire("GROUP_ROSTER_UPDATE")
	wow.now = wow.now + 3600
	local card = Plain(Hover("player:Bruna"))
	eq(card[2], "Level 42 Dwarf Warrior", "read again from the group: no age")
	ok(Has(card, "^Elwynn Forest$"), "their zone")
	eq(card[#card], "Group")
	clean()
end)

test("a group member offline says so; one whose connection can't be read is not offline", function()
	Login()
	Seen("party1", { name = "Bruna", level = 42, class = "Warrior", classFile = "WARRIOR" })
	local connected = false
	UnitIsConnected = function(unit) if unit == "party1" then return connected end return true end
	ok(Has(Hover("player:Bruna"), "^Offline$"), "offline")
	connected = wow.secret(false)
	local card = Hover("player:Bruna")
	no(Has(card, "^Offline$"), "unknown is not offline")
	ok(Has(card, "^Elwynn Forest$"), "where they are, as when online")
	clean()
end)

test("a guildmate: rank, zone, note and Away from the roster; offline says so", function()
	wow.guild = "Ironforge Guard"
	roster = { { name = "Bruna", rank = "Officer", level = 44, class = "Warrior", classFile = "WARRIOR",
		zone = "Wetlands", note = "tank", online = true, status = 1 } }
	Login()
	local card = Plain(Hover("player:Bruna"))
	eq(card[1], "Bruna  Away")
	eq(card[2], "Level 44 Warrior")
	eq(card[3], "<Ironforge Guard>  Officer")
	ok(Has(card, "^Wetlands$"))
	ok(Has(card, '^"tank"$'), "their note")
	eq(card[#card], "Guild")
	roster[1].online = false
	ok(Has(Hover("player:Bruna"), "^Offline$"))
	clean()
end)

test("a friend: Friend, their note, Busy; a friend and in your guild both said", function()
	friends.Tamsin = { className = "Priest", level = 20, connected = true, area = "Duskwood", notes = "healer", dnd = true }
	Login()
	local card = Plain(Hover("player:Tamsin"))
	eq(card[1], "Tamsin  Busy")
	eq(card[2], "Level 20 Priest")
	ok(Has(card, "^Duskwood$"))
	ok(Has(card, '^"healer"$'))
	eq(card[#card], "Friend")
	wow.guild = "Ironforge Guard"
	roster = { { name = "Tamsin", rank = "Member", level = 20, class = "Priest", classFile = "PRIEST", online = true } }
	eq(Plain(Hover("player:Tamsin"))[#card + 1], "Friend · Guild")
	clean()
end)

test("a /who answer: level, race, class, guild; where they were, for five minutes", function()
	Login()
	who = { { fullName = "Orrin", level = 31, raceStr = "Human", classStr = "Rogue", filename = "ROGUE",
		fullGuildName = "Shadows", area = "Redridge Mountains" } }
	wow.fire("WHO_LIST_UPDATE")
	local card = Plain(Hover("player:Orrin"))
	eq(card[2], "Level 31 Human Rogue")
	eq(card[3], "<Shadows>")
	ok(Has(card, "^Redridge Mountains$"))
	wow.now = wow.now + 301
	no(Has(Hover("player:Orrin"), "Redridge"), "five minutes on: they may have moved")
	clean()
end)

test("a /who answer of one player, as a line in the chat", function()
	Login()
	wow.fire("CHAT_MSG_SYSTEM", WHO_LIST_GUILD_FORMAT:format("Orrin", "Orrin", 31, "Human", "Rogue", "Shadows",
		"Redridge Mountains"))
	local card = Hover("player:Orrin")
	eq(card[1], Colour("ROGUE") .. "Orrin|r", "the class read from its name: the rogue's colour")
	eq(Plain(card)[2], "Level 31 Human Rogue")
	eq(Plain(card)[3], "<Shadows>")
	ok(Has(card, "^Redridge Mountains$"))
	clean()
end)

test("not a player's link: no card (an item's goes on to its own tooltip)", function()
	Login()
	eq(ns.PlayerCard(ChatFrame1, "item:2589"), false)
	eq(ns.PlayerCard(ChatFrame1, "player:"), false)
	clean()
end)

test("card off: no card", function()
	Login({ card = false })
	eq(Hover("player:Fizzle:12"), nil, "card off")
	clean()
end)

test("chat off at login: no card, and the chat's lines are not listened to", function()
	Login({ chat = false })
	asked = 0
	wow.fire("CHAT_MSG_SAY", "hello", "Fizzle", "", "", "", "", 0, 0, "", 0, 7, "Player-1-0042")
	eq(asked, 0, "the speaker not looked up")
	eq(ns.PlayerCard(ChatFrame1, "player:Fizzle:12"), false)
	clean()
end)

test("secret names and GUIDs on chat lines, a group member's in a fight with secrets: no error", function()
	Login()
	wow.fire("CHAT_MSG_SAY", "hello", wow.secret("Fizzle"), "", "", "", "", 0, 0, "", 0, 7, wow.secret("Player-1-0042"))
	Seen("party1", { name = "Bruna", level = 42, race = "Dwarf", class = "Warrior", classFile = "WARRIOR" })
	wow.secretFight(true)
	wow.fire("GROUP_ROSTER_UPDATE")
	ok(Hover("player:Bruna"), "a card in the fight")
	wow.secretFight(false)
	clean()
end)

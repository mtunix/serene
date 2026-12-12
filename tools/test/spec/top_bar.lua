-- TopBar.lua's money: your gold kept per character (SereneDB.gold[realm][name]), and the gold word's tooltip: yours,
-- what you earned or spent this session, your other characters on this realm (richest first) and all of it together.
-- And the room in your bags, on the band and on MenuBar's bags word: ordinary bags only, a quiver apart. The zone,
-- where you stand and the time, the compass's own, with the compass off. The queues you are in.
-- (The coins themselves, Items.Coins: spec/tooltip.lua.)

dofile(wow.root .. "/tools/test/spec/lib/items.lua")
local ns = wow.load()

local REALM, ME = wow.player.realm, wow.player.name

-- The band's word for this ("gold", "bags").
local function Word(key)
	for _, child in ipairs({ SereneTopBar:GetChildren() }) do
		if rawget(child, "key") == key then return child end
	end
end

-- A word's tooltip (the gold word's), as left and right words, one pair per line.
local function Tip(key)
	local word = Word(key or "gold")
	word:GetScript("OnEnter")(word)
	return tipLines()
end

-- The line whose left words contain this, and its right words.
local function Line(lines, words)
	for _, line in ipairs(lines) do
		if line[1]:find(words, 1, true) then return line[2] end
	end
end

-- The other characters' names, in the tooltip's order.
local function Others(lines)
	local names = {}
	for _, line in ipairs(lines) do
		for _, name in ipairs({ "Alt", "Banker", "Twink" }) do
			if line[1]:find(name, 1, true) then names[#names + 1] = name end
		end
	end
	return names
end

local function Login(saved)
	wow.login(saved or {})
	wow.advance(0.5)
end

test("your money is kept, per realm and character, and kept current", function()
	wow.money = 123456
	Login()
	eq(ns.db.gold[REALM][ME], { money = 123456, class = "WARRIOR" }, "at login")
	wow.money = 150000
	wow.fire("PLAYER_MONEY")
	eq(ns.db.gold[REALM][ME].money, 150000, "after money came")
	clean()
end)

test("the gold tooltip: yours, your other characters on this realm richest first, and all of them together", function()
	wow.money = 100000
	Login({ gold = { [REALM] = { Alt = { money = 50000, class = "MAGE" }, Banker = { money = 2500000 } },
		Elsewhere = { Twink = { money = 999999 } } } })
	local lines = Tip()
	eq(Line(lines, ME), ns.Items.Coins(100000), "yours")
	eq(Others(lines), { "Banker", "Alt" }, "richest first; another realm's not")
	eq(Line(lines, "All on " .. REALM), ns.Items.Coins(2650000), "all together")
	clean()
end)

test("alone on the realm: no list of others, no total", function()
	Login()
	local lines = Tip()
	eq(Others(lines), {})
	eq(Line(lines, "All on"), nil)
	clean()
end)

test("this session: what you earned, or what you spent", function()
	wow.money = 100000
	Login()
	eq(Line(Tip(), "this session"), nil, "nothing yet")
	wow.money = 112345
	wow.fire("PLAYER_MONEY")
	local earned = Line(Tip(), "Earned this session")
	ok(earned and earned:find(ns.Items.Coins(12345), 1, true), "earned 1g 23s 45c (got " .. tostring(earned) .. ")")
	wow.money = 90000
	wow.fire("PLAYER_MONEY")
	local spent = Line(Tip(), "Spent this session")
	ok(spent and spent:find(ns.Items.Coins(10000), 1, true), "spent 1g (got " .. tostring(spent) .. ")")
	clean()
end)

-- The zone, where you stand, the time ------------------------------------------------------------------------------------

test("the zone, where you stand and the time: told with the compass off too (Minimap.lua's)", function()
	Login({ minimap = false })
	eq(Word("zone").text:GetText(), "Goldshire")
	ok(Word("coords").text:GetText():find("40.0  60.0", 1, true), "where you stand")
	ok(Word("clock").text:GetText():find("12:30", 1, true), "the game's clock")
	clean()
end)

-- The queue ------------------------------------------------------------------------------------------------------------

test("the queue: the group finder's, a battleground's and a listing's, the one ready first", function()
	LE_LFG_CATEGORY_LFD = 1
	GetLFGMode = function(category) if category == 1 then return "queued" end end
	GetLFGQueueStats = function()
		return true, nil, nil, nil, nil, nil, nil, nil, nil, nil, "Deadmines", 300, nil, nil, nil, nil, GetTime() - 90
	end
	GetMaxBattlefieldID = function() return 1 end
	GetBattlefieldStatus = function() return "confirm", "Warsong Gulch" end
	C_LFGList.GetApplications = function() return { 7 } end
	C_LFGList.GetApplicationInfo = function() return 7, "applied" end
	Login()
	ok(Word("queue").text:GetText():find("ready", 1, true), "the battleground ready, first")
	ok(Word("queue").text:GetText():find("+2", 1, true), "two more")
	local lines = Tip("queue")
	ok(Line(lines, "Warsong Gulch"), "the battleground")
	ok((Line(lines, "Deadmines") or ""):find("1:30", 1, true), "the dungeon, waited a minute and a half")
	ok((Line(lines, "Group finder") or ""):find("applied", 1, true), "the group applied to")
	ok(ns.TopNeeded(false), "in a queue: the band stays")
	clean()
end)

test("in a battleground already: no queue of the eye's", function()
	GetMaxBattlefieldID = function() return 1 end
	GetBattlefieldStatus = function() return "active", "Warsong Gulch" end
	Login()
	eq(Word("queue"):IsShown(), false)
	clean()
end)

-- Bags -------------------------------------------------------------------------------------------------------------------

test("the bags word: the room in your ordinary bags; a quiver's on its own in the tooltip", function()
	wow.bags[0] = { size = 4, [1] = { id = 2589, count = 5 } }
	wow.bags[1] = { size = 6, family = 1 }
	Login()
	ok(Word("bags").text:GetText():find("3", 1, true), "3 free, the quiver's 6 not counted")
	local quiver = Line(Tip("bags"), "Bag 1")
	ok(quiver and quiver:find("6 of 6", 1, true), "the quiver on its own (got " .. tostring(quiver) .. ")")
	clean()
end)

test("bags full: the band comes back by itself (on hover otherwise), the word in red", function()
	wow.bags[0] = { size = 2, [1] = { id = 2589, count = 5 }, [2] = { id = 2589, count = 5 } }
	Login({ topShow = "hover" })
	ok(ns.TopNeeded(false), "wanted, full")
	ok(Word("bags").text:GetText():find("0", 1, true), "none free")
	wow.bags[0][2] = nil
	no(ns.TopNeeded(false), "room again: on hover only")
	clean()
end)

test("the menu band's bags word: the room left in the ordinary bags", function()
	wow.bags[0] = { size = 4, [1] = { id = 2589, count = 5 } }
	wow.bags[1] = { size = 6, family = 1 }
	Login()
	local word
	for _, child in ipairs({ SereneMenuBar:GetChildren() }) do
		if rawget(child, "bags") then word = child end
	end
	ok(word, "the bags word")
	wow.fire("BAG_UPDATE")
	wow.advance(1.5)
	eq(word.count:GetText(), "3")
	clean()
end)

test("the menu word: the game's menu button under the mouse for the click, then back", function()
	local game = _G.MainMenuMicroButton or CreateFrame("Button", "MainMenuMicroButton", MicroMenu)
	game:ClearAllPoints()
	game:SetPoint("TOPLEFT", MicroMenu, "TOPLEFT", 40, -2)
	Login()
	local word
	for _, child in ipairs({ SereneMenuBar:GetChildren() }) do
		if rawget(child, "game") == game then word = child end
	end
	ok(word, "the Menu word")
	eq(word.text:GetText(), "Menu")
	word:_Fire("PreClick", "LeftButton", false)
	eq(select(2, game:GetPoint(1)), word, "laid over the word")
	word:_Fire("PostClick", "LeftButton", false)
	eq(game:GetNumPoints(), 1)
	local point, relativeTo, relativePoint, x, y = game:GetPoint(1)
	eq(point, "TOPLEFT")
	eq(relativeTo, MicroMenu, "back where the game put it")
	eq(relativePoint, "TOPLEFT")
	eq(x, 40)
	eq(y, -2)
	clean()
end)

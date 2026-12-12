-- Inventory.lua: what every character carries (SereneDB.inv, kept by Bags.lua), and the counts it adds to item
-- tooltips: how many are in your bank and on your other characters, never what you'd see in your bags anyway.
-- (characters.lua covers whose name the store is kept under.)

local ns = wow.load()
dofile(wow.root .. "/tools/test/spec/lib/items.lua")

local REALM = wow.player.realm
local LINEN, WOOL = 2589, 2592

-- (a character as kept: their class, and their bags and bank as { link, count })
local function Kept(class, bags, bank)
	local function List(items)
		local list = {}
		for id, count in pairs(items or {}) do list[#list + 1] = { wow.link(id), count, 1 } end
		return list
	end
	return { class = class, money = 100, bags = List(bags), bank = bank and List(bank) or nil }
end

local function Login(characters, saved)
	saved = saved or {}
	saved.inv = { [REALM] = characters or {} }
	wow.login(saved)
	wow.advance(0.5)
end

-- (the game writing an item's tooltip: the counts' lines after its own, as { left, right })
local function Counts(id, tooltip)
	tooltip = tooltip or GameTooltip
	tooltip:SetOwner(UIParent, "ANCHOR_NONE")
	tooltip:SetItemByID(id)
	local lines = tipLines(tooltip)
	local out = {}
	for index = 2, #lines do
		local left = lines[index][1]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		local right = lines[index][2]:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		if left ~= " " then out[#out + 1] = { left, right } end
	end
	return out
end

test("another character's: their name, how many in their bags and their bank", function()
	Login({ Alt = Kept("MAGE", { [LINEN] = 5 }, { [LINEN] = 20 }) })
	eq(Counts(LINEN), { { "Alt", "bags 5  ·  bank 20" } })
	clean()
end)

test("the name in its class's colour", function()
	Login({ Alt = Kept("MAGE", { [LINEN] = 5 }) })
	Counts(LINEN)
	-- (a step either way is the same colour: the hex is rounded or cut, as the game's own strings are)
	local c = RAID_CLASS_COLORS.MAGE
	local r, g, b = tipLines()[3][1]:match("|cff(%x%x)(%x%x)(%x%x)Alt")
	ok(r, "the name coloured")
	near(tonumber(r, 16), c.r * 255, 1, "the mage's red")
	near(tonumber(g, 16), c.g * 255, 1, "the mage's green")
	near(tonumber(b, 16), c.b * 255, 1, "the mage's blue")
	clean()
end)

test("stacks added up, per character and per place", function()
	Login({ Alt = { class = "MAGE", bags = { { wow.link(LINEN), 5 }, { wow.link(LINEN), 20 }, { wow.link(WOOL), 3 } } } })
	eq(Counts(LINEN), { { "Alt", "bags 25" } })
	eq(Counts(WOOL), { { "Alt", "bags 3" } })
	clean()
end)

test("only your own bags have it: no lines (you see them)", function()
	wow.bags[0] = { size = 16, [1] = { id = LINEN, count = 7 } }
	Login({})
	eq(Counts(LINEN), {})
	clean()
end)

test("with others': you first, then the others by name", function()
	wow.bags[0] = { size = 16, [1] = { id = LINEN, count = 7 } }
	Login({ Zed = Kept("ROGUE", { [LINEN] = 1 }), Alt = Kept("MAGE", { [LINEN] = 2 }) })
	eq(Counts(LINEN), { { "Tester", "bags 7" }, { "Alt", "bags 2" }, { "Zed", "bags 1" } })
	clean()
end)

test("your bank seen at a banker: counted from then on", function()
	wow.bags[0] = { size = 16, [1] = { id = LINEN, count = 7 } }
	Login({})
	eq(Counts(LINEN), {})
	ns.Inventory.Remember("bank", { { link = wow.link(LINEN), count = 40 } }, { count = 10 }, {})
	eq(Counts(LINEN), { { "Tester", "bags 7  ·  bank 40" } }, "the counts made again after a new look")
	clean()
end)

test("an item no one else carries: no lines", function()
	Login({ Alt = Kept("MAGE", { [WOOL] = 5 }) })
	eq(Counts(LINEN), {})
	eq(#tipLines(), 1, "the item's own line only")
	clean()
end)

test("a link's tooltip in the chat (ItemRefTooltip) too; the comparison tooltips not", function()
	Login({ Alt = Kept("MAGE", { [LINEN] = 5 }) })
	eq(Counts(LINEN, ItemRefTooltip), { { "Alt", "bags 5" } })
	eq(Counts(LINEN, ShoppingTooltip1), {})
	clean()
end)

test("bagCounts off: no counts, until it is on again", function()
	Login({ Alt = Kept("MAGE", { [LINEN] = 5 }) }, { bagCounts = false })
	eq(Counts(LINEN), {})
	ns.db.bagCounts = true
	eq(Counts(LINEN), { { "Alt", "bags 5" } }, "on again, live")
	clean()
end)

test("Serene's bags off at login: no counts", function()
	Login({ Alt = Kept("MAGE", { [LINEN] = 5 }) }, { bags = false })
	eq(Counts(LINEN), {})
	clean()
end)

test("your class and money kept fresh in the store", function()
	Login({ Tester = { class = "PRIEST", money = 1 } })
	local me = ns.Inventory.Mine()
	eq({ me.class, me.money }, { "WARRIOR", wow.money })
	clean()
end)

test("a character remembered: their bags as entries again, with the room they had", function()
	Login({ Alt = { class = "MAGE", bags = { { wow.link(WOOL), 3, 1 } }, bagsFree = 9, bagsSpecial = { quiver = 4 } } })
	local entries, free, special, character = ns.Inventory.Remembered("Alt", "bags")
	eq(entries, { { link = wow.link(WOOL), count = 3, quality = 1, id = WOOL } })
	eq(free.count, 9)
	eq(special, { quiver = 4 })
	eq(character.class, "MAGE")
	eq(ns.Inventory.Remembered("Alt", "bank"), nil, "no bank seen")
	eq(ns.Inventory.Remembered("Nobody", "bags"), nil)
	clean()
end)

test("in a fight with secrets, the item's id secret in its data: no error", function()
	Login({ Alt = Kept("MAGE", { [LINEN] = 5 }) })
	wow.secretFight(true)
	eq(Counts(LINEN), { { "Alt", "bags 5" } })
	GameTooltip:SetItemByID(LINEN)
	for _, call in ipairs(wow.tooltipPostCalls) do
		wow.call("post-call", call[2], GameTooltip, { type = Enum.TooltipDataType.Item, id = wow.secret(LINEN) })
	end
	wow.secretFight(false)
	clean()
end)

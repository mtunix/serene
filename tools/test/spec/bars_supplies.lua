-- BarSupplies.lua: a macro of this character's per kind (food, water, health, mana, bandage) that always holds the
-- best of it in your bags, made when asked for (/serene supply food) and put on the cursor; rewritten out of a fight
-- only (the game refuses EditMacro in one), and keeping the last item when you run out.

local ns = wow.load()
dofile(wow.root .. "/tools/test/spec/lib/items.lua")

-- The spells the supplies cast, by which their kind is told.
for id, name in pairs({ [433] = "Food", [430] = "Drink", [441] = "Healing Potion", [2023] = "Restore Mana",
	[746] = "First Aid" }) do
	wow.spells[id] = { name = name }
end
local JERKY, HAM, BREAD, MUFFIN, MILK, WATER = 117, 4599, 1113, 8076, 1179, 159
local MINOR, LESSER, STONE, MANA, LINEN, WOOL = 118, 858, 5512, 2455, 1251, 3530
local function Consumable(name, level, minLevel, spell, sell, extra)
	local item = { name = name, quality = 1, stack = 20, classID = 0, level = level, minLevel = minLevel, spell = spell,
		sell = sell }
	for key, value in pairs(extra or {}) do item[key] = value end
	return item
end
wow.items[JERKY] = Consumable("Tough Jerky", 5, 1, 433, 1)
wow.items[HAM] = Consumable("Cured Ham Steak", 35, 25, 433, 10)
wow.items[BREAD] = Consumable("Conjured Bread", 25, 15, 433, 0)
wow.items[MUFFIN] = Consumable("Conjured Sweet Roll", 45, 35, 433, 0)
wow.items[MILK].spell, wow.items[MILK].level = 430, 15
wow.items[WATER].spell, wow.items[WATER].level = 430, 5
wow.items[MINOR] = Consumable("Minor Healing Potion", 5, 1, 441, 5)
wow.items[LESSER] = Consumable("Lesser Healing Potion", 13, 3, 441, 25)
wow.items[STONE] = Consumable("Healthstone", 10, 1, nil, 0)
wow.items[MANA] = Consumable("Minor Mana Potion", 5, 1, 2023, 5)
wow.items[LINEN] = Consumable("Linen Bandage", 8, 1, 746, 10, { subclassID = 7 })
wow.items[WOOL] = Consumable("Wool Bandage", 20, 1, nil, 30, { subclassID = 7 })
-- (the Well Fed food, by its tooltip: Hints.lua reads it)
wow.tooltipData["item:" .. HAM] = { lines = { { leftText = "Cured Ham Steak" }, { leftText = "Use: Restores 1392 health "
	.. "over 30 sec. If you spend at least 10 seconds eating you will become well fed and gain 14 Stamina and Spirit." } } }
for _, id in ipairs({ JERKY, BREAD, MUFFIN, MILK, WATER }) do
	wow.tooltipData["item:" .. id] = { lines = { { leftText = wow.items[id].name }, { leftText = "Use: Restores health." } } }
end

local function Carry(...)
	local bag = { size = 16 }
	for index, entry in ipairs({ ... }) do bag[index] = { id = entry[1], count = entry[2] or 1 } end
	wow.bags[0] = bag
end

local function Login()
	wow.login({})
	wow.advance(1)
end

-- (the bags changed: the game tells, and the supplies are looked at half a second on)
local function Changed()
	wow.fire("BAG_UPDATE_DELAYED")
	wow.advance(0.6)
end

local function Body(name) return (select(3, GetMacroInfo(name))) end
local function Holds(item) return "#showtooltip\n/use item:" .. item end

test("/serene supply food: the macro made with the best food, put on the cursor to place", function()
	Carry({ JERKY, 5 })
	Login()
	wow.slash("/serene supply food")
	local index = ok(GetMacroIndexByName("Serene Food") > 0 and GetMacroIndexByName("Serene Food"), "made")
	eq(Body("Serene Food"), Holds(JERKY))
	eq(wow.cursor, { "macro", index, text = "Serene Food" }, "on the cursor")
	ok(said('"Food" on the cursor'))
	eq(GetMacroIndexByName("Serene Water"), 0, "only the one asked for")
	clean()
end)

test("asked for again: the same macro, not a second", function()
	Carry({ JERKY, 5 })
	Login()
	wow.slash("/serene supply food")
	wow.slash("/serene supply food")
	eq(#wow.macroList, 1)
	clean()
end)

test("the best food: conjured before bought, the higher level first, never above your level", function()
	wow.player.level = 30
	Carry({ JERKY, 5 }, { BREAD, 5 }, { MUFFIN, 5 })
	Login()
	wow.slash("/serene supply food")
	eq(Body("Serene Food"), Holds(BREAD), "the sweet roll is for level 35: the bread (conjured, higher than jerky)")
	wow.player.level = 60
	wow.fire("PLAYER_LEVEL_UP", 60)
	wow.advance(0.6)
	eq(Body("Serene Food"), Holds(MUFFIN), "a level on: the sweet roll")
	clean()
end)

test("food that makes you Well Fed is kept for the buff: chosen only when there is nothing else", function()
	Carry({ HAM, 5 }, { JERKY, 5 })
	Login()
	wow.slash("/serene supply food")
	eq(Body("Serene Food"), Holds(JERKY), "the jerky, though lower")
	Carry({ HAM, 5 })
	Changed()
	eq(Body("Serene Food"), Holds(HAM), "nothing else: the ham")
	clean()
end)

test("of two alike, the smaller stack first (it frees a slot sooner)", function()
	wow.items[MINOR + 1] = Consumable("Minor Healing Potion", 5, 1, 441, 5)
	Carry({ MINOR, 9 }, { MINOR + 1, 2 })
	Login()
	wow.slash("/serene supply health")
	eq(Body("Serene Heal"), Holds(MINOR + 1))
	clean()
end)

test("health: a healthstone before any potion; mana, water and bandages each their own", function()
	Carry({ LESSER, 3 }, { STONE }, { MANA, 2 }, { MILK, 5 }, { WATER, 5 }, { LINEN, 4 }, { WOOL, 4 })
	Login()
	for _, kind in ipairs({ "health", "mana", "water", "bandage" }) do wow.slash("/serene supply " .. kind) end
	eq(Body("Serene Heal"), Holds(STONE))
	eq(Body("Serene Mana"), Holds(MANA))
	eq(Body("Serene Water"), Holds(MILK), "the higher drink")
	eq(Body("Serene Bandage"), Holds(WOOL), "a bandage told by its kind as well as its spell")
	clean()
end)

test("an item you can't use now is passed over", function()
	Carry({ LESSER, 3 }, { MINOR, 3 })
	wow.items[LESSER].usable = false
	Login()
	wow.slash("/serene supply health")
	eq(Body("Serene Heal"), Holds(MINOR))
	clean()
end)

test("the bags change: the macro follows; run out, it keeps the last one", function()
	Carry({ JERKY, 5 })
	Login()
	wow.slash("/serene supply food")
	Carry({ JERKY, 5 }, { BREAD, 5 })
	Changed()
	eq(Body("Serene Food"), Holds(BREAD), "better food picked up")
	Carry()
	Changed()
	eq(Body("Serene Food"), Holds(BREAD), "none left: the last kept, its count at 0")
	eq(ns.db.supplies[ns.Who()].last.food, BREAD, "remembered for this character")
	clean()
end)

test("in a fight: never rewritten (the game refuses it), then at once when it ends", function()
	Carry({ JERKY, 5 })
	Login()
	wow.slash("/serene supply food")
	wow.fight(true)
	Carry({ BREAD, 5 })
	Changed()
	eq(wow.blocked, {}, "nothing refused")
	eq(Body("Serene Food"), Holds(JERKY), "as it was")
	wow.fight(false)
	wow.advance(0.6)
	eq(Body("Serene Food"), Holds(BREAD), "the fight over")
	eq(wow.blocked, {})
	clean()
end)

test("asked for in a fight: not made, and said why", function()
	Carry({ JERKY, 5 })
	Login()
	wow.fight(true)
	wow.slash("/serene supply food")
	eq(GetMacroIndexByName("Serene Food"), 0)
	ok(said("not in a fight"))
	eq(wow.blocked, {})
	clean()
end)

test("a word it doesn't know: the kinds it does", function()
	Login()
	wow.slash("/serene supply cake")
	ok(said("food, water, health, mana or bandage"))
	eq(#wow.macroList, 0)
	clean()
end)

test("no room for another macro: said so", function()
	Carry({ JERKY, 5 })
	Login()
	CreateMacro = function() return nil end
	wow.slash("/serene supply food")
	ok(said("no room for another macro"))
	eq(wow.cursor, nil)
	clean()
end)

test("barSupplies off: the macros left as they are; asking for one switches it on", function()
	Carry({ JERKY, 5 })
	Login()
	wow.slash("/serene supply food")
	ns.db.barSupplies = false
	Carry({ BREAD, 5 })
	Changed()
	eq(Body("Serene Food"), Holds(JERKY), "off: left alone")
	wow.slash("/serene supply food")
	eq(ns.db.barSupplies, true)
	eq(Body("Serene Food"), Holds(BREAD))
	clean()
end)

test("a macro of the same name made by hand is the one kept up", function()
	Carry({ JERKY, 5 })
	wow.macroList = { "Serene Water", "Serene Food" }
	Login()
	Changed()
	eq(Body("Serene Food"), Holds(JERKY), "rewritten")
	eq(Body("Serene Water"), "#showtooltip", "no water: nothing to use")
	clean()
end)

test("in a fight with secrets: nothing refused, no error, the macros caught up after", function()
	Carry({ JERKY, 5 })
	Login()
	wow.slash("/serene supply food")
	wow.secretFight(true)
	Carry({ BREAD, 5 })
	Changed()
	wow.secretFight(false)
	wow.advance(0.6)
	eq(Body("Serene Food"), Holds(BREAD))
	eq(wow.blocked, {})
	clean()
end)

test("/serene debug's line for the supplies runs", function()
	Carry({ JERKY, 5 })
	Login()
	wow.slash("/serene supply food")
	ns.SuppliesDebug()
	ok(said("food Tough Jerky"))
	clean()
end)

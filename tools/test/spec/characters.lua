-- Who you are, for what Serene keeps per character (Core.lua's ns.Me and ns.Who): on Forever a first name and a
-- surname, so two characters with the same first name keep their own bags, gold and bar memories. What was kept
-- under the first name alone becomes the first such character's to log in.

local ns = wow.load({ "Core.lua", "Items.lua", "Inventory.lua" })

local REALM = wow.player.realm

local function As(name, surname)
	wow.player.name, wow.player.surname = name, surname
end

test("without a surname: the name alone, as before", function()
	wow.login({})
	eq({ ns.Me() }, { REALM, "Tester" })
	eq(ns.Who(), REALM .. "-Tester")
end)

test("with a surname: both, so two Lindfords are two characters", function()
	As("Lindford", "Ashbeard")
	wow.login({})
	eq(ns.Who(), REALM .. "-Lindford Ashbeard")
	ns.Inventory.Mine().money = 10
	local saved = ns.db
	As("Lindford", "Whitlock")
	wow.login(saved)
	eq(ns.Who(), REALM .. "-Lindford Whitlock")
	local characters = ns.Inventory.Characters()
	ns.Inventory.Mine()
	eq(characters["Lindford Ashbeard"].money, 10, "Ashbeard's own")
	ok(characters["Lindford Whitlock"] ~= nil, "Whitlock's own")
	eq(characters.Lindford, nil)
end)

test("what was kept under the first name alone: the first to log in takes it, the next starts afresh", function()
	As("Lindford", "Ashbeard")
	local old = REALM .. "-Lindford"
	wow.login({ hintLast = { [old] = { ["7302"] = "mage armor" } }, barSetsBy = { [old] = { copy = {}, sets = { pvp = {} } } },
		inv = { [REALM] = { Lindford = { class = "HUNTER" } } }, gold = { [REALM] = { Lindford = { money = 5 } } } })
	local me = REALM .. "-Lindford Ashbeard"
	eq(ns.db.hintLast[me]["7302"], "mage armor")
	ok(ns.db.barSetsBy[me].sets.pvp ~= nil, "named bar sets kept")
	eq(ns.db.inv[REALM]["Lindford Ashbeard"].class, "HUNTER")
	eq(ns.db.gold[REALM]["Lindford Ashbeard"].money, 5)
	eq(ns.db.hintLast[old], nil)
	eq(ns.db.inv[REALM].Lindford, nil)
	eq(ns.db.gold[REALM].Lindford, nil)
	local saved = ns.db
	As("Lindford", "Whitlock")
	wow.login(saved)
	eq(ns.db.hintLast[REALM .. "-Lindford Whitlock"], nil, "nothing of Ashbeard's")
	eq(ns.db.inv[REALM]["Lindford Whitlock"], nil)
end)

test("a character's own entry is never replaced by the old one", function()
	As("Lindford", "Ashbeard")
	wow.login({ hintLast = { [REALM .. "-Lindford"] = { a = "old" }, [REALM .. "-Lindford Ashbeard"] = { a = "mine" } } })
	eq(ns.db.hintLast[REALM .. "-Lindford Ashbeard"].a, "mine")
	eq(ns.db.hintLast[REALM .. "-Lindford"], nil)
end)

test("the old copy of the bars isn't taken: a priest isn't told a hunter's spells left the bars", function()
	As("Lindford", "Whitlock")
	local old = REALM .. "-Lindford"
	wow.login({ barSetsBy = { [old] = { copy = { { kind = "spell", id = 2055 } }, armed = true,
		lost = { [7] = { kind = "spell", id = 14274 }, [31] = { kind = "spell", id = 1515 } }, sets = { heal = {} } } } })
	local mine = ns.db.barSetsBy[REALM .. "-Lindford Whitlock"]
	eq(mine.lost, nil)
	eq(mine.armed, nil)
	eq(next(mine.copy), nil, "taken again from the bars")
	ok(mine.sets.heal ~= nil, "the named sets kept")
end)

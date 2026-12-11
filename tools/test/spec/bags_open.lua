-- BagOpen.lua: opening every container of a kind, or every one, from the bags' Alt-right-click menu.

for _, name in ipairs({ "ContainerFrameCombinedBags" }) do _G[name]:Hide() end
for index = 1, NUM_CONTAINER_FRAMES do _G["ContainerFrame" .. index]:Hide() end
function OpenAllBags() ContainerFrameCombinedBags:Show() end
function CloseAllBags() ContainerFrameCombinedBags:Hide() end

local ns = wow.load()

wow.items[5523] = { name = "Small Barnacled Clam", quality = 1, stack = 10, sell = 1, classID = 15 }
wow.items[805] = { name = "Small Red Pouch", quality = 1, sell = 25, classID = 1 }
wow.items[4632] = { name = "Ornate Bronze Lockbox", quality = 1, sell = 10, classID = 15 }
wow.items[5503] = { name = "Clam Meat", quality = 1, stack = 20, sell = 1, classID = 7 }
wow.items[2589] = { name = "Linen Cloth", quality = 1, stack = 20, sell = 13, classID = 7, subclassID = 5 }

local CLAMS = { id = 5523, count = 3, loot = true, gives = { 5503 } }

-- (Alt-right-click on the cell of the backpack's slot)
local function Menu(slot)
	for index = 1, 64 do
		local button = rawget(_G, "SereneBagsItem" .. index)
		if button and button.sereneBag == 0 and button.sereneSlot == slot then
			ns.BagMenuHide()
			wow.alt = true
			button:_Fire("OnClick", "RightButton")
			wow.alt = nil
			return
		end
	end
	error("no cell for slot " .. slot)
end

local function Open(slot)
	wow.login(nil)
	wow.advance(1)
	OpenAllBags()
	wow.advance(0.2)
	Menu(slot)
end

-- The menu's rows that are shown, by their words.
local function Rows()
	local rows = {}
	for _, row in ipairs(SereneBagsMenu.rows) do
		if row:IsShown() then rows[row.text:GetText()] = row end
	end
	return rows
end

local function Pick(words)
	local row = Rows()[words]
	ok(row, "the row " .. words)
	row:GetScript("OnClick")(row)
end

local function Said(pattern)
	for _, line in ipairs(wow.printed) do
		if type(line) == "string" and line:find(pattern) then return line end
	end
end

local function Count(id)
	local total = 0
	for _, bag in pairs(wow.bags) do
		for slot = 1, bag.size or 0 do if bag[slot] and bag[slot].id == id then total = total + (bag[slot].count or 1) end end
	end
	return total
end

test("an item that opens: open all of these, and every container; one that doesn't: no such rows", function()
	wow.bags[0] = { size = 16, [1] = CLAMS, [2] = { id = 805, loot = true }, [3] = { id = 2589, count = 5 } }
	Open(1)
	local rows = Rows()
	ok(rows["Open all of these (3)"], "the clams")
	ok(rows["Open every container (4)"], "and the pouch")
	Menu(3)
	rows = Rows()
	no(rows["Open every container (4)"], "linen opens nothing")
	clean()
end)

test("open all of these: one after another, each loot taken, then one line", function()
	wow.bags[0] = { size = 16, [1] = CLAMS, [2] = { id = 805, loot = true } }
	Open(1)
	Pick("Open all of these (3)")
	wow.advance(6, 0.05)
	eq(Count(5523), 0, "every clam opened")
	eq(Count(5503), 3, "their meat in the bags")
	eq(Count(805), 1, "the pouch left alone")
	ok(Said("opened |c.-Small Barnacled Clam.- ×3"), "said with its link")
	clean()
end)

test("every container, the game's auto loot off: the loot taken here", function()
	wow.autoLoot = false
	wow.bags[0] = { size = 16, [1] = CLAMS, [2] = { id = 805, loot = true, gives = { 2589 } } }
	Open(1)
	Pick("Open every container (4)")
	wow.advance(6, 0.05)
	eq(Count(5523) + Count(805), 0, "all four opened")
	eq(Count(5503), 3)
	eq(Count(2589), 1)
	ok(Said("opened 4 containers"))
	clean()
end)

test("a locked lockbox is passed over", function()
	wow.bags[0] = { size = 16, [1] = CLAMS, [2] = { id = 4632, loot = true } }
	wow.tooltipData["bag:0:2"] = { lines = { { leftText = "Ornate Bronze Lockbox" }, { leftText = LOCKED } } }
	Open(1)
	no(Rows()["Open every container (4)"], "not counted")
	clean()
end)

test("the bags fill: it stops, the loot window open on what didn't fit, and says how far it got", function()
	wow.bags[0] = { size = 3, [1] = { id = 5523, count = 4, loot = true, gives = { 5503, 2589 } } }
	Open(1)
	Pick("Open all of these (4)")
	wow.advance(6, 0.05)
	eq(Count(5523), 2, "two opened")
	ok(wow.lootWindow and wow.lootWindow[1], "the loot window still open")
	ok(Said("opened 2 of 4, bags full"))
	clean()
end)

test("a fight starts: it stops", function()
	wow.bags[0] = { size = 16, [1] = CLAMS }
	Open(1)
	Pick("Open all of these (3)")
	wow.advance(0.1, 0.05)
	wow.fight(true)
	wow.advance(6, 0.05)
	eq(Count(5523), 2, "the one under way only")
	ok(Said("opened 1 of 3, a fight began"))
	clean()
end)

test("one that doesn't open: it stops and says so", function()
	wow.bags[0] = { size = 16, [1] = CLAMS }
	wow.lootRefused = true
	Open(1)
	Pick("Open all of these (3)")
	wow.advance(4, 0.1)
	ok(Said("opened 0 of 3, one didn't open"))
	eq(#wow.used, 1, "tried once")
	clean()
end)

test("while opening, the menu offers to stop", function()
	wow.bags[0] = { size = 16, [1] = CLAMS }
	wow.lootRefused = true
	Open(1)
	Pick("Open all of these (3)")
	Menu(1)
	Pick("Stop opening (0 of 3)")
	ok(Said("opened 0 of 3, stopped"))
	clean()
end)

test("the game's Internal Bag Error: tried again a moment later; again and again: it stops and says so", function()
	wow.bags[0] = { size = 16, [1] = CLAMS }
	wow.bagErrors = 1
	Open(1)
	Pick("Open all of these (3)")
	wow.advance(6, 0.05)
	eq(Count(5523), 0, "every clam opened, the refused one too")
	ok(Said("opened |c.-Small Barnacled Clam.- ×3"))
	wow.printed = {}
	wow.bags[0] = { size = 16, [1] = { id = 5523, count = 3, loot = true, gives = { 5503 } } }
	wow.bagErrors = 10
	Menu(1)
	Pick("Open all of these (3)")
	wow.advance(6, 0.05)
	ok(Said("opened 0 of 3, the game said: Internal Bag Error"))
	clean()
end)

test("/serene debug: the last run's steps", function()
	wow.bags[0] = { size = 16, [1] = CLAMS }
	Open(1)
	Pick("Open all of these (3)")
	wow.advance(6, 0.05)
	ns.BagOpenDebug()
	ok(Said("use 0:1, 3 of item 5523"))
	ok(Said("loot closed"))
	ok(Said("stop: done, opened 3"))
	clean()
end)

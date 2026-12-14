-- Vendor.lua and Stacks.lua: the junk sold and the repair at every merchant, every stack of an item sold from the
-- bags' menu, Serene's merchant window, a full stack bought with Alt-click.

local ns = wow.load()
dofile(wow.root .. "/tools/test/spec/lib/items.lua")
-- (the quest item as a grey that sells: a quest's grey must never go to the merchant)
wow.items[745] = { name = "Marshal McBride's Documents", quality = 0, sell = 4, classID = 12 }

-- (the game's guild repair: allowed, no limit; what it repaired leaves nothing to pay)
local guildBank = false
CanGuildBankRepair = function() return guildBank end
GetGuildBankWithdrawMoney = function() return -1 end
RepairAllItems = function(guild)
	wow.repaired = guild and "guild" or "gold"
	wow.merchant.repairCost = 0
end

local function Junk()
	wow.bags[0] = { size = 16, [1] = { id = 4865, count = 3 }, [2] = { id = 2589, count = 5 }, [3] = { id = 4757 },
		[4] = { id = 2934, count = 2 }, [5] = { id = 745, quest = true } }
	wow.bags[1] = { size = 4, [2] = { id = 5373 } }
end

local function Login(saved)
	wow.login(saved)
	wow.advance(0.5)
end

local function Visit()
	wow.merchant.open = true
	wow.fire("MERCHANT_SHOW")
	wow.advance(3)
end

local function Sold()
	local list = {}
	for _, used in ipairs(wow.used or {}) do list[#list + 1] = used[1] .. ":" .. used[2] end
	return list
end

test("at a merchant: never a grey that sells for nothing, a quest's grey, a locked one", function()
	wow.bags[0] = { size = 8, [1] = { id = 2934, count = 2 }, [2] = { id = 745, quest = true },
		[3] = { id = 4865, locked = true } }
	Login()
	Visit()
	eq(Sold(), {})
	no(said("sold"), "nothing said")
	clean()
end)

test("at a merchant: exactly the bags' Junk section sold (pins count both ways)", function()
	Junk()
	Login()
	ns.db.bagPins = { [4865] = "Other", [159] = "Junk", [2589] = "Junk" }
	local shown = {}
	for _, bag in ipairs(ns.Items.Bags()) do
		for slot = 1, ns.Items.NumSlots(bag) do
			local e = ns.Items.Slot(bag, slot)
			if e and not e.noValue and not e.locked and ns.Items.IsJunk(e) and ns.Items.SellPrice(e.link) > 0 then
				shown[#shown + 1] = bag .. ":" .. slot
			end
		end
	end
	Visit()
	eq(Sold(), { "0:2", "0:3", "1:2" }, "the pinned grey kept, the cloth pinned to Junk sold")
	eq(Sold(), shown, "what the bags show under Junk, and only that")
	clean()
end)

test("at a merchant: the junk sold one by one, then a line says for how much", function()
	Junk()
	Login()
	Visit()
	eq(Sold(), { "0:1", "0:3", "1:2" })
	ok(said("sold 5 junk for"), "a line: sold 5 junk")
	ok(said("sold 5 junk for 20c"), "worth 20c")
	clean()
end)

-- The bags' Alt-right-click menu's rows of Vendor.lua for the item in that bag, by their words.
local function SellRows(id, bag)
	local rows = {}
	for _, row in ipairs(ns.VendorRows(id, bag)) do rows[row.text] = row end
	return rows
end

local function Linen()
	wow.bags[0] = { size = 16, [1] = { id = 2589, count = 5 }, [2] = { id = 159, count = 3 } }
	wow.bags[1] = { size = 4, [3] = { id = 2589, count = 2 }, [4] = { id = 2589, count = 4, locked = true } }
end

test("at a merchant, the bags' menu: sell all of these, every stack in the bags, then one line", function()
	Linen()
	Login()
	Visit()
	local row = SellRows(2589, 1)["Sell all of these (7)"]
	ok(row, "the row, counting every stack but the locked one")
	row.action()
	wow.advance(1)
	eq(Sold(), { "0:1", "1:3" }, "each stack, not the water, not the locked one")
	ok(said("sold 7 |c.-Linen Cloth.- for 91c"), "a line with its link and worth")
	clean()
end)

test("no selling row away from a merchant, for the bank's, for what sells for nothing, while selling", function()
	Linen()
	wow.bags[0][3] = { id = 2934, count = 2 }
	Login()
	eq(ns.VendorRows(2589, 0), {}, "no merchant")
	Visit()
	eq(ns.VendorRows(2589, BANK_CONTAINER), {}, "the bank's")
	eq(ns.VendorRows(2589, nil), {}, "another character's")
	eq(ns.VendorRows(2934, 0), {}, "sells for nothing")
	SellRows(2589, 0)["Sell all of these (7)"].action()
	eq(ns.VendorRows(159, 0), {}, "while selling")
	wow.advance(1)
	ok(SellRows(159, 0)["Sell all of these (3)"], "once done")
	clean()
end)

test("sell all of these in a fight: nothing sold, said", function()
	Linen()
	Login()
	Visit()
	local row = SellRows(2589, 0)["Sell all of these (7)"]
	wow.fight(true)
	row.action()
	wow.advance(1)
	eq(Sold(), {})
	ok(said("not in a fight"))
	wow.fight(false)
	clean()
end)

test("at a merchant: then everything repaired with your gold", function()
	Junk()
	wow.merchant.repair, wow.merchant.repairCost = true, 1234
	Login()
	Visit()
	eq(wow.repaired, "gold")
	ok(said("repaired for 12s 34c"))
	clean()
end)

test("at a merchant: the guild's money first, when chosen and allowed", function()
	wow.merchant.repair, wow.merchant.repairCost = true, 1234
	guildBank = true
	Login({ repairGuild = true })
	Visit()
	wow.advance(2)
	eq(wow.repaired, "guild")
	ok(said("repaired for 12s 34c %(the guild's money%)"))
	clean()
end)

test("at a merchant: the guild's money not chosen, your gold", function()
	wow.merchant.repair, wow.merchant.repairCost = true, 1234
	guildBank = true
	Login()
	Visit()
	eq(wow.repaired, "gold")
end)

test("at a merchant: not enough money to repair, said and nothing done", function()
	wow.merchant.repair, wow.merchant.repairCost = true, 50000
	wow.money = 100
	Login()
	Visit()
	eq(wow.repaired, nil)
	ok(said("not enough money to repair"))
	clean()
end)

test("a merchant who can't repair: nothing tried", function()
	wow.merchant.repair, wow.merchant.repairCost = false, 1234
	Login()
	Visit()
	eq(wow.repaired, nil)
end)

test("junk and repairs switched off: nothing done", function()
	Junk()
	wow.merchant.repair, wow.merchant.repairCost = true, 1234
	Login({ sellJunk = false, autoRepair = false })
	Visit()
	eq(Sold(), {})
	eq(wow.repaired, nil)
	clean()
end)

test("only the junk off: still repaired", function()
	Junk()
	wow.merchant.repair, wow.merchant.repairCost = true, 1234
	Login({ sellJunk = false })
	Visit()
	eq(Sold(), {})
	eq(wow.repaired, "gold")
end)

test("Shift held while the merchant opens: nothing done by itself", function()
	Junk()
	wow.merchant.repair, wow.merchant.repairCost = true, 1234
	Login()
	wow.shift = true
	Visit()
	eq(Sold(), {})
	eq(wow.repaired, nil)
end)

test("in a fight: nothing sold (the repair still done)", function()
	Junk()
	wow.merchant.repair, wow.merchant.repairCost = true, 1234
	Login()
	wow.combat = true
	Visit()
	eq(Sold(), {})
	eq(wow.repaired, "gold")
	clean()
end)

test("the merchant gone in the middle: the selling stops", function()
	Junk()
	Login()
	wow.fire("MERCHANT_SHOW")
	wow.advance(0.2) -- (the first sold)
	wow.fire("MERCHANT_CLOSED")
	wow.advance(3)
	ok(#Sold() < 3, "not all sold after the merchant left (" .. #Sold() .. ")")
	clean()
end)

test("a slot changed while selling: what is there now isn't sold", function()
	Junk()
	Login()
	wow.fire("MERCHANT_SHOW")
	wow.advance(0.05)
	wow.bags[1][2] = { id = 2589, count = 5 } -- (the grey moved away, cloth put there)
	wow.advance(3)
	eq(Sold(), { "0:1", "0:3" })
	clean()
end)

-- Serene's merchant window -------------------------------------------------------------------------------------------

local function Texts()
	local list = {}
	for _, f in ipairs(wow.frames) do
		if f:GetObjectType() == "FontString" and f:IsVisible() then
			local text = f:GetText()
			if type(text) == "string" and text ~= "" then list[#list + 1] = text end
		end
	end
	return list
end

local function Shows(pattern)
	for _, text in ipairs(Texts()) do if text:find(pattern) then return text end end
end

local function Goods()
	wow.merchant.items = {
		{ id = 159, price = 25, stack = 1, numAvailable = -1 },
		{ id = 2512, price = 10, stack = 200, numAvailable = -1 },
		{ id = 2488, price = 2000, stack = 1, numAvailable = 2 },
	}
end

test("the merchant's goods in Serene's window, the game's out of sight", function()
	Goods()
	Login()
	Visit()
	ok(SereneMerchant and SereneMerchant:IsShown(), "Serene's window open")
	eq(MerchantFrame:GetAlpha(), 0, "the game's window unseen")
	ok(Shows("Refreshing Spring Water"), "water listed")
	ok(Shows("Rough Arrow"), "arrows listed")
	ok(Shows("Gladius"), "the sword listed")
	ok(Shows("2 left"), "how many he has left")
	clean()
end)

test("the window closes with the visit, the game's back in its place", function()
	Goods()
	Login()
	MerchantFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
	Visit()
	wow.fire("MERCHANT_CLOSED")
	wow.advance(0.5)
	no(SereneMerchant:IsShown())
	-- (Serene leaves it out of sight until the next OnShow decides; asking the window back gives the old place)
	ns.db.merchant = false
	ns.Refresh()
	local point, _, _, x, y = MerchantFrame:GetPoint(1)
	eq({ point, x, y }, { "TOPLEFT", 16, -116 })
	eq(MerchantFrame:GetAlpha(), 1)
	clean()
end)

-- (the game's panel layout: a window listed in UIPanelWindows takes a place beside the others by its "area")
UIPanelWindows = { MerchantFrame = { area = "left", pushable = 0 } }
SetUIPanelAttribute = function(frame, name, value)
	frame:SetAttribute("UIPanelLayout-defined", true)
	frame:SetAttribute("UIPanelLayout-" .. name, value)
end

test("the game's window takes no place in the game's layout (others don't make room for it)", function()
	Goods()
	Login()
	eq(MerchantFrame:GetAttribute("UIPanelLayout-defined"), true)
	eq(MerchantFrame:GetAttribute("UIPanelLayout-area"), nil)
	clean()
end)

test("merchant window switched off during a visit: the game's window back in the layout once it closes", function()
	Goods()
	Login()
	Visit()
	MerchantFrame:Show()
	ns.db.merchant = false
	ns.Refresh()
	eq(MerchantFrame:GetAttribute("UIPanelLayout-area"), nil, "not while the layout doesn't know it")
	MerchantFrame:Hide()
	wow.advance(0.1)
	eq(MerchantFrame:GetAttribute("UIPanelLayout-area"), "left")
	clean()
end)

test("merchant window off: the game's window stays, the junk still sold", function()
	Goods()
	Junk()
	Login({ merchant = false })
	Visit()
	ok(not rawget(_G, "SereneMerchant") or not SereneMerchant:IsShown())
	eq(MerchantFrame:GetAlpha(), 1)
	eq(#Sold(), 3)
	clean()
end)

test("why you can't use it, in a few words (the tooltip's red line)", function()
	wow.merchant.items = { { id = 2488, price = 2000, stack = 1, usable = false } }
	wow.tooltipData["merchant:1"] = { lines = {
		{ leftText = "Gladius" },
		{ leftText = "Requires Level 40", leftColor = { r = 1, g = 0.13, b = 0.13 } } } }
	Login()
	Visit()
	ok(Shows("level 40"), "the reason shortened to 'level 40'")
	clean()
end)

local REASONS = {
	{ "Requires Level 40", "level 40" },
	{ "Requires Tailoring (150)", "Tailoring 150" },
	{ "Requires Stormwind - Honored", "Stormwind honored" },
	{ "Classes: Mage, Priest", "Mage, Priest" },
	{ "Requires Blacksmithing", "Blacksmithing" },
	{ "Some other red line", "Some other red line" },
}
test("each kind of 'Requires...' line shortened", function()
	for _, case in ipairs(REASONS) do
		wow.merchant.items = { { id = 2488, price = 2000, stack = 1, usable = false } }
		wow.tooltipData["merchant:1"] = { lines = { { leftText = "Gladius" },
			{ leftText = case[1], leftColor = { r = 1, g = 0.13, b = 0.13 } } } }
		Login()
		Visit()
		ok(Shows(case[2]:gsub("[%-%(%)]", "%%%0")), case[1] .. " -> " .. case[2])
		wow.fire("MERCHANT_CLOSED")
		wow.advance(0.5)
		wow.loggedIn = false
	end
end)

test("a recipe you know: 'known'", function()
	wow.merchant.items = { { id = 5578, price = 400, stack = 1 } }
	wow.tooltipData["merchant:1"] = { lines = { { leftText = "Recipe: Rage Potion" }, { leftText = "Already known" } } }
	Login()
	Visit()
	ok(Shows("known"))
	clean()
end)

test("usable only: what you can't use hidden", function()
	wow.merchant.items = { { id = 2488, price = 2000, stack = 1, usable = false }, { id = 159, price = 25, stack = 1 } }
	wow.tooltipData["merchant:1"] = { lines = { { leftText = "Gladius" },
		{ leftText = "Requires Level 40", leftColor = { r = 1, g = 0.13, b = 0.13 } } } }
	Login({ merchantUsable = true })
	Visit()
	no(Shows("Gladius"), "the sword hidden")
	ok(Shows("Refreshing Spring Water"))
	clean()
end)

-- A full stack (Stacks.lua) ------------------------------------------------------------------------------------------

local function Bought()
	local list = {}
	for _, b in ipairs(wow.bought or {}) do list[#list + 1] = b[2] or 1 end
	return list
end

test("Alt-click: one full stack bought", function()
	wow.merchant.items = { { id = 159, price = 25, stack = 1 } }
	Login()
	Visit()
	ns.MerchantBuyStack(1)
	eq(Bought(), { 20 })
end)

test("Alt-click: fewer when you can't pay for a stack, said so", function()
	wow.merchant.items = { { id = 159, price = 25, stack = 1 } }
	wow.money = 110
	Login()
	Visit()
	ns.MerchantBuyStack(1)
	eq(Bought(), { 4 })
	ok(said("4 bought %(all you can pay for%)"))
end)

test("Alt-click: fewer when he has fewer", function()
	wow.merchant.items = { { id = 159, price = 25, stack = 1, numAvailable = 3 } }
	Login()
	Visit()
	ns.MerchantBuyStack(1)
	eq(Bought(), { 3 })
	ok(said("all the merchant has"))
end)

test("Alt-click: sold in lots of 5: whole lots only", function()
	wow.merchant.items = { { id = 1179, price = 100, stack = 5 } }
	wow.money = 250 -- (100 a lot of 5: 12 milk paid for, two whole lots)
	Login()
	Visit()
	ns.MerchantBuyStack(1)
	eq(Bought(), { 10 })
end)

test("Alt-click: bought in parts when he sells fewer at once", function()
	wow.merchant.items = { { id = 159, price = 25, stack = 1 } }
	GetMerchantItemMaxStack = function() return 5 end
	Login()
	Visit()
	ns.MerchantBuyStack(1)
	eq(Bought(), { 5, 5, 5, 5 })
end)

test("Alt-click: an expensive stack asked first", function()
	wow.merchant.items = { { id = 159, price = 100000, stack = 1 } }
	wow.money = 100000000
	Login()
	Visit()
	ns.MerchantBuyStack(1)
	eq(Bought(), {})
	eq(wow.popup and wow.popup.which, "SERENE_MERCHANT_STACK")
	StaticPopupDialogs.SERENE_MERCHANT_STACK.OnAccept(nil, wow.popup.data)
	eq(Bought(), { 20 })
end)

test("Alt-click: nothing for gear (stacks of one) or with no money", function()
	wow.merchant.items = { { id = 2488, price = 2000, stack = 1 }, { id = 159, price = 25, stack = 1 } }
	wow.money = 10
	Login()
	Visit()
	ns.MerchantBuyStack(1)
	ns.MerchantBuyStack(2)
	eq(Bought(), {})
	ok(said("not enough money for one more"))
end)

test("Alt-click: the full-stack switch off, nothing bought", function()
	wow.merchant.items = { { id = 159, price = 25, stack = 1 } }
	Login({ buyStacks = false })
	Visit()
	ns.MerchantBuyStack(1)
	eq(Bought(), {})
end)

test("Alt-click on the game's merchant buttons: a stack on the buy tab, nothing on buyback", function()
	wow.merchant.items = { { id = 159, price = 25, stack = 1 } }
	Login()
	Visit()
	local button = MerchantItem1ItemButton
	button:SetID(1)
	wow.alt = true
	button:_Fire("OnClick", "LeftButton")
	eq(Bought(), { 20 }, "the buy tab")
	MerchantFrame.selectedTab = 2
	button:_Fire("OnClick", "LeftButton")
	eq(Bought(), { 20 }, "buyback: the button buys back, nothing more here")
	wow.alt = nil
end)

test("paid with tokens or items: no stack, the game's own buying stays", function()
	wow.merchant.items = { { id = 159, price = 0, stack = 1, extended = true } }
	Login()
	Visit()
	ns.MerchantBuyStack(1)
	eq(Bought(), {})
end)

test("an expensive stack, the merchant's goods changed before the answer: nothing bought", function()
	wow.merchant.items = { { id = 159, price = 100000, stack = 1 } }
	wow.money = 100000000
	Login()
	Visit()
	ns.MerchantBuyStack(1)
	wow.merchant.items = { { id = 2512, price = 100000, stack = 1 } }
	StaticPopupDialogs.SERENE_MERCHANT_STACK.OnAccept(nil, wow.popup.data)
	eq(Bought(), {})
end)

test("the how-many popup: a Stack button for a merchant's item, buying a stack; none for the bags' split", function()
	wow.merchant.items = { { id = 159, price = 25, stack = 1 } }
	Login()
	Visit()
	MerchantItem1ItemButton:SetID(1)
	StackSplitFrame:Hide()
	StackSplitFrame.owner = MerchantItem1ItemButton
	StackSplitFrame:Show()
	ok(SereneStackSplitStackButton:IsShown(), "a merchant's item")
	SereneStackSplitStackButton:GetScript("OnClick")(SereneStackSplitStackButton)
	eq(Bought(), { 20 }, "a stack bought")
	no(StackSplitFrame:IsShown(), "the popup closed")
	-- (a bag's item button: its ID is its slot, which a merchant's index could be mistaken for)
	local bagItem = CreateFrame("Button", "ContainerFrame1Item1", UIParent)
	bagItem:SetID(1)
	StackSplitFrame.owner = bagItem
	StackSplitFrame:Show()
	no(SereneStackSplitStackButton:IsShown(), "the bags' split")
	clean()
end)

-- The quiver filled ---------------------------------------------------------------------------------------------------

wow.items[2516] = { name = "Light Shot", quality = 1, stack = 200, sell = 1, classID = 6, subclassID = 3, family = 2 }
wow.items[2512].family = 1

local function Quiver()
	wow.equipped = { [0] = { id = 2512 } }
	wow.bags[0] = { size = 16 }
	wow.bags[1] = { size = 4, family = 1, [1] = { id = 2512, count = 50 } }
end

local function AmmoWord()
	local word = SereneMerchant.ammo
	return word:IsShown() and word.text:GetText() or nil
end

local function FillIt() SereneMerchant.ammo:GetScript("OnClick")(SereneMerchant.ammo, "LeftButton") end

test("the quiver filled: as much as it still takes, in whole lots, bought in parts", function()
	Goods()
	Quiver() -- (3 free slots of 200, and 150 more on the stack of 50: 750, so three lots of 200)
	Login()
	Visit()
	ok(AmmoWord() and AmmoWord():find("^fill quiver 30c"), "the word with its price (got " .. tostring(AmmoWord()) .. ")")
	FillIt()
	eq(Bought(), { 200, 200, 200 })
	no(AmmoWord(), "away until the bags have it")
	clean()
end)

test("the quiver filled: never into the ordinary bags; a full quiver, no word", function()
	Goods()
	Quiver()
	wow.bags[1] = { size = 2, family = 1, [1] = { id = 2512, count = 200 }, [2] = { id = 2512, count = 200 } }
	Login()
	Visit()
	no(AmmoWord())
	clean()
end)

test("the quiver filled: not for ammo he doesn't sell", function()
	Goods()
	Quiver()
	wow.equipped = { [0] = { id = 2516 } }
	Login()
	Visit()
	no(AmmoWord(), "bullets he doesn't sell")
	clean()
end)

test("the quiver filled: the ammo slot not read, the ammo the quiver holds; none there, no word", function()
	Goods()
	Quiver()
	wow.equipped = {}
	Login()
	Visit()
	ok(AmmoWord() and AmmoWord():find("^fill quiver"), "the quiver's arrows (got " .. tostring(AmmoWord()) .. ")")
	wow.bags[1] = { size = 4, family = 1 }
	wow.fire("BAG_UPDATE_DELAYED")
	wow.advance(0.1)
	no(AmmoWord(), "nothing shot, nothing in the quiver")
	clean()
end)

test("the quiver filled: the debug line says what it found", function()
	Goods()
	Quiver()
	Login()
	Visit()
	ns.VendorDebug()
	ok(said("Rough Arrow %(from the slot%)"), "the ammo and where from")
	ok(said("would buy 600"), "what it would buy")
	clean()
end)

test("the quiver filled: bullets go in a pouch, not a quiver", function()
	wow.merchant.items = { { id = 2516, price = 10, stack = 200, numAvailable = -1 } }
	wow.equipped = { [0] = { id = 2516 } }
	wow.bags[1] = { size = 4, family = 1 }
	wow.bags[2] = { size = 2, family = 2 }
	Login()
	Visit()
	ok(AmmoWord() and AmmoWord():find("^fill pouch"), "the pouch (got " .. tostring(AmmoWord()) .. ")")
	FillIt()
	eq(Bought(), { 200, 200 })
	clean()
end)

test("the quiver filled: fewer when you can't pay for all, said so", function()
	Goods()
	Quiver()
	wow.money = 25
	Login()
	Visit()
	FillIt()
	eq(Bought(), { 200, 200 })
	ok(said("400 bought %(all you can pay for%)"))
	clean()
end)

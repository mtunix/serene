-- The items the specs carry, as the client describes them (dofile'd at a spec's top, after wow.lua): every one is put
-- into wow.items. A spec that needs one different changes it after the dofile (the top level runs again for each test).
--
-- quality: 0 grey, 1 white, 2 green. classID: 0 consumable, 1 container, 2 weapon, 4 armour, 6 projectile, 7 trade
-- goods (subclassID 5 cloth, 11 other), 9 recipe, 12 quest, 13 key, 15 miscellaneous. sell in copper, per item.

local ITEMS = {
	[2589] = { name = "Linen Cloth", quality = 1, stack = 20, sell = 13, classID = 7, subclassID = 5 },
	[2592] = { name = "Wool Cloth", quality = 1, stack = 20, sell = 33, classID = 7, subclassID = 5 },
	[3371] = { name = "Empty Vial", quality = 1, stack = 20, sell = 1, classID = 7, subclassID = 11 },
	[5503] = { name = "Clam Meat", quality = 1, stack = 20, sell = 1, classID = 7 },
	[4865] = { name = "Ruined Pelt", quality = 0, stack = 10, sell = 5, classID = 15 },
	[2934] = { name = "Ruined Leather Scraps", quality = 0, stack = 10, sell = 0, classID = 15 },
	[4757] = { name = "Cracked Egg Shells", quality = 0, stack = 10, sell = 3, classID = 15 },
	[5373] = { name = "Lucky Charm", quality = 0, sell = 2, classID = 15 }, -- (a grey with no stack)
	[25] = { name = "Worn Shortsword", quality = 1, sell = 7, classID = 2, equipLoc = "INVTYPE_WEAPONMAINHAND" },
	[2488] = { name = "Gladius", quality = 1, sell = 100, classID = 2, equipLoc = "INVTYPE_WEAPONMAINHAND" },
	[15] = { name = "Shiny Blade", quality = 2, sell = 70, classID = 2, equipLoc = "INVTYPE_WEAPONMAINHAND" },
	[2575] = { name = "Red Linen Shirt", quality = 1, sell = 2, classID = 4, equipLoc = "INVTYPE_BODY" },
	[159] = { name = "Refreshing Spring Water", quality = 1, stack = 20, sell = 1, classID = 0 },
	[1179] = { name = "Ice Cold Milk", quality = 1, stack = 20, sell = 1, classID = 0 },
	[2512] = { name = "Rough Arrow", quality = 1, stack = 200, sell = 1, classID = 6 },
	[5571] = { name = "Small Black Pouch", quality = 1, sell = 1, classID = 1, equipLoc = "INVTYPE_BAG" },
	[805] = { name = "Small Red Pouch", quality = 1, sell = 25, classID = 1 },
	[5523] = { name = "Small Barnacled Clam", quality = 1, stack = 10, sell = 1, classID = 15 },
	[4632] = { name = "Ornate Bronze Lockbox", quality = 1, sell = 10, classID = 15 },
	[5578] = { name = "Recipe: Rage Potion", quality = 1, sell = 100, classID = 9 },
	[745] = { name = "Marshal McBride's Documents", quality = 1, classID = 12 },
	[5396] = { name = "Key to Searing Gorge", quality = 1, classID = 13 },
	[6948] = { name = "Hearthstone", quality = 1, classID = 15 },
}

for id, item in pairs(ITEMS) do wow.items[id] = item end

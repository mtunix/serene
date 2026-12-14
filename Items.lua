local _, ns = ...
local Safe, Clean = ns.Safe, ns.Clean

-- Items in your bags, read and sorted in one place for Bags.lua (the windows, "make room"), Vendor.lua (the junk
-- sold, the merchant's window), Stacks.lua and Tooltip.lua (prices); and the marks you give items there (a section,
-- your own sections, kept from "make room"). Nothing here moves an item.
--   ns.Items.Bags(), NumSlots(bag)    your bags' ids (with the reagent bag and the keyring, where the game has them)
--   BankBags(), BankTabs()            the bank's containers (its tabs, or its own slots and bags); its tabs
--   FreeSlots(bag)                    the room left in a bag, and its family (what kind of bag it is)
--   Kind(bag, family)                 what kind of room a bag holds: nil for any item, else a word ("quiver"...)
--   Room()                            your bags' room for any item: free, total; and each special bag's own
--   Slot(bag, slot)                   what is in a slot: { bag, slot, link, id, icon, count, quality, locked,
--                                     quest, noValue }, or nil
--   Describe(entry)                   its class, equip slot, name, whether its stacks merge
--   Section(entry)                    the bags' section it is shown in ("Junk", "Quest", one of your own...)
--   IsJunk(entry)                     shown in Junk: what the merchant's window sells as junk. One rule for both,
--                                     so what you see under Junk is what is sold, and only that.
--   Sort(entries)                     the entries as the bags show them: cells (stacks together) in sections, in
--                                     the bags' order: { { name, cells, custom } }
--   Pin(id, name), Pinned(id)         an item given a section (nil: back to its own), and the one it was given
--   Own(), IsCustom(name)             your own sections, in their order; whether a name is one of them
--   AddSection(name), RemoveSection(name)  one of your own made, or gone with every item given it
--   Keep(id, on), Kept(id)            an item "make room" never suggests deleting
--   IdOf(link), SellPrice(item)
--   Coins(copper, red, short)         money with the game's coin icons (red: what you can't pay; short: a word on a
--                                     band, the gold alone once there is gold, with its silver)

local Items = {}
ns.Items = Items

-- The bags' own sections, in their order.
Items.SECTIONS = { "Equipment", "Consumables", "Quest", "Trade goods", "Ammo", "Keys", "Other", "Junk" }
local IS_SECTION = {}
for _, name in ipairs(Items.SECTIONS) do IS_SECTION[name] = true end
-- (the game's item classes: 0 consumable, 1 container, 2 weapon, 3 gem, 4 armour, 5 reagent, 6 projectile,
-- 7 trade goods, 9 recipe, 11 quiver, 12 quest, 13 key, 15 miscellaneous)
local BY_CLASS = { [0] = "Consumables", [2] = "Equipment", [3] = "Trade goods", [4] = "Equipment", [5] = "Trade goods",
	[6] = "Ammo", [7] = "Trade goods", [9] = "Trade goods", [12] = "Quest", [13] = "Keys" }
local RED_TEXT = "|cffdb6b61" -- what you can't pay: a quiet red
-- (a special bag's kind, by a bit of its family: walked with pairs, so with several bits set, any one of them)
local FAMILY = { [1] = "quiver", [2] = "ammo", [4] = "soul", [8] = "leather", [16] = "inscription", [32] = "herbs",
	[64] = "enchanting", [128] = "engineering", [256] = "keys", [512] = "gems", [1024] = "mining" }

local Container = C_Container or {}
local Instant = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
local ItemInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo

Items.KEYRING = rawget(_G, "KEYRING_CONTAINER")
Items.REAGENT_BAG = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag

function Items.IdOf(link)
	return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

-- The bags ------------------------------------------------------------------------------------------------------------

function Items.Bags()
	local list = {}
	for bag = 0, (NUM_BAG_SLOTS or 4) do list[#list + 1] = bag end
	if Items.REAGENT_BAG then list[#list + 1] = Items.REAGENT_BAG end
	if Items.KEYRING then list[#list + 1] = Items.KEYRING end
	return list
end

-- One of the bags you carry, not the keyring (not the bank's, nor nil for another character's).
function Items.Carried(bag)
	if bag == nil or bag == Items.KEYRING then return false end
	for _, each in ipairs(Items.Bags()) do
		if each == bag then return true end
	end
	return false
end

function Items.NumSlots(bag)
	return Clean(Safe(Container.GetContainerNumSlots or _G.GetContainerNumSlots, bag)) or 0
end

function Items.FreeSlots(bag)
	local free, family = Safe(Container.GetContainerNumFreeSlots or _G.GetContainerNumFreeSlots, bag)
	return Clean(free) or 0, Clean(family) or 0
end

-- What kind of room a bag holds: nil for any item, else a short word ("reagents", "quiver"...). family: the bag's,
-- read when not given.
function Items.Kind(bag, family)
	if bag == Items.KEYRING then return "keys" end
	if Items.REAGENT_BAG and bag == Items.REAGENT_BAG then return "reagents" end
	if family == nil then family = select(2, Items.FreeSlots(bag)) end
	if not family or family == 0 then return nil end
	for bit_, word in pairs(FAMILY) do
		if bit and bit.band and bit.band(family, bit_) ~= 0 then return word end
	end
	return "special"
end

-- Your bags' room: free and total slots in the ordinary bags (room for any item), and the special bags (a quiver, a
-- soul bag...) each on its own: { bag, free, total }.
function Items.Room()
	local free, total, special = 0, 0, {}
	for bag = 0, (NUM_BAG_SLOTS or 4) do
		local slots = Items.NumSlots(bag)
		if slots > 0 then
			local open, family = Items.FreeSlots(bag)
			if not Items.Kind(bag, family) then
				free, total = free + open, total + slots
			else
				special[#special + 1] = { bag = bag, free = open, total = slots }
			end
		end
	end
	return free, total, special
end

-- Your character's bank tabs: { id, name }, in order.
function Items.BankTabs()
	local types = Enum and Enum.BankType
	local tabs = types and C_Bank and C_Bank.FetchPurchasedBankTabData and Safe(C_Bank.FetchPurchasedBankTabData, types.Character)
	local list = {}
	for _, tab in ipairs(type(tabs) == "table" and tabs or {}) do
		local id = Clean(tab.ID)
		if id then list[#list + 1] = { id = id, name = Clean(tab.name) } end
	end
	return list
end

-- Every container of the bank: your character's tabs; a bank of the older kind: its own slots and its bags.
function Items.BankBags()
	local list = {}
	for _, tab in ipairs(Items.BankTabs()) do list[#list + 1] = tab.id end
	if not list[1] then
		list[1] = BANK_CONTAINER or -1
		local first = Enum and Enum.BagIndex and Enum.BagIndex.BankBag_1 or (NUM_BAG_SLOTS or 4) + 1
		for bag = first, first + (NUM_BANKBAGSLOTS or 7) - 1 do list[#list + 1] = bag end
	end
	return list
end

function Items.Slot(bag, slot)
	local entry
	if Container.GetContainerItemInfo then
		local info = Safe(Container.GetContainerItemInfo, bag, slot)
		if type(info) ~= "table" then return nil end
		entry = { link = Clean(info.hyperlink), icon = Clean(info.iconFileID), count = Clean(info.stackCount),
			quality = Clean(info.quality), locked = Clean(info.isLocked), id = Clean(info.itemID),
			noValue = Clean(info.hasNoValue), loot = Clean(info.hasLoot) }
	elseif _G.GetContainerItemInfo then
		local icon, count, locked, quality, _, _, link, _, noValue, id = Safe(_G.GetContainerItemInfo, bag, slot)
		entry = { link = Clean(link), icon = Clean(icon), count = Clean(count), quality = Clean(quality),
			locked = Clean(locked), id = Clean(id), noValue = Clean(noValue) }
	end
	if not entry or type(entry.link) ~= "string" then return nil end
	entry.bag, entry.slot = bag, slot
	entry.count = type(entry.count) == "number" and entry.count or 1
	entry.id = type(entry.id) == "number" and entry.id or Items.IdOf(entry.link)
	entry.locked = entry.locked and true or false
	entry.noValue = entry.noValue and true or false
	local quest = Container.GetContainerItemQuestInfo and Safe(Container.GetContainerItemQuestInfo, bag, slot)
	entry.quest = type(quest) == "table" and (Clean(quest.isQuestItem) or Clean(quest.questID)) and true or false
	return entry
end

-- What an item is ------------------------------------------------------------------------------------------------------

-- Its class, equip slot and name filled in; whether its stacks make one cell (never gear: each piece is its own).
-- An entry from the saved bags of another character has only link, count, quality and id: that is enough.
function Items.Describe(entry)
	local _, _, _, equipLoc, icon, classID, subclassID = Safe(Instant, entry.id or entry.link)
	entry.classID, entry.subclassID = Clean(classID) or 15, Clean(subclassID) or 0 -- (unknown: miscellaneous)
	entry.equipLoc = Clean(equipLoc) or ""
	entry.icon = entry.icon or Clean(icon)
	entry.name = type(entry.link) == "string" and entry.link:match("%[(.-)%]") or ""
	if type(entry.quality) ~= "number" then
		local get = (C_Item and C_Item.GetItemQualityByID)
		entry.quality = get and Clean(Safe(get, entry.link)) or 1 -- (unknown: common, never junk by mistake)
	end
	local equips = entry.equipLoc ~= "" and not entry.equipLoc:find("NON_EQUIP")
	local stack = C_Item and C_Item.GetItemMaxStackSizeByID and entry.id and Clean(Safe(C_Item.GetItemMaxStackSizeByID, entry.id))
	entry.merge = (type(stack) == "number" and stack > 1) or not (equips or entry.classID == 2 or entry.classID == 4)
	entry.equips = equips
	return entry
end

local function AutoSection(entry)
	if entry.quest or entry.classID == 12 then return "Quest" end
	if entry.quality == 0 then return "Junk" end
	if entry.classID == 1 or entry.classID == 11 then return "Other" end -- (bags and quivers equip, but aren't gear)
	if entry.equips then return "Equipment" end
	return BY_CLASS[entry.classID] or "Other"
end

-- The section an item is shown in: the one you gave it (while that section still exists), else by what it is.
function Items.Section(entry)
	if entry.classID == nil then Items.Describe(entry) end
	local pin = Items.Pinned(entry.id)
	if pin and (IS_SECTION[pin] or Items.IsCustom(pin)) then return pin end
	return AutoSection(entry)
end

-- Junk: what the bags show under Junk (grey, not a quest's, not given another section; or put in Junk).
function Items.IsJunk(entry)
	return Items.Section(entry) == "Junk"
end

-- As the bags show them ----------------------------------------------------------------------------------------------

-- One cell per item (stackable items over several slots together).
local function Cells(entries)
	local cells, byLink = {}, {}
	for _, entry in ipairs(entries) do
		Items.Describe(entry)
		local cell = entry.merge and byLink[entry.link]
		if cell then
			cell.count = cell.count + entry.count
			-- (the cell's button is the first stack not locked: one put in a mail or a trade, the next answers the
			-- click; the cell is grey only when every stack is)
			if cell.locked and not entry.locked then cell.live = entry end
			cell.locked = cell.locked and entry.locked
			cell.slots[#cell.slots + 1] = entry
		else
			cell = { first = entry, live = entry, count = entry.count, locked = entry.locked, quality = entry.quality,
				slots = { entry }, quest = entry.quest or entry.classID == 12 } -- (12: the quest item class)
			if entry.merge then byLink[entry.link] = cell end
			cells[#cells + 1] = cell
		end
	end
	return cells
end

local function Earlier(a, b)
	local x, y = a.first, b.first
	if x.quality ~= y.quality then return x.quality > y.quality end
	if x.classID ~= y.classID then return x.classID < y.classID end
	if x.subclassID ~= y.subclassID then return x.subclassID < y.subclassID end
	if x.name ~= y.name then return x.name < y.name end
	if a.count ~= b.count then return a.count > b.count end
	-- (last, where they lie: table.sort isn't stable, and equal cells would swap between redraws)
	if x.bag ~= y.bag then return (x.bag or 0) < (y.bag or 0) end
	return (x.slot or 0) < (y.slot or 0)
end

-- The cells in their sections: your own first, in their order, then the bags' own; only those with something in them.
function Items.Sort(entries)
	local byName = {}
	for _, cell in ipairs(Cells(entries)) do
		local name = Items.Section(cell.first)
		byName[name] = byName[name] or {}
		table.insert(byName[name], cell)
	end
	local list = {}
	local function Add(name, custom)
		local cells = byName[name]
		if not cells then return end
		byName[name] = nil
		table.sort(cells, Earlier)
		list[#list + 1] = { name = name, cells = cells, custom = custom }
	end
	for _, name in ipairs(Items.Own()) do Add(name, true) end
	for _, name in ipairs(Items.SECTIONS) do Add(name, false) end
	return list
end

-- Your marks on items (Alt-right-click in the bags) -------------------------------------------------------------------

-- (SereneDB's table, made when first needed; before the saved settings are loaded, an empty one)
local function Saved(key)
	if not ns.db then return {} end
	if type(ns.db[key]) ~= "table" then ns.db[key] = {} end
	return ns.db[key]
end

function Items.Pinned(id)
	return id and Saved("bagPins")[id] or nil
end

function Items.Pin(id, name)
	if id then Saved("bagPins")[id] = name end
end

function Items.Own()
	return Saved("bagCats")
end

function Items.IsCustom(name)
	for _, custom in ipairs(Items.Own()) do
		if custom == name then return true end
	end
	return false
end

-- (a name of the bags' own sections isn't made a second time)
function Items.AddSection(name)
	if IS_SECTION[name] or Items.IsCustom(name) then return end
	table.insert(Items.Own(), name)
end

function Items.RemoveSection(name)
	local own = Items.Own()
	for index, custom in ipairs(own) do
		if custom == name then table.remove(own, index) break end
	end
	local pins = Saved("bagPins")
	for id, pin in pairs(pins) do
		if pin == name then pins[id] = nil end
	end
end

function Items.Kept(id)
	return id and Saved("bagKeep")[id] and true or false
end

function Items.Keep(id, on)
	if id then Saved("bagKeep")[id] = on and true or nil end
end

-- Money ------------------------------------------------------------------------------------------------------------------

-- What a vendor pays for one (0: nothing). item: a link or an id.
function Items.SellPrice(item)
	if not item then return 0 end
	local price = Clean(select(11, Safe(ItemInfo, item))) -- (nil, so 0, while the item isn't cached yet)
	return type(price) == "number" and price or 0
end

-- An amount of copper with the game's coin icons. red: in a quiet red (what you can't pay).
-- (short: its own icons, a little lower, like the band's words; the game's string has no short form)
local COIN = "|TInterface\\MoneyFrame\\UI-%sIcon:0:0:1:0|t"
local function Short(copper)
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	local parts = {}
	if g > 0 then parts[#parts + 1] = (BreakUpLargeNumbers and BreakUpLargeNumbers(g) or g) .. COIN:format("Gold") end
	if s > 0 then parts[#parts + 1] = s .. COIN:format("Silver") end
	if g == 0 and (c > 0 or #parts == 0) then parts[#parts + 1] = c .. COIN:format("Copper") end
	return table.concat(parts, " ")
end

function Items.Coins(copper, red, short)
	if type(copper) ~= "number" then return "" end
	local text = short and Short(math.floor(math.abs(copper)))
		or Safe(GetCoinTextureString or (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString), copper)
	text = text or ("%dc"):format(copper)
	return red and (RED_TEXT .. text .. "|r") or text
end

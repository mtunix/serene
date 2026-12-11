local _, ns = ...
local Safe, Clean = ns.Safe, ns.Clean

-- Opening containers in a row, from the bags' Alt-right-click menu (Bags.lua): "Open all of these" opens every one of
-- that item (each pouch of a stack, every stack), "Open every container" everything in the bags that opens. One at a
-- time: open it, the loot taken (by the game's auto loot, or here), the loot window closed, the bags caught up with
-- it, then the next. A locked lockbox is passed over. It stops when the bags fill (the loot window stays open on what
-- didn't fit), when a fight starts, when one doesn't open, and with "Stop opening" in the same menu; one line in the
-- chat says how far it got. /serene debug: each step of the last run.
--   ns.BagOpen.Rows(id, bag)   the menu's rows for the item id in that bag (none: nothing to open; not in your
--                              bags: the bank's, another character's)

local Items = ns.Items
local Container = C_Container or {}
local Use = Container.UseContainerItem or _G.UseContainerItem

local function G(name) return rawget(_G, name) end

local WAIT = 3      -- seconds for the loot window to open; longer: that one didn't open
local SETTLE = 5    -- seconds for the bags to show the last one opened (one fewer, unlocked); longer: loot left in it
local PAUSE = 0.5   -- then this long before the next (sooner, the server may still be busy with the last)
local AGAIN = 1     -- after the game's "Internal Bag Error", this long before trying again
local RETRIES = 2   -- that many times
local TAKE = 0.2    -- without the game's auto loot: this long after the window opens, the loot taken here
local STEP = 0.1    -- how often the steps are looked at
local MOST = 200    -- opens in one go at most (a container giving containers can't go on forever)

-- { match, link, total, opened, phase ("opening", "looting", "settling", "pausing"), at (when the phase ends or
-- times out), last (the stack opened: bag, slot, id, count), retries }
local run
local events = CreateFrame("Frame")
local EVENTS = { "LOOT_OPENED", "LOOT_CLOSED", "UI_ERROR_MESSAGE", "PLAYER_REGEN_DISABLED" }
local trace = {} -- (the last run's steps, for /serene debug)

local function Trace(text)
	trace[#trace + 1] = ("%.2f %s"):format(GetTime(), text)
	if #trace > 60 then table.remove(trace, 1) end
end

local function Fighting()
	return InCombatLockdown() or Clean(Safe(UnitAffectingCombat, "player")) and true or false
end

-- The item's tooltip says it (when the client gives no hasLoot), and says a lockbox is still locked.
local function TipHas(bag, slot, text)
	if not text or not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then return false end
	local data = Safe(C_TooltipInfo.GetBagItem, bag, slot)
	local lines = type(data) == "table" and Clean(data.lines)
	if type(lines) ~= "table" then return false end
	for _, line in ipairs(lines) do
		if Clean(line.leftText) == text then return true end
	end
	return false
end

local function Openable(entry)
	local opens = entry.loot
	if opens == nil then opens = TipHas(entry.bag, entry.slot, G("ITEM_OPENABLE")) end
	return opens and not TipHas(entry.bag, entry.slot, G("LOCKED"))
end

-- Every stack in the bags that opens (match: whose id; nil: any), and how many they hold.
local function Find(match)
	local found, count = {}, 0
	for _, bag in ipairs(Items.Bags()) do
		if bag ~= Items.KEYRING then
			for slot = 1, Items.NumSlots(bag) do
				local entry = Items.Slot(bag, slot)
				if entry and (not match or entry.id == match) and Openable(entry) then
					found[#found + 1] = entry
					count = count + entry.count
				end
			end
		end
	end
	return found, count
end

local function Stop(why)
	if not run then return end
	local done = run
	run = nil
	events:UnregisterAllEvents()
	events:SetScript("OnUpdate", nil)
	Trace("stop: " .. (why or "done") .. ", opened " .. done.opened)
	if done.opened == 0 and not why then return end
	if why then
		ns.Print(("opened %d of %d, %s"):format(done.opened, done.total, why))
	elseif done.link then
		ns.Print(("opened %s%s"):format(done.link, done.opened > 1 and (" ×" .. done.opened) or ""))
	else
		ns.Print(("opened %d containers"):format(done.opened))
	end
end

local function Phase(phase, seconds)
	run.phase, run.at = phase, GetTime() + seconds
end

local function Next()
	if Fighting() then return Stop("a fight began") end
	local found, left = Find(run.match)
	local entry
	for _, each in ipairs(found) do
		if not each.locked then entry = each break end
	end
	if not entry or run.opened >= MOST then return Stop() end
	run.total = math.max(run.total, run.opened + left)
	run.last = { bag = entry.bag, slot = entry.slot, id = entry.id, count = entry.count }
	Phase("opening", WAIT)
	Trace(("use %d:%d, %d of item %d"):format(entry.bag, entry.slot, entry.count, entry.id))
	Safe(Use, entry.bag, entry.slot)
end

-- The bags show the stack last opened one fewer (or gone), and no longer locked.
local function Settled()
	local last = run.last
	local now = Items.Slot(last.bag, last.slot)
	if not now or now.id ~= last.id or now.count < last.count then return not (now and now.locked) end
	return false
end

-- (without the game's auto loot: what is still in the window, taken; last first, so the slots don't shift)
local function TakeRest()
	if not (run and run.phase == "looting") then return end
	local count = Clean(Safe(GetNumLootItems)) or 0
	Trace("take " .. count)
	for index = count, 1, -1 do Safe(LootSlot, index) end
end

local function Tick(self, elapsed)
	self.since = (self.since or 0) + elapsed
	if self.since < STEP then return end
	self.since = 0
	if not run then return end
	local late = GetTime() > run.at
	if run.phase == "opening" and late then
		Stop("one didn't open")
	elseif run.phase == "settling" then
		if Settled() then
			Trace("settled")
			Phase("pausing", PAUSE)
		elseif late then
			Stop("one still holds loot")
		end
	elseif run.phase == "pausing" and late then
		Next()
	end
end

events:SetScript("OnEvent", function(_, event, a, b)
	if not run then return end
	if event == "LOOT_OPENED" then
		Trace(("loot opened (auto %s, %s items)"):format(tostring(Clean(a)), tostring(Clean(Safe(GetNumLootItems)))))
		if run.phase ~= "opening" then return end
		run.opened, run.retries = run.opened + 1, 0
		Phase("looting", 0)
		if not Clean(a) then C_Timer.After(TAKE, TakeRest) end
	elseif event == "LOOT_CLOSED" then
		Trace("loot closed")
		if run.phase ~= "looting" then return end
		Phase("settling", SETTLE)
	elseif event == "UI_ERROR_MESSAGE" then
		local message = Clean(b)
		Trace("error: " .. tostring(message))
		if message == G("ERR_INV_FULL") then
			Stop("bags full")
		elseif message == G("ERR_INTERNAL_BAG_ERROR") and run.phase == "opening" then
			-- (the server still busy with the last one: the same again, a moment later)
			run.retries = run.retries + 1
			if run.retries > RETRIES then return Stop("the game said: " .. message) end
			Phase("pausing", AGAIN)
		end
	elseif event == "PLAYER_REGEN_DISABLED" then
		Stop("a fight began")
	end
end)

local function Start(match, link)
	if run then return end
	if Fighting() then return ns.Print("not in a fight: containers open afterwards") end
	local _, count = Find(match)
	if count == 0 then return end
	wipe(trace)
	Trace(("start: %s, %d"):format(match and ("item " .. match) or "every container", count))
	run = { match = match, link = link, total = count, opened = 0, retries = 0 }
	for _, event in ipairs(EVENTS) do pcall(events.RegisterEvent, events, event) end
	events:SetScript("OnUpdate", Tick)
	Next()
end

local function Carried(bag)
	if bag == nil or bag == Items.KEYRING then return false end
	for _, each in ipairs(Items.Bags()) do
		if each == bag then return true end
	end
	return false
end

local BagOpen = {}
ns.BagOpen = BagOpen

function BagOpen.Rows(id, bag)
	if not Carried(bag) then return {} end
	if run then
		return { { text = ("Stop opening (%d of %d)"):format(run.opened, run.total), action = function() Stop("stopped") end } }
	end
	local rows = {}
	local these, count = Find(id)
	if count == 0 then return rows end
	local _, every = Find(nil)
	if count > 1 then
		local link = these[1].link
		rows[#rows + 1] = { text = ("Open all of these (%d)"):format(count), action = function() Start(id, link) end }
	end
	if every > count then
		rows[#rows + 1] = { text = ("Open every container (%d)"):format(every), action = function() Start(nil) end }
	end
	return rows
end

function ns.BagOpenDebug()
	if not trace[1] then return ns.Print("opening containers: no run yet") end
	ns.Print("opening containers, the last run:")
	for _, line in ipairs(trace) do ns.Print("  " .. line) end
end

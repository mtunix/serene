-- Mail.lua: Serene's mail window, the money in the mails, collecting (money, collect, all), locks.

local ns = wow.load()

wow.items[2589] = { name = "Linen Cloth", quality = 1, stack = 20, sell = 13, classID = 7 }
wow.items[2592] = { name = "Wool Cloth", quality = 1, stack = 20, sell = 33, classID = 7 }
wow.items[2488] = { name = "Gladius", quality = 1, sell = 100, classID = 2, equipLoc = "INVTYPE_WEAPONMAINHAND" }

local function Sale(money) return { sender = "Stormwind Auction House", subject = "Auction successful: Linen Cloth", money = money } end

local function Login(saved)
	wow.login(saved)
	wow.advance(0.5)
end

local function Visit()
	MailFrame:Show()
	wow.fire("MAIL_SHOW")
	wow.advance(0.2)
	wow.fire("MAIL_INBOX_UPDATE")
	wow.advance(0.2)
end

local function Click(word, button) word:GetScript("OnClick")(word, button or "LeftButton") end

-- (collecting runs on the window's OnUpdate: time goes by until it has stopped)
local function Collected(mode)
	Click(SereneMail[mode])
	for _ = 1, 200 do
		wow.advance(0.1)
		if not SereneMail.stop:IsShown() then break end
	end
end

local function Takes()
	local list = {}
	for _, call in ipairs(wow.mailCalls) do list[#list + 1] = call[1] end
	return table.concat(list, " ")
end

local function Said(pattern)
	for _, line in ipairs(wow.printed) do
		if type(line) == "string" and line:find(pattern) then return line end
	end
end

-- (the list's rows shown, in their order)
local function Listed()
	local rows = {}
	for _, inner in ipairs({ SereneMail:GetChildren() }) do
		for _, scrollChild in ipairs({ inner:GetChildren() }) do
			for _, r in ipairs({ scrollChild:GetChildren() }) do
				if r.mail and r:IsShown() then rows[#rows + 1] = r end
			end
		end
	end
	return rows
end

-- (a row's lock right-clicked: the words of its menu)
local function LockWords(row)
	Click(row.lock, "RightButton")
	local words = {}
	for _, r in ipairs(SereneBagsMenu.rows) do
		if r:IsShown() then words[#words + 1] = r.text:GetText() end
	end
	ns.BagMenuHide()
	return table.concat(words, "; ")
end

test("the inbox: the auction house's subjects in short, returned mail, mail from your characters", function()
	wow.mail = {
		Sale(5000),
		{ sender = "Stormwind Auction House", subject = "Auction expired: Gladius", items = { [1] = { id = 2488 } } },
		{ sender = "Thelma", subject = "your shirt", returned = true },
		{ sender = "Lindford", subject = "cloth", items = { [1] = { id = 2592, count = 20 } } },
		{ sender = "Gerald", subject = "hi" },
	}
	Login({ inv = { [GetRealmName()] = { ["Lindford Ashbeard"] = { class = "MAGE", money = 10 } } } })
	Visit()
	local rows = Listed()
	eq(#rows, 5)
	eq(rows[1].subject:GetText(), "Sold: Linen Cloth")
	ok(rows[1].money:GetText():find("50s"), rows[1].money:GetText())
	ok(LockWords(rows[1]):find("Every mail of kind: auction sold", 1, true), "its kind")
	eq(rows[2].subject:GetText(), "Expired: Gladius")
	ok(LockWords(rows[2]):find("Every mail of kind: auction expired", 1, true), "its kind")
	ok(LockWords(rows[3]):find("Every mail of kind: returned", 1, true), "returned")
	ok(rows[4].sender:GetText():find("^|cffffd159"), "a character's first name alone: in gold")
	ok(LockWords(rows[4]):find("Every mail from your characters", 1, true), "a character's")
	eq(tostring(rows[4].count:GetText()), "20", "the first item's count")
	no(LockWords(rows[5]):find("Every mail", 1, true), "no kind")
	clean()
end)

test("the window: opens at the mailbox beside the bags, the game's out of sight, the money in the mails in the foot", function()
	wow.mail = { Sale(5000), Sale(2500), { sender = "Gerald", subject = "cloth", items = { [1] = { id = 2589, count = 5 } } } }
	Login()
	Visit()
	ok(SereneMail:IsShown(), "Serene's window")
	local _, _, _, x = MailFrame:GetPoint(1)
	eq(x, -10000, "the game's window aside")
	eq(MailFrame:GetAlpha(), 0)
	local held = SereneMail.held:GetText()
	ok(held:find("75s"), held)
	ok(held:find("1 item"), held)
	ok(SereneMail.collect:IsShown() and SereneMail.money:IsShown(), "collect, and money alone (items wait in one)")
	no(SereneMail.all:IsShown(), "nothing locked: no 'all'")
	clean()
end)

test("closing the window closes the mailbox; the mailbox closing hides the window", function()
	wow.mail = { Sale(100) }
	Login()
	Visit()
	SereneMail:Hide()
	wow.advance(0.1)
	eq(wow.mailClosed, true, "CloseMail")
	no(MailFrame:IsShown(), "the game's put away")
	wow.mailClosed = nil
	Visit()
	ok(SereneMail:IsShown())
	wow.fire("MAIL_CLOSED")
	no(SereneMail:IsShown(), "gone with the mailbox")
	no(wow.mailClosed, "and not closed twice")
	clean()
end)

test("mail off: the game's own window, in its place", function()
	wow.mail = { Sale(100) }
	Login({ mail = false })
	Visit()
	no(SereneMail and SereneMail:IsShown(), "no window of Serene's")
	eq(MailFrame:GetAlpha(), 1)
	clean()
end)

test("collect: money and items of every mail but the locked, a COD's and a GM's", function()
	wow.mail = {
		Sale(5000),
		{ sender = "Gerald", subject = "cloth", money = 100, items = { [1] = { id = 2589, count = 5 }, [3] = { id = 2592 } } },
		{ sender = "Vendor Bob", subject = "pay me", cod = 300, items = { [1] = { id = 2488 } } },
		{ sender = "Blizzard", subject = "restored", gm = true, items = { [1] = { id = 2488 } } },
		{ sender = "Thelma", subject = "keep this", money = 700 },
	}
	Login()
	Visit()
	eq(#Listed(), 5)
	Click(SereneMail.collect)
	wow.advance(3)
	eq(wow.money, 123456 + 5000 + 100 + 700, "every mail's money")
	eq(#wow.mail, 2, "the COD's and the GM's left")
	eq(wow.mail[1].subject, "pay me")
	eq(wow.mail[2].subject, "restored")
	ok(wow.bags[0][1] and wow.bags[0][2], "the items in the bags")
	clean()
end)

test("a locked mail stays: by the mail, by its sender, by its kind; 'all' takes it", function()
	wow.mail = { Sale(5000), { sender = "Thelma", subject = "keep this", money = 700 },
		{ sender = "Gerald", subject = "hi", money = 50 } }
	Login()
	Visit()
	local list = ns.MailInbox()
	ns.db.mailLocks = { mails = { { key = list[2].key, at = list[2].at } }, senders = {}, kinds = {} }
	eq(ns.MailLocked(list[2]), "mail")
	Collected("collect")
	eq(#wow.mail, 1, "Thelma's left")
	eq(wow.mail[1].sender, "Thelma")
	ok(SereneMail.all:IsShown(), "'all' would take it")

	wow.mail = { Sale(5000), { sender = "Thelma", subject = "b", money = 1 } }
	ns.db.mailLocks = { mails = {}, senders = { Thelma = true }, kinds = { sold = true } }
	wow.fire("MAIL_INBOX_UPDATE")
	wow.advance(0.2)
	list = ns.MailInbox()
	eq({ ns.MailLocked(list[1]), ns.MailLocked(list[2]) }, { "kind", "sender" })
	Collected("money")
	eq(#wow.mail, 2, "locked: not even their money")
	Collected("all")
	eq(#wow.mail, 0, "'all': taken")
	clean()
end)

test("a mail's lock holds when its money is taken by hand", function()
	wow.mail = { { sender = "Thelma", subject = "keep this", money = 700, items = { [1] = { id = 2589 } } } }
	Login()
	Visit()
	local mail = ns.MailInbox()[1]
	ns.db.mailLocks = { mails = { { key = mail.key, at = mail.at } }, senders = {}, kinds = {} }
	TakeInboxMoney(1)
	wow.advance(0.2)
	eq(ns.MailLocked(ns.MailInbox()[1]), "mail")
	clean()
end)

test("the lock on a row: a click locks this mail and lets it go again", function()
	wow.mail = { Sale(5000), { sender = "Gerald", subject = "hi", money = 50 } }
	Login()
	Visit()
	local row
	for _, child in ipairs({ SereneMail:GetChildren() }) do
		-- (the list's rows hang from the scroll frame's child)
		for _, inner in ipairs({ child:GetChildren() }) do
			for _, r in ipairs({ inner:GetChildren() }) do
				if r.mail and r.mail.sender == "Gerald" then row = r end
			end
		end
	end
	ok(row, "Gerald's row")
	Click(row.lock)
	eq(ns.MailLocked(row.mail), "mail")
	eq(#ns.db.mailLocks.mails, 1)
	Click(row.lock)
	eq(ns.MailLocked(row.mail), nil)
	eq(#ns.db.mailLocks.mails, 0)
	clean()
end)

test("full bags: the money is taken, the items wait, and a line says so", function()
	wow.bags[0] = { size = 1, [1] = { id = 2589 } }
	wow.mail = { { sender = "Gerald", subject = "cloth", items = { [1] = { id = 2592 } } }, Sale(5000) }
	Login()
	Visit()
	Collected("collect")
	eq(wow.money, 123456 + 5000)
	eq(#wow.mail, 1, "the cloth waits")
	ok(Said("bags are full"), "said")
	no(Takes():find("item"), "no item taken with no room")
	clean()
end)

test("a take the server refuses is left, the rest go on", function()
	wow.mail = { { sender = "Gerald", subject = "cloth", items = { [1] = { id = 2592 } } }, Sale(5000) }
	Login()
	Visit()
	local take = TakeInboxItem
	TakeInboxItem = function(index, slot)
		table.insert(wow.mailCalls, { "item", index, slot })
		C_Timer.After(0.05, function() wow.fire("MAIL_FAILED", 2592) end)
	end
	Collected("collect")
	TakeInboxItem = take
	eq(wow.money, 123456 + 5000)
	eq(select(2, Takes():gsub("item", "")), 1, "asked once")
	no(SereneMail.stop:IsShown(), "stopped")
	clean()
end)

test("locks of mails gone are let go, unless the client shows only part of the mailbox", function()
	wow.mail = { Sale(5000), { sender = "Gerald", subject = "hi", money = 50 } }
	Login()
	Visit()
	local list = ns.MailInbox()
	ns.db.mailLocks = { mails = { { key = list[1].key, at = list[1].at }, { key = "gone|x|0", at = list[1].at } },
		senders = {}, kinds = {} }
	wow.mailTotal = 60
	wow.fire("MAIL_INBOX_UPDATE")
	eq(#ns.db.mailLocks.mails, 2, "more mail than shown: kept")
	wow.mailTotal = nil
	wow.fire("MAIL_INBOX_UPDATE")
	eq(#ns.db.mailLocks.mails, 1, "the gone one let go")
	eq(ns.db.mailLocks.mails[1].key, list[1].key)
	clean()
end)

test("unfolded: the letter read, an item taken with a click, a COD asked first, delete asked when it holds something", function()
	wow.mail = { { sender = "Gerald", subject = "cloth", text = "Here you go", items = { [2] = { id = 2589, count = 5 } } },
		{ sender = "Vendor Bob", subject = "pay me", cod = 300, items = { [1] = { id = 2488 } } } }
	Login()
	Visit()
	local rows = {}
	for _, inner in ipairs({ SereneMail:GetChildren() }) do
		for _, scrollChild in ipairs({ inner:GetChildren() }) do
			for _, r in ipairs({ scrollChild:GetChildren() }) do
				if r.mail then rows[r.mail.sender] = r end
			end
		end
	end
	Click(rows.Gerald)
	eq(wow.mail[1].read, true, "the letter read")
	local detail = rows.Gerald:GetParent()
	local cell
	for _, c in ipairs({ detail:GetChildren() }) do
		if c.cells then cell = c.cells[1] end
	end
	ok(cell and cell:IsShown(), "its item")
	eq(cell.slot, 2)
	Click(cell)
	wow.advance(0.2)
	eq(Takes(), "item", "taken")
	eq(wow.bags[0][1].id, 2589)

	Click(rows["Vendor Bob"])
	for _, c in ipairs({ detail:GetChildren() }) do
		if c.cells then cell = c.cells[1] end
	end
	wow.popup = nil
	Click(cell)
	eq(wow.popup and wow.popup.which, "SERENE_MAIL_COD", "asked")
	eq(Takes(), "item", "not taken yet")
	wow.popup.data()
	eq(Takes(), "item item", "paid and taken")
	clean()
end)

test("/serene mail off at a mailbox: the game's window comes back", function()
	wow.mail = { Sale(100) }
	Login()
	Visit()
	wow.slash("/serene mail off")
	no(SereneMail:IsShown())
	eq(MailFrame:GetAlpha(), 1)
	wow.slash("/serene mail on")
	ok(SereneMail:IsShown())
	clean()
end)

test("/serene debug: a line for the mailbox, at one or not", function()
	wow.mail = { Sale(100) }
	Login()
	wow.slash("/serene debug")
	ok(Said("mail: no mailbox open"), "away")
	Visit()
	wow.slash("/serene debug")
	ok(Said("mail: at a mailbox; 1 of 1 mails"), "at one")
	clean()
end)

-- (the list's rows, by sender)
local function Rows()
	local rows = {}
	for _, inner in ipairs({ SereneMail:GetChildren() }) do
		for _, scrollChild in ipairs({ inner:GetChildren() }) do
			for _, r in ipairs({ scrollChild:GetChildren() }) do
				if r.mail and r:IsShown() then rows[r.mail.sender] = r end
			end
		end
	end
	return rows
end

test("Shift-click: that mail collected, its money and items, locked or a GM's; a COD's unfolds", function()
	wow.mail = { Sale(5000),
		{ sender = "Thelma", subject = "keep this", money = 700, items = { [1] = { id = 2589 }, [2] = { id = 2592 } } },
		{ sender = "Blizzard", subject = "restored", gm = true, items = { [1] = { id = 2488 } } },
		{ sender = "Vendor Bob", subject = "pay me", cod = 300, items = { [1] = { id = 2488 } } } }
	Login()
	Visit()
	local thelma = ns.MailInbox()[2]
	ns.db.mailLocks = { mails = { { key = thelma.key, at = thelma.at } }, senders = {}, kinds = {} }
	wow.shift = true
	Click(Rows().Thelma)
	for _ = 1, 50 do wow.advance(0.1) end
	eq(wow.money, 123456 + 700, "only Thelma's money")
	eq(#wow.mail, 3, "her mail emptied and gone")
	eq(wow.mail[1].money, 5000, "the sale untouched")
	ok(wow.bags[0][1] and wow.bags[0][2], "her items in the bags")

	Click(Rows().Blizzard)
	for _ = 1, 50 do wow.advance(0.1) end
	eq(#wow.mail, 2, "the GM's, collected by hand")

	Click(Rows()["Vendor Bob"])
	wow.advance(1)
	eq(#wow.mail, 2, "the COD's not taken")
	eq(wow.money, 123456 + 700)
	local detail = Rows()["Vendor Bob"]:GetParent()
	local shown = false
	for _, c in ipairs({ detail:GetChildren() }) do
		if c.cells and c:IsShown() then shown = true end
	end
	ok(shown, "unfolded, to be paid")
	wow.shift = false
	clean()
end)

-- The send page ---------------------------------------------------------------------------------------------------------

local function Send()
	wow.sendItems, wow.sent = {}, {}
	Visit()
	Click(SereneMail.send)
	return SereneMail.sendPage
end

local function Words(frame)
	local found = {}
	for _, c in ipairs({ frame:GetChildren() }) do
		if c.text and c:IsShown() and c.text:GetText() then found[c.text:GetText()] = c end
	end
	return found
end

test("send: the send page in Serene's window, the game told so the bags' right-click attaches; 'inbox' back", function()
	wow.mail = { Sale(100) }
	Login()
	local page = Send()
	ok(SereneMail:IsShown(), "still Serene's window")
	eq(MailFrame:GetAlpha(), 0, "the game's stays out of sight")
	ok(page:IsShown())
	ok(wow.sendShowing, "the game told")
	no(SereneMail.collect:IsShown(), "no collecting on the send page")
	eq(SereneMail.send.text:GetText(), "inbox")
	Click(SereneMail.send)
	no(page:IsShown())
	no(wow.sendShowing)
	ok(Rows()["Stormwind Auction House"], "the inbox again")
	clean()
end)

test("send: an item and money go; the subject from the item; the page keeps the name, which is remembered", function()
	wow.bags = { [0] = { size = 16, [1] = { id = 2592, count = 5 } } }
	wow.money = 100000
	Login()
	local page = Send()
	C_Container.PickupContainerItem(0, 1)
	Click(page.cells[1])
	eq(wow.sendItems[1] and wow.sendItems[1].id, 2592, "attached")
	eq(page.subject:GetText(), "Wool Cloth (5)", "the subject from the item")
	Click(page.send)
	wow.advance(0.2)
	eq(#wow.sent, 0, "no name: not sent")
	page.to:SetText("Thelma")
	page.gold:SetText("1")
	page.silver:SetText("50")
	page.body:SetText("for you")
	Click(page.send)
	wow.advance(0.2)
	eq(#wow.sent, 1)
	local sent = wow.sent[1]
	eq({ sent.to, sent.subject, sent.body, sent.money, sent.cod, sent.items[1].id },
		{ "Thelma", "Wool Cloth (5)", "for you", 15000, 0, 2592 })
	eq(page.to:GetText(), "Thelma", "the name kept")
	eq({ page.subject:GetText(), page.body:GetText(), page.gold:GetText() }, { "", "", "" }, "the rest cleared")
	local realm = ns.Me()
	eq(ns.db.mailRecent[realm][1], "Thelma", "remembered")
	clean()
end)

test("send: COD only with items; a refused mail keeps the page; more than you have doesn't go", function()
	wow.bags = { [0] = { size = 16, [1] = { id = 2589, count = 20 } } }
	wow.money = 1000
	Login()
	local page = Send()
	page.to:SetText("Thelma")
	page.subject:SetText("cloth")
	Click(page.cod)
	no(page.cod.on, "no items: no COD")
	C_Container.PickupContainerItem(0, 1)
	Click(page.cells[3])
	Click(page.cod)
	ok(page.cod.on, "with an item")
	page.gold:SetText("2")
	wow.sendRefused = true
	Click(page.send)
	wow.advance(0.2)
	eq(wow.sent[1].cod, 20000, "asked, not sent: more than you have is fine")
	eq(page.subject:GetText(), "cloth", "refused: all kept")
	Click(page.money)
	Click(page.send)
	wow.advance(0.2)
	eq(#wow.sent, 1, "2 gold to send, 1000 copper in the purse: not sent")
	clean()
end)

test("send: Shift-right-click attaches every stack of an item (never a bound one); a click on a cell takes it back", function()
	wow.bags = { [0] = { size = 16, [1] = { id = 2589, count = 20 }, [2] = { id = 2592 }, [3] = { id = 2589, count = 7 },
		[4] = { id = 2589, bound = true } } }
	Login()
	local page = Send()
	ContainerFrameCombinedBags:Show() -- (the game opens the bags with the mailbox)
	wow.advance(0.2)
	local button
	for index = 1, 40 do
		local b = _G["SereneBagsItem" .. index]
		if b and b.sereneBag == 0 and b.sereneSlot == 1 then button = b end
	end
	ok(button, "the item's button in Serene's bags")
	wow.shift = true
	button:_Fire("OnClick", "RightButton")
	wow.shift = nil
	eq({ wow.sendItems[1] and wow.sendItems[1].count, wow.sendItems[2] and wow.sendItems[2].count, wow.sendItems[3] },
		{ 20, 7, nil })
	ok(wow.bags[0][4], "the bound one stays")
	eq(page.subject:GetText(), "Linen Cloth (20)")
	Click(page.cells[1])
	eq(wow.sendItems[1], nil, "taken back")
	eq(wow.bags[0][1] and wow.bags[0][1].id, 2589, "into the bags")
	eq(page.subject:GetText(), "Linen Cloth (7)", "the subject follows the first item")
	Click(SereneMail.send)
	no(ns.MailAttachAll(0, 2), "on the inbox: the bags' own click")
	clean()
end)

test("send: 'names' offers your characters and the names written to; reply fills the name and subject", function()
	wow.mail = { { sender = "Gerald", subject = "hi" } }
	local realm = GetRealmName()
	Login({ inv = { [realm] = { ["Lindford Whitlock"] = { class = "MAGE" } } }, mailRecent = { [realm] = { "Thelma" } } })
	local page = Send()
	Click(page.names)
	local menu = SereneBagsMenu
	ok(menu and menu:IsShown(), "the menu")
	local found = {}
	for _, row in ipairs({ menu:GetChildren() }) do
		if row.text and row:IsShown() then found[(row.text:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")] = row end
	end
	ok(found["Lindford Whitlock"] and found.Thelma, "a character and a name written to")
	Click(found.Thelma)
	eq(page.to:GetText(), "Thelma")

	Click(SereneMail.send)
	Click(Rows().Gerald)
	local detail
	for _, c in ipairs({ Rows().Gerald:GetParent():GetChildren() }) do
		if c.cells then detail = c end
	end
	Click(Words(detail).reply)
	ok(page:IsShown(), "the send page")
	eq({ page.to:GetText(), page.subject:GetText() }, { "Gerald", "RE: hi" })
	clean()
end)

test("/serene mail off at a mailbox: the game's window in its own place, though the client reads the place aside back a little off", function()
	wow.mail = { Sale(100) }
	Login()
	MailFrame:ClearAllPoints()
	MailFrame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
	local GetPoint = MailFrame.GetPoint
	MailFrame.GetPoint = function(self, index)
		local point, to, relative, x, y = GetPoint(self, index)
		if x and x < -5000 then x = x + 0.25 end
		return point, to, relative, x, y
	end
	Visit()
	wow.slash("/serene mail off")
	eq(select(4, MailFrame:GetPoint(1)), 16, "in its own place, not where Serene put it")
	MailFrame.GetPoint = nil
	wow.slash("/serene mail on")
	clean()
end)

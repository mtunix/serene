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
	ns.MailCollect(mode)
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

test("the inbox: the auction house's subjects in short, returned mail, mail from your characters", function()
	wow.mail = {
		Sale(5000),
		{ sender = "Stormwind Auction House", subject = "Auction expired: Gladius", items = { [1] = { id = 2488 } } },
		{ sender = "Thelma", subject = "your shirt", returned = true },
		{ sender = "Lindford", subject = "cloth", items = { [1] = { id = 2592, count = 20 } } },
		{ sender = "Gerald", subject = "hi" },
	}
	Login({ inv = { [GetRealmName()] = { ["Lindford Ashbeard"] = { class = "MAGE", money = 10 } } } })
	local list = ns.MailInbox()
	eq(#list, 5)
	eq({ list[1].kind, list[1].short, list[1].money }, { "sold", "Sold: Linen Cloth", 5000 })
	eq({ list[2].kind, list[2].short, list[2].items }, { "expired", "Expired: Gladius", 1 })
	eq(list[3].kind, "returned")
	eq(list[4].kind, "alts", "a character's first name alone")
	eq(list[4].firstCount, 20)
	eq(list[5].kind, nil)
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
	eq(#ns.MailInbox(), 5)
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

test("send: the game's own send page in sight; its Inbox tab brings Serene's window back", function()
	wow.mail = { Sale(100) }
	Login()
	Visit()
	Click(SereneMail.send)
	no(SereneMail:IsShown(), "Serene's away")
	no(wow.mailClosed, "the mailbox still open")
	eq(wow.mailTab, 2)
	eq(MailFrame:GetAlpha(), 1, "the game's in sight")
	MailFrameTab_OnClick(nil, 1)
	ok(SereneMail:IsShown(), "back")
	eq(MailFrame:GetAlpha(), 0)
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

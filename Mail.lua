local _, ns = ...
local Safe, Clean = ns.Safe, ns.Clean

-- Serene's mail window.                                              (/serene mail on|off: at once, no reload)
-- * The mailbox in one quiet list in glass, no pages: the first item's icon (a coin: money only), who sent it (gold:
--   one of your characters), the subject (the auction house's in short: "Sold: Linen Cloth"), the money, the items
--   and the days left (amber when few). Beside Serene's bags.
-- * A click on a mail unfolds it: its letter, its items (a click takes one; COD asks first), "take" its money,
--   "reply", "delete" or "return". Shift-click: that mail collected, locked or not (a COD's unfolds instead).
-- * In the header: "money" (only the mails' money: it needs no room in the bags), "collect" (every mail not locked)
--   and "all" (the locked ones too). A COD's mail and a GM's are left for you (the game wants them opened by hand);
--   with the bags full the items wait and the money is still taken.
-- * A lock on each mail: a click keeps that mail in the mailbox when collecting; a right click keeps every mail
--   from its sender, or of its kind (the auction house's sold, won, expired, outbid or cancelled; returned mail; mail
--   from your characters). Locked mail is dimmed. Under the mouse an open lock: a click locks.
-- * In the foot: the money in the mails, how many items, your money; "send": the send page in this window
--   (MailSend.lua; "reply" opens it with the name and subject), and "inbox" back.
-- The game's window stays open, out of sight: sending, its confirmations, closing the mailbox.

local MEDIA = "Interface\\AddOns\\Serene\\Media\\"
local INK, SOFT, MUTED_RGB = ns.INK, ns.SOFT_RGB, ns.MUTED_RGB
local MUTED = ns.MUTED
local GOLD = { 1, 0.82, 0.35 }
local GOLD_CODE = "|cffffd159"
local AMBER = "|cfffa9e4c"     -- (a mail about to go, as Vendor's "running low")
local WIDTH, PAD = 400, 12
local HEAD, ROW, FOOT = 30, 34, 36
local FEWEST, MOST = 6, 12      -- mails the list shows (more: the mouse wheel)
local ICON, CELL, LOCK = 24, 30, 14
local GLASS = 0.9
local OFF_SCREEN = -10000       -- (the game's window this far left: open, out of sight)
local TAKE_DELAY = 0.15         -- seconds between two takes, as the game's own "Open All" waits
local ANSWER = 2                -- seconds a take waits for the server's answer at most
local TRIES = 3                 -- a take the server keeps answering without change: left after this many
local SOON = 3                  -- days left at which a mail's time turns amber
local NEAR = 600                -- seconds two reads of one mail's expiry may differ by
local ATTACHMENTS = rawget(_G, "ATTACHMENTS_MAX_RECEIVE") or 16
local COIN = "Interface\\Icons\\INV_Misc_Coin_01"

local function G(name) return rawget(_G, name) end

local Items = ns.Items
local Coins = Items.Coins

local win, scroll, child, detail
local open = false      -- at a mailbox
local leaving = false   -- the window hidden by the visit's end (not by you: the mailbox stays)
local page = "inbox"    -- the page shown: "inbox" or "send"
local checked = false   -- the server has sent this visit's mail (until then an empty list says nothing)
local kept              -- where the game's window stood before it went out of sight
local clamped           -- (and whether it was kept on the screen: never while out of it)
local unfolded          -- the mail unfolded: { key, at }
local tallest = 0       -- the most mails seen this visit (the window keeps its height while they go)
local rows = {}
local Draw              -- (below)

local function Money() return Clean(Safe(GetMoney)) or 0 end

-- Reading the mailbox -------------------------------------------------------------------------------------------------

-- The kinds a lock can hold: the auction house's (told by the game's own subjects, in any language), returned mail,
-- mail from your characters.
local KINDS = {
	{ key = "sold", format = "AUCTION_SOLD_MAIL_SUBJECT", short = "Sold", name = "auction sold" },
	{ key = "won", format = "AUCTION_WON_MAIL_SUBJECT", short = "Won", name = "auction won" },
	{ key = "expired", format = "AUCTION_EXPIRED_MAIL_SUBJECT", short = "Expired", name = "auction expired" },
	{ key = "outbid", format = "AUCTION_OUTBID_MAIL_SUBJECT", short = "Outbid", name = "outbid" },
	{ key = "cancelled", format = "AUCTION_REMOVED_MAIL_SUBJECT", short = "Cancelled", name = "auction cancelled" },
	{ key = "returned", name = "returned" },
	{ key = "alts", name = "from your characters" },
}
local KIND = {}
for _, kind in ipairs(KINDS) do KIND[kind.key] = kind end

-- One of your characters. (On Forever a name is only whole with its surname; a mail may give the first name alone.)
local function Own(sender)
	if type(sender) ~= "string" or not ns.Inventory then return false end
	for name in pairs(ns.Inventory.Realm()) do
		if type(name) == "string" and (name == sender or name:match("^(%S+)") == sender) then return true end
	end
	return false
end

-- Its kind, and its subject in short ("Sold: Linen Cloth").
local function Kind(mail)
	for _, kind in ipairs(KINDS) do
		local format = kind.format and G(kind.format)
		local args = format and ns.FormatMatch and ns.FormatMatch(mail.subject, format)
		if args and args[1] then return kind.key, kind.short .. ": " .. args[1] end
	end
	if mail.returned then return "returned" end
	if Own(mail.sender) then return "alts" end
end

-- A mail of the mailbox: { index, sender, subject, short, money, cod, days, items, read, returned, reply, gm, icon,
-- firstCount, kind, key, at } or nil. A mail has no id of its own on this client: it is known again by its key (who,
-- what, its COD) and when it expires (at, a moment in time()).
local function Read(index)
	local package, stationery, sender, subject, money, cod, days, items, read, returned, _, reply, gm, firstCount =
		Safe(G("GetInboxHeaderInfo"), index)
	sender, subject = Clean(sender), Clean(subject)
	if not (sender or subject) then return nil end
	local mail = { index = index, sender = sender, subject = subject or "", money = Clean(money) or 0,
		cod = Clean(cod) or 0, days = Clean(days), items = Clean(items) or 0, read = Clean(read) and true or false,
		returned = Clean(returned) and true or false, reply = Clean(reply) and true or false,
		gm = Clean(gm) and true or false, firstCount = Clean(firstCount) }
	mail.icon = mail.items == 0 and mail.money > 0 and COIN or (not mail.gm and Clean(package)) or Clean(stationery)
	mail.kind, mail.short = Kind(mail)
	mail.key = tostring(sender) .. "|" .. mail.subject .. "|" .. mail.cod
	mail.at = type(mail.days) == "number" and math.floor(time() + mail.days * 86400) or nil
	return mail
end

-- Every mail shown, and how many there are: those the client shows (of a large mailbox, a part) and all of them.
local function Inbox()
	local shown, total = Safe(G("GetInboxNumItems"))
	shown = Clean(shown) or 0
	local list = {}
	for index = 1, shown do list[#list + 1] = Read(index) end
	return list, shown, math.max(shown, Clean(total) or shown)
end

local function Same(mail, other)
	return other and mail.key == other.key and mail.at and other.at and math.abs(mail.at - other.at) <= NEAR or false
end

-- Locks ------------------------------------------------------------------------------------------------------------------

-- SereneDB.mailLocks: { mails = { { key, at } }, senders = { name = true }, kinds = { kind = true } }.
local function Locks()
	local locks = ns.db.mailLocks
	if type(locks) ~= "table" then
		locks = {}
		ns.db.mailLocks = locks
	end
	for _, part in ipairs({ "mails", "senders", "kinds" }) do
		if type(locks[part]) ~= "table" then locks[part] = {} end
	end
	return locks
end

local function MailLock(locks, mail)
	for index, lock in ipairs(locks.mails) do
		if Same(mail, lock) then return index end
	end
end

-- Why it stays in the mailbox when collecting: "mail", "sender", "kind", or nil.
local function Locked(mail)
	local locks = Locks()
	if MailLock(locks, mail) then return "mail" end
	if mail.sender and locks.senders[mail.sender] then return "sender" end
	if mail.kind and locks.kinds[mail.kind] then return "kind" end
	return nil
end

local function LockMail(mail, on)
	local locks = Locks()
	local index = MailLock(locks, mail)
	if on and not index and mail.at then
		locks.mails[#locks.mails + 1] = { key = mail.key, at = mail.at }
	elseif not on and index then
		table.remove(locks.mails, index)
	end
end

-- The locks of mails gone from the mailbox let go. (Only while every mail is shown: one beyond what the client
-- shows is merely not shown yet.)
local function Prune(list, shown, total)
	if shown < total or #list < shown then return end
	local locks = Locks()
	for index = #locks.mails, 1, -1 do
		local found = false
		for _, mail in ipairs(list) do
			if Same(mail, locks.mails[index]) then found = true break end
		end
		if not found then table.remove(locks.mails, index) end
	end
end

-- Collecting -------------------------------------------------------------------------------------------------------------

local taker = CreateFrame("Frame")
local run -- under way: { mode, only, since, waiting, last, tries, skip, full }

-- Whether collecting in this mode takes from it. (A COD's and a GM's mail: the game wants them opened by hand; "one",
-- a mail you Shift-clicked, is that: a GM's or a locked one too, never a COD's, paid only once asked.)
local function Collects(mail, mode)
	if mail.cod > 0 or (mail.gm and mode ~= "one") then return false end
	if mode ~= "all" and mode ~= "one" and Locked(mail) then return false end
	return mail.money > 0 or (mode ~= "money" and mail.items > 0)
end

-- The next thing to take: a mail and an attachment's slot (no slot: its money); or nothing, and whether items wait
-- for room in the bags. (only: that mail alone)
local function NextTake(mode, skip, only)
	local room = Items.Room() > 0
	local full = false
	for _, mail in ipairs((Inbox())) do
		if (not only or Same(mail, only)) and Collects(mail, mode) then
			if mail.money > 0 and not skip[mail.key .. "|money"] then return mail end
			if mode ~= "money" and mail.items > 0 then
				if not room then
					full = true
				else
					for slot = 1, ATTACHMENTS do
						if Clean(Safe(G("HasInboxItem"), mail.index, slot)) and not skip[mail.key .. "|" .. slot] then
							return mail, slot
						end
					end
				end
			end
		end
	end
	return nil, nil, full
end

local function Stop()
	taker:SetScript("OnUpdate", nil)
	local ended = run
	run = nil
	if ended and ended.full then ns.Print("mail: the bags are full, the items wait in the mailbox") end
	if Draw then Draw() end
end

-- One take at a time: after each, the server's answer (the mailbox again, or a failure) before the next.
local function Step(_, elapsed)
	if not (open and run) then return Stop() end
	run.since = run.since + elapsed
	if run.since < TAKE_DELAY or (run.waiting and run.since < ANSWER) then return end
	-- (the server still busy with the last one: a moment more)
	if C_Mail and C_Mail.IsCommandPending and Clean(Safe(C_Mail.IsCommandPending)) then return end
	run.since, run.waiting = 0, false
	local mail, slot, full = NextTake(run.mode, run.skip, run.only)
	if not mail then
		run.full = full
		return Stop()
	end
	local what = mail.key .. "|" .. (slot or "money")
	run.tries = run.last == what and run.tries + 1 or 1
	run.last = what
	if run.tries > TRIES then
		run.skip[what] = true
		return
	end
	run.waiting = true
	if slot then Safe(G("TakeInboxItem"), mail.index, slot) else Safe(G("TakeInboxMoney"), mail.index) end
end

-- mode: "money", "collect" (all that isn't locked), "all", or "one" (only: that mail, its money and items).
local function Collect(mode, only)
	if not open or run then return end
	run = { mode = mode, only = only, since = TAKE_DELAY, tries = 0, skip = {} }
	taker:SetScript("OnUpdate", Step)
	if Draw then Draw() end
end

-- What each way of collecting would take now, in mails: { money, collect, all, items (collect's with items) }.
local function Takes(list)
	local counts = { money = 0, collect = 0, all = 0, items = 0 }
	for _, mail in ipairs(list) do
		for _, mode in ipairs({ "money", "collect", "all" }) do
			if Collects(mail, mode) then counts[mode] = counts[mode] + 1 end
		end
		if mail.items > 0 and Collects(mail, "collect") then counts.items = counts.items + 1 end
	end
	return counts
end

-- One mail by hand -------------------------------------------------------------------------------------------------------

-- Still the same mail at its place (the mailbox changes under a popup).
local function Still(mail)
	local now = open and Read(mail.index)
	return now and Same(now, mail) and now or nil
end

local function Popup(key, text, accept)
	if not StaticPopupDialogs[key] then
		StaticPopupDialogs[key] = {
			text = "%s", button1 = G("YES") or "Yes", button2 = G("NO") or "No",
			OnAccept = function(_, data) if data then data() end end,
			timeout = 0, whileDead = true, hideOnEscape = true,
		}
	end
	Safe(StaticPopup_Show, key, text, nil, accept)
end

-- An attachment taken; a COD's paid first, once asked.
local function TakeItem(mail, slot)
	if IsModifiedClick() then
		local link = Clean(Safe(G("GetInboxItemLink"), mail.index, slot))
		if link and Safe(G("HandleModifiedItemClick"), link) then return end
	end
	if mail.cod > 0 then
		if mail.cod > Money() then return ns.Print(("mail: not enough money for the COD (%s)"):format(Coins(mail.cod))) end
		return Popup("SERENE_MAIL_COD", ("Pay %s to take it?"):format(Coins(mail.cod)), function()
			local now = Still(mail)
			if now then Safe(G("TakeInboxItem"), now.index, slot) end
		end)
	end
	Safe(G("TakeInboxItem"), mail.index, slot)
end

-- Deleted (asked first when it still holds something), or returned to its sender when it can't be deleted.
local function Remove(mail)
	local can = Clean(Safe(G("InboxItemCanDelete"), mail.index))
	if not can then
		unfolded = nil
		return Safe(G("ReturnInboxItem"), mail.index)
	end
	local function Delete()
		local now = Still(mail)
		if not now then return end
		unfolded = nil
		Safe(G("DeleteInboxItem"), now.index)
	end
	if mail.money > 0 or mail.items > 0 then
		local held = mail.items > 0 and (mail.items == 1 and "its item" or ("its %d items"):format(mail.items))
			or Coins(mail.money)
		return Popup("SERENE_MAIL_DELETE", ("Delete this mail with %s?"):format(held), Delete)
	end
	Delete()
end

-- The game's window ------------------------------------------------------------------------------------------------------

local function Wanted() return ns.On("mail") end

-- The game's window out of sight (still open: sending, its confirmations, the mailbox itself), or back.
local function Aside(away)
	local frame = G("MailFrame")
	if not frame then return end
	if away then
		local _, _, _, x = frame:GetPoint(1)
		-- (already aside: the points kept are still the game's, not overwritten with these; told by being far off to
		-- the left, since the client reads the place back not quite at OFF_SCREEN)
		if not (type(x) == "number" and x < OFF_SCREEN / 2) then
			kept = {}
			for index = 1, frame:GetNumPoints() do kept[index] = { frame:GetPoint(index) } end
		end
		if frame.IsClampedToScreen and frame:IsClampedToScreen() then
			clamped = true
			frame:SetClampedToScreen(false)
		end
		frame:SetAlpha(0)
		frame:ClearAllPoints()
		frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", OFF_SCREEN, 0)
	elseif kept then
		frame:SetAlpha(1)
		frame:ClearAllPoints()
		for _, point in ipairs(kept) do frame:SetPoint(point[1], point[2], point[3], point[4], point[5]) end
		-- (it had no place of its own: where the game's left panel opens)
		if not kept[1] then frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116) end
		kept = nil
		if clamped then frame:SetClampedToScreen(true) end
		clamped = nil
	end
end

-- The game's window out of the game's panel layout while Serene's is used, or back in it (as Vendor.lua does with
-- the merchant's: a window nobody sees would keep the left place). Changed only while it is closed.
local function Unlist()
	local frame, set, windows = G("MailFrame"), G("SetUIPanelAttribute"), G("UIPanelWindows")
	local listed = type(windows) == "table" and windows.MailFrame
	if not (frame and set and listed) or frame:IsShown() then return end
	local area = listed.area
	if Wanted() then area = nil end
	Safe(set, frame, "area", area)
end

local function HideWindow()
	if not (win and win:IsShown()) then return end
	leaving = true
	win:Hide()
	leaving = false
end

-- The send page or the inbox; the send page with a name and a subject to begin with (a reply's).
local function Page(which, name, subject)
	page = which
	local send = ns.MailSend
	if send then
		if which == "send" then send.Show(name, subject) else send.Hide() end
	end
	Draw()
end

local function Reply(mail)
	local prefix = (G("MAIL_REPLY_PREFIX") or "RE:") .. " "
	local subject = mail.subject
	if subject:sub(1, #prefix) ~= prefix then subject = prefix .. subject end
	Page("send", mail.sender, subject)
end

-- The window ---------------------------------------------------------------------------------------------------------------

local function Text(parent, font, color)
	local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
	text:SetJustifyH("LEFT")
	if color then text:SetTextColor(color[1], color[2], color[3]) end
	return text
end

-- A word: muted (gold when on), white under the mouse, a tooltip with what a click does.
local function Word(parent, text, onClick, tip)
	local word = CreateFrame("Button", nil, parent)
	word:SetHeight(18)
	word:RegisterForClicks("AnyUp")
	word.text = Text(word, "GameFontHighlightSmall", MUTED_RGB)
	word.text:SetPoint("CENTER")
	function word:SetWords(words)
		self.text:SetText(words)
		self:SetWidth(math.ceil(Clean(Safe(self.text.GetStringWidth, self.text)) or 30) + 6)
	end
	function word:Paint()
		local color = self.on and GOLD or MUTED_RGB
		self.text:SetTextColor(color[1], color[2], color[3])
	end
	word:SetWords(text)
	word:SetScript("OnClick", function(self, button) onClick(self, button) end)
	word:SetScript("OnEnter", function(self)
		self.text:SetTextColor(1, 1, 1)
		if tip and ns.ShowTip then ns.ShowTip(self, tip, "ANCHOR_TOP") end
	end)
	word:SetScript("OnLeave", function(self)
		self:Paint()
		if ns.HideTip then ns.HideTip() end
	end)
	return word
end

local function HideTooltip()
	local hide = G("GameTooltip_Hide")
	if hide then Safe(hide) else GameTooltip:Hide() end
end

-- Its days left in a few words: "12 d", "5 h" (amber when few).
local function Days(days)
	if type(days) ~= "number" then return nil end
	local words = days >= 1 and ("%d d"):format(math.floor(days)) or ("%d h"):format(math.max(1, math.floor(days * 24)))
	return days < SOON and (AMBER .. words .. "|r") or words
end

local function PaintLock(row)
	local mail, lock = row.mail, row.lock
	local why = mail and Locked(mail)
	lock.icon:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
	if why then
		lock.icon:SetAlpha(why == "mail" and 1 or 0.7)
	else
		-- (no lock: a faint one under the mouse, to be clicked)
		lock.icon:SetVertexColor(SOFT[1], SOFT[2], SOFT[3])
		lock.icon:SetAlpha(row:IsMouseOver() and 0.35 or 0)
	end
end

local function LockMenu(row)
	local mail = row.mail
	if not (mail and ns.BagMenu) then return end
	local locks = Locks()
	local rows = { { text = "Kept when collecting" } }
	rows[#rows + 1] = { text = "This mail", on = MailLock(locks, mail) ~= nil, action = function()
		LockMail(mail, not MailLock(Locks(), mail))
		Draw()
	end }
	if mail.sender then
		rows[#rows + 1] = { text = "Everything from " .. mail.sender, on = locks.senders[mail.sender], action = function()
			local senders = Locks().senders
			senders[mail.sender] = not senders[mail.sender] or nil
			Draw()
		end }
	end
	local kind = mail.kind and KIND[mail.kind]
	if kind then
		rows[#rows + 1] = { text = "Every mail " .. (kind.key == "alts" and "" or "of kind: ") .. kind.name,
			on = locks.kinds[kind.key], action = function()
				local kinds = Locks().kinds
				kinds[kind.key] = not kinds[kind.key] or nil
				Draw()
			end }
	end
	ns.BagMenu(row.lock, rows)
end

-- A click on the lock: this mail locked or let go; one kept by its sender or kind: the menu (they are let go there).
local function OnLockClick(lock, button)
	local row = lock:GetParent()
	local mail = row.mail
	if not mail then return end
	local why = Locked(mail)
	if button == "RightButton" or why == "sender" or why == "kind" then return LockMenu(row) end
	LockMail(mail, why ~= "mail")
	Draw()
end

local function OnRowEnter(row)
	row.light:Show()
	PaintLock(row)
	local mail = row.mail
	if not (mail and ns.ShowTip) then return end
	ns.ShowTip(row, function(tooltip)
		tooltip:AddLine(mail.subject ~= "" and mail.subject or "(no subject)", SOFT[1], SOFT[2], SOFT[3], true)
		if mail.sender then tooltip:AddLine(MUTED .. "from|r " .. mail.sender) end
		if mail.money > 0 then tooltip:AddLine(Coins(mail.money)) end
		if mail.cod > 0 then tooltip:AddLine(MUTED .. "COD|r " .. Coins(mail.cod, mail.cod > Money())) end
		local days = Days(mail.days)
		if days then
			local can = Clean(Safe(G("InboxItemCanDelete"), mail.index))
			tooltip:AddLine(MUTED .. (can and "deleted in" or "returned in") .. "|r " .. days)
		end
		local why = Locked(mail)
		if why then
			tooltip:AddLine(MUTED .. (why == "mail" and "Locked: kept when collecting"
				or why == "sender" and "Kept: everything from its sender" or "Kept: every mail of its kind") .. "|r")
		end
		if ns.TipHint and mail.cod == 0 and (mail.money > 0 or mail.items > 0) then
			ns.TipHint(tooltip, "Shift-click: collect it")
		end
	end, "ANCHOR_LEFT")
end

local function OnRowLeave(row)
	row.light:Hide()
	PaintLock(row)
	if ns.HideTip then ns.HideTip() end
end

-- A click unfolds it (again: folds it); Shift-click collects it, locked or not (a COD's unfolds, to be paid).
local function OnRowClick(row)
	local mail = row.mail
	if not mail then return end
	if IsShiftKeyDown() and Collects(mail, "one") then return Collect("one", { key = mail.key, at = mail.at }) end
	unfolded = not Same(mail, unfolded) and { key = mail.key, at = mail.at } or nil
	Draw()
end

local function Row(index)
	local row = rows[index]
	if row then return row end
	row = CreateFrame("Button", nil, child)
	row:SetHeight(ROW)
	row:RegisterForClicks("LeftButtonUp")
	row.light = row:CreateTexture(nil, "BACKGROUND")
	row.light:SetAllPoints()
	row.light:SetColorTexture(SOFT[1], SOFT[2], SOFT[3], 0.06)
	row.light:Hide()
	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(ICON, ICON)
	row.icon:SetPoint("LEFT", row, "LEFT", 6, 0)
	row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	row.count = row:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	row.count:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 3, -2)
	row.count:SetTextColor(SOFT[1], SOFT[2], SOFT[3])
	row.lock = CreateFrame("Button", nil, row)
	row.lock:SetSize(LOCK + 6, ROW)
	row.lock:SetPoint("RIGHT", row, "RIGHT", -2, 0)
	row.lock:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	row.lock.icon = row.lock:CreateTexture(nil, "ARTWORK")
	row.lock.icon:SetTexture(MEDIA .. "IconLock")
	row.lock.icon:SetSize(LOCK, LOCK)
	row.lock.icon:SetPoint("CENTER")
	row.lock:SetScript("OnClick", OnLockClick)
	row.lock:SetScript("OnEnter", function(self)
		local parent = self:GetParent()
		parent.light:Show()
		PaintLock(parent)
		if ns.ShowTip then
			ns.ShowTip(self, function(tooltip)
				tooltip:AddLine("Kept when collecting", SOFT[1], SOFT[2], SOFT[3])
				tooltip:AddLine(MUTED .. "Click: this mail. Right click: everything from its sender, or of its kind.|r",
					nil, nil, nil, true)
			end, "ANCHOR_TOP")
		end
	end)
	row.lock:SetScript("OnLeave", function(self)
		OnRowLeave(self:GetParent())
	end)
	row.money = Text(row, "GameFontHighlightSmall", SOFT)
	row.money:SetPoint("TOPRIGHT", row.lock, "TOPLEFT", -4, -4)
	row.money:SetJustifyH("RIGHT")
	row.meta = Text(row, "GameFontHighlightSmall", MUTED_RGB)
	row.meta:SetPoint("BOTTOMRIGHT", row.lock, "BOTTOMLEFT", -4, 4)
	row.meta:SetJustifyH("RIGHT")
	row.sender = Text(row, "GameFontHighlight")
	row.sender:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 2)
	row.sender:SetPoint("RIGHT", row.money, "LEFT", -8, 0)
	row.sender:SetWordWrap(false)
	row.subject = Text(row, "GameFontHighlightSmall", MUTED_RGB)
	row.subject:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, -2)
	row.subject:SetPoint("RIGHT", row.meta, "LEFT", -8, 0)
	row.subject:SetWordWrap(false)
	row:SetScript("OnEnter", OnRowEnter)
	row:SetScript("OnLeave", OnRowLeave)
	row:SetScript("OnClick", OnRowClick)
	rows[index] = row
	return row
end

-- Under the money: what else it holds and its time; a COD's price in a quiet red when you can't pay it.
local function Meta(mail)
	local words = {}
	if mail.gm then words[#words + 1] = GOLD_CODE .. "GM|r" end
	if mail.cod > 0 then words[#words + 1] = "COD " .. Coins(mail.cod, mail.cod > Money()) end
	if mail.items > 1 then words[#words + 1] = mail.items .. " items" end
	words[#words + 1] = Days(mail.days)
	return table.concat(words, "  ·  ")
end

local function Fill(row, mail)
	row.mail = mail
	row.icon:SetTexture(mail.icon)
	row.count:SetText(mail.firstCount and mail.firstCount > 1 and mail.firstCount or "")
	local who = mail.sender or "?"
	row.sender:SetText((mail.kind == "alts" and GOLD_CODE or ns.SOFT) .. who .. "|r")
	row.subject:SetText(mail.short or mail.subject)
	row.money:SetText(mail.money > 0 and Coins(mail.money) or "")
	row.meta:SetText(Meta(mail))
	-- (locked: dimmed, it stays; read: a little quieter than one not opened yet)
	local locked = Locked(mail) ~= nil
	local dim = locked and 0.5 or mail.read and 0.85 or 1
	row.icon:SetDesaturated(locked)
	for _, part in ipairs({ row.icon, row.sender, row.subject, row.money, row.meta }) do part:SetAlpha(dim) end
	PaintLock(row)
	row:Show()
end

-- An unfolded mail: its letter, its items, and what to do with it -----------------------------------------------------

local function Cell(index)
	local cell = detail.cells[index]
	if cell then return cell end
	cell = CreateFrame("Button", nil, detail)
	cell:SetSize(CELL, CELL)
	cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local ground = cell:CreateTexture(nil, "BACKGROUND")
	ground:SetAllPoints()
	ground:SetColorTexture(1, 1, 1, 0.05)
	cell.icon = cell:CreateTexture(nil, "ARTWORK")
	cell.icon:SetPoint("TOPLEFT", 1, -1)
	cell.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	cell.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	cell.count = cell:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	cell.count:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -1, 1)
	cell:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		Safe(GameTooltip.SetInboxItem, GameTooltip, self.mail.index, self.slot)
		if self.mail.cod > 0 then Safe(G("SetTooltipMoney"), GameTooltip, self.mail.cod) end
		GameTooltip:Show()
	end)
	cell:SetScript("OnLeave", HideTooltip)
	cell:SetScript("OnClick", function(self) TakeItem(self.mail, self.slot) end)
	detail.cells[index] = cell
	return cell
end

local function MakeDetail()
	detail = CreateFrame("Frame", nil, child)
	detail.cells = {}
	local ground = detail:CreateTexture(nil, "BACKGROUND")
	ground:SetAllPoints()
	ground:SetColorTexture(1, 1, 1, 0.03)
	detail.text = Text(detail, "GameFontHighlightSmall", SOFT)
	detail.text:SetPoint("TOPLEFT", detail, "TOPLEFT", 12, -8)
	detail.text:SetPoint("RIGHT", detail, "RIGHT", -12, 0)
	detail.text:SetWordWrap(true)
	detail.take = Word(detail, "", function(self) if self.mail then Safe(G("TakeInboxMoney"), self.mail.index) end end)
	detail.reply = Word(detail, "reply", function(self) if self.mail then Reply(self.mail) end end, function(tooltip)
		tooltip:AddLine("Reply", SOFT[1], SOFT[2], SOFT[3])
		tooltip:AddLine(MUTED .. "On the send page, to its sender|r", nil, nil, nil, true)
	end)
	detail.remove = Word(detail, "delete", function(self) if self.mail then Remove(self.mail) end end)
end

-- The unfolded mail laid out under its row; its height.
local function Unfold(mail, row)
	if not detail then MakeDetail() end
	detail:ClearAllPoints()
	detail:SetPoint("TOPLEFT", row, "BOTTOMLEFT", 0, 0)
	detail:SetPoint("RIGHT", child, "RIGHT", 0, 0)
	-- (read: the mail counts as opened)
	local body = Clean(Safe(G("GetInboxText"), mail.index))
	body = type(body) == "string" and strtrim(body) or ""
	detail.text:SetText(body)
	local y = 8
	if body ~= "" then y = y + math.ceil(Clean(Safe(detail.text.GetStringHeight, detail.text)) or 12) + 8 end
	local across = math.max(1, math.floor((WIDTH - 36) / (CELL + 4)))
	local shown = 0
	for slot = 1, ATTACHMENTS do
		if Clean(Safe(G("HasInboxItem"), mail.index, slot)) then
			local _, _, icon, count = Safe(G("GetInboxItem"), mail.index, slot)
			shown = shown + 1
			local cell = Cell(shown)
			cell.mail, cell.slot = mail, slot
			cell.icon:SetTexture(Clean(icon))
			count = Clean(count)
			cell.count:SetText(type(count) == "number" and count > 1 and count or "")
			cell:ClearAllPoints()
			cell:SetPoint("TOPLEFT", detail, "TOPLEFT", 12 + ((shown - 1) % across) * (CELL + 4),
				-y - math.floor((shown - 1) / across) * (CELL + 4))
			cell:Show()
		end
	end
	for index = shown + 1, #detail.cells do detail.cells[index]:Hide() end
	if shown > 0 then y = y + math.ceil(shown / across) * (CELL + 4) + 4 end
	-- the words: take its money, reply, delete or return
	local previous
	local function Put(word, show)
		word.mail = mail
		word:SetShown(show)
		if not show then return end
		word:ClearAllPoints()
		if previous then word:SetPoint("LEFT", previous, "RIGHT", 8, 0)
		else word:SetPoint("TOPLEFT", detail, "TOPLEFT", 9, -y) end
		previous = word
	end
	detail.take:SetWords("take " .. Coins(mail.money))
	Put(detail.take, mail.money > 0)
	Put(detail.reply, mail.reply and mail.sender ~= nil and not mail.gm)
	local can = Clean(Safe(G("InboxItemCanDelete"), mail.index))
	detail.remove:SetWords(can and "delete" or "return")
	Put(detail.remove, true)
	y = y + 26
	detail:SetHeight(y)
	detail:Show()
	return y
end

-- The list, the header and the foot ------------------------------------------------------------------------------------

-- (the list longer than its room: a thin gold line tells where)
local function Thumb()
	local below = math.max(0, (child:GetHeight() or 0) - (scroll:GetHeight() or 0))
	local seen = scroll:GetHeight() or 0
	if below <= 0 or seen <= 0 then return win.thumb:Hide() end
	local length = math.max(24, seen * seen / (below + seen))
	local at = (seen - length) * (scroll:GetVerticalScroll() / below)
	win.thumb:ClearAllPoints()
	win.thumb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 3, -at)
	win.thumb:SetHeight(length)
	win.thumb:Show()
end

-- The header: the ways of collecting, each only when it would take something (and "stop" while it does); on the
-- send page only "stop".
local function Head(list)
	local takes = Takes(list)
	local inbox = page == "inbox" and not run
	win.title:SetText(page == "send" and (G("SENDMAIL") or "Send Mail") or (G("INBOX") or "Inbox"))
	win.stop:SetShown(run ~= nil)
	win.all:SetShown(inbox and takes.all > takes.collect)
	win.collect:SetShown(inbox and takes.collect > 0)
	-- (money alone: only when collecting would take items too)
	win.money:SetShown(inbox and takes.money > 0 and takes.items > 0)
	local previous = win.close
	for _, word in ipairs({ win.stop, win.all, win.collect, win.money }) do
		if word:IsShown() then
			word:ClearAllPoints()
			word:SetPoint("RIGHT", previous, "LEFT", -4, 0)
			previous = word
		end
	end
	win.title:SetPoint("RIGHT", previous, "LEFT", -8, 0)
end

-- The foot: "send" (on the send page: "inbox"), then from the right your money and what the mails hold.
local function Foot(list)
	win.send:SetWords(page == "send" and "inbox" or "send")
	local money, items = 0, 0
	for _, mail in ipairs(list) do
		money, items = money + mail.money, items + mail.items
	end
	win.cash:SetText(Coins(Money()))
	local words = {}
	if money > 0 then words[#words + 1] = Coins(money) end
	if items > 0 then words[#words + 1] = items == 1 and "1 item" or (items .. " items") end
	win.held:SetText(words[1] and page == "inbox" and (MUTED .. "in mail|r  " .. table.concat(words, MUTED .. "  ·  |r"))
		or "")
end

-- Its size: as many rows as the most mails seen this visit (at least FEWEST, at most MOST).
local function Layout(count)
	tallest = math.max(tallest, count)
	local lines = math.max(FEWEST, math.min(MOST, tallest))
	scroll:SetHeight(lines * ROW)
	win:SetHeight(HEAD + lines * ROW + 4 + FOOT)
end

Draw = function()
	if not (win and win:IsShown()) then return end
	local list, shown, total = Inbox()
	Layout(#list)
	Head(list)
	Foot(list)
	-- (the send page: drawn by MailSend.lua, where the list was)
	scroll:SetShown(page == "inbox")
	if page == "send" then
		win.thumb:Hide()
		win.empty:Hide()
		if ns.MailSend then ns.MailSend.Draw() end
		return
	end
	local y, found = 0, false
	for index, mail in ipairs(list) do
		local row = Row(index)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
		row:SetPoint("RIGHT", child, "RIGHT", 0, 0)
		Fill(row, mail)
		y = y + ROW
		if not found and Same(mail, unfolded) then
			found = true
			y = y + Unfold(mail, row)
		end
	end
	for index = #list + 1, #rows do
		rows[index].mail = nil
		rows[index]:Hide()
	end
	if not found then
		unfolded = nil
		if detail then detail:Hide() end
	end
	-- (more than the client shows at once: the game fetches them as these go)
	if total > shown then
		win.more:ClearAllPoints()
		win.more:SetPoint("TOP", child, "TOPLEFT", (WIDTH - 12) / 2, -y - 8)
		win.more:SetText(("%d more mails come as these go"):format(total - shown))
		win.more:Show()
		y = y + 30
	else
		win.more:Hide()
	end
	child:SetHeight(math.max(1, y))
	local below = math.max(0, child:GetHeight() - (scroll:GetHeight() or 0))
	if scroll:GetVerticalScroll() > below then scroll:SetVerticalScroll(below) end
	win.empty:SetText(checked and "No mail" or "Checking the mail...")
	win.empty:SetShown(list[1] == nil)
	Thumb()
end

-- Beside Serene's bags (their foot level with its), or where the game's window opens.
local function Place()
	win:ClearAllPoints()
	local bags = G("SereneBags")
	if bags and bags:IsShown() then
		win:SetPoint("BOTTOMRIGHT", bags, "BOTTOMLEFT", -10, 0)
	else
		win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
	end
end

local function MakeWindow()
	win = CreateFrame("Frame", "SereneMail", UIParent)
	win:SetFrameStrata("MEDIUM")
	win:SetToplevel(true)
	win:SetClampedToScreen(true)
	win:EnableMouse(true)
	win:SetSize(WIDTH, 300)
	win:Hide()

	local ground = win:CreateTexture(nil, "BACKGROUND", nil, -8)
	ground:SetAllPoints()
	ground:SetColorTexture(INK[1], INK[2], INK[3], GLASS)
	local rule = win:CreateTexture(nil, "BORDER")
	rule:SetHeight(1)
	rule:SetPoint("TOPLEFT")
	rule:SetPoint("TOPRIGHT")
	rule:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.45)

	-- the header: "Mail"; the ways of collecting; a quiet cross
	win.close = Word(win, "×", function() win:Hide() end)
	win.close:SetPoint("TOPRIGHT", win, "TOPRIGHT", -PAD + 3, -7)
	win.title = Text(win, "GameFontNormal")
	win.title:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -9)
	win.title:SetWordWrap(false)
	win.money = Word(win, "money", function() Collect("money") end, function(tooltip)
		tooltip:AddLine("Take the money", SOFT[1], SOFT[2], SOFT[3])
		tooltip:AddLine(MUTED .. "From every mail not locked; the items stay|r", nil, nil, nil, true)
	end)
	win.collect = Word(win, "collect", function() Collect("collect") end, function(tooltip)
		tooltip:AddLine("Collect", SOFT[1], SOFT[2], SOFT[3])
		tooltip:AddLine(MUTED .. "Money and items from every mail not locked (COD and a GM's mail: by hand)|r",
			nil, nil, nil, true)
	end)
	win.all = Word(win, "all", function() Collect("all") end, function(tooltip)
		tooltip:AddLine("Collect all", SOFT[1], SOFT[2], SOFT[3])
		tooltip:AddLine(MUTED .. "The locked mails too|r", nil, nil, nil, true)
	end)
	win.stop = Word(win, "stop", function() Stop() end)
	win.stop.on = true
	win.stop:Paint()

	-- the list
	scroll = CreateFrame("ScrollFrame", nil, win)
	scroll:SetPoint("TOPLEFT", win, "TOPLEFT", 6, -HEAD)
	scroll:SetPoint("TOPRIGHT", win, "TOPRIGHT", -6, -HEAD)
	child = CreateFrame("Frame", nil, scroll)
	child:SetSize(WIDTH - 12, 1)
	scroll:SetScrollChild(child)
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local below = math.max(0, child:GetHeight() - (self:GetHeight() or 0))
		self:SetVerticalScroll(math.max(0, math.min(below, self:GetVerticalScroll() - delta * ROW * 3)))
		Thumb()
	end)
	win.thumb = win:CreateTexture(nil, "OVERLAY")
	win.thumb:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.5)
	win.thumb:SetWidth(2)
	win.thumb:Hide()
	win.empty = Text(win, "GameFontHighlightSmall", MUTED_RGB)
	win.empty:SetPoint("TOP", scroll, "TOP", 0, -24)
	win.more = Text(child, "GameFontHighlightSmall", MUTED_RGB)

	-- the foot: a hairline, "send", what the mails hold, your money
	local line = win:CreateTexture(nil, "BORDER")
	line:SetHeight(1)
	line:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", PAD, FOOT - 2)
	line:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -PAD, FOOT - 2)
	line:SetColorTexture(1, 1, 1, 0.06)
	win.send = Word(win, "send", function() Page(page == "send" and "inbox" or "send") end, function(tooltip)
		tooltip:AddLine(page == "send" and "Back to the inbox" or "Send a mail", SOFT[1], SOFT[2], SOFT[3])
	end)
	win.send:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", PAD - 3, 9)
	win.cash = Text(win, "GameFontHighlightSmall", SOFT)
	win.cash:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -PAD, 13)
	win.held = Text(win, "GameFontHighlightSmall", SOFT)
	win.held:SetPoint("RIGHT", win.cash, "LEFT", -12, 0)
	win.held:SetJustifyH("RIGHT")
	if ns.MailSend then win.sendPage = ns.MailSend.Make(win) end

	win:SetScript("OnShow", function() Place() Draw() end)
	-- (closed by you, its cross or Escape: the mailbox closes, as with the game's window)
	win:SetScript("OnHide", function()
		HideTooltip()
		if ns.BagMenuHide then ns.BagMenuHide() end
		if run then Stop() end
		if not leaving and open then Safe(G("CloseMail")) end
	end)
	tinsert(UISpecialFrames, "SereneMail")
end

-- A visit ----------------------------------------------------------------------------------------------------------------

local function Visit(on)
	open = on
	if ns.MailSend then ns.MailSend.Reset() end
	if on then
		checked, unfolded, tallest = false, nil, 0
		if win then Page("inbox") end
		if Wanted() then
			Aside(true)
			-- (the game's window may come a moment after the event)
			-- (and the bags, opened by the game with it, to stand beside)
			C_Timer.After(0, function()
				if not (open and Wanted()) then return end
				Aside(true)
				if win and win:IsShown() then Place() end
			end)
			if not win then MakeWindow() end
			if scroll then scroll:SetVerticalScroll(0) end
			if win:IsShown() then Draw() else win:Show() end
		end
	else
		if run then Stop() end
		if win then Page("inbox") end
		HideWindow()
	end
end

-- Events -------------------------------------------------------------------------------------------------------------------

local ticker = CreateFrame("Frame")
ticker:Hide()
ticker:SetScript("OnUpdate", function(self)
	self:Hide()
	Draw()
end)

local function Soon()
	if win and win:IsShown() then ticker:Show() end
end

local function OnEvent(_, event, kind)
	if ns.MailSend then ns.MailSend.OnEvent(event) end
	if event == "MAIL_SHOW" then
		if not open then Visit(true) end
	elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_SHOW" then
		local mail = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.MailInfo
		if not open and mail and kind == mail then Visit(true) end
	elseif event == "MAIL_CLOSED" then
		if open then Visit(false) end
	elseif event == "PLAYER_INTERACTION_MANAGER_FRAME_HIDE" then
		local mail = Enum and Enum.PlayerInteractionType and Enum.PlayerInteractionType.MailInfo
		if open and mail and kind == mail then Visit(false) end
	elseif event == "MAIL_INBOX_UPDATE" then
		checked = true
		if run then run.waiting = false end
		Prune(Inbox())
		Soon()
	elseif event == "MAIL_FAILED" then
		-- (the server refused the last take: it is left, the rest go on)
		if run then
			if run.last then run.skip[run.last] = true end
			run.waiting = false
		end
		Soon()
	elseif open then
		Soon()
	end
end

local function Init()
	local events = CreateFrame("Frame")
	for _, event in ipairs({ "MAIL_SHOW", "MAIL_CLOSED", "MAIL_INBOX_UPDATE", "MAIL_FAILED", "MAIL_SUCCESS",
		"MAIL_SEND_INFO_UPDATE", "MAIL_SEND_SUCCESS", "PLAYER_MONEY", "BAG_UPDATE_DELAYED", "GET_ITEM_INFO_RECEIVED", "PLAYER_INTERACTION_MANAGER_FRAME_SHOW",
		"PLAYER_INTERACTION_MANAGER_FRAME_HIDE" }) do
		pcall(events.RegisterEvent, events, event)
	end
	events:SetScript("OnEvent", OnEvent)
	local frame = G("MailFrame")
	if frame then
		Unlist()
		-- (out of sight before its first frame is drawn, and each time the game places its windows again)
		frame:HookScript("OnShow", function()
			if not open then return Visit(true) end
			Aside(Wanted())
		end)
		if G("UpdateUIPanelPositions") then
			hooksecurefunc("UpdateUIPanelPositions", function()
				if open and Wanted() then Aside(true) end
			end)
		end
		-- (the game's window put away by itself: the visit ends with it; looked at a frame later, so a hide and show
		-- again at once is no end)
		frame:HookScript("OnHide", function()
			C_Timer.After(0, function()
				if open and not frame:IsShown() then Visit(false) end
				Unlist() -- (the setting switched during the visit)
			end)
		end)
	end
end

-- (switched in the settings, even at a mailbox: the window chosen now is the one shown)
local function OnRefresh()
	Unlist()
	if not Wanted() then
		Aside(false)
		HideWindow()
	elseif open then
		Aside(true)
		if not win then MakeWindow() end
		if not win:IsShown() then win:Show() end
	end
	if win and win:IsShown() then
		Place()
		Draw()
	end
end

ns.MailInbox, ns.MailLocked, ns.MailCollect = Inbox, Locked, Collect -- (tests)

-- (the window's measures and words, for the send page: MailSend.lua)
ns.mail = { G = G, Word = Word, Text = Text, HideTooltip = HideTooltip, PAD = PAD, WIDTH = WIDTH, HEAD = HEAD,
	FOOT = FOOT }

-- (/serene debug: the mailbox, the game's window, the locks, collecting)
function ns.MailDebug()
	local list, shown, total = Inbox()
	local frame = G("MailFrame")
	local locks = Locks()
	local senders, kinds = 0, 0
	for _ in pairs(locks.senders) do senders = senders + 1 end
	for _ in pairs(locks.kinds) do kinds = kinds + 1 end
	ns.Print(("mail: %s; %d of %d mails read (%d shown by the client), the server %s; the game's window %s%s; "
		.. "locks: %d mails, %d senders, %d kinds; %s"):format(open and "at a mailbox" or "no mailbox open", #list,
		total, shown, checked and "has answered" or "not yet", frame and (frame:IsShown() and "shown" or "hidden")
		or "missing", kept and ", aside" or "", #locks.mails, senders, kinds,
		run and ("collecting (" .. run.mode .. ")") or "not collecting"))
	if ns.MailSend then ns.Print("mail: " .. page .. " page; " .. ns.MailSend.Debug()) end
end

table.insert(ns.modules, { init = Init, refresh = OnRefresh })

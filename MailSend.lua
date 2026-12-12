local _, ns = ...
local Safe, Clean = ns.Safe, ns.Clean

-- The send page of Serene's mail window ("send" in its foot; Mail.lua draws the window and the inbox, this the page):
-- * To whom: as you type, the game's names (friends, guild, group); "names": your characters on this realm and the
--   last you wrote to. A subject (the first item's name, while you write none) and the letter.
-- * Twelve cells for what goes with it: right-click an item in the bags, or drop one on the page; Shift-right-click
--   one in Serene's bags: every stack of it, as many as there are cells. A click on an attached item: back to the bags.
-- * Money sent with it, or asked for it (COD: with items only); the postage, red when you can't pay; "send".
-- Once sent, the page is cleared but for the name: the next mail goes to the same person.
-- The game's own sending underneath: what is attached, the postage, its confirmations.

local mail = ns.mail -- (the window's measures: Mail.lua)
local G = mail.G
local Window = ns.Window -- (what Serene's windows share: Window.lua)
local Word, Text, HideTooltip = Window.Word, Window.Text, Window.HideTooltip
local PAD, WIDTH = mail.PAD, mail.WIDTH
local SOFT, MUTED_RGB, MUTED = ns.SOFT_RGB, ns.MUTED_RGB, ns.MUTED

local Items = ns.Items
local Coins = Items.Coins
local Container = C_Container or {}

local CELLS = rawget(_G, "ATTACHMENTS_MAX_SEND") or 12
local CELL, CELL_GAP = 26, 5
local FIELD = 20                 -- a field's height
local LABEL = 50                 -- room for a field's label
local RECENT = 8                 -- names kept as written to
local LETTERS = 500              -- the letter's length at most, as the game's
local MAX_COD = (rawget(_G, "MAX_COD_AMOUNT") or 10000) * 10000
local COIN = "|TInterface\\MoneyFrame\\UI-%sIcon:0:0:2:0|t"

local page
local cod = false     -- the money asked for on delivery, not sent
local sending         -- the name a mail is on its way to (until the server answers)
local auto = ""       -- the subject the first item gave (replaced while it stays so)
local Paint           -- (below)

local function Money() return Clean(Safe(GetMoney)) or 0 end

local function Words(box) return strtrim(box:GetText() or "") end

local function Copper()
	local function Number(box) return tonumber(box:GetText() or "") or 0 end
	return Number(page.gold) * 10000 + Number(page.silver) * 100 + Number(page.copper)
end

-- What is attached: { [cell] = { name, icon, count } }, and how many.
local function Attached()
	local list, count = {}, 0
	for index = 1, CELLS do
		if Clean(Safe(G("HasSendMailItem"), index)) then
			local name, _, icon, stack = Safe(G("GetSendMailItem"), index)
			list[index] = { name = Clean(name), icon = Clean(icon), count = Clean(stack) or 1 }
			count = count + 1
		end
	end
	return list, count
end

local function Postage() return Clean(Safe(G("GetSendMailPrice"))) or 0 end

-- Names written to --------------------------------------------------------------------------------------------------------

-- SereneDB.mailRecent: realm -> the names last written to, the newest first.
local function Recent()
	local realm = ns.Me()
	local all = ns.db.mailRecent
	if type(all) ~= "table" then
		all = {}
		ns.db.mailRecent = all
	end
	if type(all[realm]) ~= "table" then all[realm] = {} end
	return all[realm]
end

local function Remember(name)
	local list = Recent()
	for index = #list, 1, -1 do
		if type(list[index]) ~= "string" or list[index]:lower() == name:lower() then table.remove(list, index) end
	end
	table.insert(list, 1, name)
	while #list > RECENT do table.remove(list) end
end

local function SetName(name)
	page.to:SetText(name)
	page.to:ClearFocus()
	if Words(page.subject) == "" then page.subject:SetFocus() end
	Paint()
end

-- Your characters on this realm, then the names last written to.
local function NamesMenu(owner)
	if not ns.BagMenu then return end
	local rows, seen = {}, {}
	local _, me = ns.Me()
	local mine = {}
	local realm = ns.Inventory and ns.Inventory.Characters() or {}
	for name, character in pairs(realm) do
		if type(name) == "string" and name ~= me then mine[#mine + 1] = { name = name, class = character.class } end
	end
	table.sort(mine, function(a, b) return a.name < b.name end)
	if mine[1] then rows[#rows + 1] = { text = "Your characters" } end
	for _, character in ipairs(mine) do
		seen[character.name:lower()] = true
		local hex = ns.Inventory.ClassHex(character.class)
		rows[#rows + 1] = { text = hex .. character.name .. "|r", action = function() SetName(character.name) end }
	end
	local recent = {}
	for _, name in ipairs(Recent()) do
		if type(name) == "string" and not seen[name:lower()] then recent[#recent + 1] = name end
	end
	if recent[1] then rows[#rows + 1] = { text = "Written to" } end
	for _, name in ipairs(recent) do
		rows[#rows + 1] = { text = name, action = function() SetName(name) end }
	end
	if not rows[1] then rows[1] = { text = "No names yet" } end
	ns.BagMenu(owner, rows)
end

-- Sending -------------------------------------------------------------------------------------------------------------------

-- Why it can't go yet, or nil.
local function Reason()
	if sending then return "On its way..." end
	if Words(page.to) == "" then return "To whom? A name first" end
	if Words(page.subject) == "" then return "A subject first" end
	local copper = Copper()
	if cod and copper > MAX_COD then return "COD: " .. Coins(MAX_COD) .. " at most" end
	if Postage() + (cod and 0 or copper) > Money() then return "Not enough money" end
end

local function Send()
	if Reason() then return end
	local to, copper = Words(page.to), Copper()
	Safe(G("SetSendMailCOD"), 0)
	Safe(G("SetSendMailMoney"), 0)
	if copper > 0 then Safe(G(cod and "SetSendMailCOD" or "SetSendMailMoney"), copper) end
	for _, box in ipairs(page.fields) do box:ClearFocus() end
	sending = to
	Safe(G("SendMail"), to, Words(page.subject), page.body:GetText() or "")
	Paint()
end

-- (sent: cleared but for the name, for the next mail to the same person)
local function Sent()
	Remember(sending)
	sending = nil
	page.subject:SetText("")
	page.body:SetText("")
	for _, box in ipairs({ page.gold, page.silver, page.copper }) do box:SetText("") end
	cod, auto = false, ""
	-- (the game clears its own page and puts the keys in its name field, out of sight: they are given back)
	C_Timer.After(0, function()
		local box = G("SendMailNameEditBox")
		if box and box:HasFocus() and page:IsShown() then box:ClearFocus() end
	end)
end

-- The page --------------------------------------------------------------------------------------------------------------

-- The money words, the postage and "send": what can go now.
Paint = function()
	if not (page and page:IsShown()) then return end
	local _, count = Attached()
	if count == 0 then cod = false end
	page.money.on, page.cod.on = not cod, cod
	page.money:Paint()
	page.cod:Paint()
	page.cod:SetAlpha(count > 0 and 1 or 0.4)
	local postage = Postage()
	page.postage:SetText(MUTED .. "postage|r " .. Coins(postage, postage > Money()))
	page.send.on = Reason() == nil
	page.send:Paint()
end

-- The cells from what is attached; the subject from the first item while it is the item's.
local function Draw()
	if not (page and page:IsShown()) then return end
	local list = Attached()
	local title
	for index = 1, CELLS do
		local cell, item = page.cells[index], list[index]
		cell.icon:SetTexture(item and item.icon or nil)
		cell.count:SetText(item and item.count > 1 and item.count or "")
		if item and not title and item.name then
			title = item.count > 1 and ("%s (%d)"):format(item.name, item.count) or item.name
		end
	end
	local subject = page.subject:GetText() or ""
	if title and (subject == "" or subject == auto) then
		page.subject:SetText(title)
		auto = title
	elseif not title and auto ~= "" and subject == auto then
		page.subject:SetText("")
		auto = ""
	end
	Paint()
end

-- The first cell free, not one of those just filled.
local function Free(filled)
	for index = 1, CELLS do
		if not filled[index] and not Clean(Safe(G("HasSendMailItem"), index)) then return index end
	end
end

-- Every stack of this item from the bags onto the mail, as many as there are free cells (never a bound one: it can't
-- be sent). True when the click was the page's.
local function AttachAll(bag, slot)
	if not (page and page:IsShown()) then return false end
	local id = Clean(Safe(Container.GetContainerItemID, bag, slot))
	if not id then return false end
	-- (Shift on the game's item button opens its split popup first: not wanted here)
	local split = G("StackSplitFrame")
	if split and split:IsShown() then split:Hide() end
	if Clean(Safe(G("CursorHasItem"))) then return true end
	local filled = {}
	for _, from in ipairs(Items.Bags()) do
		for at = 1, Items.NumSlots(from) do
			local free = Free(filled)
			if not free then return true end
			local info = Safe(Container.GetContainerItemInfo, from, at)
			if type(info) == "table" and Clean(info.itemID) == id and not Clean(info.isLocked) and not Clean(info.isBound) then
				Safe(Container.PickupContainerItem, from, at)
				Safe(G("ClickSendMailItemButton"), free)
				filled[free] = true
				-- (the mail refused it: it goes back, and so does the rest)
				if Clean(Safe(G("CursorHasItem"))) then
					Safe(G("ClearCursor"))
					return true
				end
			end
		end
	end
	return true
end

local function OnCellClick(cell, button)
	local index = cell:GetID()
	if Clean(Safe(G("CursorHasItem"))) then return Safe(G("ClickSendMailItemButton"), index) end
	if not Clean(Safe(G("HasSendMailItem"), index)) then return end
	if IsModifiedClick() then
		local link = Clean(Safe(G("GetSendMailItemLink"), index))
		if link and Safe(G("HandleModifiedItemClick"), link) then return end
	end
	-- (back into the bags, not onto the cursor)
	Safe(G("ClickSendMailItemButton"), index, true)
end

local function Cell(index)
	local cell = CreateFrame("Button", nil, page)
	cell:SetSize(CELL, CELL)
	cell:SetID(index)
	cell:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	cell:RegisterForDrag("LeftButton")
	local ground = cell:CreateTexture(nil, "BACKGROUND")
	ground:SetAllPoints()
	ground:SetColorTexture(1, 1, 1, 0.05)
	cell.icon = cell:CreateTexture(nil, "ARTWORK")
	cell.icon:SetPoint("TOPLEFT", 1, -1)
	cell.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	cell.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	cell.count = cell:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
	cell.count:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -1, 1)
	cell:SetScript("OnClick", OnCellClick)
	-- (dragged away: onto the cursor, as the game's cell does; dropped on: attached here)
	cell:SetScript("OnDragStart", function(self) Safe(G("ClickSendMailItemButton"), self:GetID()) end)
	cell:SetScript("OnReceiveDrag", function(self) Safe(G("ClickSendMailItemButton"), self:GetID()) end)
	cell:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if Clean(Safe(G("HasSendMailItem"), self:GetID())) then
			Safe(GameTooltip.SetSendMailItem, GameTooltip, self:GetID())
			if ns.TipHint then ns.TipHint(GameTooltip, "Click: back to the bags") end
		else
			GameTooltip:AddLine("Sent with it", SOFT[1], SOFT[2], SOFT[3])
			GameTooltip:AddLine(MUTED .. "Right-click an item in your bags, or drop one here. Shift-right-click in "
				.. "Serene's bags: every stack of it.|r", nil, nil, nil, true)
		end
		GameTooltip:Show()
	end)
	cell:SetScript("OnLeave", HideTooltip)
	return cell
end

-- A field in glass. (template: the game's, for its names as you type)
local function Field(letters, template)
	local ok, box = pcall(CreateFrame, "EditBox", nil, page, template)
	if not ok or not box then box = CreateFrame("EditBox", nil, page) end
	box:SetAutoFocus(false)
	box:SetFontObject("GameFontHighlightSmall")
	box:SetHeight(FIELD)
	box:SetMaxLetters(letters)
	box:SetTextInsets(6, 6, 0, 0)
	local ground = box:CreateTexture(nil, "BACKGROUND")
	ground:SetAllPoints()
	ground:SetColorTexture(1, 1, 1, 0.06)
	return box
end

local function Label(text, box)
	local label = Text(page, "GameFontHighlightSmall", MUTED_RGB)
	label:SetPoint("RIGHT", box, "LEFT", -8, 0)
	label:SetText(text)
	return label
end

-- Tab and Shift-Tab: the next field, or the one before.
local function Next(box)
	local fields = page.fields
	for index, field in ipairs(fields) do
		if field == box then
			local step = IsShiftKeyDown() and -1 or 1
			fields[(index - 1 + step) % #fields + 1]:SetFocus()
			return
		end
	end
end

local function Plain(box)
	box:SetScript("OnTabPressed", Next)
	box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	box:SetScript("OnTextChanged", function() Paint() end)
end

-- The name field: the game's names as you type (its own scripts, as its send page sets them), then the page's.
local function NameField()
	local box = Field(77, "AutoCompleteEditBoxTemplate")
	local function Auto(name, ...)
		local fn = G(name)
		return fn and Safe(fn, box, ...) or false
	end
	local list = G("AUTOCOMPLETE_LIST")
	local source = C_AutoComplete and C_AutoComplete.GetAutoCompleteResults
	if type(list) == "table" and type(list.MAIL) == "table" and source then
		Auto("AutoCompleteEditBox_SetAutoCompleteSource", source, list.MAIL.include, list.MAIL.exclude)
	end
	box:SetScript("OnTabPressed", function(self) if not Auto("AutoCompleteEditBox_OnTabPressed") then Next(self) end end)
	box:SetScript("OnEnterPressed", function(self)
		if not Auto("AutoCompleteEditBox_OnEnterPressed") then page.subject:SetFocus() end
	end)
	box:SetScript("OnEscapePressed", function(self)
		if not Auto("AutoCompleteEditBox_OnEscapePressed") then self:ClearFocus() end
	end)
	box:SetScript("OnTextChanged", function(_, userInput)
		Auto("AutoCompleteEditBox_OnTextChanged", userInput)
		Paint()
	end)
	box:SetScript("OnChar", function() Auto("AutoCompleteEditBox_OnChar") end)
	box:SetScript("OnEditFocusLost", function() Auto("AutoCompleteEditBox_OnEditFocusLost") end)
	box:SetScript("OnArrowPressed", function(_, key) Auto("AutoCompleteEditBox_OnArrowPressed", key) end)
	box:SetScript("OnKeyDown", function(_, key) Auto("AutoCompleteEditBox_OnKeyDown", key) end)
	box:SetScript("OnKeyUp", function(_, key) Auto("AutoCompleteEditBox_OnKeyUp", key) end)
	return box
end

-- The letter: a field of many lines in a frame that scrolls, the cursor kept in sight (the game's own helpers).
local function Letter()
	local frame = CreateFrame("ScrollFrame", nil, page)
	local ground = frame:CreateTexture(nil, "BACKGROUND")
	ground:SetAllPoints()
	ground:SetColorTexture(1, 1, 1, 0.04)
	local body = CreateFrame("EditBox", nil, frame)
	body:SetMultiLine(true)
	body:SetAutoFocus(false)
	body:SetFontObject("GameFontHighlightSmall")
	body:SetMaxLetters(LETTERS)
	body:SetTextInsets(6, 6, 4, 4)
	body:SetWidth(WIDTH - 2 * PAD - 4)
	body:SetHeight(FIELD)
	frame:SetScrollChild(body)
	body:SetScript("OnTabPressed", Next)
	body:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	body:SetScript("OnCursorChanged", function(self, x, y, w, h)
		Safe(G("ScrollingEdit_OnCursorChanged"), self, x, y, w, h)
	end)
	body:SetScript("OnUpdate", function(self, elapsed) Safe(G("ScrollingEdit_OnUpdate"), self, elapsed, frame) end)
	frame:EnableMouse(true)
	frame:SetScript("OnMouseDown", function() body:SetFocus() end)
	Window.Wheel(frame, body, 14)
	return frame, body
end

-- To whom, and the names to choose from; the subject.
local function MakeTo()
	page.names = Word(page, "names", function(self) NamesMenu(self) end, function(tooltip)
		tooltip:AddLine("Names", SOFT[1], SOFT[2], SOFT[3])
		tooltip:AddLine(MUTED .. "Your characters on this realm, and those you wrote to last|r", nil, nil, nil, true)
	end)
	page.names:SetPoint("TOPRIGHT", page, "TOPRIGHT", 3, -1)
	page.to = NameField()
	page.to:SetPoint("TOPLEFT", page, "TOPLEFT", LABEL, 0)
	page.to:SetPoint("RIGHT", page.names, "LEFT", -6, 0)
	Label("to", page.to)
	page.subject = Field(64)
	page.subject:SetPoint("TOPLEFT", page.to, "BOTTOMLEFT", 0, -6)
	page.subject:SetPoint("RIGHT", page, "RIGHT", 0, 0)
	Label("subject", page.subject)
	Plain(page.subject)
end

-- The foot: the money and what it means, "send" and the postage.
local function MakeFoot()
	page.money = Word(page, "money", function()
		cod = false
		Paint()
	end, function(tooltip)
		tooltip:AddLine("Money sent with it", SOFT[1], SOFT[2], SOFT[3])
	end)
	page.money:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", -3, 0)
	page.cod = Word(page, "COD", function()
		if select(2, Attached()) > 0 and (not (C_Mail and C_Mail.IsCODEnabled) or Clean(Safe(C_Mail.IsCODEnabled))) then
			cod = true
		end
		Paint()
	end, function(tooltip)
		tooltip:AddLine("Cash on delivery", SOFT[1], SOFT[2], SOFT[3])
		tooltip:AddLine(MUTED .. "Asked of them before they take the items (only with items)|r", nil, nil, nil, true)
	end)
	page.cod:SetPoint("LEFT", page.money, "RIGHT", 2, 0)
	page.gold = Field(6)
	page.gold:SetWidth(52)
	page.gold:SetPoint("LEFT", page.cod, "RIGHT", 8, 0)
	page.silver = Field(2)
	page.copper = Field(2)
	local previous = page.gold
	for _, part in ipairs({ { page.gold, "Gold" }, { page.silver, "Silver" }, { page.copper, "Copper" } }) do
		local box, coin = part[1], part[2]
		box:SetNumeric(true)
		Plain(box)
		if box ~= page.gold then
			box:SetWidth(30)
			box:SetPoint("LEFT", previous, "RIGHT", 16, 0)
		end
		local icon = Text(page, "GameFontHighlightSmall")
		icon:SetPoint("LEFT", box, "RIGHT", 1, 0)
		icon:SetText(COIN:format(coin))
		previous = box
	end
	page.send = Word(page, "send", Send, function(tooltip)
		local reason = Reason()
		tooltip:AddLine("Send it", SOFT[1], SOFT[2], SOFT[3])
		if reason then tooltip:AddLine(MUTED .. reason .. "|r", nil, nil, nil, true) end
	end)
	page.send:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", 3, 0)
	page.postage = Text(page, "GameFontHighlightSmall", SOFT)
	page.postage:SetPoint("RIGHT", page.send, "LEFT", -8, 0)
end

-- The cells for what goes with it, above the foot.
local function MakeCells()
	page.cells = {}
	for index = 1, CELLS do
		local cell = Cell(index)
		cell:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", (index - 1) * (CELL + CELL_GAP), 18 + 8)
		page.cells[index] = cell
	end
end

local function Make(win)
	page = CreateFrame("Frame", nil, win)
	page:SetPoint("TOPLEFT", win, "TOPLEFT", PAD, -mail.HEAD)
	page:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -PAD, mail.FOOT + 4)
	page:EnableMouse(true)
	page:Hide()
	-- (an item dropped anywhere on the page: the first free cell)
	page:SetScript("OnReceiveDrag", function() Safe(G("ClickSendMailItemButton")) end)
	page:SetScript("OnMouseUp", function()
		if Clean(Safe(G("CursorHasItem"))) then Safe(G("ClickSendMailItemButton")) end
	end)

	MakeTo()
	-- from the foot up: the money and "send", the cells; the letter takes the room between
	MakeFoot()
	MakeCells()
	local letter, body = Letter()
	letter:SetPoint("TOPLEFT", page.subject, "BOTTOMLEFT", -LABEL, -8)
	letter:SetPoint("RIGHT", page, "RIGHT", 0, 0)
	letter:SetPoint("BOTTOM", page.cells[1], "TOP", 0, 8)
	page.body = body
	page.fields = { page.to, page.subject, body, page.gold, page.silver, page.copper }
	return page
end

-- Shown, with a name and a subject to begin with (a reply's); the game told, so a right-click in the bags attaches.
local function Show(name, subject)
	if not page then return end
	page:Show()
	Safe(G("SetSendMailShowing"), true)
	if name then page.to:SetText(name) end
	if subject then
		page.subject:SetText(subject)
		auto = ""
	end
	Draw()
	if Words(page.to) == "" then page.to:SetFocus()
	elseif Words(page.subject) == "" then page.subject:SetFocus()
	else page.body:SetFocus() end
end

local function Hide()
	if not page then return end
	for _, box in ipairs(page.fields) do box:ClearFocus() end
	if page:IsShown() then Safe(G("SetSendMailShowing"), false) end
	page:Hide()
	if ns.BagMenuHide then ns.BagMenuHide() end
end

local function OnEvent(event)
	if not page then return end
	if event == "MAIL_SEND_SUCCESS" then
		if sending then Sent() end
		Draw()
	elseif event == "MAIL_FAILED" then
		sending = nil
		Paint()
	elseif event == "MAIL_SEND_INFO_UPDATE" then
		Draw()
	elseif event == "PLAYER_MONEY" then
		Paint()
	end
end

-- A visit ended: nothing on its way any more.
local function Reset()
	sending = nil
	cod = false
end

local function Debug()
	if not page then return "send page not made" end
	local _, count = Attached()
	return ("send page %s, %d attached, %s, postage %d"):format(page:IsShown() and "shown" or "hidden", count,
		sending and ("on its way to " .. sending) or (Reason() or "ready"), Postage())
end

ns.MailSend = { Make = Make, Show = Show, Hide = Hide, Draw = Draw, OnEvent = OnEvent, Reset = Reset, Debug = Debug }
ns.MailAttachAll = AttachAll

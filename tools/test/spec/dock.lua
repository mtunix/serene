-- Window.lua's dock: the row of windows to the left of Serene's bags, their feet level, right to left the bank, then
-- the merchant's or the mailbox's; a window placed elsewhere left out, the rest closing up when one hides.

-- (the game's bag windows start closed, and its bag calls open and close them)
for _, name in ipairs({ "ContainerFrameCombinedBags" }) do _G[name]:Hide() end
for index = 1, NUM_CONTAINER_FRAMES do _G["ContainerFrame" .. index]:Hide() end
function OpenAllBags() ContainerFrameCombinedBags:Show() end
function CloseAllBags() ContainerFrameCombinedBags:Hide() end
function ToggleAllBags() ContainerFrameCombinedBags:SetShown(not ContainerFrameCombinedBags:IsShown()) end

local ns = wow.load()

local function Login(saved)
	wow.login(saved)
	wow.advance(0.5)
end

local function Bags() OpenAllBags() wow.advance(0.1) end

-- (the bank remembered: its word on the bags, from anywhere)
local function Bank()
	SereneBags.bankWord:GetScript("OnClick")(SereneBags.bankWord, "LeftButton")
	wow.advance(0.1)
end

local function Merchant()
	wow.merchant.open = true
	MerchantFrame:Show()
	wow.fire("MERCHANT_SHOW")
	wow.advance(0.2)
end

local function Mailbox()
	wow.mail = {}
	MailFrame:Show()
	wow.fire("MAIL_SHOW")
	wow.advance(0.2)
end

-- What a window hangs from, and how: "SereneBags BOTTOMLEFT -10 0" beside the bags, or "UIParent TOPLEFT 16 -116".
local function Hangs(win)
	local point, to, relative, x, y = win:GetPoint(1)
	if point ~= "BOTTOMRIGHT" or relative ~= "BOTTOMLEFT" then
		return ("%s %s %s %s"):format(to and to:GetName() or "?", tostring(point), tostring(x), tostring(y))
	end
	return ("%s %s %s %s"):format(to and to:GetName() or "?", relative, tostring(x), tostring(y))
end

test("the bank beside the bags; the merchant's window after it, beside the bags again once the bank closes", function()
	Login()
	Bags()
	Bank()
	eq(Hangs(SereneBank), "SereneBags BOTTOMLEFT -10 0")
	Merchant()
	eq(Hangs(SereneMerchant), "SereneBank BOTTOMLEFT -10 0")
	SereneBank:Hide()
	eq(Hangs(SereneMerchant), "SereneBags BOTTOMLEFT -10 0", "closed up")
	clean()
end)

test("the bank opened after the merchant's window: the bank next to the bags, the merchant's after it", function()
	Login()
	Bags()
	Merchant()
	eq(Hangs(SereneMerchant), "SereneBags BOTTOMLEFT -10 0")
	Bank()
	eq(Hangs(SereneBank), "SereneBags BOTTOMLEFT -10 0")
	eq(Hangs(SereneMerchant), "SereneBank BOTTOMLEFT -10 0")
	clean()
end)

test("the mailbox's window after the bank, not over it", function()
	Login()
	Bags()
	Bank()
	Mailbox()
	eq(Hangs(SereneMail), "SereneBank BOTTOMLEFT -10 0")
	clean()
end)

test("the bank where you put it: out of the row, the merchant's window beside the bags", function()
	Login({ bankAt = "free" })
	Bags()
	Bank()
	ok(not Hangs(SereneBank):find("^SereneBags"), Hangs(SereneBank))
	Merchant()
	eq(Hangs(SereneMerchant), "SereneBags BOTTOMLEFT -10 0")
	clean()
end)

test("the merchant's window where the game's opens: out of the row", function()
	Login({ merchantAt = "game" })
	Bags()
	Bank()
	Merchant()
	eq(Hangs(SereneMerchant), "UIParent TOPLEFT 16 -116")
	eq(Hangs(SereneBank), "SereneBags BOTTOMLEFT -10 0")
	clean()
end)

test("the mailbox's window with the bags closed: where the game's opens", function()
	Login()
	Mailbox()
	eq(Hangs(SereneMail), "UIParent TOPLEFT 16 -116")
	clean()
end)

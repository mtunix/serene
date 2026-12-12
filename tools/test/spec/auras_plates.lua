-- Auras.lua on nameplates: your debuffs on an enemy's plate, the game's own buttons dressed like the others (round,
-- the ring, the dark edge) with the square border art the game lays over them put away. The game times a plate's
-- swirl where Serene can't follow it, so that swirl itself becomes the darkening, over the icon and its ring.

local ns = wow.load({ "Core.lua", "Auras.lua" })

local MEDIA = "Interface\\AddOns\\Serene\\Media\\"

-- A plate as the game makes it: UnitFrame.AurasFrame holding a list of aura buttons, each with an Icon, a Cooldown, a
-- CountFrame with its Count, and an unnamed square border over them.
local function Plate(unit, n)
	local plate = CreateFrame("Frame", nil, WorldFrame)
	plate.namePlateUnitToken = unit
	plate.UnitFrame = CreateFrame("Frame", nil, plate)
	plate.UnitFrame.AurasFrame = CreateFrame("Frame", nil, plate.UnitFrame)
	plate.list = CreateFrame("Frame", nil, plate.UnitFrame.AurasFrame)
	plate.buttons = {}
	for index = 1, n or 1 do
		local b = CreateFrame("Frame", nil, plate.list)
		b:SetSize(20, 20)
		b.Icon = b:CreateTexture(nil, "ARTWORK")
		b.Icon:SetAllPoints()
		b.Icon:SetTexture(wow.secret(136207))
		b.Cooldown = CreateFrame("Cooldown", nil, b)
		b.CountFrame = CreateFrame("Frame", nil, b)
		b.CountFrame.Count = b.CountFrame:CreateFontString()
		b.border = b:CreateTexture(nil, "OVERLAY") -- (unnamed in the game: kept here only to find it again)
		plate.buttons[index] = b
	end
	table.insert(wow.nameplates, plate)
	return plate
end

-- (the square border's key is the stub's own: the game's has none, which is how Serene tells it)
local function Unkeyed(button)
	local border = button.border
	button.border = nil
	return border
end

local function Login(saved)
	wow.login(saved or {})
	wow.advance(0.2)
end

local function Added(plate)
	wow.fire("NAME_PLATE_UNIT_ADDED", plate.namePlateUnitToken)
	wow.advance(0.1)
end

test("a plate's aura dressed: its icon lifted onto a face, round, the game's square border put away", function()
	Login()
	local plate = Plate("nameplate1")
	local b = plate.buttons[1]
	local border = Unkeyed(b)
	Added(plate)
	ok(b.Icon:GetParent() ~= b, "the icon on a face of Serene's")
	eq(#wow.state(b.Icon).masks, 1, "round")
	no(border:IsVisible(), "the game's square border out of sight")
	ok(b.Icon:IsVisible(), "the icon seen")
	clean()
end)

test("the game's swirl made the darkening: reversed, dark, over the icon and its ring", function()
	Login()
	local plate = Plate("nameplate1")
	Added(plate)
	local look = wow.state(plate.buttons[1].Cooldown)
	eq(look.swipeColor, { 0, 0, 0, 0.55 })
	eq(look.swipeTexture, MEDIA .. "AuraDisc", "round")
	eq(look.drawSwipe, true)
	eq(look.drawEdge, false)
	eq(look.drawBling, false)
	ok(wow.calls(plate.buttons[1].Cooldown, "SetReverse")[1], "reversed")
	local _, to, _, x, y = plate.buttons[1].Cooldown:GetPoint(1)
	eq(to, plate.buttons[1].Icon)
	ok(x < 0 and y > 0, "out over the ring")
	clean()
end)

test("auras arriving on a plate already up: found by the look twice a second", function()
	Login()
	local plate = Plate("nameplate1")
	Added(plate)
	local late = CreateFrame("Frame", nil, plate.list)
	late.Icon = late:CreateTexture()
	late.Cooldown = CreateFrame("Cooldown", nil, late)
	wow.advance(0.6)
	ok(late.Icon:GetParent() ~= late, "dressed")
	ns.AurasDebug()
	ok(said("2 on nameplates %(1 plates up, 0 forbidden%)"), "counted once each")
	clean()
end)

test("square icons, no darkening: the look followed at once", function()
	Login()
	local plate = Plate("nameplate1")
	Added(plate)
	ns.db.auraShape, ns.db.auraDim = "square", false
	ns.Refresh()
	local look = wow.state(plate.buttons[1].Cooldown)
	eq(look.swipeTexture, "Interface\\Buttons\\WHITE8X8")
	eq(look.drawSwipe, false)
	eq(#wow.state(plate.buttons[1].Icon).masks, 0, "square")
	clean()
end)

test("auraPlates off: a plate's auras left to the game", function()
	Login({ auraPlates = false })
	local plate = Plate("nameplate1")
	Added(plate)
	wow.advance(0.6)
	eq(plate.buttons[1].Icon:GetParent(), plate.buttons[1])
	eq(wow.state(plate.buttons[1].Cooldown).swipeColor, nil)
	clean()
end)

test("a frame on a plate that is no aura (no icon, or no swirl) is left alone", function()
	Login()
	local plate = Plate("nameplate1")
	local plain = CreateFrame("Frame", nil, plate.list)
	plain.Icon = plain:CreateTexture()
	Added(plate)
	eq(plain.Icon:GetParent(), plain)
	clean()
end)

test("in a fight with secrets: plates coming and going, their auras dressed, no error", function()
	Login()
	wow.secretFight(true)
	local plate = Plate("nameplate1", 3)
	Added(plate)
	Plate("nameplate2", 2)
	wow.fire("NAME_PLATE_UNIT_ADDED", "nameplate2")
	wow.advance(1)
	ok(plate.buttons[3].Icon:GetParent() ~= plate.buttons[3])
	wow.nameplates = {}
	wow.advance(0.6)
	wow.secretFight(false)
	clean()
end)

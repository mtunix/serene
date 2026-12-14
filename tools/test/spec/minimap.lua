-- Minimap.lua: the compass's round buttons and the game's pieces placed on its ring.

local ns = wow.load({ "Core.lua", "Minimap.lua" })

-- (the game's day and night: what IsDayTime says, changed by a test)
local isDay = true
C_DateAndTime = { IsDayTime = function() return isDay end }

-- (the game's mail holder, hung from its zone plate as on this client)
MinimapCluster.ZoneTextButton = CreateFrame("Button", nil, MinimapCluster)
MinimapCluster.IndicatorFrame = CreateFrame("Frame", nil, MinimapCluster)
MinimapCluster.IndicatorFrame:SetSize(32, 24)
MinimapCluster.IndicatorFrame:SetPoint("TOPLEFT", MinimapCluster.ZoneTextButton, "BOTTOMLEFT", 0, 0)
-- (the day and night: nameless, hung from the map's container high on the right)
MinimapCluster.MinimapContainer = CreateFrame("Frame", nil, MinimapCluster)
MinimapCluster.DielFrame = CreateFrame("Frame", nil, MinimapCluster.MinimapContainer)
MinimapCluster.DielFrame:SetPoint("CENTER", 55, 86)
wow.login({})

local function AddonsBadge()
	for _, child in ipairs({ Minimap:GetChildren() }) do
		if child.key == "addons" then return child end
	end
end

local function CalendarBadge()
	for _, child in ipairs({ Minimap:GetChildren() }) do
		if child.key == "calendar" then return child end
	end
end

-- The calendar's sun or moon, shown; nil when neither shows.
local function Glyph()
	for _, region in ipairs({ CalendarBadge():GetRegions() }) do
		local texture = region.GetTexture and region:GetTexture()
		if type(texture) == "string" and texture:find("Icon[SM][uo][no]") and region:IsShown() then
			return texture:match("(Icon%a+)$")
		end
	end
end

local function Where(frame)
	local point, relative, _, x, y = frame:GetPoint(1)
	return point, relative, x, y
end

test("the mail sits on the ring at the lower corner the addons' button leaves free", function()
	local mail = MinimapCluster.IndicatorFrame
	local point, relative, x, y = Where(mail)
	eq(point, "CENTER")
	eq(relative, Minimap)
	local _, _, bx, by = Where(AddonsBadge())
	eq(by < 0, true, "the addons' button low on the ring")
	eq(math.abs(x - -bx) < 0.01, true, "the mail its mirror")
	eq(y > by and y - by < 22, true, "lifted a touch (the game's holder hangs its envelope low)")
end)

test("the mail is put back when the game moves it (Edit Mode's header)", function()
	local mail = MinimapCluster.IndicatorFrame
	local _, _, x, y = Where(mail)
	mail:ClearAllPoints()
	mail:SetPoint("BOTTOMLEFT", MinimapCluster.ZoneTextButton, "TOPLEFT", 0, 0)
	local point, relative, nx, ny = Where(mail)
	eq(point, "CENTER")
	eq(relative, Minimap)
	eq(nx, x)
	eq(ny, y)
end)

test("the day and night goes (it sat on the calendar's button)", function()
	local diel = MinimapCluster.DielFrame
	eq(diel:GetParent() ~= MinimapCluster.MinimapContainer, true, "taken from the map")
	eq(diel:IsVisible(), false)
end)

test("the calendar holds the day: a small sun over the date", function()
	isDay = true
	wow.advance(0.5)
	eq(Glyph(), "IconSun")
end)

test("and the night: a crescent, the glass gone deep blue", function()
	isDay = false
	wow.advance(0.5)
	eq(Glyph(), "IconMoon")
	local badge = CalendarBadge()
	local disc = select(1, badge:GetRegions())
	local r, _, b = disc:GetVertexColor()
	eq(b > r, true, "blue glass")
	isDay = true
end)

test("day or night unknown (hidden in a fight): the date alone on plain glass", function()
	isDay = wow.secret(true)
	wow.advance(0.5)
	eq(Glyph(), nil)
	isDay = nil
	wow.advance(0.5)
	eq(Glyph(), nil)
	isDay = true
end)

test("the calendar, larger than the other buttons, has its middle on the ring like theirs", function()
	local tracking
	for _, child in ipairs({ Minimap:GetChildren() }) do
		if child.key == "tracking" then tracking = child end
	end
	local calendar = CalendarBadge()
	eq(calendar:GetWidth() > tracking:GetWidth(), true, "larger")
	local _, _, cx, cy = Where(calendar)
	local _, _, tx, ty = Where(tracking)
	eq(math.abs(math.sqrt(cx * cx + cy * cy) - math.sqrt(tx * tx + ty * ty)) < 0.01, true, "the same distance out")
end)

-- The band of zone, coordinates and time: the frame holding the zone's words, its glass and where it hangs.
local function Band()
	for _, child in ipairs({ Minimap:GetChildren() }) do
		if rawget(child, "zone") and rawget(child, "line") then return child end
	end
end

-- The letter on the screen with this text.
local function Letter(word)
	for _, child in ipairs({ Minimap:GetChildren() }) do
		for _, region in ipairs({ child:GetRegions() }) do
			if region.GetText and region:GetText() == word and not rawget(child, "zone") then return region end
		end
	end
end

test("the band hangs under the ring, or lies over the ring's foot in place of the S", function()
	local band = Band()
	local _, _, _, _, under = band:GetPoint(1)
	eq(Letter("S"):IsShown(), true, "the S under the ring")
	ns.db.compassBand = "foot"
	wow.advance(0.1)
	local point, relative, relativePoint, _, y = band:GetPoint(1)
	eq({ point, relative, relativePoint }, { "TOP", Minimap, "BOTTOM" }, "still from the map's foot")
	eq(y > 0 and under < 0, true, "its top over the map's foot, not under the letters")
	eq(Letter("S"):IsShown(), false, "the S under the plate, not shown")
	eq(Letter("N"):IsShown() and Letter("E"):IsShown() and Letter("W"):IsShown(), true, "the others shown")
	ns.db.edge = "square"
	ns.MinimapEdge()
	wow.advance(0.1)
	eq(Letter("S"):IsShown(), false, "square: the S under the plate too")
	ns.db.edge, ns.db.compassBand = "round", "under"
	ns.MinimapEdge()
	wow.advance(0.1)
	point, _, _, _, y = band:GetPoint(1)
	eq(y < 0, true, "under again")
	eq(Letter("S"):IsShown(), true, "the S back")
end)

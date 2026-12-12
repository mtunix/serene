-- Experience.lua: experience gained brings the game's experience bar back for a moment (Fade asks ns.XPGained), and
-- the gain shows on it: gold runs from where the bar was to where it is, its tip glowing, then the bar's own colour
-- sweeps in over it. The game's bar is never written to (its value set from outside leaves it empty on this client):
-- where it jumps at once, Serene's copy of its fill stands in ("cover"); where it moves itself, the gold runs ahead.

-- (the game's experience bar, in its container: 5000 to a level, 1000 now)
local xpBar = CreateFrame("StatusBar", nil, MainStatusTrackingBarContainer)
xpBar:SetSize(500, 10)
xpBar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 10)
xpBar:SetMinMaxValues(0, 5000)
xpBar:SetValue(1000)
xpBar:GetStatusBarTexture():SetAtlas("UI-HUD-ExperienceBar-Fill-XP")
xpBar:GetStatusBarTexture():SetVertexColor(0.6, 0.2, 0.8, 1)

local ns = wow.load({ "Core.lua", "Experience.lua" })

-- (the game's own doing: the bar set as the game sets it, apart from anything Serene might write)
local written = 0
local function Game(value, most)
	wow.state(xpBar).value = value
	if most then wow.state(xpBar).max = most end
end
local SetValue, SetMinMaxValues = xpBar.SetValue, xpBar.SetMinMaxValues
xpBar.SetValue = function(...) written = written + 1 return SetValue(...) end
xpBar.SetMinMaxValues = function(...) written = written + 1 return SetMinMaxValues(...) end

-- (experience earned: the game's numbers, then its event)
local function Gain(xp, jump)
	wow.xp = xp
	if jump ~= false then Game(xp) end
	wow.fire("PLAYER_XP_UPDATE", "player")
end

local function Login(saved)
	wow.xp, wow.xpMax = 1000, 5000
	wow.login(saved or {})
	wow.advance(0.2)
end

-- (Serene's drawing over the bar: a frame on it with the gold, the copy of the fill and the tip)
local function Overlay()
	for _, child in ipairs({ xpBar:GetChildren() }) do
		if child.gold and child.fill and child.tip then return child end
	end
end

local function Left(region) return select(4, region:GetPoint(1)) end

test("a gain: the bar wanted for five seconds (Fade asks), the game's bar never written", function()
	Login()
	no(ns.XPGained(), "nothing gained yet")
	Gain(1500)
	ok(ns.XPGained(), "just gained")
	wow.advance(4.5)
	ok(ns.XPGained(), "still, 4.5 s on")
	wow.advance(1)
	no(ns.XPGained(), "five seconds on")
	eq(written, 0, "its value and range left to the game")
	eq({ xpBar:GetValue(), select(2, xpBar:GetMinMaxValues()) }, { 1500, 5000 })
	clean()
end)

test("the game's bar jumping at once: Serene's copy of its fill stands in, the gold runs from the old place", function()
	Login()
	Gain(2000)
	wow.advance(0.1)
	local o = ok(Overlay(), "drawn on the bar")
	local game = xpBar:GetStatusBarTexture()
	eq(game:GetAlpha(), 0, "the game's fill waits unseen")
	ok(o.fill:IsShown(), "the copy shown")
	eq(o.fill:GetAtlas(), "UI-HUD-ExperienceBar-Fill-XP", "with the game's own art")
	eq({ o.fill:GetVertexColor() }, { 0.6, 0.2, 0.8, 1 }, "and colour")
	near(o.fill:GetWidth(), 100, 1, "the copy where the bar was (1000 of 5000)")
	near(Left(o.gold), 100, 1, "the gold from there")
	wow.advance(1)
	near(select(4, o.tip:GetPoint(1)), 200, 1, "the gold run in to the new place, its tip there")
	ok(o.tip:IsShown() and o.lit:GetAlpha() > 0.9, "the tip lit")
	wow.advance(2)
	near(o.fill:GetWidth(), 200, 1, "the bar's colour swept in over the gold")
	wow.advance(2)
	no(o:IsShown(), "done: away")
	eq(game:GetAlpha(), 1, "the game's fill back, the same pixels")
	eq(written, 0)
	clean()
end)

test("the game moving its bar itself: the gold runs ahead of it, its fill never hidden", function()
	Login()
	Gain(2000, false)
	wow.advance(0.1)
	local o = Overlay()
	no(o.fill:IsShown(), "no copy")
	eq(xpBar:GetStatusBarTexture():GetAlpha(), 1, "the game's fill seen")
	wow.advance(1)
	near(select(4, o.tip:GetPoint(1)), 200, 1, "the gold at the new place")
	Game(1500)
	wow.advance(0.1)
	near(Left(o.gold), 150, 1, "the gold from where the game's fill has got to")
	Game(2000)
	wow.advance(3)
	no(o:IsShown(), "the game there and still: the glow faded, away")
	eq(written, 0)
	clean()
end)

test("a level gained: the gold runs from the bar's start", function()
	Login()
	wow.xp, wow.xpMax, wow.player.level = 300, 6000, 61
	Game(300, 6000)
	wow.fire("PLAYER_LEVEL_UP", 61)
	wow.advance(0.3)
	local o = Overlay()
	ok(o and o:IsShown(), "shown")
	near(Left(o.gold), 0, 0.5, "from the left")
	ok(ns.XPGained())
	clean()
end)

test("kills one after another carry on from where the fills have got to", function()
	Login()
	Gain(2000)
	wow.advance(0.5)
	local o = Overlay()
	local at = select(4, o.tip:GetPoint(1))
	ok(at > 100 and at < 200, "the gold on its way")
	Gain(2500)
	wow.advance(0.05)
	ok(Left(o.gold) <= 100.5, "the bar's colour still at the old place")
	ok(select(4, o.tip:GetPoint(1)) >= at - 0.5, "the gold never runs back")
	clean()
end)

test("xpGain off: nothing drawn, the bar not wanted", function()
	Login({ xpGain = false })
	Gain(2000)
	wow.advance(0.5)
	no(ns.XPGained())
	ok(not Overlay() or not Overlay():IsShown())
	clean()
end)

test("no bar whose most is a level's experience (only the reputation bar shown): nothing, no error", function()
	Login()
	Game(1000, 3000)
	Gain(2000)
	wow.advance(0.5)
	eq(Overlay(), nil)
	ok(ns.XPGained(), "still wanted: Fade shows what there is")
	clean()
end)

test("the experience secret: nothing read, nothing drawn, no error", function()
	Login()
	UnitXP = function() return wow.secret(2000) end
	Game(2000)
	wow.fire("PLAYER_XP_UPDATE", "player")
	wow.advance(0.5)
	no(ns.XPGained())
	eq(written, 0)
	clean()
end)

test("/serene debug's lines for the experience run", function()
	Login()
	Gain(2000)
	wow.advance(5)
	ns.XPDebug()
	ok(said("experience: true, bar inside MainStatusTrackingBarContainer"))
	ok(said("Serene's fill moving in over the game's"))
	ok(said("last fade away %d+ frames"))
	clean()
end)

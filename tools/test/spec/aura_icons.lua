-- Auras.lua's icons for Serene's own containers (ns.AuraIcon): a ring's width by the look, the debuffs' colours by
-- kind, what your class can remove, and the plain icons the target's, the focus's, the party's and the raid's share.

local ns = wow.load({ "Core.lua", "Auras.lua" })
local AuraIcon = ns.AuraIcon

local function Login(saved)
	wow.login(saved or {})
	wow.advance(0.2)
end

test("a ring: every icon's, a debuff's only, or none; as thick as chosen", function()
	Login({ auraRingSize = 2 })
	local look = ns.AuraStyle.Look()
	eq({ AuraIcon.Ring(look, false), AuraIcon.Ring(look, true) }, { 2, 2 })
	ns.db.auraRing = "debuffs"
	look = ns.AuraStyle.Look()
	eq({ AuraIcon.Ring(look, false), AuraIcon.Ring(look, true) }, { 0, 2 })
	ns.db.auraRing = "none"
	look = ns.AuraStyle.Look()
	eq({ AuraIcon.Ring(look, false), AuraIcon.Ring(look, true) }, { 0, 0 })
	clean()
end)

test("a debuff's colours by kind: Serene's quieter shades, or the game's own", function()
	DebuffTypeColor = { Magic = { r = 0.2, g = 0.6, b = 1 }, none = { r = 0.8, g = 0, b = 0 } }
	Login()
	local quiet = AuraIcon.KindColors(ns.AuraStyle.Look())
	local magic = ns.AuraStyle.KINDS.magic
	eq({ quiet.Magic:GetRGBA() }, { magic[1], magic[2], magic[3], 0.9 })
	ns.db.auraColors = "game"
	local game = AuraIcon.KindColors(ns.AuraStyle.Look())
	eq({ game.Magic:GetRGBA() }, { 0.2, 0.6, 1, 0.9 })
	eq({ game.Curse:GetRGBA() }, { 0.8, 0, 0, 0.9 }, "a kind the game has no colour for: its 'none'")
	clean()
end)

test("what you can remove: learned from your class's spells, any rank; the warlock's from the felhunter", function()
	wow.player.class, wow.player.classFile = "Priest", "PRIEST"
	Login()
	eq(AuraIcon.Removable(), {}, "nothing learned yet")
	wow.spells[527] = { known = true }
	eq(AuraIcon.Removable(), { Magic = true })
	wow.spells[528] = { known = true }
	eq(AuraIcon.Removable(), { Magic = true, Disease = true }, "learned afresh each time")
	wow.player.class, wow.player.classFile = "Warlock", "WARLOCK"
	eq(AuraIcon.Removable(), {}, "no felhunter")
	wow.spells[19505] = { known = true }
	eq(AuraIcon.Removable(), { Magic = true })
	clean()
end)

test("plain icons: sized, a debuff's ring by its kind; every one laid out again when the look changes", function()
	Login({ auraRingSize = 2 })
	local px = ns.Pixel(UIParent)
	local debuff, buff = CreateFrame("Button"), CreateFrame("Button")
	local p = AuraIcon.Maker(18, true)(debuff)
	AuraIcon.Maker(14, false)(buff)
	ok(p and p.icon and p.ring and p.swirl and p.count, "the parts given back")
	near(debuff:GetWidth(), 18 + 4 * px, 0.01)
	near(buff:GetWidth(), 14 + 4 * px, 0.01)
	eq(#wow.calls(debuff, "AddDispelTypeTexture"), 1, "the debuff's ring, the game's to colour")
	eq(#wow.calls(buff, "AddDispelTypeTexture"), 0)
	ns.db.auraRing = "debuffs"
	AuraIcon.DressAll()
	near(debuff:GetWidth(), 18 + 4 * px, 0.01)
	near(buff:GetWidth(), 14, 0.01, "a buff without its ring")
	no(AuraIcon.Problem())
	clean()
end)

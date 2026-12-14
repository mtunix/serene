local _, ns = ...
local Safe, Clean, GetVar, SetVar = ns.Safe, ns.Clean, ns.GetVar, ns.SetVar

-- Names over heads hidden or shown with one key (the key at the top left, ` on a US keyboard; the setup's keys page,
-- or Key Bindings > Serene): players', NPCs', pets', your own, guilds and titles. Hiding remembers how each was set and showing gives exactly that back, also
-- after a reload or the next login.

local CVARS = { "UnitNameOwn", "UnitNameNPC", "UnitNameFriendlyPlayerName", "UnitNameEnemyPlayerName",
	"UnitNameFriendlyPetName", "UnitNameEnemyPetName", "UnitNameFriendlyGuardianName", "UnitNameEnemyGuardianName",
	"UnitNameFriendlyTotemName", "UnitNameEnemyTotemName", "UnitNameNonCombatCreatureName", "UnitNamePlayerGuild",
	"UnitNamePlayerPVPTitle", "UnitNameGuildTitle", "UnitNameFriendlyMinionName", "UnitNameEnemyMinionName",
	"UnitNameInteractiveNPC", "UnitNameHostleNPC", "UnitNameFriendlySpecialNPCName" } -- ("Hostle": the game's spelling)

local function Hidden() return type(ns.db.namesSaved) == "table" end

local function Hide()
	if Hidden() then return end
	local saved = {}
	for _, name in ipairs(CVARS) do
		local value = GetVar(name)
		if value ~= nil then -- (only the ones this client has)
			saved[name] = value
			SetVar(name, "0")
		end
	end
	ns.db.namesSaved = saved
	ns.Print("names hidden")
end

local function Show()
	if not Hidden() then return end
	for name, value in pairs(ns.db.namesSaved) do SetVar(name, value) end
	ns.db.namesSaved = nil
	ns.Print("names shown")
end

function Serene_ToggleNames()
	if Hidden() then Show() else Hide() end
end
BINDING_NAME_SERENE_NAMES = "Hide / show names over heads"

-- The key: given once, at the first login with this, when nothing else (but an addon no longer here) holds it. Which
-- key is the keyboard's (ns.KeyFor).
local function BindOnce()
	if ns.db.namesKeyGiven or InCombatLockdown() then return end
	ns.db.namesKeyGiven = true
	if #ns.KeysOf("SERENE_NAMES") > 0 then return end
	local key = ns.KeyFor("names")
	local action = Clean(Safe(GetBindingAction, key)) or ""
	if action ~= "" and not action:find("^WANDERER") then -- (Wanderer's bindings outlive the addon)
		ns.Print(("the key %s does %s already: choose one for the names on the keys page of /serene setup")
			:format(key, action))
		return
	end
	ns.Bind("SERENE_NAMES", key)
end

local function Init()
	BindOnce()
	-- (names left hidden last time: still hidden, the game may have reset some of them)
	if Hidden() then
		for name in pairs(ns.db.namesSaved) do SetVar(name, "0") end
	end
end

table.insert(ns.modules, { init = Init })

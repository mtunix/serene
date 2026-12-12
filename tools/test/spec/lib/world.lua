-- A player in a busy world, and the game's events thrown at the addon, for the specs that run all of it (smoke,
-- secrets; dofile'd at a spec's top, after wow.lua). Fills in wow.items (lib/items.lua) and returns
-- { World = , Storm = , Through = }.

dofile(wow.root .. "/tools/test/spec/lib/items.lua")

local world = {}

-- A player with something in their bags, a few spells and actions on the bars, a buff; a target (also the focus) in a
-- fight, hurt, with your debuff and casting.
function world.World()
	wow.bags[0] = { size = 16, [1] = { id = 2589, count = 7 }, [2] = { id = 4865, count = 2 }, [3] = { id = 25 },
		[4] = { id = 159, count = 5 } }
	wow.bags[1] = { size = 10, [1] = { id = 2512, count = 200 } }
	wow.spells[133] = { name = "Fireball", known = true }
	wow.spells[6673] = { name = "Battle Shout", known = true }
	wow.actions = { [1] = { kind = "spell", id = 133 }, [2] = { kind = "spell", id = 6673 }, [3] = { kind = "item", id = 159 } }
	wow.units.target = { name = "Defias Thug", level = 12, class = "Warrior", classFile = "WARRIOR", enemy = true,
		guid = "Creature-0-1", classification = "normal", health = 80, healthMax = 100, combat = true,
		debuffs = { { name = "Rend", spellId = 772, duration = 15, expirationTime = wow.now + 10, mine = true } },
		-- (UnitCastingInfo's start and end in milliseconds)
		casting = { "Fireball", "", 135812, (wow.now - 1) * 1000, (wow.now + 2) * 1000, false, "Cast-2", false, 133 } }
	wow.units.focus = wow.units.target
	wow.player.buffs = { { name = "Battle Shout", spellId = 6673, duration = 120, expirationTime = wow.now + 100, mine = true } }
end

-- Plausible arguments for the events Serene listens to.
local ARGS = {
	UNIT_AURA = { "player", { isFullUpdate = true } }, UNIT_HEALTH = { "player" }, UNIT_POWER_UPDATE = { "player", "MANA" },
	UNIT_POWER_FREQUENT = { "player", "MANA" }, UNIT_DISPLAYPOWER = { "player" }, UNIT_PET = { "player" },
	UNIT_INVENTORY_CHANGED = { "player" }, UNIT_SPELLCAST_SUCCEEDED = { "player", "Cast-1", 133 },
	UNIT_ATTACK_SPEED = { "player" }, UNIT_RANGEDDAMAGE = { "player" }, UNIT_FACTION = { "target" },
	UNIT_CLASSIFICATION_CHANGED = { "target" }, UNIT_PORTRAIT_UPDATE = { "player" }, UNIT_COMBAT = { "player", "WOUND", "", 10, 1 },
	UNIT_ENTERED_VEHICLE = { "player" }, UNIT_EXITED_VEHICLE = { "player" },
	BAG_UPDATE = { 0 }, BAG_CONTAINER_UPDATE = {}, ITEM_LOCK_CHANGED = { 0, 1 }, PLAYER_SWING = { 2.6, 0 },
	CVAR_UPDATE = { "showSwingTimer", "1" }, MODIFIER_STATE_CHANGED = { "LSHIFT", 1 }, ACTIONBAR_SLOT_CHANGED = { 1 },
	NAME_PLATE_UNIT_ADDED = { "nameplate1" }, PLAYER_EQUIPMENT_CHANGED = { 16, false }, GET_ITEM_INFO_RECEIVED = { 2589, true },
	LEARNED_SPELL_IN_SKILL_LINE = { 133 }, LEARNED_SPELL_IN_TAB = { 133, 1 }, PLAYER_ENTERING_WORLD = { false, false },
	PLAYER_INTERACTION_MANAGER_FRAME_HIDE = { 5 }, SPELL_ACTIVATION_OVERLAY_GLOW_SHOW = { 133 },
	SPELL_ACTIVATION_OVERLAY_GLOW_HIDE = { 133 }, PLAYER_LEVEL_UP = { 61 },
}
local EVENTS = { "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UNIT_AURA", "UNIT_HEALTH", "UNIT_POWER_UPDATE",
	"UNIT_POWER_FREQUENT", "UNIT_DISPLAYPOWER", "UNIT_PET", "UNIT_INVENTORY_CHANGED", "UNIT_SPELLCAST_SUCCEEDED",
	"UNIT_ATTACK_SPEED", "UNIT_RANGEDDAMAGE", "UNIT_FACTION", "UNIT_CLASSIFICATION_CHANGED", "UNIT_PORTRAIT_UPDATE",
	"UNIT_COMBAT", "BAG_UPDATE", "BAG_UPDATE_DELAYED", "BAG_CONTAINER_UPDATE", "BAG_UPDATE_COOLDOWN",
	"BAG_NEW_ITEMS_UPDATED", "ITEM_LOCK_CHANGED", "PLAYER_MONEY", "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION",
	"PLAYER_LEVEL_UP", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_SWING",
	"PLAYER_ENTER_COMBAT", "PLAYER_LEAVE_COMBAT", "START_AUTOREPEAT_SPELL", "STOP_AUTOREPEAT_SPELL", "CVAR_UPDATE",
	"MODIFIER_STATE_CHANGED", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "ACTIONBAR_UPDATE_COOLDOWN",
	"ACTIONBAR_UPDATE_STATE", "ACTIONBAR_UPDATE_USABLE", "ACTION_USABLE_CHANGED", "ACTION_RANGE_CHECK_UPDATE",
	"SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_USES", "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "LEARNED_SPELL_IN_TAB",
	"SKILL_LINES_CHANGED", "UPDATE_BINDINGS", "UPDATE_MACROS", "UPDATE_BONUS_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM",
	"UPDATE_SHAPESHIFT_FORMS", "PET_BAR_UPDATE", "UPDATE_MULTI_CAST_ACTIONBAR", "PLAYER_EQUIPMENT_CHANGED",
	"UPDATE_INVENTORY_DURABILITY", "NAME_PLATE_UNIT_ADDED", "UPDATE_MOUSEOVER_UNIT", "PLAYER_STARTED_MOVING",
	"PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST", "PLAYER_CONTROL_GAINED",
	"CURSOR_CHANGED", "GET_ITEM_INFO_RECEIVED", "UI_SCALE_CHANGED", "DISPLAY_SIZE_CHANGED", "EDIT_MODE_LAYOUTS_UPDATED",
	"GROUP_ROSTER_UPDATE", "PARTY_LOOT_METHOD_CHANGED", "PLAYER_GUILD_UPDATE", "UPDATE_BATTLEFIELD_STATUS",
	"LFG_UPDATE", "LFG_QUEUE_STATUS_UPDATE", "LFG_LIST_ACTIVE_ENTRY_UPDATE", "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW",
	"SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", "PLAYER_ENTERING_WORLD", "MERCHANT_SHOW", "MERCHANT_UPDATE",
	"MERCHANT_FILTER_ITEM_UPDATE", "MERCHANT_CLOSED", "BANKFRAME_OPENED", "PLAYERBANKSLOTS_CHANGED", "BANKFRAME_CLOSED",
	"PLAYER_INTERACTION_MANAGER_FRAME_HIDE", "WHO_LIST_UPDATE" }

-- Every event Serene listens to, one after another.
function world.Storm()
	for _, event in ipairs(EVENTS) do
		wow.fire(event, unpack(ARGS[event] or {}))
		wow.advance(0.2)
	end
end

-- The events of a fight, one after another (the player's aura update with a secret in it, as the client sends it).
local FIGHT = { { "PLAYER_TARGET_CHANGED" }, { "UNIT_AURA", "target", { isFullUpdate = true } },
	{ "UNIT_HEALTH", "target" }, { "UNIT_POWER_UPDATE", "player", "RAGE" }, { "ACTIONBAR_UPDATE_COOLDOWN" },
	{ "SPELL_UPDATE_COOLDOWN" }, { "ACTIONBAR_UPDATE_USABLE" }, { "ACTION_RANGE_CHECK_UPDATE", 1, false, false },
	{ "UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 133 }, { "PLAYER_SWING", 2.6, 0 }, { "NAME_PLATE_UNIT_ADDED", "nameplate1" },
	{ "PLAYER_FOCUS_CHANGED" }, { "UNIT_AURA", "player", { isFullUpdate = wow.secret(true) } }, { "BAG_UPDATE_DELAYED" } }
function world.Through()
	for _, e in ipairs(FIGHT) do
		wow.fire(unpack(e))
		wow.advance(0.25)
	end
end

return world

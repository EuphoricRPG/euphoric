# Shared world rules and layout constants.
# Single source of truth for grid size, terrain behaviour, and equipment slots.
class_name GameConstants
extends RefCounted

const GRID_SIZE := 32
const TILE_SIZE := 32

# Movement is blocked on these tile source IDs (see res/euphoric.tres).
const BLOCKED_TILES = [0, 1, 2, 8, 18, 19, 20, 25]
const BLOCKED_TILE_RANGE_START := 27
const BLOCKED_TILE_RANGE_END := 60

# Tile source IDs that are safe for NPC placement in settlements.
const NPC_SPAWN_TILES = [4, 5, 22, 24]

# Tile source IDs that stop a fog-of-war light ray.
const LIGHT_BLOCKING_TILES = [6, 8, 19, 20, 25, 59, 60, 61]

# Tile source ID -> { "range": int, "strength": float }
const EMISSIVE_TILES = {
	28: {"range": 5, "strength": 0.8},  # Spit (campfire)
}

const EQUIPMENT_SLOTS = ["weapon", "armor", "helm", "shield", "accessory"]

const TILE_NAMES = {
	0: "Ocean",
	1: "Water",
	2: "Shallow",
	3: "Swamp",
	4: "Grass",
	5: "Shrub",
	6: "Forest",
	7: "Hill",
	8: "Mountain",
}

static func is_blocked(tile_id: int) -> bool:
	return tile_id in BLOCKED_TILES or (
		tile_id >= BLOCKED_TILE_RANGE_START and tile_id <= BLOCKED_TILE_RANGE_END
	)

static func is_npc_spawn_tile(tile_id: int) -> bool:
	return tile_id in NPC_SPAWN_TILES

static func default_equipment() -> Dictionary:
	var equipment := {}
	for slot in EQUIPMENT_SLOTS:
		equipment[slot] = ""
	return equipment

extends Node2D
class_name EncounterManager

## Scene-local overworld encounter controller.
##
## Instead of silently starting combat on a random step, this manager spawns a
## visible monster "gump" near the hero. Evil monsters approach; neutral ones
## wander. Gumps are finite-lived, and the whole manager lives in the overworld
## scene, so entering a village naturally clears every active encounter.

signal gump_spawned(enemy_id: String)
signal gump_expired(enemy_id: String)

const GumpScript = preload("res://scenes/overworld/monster_gump.gd")
const ZONES_PATH := "res://data/zones.json"
const ENEMIES_PATH := "res://data/enemies.json"
const INVALID_CELL := Vector2i(-9999, -9999)

@export var max_gumps: int = 2
@export var spawn_interval: Vector2 = Vector2(8.0, 14.0)
@export var first_spawn_delay: float = 5.0
@export var post_combat_delay: float = 6.0
@export var lifespan_range: Vector2 = Vector2(22.0, 34.0)
@export var spawn_distance: Vector2i = Vector2i(6, 8)
@export var aggro_range: float = 8.0

var zones: Dictionary = {}
var enemy_db: Dictionary = {}
var hero: Node2D = null
var tilemap: TileMapLayer = null

var _gumps: Array[Node] = []
var _spawn_timer: float = 0.0
var _combat_active: bool = false
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	load_data()
	_spawn_timer = first_spawn_delay


func load_data() -> void:
	zones = _load_json(ZONES_PATH)
	enemy_db = _load_json(ENEMIES_PATH)


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("EncounterManager: missing data file %s" % path)
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("EncounterManager: could not open %s" % path)
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		return parsed
	push_error("EncounterManager: invalid JSON in %s" % path)
	return {}


func _process(delta: float) -> void:
	if _combat_active:
		return
	if not _ensure_references():
		return

	for i in range(_gumps.size() - 1, -1, -1):
		if not is_instance_valid(_gumps[i]):
			_gumps.remove_at(i)

	_spawn_timer -= delta
	if _spawn_timer > 0.0:
		return
	_spawn_timer = _rng.randf_range(spawn_interval.x, spawn_interval.y)
	if _gumps.size() >= max_gumps:
		return
	spawn_gump()


func _ensure_references() -> bool:
	if not is_instance_valid(hero):
		var scene := get_tree().current_scene
		if scene:
			hero = scene.get_node_or_null("hero")
			if hero == null:
				hero = scene.get_node_or_null("Hero/hero")
	if not is_instance_valid(tilemap):
		var scene := get_tree().current_scene
		if scene:
			tilemap = scene.get_node_or_null("TileMapLayer")
	return is_instance_valid(hero) and is_instance_valid(tilemap)


func spawn_gump(forced_enemy_id: String = "") -> Node2D:
	if not _ensure_references():
		return null
	if _current_zone() == "":
		return null

	var enemy_id := forced_enemy_id
	if enemy_id == "":
		enemy_id = pick_enemy(_current_zone())
	if enemy_id == "" or not enemy_db.has(enemy_id):
		return null

	var data: Dictionary = enemy_db.get(enemy_id, {})
	var spawn_cell := _find_spawn_cell()
	if spawn_cell == INVALID_CELL:
		return null

	var gump = GumpScript.new()
	gump.configure(
		enemy_id,
		data,
		alignment_for(enemy_id),
		hero,
		tilemap,
		spawn_cell,
		_rng.randf_range(lifespan_range.x, lifespan_range.y),
		_rng,
		aggro_range
	)
	gump.caught_player.connect(_on_gump_caught)
	gump.expired.connect(_on_gump_expired)
	add_child(gump)
	_gumps.append(gump)
	gump_spawned.emit(enemy_id)
	return gump


func zone_for_tile(tile_type: String) -> String:
	match tile_type:
		"3", "4", "5":
			return "plains"
		"6":
			return "forest"
		"7", "8":
			return "mountains"
	return ""


func _current_zone() -> String:
	if not is_instance_valid(hero) or not is_instance_valid(tilemap):
		return ""
	var hero_cell := tilemap.local_to_map(tilemap.to_local(hero.global_position))
	var tile_type := str(tilemap.get_cell_source_id(hero_cell))
	return zone_for_tile(tile_type)


func pick_enemy(zone_id: String) -> String:
	if not zones.has(zone_id):
		return ""
	var pool: Array = zones[zone_id].get("monsters", [])
	if pool.is_empty():
		return ""
	var total := 0
	for entry in pool:
		total += maxi(1, int(entry.get("weight", 1)))
	if total <= 0:
		return ""
	var pick := _rng.randi_range(0, total - 1)
	var cumulative := 0
	for entry in pool:
		cumulative += maxi(1, int(entry.get("weight", 1)))
		if pick < cumulative:
			return str(entry.get("id", ""))
	return ""


func alignment_for(enemy_id: String) -> String:
	var data: Dictionary = enemy_db.get(enemy_id, {})
	var explicit := str(data.get("alignment", ""))
	if explicit != "":
		return explicit
	var category := str(data.get("category", ""))
	if category == "Non-Evil Creature" or category in ["Townsfolk", "People", "Appearance"]:
		return "neutral"
	return "evil"


func _find_spawn_cell() -> Vector2i:
	if not _ensure_references():
		return INVALID_CELL
	var origin := tilemap.local_to_map(tilemap.to_local(hero.global_position))
	var min_distance := maxi(2, spawn_distance.x)
	var max_distance := maxi(min_distance, spawn_distance.y)

	for _attempt in range(48):
		var angle := _rng.randf_range(0.0, TAU)
		var distance := _rng.randi_range(min_distance, max_distance)
		var offset := Vector2i(
			int(round(cos(angle) * distance)),
			int(round(sin(angle) * distance))
		)
		# Rounding can pull a diagonal offset inside the requested ring; check
		# the rounded cell rather than the pre-rounded distance.
		var distance_sq := offset.x * offset.x + offset.y * offset.y
		if distance_sq < min_distance * min_distance or distance_sq > max_distance * max_distance:
			continue
		var candidate := origin + offset
		if _is_cell_available(candidate):
			return candidate

	# Deterministic fallback ring in case the random attempts all land in water
	# or on blocked terrain.
	for distance in range(min_distance, max_distance + 1):
		var fallback_directions: Array[Vector2i] = [
			Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT
		]
		for direction in fallback_directions:
			var candidate: Vector2i = origin + direction * distance
			if _is_cell_available(candidate):
				return candidate
	return INVALID_CELL


func _is_cell_available(candidate: Vector2i) -> bool:
	if candidate == INVALID_CELL:
		return false
	if not is_cell_walkable(candidate):
		return false
	for gump in _gumps:
		if is_instance_valid(gump) and gump.cell == candidate:
			return false
	return true


func is_cell_walkable(candidate: Vector2i) -> bool:
	if not is_instance_valid(tilemap):
		return false
	var tile_id := tilemap.get_cell_source_id(candidate)
	return tile_id >= 0 and not GameConstants.is_blocked(tile_id)


func _on_gump_caught(gump) -> void:
	if _combat_active or not is_instance_valid(gump):
		return
	_combat_active = true
	var enemy_id: String = gump.enemy_id
	var alignment: String = gump.alignment
	var count := 1
	# Evil creatures occasionally bring a friend; neutral ones do not.
	if alignment == "evil" and _rng.randf() < 0.3:
		count = 2
	var enemies: Array[String] = []
	for _i in range(count):
		enemies.append(enemy_id)

	clear_gumps()
	_spawn_timer = post_combat_delay

	if is_instance_valid(hero) and hero.has_method("start_combat_encounter"):
		hero.start_combat_encounter(enemies)
	else:
		_combat_active = false


func _on_gump_expired(gump) -> void:
	_gumps.erase(gump)
	if is_instance_valid(gump):
		gump_expired.emit(str(gump.enemy_id))


func clear_gumps() -> void:
	for gump in _gumps:
		if is_instance_valid(gump):
			gump.despawn()
	_gumps.clear()


## Clears all active gumps and restarts the spawn delay. Called when the hero
## enters a village or otherwise needs a fresh encounter state.
func reset_encounters() -> void:
	clear_gumps()
	_combat_active = false
	_spawn_timer = first_spawn_delay


func on_combat_started() -> void:
	_combat_active = true
	clear_gumps()
	_spawn_timer = post_combat_delay


func on_combat_ended() -> void:
	_combat_active = false
	_spawn_timer = post_combat_delay


func get_gumps() -> Array[Node]:
	return _gumps.duplicate()


func get_spawn_timer() -> float:
	return _spawn_timer

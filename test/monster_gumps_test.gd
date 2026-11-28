extends Node

## Headless checks for the overworld monster-gump encounters.
## Run with:
##   godot --headless --path . --scene res://test/monster_gumps_test.tscn

const GumpScript = preload("res://scenes/overworld/monster_gump.gd")
const ManagerScript = preload("res://scripts/EncounterManager.gd")
const GRASS_SOURCE := 4

class StubHero extends Node2D:
	var encounters: Array = []

	func start_combat_encounter(enemies: Array[String]) -> void:
		encounters.append(enemies.duplicate())

var _failures: Array[String] = []
var _tilemap: TileMapLayer
var _hero: Node2D
var _manager: Node2D


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	_build_test_world()
	_check_data()
	await _check_spawning()
	await _check_behavior()
	await _check_lifespan_and_reset()
	_finish()


func _build_test_world() -> void:
	_tilemap = TileMapLayer.new()
	_tilemap.name = "TileMapLayer"
	_tilemap.tile_set = load("res://res/euphoric.tres")
	add_child(_tilemap)
	for x in range(-8, 24):
		for y in range(-8, 24):
			_tilemap.set_cell(Vector2i(x, y), GRASS_SOURCE, Vector2i.ZERO)

	_hero = Node2D.new()
	_hero.name = "hero"
	_hero.global_position = _tilemap.map_to_local(Vector2i(8, 8))
	add_child(_hero)

	_manager = ManagerScript.new()
	_manager.name = "MonsterGumps"
	_manager.first_spawn_delay = 999.0
	add_child(_manager)


func _check_data() -> void:
	var zones: Dictionary = _manager.zones
	var enemy_db: Dictionary = _manager.enemy_db
	_check(not zones.is_empty(), "zones.json loaded")
	_check(not enemy_db.is_empty(), "enemies.json loaded")
	for zone_id in zones.keys():
		for entry in zones[zone_id].get("monsters", []):
			var enemy_id := str(entry.get("id", ""))
			_check(enemy_db.has(enemy_id), "zone %s monster %s exists" % [zone_id, enemy_id])
			if enemy_db.has(enemy_id):
				var image_path := str(enemy_db[enemy_id].get("image", ""))
				_check(ResourceLoader.exists(image_path), "sprite exists: %s" % image_path)

	_check(_manager.zone_for_tile("4") == "plains", "grass -> plains")
	_check(_manager.zone_for_tile("6") == "forest", "forest -> forest")
	_check(_manager.zone_for_tile("7") == "mountains", "hill -> mountains")
	_check(_manager.zone_for_tile("0") == "", "water -> no zone")
	_check(_manager.alignment_for("wolf") == "neutral", "wolf is neutral")
	_check(_manager.alignment_for("u4_giant_spider") == "neutral", "giant spider is neutral")
	_check(_manager.alignment_for("goblin") == "evil", "goblin is evil")


func _check_spawning() -> void:
	var wolf = _manager.spawn_gump("wolf")
	_check(wolf != null, "wolf gump spawned")
	if wolf:
		_check(wolf.alignment == "neutral", "spawned wolf is neutral")
		_check(wolf.get_meta("enemy_id", "") == "wolf", "gump carries enemy id")
		var distance := _cell_distance(wolf.cell, _hero_cell())
		_check(distance >= _manager.spawn_distance.x, "gump spawns outside melee range")
		_check(_manager.is_cell_walkable(wolf.cell), "gump spawns on walkable ground")

	var goblin = _manager.spawn_gump("goblin")
	_check(goblin != null, "goblin gump spawned")
	if goblin:
		_check(goblin.alignment == "evil", "spawned goblin is evil")
	_check(_manager.get_gumps().size() == 2, "two gumps tracked")
	await get_tree().process_frame


func _check_behavior() -> void:
	_manager.clear_gumps()
	await get_tree().process_frame

	# Neutral wanderers move, but do not beeline toward the hero.
	var wanderer = _make_gump("wolf", Vector2i(2, 2), 30.0)
	wanderer.age = 2.0
	var moved := false
	for _i in range(6):
		var before_step: Vector2i = wanderer.cell
		wanderer._step()
		if wanderer.cell != before_step:
			moved = true
	_check(moved, "neutral gump meanders")
	_check(_manager.is_cell_walkable(wanderer.cell), "neutral gump stays on walkable cells")

	# Evil creatures close the distance when the hero is within aggro range.
	var chaser = _make_gump("goblin", _hero_cell() + Vector2i(0, -6), 30.0)
	chaser.age = 2.0
	var before := _cell_distance(chaser.cell, _hero_cell())
	chaser._step()
	var after := _cell_distance(chaser.cell, _hero_cell())
	_check(after < before, "evil gump approaches the hero")

	# Hero contact is ignored during the spawn grace period.
	var grace = _make_gump("goblin", _hero_cell(), 30.0)
	grace.age = 0.0
	var caught_state := {"caught": false}
	grace.caught_player.connect(func(_g): caught_state["caught"] = true)
	grace._process(0.016)
	_check(not caught_state["caught"], "contact waits for spawn grace")
	grace.despawn()

	# After the grace period, contact reports a catch.
	var striker = _make_gump("goblin", _hero_cell(), 30.0)
	striker.age = 2.0
	var striker_state := {"caught": false}
	striker.caught_player.connect(func(_g): striker_state["caught"] = true)
	striker._process(0.016)
	_check(striker_state["caught"], "contact catches the hero after grace")
	await get_tree().process_frame

	# Contact hands control to the hero and clears the rest of the gumps.
	var stub_hero := StubHero.new()
	stub_hero.name = "StubHero"
	stub_hero.global_position = _hero.global_position
	add_child(stub_hero)
	_manager.hero = stub_hero
	_manager._combat_active = false
	var attacker = _make_gump("goblin", _hero_cell(), 30.0)
	attacker.hero = stub_hero
	attacker.age = 2.0
	attacker._process(0.016)
	_check(stub_hero.encounters.size() == 1, "contact starts combat through the hero")
	if stub_hero.encounters.size() == 1:
		var encounter: Array = stub_hero.encounters[0]
		_check(not encounter.is_empty(), "combat encounter includes the monster")
		_check(encounter[0] == "goblin", "combat encounter uses the gump's monster")
	_check(_manager.get_gumps().is_empty(), "combat clears the remaining gumps")
	_check(_manager._combat_active, "manager pauses while combat is active")
	_manager.on_combat_ended()
	_check(not _manager._combat_active, "manager resumes after combat")
	_manager.hero = _hero
	stub_hero.queue_free()
	await get_tree().process_frame


func _check_lifespan_and_reset() -> void:
	_manager.clear_gumps()
	await get_tree().process_frame

	var short_lived = _make_gump("wolf", _hero_cell() + Vector2i(5, 0), 0.05)
	short_lived.age = 2.0
	var state := {"expired": false}
	short_lived.expired.connect(func(_g): state["expired"] = true)
	short_lived._process(0.1)
	_check(state["expired"], "gump expires after its lifespan")

	_manager.spawn_gump("wolf")
	_check(not _manager.get_gumps().is_empty(), "gump exists before reset")
	_manager.reset_encounters()
	_check(_manager.get_gumps().is_empty(), "reset clears gumps")
	_check(_manager.get_spawn_timer() > 0.0, "reset restarts spawn delay")
	await get_tree().process_frame


func _make_gump(enemy_id: String, cell: Vector2i, lifespan: float) -> Node2D:
	var data: Dictionary = _manager.enemy_db.get(enemy_id, {})
	var gump = GumpScript.new()
	gump.configure(
		enemy_id,
		data,
		_manager.alignment_for(enemy_id),
		_hero,
		_tilemap,
		cell,
		lifespan,
		_manager._rng,
		_manager.aggro_range
	)
	_manager.add_child(gump)
	_manager._gumps.append(gump)
	gump.caught_player.connect(_manager._on_gump_caught)
	gump.expired.connect(_manager._on_gump_expired)
	return gump


func _hero_cell() -> Vector2i:
	return _tilemap.local_to_map(_tilemap.to_local(_hero.global_position))


func _cell_distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		_failures.append(description)
		push_error("FAIL: %s" % description)


func _finish() -> void:
	if _failures.is_empty():
		print("All monster gump checks passed.")
		get_tree().quit(0)
	else:
		print("%d monster gump check(s) failed:" % _failures.size())
		for failure in _failures:
			print("  - ", failure)
		get_tree().quit(1)

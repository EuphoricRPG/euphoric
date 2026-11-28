extends Node
# Headless regression test for the Maplegrove village. Run with:
#   godot --headless --path . res://test/maplegrove_test.tscn

var failures := 0
var checks := 0

const EXPECTED_NPCS := {
	"Elder Rowan": Vector2i(21, 10),
	"Sylvie": Vector2i(35, 21),
	"Brann": Vector2i(6, 15),
	"Mariel": Vector2i(18, 23),
	"Taren": Vector2i(41, 19),
	"Elwen": Vector2i(12, 24),
	"Garric": Vector2i(25, 8),
	"Pyria": Vector2i(26, 17),
	"Loric": Vector2i(5, 16),
	"Ysolde": Vector2i(19, 27),
}


func _ready() -> void:
	await get_tree().process_frame
	await _run()
	print("MAPLEGROVE TEST: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)
	else:
		print("ok - " + label)


func _find_npc(village: Node, clean_name: String) -> Node:
	for child in village.get_node("villagers").get_children():
		if child.has_meta("dialog"):
			var info: Dictionary = child.get("npc_info")
			if str(info.get("CLEAN_NAME", "")) == clean_name:
				return child
	return null


func _can_reach(tm: TileMapLayer, target: Vector2i) -> bool:
	var start := Vector2i(24, 29)
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if cell == target:
			return true
		for step in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var next: Vector2i = cell + step
			if seen.has(next) or next.x < 0 or next.y < 0 or next.x >= 48 or next.y >= 32:
				continue
			if GameConstants.is_blocked(tm.get_cell_source_id(next)):
				continue
			seen[next] = true
			queue.append(next)
	return false


func _npc_data(clean_name: String) -> Dictionary:
	for npc in DialogManager.npc_data.get("Maplegrove", []):
		if str(npc.get("CLEAN_NAME", "")) == clean_name:
			return npc
	return {}


func _run() -> void:
	Global.reset_session()
	Party.reset()

	var packed: PackedScene = load("res://scenes/settlement/maplegrove/maplegrove.tscn")
	check(packed != null, "Maplegrove scene loads")
	if packed == null:
		return

	var village: Node2D = packed.instantiate()
	add_child(village)
	await get_tree().process_frame

	var tilemap: TileMapLayer = village.get_node("TileMapLayer")
	check(tilemap.get_used_cells().size() > 1000, "Maplegrove loads a full village map")
	check(village.has_node("start"), "village has a start marker")
	check(village.has_node("exit"), "village has an exit")
	check(str(village.get_node("exit").get("destination_id")) == "village_maplegrove", "exit returns to the overworld marker")
	check(tilemap.get_cell_source_id(Vector2i(24, 7)) == 18, "bramble gate starts blocked")
	check(not _can_reach(tilemap, Vector2i(24, 4)), "hidden grove is sealed before the rite")

	var spawned := 0
	for clean_name in EXPECTED_NPCS.keys():
		var npc := _find_npc(village, clean_name)
		if npc == null:
			check(false, "NPC spawned: " + clean_name)
			continue
		spawned += 1
		var cell := tilemap.local_to_map(tilemap.to_local(npc.global_position))
		check(cell == EXPECTED_NPCS[clean_name], "%s stands at %s (got %s)" % [clean_name, EXPECTED_NPCS[clean_name], cell])
	check(spawned == EXPECTED_NPCS.size(), "all Maplegrove NPCs spawned")

	var sylvie := _npc_data("Sylvie")
	check(Party.is_joinable(sylvie), "Sylvie is joinable")
	check(not Party.can_join(sylvie, "Maplegrove"), "Sylvie waits for the rite")
	check(not Party.get_quest_flag("maplegrove_rite"), "rite starts unfinished")

	# The player is a real body in normal play; the handlers only need a body
	# named "hero" to act on.
	var hero := Node2D.new()
	hero.name = "hero"
	add_child(hero)

	village.call("_on_rune_entered", hero, 1)
	check(not Party.get_quest_flag("maplegrove_rite"), "wrong first rune does not solve the rite")
	for i in [0, 1, 2, 3]:
		village.call("_on_rune_entered", hero, i)
	check(Party.get_quest_flag("maplegrove_rite"), "walking ROOT, THORN, EMBER, FROST solves the rite")
	check(tilemap.get_cell_source_id(Vector2i(24, 7)) == 24, "the bramble gate opens after the rite")
	check(_can_reach(tilemap, Vector2i(24, 4)), "the opened gate leads into the hidden grove")
	check(Party.can_join(sylvie, "Maplegrove"), "Sylvie can join once the rite is done")

	Global.stats.current_hp = 1
	village.call("_on_well_entered", hero)
	check(Global.stats.current_hp == Global.stats.max_hp, "moonwell restores the hero")
	Global.stats.current_hp = 1
	village.call("_on_well_entered", hero)
	check(Global.stats.current_hp == 1, "moonwell only blesses once per visit")

	var gold_before: int = Global.inventory.gold
	village.call("_on_altar_entered", hero)
	check(Global.inventory.has_item("moonstone_charm"), "grove altar grants the Moonstone Charm")
	check(Global.inventory.has_item("mandrake_root", 2), "grove altar grants reagents")
	check(Global.inventory.gold == gold_before + 100, "grove altar grants gold")
	var charm_after_first := int(Global.inventory.items.get("moonstone_charm", 0))
	var mandrake_after_first := int(Global.inventory.items.get("mandrake_root", 0))
	var nightshade_after_first := int(Global.inventory.items.get("nightshade", 0))
	var gold_after_first := Global.inventory.gold
	village.call("_on_altar_entered", hero)
	check(int(Global.inventory.items.get("moonstone_charm", 0)) == charm_after_first, "grove altar cannot grant a second charm")
	check(int(Global.inventory.items.get("mandrake_root", 0)) == mandrake_after_first, "grove altar cannot grant more mandrake")
	check(int(Global.inventory.items.get("nightshade", 0)) == nightshade_after_first, "grove altar cannot grant more nightshade")
	check(Global.inventory.gold == gold_after_first, "grove altar cannot grant gold twice")

	check(Global.get_item_name("moonstone_charm") == "Moonstone Charm", "Moonstone Charm is in the item data")

	# The overworld marker must lead somewhere.
	var overworld: Node = load("res://scenes/overworld/overworld.tscn").instantiate()
	var marker: Node = overworld.get_node("village_maplegrove")
	check(str(marker.get("area_name")) == "Village of Maplegrove", "overworld marker announces Maplegrove")
	check(str(marker.get("target_scene")).ends_with("maplegrove.tscn"), "overworld marker targets the village scene")
	overworld.free()

	village.queue_free()
	hero.queue_free()

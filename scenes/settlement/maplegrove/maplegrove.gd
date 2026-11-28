# Maplegrove: a druid village built around a moonwell and a ring of standing
# stones. Stepping on the four rune stones in the old order opens the bramble
# gate to the hidden grove.
extends Node2D

const MUSIC := preload("res://res/music/A Lucid Dream.ogg")

const RUNE_CELLS := [
	Vector2i(20, 10),  # ROOT
	Vector2i(28, 10),  # THORN
	Vector2i(20, 20),  # EMBER
	Vector2i(28, 20),  # FROST
]
const RUNE_NAMES := ["ROOT", "THORN", "EMBER", "FROST"]

const WELL_CELL := Vector2i(24, 15)
const ALTAR_CELL := Vector2i(24, 4)
const TABLET_CELL := Vector2i(24, 28)
const GATE_CELL := Vector2i(24, 7)

const GRID := 32
const STONE_COLOR := Color(0.72, 0.88, 0.68)
const MOON_COLOR := Color(0.68, 0.84, 1.0)

@onready var tilemap: TileMapLayer = $TileMapLayer

var _rune_step := 0
var _rite_done := false
var _well_used := false
var _tablet_read := false
var _altar_label: Label = null
var _gate_label: Label = null


func _ready() -> void:
	Audio.play_music(MUSIC)
	if FogOfWar.instance:
		FogOfWar.instance.call_deferred("refresh_for_new_scene")

	_rite_done = bool(Party.get_quest_flag("maplegrove_rite", false))
	if _rite_done:
		tilemap.call("open_gate")

	_build_rune_triggers()
	_build_well_trigger()
	_build_altar_trigger()
	_build_tablet_trigger()
	_build_place_labels()


# --- The Rite of the Four Stones ------------------------------------------

func _build_rune_triggers() -> void:
	for i in RUNE_CELLS.size():
		var area := _make_trigger("rune_%d" % i, RUNE_CELLS[i], Vector2(28, 28))
		area.body_entered.connect(_on_rune_entered.bind(i))
		add_child(area)
		_add_world_label(RUNE_NAMES[i], RUNE_CELLS[i], STONE_COLOR, -30, 9)


func _on_rune_entered(body: Node2D, rune_index: int) -> void:
	if body.name != "hero" or _rite_done:
		return

	if rune_index == _rune_step:
		_rune_step += 1
		if _rune_step >= RUNE_NAMES.size():
			_complete_rite()
		else:
			_show_message("The %s stone answers. (%d of 4)" % [RUNE_NAMES[rune_index], _rune_step], "The Standing Stones")
		return

	# Stepping on ROOT after a mistake is a clean restart; any other stone
	# breaks the pattern.
	_rune_step = 1 if rune_index == 0 else 0
	if rune_index == 0:
		_show_message("You begin again at the ROOT stone.", "The Standing Stones")
	else:
		_show_message("The stones fall silent. Begin again with ROOT.", "The Standing Stones")


func _complete_rite() -> void:
	_rite_done = true
	Party.set_quest_flag("maplegrove_rite", true)
	tilemap.call("open_gate")
	_pulse_ring(GATE_CELL, STONE_COLOR)
	if _altar_label:
		_altar_label.visible = true
	if _gate_label:
		_gate_label.visible = false
	_show_message("The four stones sing as one. The bramble gate opens!", "The Standing Stones")


# --- The Moonwell ---------------------------------------------------------

func _build_well_trigger() -> void:
	var area := _make_trigger("moonwell", WELL_CELL, Vector2(5 * GRID, 5 * GRID))
	area.body_entered.connect(_on_well_entered)
	add_child(area)
	_add_world_label("THE MOONWELL", WELL_CELL, MOON_COLOR, -62, 10)


func _on_well_entered(body: Node2D) -> void:
	if body.name != "hero" or _well_used:
		return
	_well_used = true
	Global.stats.current_hp = Global.stats.max_hp
	Global.stats.current_mp = Global.stats.max_mp
	for member in Party.members:
		Party.set_member_hp(str(member.get("id", "")), int(member.get("max_hp", 1)))
	_pulse_ring(WELL_CELL, MOON_COLOR)
	_show_message("Silver light fills the well. Your wounds close and your spirit clears.", "The Moonwell")


# --- The Hidden Grove -----------------------------------------------------

func _build_altar_trigger() -> void:
	var area := _make_trigger("moon_altar", ALTAR_CELL, Vector2(3 * GRID, 3 * GRID))
	area.body_entered.connect(_on_altar_entered)
	add_child(area)
	_altar_label = _add_world_label("THE MOON ALTAR", ALTAR_CELL, MOON_COLOR, -34, 10)
	_altar_label.visible = _rite_done


func _on_altar_entered(body: Node2D) -> void:
	if body.name != "hero" or not _rite_done:
		return
	if Party.get_quest_flag("maplegrove_charm"):
		return
	Party.set_quest_flag("maplegrove_charm", true)
	Global.inventory.add_item("moonstone_charm")
	Global.inventory.add_item("mandrake_root", 2)
	Global.inventory.add_item("nightshade", 2)
	Global.inventory.gold += 100
	_pulse_ring(ALTAR_CELL, STONE_COLOR)
	_show_message("You take the Moonstone Charm and the grove's hidden cache.", "The Hidden Grove")


func _build_tablet_trigger() -> void:
	var area := _make_trigger("old_rite_tablet", TABLET_CELL, Vector2(40, 40))
	area.body_entered.connect(_on_tablet_entered)
	add_child(area)
	_add_world_label("THE OLD RITE", TABLET_CELL + Vector2i(2, 0), STONE_COLOR, -18, 9)


func _on_tablet_entered(body: Node2D) -> void:
	if body.name != "hero" or _tablet_read:
		return
	_tablet_read = true
	if _rite_done:
		_show_message("The mossy tablet is quiet now. The gate stands open.", "Weathered Stone")
	else:
		_show_message("A mossy stone reads: walk the circle — ROOT, THORN, EMBER, FROST.", "Weathered Stone")


func _build_place_labels() -> void:
	var wood := Color(0.86, 0.79, 0.56)
	_add_world_label("ELDER'S HALL", Vector2i(8, 17), wood, -12, 9)
	_add_world_label("HERB HUT", Vector2i(36, 17), wood, -12, 9)
	_add_world_label("WATCH HUT", Vector2i(6, 8), wood, -12, 9)
	_add_world_label("LONGHOUSE", Vector2i(36, 24), wood, -12, 9)
	_gate_label = _add_world_label("THE BRAMBLE GATE", GATE_CELL, STONE_COLOR, -26, 9)
	_gate_label.visible = not _rite_done


# --- Presentation helpers -------------------------------------------------

func _make_trigger(trigger_name: String, cell: Vector2i, size: Vector2) -> Area2D:
	var area := Area2D.new()
	area.name = trigger_name
	area.position = _cell_center(cell)
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = size
	collision.shape = shape
	area.add_child(collision)
	return area


func _add_world_label(text: String, cell: Vector2i, color: Color, y_offset: float, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.position = _cell_center(cell) + Vector2(-80, y_offset)
	label.size = Vector2(160, 22)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", load("res://res/blackchancery.regular.ttf"))
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.03, 0.9))
	label.add_theme_constant_override("outline_size", 3)
	label.z_index = 3
	add_child(label)
	return label


func _pulse_ring(cell: Vector2i, color: Color) -> void:
	var ring := Line2D.new()
	ring.width = 3.0
	ring.default_color = color
	ring.closed = true
	ring.z_index = 2
	for i in 24:
		var angle := TAU * float(i) / 24.0
		ring.add_point(Vector2(cos(angle), sin(angle)) * 20.0)
	ring.position = _cell_center(cell)
	add_child(ring)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector2(4.0, 4.0), 1.4).set_ease(Tween.EASE_OUT)
	tween.tween_property(ring, "modulate:a", 0.0, 1.4)
	tween.chain().tween_callback(ring.queue_free)


func _cell_center(cell: Vector2i) -> Vector2:
	return Vector2(cell.x * GRID + GRID / 2.0, cell.y * GRID + GRID / 2.0)


func _show_message(text: String, speaker: String = "Maplegrove") -> void:
	Party.emit_message(speaker, text)

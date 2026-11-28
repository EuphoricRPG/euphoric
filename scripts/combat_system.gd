extends Node2D
class_name CombatSystem

const GRID_SIZE = GameConstants.GRID_SIZE
const GRID_WIDTH = 15
const GRID_HEIGHT = 11

enum CombatState {
	WAITING_FOR_ACTION,
	SELECTING_ATTACK_TARGET,
	SELECTING_SPELL_TARGET,
	ANIMATING,
	LOOTING,
	COMBAT_WON,
	COMBAT_LOST
}

var current_state: CombatState = CombatState.WAITING_FOR_ACTION
var initiative_order: Array[CombatUnit] = []
var current_unit_index: int = 0
var current_unit: CombatUnit = null

var tilemap: TileMapLayer
var cursor: Sprite2D
var status_label: Label
var party_warning_label: Label
var initiative_panel: Panel
var initiative_list: VBoxContainer
var attack_cursor_position: Vector2i = Vector2i(0, 0)
var spellbook_ui: SpellbookUI = null
var pending_spell: String = ""
var spell_target_range: int = 1

var enemies: Array[CombatUnit] = []
var player_units: Array[CombatUnit] = []

# Enemy data loaded from JSON
static var enemy_db: Dictionary = {}
# Which enemies to spawn (set before adding to tree)
var encounter_enemies: Array[String] = []
# Overworld tile type string where encounter happened (set before adding to tree)
var overworld_tile: String = "4"

var hit_sfx = preload("res://res/The Essential Retro Video Game Sound Effects Collection [512 sounds] By Juhani Junkala/Weapons/Single Shot Sounds/sfx_weapon_singleshot1.wav")
var death_sfx = preload("res://res/The Essential Retro Video Game Sound Effects Collection [512 sounds] By Juhani Junkala/Death Screams/Human/sfx_deathscream_human5.wav")
var miss_sfx = preload("res://res/The Essential Retro Video Game Sound Effects Collection [512 sounds] By Juhani Junkala/Weapons/Melee/sfx_wpn_dagger.wav")

signal combat_ended(victory: bool)

func _ready():
	if enemy_db.is_empty():
		load_enemy_db()
	setup_tilemap()
	setup_ui()
	setup_cursor()
	spawn_combat_units()
	initialize_initiative()
	spellbook_ui = SpellbookUI.new()
	spellbook_ui.spell_chosen.connect(_on_spell_chosen)
	add_child(spellbook_ui)
	# Make combat camera current
	var cam = get_parent().get_node_or_null("Camera2D")
	if cam:
		cam.make_current()
	if Party.pending_combat_warning != "":
		party_warning_label.text = Party.pending_combat_warning
		Party.pending_combat_warning = ""
	start_turn()

static func load_enemy_db():
	var file = FileAccess.open("res://data/enemies.json", FileAccess.READ)
	if file:
		enemy_db = JSON.parse_string(file.get_as_text())
		file.close()

# --- Setup ---

func setup_tilemap():
	tilemap = TileMapLayer.new()
	tilemap.name = "CombatGrid"
	tilemap.tile_set = load("res://res/euphoric.tres")
	add_child(tilemap)
	for y in range(GRID_HEIGHT):
		for x in range(GRID_WIDTH):
			var tile_id = get_terrain_for_position(x, y)
			tilemap.set_cell(Vector2i(x, y), tile_id, Vector2i(0, 0), 0)

func get_terrain_for_position(x: int, y: int) -> int:
	# Returns real tileset source IDs: 0=deep_water, 1=water, 2=shallow, 3=swamp,
	# 4=grass, 5=scrub, 6=forest, 7=hill, 8=mountain
	match overworld_tile:
		"3":  # Swamp encounter
			if randi() % 5 == 0: return 2   # Shallow water puddles
			if randi() % 3 == 0: return 3   # Swamp
			return 4                          # Grass
		"4":  # Grass encounter
			if (x + y) % 9 == 0: return 5   # Occasional scrub
			return 4                          # Grass
		"5":  # Scrub encounter
			if randi() % 4 == 0: return 7   # Rocky hill
			if randi() % 3 == 0: return 5   # Scrub
			return 4                          # Grass
		"6":  # Forest encounter
			if randi() % 3 == 0: return 6   # Forest trees
			if randi() % 5 == 0: return 5   # Scrub undergrowth
			return 4                          # Grass clearings
		"7":  # Hill encounter
			if randi() % 3 == 0: return 7   # Hills
			if randi() % 5 == 0: return 5   # Scrub
			return 4                          # Grass
		"8":  # Mountain encounter
			if randi() % 3 == 0: return 8   # Mountain
			if randi() % 2 == 0: return 7   # Hill
			return 4                          # Grass patches
		_:  # Default
			if (x + y) % 7 == 0: return 5
			return 4

func setup_cursor():
	cursor = Sprite2D.new()
	cursor.name = "Cursor"
	var cursor_img = Image.create(GRID_SIZE, GRID_SIZE, false, Image.FORMAT_RGBA8)
	cursor_img.fill(Color(0, 0, 0, 0))
	for i in range(GRID_SIZE):
		cursor_img.set_pixel(i, 0, Color.YELLOW)
		cursor_img.set_pixel(i, GRID_SIZE - 1, Color.YELLOW)
		cursor_img.set_pixel(0, i, Color.YELLOW)
		cursor_img.set_pixel(GRID_SIZE - 1, i, Color.YELLOW)
	cursor.texture = ImageTexture.create_from_image(cursor_img)
	cursor.centered = false
	cursor.visible = false
	add_child(cursor)

func setup_ui():
	status_label = Label.new()
	status_label.position = Vector2(20, GRID_HEIGHT * GRID_SIZE + 5)
	status_label.custom_minimum_size = Vector2(GRID_WIDTH * GRID_SIZE - 40, 40)
	status_label.add_theme_color_override("font_color", Color.WHITE)
	status_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	status_label.add_theme_constant_override("shadow_offset_x", 2)
	status_label.add_theme_constant_override("shadow_offset_y", 2)
	status_label.add_theme_font_size_override("font_size", 16)
	add_child(status_label)

	initiative_panel = Panel.new()
	initiative_panel.size = Vector2(200, 300)
	initiative_panel.position = Vector2(GRID_WIDTH * GRID_SIZE + 20, 20)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.2, 0.2, 0.3, 0.9)
	style.border_width_left = 2; style.border_width_right = 2
	style.border_width_top = 2; style.border_width_bottom = 2
	style.border_color = Color(0.8, 0.8, 0.8, 1)
	initiative_panel.add_theme_stylebox_override("panel", style)
	add_child(initiative_panel)

	var title = Label.new()
	title.text = "Turn Order"
	title.position = Vector2(10, 10)
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", Color.WHITE)
	initiative_panel.add_child(title)

	initiative_list = VBoxContainer.new()
	initiative_list.position = Vector2(10, 40)
	initiative_list.custom_minimum_size = Vector2(180, 250)
	initiative_panel.add_child(initiative_list)

	# Companions can call out dangers before the first turn begins.
	party_warning_label = Label.new()
	party_warning_label.position = Vector2(20, GRID_HEIGHT * GRID_SIZE + 44)
	party_warning_label.custom_minimum_size = Vector2(GRID_WIDTH * GRID_SIZE - 40, 26)
	party_warning_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.35))
	party_warning_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	party_warning_label.add_theme_constant_override("shadow_offset_x", 2)
	party_warning_label.add_theme_constant_override("shadow_offset_y", 2)
	party_warning_label.add_theme_font_size_override("font_size", 14)
	add_child(party_warning_label)

# --- Spawning ---

func spawn_combat_units():
	# Single hero unit
	var weapon_id = Global.inventory.equipped.get("weapon", "")
	var weapon_data = Global.get_item_data(weapon_id)
	var hero_unit = CombatUnit.new(Global.stats.player_name, true, weapon_id, "res://res/sprites/avatar.png")
	hero_unit.is_hero = true
	hero_unit.max_hp = Global.stats.max_hp
	hero_unit.current_hp = Global.stats.current_hp
	hero_unit.attack_power = Global.stats.attack_power + weapon_data.get("damage", 0)
	hero_unit.defense = Global.stats.defense + Global.get_equip_bonus("defense")
	hero_unit.dex_modifier = Global.stats.initiative_mod
	hero_unit.hit_pct = Global.stats.hit_pct
	hero_unit.dodge_pct = Global.stats.dodge_pct
	hero_unit.attack_range = weapon_data.get("range", 1)
	hero_unit.grid_pos = Vector2i(3, 5)
	hero_unit.position = Vector2(3 * GRID_SIZE, 5 * GRID_SIZE)
	add_child(hero_unit)
	player_units.append(hero_unit)

	# Companions fight beside the hero and can be controlled on their turns.
	var companion_positions := [
		Vector2i(2, 4), Vector2i(2, 6), Vector2i(1, 5), Vector2i(1, 4)
	]
	var companion_index := 0
	for member in Party.members:
		if int(member.get("hp", 0)) <= 0:
			continue
		if companion_index >= companion_positions.size():
			break
		var pos: Vector2i = companion_positions[companion_index]
		companion_index += 1
		var companion_weapon := Party.member_weapon(member)
		var companion_weapon_data := Global.get_item_data(companion_weapon)
		var pet := CombatUnit.new(
			str(member.get("name", "Companion")),
			true,
			companion_weapon,
			str(member.get("sprite_path", ""))
		)
		pet.is_hero = false
		pet.party_id = str(member.get("id", ""))
		pet.max_hp = maxi(1, int(member.get("max_hp", 20)))
		pet.current_hp = clampi(int(member.get("hp", pet.max_hp)), 1, pet.max_hp)
		pet.attack_power = maxi(1, int(member.get("attack", 5))
			+ int(companion_weapon_data.get("damage", 0))
			+ Party.member_equipment_bonus(member, "attack"))
		pet.defense = maxi(0, int(member.get("defense", 2))
			+ Party.member_equipment_bonus(member, "defense"))
		pet.dex_modifier = int(member.get("dex", 0))
		pet.hit_pct = int(member.get("hit", 70))
		pet.dodge_pct = int(member.get("dodge", 5))
		pet.attack_range = Party.member_attack_range(member)
		pet.grid_pos = pos
		pet.position = Vector2(pos.x * GRID_SIZE, pos.y * GRID_SIZE)
		add_child(pet)
		player_units.append(pet)

	# Enemies from encounter data or defaults
	if encounter_enemies.is_empty():
		encounter_enemies = ["goblin"]

	var enemy_positions = [
		Vector2i(11, 5), Vector2i(12, 3), Vector2i(12, 7), Vector2i(13, 5)
	]
	for i in range(encounter_enemies.size()):
		var enemy_id = encounter_enemies[i]
		var data = enemy_db.get(enemy_id, {})
		if data.is_empty():
			continue
		var pos = enemy_positions[i % enemy_positions.size()]
		var enemy_weapon = data.get("weapon", "sword")
		var enemy_weapon_data = Global.get_item_data(enemy_weapon)
		var unit = CombatUnit.new(data.get("name", enemy_id), false, enemy_weapon, data.get("image", ""))
		# New bestiary entries use STR / DEX / CON. Older entries with explicit
		# hp / attack / defense still load through these fallbacks.
		var enemy_con: int = int(data.get("con", 4))
		unit.max_hp = int(data.get("hp", enemy_con * 3))
		unit.current_hp = unit.max_hp
		unit.attack_power = int(data.get("attack", data.get("str", 4)))
		unit.defense = int(data.get("defense", enemy_con / 3.0))
		unit.dex_modifier = int(data.get("dex", 0))
		unit.xp_value = int(data.get("xp", 5))
		unit.attack_range = enemy_weapon_data.get("range", 1)
		unit.grid_pos = pos
		unit.position = Vector2(pos.x * GRID_SIZE, pos.y * GRID_SIZE)
		add_child(unit)
		enemies.append(unit)

# --- Initiative ---

func initialize_initiative():
	var all_units = player_units + enemies
	for unit in all_units:
		unit.initiative = randi_range(1, 20) + unit.dex_modifier
	all_units.sort_custom(func(a, b): return a.initiative > b.initiative)
	initiative_order = all_units
	current_unit_index = 0
	update_initiative_display()

func update_initiative_display():
	for child in initiative_list.get_children():
		child.queue_free()
	for i in range(initiative_order.size()):
		var unit = initiative_order[i]
		if not is_instance_valid(unit) or unit.current_hp <= 0:
			continue
		var label = Label.new()
		label.text = "%s (%d)" % [unit.unit_name, unit.initiative]
		if i == current_unit_index:
			label.add_theme_color_override("font_color", Color.YELLOW)
			label.text = "► " + label.text
		else:
			label.add_theme_color_override("font_color", Color.WHITE if unit.is_player else Color.RED)
		initiative_list.add_child(label)

# --- Turn flow ---

func _hero_unit() -> CombatUnit:
	for unit in player_units:
		if is_instance_valid(unit) and unit.is_hero and unit.current_hp > 0:
			return unit
	return null

func _defeat_enemy(enemy: CombatUnit) -> int:
	if not is_instance_valid(enemy) or not enemies.has(enemy):
		return 0
	var enemy_pos := enemy.grid_pos
	var xp := enemy.xp_value
	enemies.erase(enemy)
	enemy.queue_free()
	Global.stats.xp += xp
	show_death_effect()
	drop_loot_chest(enemy_pos)
	return xp

func _defeat_player_unit(unit: CombatUnit) -> void:
	if not is_instance_valid(unit):
		return
	if unit.party_id != "":
		Party.set_member_hp(unit.party_id, 0)
	player_units.erase(unit)
	unit.queue_free()
	show_death_effect()
	if unit.is_hero:
		check_defeat()

func _tick_unit_statuses(unit: CombatUnit) -> bool:
	var skipped := false
	for status_name in unit.statuses.keys():
		if not unit.statuses.has(status_name):
			continue
		var info: Dictionary = unit.statuses[status_name]
		if status_name in ["sleep", "fear", "charm", "confuse"]:
			skipped = true
		if status_name == "poison":
			var damage := maxi(1, int(info.get("power", 1)))
			unit.take_damage(damage)
			update_status("%s suffers %d poison damage." % [unit.unit_name, damage])
			if unit.current_hp <= 0:
				if unit.is_player:
					_defeat_player_unit(unit)
				else:
					_defeat_enemy(unit)
				return true
		info["turns"] = int(info.get("turns", 1)) - 1
		if int(info["turns"]) <= 0:
			unit.statuses.erase(status_name)
	return skipped

func start_turn():
	if current_state == CombatState.COMBAT_WON or current_state == CombatState.COMBAT_LOST or current_state == CombatState.LOOTING:
		return
	if initiative_order.is_empty():
		return
	# A spellbook left open across the end of a turn must not let the next
	# actor's turn be driven by the previous caster.
	if spellbook_ui and spellbook_ui.is_open():
		spellbook_ui.close()
	if current_unit_index >= initiative_order.size():
		current_unit_index = 0
	current_unit = initiative_order[current_unit_index]
	if not is_instance_valid(current_unit) or current_unit.current_hp <= 0:
		next_turn()
		return
	if current_unit.is_summon:
		current_unit.summon_turns -= 1
		if current_unit.summon_turns <= 0:
			_expire_summon(current_unit)
			start_turn()
			return
	var skipped := _tick_unit_statuses(current_unit)
	if current_state == CombatState.COMBAT_WON or current_state == CombatState.COMBAT_LOST:
		return
	if enemies.is_empty():
		check_victory()
		return
	if not is_instance_valid(current_unit) or current_unit.current_hp <= 0:
		next_turn()
		return
	if skipped:
		update_status("%s is held by magic and loses the turn." % current_unit.unit_name)
		await get_tree().create_timer(0.7).timeout
		next_turn()
		return
	current_unit.has_acted = false
	update_initiative_display()
	if current_unit.is_player:
		current_state = CombatState.WAITING_FOR_ACTION
		update_status("%s's turn! Arrows move, A attack, M magic, ESC skip." % current_unit.unit_name)
	else:
		current_state = CombatState.ANIMATING
		update_status("%s's turn..." % current_unit.unit_name)
		await get_tree().create_timer(0.5).timeout
		execute_enemy_ai()

func next_turn():
	current_unit_index += 1
	start_turn()

func end_turn():
	if current_unit and current_unit.pending_actions > 0:
		current_unit.pending_actions -= 1
		current_unit.has_acted = false
		update_initiative_display()
		if current_unit.is_player:
			current_state = CombatState.WAITING_FOR_ACTION
			update_status("%s acts again!" % current_unit.unit_name)
		else:
			current_state = CombatState.ANIMATING
			update_status("%s acts again..." % current_unit.unit_name)
			await get_tree().create_timer(0.5).timeout
			execute_enemy_ai()
		return
	if current_unit:
		current_unit.has_acted = true
	next_turn()

# --- Input ---

func _input(event):
	if spellbook_ui and spellbook_ui.is_open():
		return
	if current_state == CombatState.COMBAT_WON or current_state == CombatState.COMBAT_LOST:
		if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
			combat_ended.emit(current_state == CombatState.COMBAT_WON)
		return
	# Looting is a victory state, not a unit turn. In particular, poison can
	# kill the last enemy while current_unit still points at that enemy.
	if current_state == CombatState.LOOTING:
		handle_looting_input(event)
		return
	if not current_unit or not current_unit.is_player:
		return
	match current_state:
		CombatState.WAITING_FOR_ACTION:
			handle_action_input(event)
		CombatState.SELECTING_ATTACK_TARGET:
			handle_attack_targeting(event)
		CombatState.SELECTING_SPELL_TARGET:
			handle_spell_targeting(event)

func handle_action_input(event):
	if event.is_action_pressed("move_up"):
		attempt_move(Vector2i(0, -1))
	elif event.is_action_pressed("move_down"):
		attempt_move(Vector2i(0, 1))
	elif event.is_action_pressed("move_left"):
		attempt_move(Vector2i(-1, 0))
	elif event.is_action_pressed("move_right"):
		attempt_move(Vector2i(1, 0))
	elif event.is_action_pressed("ui_combat"):
		start_attack_targeting()
	elif event.is_action_pressed("ui_spellbook"):
		spellbook_ui.open("combat", self)
	elif event.is_action_pressed("ui_cancel"):
		end_turn()

# --- Movement ---

func handle_looting_input(event):
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		combat_ended.emit(true)
		return
	if event.is_action_pressed("move_up"):
		loot_move(Vector2i(0, -1))
	elif event.is_action_pressed("move_down"):
		loot_move(Vector2i(0, 1))
	elif event.is_action_pressed("move_left"):
		loot_move(Vector2i(-1, 0))
	elif event.is_action_pressed("move_right"):
		loot_move(Vector2i(1, 0))

func loot_move(direction: Vector2i):
	var unit = player_units[0]
	var new_pos = unit.grid_pos + direction
	if new_pos.x < 0 or new_pos.x >= GRID_WIDTH or new_pos.y < 0 or new_pos.y >= GRID_HEIGHT:
		return
	unit.grid_pos = new_pos
	unit.position = Vector2(new_pos.x * GRID_SIZE, new_pos.y * GRID_SIZE)
	if collect_chest_at_position(new_pos):
		# Check if more loot remains
		var has_loot = false
		for child in get_children():
			if child is LootChest:
				has_loot = true
				break
		if not has_loot:
			current_state = CombatState.COMBAT_WON
			update_status("All loot collected! Press Enter to continue.")

func attempt_move(direction: Vector2i):
	var new_pos = current_unit.grid_pos + direction
	if new_pos.x < 0 or new_pos.x >= GRID_WIDTH or new_pos.y < 0 or new_pos.y >= GRID_HEIGHT:
		update_status("Can't move there!")
		return
	if is_position_occupied(new_pos):
		update_status("Space occupied!")
		return
	current_unit.grid_pos = new_pos
	current_unit.position = Vector2(new_pos.x * GRID_SIZE, new_pos.y * GRID_SIZE)
	if collect_chest_at_position(new_pos):
		await get_tree().create_timer(0.8).timeout
	await get_tree().create_timer(0.3).timeout
	end_turn()

# --- Attack targeting ---

func start_attack_targeting():
	current_state = CombatState.SELECTING_ATTACK_TARGET
	cursor.visible = true
	attack_cursor_position = current_unit.grid_pos
	update_cursor_position()
	update_status("Select target (arrows), Enter to attack, ESC to cancel.")

func handle_attack_targeting(event):
	if event.is_action_pressed("move_up"):
		move_attack_cursor(Vector2i(0, -1))
	elif event.is_action_pressed("move_down"):
		move_attack_cursor(Vector2i(0, 1))
	elif event.is_action_pressed("move_left"):
		move_attack_cursor(Vector2i(-1, 0))
	elif event.is_action_pressed("move_right"):
		move_attack_cursor(Vector2i(1, 0))
	elif event.is_action_pressed("ui_accept"):
		execute_attack()
	elif event.is_action_pressed("ui_cancel"):
		current_state = CombatState.WAITING_FOR_ACTION
		cursor.visible = false
		update_status("%s's turn! Arrows to move, A to attack." % current_unit.unit_name)

func move_attack_cursor(delta: Vector2i):
	var new_pos = attack_cursor_position + delta
	if current_unit.grid_pos.distance_to(new_pos) <= _targeting_range():
		attack_cursor_position = new_pos
		update_cursor_position()

func _targeting_range() -> int:
	if current_state == CombatState.SELECTING_SPELL_TARGET:
		return spell_target_range
	return current_unit.attack_range

# --- Spell casting ---

func _on_spell_chosen(spell_id: String) -> void:
	if not is_instance_valid(current_unit) or not current_unit.is_player:
		return
	var spell: Dictionary = Magic.get_spell(spell_id)
	if spell.is_empty():
		return
	var effect: Dictionary = spell.get("effect", {})
	var target := str(effect.get("target", "self"))
	var effect_type := str(effect.get("type", ""))
	pending_spell = spell_id
	if target == "enemy" or effect_type == "blink":
		start_spell_targeting(spell)
	else:
		cast_spell(spell_id, current_unit.grid_pos)

func start_spell_targeting(spell: Dictionary) -> void:
	current_state = CombatState.SELECTING_SPELL_TARGET
	cursor.visible = true
	var effect: Dictionary = spell.get("effect", {})
	spell_target_range = maxi(1, int(effect.get("range", 4)))
	var nearest := find_nearest_enemy(current_unit)
	# Blink is aimed at empty ground, so start the cursor on the caster.
	var ground_target := str(effect.get("type", "")) == "blink"
	if ground_target or nearest == null:
		attack_cursor_position = current_unit.grid_pos
	else:
		attack_cursor_position = nearest.grid_pos
	update_cursor_position()
	update_status("Cast %s — select target (range %d), Enter to cast, ESC to cancel." % [
		str(spell.get("name", "")), spell_target_range
	])

func handle_spell_targeting(event: InputEvent) -> void:
	if event.is_action_pressed("move_up"):
		move_attack_cursor(Vector2i(0, -1))
	elif event.is_action_pressed("move_down"):
		move_attack_cursor(Vector2i(0, 1))
	elif event.is_action_pressed("move_left"):
		move_attack_cursor(Vector2i(-1, 0))
	elif event.is_action_pressed("move_right"):
		move_attack_cursor(Vector2i(1, 0))
	elif event.is_action_pressed("ui_accept"):
		execute_spell_target()
	elif event.is_action_pressed("ui_cancel"):
		pending_spell = ""
		current_state = CombatState.WAITING_FOR_ACTION
		cursor.visible = false
		update_status("%s's turn! Arrows move, A attack, M magic, ESC skip." % current_unit.unit_name)

func execute_spell_target() -> void:
	var spell: Dictionary = Magic.get_spell(pending_spell)
	var effect: Dictionary = spell.get("effect", {})
	if str(effect.get("type", "")) == "blink":
		var range := maxi(1, int(effect.get("range", spell_target_range)))
		var error := _blink_destination_error(attack_cursor_position, range)
		if error != "":
			update_status(error)
			return
		var blink_id := pending_spell
		pending_spell = ""
		cast_spell(blink_id, attack_cursor_position)
		return
	var target := get_unit_at_position(attack_cursor_position)
	if target == null:
		update_status("No target there!")
		return
	if target.is_player:
		update_status("You cannot aim that spell at an ally.")
		return
	if current_unit.grid_pos.distance_to(attack_cursor_position) > spell_target_range:
		update_status("Target is out of range!")
		return
	var spell_id := pending_spell
	pending_spell = ""
	cast_spell(spell_id, attack_cursor_position)


func _blink_destination_error(pos: Vector2i, range: int) -> String:
	if pos.x < 0 or pos.x >= GRID_WIDTH or pos.y < 0 or pos.y >= GRID_HEIGHT:
		return "The blink would leave the field."
	if current_unit == null or current_unit.grid_pos.distance_to(pos) > range:
		return "That destination is out of range."
	if is_position_occupied(pos):
		return "The blink would land on occupied ground."
	return ""


func cast_spell(spell_id: String, target_pos: Vector2i) -> void:
	# Validate blink ground before Magic.cast deducts a charge or MP.
	var preview: Dictionary = Magic.get_spell(spell_id)
	var preview_effect: Dictionary = preview.get("effect", {})
	if str(preview_effect.get("type", "")) == "blink":
		var range := maxi(1, int(preview_effect.get("range", spell_target_range)))
		var error := _blink_destination_error(target_pos, range)
		if error != "":
			update_status(error)
			return
	pending_spell = ""
	current_state = CombatState.ANIMATING
	cursor.visible = false
	var result := Magic.cast(spell_id, {"in_combat": true})
	if not result.get("ok", false):
		update_status(str(result.get("message", "The spell fails.")))
		await get_tree().create_timer(0.7).timeout
		current_state = CombatState.WAITING_FOR_ACTION
		return
	var spell: Dictionary = result.get("spell", {})
	var effect: Dictionary = result.get("effect", {})
	var detail := _apply_combat_effect(effect, target_pos)
	update_status("%s — %s" % [str(spell.get("name", "Spell")), detail])
	await get_tree().create_timer(0.8).timeout
	if current_state == CombatState.COMBAT_WON or current_state == CombatState.COMBAT_LOST or current_state == CombatState.LOOTING:
		return
	if enemies.is_empty():
		check_victory()
		return
	if _hero_unit() == null:
		check_defeat()
		return
	end_turn()

func _apply_combat_effect(effect: Dictionary, target_pos: Vector2i) -> String:
	var kind := str(effect.get("type", ""))
	var power := int(effect.get("power", 0))
	match kind:
		"damage":
			return _combat_damage(effect, target_pos)
		"kill":
			var targets := _spell_targets(effect, target_pos)
			if targets.is_empty():
				return "the killing word finds no one."
			var killed := ""
			for enemy in targets:
				if is_instance_valid(enemy):
					killed = enemy.unit_name
					enemy.take_damage(9999)
					show_hit_flash(enemy)
					_defeat_enemy(enemy)
			return "the word unmakes %s." % killed
		"heal":
			# Companions can channel healing too; the caster is the natural
			# recipient of a self/ally spell.
			var recipient := current_unit if is_instance_valid(current_unit) else _hero_unit()
			if recipient == null:
				return "there is no one to heal."
			recipient.heal(power)
			return "restores %d health." % power
		"resurrect":
			for member in Party.members:
				if int(member.get("hp", 0)) <= 0:
					var revived := _revive_companion(member)
					if revived != null:
						return "calls %s back from the dark." % revived.unit_name
			var recipient2 := current_unit if is_instance_valid(current_unit) else _hero_unit()
			if recipient2 == null:
				return "the dead are beyond this rite."
			recipient2.heal(recipient2.max_hp)
			return "restores the caster completely."
		"cure":
			current_unit.statuses.erase("poison")
			return "the poison is purged."
		"awaken":
			for status in ["sleep", "charm", "confuse", "fear"]:
				current_unit.statuses.erase(status)
			return "the mind is clear again."
		"turn_undead":
			return _combat_turn_undead(effect)
		"protection":
			return _apply_status(effect, "protection")
		"sleep":
			return _apply_status(effect, "sleep")
		"fear":
			return _apply_status(effect, "fear")
		"charm":
			return _apply_status(effect, "charm")
		"confuse":
			return _apply_status(effect, "confuse")
		"invisibility":
			current_unit.add_status("invisible", int(effect.get("turns", 1)), 0)
			return "the caster fades from sight."
		"haste":
			current_unit.pending_actions = maxi(current_unit.pending_actions, 1)
			return "time bends — the caster may act again."
		"time_stop":
			current_unit.pending_actions = maxi(current_unit.pending_actions, int(effect.get("turns", 1)))
			return "the world stops."
		"negate":
			var stripped := 0
			for enemy in enemies:
				if is_instance_valid(enemy) and not enemy.statuses.is_empty():
					enemy.statuses.clear()
					stripped += 1
			return "enchantments fall from %d enemies." % stripped if stripped > 0 else "no enchantments answer."
		"blink":
			var blink_error := _blink_destination_error(target_pos, maxi(1, int(effect.get("range", spell_target_range))))
			if blink_error != "":
				return blink_error
			current_unit.grid_pos = target_pos
			current_unit.position = Vector2(target_pos.x * GRID_SIZE, target_pos.y * GRID_SIZE)
			return "the caster steps through the world."
		"summon":
			return _summon_ally(str(effect.get("summon", "wolf")), int(effect.get("turns", 0)))
		_:
			return "the spell takes hold."

func _combat_damage(effect: Dictionary, target_pos: Vector2i) -> String:
	var targets := _spell_targets(effect, target_pos)
	if targets.is_empty():
		return "no enemy is caught in the spell."
	var power := int(effect.get("power", 0))
	var lines: Array[String] = []
	for enemy in targets:
		if not is_instance_valid(enemy) or enemy.current_hp <= 0:
			continue
		var damage := maxi(1, power + randi_range(-2, 2))
		enemy.take_damage(damage)
		show_hit_flash(enemy)
		if effect.has("poison"):
			enemy.add_status("poison", int(effect.get("poison", 2)), maxi(2, int(power / 3)))
		lines.append("%s -%d" % [enemy.unit_name, damage])
		if enemy.current_hp <= 0:
			_defeat_enemy(enemy)
	return "damage: " + ", ".join(lines) if not lines.is_empty() else "the spell fizzles."

func _combat_turn_undead(effect: Dictionary) -> String:
	var power := int(effect.get("power", 0))
	var lines: Array[String] = []
	for enemy in enemies.duplicate():
		if not is_instance_valid(enemy) or enemy.current_hp <= 0:
			continue
		if not enemy.is_undead():
			continue
		var damage := maxi(1, power + randi_range(-2, 2))
		enemy.take_damage(damage)
		show_hit_flash(enemy)
		lines.append("%s -%d" % [enemy.unit_name, damage])
		if enemy.current_hp <= 0:
			_defeat_enemy(enemy)
	if lines.is_empty():
		return "no undead answer the words."
	return "the dead recoil: " + ", ".join(lines)

func _apply_status(effect: Dictionary, status_name: String) -> String:
	var turns := int(effect.get("turns", 1))
	var power := int(effect.get("power", 0))
	var target := str(effect.get("target", "enemy"))
	var targets: Array[CombatUnit] = []
	match target:
		"self", "ally":
			targets.append(current_unit)
		"all_allies":
			for unit in player_units:
				if is_instance_valid(unit):
					targets.append(unit)
		"enemy":
			targets = _spell_targets(effect, attack_cursor_position)
		"all_enemies":
			for unit in enemies:
				if is_instance_valid(unit):
					targets.append(unit)
	for unit in targets:
		unit.add_status(status_name, turns, power)
	var label := status_name.capitalize()
	return "%s settles over %d target(s) for %d turns." % [label, targets.size(), turns]

func _spell_targets(effect: Dictionary, target_pos: Vector2i) -> Array[CombatUnit]:
	var result: Array[CombatUnit] = []
	var target := str(effect.get("target", "enemy"))
	var radius := int(effect.get("radius", 0))
	if target == "all_enemies":
		for enemy in enemies:
			if is_instance_valid(enemy) and enemy.current_hp > 0:
				result.append(enemy)
		return result
	for enemy in enemies:
		if not is_instance_valid(enemy) or enemy.current_hp <= 0:
			continue
		if absi(enemy.grid_pos.x - target_pos.x) <= radius and absi(enemy.grid_pos.y - target_pos.y) <= radius:
			result.append(enemy)
	return result

func find_nearest_enemy(from_unit: CombatUnit) -> CombatUnit:
	var nearest: CombatUnit = null
	var min_dist := INF
	for enemy in enemies:
		if not is_instance_valid(enemy) or enemy.current_hp <= 0:
			continue
		var distance: float = from_unit.grid_pos.distance_to(enemy.grid_pos)
		if distance < min_dist:
			min_dist = distance
			nearest = enemy
	return nearest

func _expire_summon(unit: CombatUnit) -> void:
	if not is_instance_valid(unit):
		return
	var expired_name := unit.unit_name
	player_units.erase(unit)
	initiative_order.erase(unit)
	if current_unit == unit:
		current_unit = null
	unit.queue_free()
	update_initiative_display()
	update_status("%s fades from the field." % expired_name)


func _find_free_cell_near(origin: Vector2i) -> Vector2i:
	for offset in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1)]:
		var pos: Vector2i = origin + offset
		if pos.x >= 0 and pos.x < GRID_WIDTH and pos.y >= 0 and pos.y < GRID_HEIGHT and not is_position_occupied(pos):
			return pos
	return Vector2i(-1, -1)


func _revive_companion(member: Dictionary) -> CombatUnit:
	var origin := current_unit.grid_pos if is_instance_valid(current_unit) else Vector2i(3, 5)
	var pos := _find_free_cell_near(origin)
	if pos == Vector2i(-1, -1):
		return null
	var member_id := str(member.get("id", ""))
	var weapon := Party.member_weapon(member)
	var weapon_data := Global.get_item_data(weapon)
	var revived := CombatUnit.new(
		str(member.get("name", "Companion")),
		true,
		weapon,
		str(member.get("sprite_path", ""))
	)
	revived.is_hero = false
	revived.party_id = member_id
	revived.max_hp = maxi(1, int(member.get("max_hp", 20)))
	revived.current_hp = revived.max_hp
	revived.attack_power = maxi(1, int(member.get("attack", 5))
		+ int(weapon_data.get("damage", 0))
		+ Party.member_equipment_bonus(member, "attack"))
	revived.defense = maxi(0, int(member.get("defense", 2))
		+ Party.member_equipment_bonus(member, "defense"))
	revived.dex_modifier = int(member.get("dex", 0))
	revived.hit_pct = int(member.get("hit", 70))
	revived.dodge_pct = int(member.get("dodge", 5))
	revived.attack_range = Party.member_attack_range(member)
	revived.grid_pos = pos
	revived.position = Vector2(pos.x * GRID_SIZE, pos.y * GRID_SIZE)
	add_child(revived)
	player_units.append(revived)
	revived.initiative = randi_range(1, 20) + revived.dex_modifier
	initiative_order.append(revived)
	Party.set_member_hp(member_id, revived.current_hp)
	update_initiative_display()
	return revived


func _summon_ally(kind: String, turns: int = 0) -> String:
	var stats: Dictionary = {}
	var unit_name := "Summoned Beast"
	var sprite := "res://res/sprites/bestiary/wolf.png"
	var weapon := "sword"
	var caster := current_unit if is_instance_valid(current_unit) else _hero_unit()
	if kind == "clone":
		if caster == null:
			return "there is no caster to mirror."
		unit_name = "Mirror of %s" % caster.unit_name
		sprite = caster.sprite_path
		weapon = caster.weapon_type
		stats = {
			"name": unit_name, "hp": caster.max_hp, "attack": caster.attack_power,
			"defense": caster.defense, "xp": 0, "dex": caster.dex_modifier
		}
	else:
		stats = enemy_db.get(kind, {})
		unit_name = str(stats.get("name", kind.capitalize()))
		sprite = str(stats.get("image", sprite))
		weapon = str(stats.get("weapon", weapon))
	var ally := CombatUnit.new(unit_name, true, weapon, sprite)
	ally.is_hero = false
	ally.is_summon = turns > 0
	ally.summon_turns = turns
	ally.max_hp = int(stats.get("hp", int(stats.get("con", 4)) * 3))
	ally.current_hp = ally.max_hp
	ally.attack_power = int(stats.get("attack", stats.get("str", 4)))
	ally.defense = int(stats.get("defense", int(stats.get("con", 4)) / 3.0))
	ally.dex_modifier = int(stats.get("dex", 0))
	ally.xp_value = 0
	ally.attack_range = int(Global.get_item_data(weapon).get("range", 1))
	if kind == "clone" and caster != null:
		ally.current_hp = maxi(1, caster.current_hp)
		ally.hit_pct = caster.hit_pct
		ally.dodge_pct = caster.dodge_pct
		ally.attack_range = caster.attack_range
	var origin := current_unit.grid_pos if is_instance_valid(current_unit) else (caster.grid_pos if caster != null else Vector2i(3, 5))
	var placed := false
	for offset in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, -1), Vector2i(1, 1)]:
		var pos: Vector2i = origin + offset
		if pos.x >= 0 and pos.x < GRID_WIDTH and pos.y >= 0 and pos.y < GRID_HEIGHT and not is_position_occupied(pos):
			ally.grid_pos = pos
			ally.position = Vector2(pos.x * GRID_SIZE, pos.y * GRID_SIZE)
			placed = true
			break
	if not placed:
		ally.queue_free()
		return "there is no room for the summoning."
	add_child(ally)
	player_units.append(ally)
	ally.initiative = randi_range(1, 20) + ally.dex_modifier
	initiative_order.append(ally)
	update_initiative_display()
	return "%s answers the call." % unit_name

func update_cursor_position():
	cursor.position = Vector2(attack_cursor_position.x * GRID_SIZE, attack_cursor_position.y * GRID_SIZE)

# --- Attack resolution with hit/miss ---

func resolve_attack(attacker: CombatUnit, defender: CombatUnit) -> Dictionary:
	var hit_roll = randi_range(1, 100)
	var hit_chance = attacker.hit_pct - defender.dodge_pct
	if hit_roll > hit_chance:
		return {"hit": false, "damage": 0}
	var damage = maxi(1, attacker.attack_power + randi_range(-2, 2) - defender.defense - defender.status_power("protection"))
	defender.take_damage(damage)
	show_hit_flash(defender)
	return {"hit": true, "damage": damage}

func show_hit_flash(target: CombatUnit):
	var star = Label.new()
	star.text = "✦"
	star.add_theme_font_size_override("font_size", 28)
	star.add_theme_color_override("font_color", Color.YELLOW)
	star.position = target.position + Vector2(4, -8)
	star.z_index = 10
	add_child(star)

	Audio.play_sfx(hit_sfx)

	var tween = create_tween()
	tween.tween_property(star, "modulate:a", 0.0, 0.3)
	tween.tween_callback(star.queue_free)

func show_death_effect():
	Audio.play_sfx(death_sfx)

func show_miss_effect():
	Audio.play_sfx(miss_sfx)

func execute_attack():
	var target = get_unit_at_position(attack_cursor_position)
	if not target:
		update_status("No target there!")
		return
	if target.is_player:
		update_status("Can't attack allies!")
		return
	if current_unit.grid_pos.distance_to(attack_cursor_position) > current_unit.attack_range:
		update_status("Out of range!")
		return

	current_state = CombatState.ANIMATING
	cursor.visible = false
	await get_tree().create_timer(0.3).timeout

	var result = resolve_attack(current_unit, target)
	if not result.hit:
		show_miss_effect()
		update_status("%s attacks %s — Miss!" % [current_unit.unit_name, target.unit_name])
	else:
		update_status("%s hits %s for %d damage!" % [current_unit.unit_name, target.unit_name, result.damage])
		if target.current_hp <= 0:
			var target_name = target.unit_name
			var target_xp = _defeat_enemy(target)
			update_status("%s defeated! (+%d XP)" % [target_name, target_xp])
			check_victory()

	await get_tree().create_timer(0.8).timeout
	if current_state == CombatState.COMBAT_WON or current_state == CombatState.LOOTING:
		return
	end_turn()

# --- Enemy AI ---

func execute_enemy_ai():
	var nearest = find_nearest_player(current_unit)
	if not nearest:
		end_turn()
		return

	var distance = current_unit.grid_pos.distance_to(nearest.grid_pos)
	if distance <= current_unit.attack_range:
		var result = resolve_attack(current_unit, nearest)
		if not result.hit:
			show_miss_effect()
			update_status("%s attacks %s — Miss!" % [current_unit.unit_name, nearest.unit_name])
		else:
			update_status("%s hits %s for %d!" % [current_unit.unit_name, nearest.unit_name, result.damage])
			if nearest.current_hp <= 0:
				_defeat_player_unit(nearest)
	else:
		var dir = Vector2(nearest.grid_pos - current_unit.grid_pos).normalized()
		var new_pos = current_unit.grid_pos + Vector2i(round(dir.x), round(dir.y))
		if not is_position_occupied(new_pos) and new_pos.x >= 0 and new_pos.x < GRID_WIDTH and new_pos.y >= 0 and new_pos.y < GRID_HEIGHT:
			current_unit.grid_pos = new_pos
			current_unit.position = Vector2(new_pos.x * GRID_SIZE, new_pos.y * GRID_SIZE)
			update_status("%s moves closer." % current_unit.unit_name)

	await get_tree().create_timer(0.8).timeout
	next_turn()

func find_nearest_player(enemy: CombatUnit) -> CombatUnit:
	var nearest: CombatUnit = null
	var min_dist = INF
	for p in player_units:
		if not is_instance_valid(p) or p.current_hp <= 0:
			continue
		if p.has_status("invisible"):
			continue
		var d = enemy.grid_pos.distance_to(p.grid_pos)
		if d < min_dist:
			min_dist = d
			nearest = p
	return nearest

# --- Utility ---

func _sync_party_hp() -> void:
	for unit in player_units:
		if is_instance_valid(unit) and unit.party_id != "":
			Party.set_member_hp(unit.party_id, unit.current_hp)


func is_position_occupied(pos: Vector2i) -> bool:
	for unit in player_units + enemies:
		if is_instance_valid(unit) and unit.grid_pos == pos and unit.current_hp > 0:
			return true
	return false

func get_unit_at_position(pos: Vector2i) -> CombatUnit:
	for unit in player_units + enemies:
		if is_instance_valid(unit) and unit.grid_pos == pos and unit.current_hp > 0:
			return unit
	return null

func check_victory():
	if enemies.size() == 0:
		var hero := _hero_unit()
		if hero:
			Global.stats.current_hp = hero.current_hp
		_sync_party_hp()
		Party.after_combat_victory()
		# Check if there are loot chests to collect
		var has_loot = false
		for child in get_children():
			if child is LootChest:
				has_loot = true
				break
		if has_loot:
			current_state = CombatState.LOOTING
			update_status("Victory! Collect loot with arrows. Enter to leave.")
		else:
			current_state = CombatState.COMBAT_WON
			update_status("Victory! Press Enter to continue.")

func check_defeat():
	if _hero_unit() == null:
		current_state = CombatState.COMBAT_LOST
		update_status("Defeat! Press Enter to continue.")

func drop_loot_chest(pos: Vector2i):
	var chest = LootChest.new()
	chest.position = Vector2(pos.x * GRID_SIZE, pos.y * GRID_SIZE)
	chest.grid_pos = pos
	chest.gold = randi_range(1, 10)
	var roll = randi_range(1, 100)
	if roll <= 20: chest.item = "dagger"
	elif roll <= 40: chest.item = "sword"
	elif roll <= 60: chest.item = "small_shield"
	elif roll <= 80: chest.item = "bow"
	elif roll <= 90: chest.item = "ring_of_protection"
	add_child(chest)

func collect_chest_at_position(pos: Vector2i) -> bool:
	for child in get_children():
		if child is LootChest and child.grid_pos == pos:
			var loot_text = "%d gold" % child.gold
			if child.item:
				loot_text += " and a %s" % Global.get_item_name(child.item)
				Global.inventory.add_item(child.item, 1)
			Global.inventory.gold += child.gold
			update_status("Collected: %s!" % loot_text)
			child.queue_free()
			return true
	return false

func update_status(text: String):
	status_label.text = text

# --- Loot Chest ---

class LootChest extends Node2D:
	var grid_pos: Vector2i
	var gold: int = 0
	var item: String = ""

	func _ready():
		var sprite = Sprite2D.new()
		var img = Image.create(28, 28, false, Image.FORMAT_RGB8)
		for y in range(28):
			for x in range(28):
				img.set_pixel(x, y, Color(0.4, 0.25, 0.1) if y < 14 else Color(0.35, 0.2, 0.05))
		for x in range(10, 18):
			for y in range(12, 16):
				img.set_pixel(x, y, Color(0.8, 0.7, 0.2))
		sprite.texture = ImageTexture.create_from_image(img)
		sprite.position = Vector2(16, 16)
		add_child(sprite)

# --- Combat Unit ---

class CombatUnit extends Node2D:
	var unit_name: String
	var is_player: bool
	var grid_pos: Vector2i
	var max_hp: int = 20
	var current_hp: int = 20
	var attack_power: int = 5
	var defense: int = 2
	var dex_modifier: int = 0
	var hit_pct: int = 70
	var dodge_pct: int = 5
	var initiative: int = 0
	var has_acted: bool = false
	var weapon_type: String = "sword"
	var attack_range: int = 1
	var xp_value: int = 0
	var sprite_path: String = ""
	var body_sprite: AnimatedSprite2D = null
	var is_hero: bool = false
	# PartyManager member id for companions; empty for the hero and summons.
	var party_id: String = ""
	var pending_actions: int = 0
	var statuses: Dictionary = {}
	var is_summon: bool = false
	var summon_turns: int = 0

	var hp_bar: ColorRect

	func _init(p_name: String, player: bool, weapon: String = "sword", p_sprite: String = ""):
		unit_name = p_name
		is_player = player
		weapon_type = weapon
		sprite_path = p_sprite

	func _ready():
		# Party sprites are horizontal strips of square frames: two frames at
		# 64x32 and four at 128x32. Slice them so they alternate instead of
		# rendering the whole strip as one squashed image.
		var texture: Texture2D = null
		if sprite_path != "" and ResourceLoader.exists(sprite_path):
			texture = load(sprite_path)
		if texture == null:
			var img = Image.create(24, 24, false, Image.FORMAT_RGB8)
			img.fill(Color.BLUE if is_player else Color.RED)
			texture = ImageTexture.create_from_image(img)

		body_sprite = AnimatedSprite2D.new()
		body_sprite.name = "Sprite"
		body_sprite.sprite_frames = LocalAnimatedSprite.build_frames(texture)
		body_sprite.centered = true
		# Frame height is the square frame's size; grid is 32. Scale to fit nicely.
		var frame_size := int(texture.get_height())
		if frame_size > 0:
			var scale_factor = 28.0 / frame_size
			body_sprite.scale = Vector2(scale_factor, scale_factor)
		body_sprite.position = Vector2(16, 16)
		body_sprite.play()
		add_child(body_sprite)

		hp_bar = ColorRect.new()
		hp_bar.size = Vector2(28, 4)
		hp_bar.position = Vector2(2, 2)
		hp_bar.color = Color.GREEN if is_player else Color.ORANGE_RED
		add_child(hp_bar)
		update_hp_bar()

		var label = Label.new()
		label.text = unit_name
		label.position = Vector2(-10, -15)
		label.add_theme_font_size_override("font_size", 8)
		add_child(label)

	func take_damage(damage: int):
		current_hp -= damage
		update_hp_bar()

	func heal(amount: int):
		current_hp = mini(max_hp, current_hp + amount)
		update_hp_bar()

	func add_status(status_name: String, turns: int, power: int = 0):
		statuses[status_name] = {"turns": maxi(1, turns), "power": power}

	func has_status(status_name: String) -> bool:
		return statuses.has(status_name)

	func status_power(status_name: String) -> int:
		return int(statuses.get(status_name, {}).get("power", 0))

	func is_undead() -> bool:
		var lower := unit_name.to_lower()
		for word in ["skeleton", "lich", "ghost", "zombie", "mummy", "vampire", "wraith", "spectre", "undead", "corpse", "phantom"]:
			if word in lower:
				return true
		return false

	func update_hp_bar():
		var ratio = clampf(float(current_hp) / float(max_hp), 0.0, 1.0)
		hp_bar.size.x = 28 * ratio
		if ratio > 0.6: hp_bar.color = Color.GREEN
		elif ratio > 0.3: hp_bar.color = Color.YELLOW
		else: hp_bar.color = Color.RED

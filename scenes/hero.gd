extends CharacterBody2D
class_name CharacterEntity
# can be an NPC or a PC

const inputs = {
	"move_right": Vector2.RIGHT,
	"move_left": Vector2.LEFT,
	"move_down": Vector2.DOWN,
	"move_up": Vector2.UP
}

const tile_sounds_inner = {
	"fast": preload("res://res/The Essential Retro Video Game Sound Effects Collection [512 sounds] By Juhani Junkala/Movement/Footsteps/sfx_movement_footstepsloop4_fast.wav"),
	"slow": preload("res://res/The Essential Retro Video Game Sound Effects Collection [512 sounds] By Juhani Junkala/Movement/Footsteps/sfx_movement_footstepsloop4_slow.wav")
}
const tile_sounds = {
	"3": tile_sounds_inner['fast'],
	"4": tile_sounds_inner['fast'],
	"5": tile_sounds_inner['fast'],
	"6": tile_sounds_inner['slow'],
	"7": tile_sounds_inner['slow'],
}

# Grid size matches one tile; see GameConstants.
var grid_size: int = GameConstants.GRID_SIZE
var is_moving = false
var move_timer = null
var has_moved = false
signal moved

# Reference to the RayCast2D node
@onready var ray_cast_2d: RayCast2D = $RayCast2D
@onready var sound_player = get_node("SoundPlayer")
@onready var camera:FollowingCamera2D = get_parent().get_node("Camera2D")
var tilemap: TileMapLayer

func get_tilemap() -> TileMapLayer:
	if not is_instance_valid(tilemap):
		tilemap = get_parent().get_node_or_null("TileMapLayer")
	return tilemap


@onready var dialog_tree: dialog_system = dialog_system.new()
var spellbook_ui: SpellbookUI = null

# --- Party UI ---
var party_canvas: CanvasLayer = null
var party_hud: Panel = null
var party_hud_label: Label = null
var party_panel: Panel = null
var party_panel_text: RichTextLabel = null
var party_banner: Label = null
var party_banner_timer: Timer = null
var party_selected: int = 0

func _ready():
	move_timer = Timer.new()
	move_timer.wait_time = 0.25  # Time between each step
	move_timer.connect("timeout", _on_move_timer_timeout)
	add_child(move_timer)
	
	camera.target=self
	setup_dialog_system()
	spellbook_ui = SpellbookUI.new()
	spellbook_ui.closed.connect(_on_spellbook_closed)
	add_child(spellbook_ui)
	setup_party_ui()
	
	# Restore saved position if loading a save
	if Global.pending_hero_pos != Vector2.ZERO:
		global_position = Global.pending_hero_pos
		Global.pending_hero_pos = Vector2.ZERO

func setup_dialog_system():
	# Create dialog system - it manages its own state
	camera.add_child(dialog_tree)
	
	# Optional: Connect to dialog system signals for additional behavior
	dialog_tree.connect("dialog_closed", _on_dialog_closed)
	dialog_tree.connect("state_changed", _on_dialog_state_changed)


# --- Party UI -------------------------------------------------------------

func setup_party_ui():
	if party_canvas:
		return
	party_canvas = CanvasLayer.new()
	party_canvas.layer = 20
	add_child(party_canvas)

	var hud_style := StyleBoxFlat.new()
	hud_style.bg_color = Color(0.08, 0.09, 0.16, 0.9)
	hud_style.border_width_left = 2
	hud_style.border_width_right = 2
	hud_style.border_width_top = 2
	hud_style.border_width_bottom = 2
	hud_style.border_color = Color(0.6, 0.55, 0.35)

	party_hud = Panel.new()
	party_hud.position = Vector2(16, 16)
	party_hud.size = Vector2(300, 100)
	party_hud.add_theme_stylebox_override("panel", hud_style)
	party_hud.visible = false
	party_canvas.add_child(party_hud)

	party_hud_label = Label.new()
	party_hud_label.position = Vector2(10, 7)
	party_hud_label.size = Vector2(280, 86)
	party_hud_label.add_theme_font_override("font", load("res://res/blackchancery.regular.ttf"))
	party_hud_label.add_theme_font_size_override("font_size", 14)
	party_hud_label.add_theme_color_override("font_color", Color.WHITE)
	party_hud.add_child(party_hud_label)

	party_panel = Panel.new()
	party_panel.size = Vector2(560, 380)
	party_panel.position = Vector2((1280 - party_panel.size.x) / 2.0, (720 - party_panel.size.y) / 2.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.07, 0.08, 0.15, 0.97)
	panel_style.border_width_left = 2
	panel_style.border_width_right = 2
	panel_style.border_width_top = 2
	panel_style.border_width_bottom = 2
	panel_style.border_color = Color(0.7, 0.6, 0.3)
	party_panel.add_theme_stylebox_override("panel", panel_style)
	party_panel.visible = false
	party_canvas.add_child(party_panel)

	var vbox := VBoxContainer.new()
	vbox.position = Vector2(18, 12)
	vbox.size = party_panel.size - Vector2(36, 24)
	vbox.add_theme_constant_override("separation", 6)
	party_panel.add_child(vbox)

	var title := Label.new()
	title.text = "The Company"
	title.add_theme_font_override("font", load("res://res/blackchancery.regular.ttf"))
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
	vbox.add_child(title)
	vbox.add_child(HSeparator.new())

	party_panel_text = RichTextLabel.new()
	party_panel_text.bbcode_enabled = true
	party_panel_text.custom_minimum_size = Vector2(520, 270)
	party_panel_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	party_panel_text.add_theme_font_override("normal_font", load("res://res/blackchancery.regular.ttf"))
	party_panel_text.add_theme_font_size_override("normal_font_size", 15)
	party_panel_text.add_theme_color_override("default_color", Color.WHITE)
	vbox.add_child(party_panel_text)

	var footer := Label.new()
	footer.text = "Up/Down select    D dismiss    P/Esc close    R remind"
	footer.add_theme_font_override("font", load("res://res/blackchancery.regular.ttf"))
	footer.add_theme_font_size_override("font_size", 13)
	footer.add_theme_color_override("font_color", Color(0.75, 0.75, 0.8))
	vbox.add_child(footer)

	party_banner = Label.new()
	party_banner.position = Vector2(240, 640)
	party_banner.size = Vector2(800, 50)
	party_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	party_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	party_banner.add_theme_font_override("font", load("res://res/blackchancery.regular.ttf"))
	party_banner.add_theme_font_size_override("font_size", 18)
	party_banner.add_theme_color_override("font_color", Color(1.0, 0.88, 0.45))
	party_banner.add_theme_color_override("font_shadow_color", Color.BLACK)
	party_banner.add_theme_constant_override("shadow_offset_x", 2)
	party_banner.add_theme_constant_override("shadow_offset_y", 2)
	party_banner.visible = false
	party_canvas.add_child(party_banner)

	party_banner_timer = Timer.new()
	party_banner_timer.wait_time = 6.0
	party_banner_timer.one_shot = true
	party_banner_timer.timeout.connect(_on_party_banner_timeout)
	add_child(party_banner_timer)

	Party.party_changed.connect(_on_party_changed)
	Party.member_hp_changed.connect(_on_member_hp_changed)
	Party.message_emitted.connect(_on_party_message)
	_refresh_party_ui()


func _on_party_changed():
	_refresh_party_ui()


func _on_member_hp_changed(_member: Dictionary):
	_refresh_party_ui()


func _refresh_party_ui():
	if not party_hud:
		return
	if in_combat:
		party_hud.visible = false
		if party_panel:
			party_panel.visible = false
		return
	var has_members: bool = not Party.members.is_empty()
	party_hud.visible = has_members
	if not has_members:
		if party_panel:
			party_panel.visible = false
		return
	var lines: Array[String] = [
		"Party %d/%d" % [Party.members.size() + 1, Party.MAX_PARTY_SIZE],
		"%s  HP %d/%d" % [Global.stats.player_name, Global.stats.current_hp, Global.stats.max_hp],
	]
	for member in Party.members:
		lines.append("%s  HP %d/%d" % [
			str(member.get("name", "Companion")),
			int(member.get("hp", 0)),
			int(member.get("max_hp", 1)),
		])
	party_hud_label.text = "\n".join(lines)
	party_hud.size.y = 18 + lines.size() * 18
	party_hud_label.size = party_hud.size - Vector2(20, 12)
	if party_panel and party_panel.visible:
		_refresh_party_panel()


func open_party_panel():
	if not party_panel:
		return
	if party_panel.visible:
		close_party_panel()
		return
	if dialog_tree and dialog_tree.is_busy():
		return
	if spellbook_ui and spellbook_ui.is_open():
		return
	if inventory_panel:
		close_inventory()
	party_selected = 0
	party_panel.visible = true
	_refresh_party_panel()


func close_party_panel():
	if party_panel:
		party_panel.visible = false


func toggle_party_panel():
	open_party_panel()


func _refresh_party_panel():
	if not party_panel_text:
		return
	party_selected = clampi(party_selected, 0, maxi(0, Party.members.size() - 1))
	var lines: Array[String] = []
	lines.append("[color=yellow]%s[/color]  HP %d/%d  Lv %d  (%s)" % [
		Global.stats.player_name, Global.stats.current_hp, Global.stats.max_hp,
		Global.stats.level, Global.stats.virtue if Global.stats.virtue else "—",
	])
	lines.append("")
	if Party.members.is_empty():
		lines.append("[color=gray]You travel alone. Some NPCs will join if they have the JOINABLE flag set — ask them about JOINING.[/color]")
	else:
		for i in range(Party.members.size()):
			var member = Party.members[i]
			var traits: String = Party.describe_traits(member)
			var selected := i == party_selected
			var color := "yellow" if selected else "white"
			var prefix := "► " if selected else "   "
			lines.append("[color=%s]%s%s[/color]  HP %d/%d  ATK %d  DEF %d" % [
				color, prefix, str(member.get("name", "Companion")),
				int(member.get("hp", 0)), int(member.get("max_hp", 1)),
				int(member.get("attack", 0)), int(member.get("defense", 0)),
			])
			if traits != "":
				lines.append("      [color=cyan]%s[/color]" % traits)
	party_panel_text.text = "\n".join(lines)
	party_panel_text.scroll_to_line(0)


func handle_party_input(event: InputEvent):
	if event.is_action_pressed("ui_party") or event.is_action_pressed("ui_cancel"):
		close_party_panel()
		return
	if Party.members.is_empty():
		return
	if event.is_action_pressed("ui_up") or event.is_action_pressed("move_up"):
		party_selected = (party_selected - 1 + Party.members.size()) % Party.members.size()
		_refresh_party_panel()
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("move_down"):
		party_selected = (party_selected + 1) % Party.members.size()
		_refresh_party_panel()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_D:
		_dismiss_selected_party_member()


func _dismiss_selected_party_member():
	if Party.members.is_empty():
		return
	var member = Party.members[clampi(party_selected, 0, Party.members.size() - 1)]
	Party.dismiss(str(member.get("id", "")))
	_refresh_party_ui()
	_refresh_party_panel()


func _request_party_reminder():
	if Party.members.is_empty():
		_show_party_banner("You have no companions to counsel you yet.")
		return
	var scene_path := ""
	if get_tree() and get_tree().current_scene:
		scene_path = get_tree().current_scene.scene_file_path
	var text: String = Party.remind(scene_path, get_current_tile_type())
	if text == "":
		_show_party_banner("No one in the party can recall the next step.")


func _on_party_message(speaker: String, text: String):
	if in_combat:
		return
	if speaker == "":
		_show_party_banner(text)
	else:
		_show_party_banner("%s: %s" % [speaker, text])


func _show_party_banner(text: String):
	if not party_banner:
		return
	party_banner.text = text
	party_banner.visible = true
	if party_banner_timer:
		party_banner_timer.start()


func _on_party_banner_timeout():
	if party_banner:
		party_banner.visible = false


# Calls the move function with the appropriate input key
# if any input map action is triggered
func _unhandled_input(event):
	if dialog_tree and dialog_tree.is_busy():
		return
	if spellbook_ui and spellbook_ui.is_open():
		return
	if inventory_panel:
		return
	if party_panel and party_panel.visible:
		return
	for action in inputs.keys():
		if event.is_action_pressed(action) and not is_moving:
			is_moving = true
			move(action)
			move_timer.start()  # Start the timer after the first press

# Called when the move timer times out
func _on_move_timer_timeout():
	for action in inputs.keys():
		if Input.is_action_pressed(action):
			move(action)
			
# Optional callback handlers
func _on_dialog_closed(_arg = null):
	pass

func _on_dialog_state_changed(new_state):
	match new_state:
		dialog_system.DialogState.READY:
			print("Hero: Ready for normal movement")
		dialog_system.DialogState.DIRECTION:
			print("Hero: Waiting for direction input")
		dialog_system.DialogState.DIALOG:
			print("Hero: In dialog mode")

# --- Inventory/Stats Panel ---
var inventory_panel: Panel = null
var inv_selected: int = 0
var inv_item_keys: Array = []

func open_inventory():
	if inventory_panel and inventory_panel.visible:
		close_inventory()
		return
	if inventory_panel:
		inventory_panel.queue_free()

	inv_item_keys = Global.inventory.list_items().keys()
	inv_selected = 0
	build_inventory_panel()

func build_inventory_panel():
	if inventory_panel:
		inventory_panel.queue_free()

	var s = Global.stats
	var inv = Global.inventory

	inventory_panel = Panel.new()
	inventory_panel.z_index = 100
	inventory_panel.size = Vector2(420, 400)
	inventory_panel.position = camera.position - inventory_panel.size / 2

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.2, 0.95)
	style.border_width_left = 2; style.border_width_right = 2
	style.border_width_top = 2; style.border_width_bottom = 2
	style.border_color = Color(0.6, 0.6, 0.8)
	inventory_panel.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.position = Vector2(12, 8)
	vbox.custom_minimum_size = Vector2(396, 380)
	inventory_panel.add_child(vbox)

	# Name + stats header
	var header = Label.new()
	header.text = "%s  Lv %d  XP %d  (%s)" % [s.player_name, s.level, s.xp, s.virtue if s.virtue else "—"]
	header.add_theme_color_override("font_color", Color.YELLOW)
	header.add_theme_font_size_override("font_size", 16)
	vbox.add_child(header)
	vbox.add_child(HSeparator.new())

	# Base stats
	_add_label(vbox, "STR %d  DEX %d  INT %d  END %d  WIS %d  CHA %d" % [
		s.str_base, s.dex_base, s.int_base, s.end_base, s.wis_base, s.cha_base], 12, Color.WHITE)

	# Derived stats
	_add_label(vbox, "HP %d/%d  MP %d/%d  ATK %d  DEF %d  HIT %d%%  DODGE %d%%" % [
		s.current_hp, s.max_hp, s.current_mp, s.max_mp,
		s.attack_power, s.defense, s.hit_pct, s.dodge_pct], 12, Color.LIGHT_BLUE)

	vbox.add_child(HSeparator.new())

	# Equipment
	_add_label(vbox, "Equipment", 14, Color.YELLOW)
	for slot in inv.equipped:
		var item = inv.equipped[slot]
		var display = Global.get_item_name(item) if item else "—"
		_add_label(vbox, "  %s: %s" % [slot.capitalize(), display], 12, Color.WHITE)

	vbox.add_child(HSeparator.new())

	# Inventory with selection
	_add_label(vbox, "Inventory  (Gold: %d)" % inv.gold, 14, Color.YELLOW)
	inv_item_keys = inv.list_items().keys()
	if inv_item_keys.is_empty():
		_add_label(vbox, "  (empty)", 12, Color.GRAY)
	else:
		for i in range(inv_item_keys.size()):
			var item_id = inv_item_keys[i]
			var count = inv.items[item_id]
			var display = Global.get_item_name(item_id)
			var prefix = "► " if i == inv_selected else "  "
			var color = Color.YELLOW if i == inv_selected else Color.WHITE
			_add_label(vbox, "%s%s x%d" % [prefix, display, count], 12, color)

	# Footer
	_add_label(vbox, "↑↓ select  Enter=equip  I/ESC=close  M=spellbook", 10, Color.GRAY)

	get_parent().add_child(inventory_panel)

func _add_label(parent: Node, text: String, size: int, color: Color):
	var l = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)

func handle_inventory_input(event: InputEvent):
	if event.is_action_pressed("ui_inventory") or event.is_action_pressed("ui_cancel"):
		close_inventory()
		return
	if inv_item_keys.is_empty():
		return
	if event.is_action_pressed("ui_up") or event.is_action_pressed("move_up"):
		inv_selected = (inv_selected - 1) % inv_item_keys.size()
		build_inventory_panel()
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("move_down"):
		inv_selected = (inv_selected + 1) % inv_item_keys.size()
		build_inventory_panel()
	elif event.is_action_pressed("ui_accept"):
		equip_selected_item()

func equip_selected_item():
	if inv_selected >= inv_item_keys.size():
		return
	var item_id = inv_item_keys[inv_selected]
	# Determine slot based on item type
	var slot = guess_equip_slot(item_id)
	if slot != "":
		Global.inventory.equip(slot, item_id)
		inv_item_keys = Global.inventory.list_items().keys()
		inv_selected = mini(inv_selected, inv_item_keys.size() - 1)
		build_inventory_panel()

func guess_equip_slot(item_id: String) -> String:
	# Look up item in items.json categories
	if not Global.item_db.is_empty():
		for category in Global.item_db:
			if Global.item_db[category].has(item_id):
				return Global.item_db[category][item_id].get("slot", "")
	# Fallback
	if item_id in ["sword", "dagger", "bow", "spear", "staff", "short_sword", "long_sword", "mace", "crossbow", "halberd", "sling", "club"]:
		return "weapon"
	if item_id in ["small_shield", "large_shield", "magic_shield", "spiked_shield", "shield"]:
		return "shield"
	if item_id in ["cloth_armour", "leather_armour", "chain_mail", "plate_mail", "ring_mail", "scale_mail", "armor"]:
		return "armor"
	if item_id in ["ring_of_protection", "amulet_of_turning", "ring", "amulet"]:
		return "accessory"
	return ""

func close_inventory():
	if inventory_panel:
		inventory_panel.queue_free()
		inventory_panel = null

# Save hotkey, panel/combat triggers, and held-movement cleanup.
func _input(event):
	if in_combat:
		return

	# Ctrl+S to save anywhere outside combat
	if event is InputEventKey and event.pressed and event.keycode == KEY_S and event.ctrl_pressed:
		var scene_path = get_tree().current_scene.scene_file_path
		Global.save_game(scene_path, global_position)
		get_viewport().set_input_as_handled()
		return

	# Clear held movement even when a dialog or panel is taking input,
	# otherwise is_moving can stay stuck after the panel closes.
	if event.is_action_released("move_right") or event.is_action_released("move_left") or event.is_action_released("move_up") or event.is_action_released("move_down"):
		is_moving = false
		move_timer.stop()

	if spellbook_ui and spellbook_ui.is_open():
		return
	if party_panel and party_panel.visible:
		handle_party_input(event)
		get_viewport().set_input_as_handled()
		return
	if inventory_panel and inventory_panel.visible:
		handle_inventory_input(event)
		return
	if dialog_tree and dialog_tree.is_busy():
		return
	if event.is_action_pressed("ui_party"):
		open_party_panel()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_remind"):
		_request_party_reminder()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_spellbook"):
		open_spellbook()
		return
	
	# Test combat trigger - press 'C' key
	if event.is_action_pressed("ui_combat"):
		trigger_combat()
		return
	if event.is_action_pressed("ui_inventory"):
		open_inventory()
		return

func open_spellbook():
	if inventory_panel:
		close_inventory()
	if dialog_tree:
		dialog_tree.set_process_unhandled_input(false)
	if spellbook_ui:
		spellbook_ui.open("field")

func _on_spellbook_closed():
	if dialog_tree:
		dialog_tree.set_process_unhandled_input(true)

# Updates the direction of the RayCast2D according to the input key
# and moves one grid if no collision is detected
func move(action):
	var destination = inputs[action] * grid_size
	ray_cast_2d.target_position = destination
	ray_cast_2d.force_raycast_update()
	
	var new_pos = global_position + destination
	var moved_now := false
	if not ray_cast_2d.is_colliding():
		if can_move_to(new_pos):
			has_moved = true
			moved_now = true
			global_position = new_pos
	play_step_sound()
	moved.emit()

	# Companions with appropriate traits can call out danger as the party
	# travels. This is rate-limited inside PartyManager.
	if moved_now and not in_combat:
		Party.check_field_warnings(get_current_tile_type(), get_tree().current_scene.scene_file_path)

	# Check for random encounters on overworld only
	if not in_combat and "overworld" in get_tree().current_scene.scene_file_path:
		var tile_type = get_current_tile_type()
		var zone_id = "plains" if tile_type in ["4", "5", "3"] else "mountains" if tile_type in ["7", "8"] else ""
		if zone_id != "":
			var em = get_node_or_null("/root/EncounterManager")
			if em:
				em.on_hero_moved(zone_id)

func get_current_tile_type() -> String:
	var tm = get_tilemap()
	if not tm:
		return ""
	var target_cell = tm.local_to_map(tm.to_local(global_position))
	return str(tm.get_cell_source_id(target_cell))

# Function to play the step sound based on the current tile type
func play_step_sound():
	var tile_type = get_current_tile_type()

	if tile_sounds.has(tile_type):
		sound_player.stream = tile_sounds[tile_type]  # Set the sound stream
		sound_player.play()  # Play the sound

func can_move_to(world_pos: Vector2) -> bool:
	var tm = get_tilemap()
	if not tm:
		return false
	var target_cell = tm.local_to_map(tm.to_local(world_pos))
	if is_npc_at_position(world_pos):
		return false
	var tile_id = tm.get_cell_source_id(target_cell)
	return not GameConstants.is_blocked(tile_id)

# Check if there's an NPC at the given world position
func is_npc_at_position(world_pos: Vector2) -> bool:
	# Get the village node (assuming it's a sibling of the hero's parent)
	var village_node = get_parent().get_node_or_null("villagers")
	if not village_node:
		return false
	
	# Check all children of village for NPCs
	for child in village_node.get_children():
		# Check if this child has NPC data (created by dialog_manager)
		if child.has_meta("collide"):
			# Calculate distance between target position and NPC position
			var distance = world_pos.distance_to(child.global_position)
			# If they're close enough (within one grid cell), consider it blocked
			if distance < grid_size * 0.7:  # 0.7 gives some tolerance
				return true
	
	return false

var in_combat: bool = false
var stored_overworld_scene: Node = null

func start_combat_encounter(enemy_list: Array[String]):
	if in_combat:
		return
	in_combat = true
	is_moving = false
	move_timer.stop()

	stored_overworld_scene = get_tree().current_scene
	if spellbook_ui and spellbook_ui.is_open():
		spellbook_ui.close()
	if party_panel:
		party_panel.visible = false
	if party_hud:
		party_hud.visible = false
	if party_banner:
		party_banner.visible = false
	Party.check_combat_warnings(enemy_list)
	Audio.stop_music()
	dialog_tree.set_process_unhandled_input(false)

	var combat_scene = load("res://scenes/combat.tscn")
	if not combat_scene:
		in_combat = false
		dialog_tree.set_process_unhandled_input(true)
		return
	var combat_instance = combat_scene.instantiate()

	var combat_system = combat_instance.get_node_or_null("CombatSystem")
	if combat_system:
		combat_system.encounter_enemies.assign(enemy_list)
		combat_system.overworld_tile = get_current_tile_type()
		combat_system.combat_ended.connect(_on_combat_ended)

	get_tree().root.add_child(combat_instance)
	get_tree().current_scene = combat_instance
	stored_overworld_scene.visible = false

func trigger_combat():
	# Manual combat trigger (A key) — default encounter
	start_combat_encounter(["goblin", "goblin"])

func _on_combat_ended(victory: bool):
	in_combat = false
	var combat_scene = get_tree().current_scene

	if victory and stored_overworld_scene:
		stored_overworld_scene.visible = true
		get_tree().current_scene = stored_overworld_scene
		dialog_tree.set_process_unhandled_input(true)
		Audio.resume_music()
		camera.make_current()
		_refresh_party_ui()
	elif not victory:
		# Defeat: return to menu
		Audio.stop_music()
		Global.reset_session()
		if stored_overworld_scene:
			stored_overworld_scene.queue_free()
		stored_overworld_scene = null
		if combat_scene:
			combat_scene.queue_free()
		get_tree().change_scene_to_file("res://scenes/menu/menu.tscn")
		return

	if combat_scene:
		combat_scene.queue_free()

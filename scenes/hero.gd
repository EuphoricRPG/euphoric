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
const SHOP_UI_SCRIPT = preload("res://scripts/shop_ui.gd")
var spellbook_ui: SpellbookUI = null
var shop_ui = null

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
	shop_ui = SHOP_UI_SCRIPT.new()
	shop_ui.closed.connect(_on_shop_closed)
	add_child(shop_ui)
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
	# Field magic (healing, resurrection, MP regeneration) can change the hero
	# outside the party signals, so keep the HUD in sync with it too.
	Magic.magic_changed.connect(_refresh_party_ui)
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
	_stop_held_movement()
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
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_D:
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
	if Party.is_reminder_on_cooldown():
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


## Modals and combat must gate both the initial key press and the held-key
## timer, otherwise a timer started before opening a panel keeps walking.
func _movement_blocked() -> bool:
	if in_combat:
		return true
	if dialog_tree and dialog_tree.is_busy():
		return true
	if spellbook_ui and spellbook_ui.is_open():
		return true
	if shop_ui and shop_ui.is_open():
		return true
	if inventory_panel:
		return true
	if party_panel and party_panel.visible:
		return true
	return false


func _stop_held_movement() -> void:
	is_moving = false
	if move_timer:
		move_timer.stop()


# Calls the move function with the appropriate input key
# if any input map action is triggered
func _unhandled_input(event):
	if _movement_blocked():
		_stop_held_movement()
		return
	for action in inputs.keys():
		if event.is_action_pressed(action) and not is_moving:
			is_moving = true
			move(action)
			move_timer.start()  # Start the timer after the first press

# Called when the move timer times out
func _on_move_timer_timeout():
	if _movement_blocked():
		_stop_held_movement()
		return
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

# --- Inventory/Equipment Panel ---
# Screen-space, tabbed panel: one page per party character (hero first), then
# the shared party bag. It is built inside a CanvasLayer so it always fits the
# viewport instead of being positioned in world space.
var inventory_canvas: CanvasLayer = null
var inventory_panel: Panel = null
var inventory_tabs: TabContainer = null
var inv_footer_label: Label = null
var inv_target_label: Label = null
var inv_message: String = ""
var inv_message_color: Color = Color(0.85, 0.85, 0.95)
var inv_tab_index: int = 0
var inv_selected: int = 0
var inv_item_keys: Array = []
var inv_equip_slot_index: int = 0
var inv_target_character: int = 0
var inv_inventory_scroll: ScrollContainer = null
var inv_inventory_selected_row: Control = null

func open_inventory():
	if inventory_canvas and is_instance_valid(inventory_canvas):
		close_inventory()
		return
	if dialog_tree and dialog_tree.is_busy():
		return
	if spellbook_ui and spellbook_ui.is_open():
		return
	if shop_ui and shop_ui.is_open():
		return
	if party_panel and party_panel.visible:
		close_party_panel()

	_stop_held_movement()
	inv_tab_index = 0
	inv_selected = 0
	inv_equip_slot_index = 0
	inv_target_character = 0
	inv_message = ""
	_refresh_inventory_items()
	build_inventory_panel()

func _refresh_inventory_items():
	inv_item_keys = Global.inventory.list_items().keys()
	inv_item_keys.sort_custom(_sort_inventory_items)

func _sort_inventory_items(a, b) -> bool:
	return Global.get_item_name(a).nocasecmp_to(Global.get_item_name(b)) < 0

func _character_count() -> int:
	return 1 + Party.members.size()

func _character_name(index: int) -> String:
	if index <= 0:
		return Global.stats.player_name
	if index - 1 < Party.members.size():
		return str(Party.members[index - 1].get("name", "Companion"))
	return "Companion"

func _equipped_for(index: int) -> Dictionary:
	if index <= 0:
		return Global.inventory.equipped
	return Party.member_equipped(Party.members[index - 1])

func build_inventory_panel():
	# Free the previous build immediately (hidden first) so keyboard actions
	# never leave two panels stacked on screen.
	if inventory_canvas and is_instance_valid(inventory_canvas):
		inventory_canvas.visible = false
		inventory_canvas.queue_free()
	inventory_canvas = null
	inventory_panel = null
	inventory_tabs = null
	inv_footer_label = null
	inv_target_label = null
	inv_inventory_scroll = null
	inv_inventory_selected_row = null

	inv_tab_index = clampi(inv_tab_index, 0, _character_count())
	inv_equip_slot_index = clampi(inv_equip_slot_index, 0, GameConstants.EQUIPMENT_SLOTS.size() - 1)
	inv_target_character = clampi(inv_target_character, 0, _character_count() - 1)
	_refresh_inventory_items()
	inv_selected = clampi(inv_selected, 0, maxi(0, inv_item_keys.size() - 1))

	var viewport_size := get_viewport().get_visible_rect().size
	var panel_size := Vector2(
		minf(1100.0, maxf(360.0, viewport_size.x - 48.0)),
		minf(640.0, maxf(280.0, viewport_size.y - 48.0))
	)

	inventory_canvas = CanvasLayer.new()
	inventory_canvas.layer = 30
	add_child(inventory_canvas)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	inventory_canvas.add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	inventory_panel = Panel.new()
	inventory_panel.custom_minimum_size = panel_size
	inventory_panel.size = panel_size
	inventory_panel.clip_contents = true
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.08, 0.15, 0.98)
	style.border_width_left = 2; style.border_width_right = 2
	style.border_width_top = 2; style.border_width_bottom = 2
	style.border_color = Color(0.7, 0.6, 0.3)
	style.corner_radius_top_left = 4; style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4; style.corner_radius_bottom_right = 4
	inventory_panel.add_theme_stylebox_override("panel", style)
	center.add_child(inventory_panel)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	inventory_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	var header := HBoxContainer.new()
	var title := Label.new()
	title.text = "Inventory & Equipment"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_override("font", load("res://res/blackchancery.regular.ttf"))
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.35))
	header.add_child(title)

	var gold := Label.new()
	gold.text = "Gold: %d" % Global.inventory.gold
	gold.add_theme_font_override("font", load("res://res/blackchancery.regular.ttf"))
	gold.add_theme_font_size_override("font_size", 18)
	gold.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	header.add_child(gold)
	vbox.add_child(header)
	vbox.add_child(HSeparator.new())

	inventory_tabs = TabContainer.new()
	inventory_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inventory_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inventory_tabs.custom_minimum_size = Vector2(0, maxf(120.0, panel_size.y - 150.0))
	vbox.add_child(inventory_tabs)

	var character_count := _character_count()
	for i in range(character_count):
		inventory_tabs.add_child(_build_character_tab(i))
		inventory_tabs.set_tab_title(i, "%d. %s" % [i + 1, _character_name(i)])
	inventory_tabs.add_child(_build_inventory_tab())
	inventory_tabs.set_tab_title(character_count, "Inventory")
	inventory_tabs.current_tab = inv_tab_index
	inventory_tabs.tab_changed.connect(_on_inventory_tab_changed)
	_scroll_inventory_selection()

	var status := Label.new()
	status.text = inv_message
	status.add_theme_font_size_override("font_size", 13)
	status.add_theme_color_override("font_color", inv_message_color)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(status)

	inv_footer_label = Label.new()
	inv_footer_label.add_theme_font_size_override("font_size", 12)
	inv_footer_label.add_theme_color_override("font_color", Color(0.7, 0.72, 0.8))
	inv_footer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(inv_footer_label)
	_update_inventory_chrome()

func _build_character_tab(index: int) -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Character%d" % index
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 4)
	scroll.add_child(page)

	var equipped := _equipped_for(index)
	if index <= 0:
		var s = Global.stats
		_add_label(page, "%s  Level %d  XP %d  (%s)" % [
			s.player_name, s.level, s.xp, s.virtue if s.virtue else "—"
		], 18, Color.YELLOW)
		_add_label(page, "HP %d/%d    MP %d/%d" % [
			s.current_hp, s.max_hp, s.current_mp, s.max_mp
		], 14, Color.LIGHT_BLUE)
		_add_label(page, "STR %d   DEX %d   INT %d   END %d   WIS %d   CHA %d" % [
			s.str_base, s.dex_base, s.int_base, s.end_base, s.wis_base, s.cha_base
		], 13, Color.WHITE)
		_add_label(page, "ATK %d    DEF %d    HIT %d%%    DODGE %d%%" % [
			s.attack_power, s.defense, s.hit_pct, s.dodge_pct
		], 13, Color.WHITE)
	else:
		var member: Dictionary = Party.members[index - 1]
		var traits: String = Party.describe_traits(member)
		_add_label(page, "%s  Level %d" % [str(member.get("name", "Companion")), int(member.get("level", 1))], 18, Color.YELLOW)
		_add_label(page, "HP %d/%d    ATK %d    DEF %d" % [
			int(member.get("hp", 0)), int(member.get("max_hp", 1)),
			int(member.get("attack", 0)), int(member.get("defense", 0))
		], 14, Color.LIGHT_BLUE)
		_add_label(page, "DEX %d    HIT %d%%    DODGE %d%%" % [
			int(member.get("dex", 0)), int(member.get("hit", 70)), int(member.get("dodge", 5))
		], 13, Color.WHITE)
		if traits != "":
			_add_label(page, traits, 12, Color.CYAN)

	page.add_child(HSeparator.new())
	_add_label(page, "Equipment", 16, Color.YELLOW)

	for slot_index in range(GameConstants.EQUIPMENT_SLOTS.size()):
		var slot: String = GameConstants.EQUIPMENT_SLOTS[slot_index]
		var item_id := str(equipped.get(slot, ""))
		var display := Global.get_item_name(item_id) if item_id != "" else "—"
		var selected := index == inv_tab_index and slot_index == inv_equip_slot_index
		var prefix := "► " if selected else "   "
		var color := Color.YELLOW if selected else Color.WHITE
		_add_label(page, "%s%s: %s" % [prefix, slot.capitalize(), display], 15, color)

	page.add_child(HSeparator.new())
	var bonus := 0
	if index <= 0:
		bonus = Global.get_equip_bonus("defense")
	else:
		bonus = Party.member_equipment_bonus(Party.members[index - 1], "defense")
	_add_label(page, "Equipment defense bonus: +%d" % bonus, 13, Color.LIGHT_BLUE)
	_add_label(page, "Select a slot and press Enter to unequip it to the shared bag.", 12, Color(0.7, 0.72, 0.8))
	_add_label(page, "To equip, open the Inventory tab, choose this character, then pick an item.", 12, Color(0.7, 0.72, 0.8))
	return scroll

func _build_inventory_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Inventory"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inv_inventory_scroll = scroll
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 4)
	scroll.add_child(page)

	inv_target_label = Label.new()
	inv_target_label.add_theme_font_size_override("font_size", 16)
	inv_target_label.add_theme_color_override("font_color", Color(0.75, 0.9, 1.0))
	page.add_child(inv_target_label)

	_add_label(page, "Gold: %d" % Global.inventory.gold, 15, Color.YELLOW)
	_add_label(page, "Shared party bag. Equipped items are carried by their owner.", 12, Color(0.7, 0.72, 0.8))
	page.add_child(HSeparator.new())

	if inv_item_keys.is_empty():
		_add_label(page, "(empty)", 15, Color.GRAY)
	else:
		for i in range(inv_item_keys.size()):
			var item_id = inv_item_keys[i]
			var count := int(Global.inventory.items.get(item_id, 0))
			var display := Global.get_item_name(item_id)
			var slot := _item_slot(item_id)
			var slot_tag := "  [%s]" % slot if slot != "" else ""
			var prefix := "► " if i == inv_selected else "   "
			var color := Color.YELLOW if i == inv_selected else Color.WHITE
			var row := _add_label(page, "%s%s x%d%s" % [prefix, display, count, slot_tag], 15, color)
			if i == inv_selected:
				inv_inventory_selected_row = row

	if not inv_item_keys.is_empty() and inv_selected < inv_item_keys.size():
		var selected_id: String = inv_item_keys[inv_selected]
		var data := Global.get_item_data(selected_id)
		var description := str(data.get("description", ""))
		page.add_child(HSeparator.new())
		if description != "":
			var detail := Label.new()
			detail.text = description
			detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			detail.add_theme_font_size_override("font_size", 13)
			detail.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
			page.add_child(detail)
		var slot = _item_slot(selected_id)
		if slot == "":
			_add_label(page, "This item is not equipment and cannot be assigned.", 12, Color(0.9, 0.6, 0.5))

	return scroll

func _item_slot(item_id: String) -> String:
	var slot := str(Global.get_item_data(item_id).get("slot", ""))
	if slot == "":
		slot = guess_equip_slot(item_id)
	return slot

func _update_inventory_chrome():
	if inv_footer_label:
		if inv_tab_index >= _character_count():
			inv_footer_label.text = "↑↓ item    ←→ equip to    Enter equip    Tab switch tab    I/ESC close"
		else:
			inv_footer_label.text = "↑↓ slot    Enter unequip    Tab switch tab    I/ESC close"
	if inv_target_label:
		inv_target_label.text = "Equip to: %s    (← → to change)" % _character_name(inv_target_character)

func _on_inventory_tab_changed(tab: int):
	if inventory_tabs == null:
		return
	inv_tab_index = clampi(tab, 0, _character_count())
	if inv_tab_index < _character_count():
		inv_target_character = inv_tab_index
	else:
		inv_target_character = clampi(inv_target_character, 0, _character_count() - 1)
		inv_selected = clampi(inv_selected, 0, maxi(0, inv_item_keys.size() - 1))
	_update_inventory_chrome()
	# Rebuild after the click so the selected equipment row and the equipment
	# target reflect the tab the player just chose. The panel is rebuilt rather
	# than mutated to keep this UI's state handling in one place.
	call_deferred("_rebuild_inventory_after_tab_change")
func _rebuild_inventory_after_tab_change():
	if inventory_canvas == null:
		return
	build_inventory_panel()

func _add_label(parent: Node, text: String, size: int, color: Color) -> Label:
	var l = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l

func _scroll_inventory_selection() -> void:
	await get_tree().process_frame
	if inv_tab_index < _character_count():
		return
	if is_instance_valid(inv_inventory_scroll) and is_instance_valid(inv_inventory_selected_row):
		inv_inventory_scroll.ensure_control_visible(inv_inventory_selected_row)


func handle_inventory_input(event: InputEvent):
	if event.is_action_pressed("ui_inventory") or event.is_action_pressed("ui_cancel"):
		close_inventory()
		get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_focus_next"):
		_switch_inventory_tab(1)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_focus_prev"):
		_switch_inventory_tab(-1)
		get_viewport().set_input_as_handled()
		return

	if inv_tab_index >= _character_count():
		_handle_inventory_tab_input(event)
	else:
		_handle_character_tab_input(event)

func _switch_inventory_tab(delta: int):
	var tab_count := _character_count() + 1
	inv_tab_index = (inv_tab_index + delta + tab_count) % tab_count
	if inv_tab_index < _character_count():
		inv_target_character = inv_tab_index
	inv_message = ""
	build_inventory_panel()

func _handle_character_tab_input(event: InputEvent):
	var slot_count: int = GameConstants.EQUIPMENT_SLOTS.size()
	if event.is_action_pressed("ui_up") or event.is_action_pressed("move_up"):
		inv_equip_slot_index = (inv_equip_slot_index - 1 + slot_count) % slot_count
		inv_message = ""
		build_inventory_panel()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("move_down"):
		inv_equip_slot_index = (inv_equip_slot_index + 1) % slot_count
		inv_message = ""
		build_inventory_panel()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept"):
		_unequip_character_slot(inv_tab_index, GameConstants.EQUIPMENT_SLOTS[inv_equip_slot_index])
		get_viewport().set_input_as_handled()

func _handle_inventory_tab_input(event: InputEvent):
	var item_count := inv_item_keys.size()
	if event.is_action_pressed("ui_up") or event.is_action_pressed("move_up"):
		if item_count > 0:
			inv_selected = (inv_selected - 1 + item_count) % item_count
		build_inventory_panel()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("move_down"):
		if item_count > 0:
			inv_selected = (inv_selected + 1) % item_count
		build_inventory_panel()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_left") or event.is_action_pressed("move_left"):
		_cycle_equip_target(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right") or event.is_action_pressed("move_right"):
		_cycle_equip_target(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept"):
		equip_selected_item()
		get_viewport().set_input_as_handled()

func _cycle_equip_target(delta: int):
	var character_count := _character_count()
	if character_count <= 1:
		return
	inv_target_character = (inv_target_character + delta + character_count) % character_count
	inv_message = ""
	build_inventory_panel()

func _unequip_character_slot(character_index: int, slot: String):
	var item_id := ""
	if character_index <= 0:
		item_id = str(Global.inventory.equipped.get(slot, ""))
		if item_id == "":
			inv_message = "Nothing is equipped in that slot."
			inv_message_color = Color(0.9, 0.7, 0.5)
		else:
			Global.inventory.unequip(slot)
			inv_message = "Unequipped %s to the shared bag." % Global.get_item_name(item_id)
			inv_message_color = Color(0.7, 0.95, 0.7)
	else:
		var member: Dictionary = Party.members[character_index - 1]
		item_id = str(Party.member_equipped(member).get(slot, ""))
		if item_id == "":
			inv_message = "Nothing is equipped in that slot."
			inv_message_color = Color(0.9, 0.7, 0.5)
		elif Party.unequip_member_item(str(member.get("id", "")), slot):
			inv_message = "Unequipped %s from %s." % [Global.get_item_name(item_id), _character_name(character_index)]
			inv_message_color = Color(0.7, 0.95, 0.7)
		else:
			inv_message = "Could not unequip that item."
			inv_message_color = Color(0.9, 0.6, 0.5)
	build_inventory_panel()

func equip_selected_item():
	if inv_item_keys.is_empty() or inv_selected >= inv_item_keys.size():
		return
	var item_id: String = inv_item_keys[inv_selected]
	var slot := _item_slot(item_id)
	if slot == "":
		inv_message = "%s cannot be equipped." % Global.get_item_name(item_id)
		inv_message_color = Color(0.9, 0.6, 0.5)
		build_inventory_panel()
		return

	if _equip_item_to(inv_target_character, item_id):
		inv_message = "Equipped %s to %s." % [Global.get_item_name(item_id), _character_name(inv_target_character)]
		inv_message_color = Color(0.7, 0.95, 0.7)
	else:
		inv_message = "Could not equip that item."
		inv_message_color = Color(0.9, 0.6, 0.5)
	build_inventory_panel()

func _equip_item_to(character_index: int, item_id: String) -> bool:
	var slot := _item_slot(item_id)
	if slot == "" or not Global.inventory.has_item(item_id):
		return false
	if character_index <= 0:
		Global.inventory.equip(slot, item_id)
		return true
	var member: Dictionary = Party.members[character_index - 1]
	return Party.equip_member_item(str(member.get("id", "")), item_id)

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
	if inventory_canvas and is_instance_valid(inventory_canvas):
		inventory_canvas.visible = false
		inventory_canvas.queue_free()
	inventory_canvas = null
	inventory_panel = null
	inventory_tabs = null
	inv_footer_label = null
	inv_target_label = null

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
	if shop_ui and shop_ui.is_open():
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
	_stop_held_movement()
	if inventory_panel:
		close_inventory()
	if dialog_tree:
		dialog_tree.set_process_unhandled_input(false)
	if spellbook_ui:
		spellbook_ui.open("field")

func _on_spellbook_closed():
	if dialog_tree:
		dialog_tree.set_process_unhandled_input(true)

func open_shop(shop_id: String, mode: String = "buy"):
	if in_combat or shop_ui == null or not Shops.has_shop(shop_id):
		return
	_stop_held_movement()
	if inventory_panel:
		close_inventory()
	if party_panel:
		close_party_panel()
	if spellbook_ui and spellbook_ui.is_open():
		spellbook_ui.close()
	if dialog_tree:
		dialog_tree.set_process_unhandled_input(false)
	shop_ui.open(shop_id, mode)

func _on_shop_closed():
	if dialog_tree:
		dialog_tree.set_process_unhandled_input(true)

# Updates the direction of the RayCast2D according to the input key
# and moves one grid if no collision is detected
func move(action):
	if in_combat:
		return
	if shop_ui and shop_ui.is_open():
		return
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
	# Load first: if the combat scene is unavailable, leave party HUD, music,
	# dialogs, and gumps exactly as they were on the field.
	var combat_scene = load("res://scenes/combat.tscn")
	if not combat_scene:
		push_error("Could not load combat scene")
		return
	in_combat = true
	_stop_held_movement()

	# Overworld gumps vanish when combat begins; they are scene-local and will
	# be spawned again after the fight.
	var current_scene = get_tree().current_scene
	if current_scene:
		var gump_manager = current_scene.get_node_or_null("MonsterGumps")
		if gump_manager and gump_manager.has_method("on_combat_started"):
			gump_manager.on_combat_started()

	stored_overworld_scene = get_tree().current_scene
	if spellbook_ui and spellbook_ui.is_open():
		spellbook_ui.close()
	if shop_ui and shop_ui.is_open():
		shop_ui.close()
	if party_panel:
		party_panel.visible = false
	if inventory_panel:
		close_inventory()
	if party_hud:
		party_hud.visible = false
	if party_banner:
		party_banner.visible = false
	Party.check_combat_warnings(enemy_list)
	Audio.stop_music()
	dialog_tree.set_process_unhandled_input(false)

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
		var gump_manager = stored_overworld_scene.get_node_or_null("MonsterGumps")
		if is_instance_valid(gump_manager) and gump_manager.has_method("on_combat_ended"):
			gump_manager.on_combat_ended()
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

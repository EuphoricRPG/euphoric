# In-game spellbook and ritual preparation panel.
#
# Field mode: M opens the book. Enter prepares a spell (step-by-step ritual),
# C casts a field spell. Combat mode: M opens the book; Enter chooses a spell
# and hands it back to CombatSystem for targeting.
extends CanvasLayer
class_name SpellbookUI

signal closed
signal spell_chosen(spell_id)

const FONT = preload("res://res/blackchancery.regular.ttf")

var mode: String = "field"
var owner_node: Node = null

var root: Control
var panel: Panel
var title_label: Label
var status_label: Label
var list_container: VBoxContainer
var list_scroll: ScrollContainer
var selected_row: Control
var detail_label: RichTextLabel
var footer_label: Label

var state: String = "spells"
var entries: Array = []
var selected: int = 0
var session: Dictionary = {}
var message: String = ""

func _ready() -> void:
	layer = 50
	_build_ui()
	root.visible = false


func _on_magic_changed() -> void:
	if is_open():
		_refresh_status_text()

func is_open() -> bool:
	return root != null and root.visible

func open(p_mode: String, p_owner: Node = null) -> void:
	mode = p_mode
	owner_node = p_owner
	message = ""
	state = "spells"
	session = {}
	selected = 0
	_ensure_ui()
	root.visible = true
	_refresh_spells()
	get_viewport().set_input_as_handled()

func close() -> void:
	if root:
		root.visible = false
	session = {}
	state = "spells"
	closed.emit()

func _ensure_ui() -> void:
	if root == null:
		_build_ui()

func _build_ui() -> void:
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	panel = Panel.new()
	panel.size = Vector2(980, 600)
	panel.position = Vector2((1280 - panel.size.x) / 2.0, (720 - panel.size.y) / 2.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.06, 0.13, 0.97)
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.65, 0.55, 0.25)
	panel.add_theme_stylebox_override("panel", style)
	root.add_child(panel)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	title_label = Label.new()
	title_label.text = "The Book of Mystic Wisdom"
	title_label.add_theme_font_override("font", FONT)
	title_label.add_theme_font_size_override("font_size", 28)
	title_label.add_theme_color_override("font_color", Color(0.95, 0.82, 0.35))
	header.add_child(title_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	status_label = Label.new()
	status_label.add_theme_font_override("font", FONT)
	status_label.add_theme_font_size_override("font_size", 17)
	status_label.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95))
	header.add_child(status_label)

	column.add_child(HSeparator.new())

	var main := HBoxContainer.new()
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 14)
	column.add_child(main)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(360, 470)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main.add_child(scroll)
	list_scroll = scroll
	list_container = VBoxContainer.new()
	list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_container.add_theme_constant_override("separation", 2)
	scroll.add_child(list_container)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(right)
	detail_label = RichTextLabel.new()
	detail_label.bbcode_enabled = true
	detail_label.scroll_active = true
	detail_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_label.add_theme_font_override("normal_font", FONT)
	detail_label.add_theme_font_override("bold_font", FONT)
	detail_label.add_theme_font_override("italics_font", FONT)
	detail_label.add_theme_font_size_override("normal_font_size", 17)
	detail_label.add_theme_font_size_override("bold_font_size", 17)
	detail_label.add_theme_font_size_override("italics_font_size", 17)
	detail_label.add_theme_color_override("default_color", Color(0.9, 0.9, 0.86))
	right.add_child(detail_label)

	column.add_child(HSeparator.new())
	footer_label = Label.new()
	footer_label.add_theme_font_override("font", FONT)
	footer_label.add_theme_font_size_override("font_size", 16)
	footer_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.65))
	column.add_child(footer_label)
	if not Magic.magic_changed.is_connected(_on_magic_changed):
		Magic.magic_changed.connect(_on_magic_changed)

func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("ui_spellbook") or event.is_action_pressed("ui_cancel"):
		if state == "ritual":
			_abandon_ritual()
		else:
			close()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_up"):
		_move_selection(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_down"):
		_move_selection(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept"):
		_activate()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_C:
		if state == "spells" and mode == "field":
			_cast_selected()
		get_viewport().set_input_as_handled()

func _move_selection(delta: int) -> void:
	if entries.is_empty():
		return
	selected = (selected + delta + entries.size()) % entries.size()
	_render()

func _activate() -> void:
	if state == "ritual":
		_perform_step()
		return
	if entries.is_empty():
		return
	if mode == "combat":
		_cast_selected()
	else:
		_begin_ritual()

# --- Spell list ---

func _refresh_spells() -> void:
	state = "spells"
	session = {}
	entries = []
	var ids := Magic.get_known_spell_ids()
	for spell_id in ids:
		var spell: Dictionary = Magic.get_spell(spell_id)
		if mode == "combat" and not bool(spell.get("combat", false)):
			continue
		entries.append(spell_id)
	selected = clampi(selected, 0, maxi(0, entries.size() - 1))
	_render()

func _refresh_status_text() -> void:
	if status_label:
		status_label.text = "Satchel %d/%d   MP %d/%d" % [
			Magic.prepared_count(), Magic.capacity(),
			Global.stats.current_mp, Global.stats.max_mp
		]


func _render() -> void:
	_refresh_status_text()
	_clear(list_container)
	selected_row = null
	if state == "ritual":
		_render_ritual()
	else:
		_render_spells()
	_render_detail()
	_scroll_selected_into_view()


func _scroll_selected_into_view() -> void:
	await get_tree().process_frame
	if is_open() and is_instance_valid(list_scroll) and is_instance_valid(selected_row):
		list_scroll.ensure_control_visible(selected_row)

func _render_spells() -> void:
	var heading := Label.new()
	heading.text = "Prepared Spells" if mode == "combat" else "Known Spells"
	heading.add_theme_font_override("font", FONT)
	heading.add_theme_font_size_override("font_size", 20)
	heading.add_theme_color_override("font_color", Color(0.8, 0.75, 0.5))
	list_container.add_child(heading)
	if entries.is_empty():
		var empty := Label.new()
		empty.text = "  (none)"
		empty.add_theme_font_override("font", FONT)
		empty.add_theme_font_size_override("font_size", 16)
		empty.add_theme_color_override("font_color", Color.GRAY)
		list_container.add_child(empty)
		footer_label.text = "Esc close    Prepare spells outside battle with the M key."
		return
	var last_circle := -1
	for i in range(entries.size()):
		var spell_id := str(entries[i])
		var spell: Dictionary = Magic.get_spell(spell_id)
		var circle := int(spell.get("circle", 1))
		if circle != last_circle:
			last_circle = circle
			var sep := Label.new()
			sep.text = "— Circle %d —" % circle
			sep.add_theme_font_override("font", FONT)
			sep.add_theme_font_size_override("font_size", 14)
			sep.add_theme_color_override("font_color", Color(0.55, 0.5, 0.35))
			list_container.add_child(sep)
		var prepared_count := Magic.prepared_for(spell_id)
		var prefix := "► " if i == selected else "   "
		var label := Label.new()
		label.text = "%s%s  [%d]" % [prefix, str(spell.get("name", spell_id)), prepared_count]
		label.add_theme_font_override("font", FONT)
		label.add_theme_font_size_override("font_size", 19)
		label.add_theme_color_override("font_color", Color.YELLOW if i == selected else Color(0.88, 0.88, 0.82))
		list_container.add_child(label)
		if i == selected:
			selected_row = label
	if mode == "field":
		footer_label.text = "↑↓ select   Enter prepare   C cast   Esc close    Satchel %d/%d" % [
			Magic.prepared_count(), Magic.capacity()
		]
	else:
		footer_label.text = "↑↓ select   Enter cast   Esc close    MP %d/%d" % [
			Global.stats.current_mp, Global.stats.max_mp
		]

func _render_ritual() -> void:
	var heading := Label.new()
	heading.text = "Ritual Steps — choose in order"
	heading.add_theme_font_override("font", FONT)
	heading.add_theme_font_size_override("font_size", 18)
	heading.add_theme_color_override("font_color", Color(0.8, 0.75, 0.5))
	list_container.add_child(heading)
	for i in range(entries.size()):
		var option: Dictionary = entries[i]
		var prefix := "► " if i == selected else "   "
		var label := Label.new()
		label.text = "%s%s" % [prefix, str(option.get("label", option.get("id", "?")))]
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size = Vector2(330, 0)
		label.add_theme_font_override("font", FONT)
		label.add_theme_font_size_override("font_size", 17)
		label.add_theme_color_override("font_color", Color.YELLOW if i == selected else Color(0.88, 0.88, 0.82))
		list_container.add_child(label)
		if i == selected:
			selected_row = label
	footer_label.text = "↑↓ choose step   Enter perform   Esc abandon the rite"

# --- Detail pane ---

func _render_detail() -> void:
	if state == "ritual":
		detail_label.text = _ritual_detail()
		return
	if entries.is_empty():
		detail_label.text = "[center][color=gray]No spells are written here yet.[/color][/center]"
		return
	var spell_id := str(entries[selected])
	detail_label.text = _spell_detail(spell_id)

func _spell_detail(spell_id: String) -> String:
	var spell: Dictionary = Magic.get_spell(spell_id)
	var circle := int(spell.get("circle", 1))
	var lines: Array[String] = []
	lines.append("[b][color=#f0d060]%s[/color][/b]   [color=#a0a0c0]%s[/color]" % [
		str(spell.get("name", spell_id)), Magic.get_circle_name(circle)
	])
	lines.append("[i]%s[/i]" % str(spell.get("description", "")))
	lines.append("")
	lines.append("[color=#7fd4e8]Words of power:[/color] [b]%s[/b]" % str(spell.get("words", "")))
	var reagents: Array[String] = []
	for reagent_id in Magic.reagent_requirements(spell):
		reagents.append("%s x%d" % [Magic.get_reagent_name(reagent_id), Magic.reagent_requirements(spell)[reagent_id]])
	lines.append("[color=#7fd4e8]Reagents:[/color] %s" % (", ".join(reagents) if not reagents.is_empty() else "none"))
	lines.append("[color=#7fd4e8]Effect:[/color] %s" % _effect_text(spell.get("effect", {})))
	lines.append("[color=#7fd4e8]Prepared:[/color] %d    [color=#7fd4e8]MP:[/color] %d    [color=#7fd4e8]Satchel:[/color] %d/%d" % [
		Magic.prepared_for(spell_id), circle, Magic.prepared_count(), Magic.capacity()
	])
	lines.append("[color=#7fd4e8]Usable:[/color] %s" % _usage_text(spell))
	lines.append("")
	lines.append("[b][color=#e8c060]Ritual order[/color][/b]")
	var steps := Magic.build_ritual_steps(spell_id)
	for step in steps:
		var current: bool = state == "ritual" and str(session.get("spell_id", "")) == spell_id and int(session.get("index", -1)) == int(step.get("number", 0)) - 1
		var marker := "[color=yellow]►[/color] " if current else "   "
		lines.append("%s[b]%d.[/b] %s" % [marker, int(step.get("number", 0)), str(step.get("label", ""))])
	lines.append("")
	if state == "ritual":
		var index := int(session.get("index", 0))
		var steps_now: Array = session.get("steps", [])
		if index < steps_now.size():
			lines.append("[color=yellow]Now: %s[/color]" % str(steps_now[index].get("label", "")))
	else:
		if mode == "combat":
			lines.append("[color=gray]Enter casts this spell. Only prepared spells can be cast.[/color]")
		else:
			lines.append("[color=gray]Enter starts the preparation ritual. C casts it in the field.[/color]")
	if message != "":
		lines.append("")
		lines.append("[color=#9fe89f]%s[/color]" % message)
	return "\n".join(lines)

func _ritual_detail() -> String:
	var spell_id := str(session.get("spell_id", ""))
	var spell: Dictionary = Magic.get_spell(spell_id)
	var steps: Array = session.get("steps", [])
	var index := int(session.get("index", 0))
	var lines: Array[String] = []
	lines.append("[b][color=#f0d060]%s[/color][/b] — [i]prepare the vessel[/i]" % str(spell.get("name", spell_id)))
	lines.append("")
	for i in range(steps.size()):
		var step: Dictionary = steps[i]
		if i < index:
			lines.append("[color=#6f8f6f][b]%d.[/b] %s  [done][/color]" % [i + 1, str(step.get("label", ""))])
		elif i == index:
			lines.append("[color=yellow][b]%d.[/b] %s  ← now[/color]" % [i + 1, str(step.get("label", ""))])
		else:
			lines.append("[color=gray][b]%d.[/b] %s[/color]" % [i + 1, str(step.get("label", ""))])
	lines.append("")
	lines.append("[color=#7fd4e8]Satchel:[/color] %d/%d    [color=#7fd4e8]MP:[/color] %d/%d" % [
		Magic.prepared_count(), Magic.capacity(), Global.stats.current_mp, Global.stats.max_mp
	])
	lines.append("[color=gray]A wrong step spoils the mixture and the reagents already added.[/color]")
	if message != "":
		lines.append("")
		lines.append("[color=#ffd080]%s[/color]" % message)
	return "\n".join(lines)

func _effect_text(effect: Dictionary) -> String:
	var kind := str(effect.get("type", ""))
	match kind:
		"damage":
			var extra := ""
			if effect.has("poison"):
				extra = " and poisons"
			if effect.has("radius") and int(effect.radius) > 0:
				return "Deals %d damage in a radius-%d burst%s." % [int(effect.get("power", 0)), int(effect.radius), extra]
			return "Deals %d damage%s." % [int(effect.get("power", 0)), extra]
		"heal":
			return "Restores %d HP." % int(effect.get("power", 0))
		"resurrect":
			return "Restores the caster completely."
		"cure":
			return "Cures poison."
		"awaken":
			return "Ends sleep and mental enchantment."
		"light":
			return "Reveals the surrounding land."
		"reveal", "locate", "xray", "peer":
			return "Reveals hidden ground, doors, and watchers."
		"protection":
			return "Adds %d defence for %d turns." % [int(effect.get("power", 0)), int(effect.get("turns", 1))]
		"sleep":
			return "Puts the target to sleep for %d turns." % int(effect.get("turns", 1))
		"fear":
			return "Makes enemies skip turns for %d turns." % int(effect.get("turns", 1))
		"charm":
			return "Charms the target for %d turns." % int(effect.get("turns", 1))
		"confuse":
			return "Confuses the target for %d turns." % int(effect.get("turns", 1))
		"haste":
			return "Grants an extra action next turn."
		"time_stop":
			return "Grants %d extra actions." % int(effect.get("turns", 1))
		"invisibility":
			return "Enemies lose sight of the caster for %d turns." % int(effect.get("turns", 1))
		"turn_undead":
			return "Damages all undead for %d." % int(effect.get("power", 0))
		"summon":
			return "Summons a %s ally." % str(effect.get("summon", "creature"))
		"kill":
			return "A killing word aimed at one enemy."
		"blink":
			return "Teleports the caster up to %d tiles." % int(effect.get("range", 1))
		"negate":
			return "Strips enchantments from all enemies."
		"unlock":
			return "Opens a lock."
		"lock":
			return "Binds a door or chest."
		"wind":
			return "Changes the wind."
		"gate":
			return "Opens a gate to a remembered place."
		"descend", "ascend":
			return "Moves the caster between dungeon levels."
		_:
			return kind.capitalize()

func _usage_text(spell: Dictionary) -> String:
	var parts: Array[String] = []
	if bool(spell.get("field", false)):
		parts.append("field")
	if bool(spell.get("combat", false)):
		parts.append("combat")
	return " / ".join(parts) if not parts.is_empty() else "none"

# --- Actions ---

func _begin_ritual() -> void:
	var spell_id := str(entries[selected])
	var result := Magic.start_ritual(spell_id)
	if not result.get("ok", false):
		message = str(result.get("message", "The rite cannot begin."))
		_render()
		return
	session = result.session
	entries = result.options
	selected = 0
	state = "ritual"
	message = str(result.get("message", ""))
	_render()

func _perform_step() -> void:
	if entries.is_empty():
		return
	var chosen := str(entries[selected].get("id", ""))
	var result := Magic.advance_ritual(session, chosen)
	message = str(result.get("message", ""))
	if bool(result.get("failed", false)) or bool(result.get("done", false)):
		var keep := message
		session = {}
		state = "spells"
		entries = []
		_refresh_spells()
		message = keep
		_render_detail()
		return
	entries = result.get("options", [])
	selected = 0
	_render()

func _abandon_ritual() -> void:
	var result := Magic.abort_ritual(session)
	message = str(result.get("message", ""))
	session = {}
	state = "spells"
	entries = []
	_refresh_spells()
	_render_detail()

func _cast_selected() -> void:
	if entries.is_empty():
		return
	var spell_id := str(entries[selected])
	var context := {"in_combat": mode == "combat"}
	var check := Magic.can_cast(spell_id, context)
	if not check.get("ok", false):
		message = str(check.get("message", "The spell will not answer."))
		_render()
		return
	if mode == "combat":
		spell_chosen.emit(spell_id)
		close()
		return
	var result := Magic.cast(spell_id, context)
	var applied := Magic.apply_field_effect(result)
	message = str(applied.get("message", result.get("message", "")))
	_refresh_spells()

func _clear(node: Node) -> void:
	for child in node.get_children():
		child.free()

# Keyboard-driven shop window.
#
# The armory buys any priced item from the shared bag and sells armour, helms,
# and shields. The reagent shop only sells reagents. The UI is opened by a
# shopkeeper's dialog (type SHOP, BUY, SELL, or TRADE while speaking to them).
extends CanvasLayer
class_name ShopUI

signal closed

const FONT = preload("res://res/blackchancery.regular.ttf")

var shop_id: String = ""
var shop: Dictionary = {}
var mode: String = "buy"
var entries: Array = []
var selected: int = 0
var message: String = ""
var message_color: Color = Color(0.85, 0.85, 0.95)

var root: Control
var panel: Panel
var title_label: Label
var keeper_label: Label
var gold_label: Label
var mode_label: Label
var list_container: VBoxContainer
var list_scroll: ScrollContainer
var selected_row: Control
var detail_label: RichTextLabel
var status_label: Label
var footer_label: Label

func _ready() -> void:
	layer = 55
	_build_ui()
	root.visible = false

func is_open() -> bool:
	return root != null and root.visible

func open(p_shop_id: String, p_mode: String = "buy") -> void:
	shop_id = p_shop_id
	shop = Shops.get_shop(shop_id)
	if shop.is_empty():
		push_error("Unknown shop: %s" % shop_id)
		return
	mode = p_mode if p_mode in ["buy", "sell"] else "buy"
	if mode == "sell" and not bool(shop.get("can_sell", false)):
		mode = "buy"
	selected = 0
	message = str(shop.get("greeting", ""))
	message_color = Color(0.85, 0.85, 0.95)
	if root == null:
		_build_ui()
	root.visible = true
	_refresh()
	get_viewport().set_input_as_handled()

func close() -> void:
	if root:
		root.visible = false
	shop_id = ""
	shop = {}
	entries = []
	selected = 0
	message = ""
	closed.emit()

func _build_ui() -> void:
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	panel = Panel.new()
	panel.custom_minimum_size = Vector2(940, 580)
	panel.size = panel.custom_minimum_size
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.07, 0.07, 0.14, 0.98)
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.7, 0.58, 0.25)
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	margin.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	title_label = Label.new()
	title_label.add_theme_font_override("font", FONT)
	title_label.add_theme_font_size_override("font_size", 27)
	title_label.add_theme_color_override("font_color", Color(0.98, 0.84, 0.34))
	header.add_child(title_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	gold_label = Label.new()
	gold_label.add_theme_font_override("font", FONT)
	gold_label.add_theme_font_size_override("font_size", 18)
	gold_label.add_theme_color_override("font_color", Color(1.0, 0.9, 0.5))
	header.add_child(gold_label)

	var subheader := HBoxContainer.new()
	column.add_child(subheader)
	keeper_label = Label.new()
	keeper_label.add_theme_font_override("font", FONT)
	keeper_label.add_theme_font_size_override("font_size", 16)
	keeper_label.add_theme_color_override("font_color", Color(0.75, 0.82, 0.9))
	subheader.add_child(keeper_label)
	var sub_spacer := Control.new()
	sub_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subheader.add_child(sub_spacer)
	mode_label = Label.new()
	mode_label.add_theme_font_override("font", FONT)
	mode_label.add_theme_font_size_override("font_size", 18)
	mode_label.add_theme_color_override("font_color", Color(0.85, 0.75, 0.4))
	subheader.add_child(mode_label)
	column.add_child(HSeparator.new())

	var main := HBoxContainer.new()
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_theme_constant_override("separation", 14)
	column.add_child(main)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(390, 400)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	main.add_child(scroll)
	list_scroll = scroll
	list_container = VBoxContainer.new()
	list_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_container.add_theme_constant_override("separation", 2)
	scroll.add_child(list_container)

	detail_label = RichTextLabel.new()
	detail_label.bbcode_enabled = true
	detail_label.scroll_active = true
	detail_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_label.add_theme_font_override("normal_font", FONT)
	detail_label.add_theme_font_override("bold_font", FONT)
	detail_label.add_theme_font_size_override("normal_font_size", 17)
	detail_label.add_theme_font_size_override("bold_font_size", 17)
	detail_label.add_theme_color_override("default_color", Color(0.9, 0.9, 0.86))
	main.add_child(detail_label)

	column.add_child(HSeparator.new())
	status_label = Label.new()
	status_label.add_theme_font_override("font", FONT)
	status_label.add_theme_font_size_override("font_size", 15)
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(status_label)
	footer_label = Label.new()
	footer_label.add_theme_font_override("font", FONT)
	footer_label.add_theme_font_size_override("font_size", 14)
	footer_label.add_theme_color_override("font_color", Color(0.68, 0.7, 0.75))
	column.add_child(footer_label)

func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_inventory"):
		close()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_focus_next") or event.is_action_pressed("ui_focus_prev"):
		_toggle_mode()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_up") or event.is_action_pressed("move_up"):
		_move_selection(-1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_down") or event.is_action_pressed("move_down"):
		_move_selection(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_accept"):
		_activate()
		get_viewport().set_input_as_handled()

func _toggle_mode() -> void:
	if not bool(shop.get("can_sell", false)):
		return
	mode = "sell" if mode == "buy" else "buy"
	selected = 0
	message = ""
	message_color = Color(0.85, 0.85, 0.95)
	_refresh()

func _move_selection(delta: int) -> void:
	if entries.is_empty():
		return
	selected = (selected + delta + entries.size()) % entries.size()
	_render_list()
	_render_detail()

func _refresh() -> void:
	if shop.is_empty():
		return
	title_label.text = str(shop.get("name", "Shop"))
	keeper_label.text = "Keeper: %s" % str(shop.get("keeper", "Merchant"))
	gold_label.text = "Gold: %d" % Global.inventory.gold
	mode_label.text = "BUYING" if mode == "buy" else "SELLING"
	_rebuild_entries()
	_render_list()
	_render_detail()
	_render_status()

func _rebuild_entries() -> void:
	entries = []
	if mode == "buy":
		for raw_id in Shops.get_stock(shop_id):
			entries.append(str(raw_id))
	else:
		entries = Shops.get_sellable_items(shop_id)
	selected = clampi(selected, 0, maxi(0, entries.size() - 1))

func _render_list() -> void:
	for child in list_container.get_children():
		child.free()
	selected_row = null
	var heading := Label.new()
	heading.text = "Wares for sale" if mode == "buy" else "Your pack"
	heading.add_theme_font_override("font", FONT)
	heading.add_theme_font_size_override("font_size", 19)
	heading.add_theme_color_override("font_color", Color(0.8, 0.75, 0.5))
	list_container.add_child(heading)

	if entries.is_empty():
		var empty := Label.new()
		empty.text = "  (nothing to sell)" if mode == "sell" else "  (no wares)"
		empty.add_theme_font_override("font", FONT)
		empty.add_theme_font_size_override("font_size", 15)
		empty.add_theme_color_override("font_color", Color.GRAY)
		list_container.add_child(empty)
		return

	for i in range(entries.size()):
		var item_id := str(entries[i])
		var owned := int(Global.inventory.items.get(item_id, 0))
		var price := 0
		var suffix := ""
		if mode == "buy":
			price = Shops.get_buy_price(item_id)
			suffix = "%dg" % price
			if owned > 0:
				suffix += "  (have %d)" % owned
		else:
			price = Shops.get_sell_price(shop_id, item_id)
			suffix = "+%dg  (have %d)" % [price, owned]
		var prefix := "> " if i == selected else "   "
		var color := Color.YELLOW if i == selected else Color.WHITE
		var label := Label.new()
		label.text = "%s%s   %s" % [prefix, Global.get_item_name(item_id), suffix]
		label.add_theme_font_override("font", FONT)
		label.add_theme_font_size_override("font_size", 16)
		label.add_theme_color_override("font_color", color)
		list_container.add_child(label)
		if i == selected:
			selected_row = label
	_scroll_selected_into_view()


func _scroll_selected_into_view() -> void:
	await get_tree().process_frame
	if is_open() and is_instance_valid(list_scroll) and is_instance_valid(selected_row):
		list_scroll.ensure_control_visible(selected_row)


func _render_detail() -> void:
	if detail_label == null:
		return
	if entries.is_empty() or selected < 0 or selected >= entries.size():
		detail_label.text = "[color=gray]Choose an item from the list.[/color]"
		return
	var item_id := str(entries[selected])
	var data := Global.get_item_data(item_id)
	var lines: Array[String] = []
	lines.append("[color=yellow]%s[/color]" % Global.get_item_name(item_id))
	if mode == "buy":
		lines.append("[color=#d8c27a]Price: %d gold[/color]" % Shops.get_buy_price(item_id))
	else:
		lines.append("[color=#d8c27a]%s pays: %d gold[/color]" % [
			str(shop.get("keeper", "The merchant")), Shops.get_sell_price(shop_id, item_id)
		])
	var description := str(data.get("description", ""))
	if description != "":
		lines.append("")
		lines.append(description)
	var slot := str(data.get("slot", ""))
	if slot != "":
		lines.append("")
		lines.append("[color=#8fb8d8]Slot: %s[/color]" % slot.capitalize())
		if data.has("defense"):
			lines.append("[color=#8fb8d8]Defense: +%d[/color]" % int(data.get("defense", 0)))
		if data.has("damage"):
			lines.append("[color=#8fb8d8]Damage: %d[/color]" % int(data.get("damage", 0)))
	if data.has("ritual_text"):
		lines.append("[color=#8fb8d8]Preparation: %s[/color]" % str(data.get("ritual_text", "")))
	var owned := int(Global.inventory.items.get(item_id, 0))
	lines.append("")
	lines.append("[color=gray]In your bag: %d[/color]" % owned)
	detail_label.text = "\n".join(lines)

func _render_status() -> void:
	if status_label:
		status_label.text = message
		status_label.add_theme_color_override("font_color", message_color)
	if footer_label:
		if bool(shop.get("can_sell", false)):
			footer_label.text = "Up/Down choose    Enter %s    Tab switch buy/sell    Esc leave" % mode
		else:
			footer_label.text = "Up/Down choose    Enter buy    Esc leave"

func _activate() -> void:
	if entries.is_empty() or selected < 0 or selected >= entries.size():
		return
	var item_id := str(entries[selected])
	var result: Dictionary
	if mode == "buy":
		result = Shops.buy(shop_id, item_id)
	else:
		result = Shops.sell(shop_id, item_id)
	message = str(result.get("message", ""))
	message_color = Color(0.7, 0.95, 0.7) if bool(result.get("ok", false)) else Color(0.95, 0.55, 0.5)
	_refresh()

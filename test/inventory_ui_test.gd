extends Node
# Headless regression test for the tabbed inventory/equipment window. Run with:
#   godot --headless --path . res://test/inventory_ui_test.tscn

var failures := 0
var checks := 0
var hero_scene: Node = null
var hero: CharacterEntity = null

func _ready() -> void:
	await get_tree().process_frame
	await _run()
	print("INVENTORY UI TEST: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)
	else:
		print("ok - " + label)

func _find_npc(village: String, clean_name: String) -> Dictionary:
	if not DialogManager.npc_data.has(village):
		return {}
	for npc in DialogManager.npc_data[village]:
		if str(npc.get("CLEAN_NAME", "")) == clean_name:
			return npc
	return {}

func _press(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	hero.handle_inventory_input(event)

func _current_tab_title() -> String:
	return hero.inventory_tabs.get_tab_title(hero.inventory_tabs.current_tab)

func _run() -> void:
	Party.reset()
	Global.reset_session()
	var rusk := _find_npc("valewind", "Rusk")
	check(not rusk.is_empty(), "Rusk exists in NPC data")

	hero_scene = load("res://scenes/hero.tscn").instantiate()
	add_child(hero_scene)
	await get_tree().process_frame
	hero = hero_scene.get_node("hero")
	await get_tree().process_frame
	check(hero != null, "hero scene loads")

	# The window opens in screen space and fits the page.
	hero.open_inventory()
	await get_tree().process_frame
	check(hero.inventory_panel != null, "inventory panel opens")
	check(hero.inventory_canvas != null, "inventory is drawn on a CanvasLayer")
	check(hero.inventory_tabs != null, "inventory has tabs")
	check(hero.inventory_tabs.get_tab_count() == 2, "solo party has hero and inventory tabs")
	check(hero.inventory_tabs.get_tab_title(0) == "1. Hero", "first tab is player 1")
	check(hero.inventory_tabs.get_tab_title(1) == "Inventory", "last tab is inventory")

	var viewport_size: Vector2 = hero.get_viewport().get_visible_rect().size
	var panel_rect: Rect2 = hero.inventory_panel.get_global_rect()
	check(Rect2(Vector2.ZERO, viewport_size).encloses(panel_rect), "inventory panel fits inside the viewport")
	check(panel_rect.size.x <= viewport_size.x and panel_rect.size.y <= viewport_size.y, "inventory panel is not wider or taller than the page")

	# Recruit a companion: one tab per character, inventory still last.
	check(bool(Party.join_npc(rusk, "valewind").get("ok", false)), "Rusk joins for the UI test")
	hero.close_inventory()
	hero.open_inventory()
	await get_tree().process_frame
	check(hero.inventory_tabs.get_tab_count() == 3, "party adds a tab per character")
	check(hero.inventory_tabs.get_tab_title(1) == "2. Rusk", "second tab is player 2")
	check(hero.inventory_tabs.get_tab_title(2) == "Inventory", "inventory stays the last tab")

	# Equip from the shared bag onto player 2.
	Global.inventory.add_item("silver_sword", 1)
	hero.close_inventory()
	hero.open_inventory()
	await get_tree().process_frame
	_press("ui_focus_next")
	check(_current_tab_title() == "2. Rusk", "Tab moves to player 2")
	_press("ui_focus_next")
	check(_current_tab_title() == "Inventory", "Tab reaches the inventory page")
	check(hero.inv_target_character == 1, "inventory targets the last character tab")
	check(not hero.inv_item_keys.is_empty(), "bag lists items")
	var sword_index: int = hero.inv_item_keys.find("silver_sword")
	check(sword_index >= 0, "bag contains the sword")
	hero.inv_selected = sword_index
	hero.build_inventory_panel()
	await get_tree().process_frame
	_press("ui_accept")
	await get_tree().process_frame
	check(Party.member_weapon(Party.members[0]) == "silver_sword", "Enter equips the bag item onto player 2")
	check(not Global.inventory.has_item("silver_sword"), "equipped item leaves the shared bag")

	# Unequip from the character page.
	_press("ui_focus_prev")
	check(_current_tab_title() == "2. Rusk", "Shift+Tab returns to player 2")
	_press("ui_accept")
	await get_tree().process_frame
	check(Party.member_weapon(Party.members[0]) == "", "Enter on a character page unequips the selected slot")
	check(Global.inventory.has_item("silver_sword"), "unequipped item returns to the bag")

	_press("ui_inventory")
	check(hero.inventory_panel == null, "I closes the inventory")
	check(hero.inventory_canvas == null, "closing frees the screen-space UI")

	Party.reset()
	Global.reset_session()
	if hero_scene:
		hero_scene.queue_free()
		await get_tree().process_frame

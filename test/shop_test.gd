extends Node
# Headless regression test for the Eldoria shops. Run with:
#   godot --headless --path . res://test/shop_test.tscn

var failures := 0
var checks := 0

func _ready() -> void:
	await get_tree().process_frame
	await _run()
	print("SHOP TEST: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)
	else:
		print("ok - " + label)

func _find_npc(village_name: String, clean_name: String) -> Dictionary:
	if not DialogManager.npc_data.has(village_name):
		return {}
	for npc in DialogManager.npc_data[village_name]:
		if str(npc.get("CLEAN_NAME", "")) == clean_name:
			return npc
	return {}

func _npc_at(village: Node, clean_name: String) -> Node:
	for child in village.get_node("villagers").get_children():
		if child.has_meta("dialog"):
			var info: Dictionary = child.get("npc_info")
			if str(info.get("CLEAN_NAME", "")) == clean_name:
				return child
	return null

func _press_ui(ui_node: Node, action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	ui_node._input(event)

func _can_reach(tm: TileMapLayer, target: Vector2i) -> bool:
	var start := tm.local_to_map(tm.to_local(Vector2(432, 720)))
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if cell == target:
			return true
		for step in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var next: Vector2i = cell + step
			if seen.has(next) or next.x < 0 or next.y < 0 or next.x >= 40 or next.y >= 40:
				continue
			if GameConstants.is_blocked(tm.get_cell_source_id(next)):
				continue
			seen[next] = true
			queue.append(next)
	return false

func _run() -> void:
	Global.reset_session()
	Party.reset()

	check(Shops.has_shop("eldoria_armory"), "Armory shop data loads")
	check(Shops.has_shop("eldoria_reagents"), "Reagent shop data loads")

	for shop_id in ["eldoria_armory", "eldoria_reagents"]:
		for item_id in Shops.get_stock(shop_id):
			check(not Global.get_item_data(str(item_id)).is_empty(), "%s stock item exists: %s" % [shop_id, item_id])

	var halric := _find_npc("Eldoria", "Halric")
	var maela := _find_npc("Eldoria", "Maela")
	check(str(halric.get("SHOP", "")) == "eldoria_armory", "Halric runs the armory")
	check(str(maela.get("SHOP", "")) == "eldoria_reagents", "Maela runs the reagent shop")
	check(halric.has("location") and maela.has("location"), "Both shopkeepers have fixed places in the market")

	# Shop keywords are recognised by the keyword dialog.
	var dialog = load("res://scripts/dialog_system.gd").new()
	for keyword in ["SHOP", "TRADE", "BUY", "SELL", "WARES", "REAGENTS"]:
		check(dialog._is_shop_request(keyword), "Dialog recognises shop keyword: %s" % keyword)
	check(not dialog._is_shop_request("HELLO"), "Ordinary dialog is not a shop request")
	check(str(dialog.get_npc_response(maela, "WARES")).contains("mandrake"), "Maela describes her reagent stock")
	dialog.free()

	# Armour and shields are sold at list price; the armory also buys the pack.
	Global.inventory.gold = 100
	var poor := Shops.buy("eldoria_armory", "plate_mail")
	check(not bool(poor.get("ok", false)), "Cannot buy beyond your purse")
	check(Global.inventory.gold == 100, "Failed purchase leaves gold untouched")

	var armour := Shops.buy("eldoria_armory", "chain_mail")
	check(not bool(armour.get("ok", false)), "Cannot afford chain mail with 100 gold")
	check(Global.inventory.gold == 100, "Failed chain mail purchase leaves gold untouched")

	Global.inventory.gold = 500
	armour = Shops.buy("eldoria_armory", "chain_mail")
	check(bool(armour.get("ok", false)), "Armory sells chain mail")
	check(Global.inventory.gold == 350, "Chain mail costs 150 gold")
	check(Global.inventory.has_item("chain_mail"), "Purchased armour enters the bag")

	var shield := Shops.buy("eldoria_armory", "large_shield")
	check(bool(shield.get("ok", false)), "Armory sells shields")
	check(Global.inventory.has_item("large_shield"), "Purchased shield enters the bag")

	check(not Shops.can_buy("eldoria_armory", "sword"), "Armory does not stock weapons")
	check(not Shops.can_buy("eldoria_armory", "garlic"), "Armory does not stock reagents")

	Global.inventory.add_item("sword", 1)
	var gold_before := Global.inventory.gold
	var sold := Shops.sell("eldoria_armory", "sword")
	check(bool(sold.get("ok", false)), "Armory buys items from the pack")
	check(Global.inventory.gold == gold_before + 20, "Sword sells for half its 40 gold price")
	check(not Global.inventory.has_item("sword"), "Sold item leaves the pack")
	check(Shops.get_sell_price("eldoria_armory", "leather_armour") == 15, "Sell price rounds at half value")

	# Reagents only sell stock and do not buy used goods.
	check(not Shops.can_sell("eldoria_reagents", "chain_mail"), "Reagent shop does not buy inventory")
	var reagent := Shops.buy("eldoria_reagents", "mandrake_root")
	check(bool(reagent.get("ok", false)), "Reagent shop sells mandrake root")
	check(Global.inventory.has_item("mandrake_root"), "Purchased reagent enters the bag")
	check(Shops.get_buy_price("mandrake_root") == 60, "Reagent price comes from items.json")

	# The shop UI opens, switches to selling at the armory, and closes.
	var ui = load("res://scripts/shop_ui.gd").new()
	add_child(ui)
	await get_tree().process_frame
	ui.open("eldoria_armory")
	check(ui.is_open(), "Shop UI opens")
	check(ui.mode == "buy", "Shop UI starts in buy mode")
	check(ui.selected == 0, "Shop UI starts on the first item")
	check(str(ui.list_container.get_child(1).text).begins_with("> "), "First item is marked as selected")
	_press_ui(ui, "ui_down")
	check(ui.selected == 1, "Down moves the shop selection")
	check(not str(ui.list_container.get_child(1).text).begins_with("> "), "Previous item loses the selection marker")
	check(str(ui.list_container.get_child(2).text).begins_with("> "), "Next item gains the selection marker")
	check(str(ui.detail_label.text).contains(Global.get_item_name(str(ui.entries[1]))), "Detail pane follows the selection")
	ui._toggle_mode()
	check(ui.mode == "sell", "Tab switches to sell mode at the armory")
	ui.close()
	check(not ui.is_open(), "Shop UI closes")
	ui.queue_free()

	# The hero owns the shop window and routes trades through it.
	var hero_scene: Node = load("res://scenes/hero.tscn").instantiate()
	add_child(hero_scene)
	await get_tree().process_frame
	var hero = hero_scene.get_node("hero")
	check(hero.shop_ui != null, "Hero creates the shop window")
	hero.open_shop("eldoria_armory")
	await get_tree().process_frame
	check(hero.shop_ui.is_open(), "Hero opens the armory shop")
	hero.shop_ui.close()
	hero_scene.queue_free()
	await get_tree().process_frame

	# The market building, its signs, and both keepers are reachable in Eldoria.
	var packed: PackedScene = load("res://scenes/settlement/eldoria/eldoria.tscn")
	check(packed != null, "Eldoria scene loads")
	if packed != null:
		var village: Node2D = packed.instantiate()
		add_child(village)
		await get_tree().process_frame
		var tm: TileMapLayer = village.get_node("TileMapLayer")
		check(village.has_node("ArmorySign"), "Armory sign is on the map")
		check(village.has_node("ReagentSign"), "Reagent sign is on the map")
		for letter_cell in [Vector2i(10, 27), Vector2i(11, 27), Vector2i(12, 27), Vector2i(13, 27)]:
			check(tm.get_cell_source_id(letter_cell) == 24, "Former shop letter tile is now walkable floor")
		var halric_node := _npc_at(village, "Halric")
		var maela_node := _npc_at(village, "Maela")
		check(halric_node != null, "Halric spawns in Eldoria")
		check(maela_node != null, "Maela spawns in Eldoria")
		if halric_node != null:
			check(tm.local_to_map(tm.to_local(halric_node.global_position)) == Vector2i(4, 25), "Halric stands in the armory room")
			check(_can_reach(tm, Vector2i(4, 25)), "Halric's shop is reachable from the gate")
		if maela_node != null:
			check(tm.local_to_map(tm.to_local(maela_node.global_position)) == Vector2i(15, 24), "Maela stands in the reagent room")
			check(_can_reach(tm, Vector2i(15, 24)), "Maela's shop is reachable from the gate")
		village.queue_free()
		await get_tree().process_frame

	Party.reset()
	Global.reset_session()

# Shop data and transactions.
#
# Shops are defined in data/shops.json. They draw their stock and prices from
# the ordinary item database, so a shop entry only needs item ids. Selling is
# paid at the shop's sell_rate (rounded down, minimum one gold). A shop must
# opt in with "can_sell" before the Sell tab is available.
extends Node

const SHOPS_PATH := "res://data/shops.json"

var shops: Dictionary = {}

func _ready() -> void:
	load_shops()

func load_shops() -> void:
	var file := FileAccess.open(SHOPS_PATH, FileAccess.READ)
	if file == null:
		push_error("Failed to open shop data: %s" % SHOPS_PATH)
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		shops = parsed
	else:
		push_error("Failed to parse shop data: %s" % SHOPS_PATH)

func get_shop(shop_id: String) -> Dictionary:
	return shops.get(shop_id, {})

func has_shop(shop_id: String) -> bool:
	return shops.has(shop_id)

func get_stock(shop_id: String) -> Array:
	var shop := get_shop(shop_id)
	var stock = shop.get("stock", [])
	return stock if stock is Array else []

func can_buy(shop_id: String, item_id: String) -> bool:
	return item_id in get_stock(shop_id)

func can_sell(shop_id: String, item_id: String) -> bool:
	var shop := get_shop(shop_id)
	if not bool(shop.get("can_sell", false)):
		return false
	# Keys and story rewards have no price and are never sold by the bag menu.
	if item_id.begins_with("Key-"):
		return false
	return get_sell_price(shop_id, item_id) > 0

func get_buy_price(item_id: String) -> int:
	return int(Global.get_item_data(item_id).get("price", 0))

func get_sell_price(shop_id: String, item_id: String) -> int:
	var shop := get_shop(shop_id)
	var rate := float(shop.get("sell_rate", 0.5))
	var base := get_buy_price(item_id)
	if base <= 0:
		return 0
	return maxi(1, int(floor(base * rate)))

func buy(shop_id: String, item_id: String) -> Dictionary:
	if not can_buy(shop_id, item_id):
		return {"ok": false, "message": "That item is not for sale here."}
	var price := get_buy_price(item_id)
	if price <= 0:
		return {"ok": false, "message": "That item has no price."}
	if Global.inventory.gold < price:
		return {"ok": false, "message": "You cannot afford that. It costs %d gold." % price}
	Global.inventory.gold -= price
	Global.inventory.add_item(item_id, 1)
	return {
		"ok": true,
		"price": price,
		"message": "Bought %s for %d gold." % [Global.get_item_name(item_id), price],
	}

func sell(shop_id: String, item_id: String) -> Dictionary:
	if not can_sell(shop_id, item_id):
		return {"ok": false, "message": "I will not take that."}
	if not Global.inventory.has_item(item_id, 1):
		return {"ok": false, "message": "You do not have that item."}
	var price := get_sell_price(shop_id, item_id)
	if not Global.inventory.remove_item(item_id, 1):
		return {"ok": false, "message": "You do not have that item."}
	Global.inventory.gold += price
	return {
		"ok": true,
		"price": price,
		"message": "Sold %s for %d gold." % [Global.get_item_name(item_id), price],
	}

func get_sellable_items(shop_id: String) -> Array:
	var result: Array = []
	for item_id in Global.inventory.list_items().keys():
		if can_sell(shop_id, str(item_id)):
			result.append(str(item_id))
	result.sort_custom(_sort_item_ids)
	return result

func _sort_item_ids(a, b) -> bool:
	return Global.get_item_name(str(a)).nocasecmp_to(Global.get_item_name(str(b))) < 0

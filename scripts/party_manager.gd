extends Node
## Tracks the player's companions.
##
## The player always starts alone; an NPC can join only when its entry in
## res/npcs.json carries a JOINABLE (or PARTY) flag. Companions are plain
## dictionaries so they survive save/load without a custom Resource.
##
## Traits drive what a companion contributes outside of combat:
##   dragon_sense   - warns about dragon country and dragon encounters
##   quest_reminder - can recall the next step of the journey (R key / QUEST)
##   healer         - tends the party after a victorious battle
##   lore           - chimes in on lore topics during conversations
##   scout          - warns about old dungeons and dangerous ground

signal party_changed
signal member_joined(member: Dictionary)
signal member_left(member: Dictionary)
signal member_hp_changed(member: Dictionary)
signal message_emitted(speaker: String, text: String)

const MAX_PARTY_SIZE := 4
const MAX_COMPANIONS := MAX_PARTY_SIZE - 1
const WARNING_COOLDOWN_MS := 25000
const REMINDER_COOLDOWN_MS := 1200

const TRAIT_DRAGON_SENSE := "dragon_sense"
const TRAIT_QUEST_REMINDER := "quest_reminder"
const TRAIT_HEALER := "healer"
const TRAIT_LORE := "lore"
const TRAIT_SCOUT := "scout"

const TRAIT_LABELS := {
	"dragon_sense": "Dragon-sense",
	"quest_reminder": "Quest lore",
	"healer": "Healer",
	"lore": "Lore",
	"scout": "Scout",
	"guard": "Guard",
}

# Substring -> sprite image. Ordered so "singing_bard" wins over "bard".
const SPRITE_RULES := [
	["mage", "res://res/sprites/mage.png"],
	["singing", "res://res/sprites/singing_bard.png"],
	["bard", "res://res/sprites/bard.png"],
	["fighter", "res://res/sprites/fighter.png"],
	["druid", "res://res/sprites/druid.png"],
	["tinker", "res://res/sprites/tinker.png"],
	["paladin", "res://res/sprites/paladin.png"],
	["ranger", "res://res/sprites/ranger.png"],
	["shepherd", "res://res/sprites/shepherd.png"],
	["guard", "res://res/sprites/guard.png"],
	["citizen", "res://res/sprites/merchant.png"],
	["merchant", "res://res/sprites/merchant.png"],
	["jester", "res://res/sprites/jester.png"],
	["beggar", "res://res/sprites/beggar.png"],
	["rogue", "res://res/sprites/rogue.png"],
	["child", "res://res/sprites/child.png"],
	["lord", "res://res/sprites/lord.png"],
	["scribe", "res://res/sprites/citizen.png"],
]

var members: Array[Dictionary] = []
var quest_flags: Dictionary = {}
## Set just before combat starts so the combat scene can show a warning.
var pending_combat_warning: String = ""

var _last_warning_ms: Dictionary = {}
var _last_reminder_ms: int = -REMINDER_COOLDOWN_MS
## Dismissed companions keep their non-player-assigned loadout so recruiting
## them again cannot grant a second copy of their starter gear.
var _departed_members: Dictionary = {}


# --- Membership ---

func is_joinable(npc_data: Dictionary) -> bool:
	return _flag_true(npc_data.get("JOINABLE", false)) or _flag_true(npc_data.get("PARTY", false))


func can_join(npc_data: Dictionary, village: String = "") -> bool:
	if not is_joinable(npc_data):
		return false
	if members.size() >= MAX_COMPANIONS:
		return false
	var key := member_key(npc_data, village)
	for member in members:
		if str(member.get("id", "")) == key:
			return false
	var required := str(npc_data.get("JOIN_REQUIRES", "")).strip_edges()
	if required != "" and not _flag_true(quest_flags.get(required, false)):
		return false
	return true


func member_key(npc_data: Dictionary, village: String = "") -> String:
	var clean := display_name(npc_data).to_lower().replace("'", "").replace(" ", "_")
	var place := village.to_lower().replace(" ", "_")
	return "%s::%s" % [place, clean]


func has_member_from(village: String, npc_data: Dictionary) -> bool:
	var key := member_key(npc_data, village)
	for member in members:
		if str(member.get("id", "")) == key:
			return true
	return false


func get_member(member_id: String) -> Dictionary:
	for member in members:
		if str(member.get("id", "")) == member_id:
			return member
	return {}


func join_npc(npc_data: Dictionary, village: String = "") -> Dictionary:
	if not is_joinable(npc_data):
		return {"ok": false, "message": "They are not ready to leave their life behind."}
	if members.size() >= MAX_COMPANIONS:
		return {"ok": false, "message": "There is no room in your company for another."}
	if has_member_from(village, npc_data):
		return {"ok": false, "message": "They already travel with you."}
	var required := str(npc_data.get("JOIN_REQUIRES", "")).strip_edges()
	if required != "" and not _flag_true(quest_flags.get(required, false)):
		var refusal := str(npc_data.get("JOIN_REFUSAL", "They are not ready to follow you yet."))
		return {"ok": false, "message": refusal}

	var member := _build_member(npc_data, village)
	_restore_departed_member(member)
	members.append(member)
	set_quest_flag("joined_" + str(member.get("id", "")).replace("::", "_"), true)
	member_joined.emit(member)
	party_changed.emit()
	var message := str(npc_data.get("JOIN_TEXT", "%s joins your party." % str(member.get("name", "They"))))
	return {"ok": true, "member": member, "message": message}


func dismiss(member_id: String) -> bool:
	for i in range(members.size()):
		if str(members[i].get("id", "")) == member_id:
			var member: Dictionary = members[i]
			_return_assigned_gear(member)
			_departed_members[member_id] = member.duplicate(true)
			members.remove_at(i)
			member_left.emit(member)
			party_changed.emit()
			emit_message(str(member.get("name", "Companion")), "leaves your company.")
			return true
	return false


## Player-assigned gear goes back to the shared bag. The NPC's own starting
## loadout stays with them and is restored if they are recruited again.
func _return_assigned_gear(member: Dictionary) -> void:
	var assigned: Array = member.get("player_equipped", [])
	var equipped := member_equipped(member)
	for slot in GameConstants.EQUIPMENT_SLOTS:
		if not slot in assigned:
			continue
		var item_id := str(equipped.get(slot, ""))
		if item_id != "":
			Global.inventory.add_item(item_id, 1)
		equipped[slot] = ""
	member["equipped"] = equipped
	member["player_equipped"] = []


func _restore_departed_member(member: Dictionary) -> void:
	var key := str(member.get("id", ""))
	if not _departed_members.has(key):
		return
	var previous: Dictionary = _departed_members[key]
	if previous.get("equipped") is Dictionary:
		member["equipped"] = previous["equipped"].duplicate(true)
	_sync_member_weapon(member)
	_departed_members.erase(key)


func dismiss_member(member_id: String) -> bool:
	return dismiss(member_id)


func _build_member(npc_data: Dictionary, village: String) -> Dictionary:
	var level := maxi(1, _to_int(npc_data.get("LEVEL", 1), 1))
	var weapon := str(npc_data.get("WEAPON", "sword"))
	var weapon_data: Dictionary = Global.get_item_data(weapon)
	var traits: Array[String] = []
	_append_traits(traits, npc_data.get("TRAITS", []))
	_append_traits(traits, npc_data.get("TRAIT", ""))
	if traits.is_empty() and _flag_true(npc_data.get("PARTY", false)) and not _flag_true(npc_data.get("JOINABLE", false)):
		# Legacy PARTY flag: no explicit trait list, so the companion is a
		# straightforward fighter.
		traits.append("guard")

	var max_hp := maxi(1, _to_int(npc_data.get("HP", 20 + level * 5), 20 + level * 5))
	var equipped := GameConstants.default_equipment()
	if weapon != "" and str(weapon_data.get("slot", "")) == "weapon":
		equipped["weapon"] = weapon
	# An explicit NPC RANGE is authored data, not a weapon property, so keep it
	# separate from the derived attack_range that equipment sync updates.
	var range_override := _to_int(npc_data.get("RANGE", 0), 0)
	var attack_range := range_override if range_override > 0 else maxi(1, _to_int(weapon_data.get("range", 1), 1))
	return {
		"id": member_key(npc_data, village),
		"name": display_name(npc_data),
		"village": village,
		"level": level,
		"max_hp": max_hp,
		"hp": max_hp,
		"attack": maxi(1, _to_int(npc_data.get("ATTACK", 5 + level * 2), 5 + level * 2)),
		"defense": maxi(0, _to_int(npc_data.get("DEFENSE", 1 + level), 1 + level)),
		"dex": _to_int(npc_data.get("DEX", 5), 5),
		"hit": clampi(_to_int(npc_data.get("HIT", 70), 70), 1, 99),
		"dodge": clampi(_to_int(npc_data.get("DODGE", 5), 5), 0, 50),
		"weapon": weapon,
		"attack_range": attack_range,
		"range_override": range_override,
		"equipped": equipped,
		"player_equipped": [],
		"sprite_path": sprite_path_for(npc_data),
		"traits": traits,
		"data": npc_data.duplicate(true),
	}


func display_name(npc_data: Dictionary) -> String:
	var clean := str(npc_data.get("CLEAN_NAME", "")).strip_edges()
	if clean == "":
		clean = str(npc_data.get("NAME", "Wanderer"))
	clean = clean.replace("I am ", "").replace("My name's ", "").replace("Call me ", "")
	clean = clean.replace("They call me ", "").replace(".", "").strip_edges()
	return clean if clean != "" else "Wanderer"


func sprite_path_for(npc_data: Dictionary) -> String:
	var key := str(npc_data.get("SPRITE", "")).to_lower()
	for rule in SPRITE_RULES:
		if str(rule[0]) in key:
			return str(rule[1])
	return "res://res/sprites/citizen.png"


# --- Equipment ---

## Every companion carries their own loadout. The shared party bag lives in
## Global.inventory; equipment that is worn is removed from that bag.
func member_equipped(member: Dictionary) -> Dictionary:
	if not (member.get("equipped") is Dictionary):
		member["equipped"] = GameConstants.default_equipment()
	var equipped: Dictionary = member["equipped"]
	for slot in GameConstants.EQUIPMENT_SLOTS:
		if not equipped.has(slot):
			equipped[slot] = ""
	return equipped


func member_weapon(member: Dictionary) -> String:
	var equipped := member_equipped(member)
	var weapon_id := str(equipped.get("weapon", ""))
	if weapon_id != "":
		return weapon_id
	return str(member.get("weapon", ""))


func member_weapon_data(member: Dictionary) -> Dictionary:
	return Global.get_item_data(member_weapon(member))


func member_attack_range(member: Dictionary) -> int:
	var range_override := int(member.get("range_override", 0))
	if range_override > 0:
		return range_override
	if member_weapon(member) == "":
		return 1
	var weapon_data := member_weapon_data(member)
	return maxi(1, int(weapon_data.get("range", member.get("attack_range", 1))))


## Total bonus for a stat from every equipped item, including the weapon.
func member_equipment_bonus(member: Dictionary, stat: String) -> int:
	var total := 0
	var equipped := member_equipped(member)
	for slot in GameConstants.EQUIPMENT_SLOTS:
		var item_id := str(equipped.get(slot, ""))
		if item_id == "":
			continue
		total += int(Global.get_item_data(item_id).get(stat, 0))
	return total


func can_equip_member_item(member_id: String, item_id: String) -> bool:
	if get_member(member_id).is_empty():
		return false
	if not Global.inventory.has_item(item_id):
		return false
	var slot := str(Global.get_item_data(item_id).get("slot", ""))
	return slot in GameConstants.EQUIPMENT_SLOTS


## Equip an item from the shared bag onto a companion. Any item already in the
## slot goes back into the bag.
func equip_member_item(member_id: String, item_id: String) -> bool:
	var member := get_member(member_id)
	if member.is_empty() or not can_equip_member_item(member_id, item_id):
		return false
	var slot := str(Global.get_item_data(item_id).get("slot", ""))
	var equipped := member_equipped(member)
	var previous := str(equipped.get(slot, ""))
	if previous != "":
		Global.inventory.add_item(previous, 1)
	Global.inventory.remove_item(item_id, 1)
	equipped[slot] = item_id
	member["equipped"] = equipped
	var assigned: Array = member.get("player_equipped", [])
	if not slot in assigned:
		assigned.append(slot)
	member["player_equipped"] = assigned
	_sync_member_weapon(member)
	party_changed.emit()
	return true


## Take a worn item off a companion and return it to the shared bag.
func unequip_member_item(member_id: String, slot: String) -> bool:
	if not slot in GameConstants.EQUIPMENT_SLOTS:
		return false
	var member := get_member(member_id)
	if member.is_empty():
		return false
	var equipped := member_equipped(member)
	var item_id := str(equipped.get(slot, ""))
	if item_id == "":
		return false
	Global.inventory.add_item(item_id, 1)
	equipped[slot] = ""
	member["equipped"] = equipped
	var assigned: Array = member.get("player_equipped", [])
	assigned.erase(slot)
	member["player_equipped"] = assigned
	_sync_member_weapon(member)
	party_changed.emit()
	return true


func _sync_member_weapon(member: Dictionary) -> void:
	var equipped := member_equipped(member)
	var weapon_id := str(equipped.get("weapon", ""))
	member["weapon"] = weapon_id
	member["attack_range"] = member_attack_range(member)


# --- Combat support ---

func set_member_hp(member_id: String, hp: int) -> void:
	var member := get_member(member_id)
	if member.is_empty():
		return
	member["hp"] = clampi(hp, 0, int(member.get("max_hp", 1)))
	member_hp_changed.emit(member)
	party_changed.emit()


## Called after a won battle. Fallen companions are dragged back to safety with
## one hit point, and a healer trait restores some health to the party.
func after_combat_victory() -> void:
	if members.is_empty():
		return
	var revived: Array[String] = []
	for member in members:
		if int(member.get("hp", 0)) <= 0:
			member["hp"] = 1
			revived.append(str(member.get("name", "Companion")))
	var healer := first_with_trait(TRAIT_HEALER)
	if not healer.is_empty() and int(healer.get("hp", 0)) > 0:
		for member in members:
			if int(member.get("hp", 0)) > 0:
				var amount := maxi(1, int(float(member.get("max_hp", 20)) * 0.25))
				member["hp"] = mini(int(member.get("max_hp", 1)), int(member.get("hp", 0)) + amount)
		emit_message(str(healer.get("name", "The healer")), "tends the party's wounds after the battle.")
	if not revived.is_empty():
		emit_message("Party", "%s regains consciousness after the battle." % ", ".join(revived))
	party_changed.emit()


func check_combat_warnings(enemy_list: Array) -> void:
	pending_combat_warning = ""
	var dragon_found := false
	for enemy_id in enemy_list:
		var id := str(enemy_id).to_lower()
		if "dragon" in id or "drake" in id or "wyrm" in id or "wyvern" in id:
			dragon_found = true
			break
	if not dragon_found:
		return
	var spotter := first_with_trait(TRAIT_DRAGON_SENSE)
	if spotter.is_empty():
		return
	pending_combat_warning = "%s: %s" % [
		str(spotter.get("name", "Companion")),
		_warning_text(spotter, "dragon")
	]


# --- Field warnings and reminders ---

func check_field_warnings(tile_type: String, scene_path: String) -> void:
	if members.is_empty() or "settlement" in scene_path:
		return
	for member in members:
		var kind := ""
		if has_trait(member, TRAIT_DRAGON_SENSE) and tile_type in ["7", "8"]:
			kind = "mountains"
		elif has_trait(member, TRAIT_SCOUT) and "dungeon" in scene_path:
			kind = "dungeons"
		if kind == "":
			continue
		var key := "%s:%s" % [str(member.get("id", "")), kind]
		var now := Time.get_ticks_msec()
		if now - int(_last_warning_ms.get(key, -WARNING_COOLDOWN_MS)) < WARNING_COOLDOWN_MS:
			continue
		_last_warning_ms[key] = now
		emit_message(str(member.get("name", "Companion")), _warning_text(member, kind))
		return


func is_reminder_on_cooldown() -> bool:
	return Time.get_ticks_msec() - _last_reminder_ms < REMINDER_COOLDOWN_MS


func remind(scene_path: String = "", tile_type: String = "") -> String:
	var now := Time.get_ticks_msec()
	if is_reminder_on_cooldown():
		return ""
	var speaker := first_with_trait(TRAIT_QUEST_REMINDER)
	if speaker.is_empty():
		return ""
	var text := _choose_reminder(speaker, scene_path, tile_type)
	if text == "":
		return ""
	_last_reminder_ms = now
	emit_message(str(speaker.get("name", "Companion")), text)
	return text


func _choose_reminder(member: Dictionary, scene_path: String, _tile_type: String) -> String:
	var data: Dictionary = member.get("data", {})
	var reminders = data.get("REMINDERS", {})
	if reminders is Dictionary and not reminders.is_empty():
		for flag in quest_flags.keys():
			if reminders.has(flag):
				return str(reminders[flag])
		if reminders.has("default"):
			return str(reminders["default"])
	# Generic guidance when the companion has no authored reminder for this
	# place. Keeping it scene-aware makes the feature useful from the start.
	if "hut_alvo" in scene_path:
		return "Alvo said to take what we need from the chest, then head north to Valewind."
	if "overworld" in scene_path:
		return "Valewind lies to the north and Eldoria to the east. We should choose a road."
	if "valewind" in scene_path:
		return "We should speak with the villagers. Someone here must know what troubles the isle."
	if "eldoria" in scene_path:
		return "Lady Answyn holds Eldor Keep. If anyone can set us on a path, it is her."
	if "maplegrove" in scene_path:
		if _flag_true(quest_flags.get("maplegrove_rite", false)):
			return "The four stones are awake and the bramble gate stands open. The hidden grove is ours to search."
		return "The druids of Maplegrove keep the old lore. Elder Rowan would know the rite of the four stones."
	if "brightwatch" in scene_path:
		return "Brightwatch guards more than books — someone there may know the next step."
	if "dungeon" in scene_path:
		return "We came here for a reason. Search the deeper halls and do not leave empty-handed."
	return "We should press on. Every road teaches us something."


func _warning_text(member: Dictionary, kind: String) -> String:
	var data: Dictionary = member.get("data", {})
	var warnings = data.get("WARNINGS", {})
	if warnings is Dictionary and warnings.has(kind):
		return str(warnings[kind])
	match kind:
		"mountains":
			return "Keep low and watch the sky. Dragons ride the mountain winds."
		"dungeons":
			return "These halls are too quiet. I do not like the smell of the air."
		"dragon":
			return "Dragon-sign. I would know those marks anywhere."
		_:
			return "Something is not right here. Stay sharp."


# --- Conversation support ---

## Lines a companion adds after the NPC's answer.
func get_dialog_chime_ins(question: String, npc_data: Dictionary, scene_path: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if members.is_empty() or question.strip_edges() == "":
		return out
	var upper := question.to_upper()
	for member in members:
		var data: Dictionary = member.get("data", {})
		var chimes = data.get("CHIME_INS", {})
		var handled := false
		if chimes is Dictionary:
			for keyword in chimes:
				var key := str(keyword).to_upper().strip_edges()
				if key != "" and key in upper:
					out.append({
						"name": str(member.get("name", "Companion")),
						"text": str(chimes[keyword]),
					})
					handled = true
					break
		if handled:
			if out.size() >= 2:
				break
			continue
		if has_trait(member, TRAIT_DRAGON_SENSE) and ("DRAGON" in upper or "dragon" in str(npc_data).to_lower()):
			out.append({
				"name": str(member.get("name", "Companion")),
				"text": _warning_text(member, "dragon"),
			})
		elif has_trait(member, TRAIT_QUEST_REMINDER) and upper in ["QUEST", "NEXT", "TASK", "GOAL", "DESTINY"]:
			out.append({
				"name": str(member.get("name", "Companion")),
				"text": _choose_reminder(member, scene_path, ""),
			})
		elif has_trait(member, TRAIT_LORE) and upper in ["MAGIC", "SPELL", "GODS", "ORIGIN", "HISTORY"]:
			var lore := str(data.get("LORE", ""))
			if lore != "":
				out.append({"name": str(member.get("name", "Companion")), "text": lore})
		if out.size() >= 2:
			break
	return out


## A single line when a conversation opens (used sparingly).
func get_intro_chime(npc_data: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if members.is_empty():
		return out
	var npc_text := str(npc_data).to_lower()
	for member in members:
		var data: Dictionary = member.get("data", {})
		var intro := str(data.get("INTRO_CHIME", ""))
		if intro != "":
			out.append({"name": str(member.get("name", "Companion")), "text": intro})
		elif has_trait(member, TRAIT_DRAGON_SENSE) and "dragon" in npc_text:
			out.append({
				"name": str(member.get("name", "Companion")),
				"text": _warning_text(member, "dragon"),
			})
		if out.size() >= 1:
			break
	return out


# --- Quests ---

func set_quest_flag(flag: String, value = true) -> void:
	quest_flags[flag] = value


func get_quest_flag(flag: String, fallback = false):
	return quest_flags.get(flag, fallback)


func clear_quest_flag(flag: String) -> void:
	quest_flags.erase(flag)


# --- Helpers ---

func has_trait(member: Dictionary, trait_name: String) -> bool:
	var traits = member.get("traits", [])
	return trait_name in traits


func first_with_trait(trait_name: String) -> Dictionary:
	for member in members:
		if has_trait(member, trait_name):
			return member
	return {}


func describe_traits(member: Dictionary) -> String:
	var traits = member.get("traits", [])
	var labels: Array[String] = []
	for trait_name in traits:
		var key := str(trait_name)
		labels.append(str(TRAIT_LABELS.get(key, key.replace("_", " ").capitalize())))
	return ", ".join(labels)


func _append_traits(out: Array[String], value) -> void:
	if value is String:
		for part in value.split(",", false):
			_add_trait(out, part)
	elif value is Array:
		for part in value:
			_add_trait(out, part)


func _add_trait(out: Array[String], raw) -> void:
	var trait_id := str(raw).strip_edges().to_lower().replace(" ", "_")
	if trait_id != "" and not out.has(trait_id):
		out.append(trait_id)


func _flag_true(value) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return int(value) != 0
	if value is String:
		return value.strip_edges().to_lower() in ["true", "yes", "1", "y", "on"]
	return false


func _to_int(value, fallback: int) -> int:
	if value is int:
		return value
	if value is float:
		return int(value)
	if value is String and value.strip_edges().is_valid_int():
		return int(value.strip_edges())
	return fallback


# --- Save / load ---

func to_dict() -> Dictionary:
	return {
		"members": members.duplicate(true),
		"quest_flags": quest_flags.duplicate(true),
		"departed_members": _departed_members.duplicate(true),
	}


func from_dict(data: Dictionary) -> void:
	members.clear()
	var raw_members = data.get("members", [])
	if raw_members is Array:
		for entry in raw_members:
			if entry is Dictionary and entry.has("id"):
				var member: Dictionary = entry.duplicate(true)
				if not (member.get("data") is Dictionary):
					member["data"] = {}
				if not (member.get("traits") is Array):
					member["traits"] = []
				# Older saves had no companion loadouts. Seed the weapon slot
				# from the legacy WEAPON field so their gear is not lost.
				var equipped := member_equipped(member)
				if str(equipped.get("weapon", "")) == "":
					var legacy_weapon := str(member.get("weapon", ""))
					if str(Global.get_item_data(legacy_weapon).get("slot", "")) == "weapon":
						equipped["weapon"] = legacy_weapon
				member["equipped"] = equipped
				_migrate_member_fields(member)
				_sync_member_weapon(member)
				members.append(member)
	quest_flags = {}
	var raw_flags = data.get("quest_flags", {})
	if raw_flags is Dictionary:
		quest_flags = raw_flags.duplicate(true)
	_departed_members = {}
	var raw_departed = data.get("departed_members", {})
	if raw_departed is Dictionary:
		for key in raw_departed:
			if raw_departed[key] is Dictionary:
				_departed_members[str(key)] = raw_departed[key].duplicate(true)
	pending_combat_warning = ""
	party_changed.emit()


## Older saves have no player_equipped or range_override fields. Infer the
## former from the NPC's authored WEAPON and the latter from its RANGE.
func _migrate_member_fields(member: Dictionary) -> void:
	if not (member.get("player_equipped") is Array):
		var assigned: Array = []
		var data: Dictionary = member.get("data", {}) if member.get("data") is Dictionary else {}
		var innate_weapon := str(data.get("WEAPON", ""))
		var equipped := member_equipped(member)
		for slot in GameConstants.EQUIPMENT_SLOTS:
			var item_id := str(equipped.get(slot, ""))
			if item_id == "":
				continue
			if slot == "weapon" and item_id == innate_weapon:
				continue
			assigned.append(slot)
		member["player_equipped"] = assigned
	if not member.has("range_override"):
		var data2: Dictionary = member.get("data", {}) if member.get("data") is Dictionary else {}
		member["range_override"] = _to_int(data2.get("RANGE", 0), 0)


func reset() -> void:
	members.clear()
	quest_flags.clear()
	_departed_members.clear()
	pending_combat_warning = ""
	_last_warning_ms.clear()
	_last_reminder_ms = -REMINDER_COOLDOWN_MS
	party_changed.emit()


func emit_message(speaker: String, text: String) -> void:
	message_emitted.emit(speaker, text)

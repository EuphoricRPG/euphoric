# Britannian magic: eight circles, reagents, words of power, and ritual preparation.
#
# The spell list and reagent requirements follow Ultima V. Euphoric adds an
# ordered preparation ritual: every spell has a sequence of steps (focus,
# grind, boil, bind, chant, seal...) that must be performed in the right order.
# Reagents are consumed as the ritual advances; a mistake spoils the mixture.
extends Node

signal prepared_changed
signal known_changed
signal magic_changed

const SPELL_PATH := "res://data/spells.json"
const REGEN_SECONDS := 10.0
# Field effects that still need real world interactions. Reject them before
# cast() spends a prepared charge and MP on a message-only result.
const UNIMPLEMENTED_EFFECTS := ["unlock", "lock", "wind", "gate", "descend", "ascend"]

var spell_db: Dictionary = {}
var spells: Dictionary = {}
var circle_names: Dictionary = {}
var ritual_step_defs: Dictionary = {}

var known_spells: Array[String] = []
# spell_id -> number of prepared charges
var prepared: Dictionary = {}
var initialized: bool = false

var _regen_accum: float = 0.0

func _ready() -> void:
	load_spell_db()
	ensure_starting_state()
	set_process(true)

func _process(delta: float) -> void:
	if not initialized:
		return
	if Global.stats.current_mp >= Global.stats.max_mp:
		_regen_accum = 0.0
		return
	_regen_accum += delta
	if _regen_accum >= REGEN_SECONDS:
		_regen_accum -= REGEN_SECONDS
		Global.stats.current_mp = mini(Global.stats.max_mp, Global.stats.current_mp + 1)
		magic_changed.emit()

func load_spell_db() -> void:
	var file := FileAccess.open(SPELL_PATH, FileAccess.READ)
	if file == null:
		push_error("Magic: could not open %s" % SPELL_PATH)
		return
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		push_error("Magic: %s is not a JSON object" % SPELL_PATH)
		return
	spell_db = parsed
	spells = spell_db.get("spells", {})
	circle_names = spell_db.get("circle_names", {})
	ritual_step_defs = spell_db.get("ritual_steps", {})

func ensure_starting_state() -> void:
	if initialized:
		return
	initialized = true
	if known_spells.is_empty():
		refresh_known_for_stats()
	if prepared.is_empty():
		prepared = {}
	# Directly running a scene still needs a usable satchel.
	if not _has_any_reagent():
		grant_starting_reagents()

func reset_for_new_game() -> void:
	initialized = true
	known_spells.clear()
	prepared.clear()
	_regen_accum = 0.0
	grant_starting_reagents()
	refresh_known_for_stats()
	prepared_changed.emit()
	known_changed.emit()
	magic_changed.emit()

func grant_starting_reagents() -> void:
	var kit := {
		"garlic": 4,
		"ginseng": 4,
		"spider_silk": 3,
		"sulfurous_ash": 3,
		"black_pearl": 2,
		"blood_moss": 2,
		"nightshade": 1,
		"mandrake_root": 1,
	}
	for item_id in kit:
		Global.inventory.add_item(item_id, kit[item_id])

func _has_any_reagent() -> bool:
	for item_id in ["garlic", "ginseng", "spider_silk", "sulfurous_ash", "black_pearl", "blood_moss", "nightshade", "mandrake_root"]:
		if Global.inventory.has_item(item_id, 1):
			return true
	return false

# --- Circles and spells ---

func max_circle() -> int:
	# Magical aptitude comes from intelligence and wisdom; level grants a late
	# bump for characters who keep adventuring.
	var aptitude := Global.stats.int_base + Global.stats.wis_base
	var circle := 1 + int((aptitude - 16) / 4.0) + int(Global.stats.level / 4)
	return clampi(circle, 1, 8)

func can_access_circle(circle: int) -> bool:
	return circle <= max_circle()

func refresh_known_for_stats() -> void:
	for spell_id in spells:
		var spell: Dictionary = spells[spell_id]
		if int(spell.get("circle", 8)) <= max_circle():
			learn_spell(spell_id, false)
	known_changed.emit()

func learn_spell(spell_id: String, emit_signal: bool = true) -> bool:
	if not spells.has(spell_id):
		return false
	if spell_id in known_spells:
		return false
	known_spells.append(spell_id)
	if emit_signal:
		known_changed.emit()
	return true

func knows_spell(spell_id: String) -> bool:
	return spell_id in known_spells

func get_spell(spell_id: String) -> Dictionary:
	return spells.get(spell_id, {})

func get_spells_for_circle(circle: int) -> Array:
	var out: Array = []
	for spell_id in spells:
		if int(spells[spell_id].get("circle", 0)) == circle:
			out.append(spell_id)
	return out

func get_known_spell_ids() -> Array[String]:
	var out: Array[String] = []
	for circle in range(1, 9):
		var ids: Array = get_spells_for_circle(circle)
		ids.sort_custom(func(a, b): return str(spells[a].get("name", a)) < str(spells[b].get("name", b)))
		for spell_id in ids:
			if knows_spell(spell_id):
				out.append(spell_id)
	return out

func get_circle_name(circle: int) -> String:
	return str(circle_names.get(str(circle), "Circle %d" % circle))

# --- Reagents ---

func get_reagent_name(reagent_id: String) -> String:
	return Global.get_item_name(reagent_id)

func reagent_requirements(spell: Dictionary) -> Dictionary:
	var reqs: Dictionary = {}
	for step in spell.get("ritual", []):
		var split := _split_step(str(step))
		if split.reagent != "":
			reqs[split.reagent] = int(reqs.get(split.reagent, 0)) + 1
	return reqs

func has_reagents_for(spell_id: String) -> bool:
	var spell := get_spell(spell_id)
	if spell.is_empty():
		return false
	var reqs := reagent_requirements(spell)
	for reagent_id in reqs:
		if not Global.inventory.has_item(reagent_id, reqs[reagent_id]):
			return false
	return true

func missing_reagents(spell_id: String) -> Array[String]:
	var missing: Array[String] = []
	var spell := get_spell(spell_id)
	var reqs := reagent_requirements(spell)
	for reagent_id in reqs:
		var needed := int(reqs[reagent_id])
		var have := int(Global.inventory.items.get(reagent_id, 0))
		if have < needed:
			missing.append("%s x%d" % [get_reagent_name(reagent_id), needed - have])
	return missing

func _split_step(raw: String) -> Dictionary:
	if ":" in raw:
		var bits := raw.split(":", true, 1)
		return {"action": bits[0], "reagent": bits[1]}
	return {"action": raw, "reagent": ""}

func _step_label(raw: String, spell: Dictionary) -> String:
	var split := _split_step(raw)
	if split.reagent != "":
		var item := Global.get_item_data(split.reagent)
		var verb := str(item.get("ritual_verb", split.action.capitalize()))
		var target := str(item.get("ritual_text", get_reagent_name(split.reagent)))
		return "%s %s" % [verb, target]
	match split.action:
		"chant":
			return "Speak the words: %s" % str(spell.get("words", ""))
		"seal":
			return "Seal the mixture in its vial"
		"focus":
			return "Center yourself in silence"
		_:
			return split.action.capitalize()

func build_ritual_steps(spell_id: String) -> Array:
	var spell := get_spell(spell_id)
	var out: Array = []
	var i := 0
	for raw in spell.get("ritual", []):
		i += 1
		var split := _split_step(str(raw))
		out.append({
			"id": str(raw),
			"action": split.action,
			"reagent": split.reagent,
			"label": _step_label(str(raw), spell),
			"number": i,
		})
	return out

# --- Prepared charges ---

func prepared_count() -> int:
	var total := 0
	for spell_id in prepared:
		total += int(prepared[spell_id])
	return total

func prepared_for(spell_id: String) -> int:
	return int(prepared.get(spell_id, 0))

func capacity() -> int:
	return clampi(2 + int(Global.stats.int_base / 5) + int(Global.stats.level / 3), 2, 8)

func can_prepare(spell_id: String) -> Dictionary:
	var spell := get_spell(spell_id)
	if spell.is_empty():
		return {"ok": false, "message": "That spell is not in your book."}
	if not knows_spell(spell_id):
		return {"ok": false, "message": "You have not learned %s." % str(spell.get("name", spell_id))}
	if not can_access_circle(int(spell.get("circle", 8))):
		return {"ok": false, "message": "You cannot yet command the %s." % get_circle_name(int(spell.get("circle", 8)))}
	if prepared_count() >= capacity():
		return {"ok": false, "message": "Your satchel is full (%d prepared)." % capacity()}
	var missing := missing_reagents(spell_id)
	if not missing.is_empty():
		return {"ok": false, "message": "Missing reagents: %s." % ", ".join(missing)}
	return {"ok": true, "message": ""}

# --- Ritual preparation ---

func start_ritual(spell_id: String) -> Dictionary:
	var check := can_prepare(spell_id)
	if not check.ok:
		return check
	var steps := build_ritual_steps(spell_id)
	if steps.is_empty():
		return {"ok": false, "message": "The ritual is unwritten."}
	var session := {
		"spell_id": spell_id,
		"index": 0,
		"steps": steps,
	}
	return {
		"ok": true,
		"session": session,
		"message": "The vessel is ready. Add the first ingredient.",
		"options": ritual_options(session),
	}

func ritual_options(session: Dictionary) -> Array:
	if session.is_empty():
		return []
	var spell := get_spell(str(session.spell_id))
	var steps: Array = session.steps
	var index := int(session.index)
	if index >= steps.size():
		return []
	var correct := str(steps[index].id)
	var pool: Array[String] = ["focus", "chant", "seal"]
	for reagent_id in ["black_pearl", "blood_moss", "garlic", "ginseng", "mandrake_root", "nightshade", "spider_silk", "sulfurous_ash"]:
		var item := Global.get_item_data(reagent_id)
		var action := str(item.get("ritual_action", ""))
		if action != "":
			pool.append("%s:%s" % [action, reagent_id])
	var options: Array = [{"id": correct, "label": _step_label(correct, spell), "correct": true}]
	var decoys: Array[String] = []
	for raw in pool:
		if raw != correct and not (raw in decoys):
			decoys.append(raw)
	decoys.shuffle()
	var count := 0
	for raw in decoys:
		if count >= 2:
			break
		options.append({"id": raw, "label": _step_label(raw, spell), "correct": false})
		count += 1
	options.shuffle()
	return options

func advance_ritual(session: Dictionary, chosen_id: String) -> Dictionary:
	if session.is_empty():
		return {"ok": false, "message": "There is no ritual in progress."}
	var steps: Array = session.steps
	var index := int(session.index)
	if index >= steps.size():
		return {"ok": false, "done": true, "message": "The rite is already complete."}
	var expected: Dictionary = steps[index]
	if chosen_id != str(expected.id):
		# The expected ingredient is spoiled along with everything already mixed.
		if str(expected.reagent) != "":
			Global.inventory.remove_item(str(expected.reagent), 1)
		var lost := str(expected.reagent)
		var extra := ""
		if lost != "":
			extra = " The waiting %s is ruined." % get_reagent_name(lost)
		return {
			"ok": false,
			"failed": true,
			"message": "Wrong step — the mixture curdles and is lost.%s" % extra,
		}

	# Correct step: consume its reagent, if any.
	if str(expected.reagent) != "":
		var reagent := str(expected.reagent)
		if not Global.inventory.remove_item(reagent, 1):
			return {"ok": false, "failed": true, "message": "The %s is gone. The rite fails." % get_reagent_name(reagent)}
	session.index = index + 1
	if int(session.index) >= steps.size():
		var spell_id := str(session.spell_id)
		prepared[spell_id] = prepared_for(spell_id) + 1
		prepared_changed.emit()
		magic_changed.emit()
		return {
			"ok": true,
			"done": true,
			"message": "%s is prepared. (%d/%d satchel slots used)" % [
				str(get_spell(spell_id).get("name", spell_id)), prepared_count(), capacity()
			],
		}
	return {
		"ok": true,
		"done": false,
		"message": "The step is complete.",
		"options": ritual_options(session),
	}

func abort_ritual(session: Dictionary) -> Dictionary:
	if session.is_empty():
		return {"ok": false, "message": "There is no ritual in progress."}
	var spent := int(session.index)
	if spent == 0:
		return {"ok": true, "message": "You set the ingredients aside, untouched."}
	return {"ok": true, "message": "You discard the half-made mixture. Its reagents are lost."}

# --- Casting ---

func can_cast(spell_id: String, context: Dictionary = {}) -> Dictionary:
	var spell := get_spell(spell_id)
	if spell.is_empty():
		return {"ok": false, "message": "That spell is not in your book."}
	if not knows_spell(spell_id):
		return {"ok": false, "message": "You have not learned %s." % str(spell.get("name", spell_id))}
	if not can_access_circle(int(spell.get("circle", 8))):
		return {"ok": false, "message": "The %s is beyond you." % get_circle_name(int(spell.get("circle", 8)))}
	if prepared_for(spell_id) <= 0:
		return {"ok": false, "message": "%s is not prepared. Mix it first." % str(spell.get("name", spell_id))}
	var in_combat := bool(context.get("in_combat", false))
	if in_combat and not bool(spell.get("combat", false)):
		return {"ok": false, "message": "%s has no use in battle." % str(spell.get("name", spell_id))}
	if not in_combat and not bool(spell.get("field", false)):
		return {"ok": false, "message": "%s can only be cast in battle." % str(spell.get("name", spell_id))}
	var effect_type := str(spell.get("effect", {}).get("type", ""))
	if effect_type in UNIMPLEMENTED_EFFECTS:
		return {"ok": false, "message": "%s has nothing to act on here yet." % str(spell.get("name", spell_id))}
	var circle := int(spell.get("circle", 1))
	if Global.stats.current_mp < circle:
		return {"ok": false, "message": "Not enough magical power (%d/%d)." % [Global.stats.current_mp, circle]}
	return {"ok": true, "message": "", "cost": circle}

func cast(spell_id: String, context: Dictionary = {}) -> Dictionary:
	var check := can_cast(spell_id, context)
	if not check.ok:
		return check
	var spell := get_spell(spell_id)
	var circle := int(spell.get("circle", 1))
	prepared[spell_id] = prepared_for(spell_id) - 1
	if prepared_for(spell_id) <= 0:
		prepared.erase(spell_id)
	Global.stats.current_mp = maxi(0, Global.stats.current_mp - circle)
	var effect: Dictionary = spell.get("effect", {}).duplicate(true)
	# Intelligence raises the force of every spell that has a numeric power.
	if effect.has("power"):
		effect["power"] = int(effect["power"]) + int(Global.stats.int_base / 4)
	prepared_changed.emit()
	magic_changed.emit()
	return {
		"ok": true,
		"spell_id": spell_id,
		"spell": spell,
		"effect": effect,
		"cost": circle,
		"message": "%s is cast." % str(spell.get("name", spell_id)),
	}

func apply_field_effect(result: Dictionary) -> Dictionary:
	if not result.get("ok", false):
		return result
	var effect: Dictionary = result.get("effect", {})
	var kind := str(effect.get("type", ""))
	var power := int(effect.get("power", 0))
	var message := ""
	match kind:
		"heal":
			var before := Global.stats.current_hp
			Global.stats.current_hp = mini(Global.stats.max_hp, Global.stats.current_hp + power)
			message = "Warmth returns. You recover %d health." % (Global.stats.current_hp - before)
		"resurrect":
			var fallen := _first_fallen_companion()
			if not fallen.is_empty():
				var revived_name := str(fallen.get("name", "Your companion"))
				Party.set_member_hp(str(fallen.get("id", "")), int(fallen.get("max_hp", 1)))
				message = "%s breathes again. The rite calls them back." % revived_name
			else:
				Global.stats.current_hp = Global.stats.max_hp
				message = "The rite restores you completely. Death will have to wait."
		"cure":
			message = "The poison loosens its grip and fades from your blood."
		"awaken":
			message = "The fog clears from your thoughts. You are wide awake."
		"light", "reveal", "locate", "xray", "peer":
			var radius := maxi(6, power)
			_reveal(radius)
			message = "The spell opens your senses. The land around you is revealed."
		"protection":
			message = "A ward settles over you, ready to blunt the next blow."
		"unlock":
			message = "A lock clicks open somewhere nearby."
		"lock":
			message = "The latch binds shut with a soft, final click."
		"wind":
			message = "The wind turns at your word and fills a distant sail."
		"dispel_field":
			message = "The standing field unravels and is gone."
		"descend":
			message = "A stair opens downward — but this place has no deeper level yet."
		"ascend":
			message = "A stair opens upward — but this place has no higher level yet."
		"gate":
			message = "A gate shimmers, but no destination is fixed in your memory."
		"blink":
			message = "The world folds. You stand somewhere else."
		_:
			message = "The spell takes hold."
	Global.stats.current_mp = clampi(Global.stats.current_mp, 0, Global.stats.max_mp)
	magic_changed.emit()
	return {"ok": true, "message": message, "effect": effect}

func _first_fallen_companion() -> Dictionary:
	for member in Party.members:
		if int(member.get("hp", 0)) <= 0:
			return member
	return {}


func _reveal(radius: int) -> void:
	if FogOfWar.instance == null:
		return
	if radius >= 64:
		FogOfWar.instance.reveal_all()
	else:
		FogOfWar.instance.reveal_around_hero(radius)

# --- Persistence ---

func to_dict() -> Dictionary:
	return {
		"known": known_spells.duplicate(),
		"prepared": prepared.duplicate(),
		"initialized": initialized,
	}

func from_dict(data: Dictionary) -> void:
	var is_legacy_state := not data.has("initialized")
	prepared.clear()
	known_spells.clear()
	var known_raw = data.get("known", [])
	if known_raw is Array:
		for spell_id in known_raw:
			if spells.has(str(spell_id)):
				known_spells.append(str(spell_id))
	var prepared_raw = data.get("prepared", {})
	if prepared_raw is Dictionary:
		for spell_id in prepared_raw:
			if spells.has(str(spell_id)) and int(prepared_raw[spell_id]) > 0:
				prepared[str(spell_id)] = int(prepared_raw[spell_id])
	initialized = true
	if known_spells.is_empty():
		refresh_known_for_stats()
	# Only migrate saves that predate magic persistence. An ordinary save with
	# an empty satchel must stay empty.
	if is_legacy_state and not _has_any_reagent():
		grant_starting_reagents()
	prepared_changed.emit()
	known_changed.emit()
	magic_changed.emit()

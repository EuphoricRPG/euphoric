extends Node
# Headless regression test for the magic system. Run with:
#   godot --headless --path . res://test/magic_test.tscn

var failures := 0
var checks := 0

func _ready() -> void:
	await get_tree().process_frame
	await _run()
	print("MAGIC TEST: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)
	else:
		print("ok - " + label)

func prepare_correct(spell_id: String) -> Dictionary:
	var result: Dictionary = Magic.start_ritual(spell_id)
	check(bool(result.get("ok", false)), "start ritual " + spell_id)
	if not result.get("ok", false):
		return result
	var session: Dictionary = result.session
	while true:
		var steps: Array = session.steps
		var index := int(session.index)
		if index >= steps.size():
			break
		var expected := str(steps[index].id)
		var step_result: Dictionary = Magic.advance_ritual(session, expected)
		check(bool(step_result.get("ok", false)), "ritual step %d of %s" % [index + 1, spell_id])
		if bool(step_result.get("done", false)):
			return step_result
	return {}

func _run() -> void:
	check(Magic.spells.size() == 45, "45 spells loaded")
	check(Magic.circle_names.size() == 8, "eight circles named")
	for circle in range(1, 9):
		check(Magic.get_spells_for_circle(circle).size() > 0, "circle %d has spells" % circle)

	Magic.reset_for_new_game()
	Global.stats.current_hp = 1
	Global.stats.current_mp = Global.stats.max_mp
	check(Magic.known_spells.size() >= 5, "starting spellbook has spells")
	check(Magic.knows_spell("mani"), "knows Mani")
	check(Magic.max_circle() >= 1, "magic circle available")
	check(Magic.capacity() >= 2, "satchel has capacity")

	# Every ritual references real reagents and ends with chant + seal.
	for spell_id in Magic.spells:
		var spell: Dictionary = Magic.get_spell(spell_id)
		if not bool(spell.get("field", false)) and not bool(spell.get("combat", false)):
			check(false, "%s has a casting context" % spell_id)
		var steps: Array = Magic.build_ritual_steps(spell_id)
		check(steps.size() >= 3, "%s ritual has steps" % spell_id)
		check(str(steps[steps.size() - 2].id) == "chant", "%s chants before sealing" % spell_id)
		check(str(steps[steps.size() - 1].id) == "seal", "%s seals last" % spell_id)
		for step in steps:
			if str(step.reagent) != "":
				check(Global.get_item_data(str(step.reagent)).has("name"), "%s reagent exists" % step.reagent)

	# Correct-order preparation consumes reagents and yields a charge.
	var ginseng_before := int(Global.inventory.items.get("ginseng", 0))
	var silk_before := int(Global.inventory.items.get("spider_silk", 0))
	var prep: Dictionary = prepare_correct("mani")
	check(bool(prep.get("done", false)), "Mani prepared")
	check(Magic.prepared_for("mani") == 1, "Mani charge stored")
	check(int(Global.inventory.items.get("ginseng", 0)) == ginseng_before - 1, "ginseng consumed")
	check(int(Global.inventory.items.get("spider_silk", 0)) == silk_before - 1, "spider silk consumed")

	# Wrong order spoils the mixture and does not create a charge.
	var wrong_result: Dictionary = Magic.start_ritual("grav_por")
	check(bool(wrong_result.get("ok", false)), "start Grav Por ritual")
	var wrong_session: Dictionary = wrong_result.session
	var expected_id := str(wrong_session.steps[0].id)
	var wrong_id := "seal" if expected_id != "seal" else "focus"
	var failed: Dictionary = Magic.advance_ritual(wrong_session, wrong_id)
	check(bool(failed.get("failed", false)), "wrong ritual step fails")
	check(Magic.prepared_for("grav_por") == 0, "failed ritual creates no charge")

	# Casting a prepared field spell spends the charge and MP, and heals.
	var mp_before := Global.stats.current_mp
	var cast_result: Dictionary = Magic.cast("mani", {"in_combat": false})
	check(bool(cast_result.get("ok", false)), "field cast Mani")
	var applied: Dictionary = Magic.apply_field_effect(cast_result)
	check(bool(applied.get("ok", false)), "field effect applies")
	check(Global.stats.current_hp > 1, "Mani heals")
	check(Global.stats.current_mp == mp_before - 1, "Mani spends 1 MP")
	check(Magic.prepared_for("mani") == 0, "Mani charge consumed")

	# A spell that is not prepared cannot be cast.
	var unready: Dictionary = Magic.cast("grav_por", {"in_combat": false})
	check(not bool(unready.get("ok", false)), "unprepared spell cannot be cast")

	# Save round trip preserves known spells and prepared charges.
	prepare_correct("mani")
	var snapshot: Dictionary = Magic.to_dict()
	Magic.prepared.clear()
	Magic.from_dict(snapshot)
	check(Magic.prepared_for("mani") == 1, "save round trip keeps prepared Mani")
	check(Magic.knows_spell("an_nox"), "save round trip keeps known spells")

	# Loading an ordinary save must not replenish an empty reagent satchel.
	var saved_items: Dictionary = Global.inventory.items.duplicate(true)
	Global.inventory.items.clear()
	Magic.from_dict(Magic.to_dict())
	check(Global.inventory.items.is_empty(), "save load preserves an empty reagent satchel")
	Global.inventory.items = saved_items

	# UI construction and open/close should not crash.
	var ui := SpellbookUI.new()
	add_child(ui)
	ui.open("field")
	check(ui.is_open(), "spellbook opens")
	# Drive the panel's ritual flow directly to cover rendering and step selection.
	var mani_index := -1
	for i in range(ui.entries.size()):
		if str(ui.entries[i]) == "mani":
			mani_index = i
			break
	check(mani_index >= 0, "Mani appears in the spellbook list")
	if mani_index >= 0:
		ui.selected = mani_index
		ui._begin_ritual()
		check(ui.state == "ritual", "spellbook enters ritual state")
		var guard := 0
		while ui.state == "ritual" and guard < 12:
			guard += 1
			var steps: Array = ui.session.steps
			var index := int(ui.session.index)
			if index >= steps.size():
				break
			var expected := str(steps[index].id)
			var option_index := -1
			for i in range(ui.entries.size()):
				if str(ui.entries[i].get("id", "")) == expected:
					option_index = i
					break
			check(option_index >= 0, "current ritual step is offered")
			if option_index < 0:
				break
			ui.selected = option_index
			ui._perform_step()
		check(ui.state == "spells", "ritual returns to spell list")
	ui.close()
	check(not ui.is_open(), "spellbook closes")
	ui.queue_free()

	# Prepare a battle spell, then verify a cast through the combat system.
	prepare_correct("grav_por")
	check(Magic.prepared_for("grav_por") == 1, "Grav Por prepared for combat")

	# Combat scene starts with the spellbook attached.
	var combat_scene = load("res://scenes/combat.tscn")
	check(combat_scene != null, "combat scene loads")
	if combat_scene:
		var combat_root = combat_scene.instantiate()
		add_child(combat_root)
		await get_tree().process_frame
		var combat = combat_root.get_node_or_null("CombatSystem")
		check(combat != null, "combat system node exists")
		if combat == null:
			combat_root.queue_free()
			return
		check(combat.spellbook_ui != null, "combat has spellbook UI")
		combat.spellbook_ui.open("combat")
		check(combat.spellbook_ui.is_open(), "combat spellbook opens")
		combat.spellbook_ui.close()
		check(not combat.spellbook_ui.is_open(), "combat spellbook closes")
		check(combat.player_units.size() == 1, "combat spawns hero")
		check(combat.player_units[0].is_hero, "hero unit is marked")
		if combat.enemies.size() > 0:
			var enemy = combat.enemies[0]
			var hp_before: int = enemy.current_hp
			combat.current_unit = combat.player_units[0]
			combat.current_state = CombatSystem.CombatState.WAITING_FOR_ACTION
			combat.attack_cursor_position = enemy.grid_pos
			combat.cast_spell("grav_por", enemy.grid_pos)
			# The cast resolves before its animation await. Capture the result
			# now; a lethal hit queue-frees the enemy before the next frame.
			var hp_after_cast: int = enemy.current_hp if is_instance_valid(enemy) else 0
			await get_tree().process_frame
			check(hp_after_cast < hp_before, "combat spell damages an enemy")
			check(Magic.prepared_for("grav_por") == 0, "combat cast consumes the charge")
		await get_tree().create_timer(1.5).timeout
		combat_root.queue_free()
		await get_tree().process_frame

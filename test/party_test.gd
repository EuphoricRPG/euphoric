extends Node
# Headless regression test for the party system. Run with:
#   godot --headless --path . res://test/party_test.tscn

var failures := 0
var checks := 0
var messages: Array[String] = []

func _ready() -> void:
	await get_tree().process_frame
	await _run()
	print("PARTY TEST: %d checks, %d failures" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("FAIL: " + label)
	else:
		print("ok - " + label)

func _on_party_message(speaker: String, text: String) -> void:
	messages.append("%s: %s" % [speaker, text])

func _find_npc(village: String, clean_name: String) -> Dictionary:
	if not DialogManager.npc_data.has(village):
		return {}
	for npc in DialogManager.npc_data[village]:
		if str(npc.get("CLEAN_NAME", "")) == clean_name:
			return npc
	return {}

func _run() -> void:
	Party.message_emitted.connect(_on_party_message)
	Party.reset()
	check(Party.members.is_empty(), "party starts alone")
	check(Party.MAX_PARTY_SIZE == 4, "party size constant is exposed")
	check(Party.MAX_COMPANIONS == 3, "companion limit is party size minus hero")

	var rusk := _find_npc("valewind", "Rusk")
	var thom := _find_npc("valewind", "Thom")
	var jorin := _find_npc("valewind", "Brother Jorin")
	var alvo := _find_npc("AlvoHutStart", "Alvo")
	check(not rusk.is_empty(), "Rusk exists in NPC data")
	check(not thom.is_empty(), "Thom exists in NPC data")
	check(not jorin.is_empty(), "Brother Jorin exists in NPC data")
	check(Party.is_joinable(rusk), "Rusk is flagged JOINABLE")
	check(not Party.is_joinable(alvo), "Alvo is not joinable")

	var result: Dictionary = Party.join_npc(rusk, "valewind")
	check(bool(result.get("ok", false)), "Rusk joins the party")
	check(Party.members.size() == 1, "party has one companion")
	check(Party.has_member_from("valewind", rusk), "party knows Rusk's home village")
	var rusk_member: Dictionary = Party.members[0]
	check(str(rusk_member.get("name", "")) == "Rusk", "companion name is Rusk")
	check(str(rusk_member.get("sprite_path", "")).ends_with("ranger.png"), "companion keeps ranger sprite")
	check(Party.has_trait(rusk_member, "dragon_sense"), "Rusk has dragon-sense")
	check(not Party.can_join(rusk, "valewind"), "Rusk cannot join twice")

	# Companion loadouts draw from the shared party bag.
	var rusk_id := str(rusk_member.get("id", ""))
	Global.inventory.add_item("silver_sword", 1)
	check(Party.can_equip_member_item(rusk_id, "silver_sword"), "Rusk can equip a sword from the bag")
	check(Party.equip_member_item(rusk_id, "silver_sword"), "equipping moves the sword to Rusk")
	check(not Global.inventory.has_item("silver_sword"), "equipped gear leaves the shared bag")
	check(Party.member_weapon(rusk_member) == "silver_sword", "Rusk wields the equipped sword")
	check(Party.member_attack_range(rusk_member) == 1, "equipped sword sets Rusk's attack range")
	check(Party.unequip_member_item(rusk_id, "weapon"), "Rusk can unequip the sword")
	check(Global.inventory.has_item("silver_sword"), "unequipped gear returns to the shared bag")
	check(Party.member_weapon(rusk_member) == "", "Rusk is unarmed without a weapon")
	check(Party.member_attack_range(rusk_member) == 1, "unarmed Rusk has melee reach")
	check(Party.equip_member_item(rusk_id, "silver_sword"), "Rusk can re-equip the sword")

	# Dragon warnings and conversation chime-ins.
	Party.check_combat_warnings(["dragon"])
	check("Rusk" in Party.pending_combat_warning, "dragon encounter triggers Rusk warning")
	Party.pending_combat_warning = ""
	Party.check_field_warnings("7", "res://scenes/overworld/overworld.tscn")
	check(not messages.is_empty(), "mountain travel triggers a field warning")
	var chimes: Array = Party.get_dialog_chime_ins("What do you know of DRAGONS?", {}, "")
	check(not chimes.is_empty(), "Rusk chimes in about dragons")
	check("dragon" in str(chimes[0].get("text", "")).to_lower(), "dragon chime is about dragons")

	# Quest reminder companion.
	var thom_result: Dictionary = Party.join_npc(thom, "valewind")
	check(bool(thom_result.get("ok", false)), "Thom joins the party")
	check(Party.members.size() == 2, "party has two companions")
	check(Party.has_trait(Party.members[1], "quest_reminder"), "Thom has quest-reminder")
	Party._last_reminder_ms = -10000
	var reminder: String = Party.remind("res://scenes/overworld/overworld.tscn")
	check(reminder != "", "Thom provides a reminder")
	check("Valewind" in reminder or "Eldoria" in reminder, "overworld reminder names a destination")

	# Healer support after combat.
	var jorin_result: Dictionary = Party.join_npc(jorin, "valewind")
	check(bool(jorin_result.get("ok", false)), "Brother Jorin joins the party")
	check(Party.members.size() == 3, "party is full at three companions")
	Party.set_member_hp(str(Party.members[0].get("id", "")), 1)
	Party.after_combat_victory()
	check(int(Party.members[0].get("hp", 0)) > 1, "healer restores party health")

	# Save/load round trip.
	var snapshot: Dictionary = Party.to_dict()
	var member_count := Party.members.size()
	Party.reset()
	check(Party.members.is_empty(), "reset clears the party")
	Party.from_dict(snapshot)
	check(Party.members.size() == member_count, "save round trip keeps companions")
	check(Party.has_member_from("valewind", rusk), "save round trip keeps Rusk")
	check(Party.member_weapon(Party.members[0]) == "silver_sword", "save round trip keeps companion gear")

	# Party sheets are horizontal strips of square frames, so a 64x32 sheet
	# holds two frames and a 128x32 sheet holds four.
	var ranger_frames: SpriteFrames = LocalAnimatedSprite.build_frames(load("res://res/sprites/ranger.png"))
	check(ranger_frames.get_frame_count("default") == 2, "two-frame party sheet splits into two frames")
	var ranger_frame_size: Vector2 = ranger_frames.get_frame_texture("default", 0).get_size()
	check(ranger_frame_size == Vector2(32, 32), "party sprite frames are square")
	var mage_frames: SpriteFrames = LocalAnimatedSprite.build_frames(load("res://res/sprites/mage.png"))
	check(mage_frames.get_frame_count("default") == 4, "four-frame party sheet splits into four frames")

	# Combat spawns one unit per living companion plus the hero.
	var combat_scene = load("res://scenes/combat.tscn")
	check(combat_scene != null, "combat scene loads")
	if combat_scene:
		var combat_root = combat_scene.instantiate()
		add_child(combat_root)
		await get_tree().process_frame
		var combat = combat_root.get_node_or_null("CombatSystem")
		check(combat != null, "combat system exists")
		if combat:
			check(combat.player_units.size() == 4, "combat spawns hero and three companions")
			var party_units := 0
			var rusk_frames := 0
			var jorin_frames := 0
			for unit in combat.player_units:
				if str(unit.party_id) == "":
					continue
				party_units += 1
				var animated := unit.get_node_or_null("Sprite") as AnimatedSprite2D
				check(animated != null, "companion renders an animated sprite")
				if animated == null:
					continue
				check(animated.is_playing(), "companion sprite animation plays")
				var frame_count := animated.sprite_frames.get_frame_count("default")
				if str(unit.unit_name) == "Rusk":
					rusk_frames = frame_count
				elif str(unit.unit_name) == "Brother Jorin":
					jorin_frames = frame_count
			check(party_units == 3, "companions are tagged with party ids")
			check(rusk_frames == 2, "Rusk alternates his two ranger frames")
			check(jorin_frames == 4, "Brother Jorin alternates his four mage frames")
		combat_root.queue_free()
		await get_tree().process_frame

	# Dismissal returns player-assigned gear; re-recruiting restores only the
	# companion's own starter loadout, so no second bow appears in the bag.
	var bows_before := int(Global.inventory.items.get("bow", 0))
	Party.dismiss(rusk_id)
	check(Global.inventory.has_item("silver_sword"), "dismissal returns player-assigned gear")
	check(int(Global.inventory.items.get("bow", 0)) == bows_before, "dismissal keeps innate gear with the NPC")
	var rejoin: Dictionary = Party.join_npc(rusk, "valewind")
	check(bool(rejoin.get("ok", false)), "dismissed companion can rejoin")
	check(Party.member_weapon(Party.members.back()) == "", "rejoining does not recreate starter gear already in the bag")
	check(int(Global.inventory.items.get("bow", 0)) == bows_before, "rejoining does not duplicate the starter bow")

	Party.reset()
	check(Party.members.is_empty(), "test cleans up the party")

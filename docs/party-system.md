# The Party

Euphoric starts with a lone hero. NPCs can become companions when their entry
in `res/npcs.json` is marked joinable. Companions fight beside the hero, add
their voices to conversations, and call out what they notice on the road.

## Controls

| Key | Action |
| --- | --- |
| **P** | Open/close the party panel |
| **I** | Open/close the inventory and equipment window |
| **Up/Down** | Select a companion in the party panel, or a slot/item in the inventory |
| **Left/Right** | Choose which character receives an item (inventory tab) |
| **Enter** | Equip the selected item, or unequip the selected slot |
| **Tab / Shift+Tab** | Switch inventory tabs |
| **D** | Dismiss the selected companion |
| **R** | Ask a quest-minded companion for the next step |

The inventory window is a screen-space tabbed panel: one tab per character
(the hero is tab 1), with the shared party bag as the last tab. Gold and the
bag are shared, while each character keeps their own weapon, armor, helm,
shield, and accessory. Equipping an item on the Inventory tab removes it from
the bag and puts it on the chosen character; unequipping a character's slot
returns the item to the bag. Companion loadouts are included in saves and
their weapon damage, range, and equipment defense apply in combat.

The compact party HUD appears at the top-left whenever at least one companion
has joined. It lists the hero and each companion's HP.

## Recruiting an NPC

Add the flag to the NPC's JSON entry:

```json
{
  "CLEAN_NAME": "Rusk",
  "SPRITE": "ranger",
  "JOINABLE": true,
  "TRAITS": ["dragon_sense", "scout"],
  "WEAPON": "bow",
  "HP": 34,
  "ATTACK": 8,
  "DEFENSE": 3,
  "DEX": 12,
  "JOIN_TEXT": "Rusk shoulders his bow. \"I'll watch the skies for you.\""
}
```

In conversation, ask the NPC to **JOIN** (also accepted: `RECRUIT`, `FOLLOW`,
`ACCOMPANY`, `TRAVEL WITH`, `COME WITH`). A join hint is shown automatically
when an NPC is joinable and the party has room. The NPC disappears from the
village while they are a member and is skipped on later visits.

`PARTY: true` is accepted as a legacy alias for `JOINABLE`. `JOIN_REQUIRES`
can name a quest flag that must be set first, and `JOIN_REFUSAL` supplies the
explanation when it is not.

The company is capped at four characters total: the hero plus three
companions (`Party.MAX_PARTY_SIZE` / `Party.MAX_COMPANIONS`).

### Optional NPC fields

| Field | Purpose |
| --- | --- |
| `JOINABLE` / `PARTY` | Marks the NPC as a potential companion |
| `TRAITS` | Array of trait ids (see below) |
| `HP`, `ATTACK`, `DEFENSE`, `DEX`, `HIT`, `DODGE` | Combat stats; sensible defaults are derived from `LEVEL` |
| `WEAPON` | Item id from `data/items.json`; determines attack range |
| `RANGE` | Overrides the weapon's range |
| `LEVEL` | Used for default HP and attack values |
| `JOIN_TEXT` | Spoken line when the NPC agrees to join |
| `JOIN_REQUIRES`, `JOIN_REFUSAL` | Gate joining behind a quest flag |
| `REMINDERS` | Flag-keyed + `"default"` reminder text for `quest_reminder` |
| `WARNINGS` | Keys such as `"mountains"`, `"dungeons"`, `"dragon"` |
| `CHIME_INS` | Keyword -> line added after an NPC's dialog answer |
| `INTRO_CHIME` | A single line spoken when any conversation opens |
| `LORE` | Fallback lore line for lore-topic questions |

## Traits

Traits are the interesting part: they make each companion feel like a person
rather than a second health bar.

| Trait | Contribution |
| --- | --- |
| `dragon_sense` | Warns on hills/mountains, before dragon encounters, and on dragon topics in dialog |
| `quest_reminder` | Answers **R** and `QUEST`/`NEXT` with scene-aware or `REMINDERS` text |
| `healer` | Restores 25% max HP to living companions after a victory |
| `lore` | Chimes in on magic, gods, origin, and history questions when it has `LORE` or `CHIME_INS` |
| `scout` | Warns inside dungeons |

Field warnings are rate-limited to once per 25 seconds per companion/trait so
they do not drown out play. Companions who fall in battle are carried home at
1 HP after a victory; a healer then patches up the company.

## Conversation integration

- `dialog_system.open_dialog()` appends a join hint for joinable NPCs and may
  add one intro chime from the party.
- After each answer, `Party.get_dialog_chime_ins()` may add up to two colored
  companion lines. Custom `CHIME_INS` entries take priority over the generic
  trait responses.
- Asking a quest-minded companion about the **QUEST** or **NEXT** topic
  includes the current reminder directly in the dialog transcript.

## Combat

`CombatSystem.spawn_combat_units()` creates one controllable `CombatUnit` per
living companion, placed beside the hero. Each unit keeps its own HP, attack,
defense, hit/dodge, weapon, and range, and participates in initiative like any
other combatant. The hero is still the party's anchor: if the hero falls, the
battle is lost.

- Companion sprites are horizontal strips of square frames. Two-frame
  (`64x32`) and four-frame (`128x32`) sheets are sliced and alternated as a
  looping animation instead of being drawn as one flattened image.
- HP is written back to `Party` when a companion falls and after victory.
- Companions who fall are skipped in the next battle until revived.
- Loot, XP, and the reward flow remain shared with the hero.
- Magic still uses the hero's spellbook and MP pool, even on a companion's
  turn.

## API

`Party` (`scripts/party_manager.gd`, autoload) exposes:

```gdscript
Party.members                 # Array[Dictionary]
Party.MAX_PARTY_SIZE          # 4
Party.MAX_COMPANIONS          # 3
Party.is_joinable(npc_data)
Party.can_join(npc_data, village)
Party.join_npc(npc_data, village) -> {ok, message, member}
Party.has_member_from(village, npc_data)
Party.get_member(id)
Party.dismiss(id)
Party.has_trait(member, "dragon_sense")
Party.describe_traits(member)
Party.get_dialog_chime_ins(question, npc_data, scene_path)
Party.get_intro_chime(npc_data)
Party.check_field_warnings(tile_type, scene_path)
Party.check_combat_warnings(enemy_list)
Party.remind(scene_path, tile_type)
Party.after_combat_victory()
Party.set_member_hp(id, hp)
Party.to_dict() / Party.from_dict(data)
```

Signals: `party_changed`, `member_joined`, `member_left`,
`member_hp_changed`, and `message_emitted(speaker, text)`. The hero's party HUD
and warning banner listen to these.

Companions are plain dictionaries (not Resources), so `Global.save_game()`
persists them under the `"party"` key along with `quest_flags`.

## Testing

```sh
godot --headless --path . res://test/party_test.tscn
```

The test covers join flags, traits, warnings, reminders, healing, save/load,
and combat unit spawning.

# CLAUDE.md

## Project Overview

Euphoric is an Ultima IV-inspired 2D RPG built in **Godot 4.6** using **GDScript**. It features tile-based movement, turn-based combat, NPC dialog, fog of war, procedural island map generation, and a virtue-based character creation system.

## Tech Stack

- Engine: Godot 4.6 (Mobile renderer)
- Language: GDScript
- Art: 32x32 pixel sprites (Ultima IV-style tileset in `res/u4graphics-master/`)
- Data: JSON files in `data/` for items, enemies, zones, spells, and shops; `res/npcs.json` for NPC definitions
- CI: GitHub Actions (`barichello/godot-ci:4.6` container) builds for Windows, Linux, macOS, Android on release

## Project Structure

```
scripts/          # Core game systems (singletons, combat, dialog, inventory, etc.)
scenes/           # Scene files (.tscn) and scene-specific scripts (.gd)
  overworld/      # Overworld map and fog manager
  settlement/     # Village scenes (valewind, eldoria, hut_alvo, gemini, maplegrove)
  dungeon/        # Dungeon scenes (despair, unjust, avarice)
  char_gen/       # Character creation quiz
  menu/           # Main menu
data/             # JSON game data (items.json, enemies.json, zones.json)
docs/             # Design/architecture notes
res/              # Assets: sprites, music, sound effects, tilesets, fonts, NPC data
test/             # Test scenes
```

## Key Architecture

### Autoloads (Singletons)
- `Global` (`scripts/global.gd`) — holds `player_inventory` instance, `player_in_scene` flag, save/load orchestration
- `Party` (`scripts/party_manager.gd`) — companion roster, join flags, traits, field warnings, quest reminders, party save data
- `Magic` (`scripts/magic_system.gd`) — Britannian spell circles, reagents, ordered ritual preparation, prepared charges, casting, persistence
- `DialogManager` (`scripts/dialog_manager.gd`) — loads `res/npcs.json`, spawns NPCs in village scenes
- `Shops` (`scripts/shop_system.gd`) — loads `data/shops.json`, buys/sells stock against the shared bag and gold
- `Audio` (`scripts/audio_manager.gd`) — single music player + transient SFX players

### Core Classes
- `CharacterEntity` (`scenes/hero.gd`) — player character; tile-based grid movement, raycast collision, combat trigger, dialog system integration
- `CombatSystem` (`scripts/combat_system.gd`) — self-contained turn-based combat with initiative queue, grid movement, attack targeting, loot drops. Inner classes: `CombatUnit`, `LootChest`
- `dialog_system` (`scripts/dialog_system.gd`) — state machine (READY → DIRECTION → DIALOG) for Ultima-style "press T then direction" NPC conversations
- `npc_node` (`scripts/npc.gd`) — NPC scene node with sprite selection based on NPC data
- `PartyMember` data (plain dictionary in `Party.members`) — companion stats, sprite, traits, and raw NPC data; spawned as controllable `CombatUnit`s by `CombatSystem`
- `player_inventory` (`scripts/Inventory.gd`) — item dictionary + gold, with signals
- `SpellbookUI` (`scripts/spellbook_ui.gd`) — M-key spellbook/ritual panel for field and combat
- `ShopUI` (`scripts/shop_ui.gd`) — keyboard buy/sell window opened from shopkeeper dialog
- `Magic` (`scripts/magic_system.gd`) — spell data, circle access, ritual validation, cast results, field effects
- `GameConstants` (`scripts/game_constants.gd`) — grid size, blocked/spawn/light tiles, equipment slots
- `Audio` (`scripts/audio_manager.gd`) — `play_music`, `resume_music`, `stop_music`, `play_sfx`
- `FollowingCamera2D` (`scenes/FollowingCamera2D.gd`) — camera clamped to tilemap bounds
- `FogOfWar` (`scenes/fog_of_war.gd`) — raycasting fog with persistent revealed tiles
- `Teleporter` (`scripts/Teleporter.gd`) — scene transitions with destination node targeting; resets overworld encounters
- `EncounterManager` (`scripts/EncounterManager.gd`) — scene-local overworld gump controller; loads `zones.json` and `enemies.json`, spawns visible monsters
- `MonsterGump` (`scenes/overworld/monster_gump.gd`) — finite-lived monster sprite that wanders (neutral) or approaches the hero (evil)

### Map Generator
- `scripts/map_generator.gd` — `@tool` EditorScript that procedurally generates a 256×256 island overworld using centroid-based height maps, saves to `res://map.tscn`

## Conventions

- GDScript style: `snake_case` for variables/functions, `PascalCase` for class names and exported node types
- Tile IDs map to terrain types: 0=Ocean, 1=Water, 2=Shallow, 3=Swamp, 4=Grass, 5=Shrub, 6=Forest, 7=Hill, 8=Mountain (see `GameConstants.TILE_NAMES`)
- Blocked movement, NPC-spawn, and light-blocking tiles live in `scripts/game_constants.gd`
- NPC data keys are UPPERCASE (NAME, JOB, HEALTH, GOLD, DESCRIPTION, HOOK, SPRITE, CLEAN_NAME, LOCATION); party flags add `JOINABLE`, `TRAITS`, and optional combat/reminder fields. See `docs/party-system.md`.
- Magic: `data/spells.json` holds 45 Ultima V spells and their ordered rituals; reagents live in the `reagents` category of `data/items.json`. See `docs/magic-system.md`. Regenerate spells with `python3 tools/gen_spells.py`.
- Dialog input: player types keywords; system matches against NPC data keys and synonym maps. Joinable NPCs accept `JOIN`/`RECRUIT`/`FOLLOW`, and companions add `CHIME_INS` lines to responses.
- Shops: `data/shops.json` holds stock ids, sell rates, and whether a shop buys gear. NPCs with a `SHOP` field open the shop from dialog. See `docs/shop-system.md`.
- Grid size is 32px throughout (`GameConstants.GRID_SIZE`)

## Build & Run

- Open in Godot 4.6 editor, run main scene (menu → char gen → overworld)
- CI builds trigger on GitHub release creation
- Export presets configured for Windows, Linux, macOS, Android

## Important Notes

- Combat is triggered by pressing 'A' key in overworld; loads `scenes/combat.tscn` while the overworld scene is hidden
- Scene transitions via `Teleporter` reparent the hero and camera to the new scene
- Fog of war uses a static singleton pattern for persistence across scene changes
- The `dialog_system` consumes all input when in DIRECTION or DIALOG state
- NPC sprites are selected by substring matching on the SPRITE field in NPC JSON data
- Party HUD, party panel, and companion warning banners are CanvasLayer UI owned by the hero: P opens the party panel, R asks for a quest reminder, D dismisses the selected companion
- Overworld encounters are visible monster gumps spawned by the `MonsterGumps` node; neutral monsters wander, evil monsters approach, and leaving the overworld clears them. Alignment comes from `alignment` in `enemies.json` (falling back to `category`); see `test/monster_gumps_test.tscn`.

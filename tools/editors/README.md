# Euphoric Content Forge

Three dependency-free, browser-based editors for the game's JSON content:

| Editor | Output | What it edits |
| --- | --- | --- |
| **Weapons** | `items.json` | The full item document, with a focused form for the `weapons` category. Armor, helms, shields, accessories, and consumables are preserved. |
| **Dialog Trees** | `dialogs.json` | Branching NPC conversations with inventory, in-game time, and achievement checks on choices. |
| **Monsters** | `enemies.json` | A 98-entry bestiary with sprites, descriptions, source filters, and STR / DEX / CON stat blocks. |

No install, build, or server is required.

## Open the editors

Either open `tools/editors/index.html` directly in a browser, or serve the
repository root (fetch-free, but useful if the browser restricts local files):

```bash
python3 -m http.server 8000
# then open http://127.0.0.1:8000/tools/editors/index.html
```

Use the three tabs or press <kbd>1</kbd>, <kbd>2</kbd>, <kbd>3</kbd>. Import
reads a local JSON file; **Download** writes the document to your browser's
downloads folder. Browsers cannot write directly into `data/`, so move the
downloaded file into place yourself.

Drafts live in the page's memory. Download before closing or refreshing the tab.

The editors seed themselves from the real game JSON through
`js/seed-data.js`, regenerated with:

```bash
python3 tools/editors/scripts/sync_editor_seed.py
```

## Weapons

The editor loads the 25 current weapons and exposes:

- identifier, display name, description, price
- damage, range, optional defense bonus
- two-handed and consumable flags
- a live field-notes card showing the description and damage comparison

Exports are full `items.json` documents, not weapons-only fragments, so the
other item categories survive a round trip. Import accepts a full `items.json`
or any object with a top-level `weapons` dictionary.

Weapon schema:

```json
{
  "weapons": {
    "short_sword": {
      "name": "Short Sword",
      "description": "A quick, versatile blade for close work.",
      "damage": 12,
      "range": 1,
      "slot": "weapon",
      "price": 50,
      "two_handed": false
    }
  }
}
```

## Monsters

The bestiary combines:

- 7 original Euphoric creatures (`goblin`, `wolf`, and so on)
- 49 Ultima IV entries across Evil Creatures, Non-Evil Creatures, and Townsfolk
- 42 Ultima V entries across People, Monsters, Quest Opponents, and Lord British

That is **98 entries**, all with a description, sprite, source, and category.
U4 and U5 IDs are namespaced (`u4_nixie`, `u5_slime`) so duplicate names from
different games do not collide. The custom seven keep their original IDs for
the existing encounter tables.

The sidebar has **All / U4 / U5 / Custom** filters and searches names, IDs,
source, category, special notes, and descriptions.

Monster schema:

```json
{
  "u4_nixie": {
    "name": "Nixie",
    "description": "A capricious water sprite that sings in shallow lakes...",
    "str": 4,
    "dex": 4,
    "con": 16,
    "weapon": "bow",
    "xp": 5,
    "image": "res://res/sprites/bestiary/nixie.png",
    "source": "Ultima IV",
    "category": "Evil Creature",
    "special": "Swims, ranged"
  }
}
```

Combat values are derived consistently:

| Value | Formula |
| --- | --- |
| Max HP | `CON × 3` |
| Attack | `STR` |
| Defense | `floor(CON ÷ 3)` |
| Initiative modifier | `DEX` |

`scripts/combat_system.gd` reads these ability scores directly. It still accepts
the older explicit `hp` / `attack` / `defense` fields, so older files remain
valid.

`source`, `category`, and `special` are informational and preserved on export.
The editor shows source/category badges and the source note under the
description. Descriptions are editable; the original bestiary data is not
network-dependent.

### Bestiary conversion notes

The two source pages use different stat systems. The imported entries are
normalized to Euphoric's schema:

- **Ultima IV**: `STR` is the published average damage, `CON` is derived from the
  average of the published HP range (`round(avg HP ÷ 3)`), and `DEX` is a small
  initiative rating inferred from the creature's role. `XP` is the published
  experience value. Ranged creatures get a bow.
- **Ultima V**: `STR` is the published Strength, `DEX` is the published
  Dexterity scaled to Euphoric's smaller range (`round(DEX ÷ 5)`), and `CON` is
  `round(HP ÷ 3)`. Ranged, spitting, throwing, and magic-using creatures get a
  bow. `XP` is the published experience value.
- Entries without numeric combat stats (the U5 prisoners and Lord British's
  apparition/mirror reflection) are not imported.

The data is adapted from the [Ultima IV monster data](https://wiki.ultimacodex.com/wiki/Ultima_IV_monster_data)
and [Ultima V monster data](https://wiki.ultimacodex.com/wiki/Ultima_V_monster_data)
pages on the Ultima Codex (CC BY-SA 3.0). Descriptions are original text written
for Euphoric.

### Sprites

The sprite picker lists every PNG under `res/sprites/`, `res/char_creation/`,
and `res/u4graphics-master/` as a `res://` resource path. A custom path can also
be typed. The bestiary sprites live in `res/sprites/bestiary/`; they are
normalized 32×32 first frames taken from the public-domain U4 shapesheet and the
project's existing sprites. A few U5-only creatures use a close thematic
stand-in (for example, Sand Trap uses the rock pile) which can be replaced from
the picker.

When new sprites are added, regenerate the picker manifest:

```bash
python3 tools/editors/scripts/generate_sprite_manifest.py
```

Importing an old-format `enemies.json` converts entries to this schema:

- `STR` from `attack`
- `DEX` from `dex`
- `CON` from the larger of `hp ÷ 3` and `defense × 3`

## Dialog trees

A document contains any number of dialogs. Each tree has a start node and a
dictionary of nodes. Each node has one line of text and zero or more options.
An option with no target (`goto: null`) ends the conversation.

```json
{
  "version": 1,
  "dialogs": {
    "alvo_wreck": {
      "name": "Alvo — The Wreck",
      "npc": "alvo",
      "start": "wake",
      "nodes": {
        "wake": {
          "speaker": "Alvo",
          "text": "Easy now. You've been asleep for three days.",
          "options": [
            {
              "text": "Show him the dagger.",
              "goto": "belongings",
              "conditions": [
                { "type": "inventory", "item": "dagger", "op": ">=", "count": 1 },
                { "type": "time", "from": "20:00", "to": "05:00" },
                { "type": "achievement", "id": "visited_valewind", "state": "unlocked" }
              ]
            },
            { "text": "Goodbye.", "goto": null }
          ]
        }
      }
    }
  }
}
```

### Checks

Every check in an option's `conditions` array must pass for that option to be
shown (logical AND):

- **Inventory** — `item`, `op`, and `count`. Operators: `>=`, `>`, `==`, `<=`,
  `<`, `!=`. Item IDs come from the loaded item document but are free-form.
- **Time** — `from` and `to` in 24-hour `HH:MM`. The range wraps across midnight,
  so `22:00` to `05:00` is valid. `from` and `to` containing the same value is a
  validation warning.
- **Achievement** — `id` plus `state` (`unlocked` or `locked`). IDs are free-form
  so achievements can be added later.

Conditions use `type` as the discriminator. Each option's checks are independent
of sibling options, so one choice can require an item while another requires a
time window.

### Editor behavior

- The dialogue map is laid out automatically from the start node. Gold edges are
  conditioned choices; gray edges are unconditional.
- Select a node card to edit its speaker, line, node key, and outgoing choices.
- **Add choice** appends an option. **+** next to *Goes to* creates a node and
  retargets that option to it.
- **Set start** changes the tree root. Empty targets end the dialogue.
- A validation report flags missing targets, blank text, incomplete checks, and
  unreachable nodes. Export is blocked only by errors, not warnings.
- Import supports the new document format, a single tree, and the legacy format
  where nodes live at the top level and `start` is a node object.

### Runtime note

`data/dialogs.json` is the reference/example document produced by this editor.
The current `dialog_system.gd` still uses NPC keyword Q&A from `res/npcs.json`;
the tree document is ready for a branch-driven runtime consumer.

## Files

```
tools/editors/
├── index.html
├── css/forge.css
├── js/
│   ├── data.js                 # seed shell + achievement suggestions
│   ├── seed-data.js            # generated from data/*.json
│   ├── store.js                # shared in-memory documents
│   ├── ui.js                   # modal, toast, download/import helpers
│   ├── weapons.js
│   ├── monsters.js
│   ├── dialogs.js
│   ├── app.js                  # tab shell and shortcuts
│   └── sprite-manifest.js      # generated sprite list
└── scripts/
    ├── generate_sprite_manifest.py
    └── sync_editor_seed.py
```

The editors use only browser APIs; there are no npm dependencies or network
requests.

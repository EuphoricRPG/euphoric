# Magic — The Eight Circles

Euphoric's magic is built on **Ultima V's Britannian magic**: eight circles of
spells, eight reagents, words of power, and a spellbook. Two things are
Euphoric's own: every spell must be **prepared through an ordered ritual**
before it can be cast, and casting spends magical power (MP).

Source: [Britannian magic on the Ultima Codex](https://wiki.ultimacodex.com/wiki/Britannian_magic).

## At the table

- **M** opens the Book of Mystic Wisdom in the field or in combat.
- In the field, **Enter** starts a preparation ritual and **C** casts a
  prepared field spell. In combat, **M** then **Enter** selects a prepared
  spell; enter the target and press **Enter** again to cast.
- **Esc** closes the book or abandons a ritual in progress.
- Ready MP and the satchel total are shown in the book's header.

## Circles and aptitude

Every spell belongs to one of eight circles. The highest circle you can
learn and cast is derived from INT, WIS, and level:

```
circle = clamp(1 + floor((INT + WIS - 16) / 4) + floor(level / 4), 1, 8)
```
A newly created character with INT 10 and WIS 10 begins with access to the
first and second circles. Character creation refreshes the spellbook after
the quiz sets the final stats. Higher-circle spells are already in the data
file and can be learned through future trainers or quests via
`Magic.learn_spell(id)`.

## Reagents

| Reagent | Item id | Price | Ritual action |
| --- | --- | ---: | --- |
| Black Pearl | `black_pearl` | 40 | Grind the black pearl into fine powder |
| Blood Moss | `blood_moss` | 20 | Steep the blood moss in spring water |
| Garlic | `garlic` | 5 | Crush the garlic into a sharp paste |
| Ginseng | `ginseng` | 10 | Boil the ginseng forty times over |
| Mandrake Root | `mandrake_root` | 60 | Shave the dried mandrake root |
| Nightshade | `nightshade` | 35 | Bruise the nightshade caps |
| Spider Silk | `spider_silk` | 15 | Bind the mixture with spider silk |
| Sulfurous Ash | `sulfurous_ash` | 12 | Ignite the sulfurous ash |

Reagents are ordinary inventory items, so they appear in the inventory panel
and in combat loot. The starting satchel contains 4 garlic, 4 ginseng, 3
spider silk, 3 sulfurous ash, 2 black pearl, 2 blood moss, 1 nightshade, and
1 mandrake root. When a fallen enemy leaves no weapon or armour, its loot
chest has a 45% chance to contain a random reagent.

## The ritual

Preparation is the heart of the system. A spell's recipe is an **ordered**
list of steps. The order is not cosmetic: each step must be the one the
rite expects.

1. **Focus** (circles 4+) — center yourself in silence before touching a
   reagent.
2. **Prepare each reagent** — grind black pearl, steep blood moss, crush
   garlic, boil ginseng, shave mandrake, bruise nightshade, bind with
   spider silk, ignite sulfurous ash. The recipe decides which comes
   first, second, third.
3. **Chant the words of power.**
4. **Seal the mixture** in its vial.

The book shows the full numbered recipe on the spell's detail page. During
the ritual the left pane offers the next action plus two decoys; picking a
wrong action spoils the mixture. Reagents already added are lost, plus the
reagent that was waiting for the correct step. A completed ritual creates
one prepared charge. Satchel capacity is

```
capacity = clamp(2 + floor(INT / 5) + floor(level / 3), 2, 8)
```
and is shared across all prepared spells. Abandoning a ritual before the
first step costs nothing; abandoning it later loses what was already mixed.

### Worked example — Mani (Heal)

The recipe for Mani is:

| Step | Action |
| ---: | --- |
| 1 | Boil the ginseng forty times over |
| 2 | Bind the mixture with spider silk |
| 3 | Speak the words: Mani |
| 4 | Seal the mixture in its vial |

Doing *bind spider silk* before *boil ginseng* ruins the rite, even though
both reagents are present. That is the whole point of the ordered ritual.

## Casting

- Casting consumes one prepared charge and MP equal to the spell's circle.
- MP regenerates by 1 point every 10 seconds, up to the character's maximum.
- Combat spells can only be cast in combat; field spells only in the field.
- Intelligence adds `floor(INT / 4)` to the power of spells that have a
  numeric power (damage, healing, wards).

## Spell list

### First Circle — The Apprentice's Knot

| Spell | Words | Reagents | Effect | Context |
| --- | --- | --- | --- | --- |
| **An Nox** | An Nox | Ginseng, Garlic | Cure | field / combat |
| **An Zu** | An Zu | Ginseng, Garlic | Awaken | field / combat |
| **Grav Por** | Grav Por | Sulfurous Ash, Black Pearl | Damage: 8 dmg | combat |
| **In Lor** | In Lor | Sulfurous Ash | Light | field |
| **Mani** | Mani | Ginseng, Spider Silk | Heal 12 | field / combat |

### Second Circle — The Journeyman's Seal

| Spell | Words | Reagents | Effect | Context |
| --- | --- | --- | --- | --- |
| **An Sanct** | An Sanct | Sulfurous Ash, Blood Moss | Unlock (not yet implemented) | field |
| **An Xen Corp** | An Xen Corp | Garlic, Sulfurous Ash | Turn undead (12 dmg) | combat |
| **In Wis** | In Wis | Nightshade | Locate | field |
| **Kal Xen** | Kal Xen | Spider Silk, Mandrake Root | Summon wolf | combat |
| **Rel Hur** | Rel Hur | Sulfurous Ash, Blood Moss | Wind | field |

### Third Circle — The Adept's Pyre

| Spell | Words | Reagents | Effect | Context |
| --- | --- | --- | --- | --- |
| **In Flam Grav** | In Flam Grav | Black Pearl, Sulfurous Ash, Spider Silk | Damage: 10 dmg, radius 1 | combat |
| **In Nox Grav** | In Nox Grav | Nightshade, Spider Silk, Black Pearl | Damage: 8 dmg, radius 1, poison 3t | combat |
| **In Por** | In Por | Spider Silk, Blood Moss | Teleport | combat |
| **In Zu Grav** | In Zu Grav | Garlic, Spider Silk, Black Pearl | Sleep (3t) | combat |
| **Vas Flam** | Vas Flam | Sulfurous Ash, Black Pearl | Damage: 18 dmg, radius 1 | combat |
| **Vas Lor** | Vas Lor | Sulfurous Ash, Mandrake Root | Light | field |

### Fourth Circle — The Warden's Ring

| Spell | Words | Reagents | Effect | Context |
| --- | --- | --- | --- | --- |
| **An Grav** | An Grav | Black Pearl, Sulfurous Ash | Dispel Field | field |
| **Des Por** | Des Por | Blood Moss, Spider Silk | Descend | field |
| **In Sanct** | In Sanct | Sulfurous Ash, Garlic, Ginseng | +5 DEF (3t) | combat |
| **In Sanct Grav** | In Sanct Grav | Mandrake Root, Spider Silk, Black Pearl | +3 DEF (3t) | combat |
| **Uus Por** | Uus Por | Blood Moss, Spider Silk | Ascend | field |
| **Wis Quas** | Wis Quas | Spider Silk, Nightshade | Reveal | field |

### Fifth Circle — The Master's Hand

| Spell | Words | Reagents | Effect | Context |
| --- | --- | --- | --- | --- |
| **An Ex Por** | An Ex Por | Sulfurous Ash, Blood Moss, Garlic | Lock | field |
| **In Bry** | In Bry | Blood Moss, Spider Silk, Sulfurous Ash | Damage: 8 dmg, radius 2, poison 2t | combat |
| **In Ex Por** | In Ex Por | Sulfurous Ash, Blood Moss | Unlock (not yet implemented) | field |
| **In Zu** | In Zu | Garlic, Nightshade, Spider Silk | Sleep (3t) | combat |
| **Rel Tym** | Rel Tym | Sulfurous Ash, Mandrake Root, Blood Moss | Extra action | combat |
| **Vas Mani** | Vas Mani | Ginseng, Sulfurous Ash, Mandrake Root | Heal 30 | field / combat |

### Sixth Circle — The Magus's Eye

| Spell | Words | Reagents | Effect | Context |
| --- | --- | --- | --- | --- |
| **An Xen Ex** | An Xen Ex | Black Pearl, Nightshade, Spider Silk | Charm (3t) | combat |
| **In An** | In An | Garlic, Mandrake Root, Sulfurous Ash | Dispel enemy magic | combat |
| **In Vas Por Ylem** | In Vas Por Ylem | Blood Moss, Sulfurous Ash, Mandrake Root | Damage: 15 dmg | combat |
| **Quas An Wis** | Quas An Wis | Mandrake Root, Nightshade | Confuse (2t) | combat |
| **Wis An Ylem** | Wis An Ylem | Mandrake Root, Sulfurous Ash | Reveal | field |

### Seventh Circle — The Archmage's Crown

| Spell | Words | Reagents | Effect | Context |
| --- | --- | --- | --- | --- |
| **In Nox Hur** | In Nox Hur | Nightshade, Sulfurous Ash, Blood Moss | Damage: 12 dmg, poison 4t | combat |
| **In Quas Corp** | In Quas Corp | Nightshade, Mandrake Root, Garlic | Fear (3t) | combat |
| **In Quas Wis** | In Quas Wis | Nightshade, Mandrake Root | Reveal | field |
| **In Quas Xen** | In Quas Xen | Sulfurous Ash, Spider Silk, Blood Moss, Ginseng, Nightshade, Mandrake Root | Summon clone | combat |
| **Sanct Lor** | Sanct Lor | Mandrake Root, Nightshade, Blood Moss | Invisible (3t) | combat |
| **Xen Corp** | Xen Corp | Black Pearl, Nightshade | Instant kill | combat |

### Eighth Circle — The Word Unspoken

| Spell | Words | Reagents | Effect | Context |
| --- | --- | --- | --- | --- |
| **An Tym** | An Tym | Mandrake Root, Garlic, Blood Moss | 2 extra actions | combat |
| **In Flam Hur** | In Flam Hur | Sulfurous Ash, Blood Moss, Mandrake Root | Damage: 20 dmg | combat |
| **In Mani Corp** | In Mani Corp | Garlic, Ginseng, Spider Silk, Sulfurous Ash, Blood Moss, Mandrake Root | Full restoration | field / combat |
| **In Vas Grav Corp** | In Vas Grav Corp | Mandrake Root, Nightshade, Sulfurous Ash | Damage: 25 dmg | combat |
| **Kal Xen Corp** | Kal Xen Corp | Mandrake Root, Garlic, Blood Moss, Spider Silk | Summon daemon | combat |
| **Vas Rel Por** | Vas Rel Por | Sulfurous Ash, Black Pearl, Mandrake Root | Gate | field |

## Data files

- `data/spells.json` — circles, ritual step labels, and every spell's
  words, reagents, ordered ritual, effect, and casting contexts. Regenerate
  it with `python3 tools/gen_spells.py` after editing the generator table.
- `data/items.json` — the `reagents` category holds names, prices, and the
  ritual verb/text used to label preparation steps.

Spell schema (one entry):

```json
{
  "name": "Mani",
  "circle": 1,
  "words": "Mani",
  "reagents": [
    "ginseng",
    "spider_silk"
  ],
  "effect": {
    "type": "heal",
    "target": "self",
    "power": 12
  },
  "field": true,
  "combat": true,
  "description": "A simple healing rite. The body remembers wholeness when reminded.",
  "ritual": [
    "boil:ginseng",
    "bind:spider_silk",
    "chant",
    "seal"
  ]
}
```

## Code map

| File | Responsibility |
| --- | --- |
| `scripts/magic_system.gd` | Autoload `Magic`: spells, circles, reagents, rituals, prepared charges, casting, persistence |
| `scripts/spellbook_ui.gd` | Book/ritual panel (`M`), field and combat modes |
| `scripts/combat_system.gd` | Spell targeting, damage/healing/status effects, summons, turn hooks |
| `scenes/hero.gd` | Opens the book in the field; blocks movement/dialog while open |
| `scenes/fog_of_war.gd` | `reveal_around_hero` / `reveal_all` for Light, Locate, Reveal, X-Ray, Peer |
| `scripts/global.gd` | Saves/loads `Magic.to_dict()` with the rest of the session |
| `test/magic_test.tscn` | Headless regression test for data, rituals, casting, UI, and combat |

## Testing

```bash
godot --headless --path . res://test/magic_test.tscn
```
The test exercises 300+ checks: the 45-spell data set, every reagent
reference, correct-order preparation, wrong-order failure, charge/MP/reagent
consumption, save round trips, the panel's ritual state, and a combat cast.

## Source and licence note

The spell names, words of power, circles, and reagent associations come from
*Ultima V: Warriors of Destiny* and are documented by the Ultima Codex. The
Ultima Codex text is CC BY-SA 3.0; this document summarises the mechanic and
links back to the source rather than copying its prose. Euphoric's ritual
ordering, preparation rules, and implementations are original to this project.

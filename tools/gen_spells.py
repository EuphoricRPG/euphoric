#!/usr/bin/env python3
"""Generate data/spells.json.

The spell list and reagent requirements are based on Ultima V's Britannian
magic. The ritual ordering (what goes into the vessel first, second, third...)
is Euphoric's addition. Edit this table, not the generated JSON, when adding
or rebalancing spells.
"""
import collections
import json
import os

ACTION = {
    "black_pearl": "grind",
    "blood_moss": "steep",
    "garlic": "crush",
    "ginseng": "boil",
    "mandrake_root": "shave",
    "nightshade": "bruise",
    "spider_silk": "bind",
    "sulfurous_ash": "ignite",
}


def steps(reagents, focus=False):
    order = ["focus"] if focus else []
    order += ["%s:%s" % (ACTION[r], r) for r in reagents]
    order += ["chant", "seal"]
    return order


SPELLS = {
    # First circle
    "an_nox": dict(name="An Nox", circle=1, words="An Nox", reagents=["ginseng", "garlic"],
        effect={"type": "cure", "target": "self"}, field=True, combat=True,
        description="Draws poison from the blood and closes the wound it left behind.",
        ritual=steps(["ginseng", "garlic"])),
    "an_zu": dict(name="An Zu", circle=1, words="An Zu", reagents=["ginseng", "garlic"],
        effect={"type": "awaken", "target": "self"}, field=True, combat=True,
        description="Wakes a sleeper and shakes off enchantment that clouds the mind.",
        ritual=steps(["garlic", "ginseng"])),
    "grav_por": dict(name="Grav Por", circle=1, words="Grav Por", reagents=["sulfurous_ash", "black_pearl"],
        effect={"type": "damage", "target": "enemy", "power": 8, "range": 4}, field=False, combat=True,
        description="A bolt of concussive force. The first lesson every battle-mage learns.",
        ritual=steps(["black_pearl", "sulfurous_ash"])),
    "in_lor": dict(name="In Lor", circle=1, words="In Lor", reagents=["sulfurous_ash"],
        effect={"type": "light", "target": "self", "power": 8}, field=True, combat=False,
        description="Kindles a clean light, revealing the land around the caster.",
        ritual=steps(["sulfurous_ash"])),
    "mani": dict(name="Mani", circle=1, words="Mani", reagents=["ginseng", "spider_silk"],
        effect={"type": "heal", "target": "self", "power": 12}, field=True, combat=True,
        description="A simple healing rite. The body remembers wholeness when reminded.",
        ritual=steps(["ginseng", "spider_silk"])),
    # Second circle
    "an_sanct": dict(name="An Sanct", circle=2, words="An Sanct", reagents=["sulfurous_ash", "blood_moss"],
        effect={"type": "unlock", "target": "self"}, field=True, combat=False,
        description="Looses a mundane lock or a sealed latch. The ritual is quiet; the click is not.",
        ritual=steps(["blood_moss", "sulfurous_ash"])),
    "an_xen_corp": dict(name="An Xen Corp", circle=2, words="An Xen Corp", reagents=["garlic", "sulfurous_ash"],
        effect={"type": "turn_undead", "target": "all_enemies", "power": 12}, field=False, combat=True,
        description="Names the dead and denies them. Restless corpses recoil from the words.",
        ritual=steps(["garlic", "sulfurous_ash"])),
    "in_wis": dict(name="In Wis", circle=2, words="In Wis", reagents=["nightshade"],
        effect={"type": "locate", "target": "self", "power": 14}, field=True, combat=False,
        description="Turns the caster's senses outward. Landmarks and paths surface in the mind.",
        ritual=steps(["nightshade"])),
    "kal_xen": dict(name="Kal Xen", circle=2, words="Kal Xen", reagents=["spider_silk", "mandrake_root"],
        effect={"type": "summon", "target": "self", "summon": "wolf", "turns": 5}, field=False, combat=True,
        description="Calls a beast of the wild to fight beside the mage. It does not stay long.",
        ritual=steps(["mandrake_root", "spider_silk"])),
    "rel_hur": dict(name="Rel Hur", circle=2, words="Rel Hur", reagents=["sulfurous_ash", "blood_moss"],
        effect={"type": "wind", "target": "self"}, field=True, combat=False,
        description="Commands a favouring wind. Sailors pay dearly for this rite.",
        ritual=steps(["sulfurous_ash", "blood_moss"])),
    # Third circle
    "in_flam_grav": dict(name="In Flam Grav", circle=3, words="In Flam Grav", reagents=["black_pearl", "sulfurous_ash", "spider_silk"],
        effect={"type": "damage", "target": "enemy", "power": 10, "range": 4, "radius": 1, "element": "fire"}, field=False, combat=True,
        description="Raises a roaring wall of flame around a chosen point.",
        ritual=steps(["black_pearl", "sulfurous_ash", "spider_silk"])),
    "in_nox_grav": dict(name="In Nox Grav", circle=3, words="In Nox Grav", reagents=["nightshade", "spider_silk", "black_pearl"],
        effect={"type": "damage", "target": "enemy", "power": 8, "range": 4, "radius": 1, "poison": 3}, field=False, combat=True,
        description="Raises a wall of green vapour that clings and burns.",
        ritual=steps(["nightshade", "spider_silk", "black_pearl"])),
    "in_por": dict(name="In Por", circle=3, words="In Por", reagents=["spider_silk", "blood_moss"],
        effect={"type": "blink", "target": "self", "range": 6}, field=False, combat=True,
        description="Steps sideways through the world. The door was never locked for you.",
        ritual=steps(["spider_silk", "blood_moss"])),
    "in_zu_grav": dict(name="In Zu Grav", circle=3, words="In Zu Grav", reagents=["garlic", "spider_silk", "black_pearl"],
        effect={"type": "sleep", "target": "enemy", "range": 4, "radius": 1, "turns": 3}, field=False, combat=True,
        description="A field of clinging drowsiness. Those within it forget why they stood.",
        ritual=steps(["garlic", "spider_silk", "black_pearl"])),
    "vas_flam": dict(name="Vas Flam", circle=3, words="Vas Flam", reagents=["sulfurous_ash", "black_pearl"],
        effect={"type": "damage", "target": "enemy", "power": 18, "range": 5, "radius": 1, "element": "fire"}, field=False, combat=True,
        description="A proper fireball, the size of a cart wheel and twice as hungry.",
        ritual=steps(["black_pearl", "sulfurous_ash"])),
    "vas_lor": dict(name="Vas Lor", circle=3, words="Vas Lor", reagents=["sulfurous_ash", "mandrake_root"],
        effect={"type": "light", "target": "self", "power": 18}, field=True, combat=False,
        description="A great light, bright enough to shame the noon sun.",
        ritual=steps(["sulfurous_ash", "mandrake_root"])),
    # Fourth circle
    "an_grav": dict(name="An Grav", circle=4, words="An Grav", reagents=["black_pearl", "sulfurous_ash"],
        effect={"type": "dispel_field", "target": "self"}, field=True, combat=False,
        description="Unmakes a standing magical field. What was held open is simply gone.",
        ritual=steps(["black_pearl", "sulfurous_ash"], focus=True)),
    "des_por": dict(name="Des Por", circle=4, words="Des Por", reagents=["blood_moss", "spider_silk"],
        effect={"type": "descend", "target": "self"}, field=True, combat=False,
        description="Opens the way downward. The caster arrives at the next depth of the dungeon.",
        ritual=steps(["blood_moss", "spider_silk"], focus=True)),
    "in_sanct": dict(name="In Sanct", circle=4, words="In Sanct", reagents=["sulfurous_ash", "garlic", "ginseng"],
        effect={"type": "protection", "target": "self", "power": 5, "turns": 3}, field=False, combat=True,
        description="A shield of ordered words. Blows slow as they cross it.",
        ritual=steps(["garlic", "ginseng", "sulfurous_ash"], focus=True)),
    "in_sanct_grav": dict(name="In Sanct Grav", circle=4, words="In Sanct Grav", reagents=["mandrake_root", "spider_silk", "black_pearl"],
        effect={"type": "protection", "target": "all_allies", "power": 3, "turns": 3}, field=False, combat=True,
        description="The protection rite widened into a dome over every ally in sight.",
        ritual=steps(["mandrake_root", "spider_silk", "black_pearl"], focus=True)),
    "uus_por": dict(name="Uus Por", circle=4, words="Uus Por", reagents=["blood_moss", "spider_silk"],
        effect={"type": "ascend", "target": "self"}, field=True, combat=False,
        description="Opens the way upward. The caster climbs toward the surface.",
        ritual=steps(["blood_moss", "spider_silk"], focus=True)),
    "wis_quas": dict(name="Wis Quas", circle=4, words="Wis Quas", reagents=["spider_silk", "nightshade"],
        effect={"type": "reveal", "target": "self", "power": 22}, field=True, combat=False,
        description="Reveals hidden things: false walls, concealed doors, and unseen watchers.",
        ritual=steps(["spider_silk", "nightshade"], focus=True)),
    # Fifth circle
    "an_ex_por": dict(name="An Ex Por", circle=5, words="An Ex Por", reagents=["sulfurous_ash", "blood_moss", "garlic"],
        effect={"type": "lock", "target": "self"}, field=True, combat=False,
        description="Binds a door or chest shut with a word. Only another mage may open it.",
        ritual=steps(["blood_moss", "garlic", "sulfurous_ash"], focus=True)),
    "in_bry": dict(name="In Bry", circle=5, words="In Bry", reagents=["blood_moss", "spider_silk", "sulfurous_ash"],
        effect={"type": "damage", "target": "enemy", "power": 8, "range": 4, "radius": 2, "poison": 2}, field=False, combat=True,
        description="A crawling swarm of biting insects. Armour is little help against hunger.",
        ritual=steps(["spider_silk", "blood_moss", "sulfurous_ash"], focus=True)),
    "in_ex_por": dict(name="In Ex Por", circle=5, words="In Ex Por", reagents=["sulfurous_ash", "blood_moss"],
        effect={"type": "unlock", "target": "self"}, field=True, combat=False,
        description="Opens what magic or mundane craft has closed.",
        ritual=steps(["blood_moss", "sulfurous_ash"], focus=True)),
    "in_zu": dict(name="In Zu", circle=5, words="In Zu", reagents=["garlic", "nightshade", "spider_silk"],
        effect={"type": "sleep", "target": "enemy", "range": 5, "turns": 3}, field=False, combat=True,
        description="A single, irresistible command to sleep.",
        ritual=steps(["garlic", "nightshade", "spider_silk"], focus=True)),
    "rel_tym": dict(name="Rel Tym", circle=5, words="Rel Tym", reagents=["sulfurous_ash", "mandrake_root", "blood_moss"],
        effect={"type": "haste", "target": "self", "turns": 2}, field=False, combat=True,
        description="Stretches a moment until the caster may act twice within it.",
        ritual=steps(["mandrake_root", "blood_moss", "sulfurous_ash"], focus=True)),
    "vas_mani": dict(name="Vas Mani", circle=5, words="Vas Mani", reagents=["ginseng", "sulfurous_ash", "mandrake_root"],
        effect={"type": "heal", "target": "self", "power": 30}, field=True, combat=True,
        description="The great healing. Bone knits, blood returns, and the caster pays for it.",
        ritual=steps(["ginseng", "mandrake_root", "sulfurous_ash"], focus=True)),
    # Sixth circle
    "an_xen_ex": dict(name="An Xen Ex", circle=6, words="An Xen Ex", reagents=["black_pearl", "nightshade", "spider_silk"],
        effect={"type": "charm", "target": "enemy", "range": 4, "turns": 3}, field=False, combat=True,
        description="Bends a hostile will toward friendship. It does not last, but it is useful.",
        ritual=steps(["black_pearl", "nightshade", "spider_silk"], focus=True)),
    "in_an": dict(name="In An", circle=6, words="In An", reagents=["garlic", "mandrake_root", "sulfurous_ash"],
        effect={"type": "negate", "target": "all_enemies"}, field=False, combat=True,
        description="Names every enchantment in the field and cancels it.",
        ritual=steps(["garlic", "mandrake_root", "sulfurous_ash"], focus=True)),
    "in_vas_por_ylem": dict(name="In Vas Por Ylem", circle=6, words="In Vas Por Ylem", reagents=["blood_moss", "sulfurous_ash", "mandrake_root"],
        effect={"type": "damage", "target": "all_enemies", "power": 15, "element": "earth"}, field=False, combat=True,
        description="A tremor that walks through the ground and through everything standing on it.",
        ritual=steps(["blood_moss", "mandrake_root", "sulfurous_ash"], focus=True)),
    "quas_an_wis": dict(name="Quas An Wis", circle=6, words="Quas An Wis", reagents=["mandrake_root", "nightshade"],
        effect={"type": "confuse", "target": "enemy", "range": 4, "turns": 2}, field=False, combat=True,
        description="Scrambles the senses until friend and foe are indistinguishable.",
        ritual=steps(["nightshade", "mandrake_root"], focus=True)),
    "wis_an_ylem": dict(name="Wis An Ylem", circle=6, words="Wis An Ylem", reagents=["mandrake_root", "sulfurous_ash"],
        effect={"type": "reveal", "target": "self", "power": 40}, field=True, combat=False,
        description="An x-ray of the living world. Stone becomes a rumour; hidden things become plain.",
        ritual=steps(["sulfurous_ash", "mandrake_root"], focus=True)),
    # Seventh circle
    "in_nox_hur": dict(name="In Nox Hur", circle=7, words="In Nox Hur", reagents=["nightshade", "sulfurous_ash", "blood_moss"],
        effect={"type": "damage", "target": "all_enemies", "power": 12, "poison": 4, "element": "poison"}, field=False, combat=True,
        description="A poison wind that finds every mouth and every wound.",
        ritual=steps(["nightshade", "blood_moss", "sulfurous_ash"], focus=True)),
    "in_quas_corp": dict(name="In Quas Corp", circle=7, words="In Quas Corp", reagents=["nightshade", "mandrake_root", "garlic"],
        effect={"type": "fear", "target": "all_enemies", "turns": 3}, field=False, combat=True,
        description="Shows every enemy the shape of their own death. Most do not wish to look.",
        ritual=steps(["nightshade", "garlic", "mandrake_root"], focus=True)),
    "in_quas_wis": dict(name="In Quas Wis", circle=7, words="In Quas Wis", reagents=["nightshade", "mandrake_root"],
        effect={"type": "reveal", "target": "self", "power": 64}, field=True, combat=False,
        description="The peer spell. The caster sees across valleys, walls, and years.",
        ritual=steps(["mandrake_root", "nightshade"], focus=True)),
    "in_quas_xen": dict(name="In Quas Xen", circle=7, words="In Quas Xen", reagents=["sulfurous_ash", "spider_silk", "blood_moss", "ginseng", "nightshade", "mandrake_root"],
        effect={"type": "summon", "target": "self", "summon": "clone", "turns": 6}, field=False, combat=True,
        description="Copies the caster in light and will. The double is brief, but it is loyal.",
        ritual=steps(["sulfurous_ash", "spider_silk", "blood_moss", "ginseng", "nightshade", "mandrake_root"], focus=True)),
    "sanct_lor": dict(name="Sanct Lor", circle=7, words="Sanct Lor", reagents=["mandrake_root", "nightshade", "blood_moss"],
        effect={"type": "invisibility", "target": "self", "turns": 3}, field=False, combat=True,
        description="A mantle of not-being-seen. It does not hide the mess the caster leaves.",
        ritual=steps(["mandrake_root", "blood_moss", "nightshade"], focus=True)),
    "xen_corp": dict(name="Xen Corp", circle=7, words="Xen Corp", reagents=["black_pearl", "nightshade"],
        effect={"type": "kill", "target": "enemy", "power": 40, "range": 4}, field=False, combat=True,
        description="The killing word. Spoken plainly, it unmakes a living thing.",
        ritual=steps(["black_pearl", "nightshade"], focus=True)),
    # Eighth circle
    "an_tym": dict(name="An Tym", circle=8, words="An Tym", reagents=["mandrake_root", "garlic", "blood_moss"],
        effect={"type": "time_stop", "target": "self", "turns": 2}, field=False, combat=True,
        description="Stops the world for a handful of heartbeats. The caster alone keeps moving.",
        ritual=steps(["mandrake_root", "garlic", "blood_moss"], focus=True)),
    "in_flam_hur": dict(name="In Flam Hur", circle=8, words="In Flam Hur", reagents=["sulfurous_ash", "blood_moss", "mandrake_root"],
        effect={"type": "damage", "target": "all_enemies", "power": 20, "element": "fire"}, field=False, combat=True,
        description="A wind of fire that crosses the whole field and leaves only ash.",
        ritual=steps(["sulfurous_ash", "blood_moss", "mandrake_root"], focus=True)),
    "in_mani_corp": dict(name="In Mani Corp", circle=8, words="In Mani Corp", reagents=["garlic", "ginseng", "spider_silk", "sulfurous_ash", "blood_moss", "mandrake_root"],
        effect={"type": "resurrect", "target": "self", "power": 50}, field=True, combat=True,
        description="The resurrection rite. It calls a soul back and rebuilds the house it left.",
        ritual=steps(["garlic", "ginseng", "spider_silk", "sulfurous_ash", "blood_moss", "mandrake_root"], focus=True)),
    "in_vas_grav_corp": dict(name="In Vas Grav Corp", circle=8, words="In Vas Grav Corp", reagents=["mandrake_root", "nightshade", "sulfurous_ash"],
        effect={"type": "damage", "target": "all_enemies", "power": 25, "element": "energy"}, field=False, combat=True,
        description="A cone of raw energy. There is no defence in the world that quite fits it.",
        ritual=steps(["mandrake_root", "sulfurous_ash", "nightshade"], focus=True)),
    "kal_xen_corp": dict(name="Kal Xen Corp", circle=8, words="Kal Xen Corp", reagents=["mandrake_root", "garlic", "blood_moss", "spider_silk"],
        effect={"type": "summon", "target": "self", "summon": "u4_daemon", "turns": 5}, field=False, combat=True,
        description="Summons a daemon and binds it, briefly, to the caster's will.",
        ritual=steps(["mandrake_root", "blood_moss", "garlic", "spider_silk"], focus=True)),
    "vas_rel_por": dict(name="Vas Rel Por", circle=8, words="Vas Rel Por", reagents=["sulfurous_ash", "black_pearl", "mandrake_root"],
        effect={"type": "gate", "target": "self"}, field=True, combat=False,
        description="Opens a gate to a remembered place. Every gate has a price.",
        ritual=steps(["black_pearl", "sulfurous_ash", "mandrake_root"], focus=True)),
}

# Basic sanity so it is hard to introduce an impossible ritual.
for sid, spell in SPELLS.items():
    assert 1 <= spell["circle"] <= 8, sid
    for step in spell["ritual"]:
        if ":" in step:
            action, reagent = step.split(":", 1)
            assert ACTION[reagent] == action, (sid, step)
            assert reagent in spell["reagents"], (sid, step)
    for reagent in spell["reagents"]:
        assert any(step.endswith(":" + reagent) for step in spell["ritual"]), (sid, reagent)
    assert "chant" in spell["ritual"] and "seal" in spell["ritual"], sid
    assert spell["field"] or spell["combat"], sid

ordered = {sid: SPELLS[sid] for sid in sorted(SPELLS, key=lambda k: (SPELLS[k]["circle"], list(SPELLS).index(k)))}

doc = collections.OrderedDict()
doc["version"] = 1
doc["source"] = "Ultima V spell list (Britannian magic); ritual ordering added by Euphoric."
doc["circle_names"] = {
    "1": "First Circle — The Apprentice's Knot",
    "2": "Second Circle — The Journeyman's Seal",
    "3": "Third Circle — The Adept's Pyre",
    "4": "Fourth Circle — The Warden's Ring",
    "5": "Fifth Circle — The Master's Hand",
    "6": "Sixth Circle — The Magus's Eye",
    "7": "Seventh Circle — The Archmage's Crown",
    "8": "Eighth Circle — The Word Unspoken",
}
doc["ritual_steps"] = collections.OrderedDict([
    ("focus", {"label": "Center yourself in silence", "kind": "focus"}),
    ("chant", {"label": "Speak the words of power", "kind": "chant"}),
    ("seal", {"label": "Seal the mixture in its vial", "kind": "seal"}),
])
doc["reagent_actions"] = collections.OrderedDict([
    ("black_pearl", {"action": "grind", "verb": "Grind", "target": "the black pearl into fine powder"}),
    ("blood_moss", {"action": "steep", "verb": "Steep", "target": "the blood moss in spring water"}),
    ("garlic", {"action": "crush", "verb": "Crush", "target": "the garlic into a sharp paste"}),
    ("ginseng", {"action": "boil", "verb": "Boil", "target": "the ginseng forty times over"}),
    ("mandrake_root", {"action": "shave", "verb": "Shave", "target": "the dried mandrake root"}),
    ("nightshade", {"action": "bruise", "verb": "Bruise", "target": "the nightshade caps"}),
    ("spider_silk", {"action": "bind", "verb": "Bind", "target": "the mixture with spider silk"}),
    ("sulfurous_ash", {"action": "ignite", "verb": "Ignite", "target": "the sulfurous ash"}),
])
doc["spells"] = ordered

out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "data", "spells.json")
with open(out, "w") as handle:
    json.dump(doc, handle, indent=2)
    handle.write("\n")
print("wrote %d spells to %s" % (len(SPELLS), out))

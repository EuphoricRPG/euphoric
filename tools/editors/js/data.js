/*
 * Runtime seed shell for the Euphoric content editors.
 *
 * The actual item, enemy, and dialog documents are generated from data/*.json
 * by scripts/sync_editor_seed.py so the editors and the game always start from
 * the same source of truth.
 */
window.Forge = window.Forge || {};

Forge.seed = {
  items: {},
  enemies: {},
  dialogs: { version: 1, dialogs: {} }
};

/** Suggestions for dialog condition pickers; free-form IDs are still allowed. */
Forge.achievements = [
  "found_alvo",
  "visited_valewind",
  "visited_eldoria",
  "heard_dragon_rumor",
  "escaped_avatar"
];

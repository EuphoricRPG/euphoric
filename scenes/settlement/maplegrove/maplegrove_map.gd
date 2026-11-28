# The Maplegrove layout lives in the scene's TileMapLayer data so it stays
# editable in the Godot tile editor. This script only handles the one runtime
# change the village makes to its terrain: opening the bramble gate.
extends TileMapLayer

const GATE_CELLS := [Vector2i(22, 7), Vector2i(23, 7), Vector2i(24, 7), Vector2i(25, 7), Vector2i(26, 7)]


## Removes the bramble gate. Callers should also set the "maplegrove_rite"
## quest flag so the opening persists across visits.
func open_gate() -> void:
	for cell in GATE_CELLS:
		set_cell(cell, 24, Vector2i.ZERO)

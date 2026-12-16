extends RefCounted
## One enemy. Walks cell to cell: `cell` is where it stands or last left,
## `target` is the cell it is walking into, `progress` runs 0..1 between them.

var type_id := ""
var def: Dictionary = {}
var hp := 1.0
var max_hp := 1.0
var speed := 1.0
var structure_dps := 0.0
var cell := Vector2i.ZERO
var target := Vector2i.ZERO
var progress := 0.0
## Small sideways shift so stacked enemies do not overlap exactly. Visual only.
var offset := Vector2.ZERO
var attacking := false


func _init(enemy_type: String, enemy_def: Dictionary, spawn_cell: Vector2i) -> void:
	type_id = enemy_type
	def = enemy_def
	max_hp = float(def.get("health", 1.0))
	hp = max_hp
	speed = float(def.get("speed", 1.0))
	structure_dps = float(def.get("structure_dps", 0.0))
	cell = spawn_cell
	target = spawn_cell


## Position in board units (cell centre is x + 0.5, y + 0.5).
func position() -> Vector2:
	return Vector2(cell).lerp(Vector2(target), progress) + Vector2(0.5, 0.5) + offset


## The cell this enemy counts as standing in, for traps and targeting.
func occupied_cell() -> Vector2i:
	return cell if progress < 0.5 else target

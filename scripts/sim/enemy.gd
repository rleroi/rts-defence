extends RefCounted
## One enemy. Moves freely over the board (not locked to cells); `pos` is in
## board units, where cell (x, y) spans x..x+1 and y..y+1.

var id := 0
var type_id := ""
## Index of the spawn gate this enemy came from; it follows that gate's route.
var gate := 0
## Where in the crowd this enemy likes to walk: -1 and 1 are the two edges, 0 is on the line.
var lane := 0.0
## Flyers cross everything in a straight line and ignore floor traps.
var flying := false
## Sappers break through structures whenever that is quicker for them than walking around.
var sapper := false
var def: Dictionary = {}
var hp := 1.0
var max_hp := 1.0
var speed := 1.0
var radius := 0.22
var structure_dps := 0.0
var pos := Vector2.ZERO
var previous_pos := Vector2.ZERO
var vel := Vector2.ZERO
var push := Vector2.ZERO
var attacking := false
## Stall watch: where the enemy was at the last check, time since then, and
## how long it still walks straight for cell centres after getting stuck.
var watch_pos := Vector2.ZERO
var watch_time := 0.0
var recover_time := 0.0


func _init(enemy_id: int, enemy_type: String, enemy_def: Dictionary, spawn_pos: Vector2) -> void:
	id = enemy_id
	type_id = enemy_type
	def = enemy_def
	max_hp = float(def.get("health", 1.0))
	hp = max_hp
	speed = float(def.get("speed", 1.0))
	radius = float(def.get("radius", 0.22))
	structure_dps = float(def.get("structure_dps", 0.0))
	flying = def.get("flying", false)
	sapper = def.get("sapper", false)
	pos = spawn_pos
	previous_pos = spawn_pos
	watch_pos = spawn_pos


func position() -> Vector2:
	return pos


## The cell this enemy stands in, for pathing, traps and targeting.
func occupied_cell() -> Vector2i:
	return Vector2i(floori(pos.x), floori(pos.y))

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
## Taken off every hit, except burning and armour-piercing shots.
var armor := 0.0
## Burning: damage per second for burn_time more seconds.
var burn_time := 0.0
var burn_dps := 0.0
## Type ids of the combo structures (traps) that have hurt, tarred or held it.
var touched: Dictionary = {}
## The structure whose fire this is, for its kill and damage tally.
var burn_source: Dictionary = {}
## Covered in tar for this long: burns harder.
var tar_time := 0.0
## Held in place for this long.
var stun_time := 0.0
var stun_immune := false
## Healers restore heal_amount to others within heal_radius every heal_seconds.
var heal_amount := 0.0
var heal_radius := 0.0
var heal_seconds := 1.0
var heal_timer := 0.0
## Hunters leave the route to wreck player structures they can see within
## hunt_radius: "tower" (anything that shoots and blocks) or "economy"
## (work buildings, houses, markets).
var hunt_what := ""
var hunt_radius := 0.0
var hunt_timer := 0.0
var hunt_cell := Vector2i(-1, -1)
## Structures it may still wreck before it loses interest; 0 means no limit.
var hunt_left := 0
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
## Heavy enemies cannot be shoved or dropped through a trapdoor.
var heavy := false
## Being shoved: the way still to slide, how fast, and whose doing it is.
var knock := Vector2.ZERO
var knock_speed := 0.0
var knock_source: Dictionary = {}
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
	armor = float(def.get("armor", 0.0))
	stun_immune = def.get("stun_immune", false)
	heavy = def.get("heavy", false)
	var heal: Dictionary = def.get("heal", {})
	heal_amount = float(heal.get("amount", 0.0))
	heal_radius = float(heal.get("radius", 0.0))
	heal_seconds = float(heal.get("seconds", 1.0))
	heal_timer = heal_seconds
	var hunts: Dictionary = def.get("hunts", {})
	hunt_what = hunts.get("what", "")
	hunt_radius = float(hunts.get("radius", 0.0))
	hunt_left = int(hunts.get("limit", 0))
	# Spread the scans of a crowd over time.
	hunt_timer = (enemy_id % 10) * 0.05
	pos = spawn_pos
	previous_pos = spawn_pos
	watch_pos = spawn_pos


func position() -> Vector2:
	return pos


## The cell this enemy stands in, for pathing, traps and targeting.
func occupied_cell() -> Vector2i:
	return Vector2i(floori(pos.x), floori(pos.y))

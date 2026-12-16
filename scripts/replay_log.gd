extends RefCounted
## Writes what happens in a game to a text file, one JSON object per line, so a
## session can be studied afterwards (tests/replay_report.gd reads it back):
##   start        level, starting stock
##   place, sell, upgrade, repair, repair_all, trade, call_early   what the player did
##   destroyed    a structure enemies broke
##   wave         how a wave went, with a snapshot of stock and structures
##   end          won or lost
## Every line carries "t" (seconds of game time), "wave" (1-based) and "build" (true between waves).
## Files go to user://replays/, newest last by name.

const Simulation = preload("res://scripts/sim/simulation.gd")

const FOLDER := "user://replays"
## A frame longer than this is noted as "slow", at most once per SLOW_GAP seconds.
const SLOW_FRAME := 0.05
const SLOW_GAP := 1.0

var path := ""
var _file: FileAccess
## Dev tools that drive the real scene in a window switch this off first.
static var enabled := true

var _sim: Simulation
var _types: Dictionary = {}  # cell -> type id, to name what was destroyed
var _ended := false
var _frames := 0
var _since_slow := 0.0


## Starts a log for this game. Returns false when the file cannot be written.
func start(simulation: Simulation, level_name: String, folder: String = FOLDER) -> bool:
	_sim = simulation
	DirAccess.make_dir_recursive_absolute(folder)
	path = "%s/replay_%s.jsonl" % [folder, Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace("T", "_")]
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		return false
	for cell: Vector2i in _sim.grid.structures:
		_types[cell] = _sim.grid.structures[cell].type
	_write("start", {"level": level_name, "stock": _sim.stock.duplicate(), "keep": _sim.keep_health, "waves": _sim.waves.size()})
	_sim.player_action.connect(_write)
	_sim.wave_ended.connect(_on_wave_ended)
	_sim.state_changed.connect(_on_state_changed)
	_sim.grid.structure_added.connect(func(cell): _types[cell] = _sim.grid.structures[cell].type)
	_sim.grid.structure_changed.connect(func(cell): _types[cell] = _sim.grid.structures[cell].type)
	_sim.grid.structure_removed.connect(_on_removed)
	return true


func _on_removed(cell: Vector2i) -> void:
	if not _sim.selling:
		_write("destroyed", {"cell": [cell.x, cell.y], "type": _types.get(cell, "")})
	_types.erase(cell)


func _on_wave_ended(report: Dictionary) -> void:
	var data := report.duplicate(true)
	data.erase("wave")
	data["seconds"] = snappedf(_sim.wave_seconds(), 0.1)
	data.merge(_snapshot())
	_write("wave", data)


func _on_state_changed() -> void:
	if _ended or (_sim.phase != Simulation.Phase.WON and _sim.phase != Simulation.Phase.LOST):
		return
	_ended = true
	var data := _snapshot()
	data["result"] = "won" if _sim.phase == Simulation.Phase.WON else "lost"
	data["report"] = _sim.wave_report.duplicate(true)
	_write("end", data)


func _snapshot() -> Dictionary:
	var built := {}
	var damage := {}
	for cell: Vector2i in _sim.grid.structures:
		var structure: Dictionary = _sim.grid.structures[cell]
		var key := "%s L%d" % [structure.type, int(structure.get("level", 0)) + 1]
		built[key] = int(built.get(key, 0)) + 1
		if structure.has("dealt"):
			damage[structure.type] = int(damage.get(structure.type, 0)) + int(structure.dealt)
	var routes: Array = []
	for route in _sim.routes():
		routes.append(-1 if route.sealed or not route.reachable else int(round(route.length)))
	return {"stock": _sim.stock.duplicate(), "keep": _sim.keep_health, "built": built, "damage": damage,
			"workers": _sim.workforce.workers.size(), "housing": _sim.housing(), "vacant": _sim.workforce.vacant.size(),
			"hungry": _sim.hungry, "routes": routes}


## Called once per drawn frame. Notes frames that took too long, with what the
## game was busy with: `sim_seconds` is the part spent in simulation steps.
func frame(delta: float, sim_seconds: float, steps: int, speed: float) -> void:
	_frames += 1
	_since_slow += delta
	# The first frames load models and compile shaders.
	if _frames < 120 or delta < SLOW_FRAME or _since_slow < SLOW_GAP or _ended:
		return
	_since_slow = 0.0
	_write("slow", {"frame_ms": snappedf(delta * 1000.0, 0.1), "sim_ms": snappedf(sim_seconds * 1000.0, 0.1), "steps": steps, "speed": speed,
			"enemies": _sim.enemies.size(), "structures": _sim.grid.structures.size(), "workers": _sim.workforce.workers.size(),
			"draws": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
			"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))})


func _write(kind: String, data: Dictionary) -> void:
	if _file == null:
		return
	var line := {"kind": kind, "t": snappedf(_sim.clock, 0.1), "wave": _sim.wave_index + 1, "build": _sim.phase == Simulation.Phase.BUILD}
	line.merge(data)
	_file.store_line(JSON.stringify(line))
	_file.flush()

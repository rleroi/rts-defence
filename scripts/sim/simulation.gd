extends RefCounted
## All game rules, with no rendering: building, gold, waves, enemy movement,
## breaching and Keep damage. Advance it with step(); it runs headless in tests.

const Grid = preload("res://scripts/core/grid.gd")
const FlowField = preload("res://scripts/core/flow_field.gd")
const Enemy = preload("res://scripts/sim/enemy.gd")
const Waves = preload("res://scripts/sim/waves.gd")

signal enemy_spawned(enemy: Enemy)
signal enemy_removed(enemy: Enemy)
## Gold, Keep health, phase or wave number changed.
signal state_changed
## Flow fields were recomputed; predicted routes may differ.
signal routes_changed

enum Phase { BUILD, WAVE, WON, LOST }

const MID_WAVE_REFUND := 0.5
## Damaged structures change breach costs; refresh the fields at most this often.
const FLOW_REFRESH_SECONDS := 0.5
const SPAWN_SCATTER := 0.22

var grid: Grid
var flow: FlowField
var structure_defs: Dictionary = {}
var enemy_defs: Dictionary = {}
var gold := 0
var keep_health := 0
var max_keep_health := 0
var phase: int = Phase.BUILD
## Index of the wave that is running, or that starts next.
var wave_index := 0
var waves: Array = []
var enemies: Array[Enemy] = []
var errors: Array[String] = []

var _pending: Array[Dictionary] = []
var _wave_time := 0.0
var _spawn_count := 0
var _flow_dirty := false
var _flow_timer := 0.0
var _rng := RandomNumberGenerator.new()


func _init(level: Dictionary, structures: Dictionary, enemy_types: Dictionary, rng_seed: int = 1) -> void:
	grid = level.grid
	structure_defs = structures
	enemy_defs = enemy_types
	gold = int(level.get("gold", 0))
	max_keep_health = int(level.get("keep_health", 20))
	keep_health = max_keep_health
	_rng.seed = rng_seed
	for line in level.get("wave_lines", []):
		var parsed := Waves.parse_line(line)
		if parsed.error != "":
			errors.append(parsed.error)
			continue
		for group in parsed.groups:
			if not enemy_defs.has(group.type):
				errors.append("Unknown enemy '%s' in waves" % group.type)
		waves.append(parsed.groups)
	var reference: Dictionary = enemy_defs.get("grunt", {})
	var cost_per_hp := float(reference.get("speed", 2.0)) / maxf(float(reference.get("structure_dps", 10.0)), 0.001)
	flow = FlowField.new(grid, cost_per_hp)
	grid.changed.connect(_refresh_flow)


func routes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for spawn in grid.spawns:
		result.append(flow.route(spawn))
	return result


# --- Building ---------------------------------------------------------------

func gold_cost(type_id: String) -> int:
	return int(structure_defs.get(type_id, {}).get("cost", {}).get("gold", 0))


## Empty string when the structure can be built now, otherwise the reason it cannot.
func place_error(cell: Vector2i, type_id: String) -> String:
	if phase == Phase.WON or phase == Phase.LOST:
		return "The battle is over"
	if not structure_defs.has(type_id):
		return "Unknown structure"
	var error := grid.place_error(cell, structure_defs[type_id])
	if error != "":
		return error
	for enemy in enemies:
		if enemy.cell == cell or enemy.target == cell:
			return "Enemies in the way"
	if gold < gold_cost(type_id):
		return "Not enough gold"
	return ""


## Builds and pays. Returns the same text as place_error.
func try_place(cell: Vector2i, type_id: String) -> String:
	var error := place_error(cell, type_id)
	if error != "":
		return error
	gold -= gold_cost(type_id)
	grid.place(cell, type_id, structure_defs[type_id])
	state_changed.emit()
	return ""


## Full refund between waves, partial refund while a wave runs.
func sell_value(cell: Vector2i) -> int:
	var structure = grid.structure_at(cell)
	if structure == null:
		return 0
	var cost := gold_cost(structure.type)
	return cost if phase == Phase.BUILD else int(cost * MID_WAVE_REFUND)


func try_sell(cell: Vector2i) -> bool:
	if phase == Phase.WON or phase == Phase.LOST or grid.structure_at(cell) == null:
		return false
	gold += sell_value(cell)
	grid.remove(cell)
	state_changed.emit()
	return true


# --- Waves ------------------------------------------------------------------

func start_wave() -> bool:
	if phase != Phase.BUILD or wave_index >= waves.size():
		return false
	_pending = Waves.schedule(waves[wave_index])
	_wave_time = 0.0
	phase = Phase.WAVE
	state_changed.emit()
	return true


func step(delta: float) -> void:
	if phase != Phase.WAVE:
		return
	_wave_time += delta
	while not _pending.is_empty() and _pending[0].time <= _wave_time:
		_spawn(_pending.pop_front().type)
	if _flow_dirty:
		_flow_timer -= delta
		if _flow_timer <= 0.0:
			_refresh_flow()
	for i in range(enemies.size() - 1, -1, -1):
		var enemy := enemies[i]
		if _step_enemy(enemy, delta):
			enemies.remove_at(i)
			enemy_removed.emit(enemy)
	if keep_health <= 0:
		phase = Phase.LOST
		state_changed.emit()
	elif _pending.is_empty() and enemies.is_empty():
		wave_index += 1
		phase = Phase.WON if wave_index >= waves.size() else Phase.BUILD
		state_changed.emit()


func _spawn(type_id: String) -> void:
	if not enemy_defs.has(type_id) or grid.spawns.is_empty():
		return
	var spawn_cell: Vector2i = grid.spawns[_spawn_count % grid.spawns.size()]
	_spawn_count += 1
	var enemy := Enemy.new(type_id, enemy_defs[type_id], spawn_cell)
	enemy.offset = Vector2(_rng.randf_range(-SPAWN_SCATTER, SPAWN_SCATTER), _rng.randf_range(-SPAWN_SCATTER, SPAWN_SCATTER))
	enemies.append(enemy)
	enemy_spawned.emit(enemy)


## Moves one enemy. Returns true when it left the board (reached the Keep or died).
func _step_enemy(enemy: Enemy, delta: float) -> bool:
	if enemy.hp <= 0.0:
		return true
	enemy.attacking = false
	var budget := enemy.speed * delta
	while budget > 0.0:
		if enemy.target == enemy.cell:
			if enemy.cell == grid.keep:
				keep_health = maxi(keep_health - int(enemy.def.get("keep_damage", 1)), 0)
				state_changed.emit()
				return true
			# Walk the open route while one exists; only a sealed-in enemy breaks things.
			var sealed := not flow.has_solid_route(enemy.cell)
			var next := flow.next_cell(enemy.cell, sealed)
			if next == enemy.cell:
				return false
			if grid.blocker_at(next) != null:
				enemy.attacking = true
				if not grid.damage(next, enemy.structure_dps * delta):
					_mark_flow_dirty()
				return false
			enemy.target = next
			enemy.progress = 0.0
		var move := minf(budget, 1.0 - enemy.progress)
		enemy.progress += move
		budget -= move
		if enemy.progress >= 1.0 - 1e-9:
			enemy.cell = enemy.target
			enemy.progress = 0.0
	return false


func _mark_flow_dirty() -> void:
	if not _flow_dirty:
		_flow_dirty = true
		_flow_timer = FLOW_REFRESH_SECONDS


func _refresh_flow() -> void:
	_flow_dirty = false
	flow.recompute()
	routes_changed.emit()

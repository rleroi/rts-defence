extends RefCounted
## All game rules, with no rendering: building, resources, workers, the
## countdown between waves, enemy movement, breaching and Keep damage. Advance it with step(); it runs headless in tests.

const Grid = preload("res://scripts/core/grid.gd")
const FlowField = preload("res://scripts/core/flow_field.gd")
const GateRoute = preload("res://scripts/core/gate_route.gd")
const Enemy = preload("res://scripts/sim/enemy.gd")
const Waves = preload("res://scripts/sim/waves.gd")
const Workforce = preload("res://scripts/sim/workforce.gd")

signal enemy_spawned(enemy: Enemy)
signal enemy_removed(enemy: Enemy)
## A ranged structure hit an enemy.
signal shot_fired(from_cell: Vector2i, enemy: Enemy)
## A floor trap went off.
signal trap_triggered(cell: Vector2i)
## Gold, Keep health, phase or wave number changed.
signal state_changed
## Flow fields were recomputed; predicted routes may differ.
signal routes_changed

enum Phase { BUILD, WAVE, WON, LOST }

const MID_WAVE_REFUND := 0.5
## Repairing costs this share of the build price, scaled by the damage.
const REPAIR_PRICE := 0.5
## Gold paid per second of countdown skipped by calling a wave early.
const EARLY_CALL_BONUS := 1.0
const RESOURCES: Array[String] = ["gold", "wood", "stone"]
## Damaged structures change breach costs; refresh the fields at most this often.
const FLOW_REFRESH_SECONDS := 0.5
const SPAWN_SCATTER := 0.3
## How quickly enemies swing onto a new heading, per second.
const TURN_RATE := 12.0
## Enemies within this distance of the Keep centre have arrived.
const KEEP_REACH := 0.9
## Gap an enemy can strike across when breaking a structure.
const ATTACK_REACH := 0.3
## How strongly an enemy drifts sideways toward its own lane beside the line.
const LANE_PULL := 0.5
## An enemy that covers less than this share of its speed over STALL_WATCH_SECONDS
## counts as stuck and walks straight for cell centres for STALL_RECOVER_SECONDS.
const STALL_SHARE := 0.25
const STALL_WATCH_SECONDS := 1.0
const STALL_RECOVER_SECONDS := 2.0
## Fraction of their combined radius two enemies may overlap before pushing apart.
const CROWD_SPACING := 0.9

var grid: Grid
var flow: FlowField
var structure_defs: Dictionary = {}
var enemy_defs: Dictionary = {}
## What the player owns, per resource in RESOURCES.
var stock := {"gold": 0, "wood": 0, "stone": 0}
var gold: int:
	get:
		return stock.gold
	set(value):
		stock.gold = value
var keep_health := 0
var max_keep_health := 0
var phase: int = Phase.BUILD
## Index of the wave that is running, or that starts next.
var wave_index := 0
var waves: Array = []
var enemies: Array[Enemy] = []
var workforce: Workforce
## Seconds of preparation before each wave; negative means waves only start when called.
var prep_seconds := -1.0
## Seconds until the next wave starts by itself (only while preparing with a timer).
var countdown := 0.0
## Spawn gates: each is a list of touching spawn cells.
var gates: Array[Array] = []
## One shared route per gate; every enemy from that gate follows it.
var gate_routes: Array[GateRoute] = []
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
	for resource in RESOURCES:
		stock[resource] = int(level.get(resource, 0))
	max_keep_health = int(level.get("keep_health", 20))
	keep_health = max_keep_health
	_rng.seed = rng_seed
	gates = grid.gates()
	for line in level.get("wave_lines", []):
		var parsed := Waves.parse_line(line)
		if parsed.error != "":
			errors.append(parsed.error)
			continue
		for group in parsed.groups:
			if not enemy_defs.has(group.type):
				errors.append("Unknown enemy '%s' in waves" % group.type)
			if group.gate >= gates.size():
				errors.append("Wave uses gate %d but the map has %d" % [group.gate + 1, gates.size()])
		waves.append(parsed.groups)
	var reference: Dictionary = enemy_defs.get("grunt", {})
	var cost_per_hp := float(reference.get("speed", 2.0)) / maxf(float(reference.get("structure_dps", 10.0)), 0.001)
	flow = FlowField.new(grid, cost_per_hp)
	_rebuild_gate_routes()
	prep_seconds = float(level.get("prep_seconds", -1.0))
	countdown = prep_seconds
	workforce = Workforce.new(grid)
	workforce.delivered.connect(_on_delivered)
	workforce.sync()
	grid.changed.connect(_on_structures_changed)
	grid.terrain_changed.connect(func(_cell): _mark_flow_dirty())


func routes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for gate_route in gate_routes:
		result.append(gate_route.route)
	return result


# --- Building ---------------------------------------------------------------

## Build price of a structure type: { resource: amount }.
func cost_of(type_id: String) -> Dictionary:
	return structure_defs.get(type_id, {}).get("cost", {})


func gold_cost(type_id: String) -> int:
	return int(cost_of(type_id).get("gold", 0))


## The first resource the player is short of for this price, or "" when affordable.
func missing_resource(cost: Dictionary) -> String:
	for resource in RESOURCES:
		if stock[resource] < int(cost.get(resource, 0)):
			return resource
	return ""


## Empty string when the structure can be built now, otherwise the reason it cannot.
func place_error(cell: Vector2i, type_id: String) -> String:
	if phase == Phase.WON or phase == Phase.LOST:
		return "The battle is over"
	if not structure_defs.has(type_id):
		return "Unknown structure"
	var error := grid.place_error(cell, structure_defs[type_id])
	if error != "":
		return error
	if structure_defs[type_id].get("blocks_path", false):
		for enemy in enemies:
			if not enemy.flying and _distance_to_cell(enemy.pos, cell) < enemy.radius:
				return "Enemies in the way"
	var missing := missing_resource(cost_of(type_id))
	if missing != "":
		return "Not enough %s" % missing
	return ""


## Builds and pays. Returns the same text as place_error.
func try_place(cell: Vector2i, type_id: String) -> String:
	var error := place_error(cell, type_id)
	if error != "":
		return error
	_pay(cost_of(type_id))
	grid.place(cell, type_id, structure_defs[type_id])
	state_changed.emit()
	return ""


## What selling returns: the full price between waves, part of it while a wave
## runs, and in both cases less for a damaged structure.
func sell_value(cell: Vector2i) -> Dictionary:
	var value := {}
	var structure = grid.structure_at(cell)
	if structure == null:
		return value
	var share := clampf(structure.hp / structure.max_hp, 0.0, 1.0)
	if phase != Phase.BUILD:
		share *= MID_WAVE_REFUND
	var cost := cost_of(structure.type)
	for resource in cost:
		value[resource] = int(float(cost[resource]) * share)
	return value


func try_sell(cell: Vector2i) -> bool:
	if phase == Phase.WON or phase == Phase.LOST or grid.structure_at(cell) == null:
		return false
	var value := sell_value(cell)
	for resource in value:
		stock[resource] += value[resource]
	grid.remove(cell)
	state_changed.emit()
	return true


## Price of bringing the structure in this cell back to full health.
func repair_cost(cell: Vector2i) -> Dictionary:
	var price := {}
	var structure = grid.structure_at(cell)
	if structure == null or structure.hp >= structure.max_hp:
		return price
	var damage := 1.0 - clampf(structure.hp / structure.max_hp, 0.0, 1.0)
	var cost := cost_of(structure.type)
	for resource in cost:
		price[resource] = int(ceil(float(cost[resource]) * damage * REPAIR_PRICE))
	return price


## Repairs and pays. Returns "" on success, otherwise the reason it failed.
func try_repair(cell: Vector2i) -> String:
	var structure = grid.structure_at(cell)
	if structure == null:
		return "Nothing to repair here"
	if structure.hp >= structure.max_hp:
		return "Not damaged"
	var price := repair_cost(cell)
	var missing := missing_resource(price)
	if missing != "":
		return "Not enough %s to repair" % missing
	_pay(price)
	grid.repair(cell)
	_refresh_flow()
	state_changed.emit()
	return ""


## Repairs every damaged structure the player can pay for. Returns how many.
func repair_all() -> int:
	var repaired := 0
	for cell: Vector2i in grid.structures.keys():
		var structure: Dictionary = grid.structures[cell]
		if structure.hp >= structure.max_hp or missing_resource(repair_cost(cell)) != "":
			continue
		_pay(repair_cost(cell))
		grid.repair(cell)
		repaired += 1
	if repaired > 0:
		_refresh_flow()
		state_changed.emit()
	return repaired


func _pay(cost: Dictionary) -> void:
	for resource in cost:
		stock[resource] -= int(cost[resource])


## Cells a ranged structure of this type would cover from this cell.
## line: straight out in four directions until rock, water, pit or a blocking structure.
## radius: every walkable cell within range; shots fly over obstacles.
func covered_cells(cell: Vector2i, type_id: String) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var attack: Dictionary = structure_defs.get(type_id, {}).get("attack", {})
	if attack.is_empty():
		var gather: Dictionary = structure_defs.get(type_id, {}).get("gather", {})
		return workforce.trees_in_reach(cell, gather) if gather.has("radius") else cells
	var reach := float(attack.get("range", 1.0))
	if attack.get("pattern", "radius") == "line":
		for offset in Grid.NEIGHBORS:
			for i in range(1, int(reach) + 1):
				var covered: Vector2i = cell + offset * i
				if not grid.is_walkable(covered) or grid.blocker_at(covered) != null:
					break
				cells.append(covered)
	else:
		var span := int(ceil(reach))
		for dy in range(-span, span + 1):
			for dx in range(-span, span + 1):
				var covered := cell + Vector2i(dx, dy)
				if (dx != 0 or dy != 0) and Vector2(dx, dy).length() <= reach and grid.is_walkable(covered):
					cells.append(covered)
	return cells


# --- Waves ------------------------------------------------------------------

func start_wave() -> bool:
	if phase != Phase.BUILD or wave_index >= waves.size():
		return false
	_pending = Waves.schedule(waves[wave_index])
	_wave_time = 0.0
	phase = Phase.WAVE
	state_changed.emit()
	return true


## Starts the next wave now and pays a bonus for the countdown time given up.
func call_wave_early() -> bool:
	var bonus := int(maxf(countdown, 0.0) * EARLY_CALL_BONUS) if has_countdown() else 0
	if not start_wave():
		return false
	stock.gold += bonus
	state_changed.emit()
	return true


## Compass name of a gate, from where it lies on the map: North, East, South or West.
func gate_name(gate_index: int) -> String:
	var gate: Array = gates[gate_index]
	var middle: Vector2i = gate[gate.size() / 2]
	var across := (middle.x + 0.5) / grid.width - 0.5
	var down := (middle.y + 0.5) / grid.height - 0.5
	if absf(across) > absf(down):
		return "East" if across > 0.0 else "West"
	return "South" if down > 0.0 else "North"


## Gate indexes the given wave comes through.
func gates_in_wave(index: int) -> Array[int]:
	var used: Array[int] = []
	if index < 0 or index >= waves.size():
		return used
	for group in waves[index]:
		for gate_index in gates.size():
			if (group.gate < 0 or group.gate == gate_index) and not used.has(gate_index):
				used.append(gate_index)
	used.sort()
	return used


## Short description of a wave, such as "16 Grunt (East), 10 Runner (North)".
func describe_wave(index: int) -> String:
	if index < 0 or index >= waves.size():
		return ""
	var parts: Array[String] = []
	for group in waves[index]:
		var enemy_name: String = enemy_defs.get(group.type, {}).get("name", group.type)
		var from := gate_name(group.gate) if group.gate >= 0 else "all gates"
		parts.append("%d %s (%s)" % [group.count, enemy_name, from])
	return ", ".join(parts)


## Rating after a victory: 3 stars with at least 80% of the Keep left, 2 with 40%, else 1.
func stars() -> int:
	var share := float(keep_health) / maxf(float(max_keep_health), 1.0)
	return 3 if share >= 0.8 else (2 if share >= 0.4 else 1)


func has_countdown() -> bool:
	return prep_seconds >= 0.0 and phase == Phase.BUILD


func step(delta: float) -> void:
	if phase == Phase.WON or phase == Phase.LOST:
		return
	workforce.step(delta)
	if _flow_dirty:
		_flow_timer -= delta
		if _flow_timer <= 0.0:
			_refresh_flow()
	if phase == Phase.BUILD:
		if prep_seconds >= 0.0:
			countdown -= delta
			if countdown <= 0.0:
				start_wave()
		return
	_wave_time += delta
	while not _pending.is_empty() and _pending[0].time <= _wave_time:
		var event: Dictionary = _pending.pop_front()
		_spawn(event.type, event.gate)
	_step_structures(delta)
	for i in range(enemies.size() - 1, -1, -1):
		var enemy := enemies[i]
		if enemy.hp <= 0.0:
			gold += int(enemy.def.get("reward", 0))
			state_changed.emit()
		if _step_enemy(enemy, delta):
			enemies.remove_at(i)
			enemy_removed.emit(enemy)
	_separate_crowd()
	for enemy in enemies:
		_keep_out_of_walls(enemy)
	if keep_health <= 0:
		phase = Phase.LOST
		state_changed.emit()
	elif _pending.is_empty() and enemies.is_empty():
		wave_index += 1
		if _flow_dirty:
			_refresh_flow()
		phase = Phase.WON if wave_index >= waves.size() else Phase.BUILD
		countdown = prep_seconds
		state_changed.emit()


func _spawn(type_id: String, gate_index: int) -> void:
	if not enemy_defs.has(type_id) or gates.is_empty():
		return
	if gate_index < 0 or gate_index >= gates.size():
		gate_index = _spawn_count % gates.size()
	var gate: Array = gates[gate_index]
	var cell: Vector2i = gate[_rng.randi_range(0, gate.size() - 1)]
	var scatter := Vector2(_rng.randf_range(-SPAWN_SCATTER, SPAWN_SCATTER), _rng.randf_range(-SPAWN_SCATTER, SPAWN_SCATTER))
	var enemy := Enemy.new(_spawn_count, type_id, enemy_defs[type_id], Vector2(cell) + Vector2(0.5, 0.5) + scatter)
	enemy.gate = gate_index
	enemy.lane = _rng.randf_range(-1.0, 1.0)
	_spawn_count += 1
	enemies.append(enemy)
	enemy_spawned.emit(enemy)


## Steers one enemy. Returns true when it left the board (reached the Keep or died).
## Enemies head the way their cell points, so a crowd keeps some width instead
## of walking single file.
func _step_enemy(enemy: Enemy, delta: float) -> bool:
	if enemy.hp <= 0.0:
		return true
	enemy.attacking = false
	enemy.previous_pos = enemy.pos
	var cell := enemy.occupied_cell()
	if cell == grid.keep or enemy.pos.distance_to(Vector2(grid.keep) + Vector2(0.5, 0.5)) <= KEEP_REACH:
		keep_health = maxi(keep_health - int(enemy.def.get("keep_damage", 1)), 0)
		state_changed.emit()
		return true
	# Follow the gate's shared route. Off that route (after the player rebuilt, or
	# when walled in) take the shortest open way; only a sealed-in enemy breaks things.
	if enemy.flying:
		var straight := (Vector2(grid.keep) + Vector2(0.5, 0.5) - enemy.pos).normalized()
		enemy.vel = enemy.vel.lerp(straight * enemy.speed, minf(1.0, TURN_RATE * delta))
		enemy.pos += enemy.vel * delta
		return false
	var shared: GateRoute = gate_routes[enemy.gate]
	var next: Vector2i = Grid.INVALID_CELL if enemy.sapper else shared.next(cell)
	var on_shared_route := next != Grid.INVALID_CELL
	if enemy.sapper:
		# Sappers weigh breaking against walking with their own strength, so they
		# cut through walls wherever that is quicker for them.
		next = flow.next_cell(cell, true, enemy.speed / maxf(enemy.structure_dps, 0.001))
	elif not on_shared_route:
		next = flow.next_cell(cell, not flow.has_solid_route(cell))
	var heading := Vector2.ZERO
	if next != cell:
		if grid.blocker_at(next) != null:
			if _distance_to_cell(enemy.pos, next) <= enemy.radius + ATTACK_REACH:
				enemy.attacking = true
				enemy.vel = Vector2.ZERO
				if not grid.damage(next, enemy.structure_dps * delta):
					_mark_flow_dirty()
				return false
			heading = (Vector2(next) + Vector2(0.5, 0.5) - enemy.pos).normalized()
		else:
			if enemy.recover_time > 0.0:
				# Stuck a moment ago: aim for the middle of the next cell, which
				# always gets around a corner, and skip the sideways drift.
				heading = (Vector2(next) + Vector2(0.5, 0.5) - enemy.pos).normalized()
			else:
				heading = Vector2(next - cell).normalized()
				if on_shared_route:
					heading = _drift_to_lane(enemy, shared, cell, heading)
	var pace := enemy.speed
	var underfoot = grid.structure_at(cell)
	if underfoot != null and underfoot.def.has("slow"):
		pace *= float(underfoot.def.slow)
	enemy.recover_time = maxf(enemy.recover_time - delta, 0.0)
	enemy.watch_time += delta
	if enemy.watch_time >= STALL_WATCH_SECONDS:
		if enemy.pos.distance_to(enemy.watch_pos) < pace * enemy.watch_time * STALL_SHARE:
			enemy.recover_time = STALL_RECOVER_SECONDS
		enemy.watch_pos = enemy.pos
		enemy.watch_time = 0.0
	enemy.vel = enemy.vel.lerp(heading * pace, minf(1.0, TURN_RATE * delta))
	enemy.pos += enemy.vel * delta
	return false


## In the open, enemies spread out beside the line instead of walking on it:
## each drifts toward its own lane, as long as the cell on that side is open
## and still within the lane width.
func _drift_to_lane(enemy: Enemy, shared: GateRoute, cell: Vector2i, heading: Vector2) -> Vector2:
	var have := shared.offset(cell)
	var drift := clampf(enemy.lane * GateRoute.LANE - have, -1.0, 1.0)
	if absf(drift) < 0.05 or not shared.runs_forward(cell):
		return heading
	var sideways := Vector2(-heading.y, heading.x) * signf(drift)
	var side_cell := cell + Vector2i(roundi(sideways.x), roundi(sideways.y))
	if not shared.runs_forward(side_cell) or absf(shared.offset(side_cell, INF)) > GateRoute.LANE:
		return heading
	# The side cell must really be the next lane over: closer to the wanted lane
	# and at the same stretch of the route, not another leg of a hairpin turn.
	var want := enemy.lane * GateRoute.LANE
	if absf(want - shared.offset(side_cell)) >= absf(want - have):
		return heading
	if absi(shared.progress(side_cell) - shared.progress(cell)) > 2:
		return heading
	# And it must head the same way. A side cell that steps back toward this one
	# (a lane ending at a rock or a corner) would trap the enemy between the two.
	if shared.next(side_cell) - side_cell != shared.next(cell) - cell:
		return heading
	return (heading + sideways * absf(drift) * LANE_PULL).normalized()


## Overlapping enemies push each other apart.
func _separate_crowd() -> void:
	if enemies.size() < 2:
		return
	var buckets := {}
	for enemy in enemies:
		enemy.push = Vector2.ZERO
		if enemy.flying:
			continue
		var cell := enemy.occupied_cell()
		if not buckets.has(cell):
			buckets[cell] = []
		buckets[cell].append(enemy)
	for enemy in enemies:
		if enemy.flying:
			continue
		var cell := enemy.occupied_cell()
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				for other: Enemy in buckets.get(cell + Vector2i(dx, dy), []):
					if other == enemy:
						continue
					var apart := enemy.pos - other.pos
					var wanted := (enemy.radius + other.radius) * CROWD_SPACING
					var distance := apart.length()
					if distance >= wanted:
						continue
					if distance < 0.0001:
						apart = Vector2.RIGHT.rotated(enemy.id * 2.4)
						distance = 1.0
					enemy.push += apart / distance * (wanted - distance) * 0.5
	for enemy in enemies:
		enemy.pos += enemy.push.limit_length(enemy.radius)


## Pushes an enemy out of rock, water, pits and blocking structures.
func _keep_out_of_walls(enemy: Enemy) -> void:
	if enemy.flying:
		return
	var cell := enemy.occupied_cell()
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var other := cell + Vector2i(dx, dy)
			if (dx == 0 and dy == 0) or grid.is_open(other):
				continue
			var nearest := Vector2(clampf(enemy.pos.x, other.x, other.x + 1.0), clampf(enemy.pos.y, other.y, other.y + 1.0))
			var apart := enemy.pos - nearest
			var distance := apart.length()
			if distance < enemy.radius and distance > 0.0001:
				enemy.pos += apart / distance * (enemy.radius - distance)
	if not grid.is_open(enemy.occupied_cell()):
		enemy.pos = enemy.previous_pos


func _distance_to_cell(point: Vector2, cell: Vector2i) -> float:
	var nearest := Vector2(clampf(point.x, cell.x, cell.x + 1.0), clampf(point.y, cell.y, cell.y + 1.0))
	return point.distance_to(nearest)


## Floor traps and ranged structures act on enemies.
func _step_structures(delta: float) -> void:
	if grid.structures.is_empty():
		return
	var by_cell := {}
	for enemy in enemies:
		var at := enemy.occupied_cell()
		if not by_cell.has(at):
			by_cell[at] = []
		by_cell[at].append(enemy)
	for cell: Vector2i in grid.structures:
		var structure: Dictionary = grid.structures[cell]
		var cooldown := float(structure.get("cooldown", 0.0))
		if cooldown > 0.0:
			structure["cooldown"] = cooldown - delta
			continue
		var def: Dictionary = structure.def
		if def.has("damage"):
			var hit := false
			for enemy: Enemy in by_cell.get(cell, []):
				if not enemy.flying:
					enemy.hp -= float(def.damage)
					hit = true
			if not hit:
				continue
			structure["cooldown"] = float(def.get("cooldown", 1.0))
			trap_triggered.emit(cell)
		elif def.has("attack"):
			var target := _pick_target(cell, structure.type, by_cell)
			if target == null:
				continue
			target.hp -= float(def.attack.get("damage", 0.0))
			structure["cooldown"] = float(def.attack.get("cooldown", 1.0))
			shot_fired.emit(cell, target)


## The living enemy in reach that is closest to the Keep.
func _pick_target(cell: Vector2i, type_id: String, by_cell: Dictionary) -> Enemy:
	var best: Enemy = null
	var best_distance := INF
	for covered in covered_cells(cell, type_id):
		for enemy: Enemy in by_cell.get(covered, []):
			if enemy.hp <= 0.0:
				continue
			var distance := enemy.pos.distance_to(Vector2(grid.keep)) if enemy.flying else flow.distance_to_keep(covered)
			if distance < best_distance:
				best_distance = distance
				best = enemy
	return best


func _on_structures_changed() -> void:
	workforce.sync()
	_refresh_flow()


func _on_delivered(resource: String, amount: int) -> void:
	stock[resource] = int(stock.get(resource, 0)) + amount
	state_changed.emit()


func _rebuild_gate_routes() -> void:
	gate_routes.clear()
	for gate in gates:
		gate_routes.append(GateRoute.new(grid, flow, gate[gate.size() / 2]))


func _mark_flow_dirty() -> void:
	if not _flow_dirty:
		_flow_dirty = true
		_flow_timer = FLOW_REFRESH_SECONDS


func _refresh_flow() -> void:
	_flow_dirty = false
	flow.recompute()
	_rebuild_gate_routes()
	routes_changed.emit()

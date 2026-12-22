extends RefCounted
## The player's workers. Every structure whose definition has a "gather" entry
## gets one worker, who walks out from the stronghold and then works unattended:
##   wood:  walk to the nearest tree in reach, fell it, carry the wood home, repeat
##   anything else (stone, iron, food): work at home and deliver at fixed intervals
## A weapon with a "crew" entry (ballista, mortar) gets one too; it is "manned", and
## can fire, once the worker has arrived.
## Workers need housing: with `capacity` set, buildings beyond it wait unstaffed.
## Deliveries arrive the moment the worker is back at its building.

const Grid = preload("res://scripts/core/grid.gd")
const Pathfinder = preload("res://scripts/core/pathfinder.gd")
const Worker = preload("res://scripts/sim/worker.gd")

signal worker_added(worker: Worker)
signal worker_removed(worker: Worker)
signal delivered(resource: String, amount: int)

const DEFAULT_SPEED := 2.5
const IDLE_RETRY_SECONDS := 2.0
## Search limit for the short walks between a building and its trees.
const LOCAL_SEARCH_CELLS := 1500
const TREES_TRIED_PER_SEARCH := 6

var grid: Grid
var workers: Array[Worker] = []
## Most workers that can be housed; below zero means no limit.
var capacity := -1
## Gathering buildings that have no worker because housing is full.
var unstaffed := 0
## Gathering buildings without a worker: cell -> "housing" (no free bed) or
## "route" (no way there from the stronghold).
var vacant: Dictionary = {}
## Work and walking speed factor; below 1 when the workers go hungry.
var pace := 1.0

var _claimed_trees: Dictionary = {}
var _retry := 0.0


func _init(target_grid: Grid) -> void:
	grid = target_grid


## Hires a worker for every new gathering building and dismisses the workers
## of buildings that are gone. Call after structures change.
func sync() -> void:
	var staffed := {}
	for i in range(workers.size() - 1, -1, -1):
		var worker := workers[i]
		var structure = grid.structure_at(worker.home)
		if structure == null or _job(structure.def).is_empty() or structure.def.has("crew") != worker.is_crew():
			_claimed_trees.erase(worker.tree)
			workers.remove_at(i)
			worker_removed.emit(worker)
		else:
			# An upgrade may have changed the numbers.
			worker.gather = _job(structure.def)
			staffed[worker.home] = true
	# Housing lost: the workers hired last leave first.
	while capacity >= 0 and workers.size() > capacity:
		var leaving: Worker = workers.pop_back()
		_claimed_trees.erase(leaving.tree)
		grid.structure_at(leaving.home).erase("manned")
		staffed.erase(leaving.home)
		worker_removed.emit(leaving)
	unstaffed = 0
	vacant.clear()
	for cell: Vector2i in grid.structures:
		var def: Dictionary = grid.structures[cell].def
		if not _job(def).is_empty() and not staffed.has(cell):
			if capacity >= 0 and workers.size() >= capacity:
				unstaffed += 1
				vacant[cell] = "housing"
			elif not _hire(cell, _job(def)):
				vacant[cell] = "route"


## Why the gathering building in this cell is not producing, or "" when it is:
## "housing", "route", "walking" (its worker is on the way) or "no_trees".
func status(cell: Vector2i) -> String:
	if vacant.has(cell):
		return vacant[cell]
	for worker in workers:
		if worker.home == cell:
			if worker.state == Worker.State.TO_HOME:
				return "walking"
			return "no_trees" if worker.is_idle() else ""
	return ""


## Buildings waiting for the given reason.
func vacant_count(reason: String) -> int:
	var count := 0
	for cell in vacant:
		if vacant[cell] == reason:
			count += 1
	return count


func idle_count() -> int:
	var count := 0
	for worker in workers:
		if worker.is_idle():
			count += 1
	return count


## Trees a wood building at this cell could reach with this gather definition.
func trees_in_reach(home: Vector2i, gather: Dictionary) -> Array[Vector2i]:
	var trees: Array[Vector2i] = []
	var radius := int(gather.get("radius", 0))
	for y in range(home.y - radius, home.y + radius + 1):
		for x in range(home.x - radius, home.x + radius + 1):
			var cell := Vector2i(x, y)
			if grid.in_bounds(cell) and grid.get_terrain(cell) == Grid.Terrain.TREE:
				trees.append(cell)
	return trees


## What the worker of this structure does; empty when it needs none.
static func _job(def: Dictionary) -> Dictionary:
	return def.get("gather", def.get("crew", {}))


## Workers who feed the economy rather than serve a weapon.
func gatherer_count() -> int:
	var count := 0
	for worker in workers:
		if not worker.is_crew():
			count += 1
	return count


func step(delta: float) -> void:
	# A felled tree or a sold wall may have opened the way to a cut-off building.
	_retry -= delta
	if _retry <= 0.0:
		_retry = IDLE_RETRY_SECONDS
		if vacant.values().has("route"):
			sync()
	delta *= pace
	for worker in workers:
		match worker.state:
			Worker.State.TO_HOME:
				if _walk(worker, delta):
					if worker.is_crew():
						worker.state = Worker.State.CREW
						grid.structure_at(worker.home)["manned"] = true
					elif worker.resource == "wood":
						worker.state = Worker.State.SEEK
					else:
						worker.state = Worker.State.MINE
						worker.timer = float(worker.gather.get("work_seconds", 5.0))
			Worker.State.SEEK:
				_seek_tree(worker)
			Worker.State.TO_TREE:
				if _walk(worker, delta):
					worker.state = Worker.State.CHOP
					worker.timer = float(worker.gather.get("work_seconds", 3.0))
			Worker.State.CHOP:
				worker.timer -= delta
				if worker.timer <= 0.0:
					_claimed_trees.erase(worker.tree)
					grid.fell_tree(worker.tree)
					worker.tree = Grid.INVALID_CELL
					worker.carrying = int(worker.gather.get("amount", 10))
					_set_path(worker, worker.home, LOCAL_SEARCH_CELLS)
					worker.state = Worker.State.RETURN
			Worker.State.RETURN:
				if _walk(worker, delta):
					delivered.emit(worker.resource, worker.carrying)
					worker.carrying = 0
					worker.state = Worker.State.SEEK
			Worker.State.MINE:
				worker.timer -= delta
				if worker.timer <= 0.0:
					worker.timer += float(worker.gather.get("work_seconds", 5.0))
					delivered.emit(worker.resource, int(worker.gather.get("amount", 8)))
			Worker.State.IDLE:
				worker.timer -= delta
				if worker.timer <= 0.0:
					worker.state = Worker.State.SEEK


## Sends a worker from the stronghold. Returns false, hiring nobody, when
## there is no way to the building.
func _hire(home: Vector2i, gather: Dictionary) -> bool:
	var worker := Worker.new()
	worker.home = home
	worker.gather = gather
	worker.resource = gather.get("resource", "")
	worker.pos = Vector2(grid.keep) + Vector2(0.5, 0.5)
	if not _set_path(worker, home, 1000000):
		return false
	worker.state = Worker.State.TO_HOME
	workers.append(worker)
	worker_added.emit(worker)
	return true


func _seek_tree(worker: Worker) -> void:
	var trees := trees_in_reach(worker.home, worker.gather)
	var home := worker.home
	trees.sort_custom(func(a: Vector2i, b: Vector2i): return (a - home).length_squared() < (b - home).length_squared())
	var tried := 0
	for tree in trees:
		if _claimed_trees.has(tree):
			continue
		var stand := _stand_cell(tree, worker.home)
		if stand == Grid.INVALID_CELL:
			continue
		tried += 1
		if _set_path(worker, stand, LOCAL_SEARCH_CELLS):
			worker.tree = tree
			_claimed_trees[tree] = true
			worker.state = Worker.State.TO_TREE
			return
		if tried >= TREES_TRIED_PER_SEARCH:
			break
	worker.state = Worker.State.IDLE
	worker.timer = IDLE_RETRY_SECONDS


## The walkable cell beside the tree that is closest to home, or INVALID_CELL.
func _stand_cell(tree: Vector2i, home: Vector2i) -> Vector2i:
	var best := Grid.INVALID_CELL
	var best_distance := INF
	for offset in Grid.NEIGHBORS:
		var cell: Vector2i = tree + offset
		if not grid.is_walkable(cell):
			continue
		var distance := float((cell - home).length_squared())
		if distance < best_distance:
			best_distance = distance
			best = cell
	return best


func _set_path(worker: Worker, to: Vector2i, max_cells: int) -> bool:
	var from := Vector2i(floori(worker.pos.x), floori(worker.pos.y))
	worker.path = Pathfinder.find_path(grid, from, to, max_cells)
	worker.path_index = 0
	return not worker.path.is_empty()


## Moves along the worker's path. Returns true once the end is reached.
func _walk(worker: Worker, delta: float) -> bool:
	var budget := float(worker.gather.get("speed", DEFAULT_SPEED)) * delta
	while worker.path_index < worker.path.size():
		var target := Vector2(worker.path[worker.path_index]) + Vector2(0.5, 0.5)
		var distance := worker.pos.distance_to(target)
		if distance > budget:
			worker.pos = worker.pos.move_toward(target, budget)
			return false
		worker.pos = target
		budget -= distance
		worker.path_index += 1
	return true

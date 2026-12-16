extends RefCounted
## Distance-to-Keep fields that every enemy follows.
##
## solid:  player structures are impassable. Used whenever a route exists.
## breach: player structures are passable at an extra cost proportional to their
##         hit points. Used only when the solid field has no route, so sealed-in
##         enemies chew through the cheapest spot. Level terrain is never passable.
##         Computed only when something asks for it.
##
## Steps go in eight directions. Diagonal steps are allowed only between open
## cells and never cut a corner. Call recompute() after every board change.

const Grid = preload("res://scripts/core/grid.gd")

const UNREACHABLE := 1.0e18
const DIAGONAL_COST := 1.4142135623730951
## How far, in cells, a crowd spills to either side of its route.
const CROWD_SPREAD := 2

const WALL := 0
const OPEN := 1
const BLOCKER := 2
const STEP_X: Array[int] = [0, 1, 0, -1, 1, 1, -1, -1]
const STEP_Y: Array[int] = [-1, 0, 1, 0, -1, 1, 1, -1]

var grid: Grid
## Extra path cost, in cells, per hit point of a structure that must be broken.
## Equals enemy move speed divided by enemy damage per second.
var breach_cost_per_hp := 0.2
var solid := PackedFloat64Array()

var _breach := PackedFloat64Array()
var _breach_ready := false
var _terrain_kind := PackedByteArray()
## Per cell: WALL, OPEN or BLOCKER, as of the last recompute().
var _kind := PackedByteArray()
## Per cell: cost of breaking the blocker there.
var _break_cost := PackedFloat64Array()
var _heap_cost := PackedFloat64Array()
var _heap_index := PackedInt32Array()


func _init(target_grid: Grid, cost_per_hp: float = 0.2) -> void:
	grid = target_grid
	breach_cost_per_hp = cost_per_hp
	_terrain_kind.resize(grid.width * grid.height)
	for y in grid.height:
		for x in grid.width:
			_terrain_kind[y * grid.width + x] = OPEN if grid.is_walkable(Vector2i(x, y)) else WALL
	recompute()


func recompute() -> void:
	_kind = _terrain_kind.duplicate()
	_break_cost.resize(_kind.size())
	for cell: Vector2i in grid.structures:
		var structure: Dictionary = grid.structures[cell]
		if structure.def.get("blocks_path", false):
			var index := grid.index(cell)
			_kind[index] = BLOCKER
			_break_cost[index] = float(structure.hp) * breach_cost_per_hp
	solid = _dijkstra(false)
	_breach_ready = false


func has_solid_route(cell: Vector2i) -> bool:
	return grid.in_bounds(cell) and solid[grid.index(cell)] < UNREACHABLE


func has_any_route(cell: Vector2i) -> bool:
	if not grid.in_bounds(cell):
		return false
	return solid[grid.index(cell)] < UNREACHABLE or _breach_field()[grid.index(cell)] < UNREACHABLE


## Walking cost from this cell to the Keep: the open route when one exists,
## otherwise the route that breaks through structures.
func distance_to_keep(cell: Vector2i) -> float:
	if not grid.in_bounds(cell):
		return UNREACHABLE
	var open_cost := solid[grid.index(cell)]
	return open_cost if open_cost < UNREACHABLE else _breach_field()[grid.index(cell)]


## Next cell toward the Keep, or the cell itself when there is nowhere to go.
## Picks the neighbor with the lowest total of its own entry cost plus its distance,
## so a tough structure next to the Keep is not mistaken for a shortcut.
func next_cell(cell: Vector2i, use_breach: bool) -> Vector2i:
	if cell == grid.keep or not grid.in_bounds(cell):
		return cell
	var field := _breach_field() if use_breach else solid
	var width := grid.width
	var index := cell.y * width + cell.x
	if field[index] >= UNREACHABLE:
		return cell
	var best := cell
	var best_cost := UNREACHABLE
	for direction in 8:
		var x := cell.x + STEP_X[direction]
		var y := cell.y + STEP_Y[direction]
		if x < 0 or y < 0 or x >= width or y >= grid.height:
			continue
		var neighbor := y * width + x
		var kind := _kind[neighbor]
		var cost: float
		if direction < 4:
			if kind == WALL or (kind == BLOCKER and not use_breach):
				continue
			cost = field[neighbor] + 1.0 + (_break_cost[neighbor] if kind == BLOCKER else 0.0)
			if cost >= best_cost:
				continue
		else:
			if kind != OPEN or _kind[index + STEP_X[direction]] != OPEN or _kind[index + STEP_Y[direction] * width] != OPEN:
				continue
			cost = field[neighbor] + DIAGONAL_COST
			if cost >= best_cost - 1e-9:
				continue
		best_cost = cost
		best = Vector2i(x, y)
	return best


## Predicted walk from a cell to the Keep.
## Returns { reachable, sealed, length, cells: Array[Vector2i], breaches: Array[Vector2i] }.
## sealed means no open route exists and the listed structures get broken on the way.
## length is the walking distance in cells.
func route(from: Vector2i) -> Dictionary:
	var cells: Array[Vector2i] = []
	var breaches: Array[Vector2i] = []
	var result := {"reachable": false, "sealed": false, "length": 0.0, "cells": cells, "breaches": breaches}
	if not has_any_route(from):
		return result
	var use_breach := not has_solid_route(from)
	result.reachable = true
	result.sealed = use_breach
	var current := from
	cells.append(current)
	var length := 0.0
	var guard := grid.width * grid.height
	while current != grid.keep and guard > 0:
		guard -= 1
		var next := next_cell(current, use_breach)
		if next == current:
			break
		length += Vector2(next - current).length()
		current = next
		cells.append(current)
		if use_breach and grid.blocker_at(current) != null:
			breaches.append(current)
	result.length = length
	return result


## Every cell a crowd starting on these cells is expected to walk over.
## The crowd spills CROWD_SPREAD cells to the sides of its route, and each
## spilled enemy follows its own way to the Keep, so the area forks where part
## of the crowd goes the other way around an obstacle.
## Empty when the start has no open route (sealed crowds funnel to the breach).
func crowd_area(starts: Array) -> Array[Vector2i]:
	var area: Array[Vector2i] = []
	var covered := {}
	for start: Vector2i in starts:
		if has_solid_route(start):
			_add_walk(start, covered, area)
	var depth := {}
	var frontier: Array[Vector2i] = area.duplicate()
	for cell in frontier:
		depth[cell] = 0
	var head := 0
	while head < frontier.size():
		var cell := frontier[head]
		head += 1
		if depth[cell] >= CROWD_SPREAD:
			continue
		for offset in Grid.NEIGHBORS:
			var side: Vector2i = cell + offset
			if depth.has(side) or not grid.in_bounds(side) or _kind[grid.index(side)] != OPEN:
				continue
			depth[side] = depth[cell] + 1
			frontier.append(side)
			_add_walk(side, covered, area)
	return area


func _add_walk(start: Vector2i, covered: Dictionary, area: Array[Vector2i]) -> void:
	var current := start
	while not covered.has(current):
		covered[current] = true
		area.append(current)
		var next := next_cell(current, false)
		if next == current:
			break
		current = next


func _breach_field() -> PackedFloat64Array:
	if not _breach_ready:
		_breach = _dijkstra(true)
		_breach_ready = true
	return _breach


func _dijkstra(allow_breach: bool) -> PackedFloat64Array:
	var width := grid.width
	var height := grid.height
	var dist := PackedFloat64Array()
	dist.resize(width * height)
	dist.fill(UNREACHABLE)
	if not grid.in_bounds(grid.keep):
		return dist
	_heap_cost.clear()
	_heap_index.clear()
	var keep_index := grid.index(grid.keep)
	dist[keep_index] = 0.0
	_heap_push(0.0, keep_index)
	while not _heap_cost.is_empty():
		var cost := _heap_cost[0]
		var index := _heap_index[0]
		_heap_pop()
		if cost > dist[index]:
			continue
		var kind := _kind[index]
		# A neighbor walking toward the Keep steps into this cell and pays for it.
		var straight := cost + 1.0 + (_break_cost[index] if kind == BLOCKER else 0.0)
		var diagonal := cost + DIAGONAL_COST
		var x := index % width
		var y := index / width
		for direction in 8:
			var nx := x + STEP_X[direction]
			var ny := y + STEP_Y[direction]
			if nx < 0 or ny < 0 or nx >= width or ny >= height:
				continue
			var neighbor := ny * width + nx
			var neighbor_kind := _kind[neighbor]
			if direction < 4:
				if neighbor_kind == WALL or (neighbor_kind == BLOCKER and not allow_breach):
					continue
				if straight < dist[neighbor]:
					dist[neighbor] = straight
					_heap_push(straight, neighbor)
			elif kind == OPEN and neighbor_kind == OPEN and diagonal < dist[neighbor]:
				if _kind[index + STEP_X[direction]] == OPEN and _kind[index + STEP_Y[direction] * width] == OPEN:
					dist[neighbor] = diagonal
					_heap_push(diagonal, neighbor)
	return dist


func _heap_push(cost: float, index: int) -> void:
	_heap_cost.append(cost)
	_heap_index.append(index)
	var i := _heap_cost.size() - 1
	while i > 0:
		var parent := (i - 1) >> 1
		if _heap_cost[parent] <= cost:
			break
		_heap_cost[i] = _heap_cost[parent]
		_heap_index[i] = _heap_index[parent]
		i = parent
	_heap_cost[i] = cost
	_heap_index[i] = index


func _heap_pop() -> void:
	var last := _heap_cost.size() - 1
	var cost := _heap_cost[last]
	var index := _heap_index[last]
	_heap_cost.resize(last)
	_heap_index.resize(last)
	if last == 0:
		return
	var i := 0
	while true:
		var child := 2 * i + 1
		if child >= last:
			break
		if child + 1 < last and _heap_cost[child + 1] < _heap_cost[child]:
			child += 1
		if _heap_cost[child] >= cost:
			break
		_heap_cost[i] = _heap_cost[child]
		_heap_index[i] = _heap_index[child]
		i = child
	_heap_cost[i] = cost
	_heap_index[i] = index

extends RefCounted
## Distance-to-Keep fields that every enemy follows.
##
## solid:  player structures are impassable. Used whenever a route exists.
## breach: player structures are passable at an extra cost proportional to their
##         hit points. Used only when the solid field has no route, so sealed-in
##         enemies chew through the cheapest spot. Level terrain is never passable.

const Grid = preload("res://scripts/core/grid.gd")

const UNREACHABLE := 1.0e18
const DIAGONAL_COST := 1.4142135623730951

var grid: Grid
## Extra path cost, in cells, per hit point of a structure that must be broken.
## Equals enemy move speed divided by enemy damage per second.
var breach_cost_per_hp := 0.2
var solid := PackedFloat64Array()
var breach := PackedFloat64Array()


func _init(target_grid: Grid, cost_per_hp: float = 0.2) -> void:
	grid = target_grid
	breach_cost_per_hp = cost_per_hp
	recompute()


func recompute() -> void:
	solid = _dijkstra(false)
	breach = _dijkstra(true)


func has_solid_route(cell: Vector2i) -> bool:
	return grid.in_bounds(cell) and solid[grid.index(cell)] < UNREACHABLE


func has_any_route(cell: Vector2i) -> bool:
	return grid.in_bounds(cell) and breach[grid.index(cell)] < UNREACHABLE


## Next cell toward the Keep, or the cell itself when there is nowhere to go.
## Picks the neighbor with the lowest total of its own entry cost plus its distance,
## so a tough structure next to the Keep is not mistaken for a shortcut.
## Diagonal steps are allowed only between open cells and never cut a corner.
func next_cell(cell: Vector2i, use_breach: bool) -> Vector2i:
	var field := breach if use_breach else solid
	if cell == grid.keep or not grid.in_bounds(cell) or field[grid.index(cell)] >= UNREACHABLE:
		return cell
	var best := cell
	var best_cost := UNREACHABLE
	for offset in Grid.NEIGHBORS:
		var neighbor: Vector2i = cell + offset
		var enter := _enter_cost(neighbor, use_breach)
		if enter < 0.0:
			continue
		var cost := field[grid.index(neighbor)] + enter
		if cost < best_cost:
			best_cost = cost
			best = neighbor
	for offset in Grid.DIAGONALS:
		var neighbor: Vector2i = cell + offset
		if not _diagonal_free(cell, offset):
			continue
		var cost := field[grid.index(neighbor)] + DIAGONAL_COST
		if cost < best_cost - 1e-9:
			best_cost = cost
			best = neighbor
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


## A diagonal step from cell by offset is allowed when the destination and both
## cells it squeezes between are open.
func _diagonal_free(cell: Vector2i, offset: Vector2i) -> bool:
	return grid.is_open(cell + offset) and grid.is_open(Vector2i(cell.x + offset.x, cell.y)) and grid.is_open(Vector2i(cell.x, cell.y + offset.y))


## Cost of stepping into a cell; negative when the cell cannot be entered.
func _enter_cost(cell: Vector2i, allow_breach: bool) -> float:
	if not grid.is_walkable(cell):
		return -1.0
	var blocker = grid.blocker_at(cell)
	if blocker == null:
		return 1.0
	if not allow_breach:
		return -1.0
	return 1.0 + float(blocker.hp) * breach_cost_per_hp


func _dijkstra(allow_breach: bool) -> PackedFloat64Array:
	var dist := PackedFloat64Array()
	dist.resize(grid.width * grid.height)
	dist.fill(UNREACHABLE)
	if not grid.in_bounds(grid.keep):
		return dist
	var heap_cost: Array[float] = []
	var heap_cell: Array[Vector2i] = []
	dist[grid.index(grid.keep)] = 0.0
	_heap_push(heap_cost, heap_cell, 0.0, grid.keep)
	while not heap_cost.is_empty():
		var cost: float = heap_cost[0]
		var cell: Vector2i = heap_cell[0]
		_heap_pop(heap_cost, heap_cell)
		if cost > dist[grid.index(cell)]:
			continue
		# A neighbor walking toward the Keep steps into this cell and pays for it.
		var next_cost := cost + _enter_cost(cell, allow_breach)
		for offset in Grid.NEIGHBORS:
			var neighbor: Vector2i = cell + offset
			if _enter_cost(neighbor, allow_breach) < 0.0:
				continue
			var neighbor_index: int = grid.index(neighbor)
			if next_cost < dist[neighbor_index]:
				dist[neighbor_index] = next_cost
				_heap_push(heap_cost, heap_cell, next_cost, neighbor)
		if not grid.is_open(cell):
			continue
		for offset in Grid.DIAGONALS:
			if not _diagonal_free(cell, offset):
				continue
			var neighbor: Vector2i = cell + offset
			var neighbor_index: int = grid.index(neighbor)
			if cost + DIAGONAL_COST < dist[neighbor_index]:
				dist[neighbor_index] = cost + DIAGONAL_COST
				_heap_push(heap_cost, heap_cell, cost + DIAGONAL_COST, neighbor)
	return dist


func _heap_push(costs: Array[float], cells: Array[Vector2i], cost: float, cell: Vector2i) -> void:
	costs.append(cost)
	cells.append(cell)
	var i := costs.size() - 1
	while i > 0:
		var parent := (i - 1) >> 1
		if costs[parent] <= costs[i]:
			break
		_heap_swap(costs, cells, i, parent)
		i = parent


func _heap_pop(costs: Array[float], cells: Array[Vector2i]) -> void:
	var last := costs.size() - 1
	_heap_swap(costs, cells, 0, last)
	costs.pop_back()
	cells.pop_back()
	var size := costs.size()
	var i := 0
	while true:
		var left := 2 * i + 1
		var right := left + 1
		var smallest := i
		if left < size and costs[left] < costs[smallest]:
			smallest = left
		if right < size and costs[right] < costs[smallest]:
			smallest = right
		if smallest == i:
			break
		_heap_swap(costs, cells, i, smallest)
		i = smallest


func _heap_swap(costs: Array[float], cells: Array[Vector2i], a: int, b: int) -> void:
	var cost := costs[a]
	costs[a] = costs[b]
	costs[b] = cost
	var cell := cells[a]
	cells[a] = cells[b]
	cells[b] = cell

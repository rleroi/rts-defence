extends RefCounted
## The single route every enemy from one spawn gate follows, so a crowd never
## forks around an obstacle: all of it takes the side the route takes.
##
## The line decides which side of each obstacle, which corner and which turn
## the crowd takes; enemies need not walk on it. Cells on the route step along
## it. Cells beside it (within LANE cells) walk parallel to it, so in the open
## the crowd is up to 2 * LANE + 1 cells wide and narrows only where walls do. Cells farther out, up to
## BAND cells, walk back toward the route. Cells outside the band are not
## covered: next() returns Grid.INVALID_CELL and the caller falls back to the
## shared flow field.

const Grid = preload("res://scripts/core/grid.gd")
const FlowField = preload("res://scripts/core/flow_field.gd")

## Enemies this many cells to either side of the line walk parallel to it.
const LANE := 3
## Enemies farther out, up to this many cells, walk back toward the line.
const BAND := 9

## As returned by FlowField.route(): reachable, sealed, length, cells, breaches.
var route: Dictionary = {}

var _next: Dictionary = {}
## cell -> signed distance from the line in cells; positive is to the right of travel.
var _offset: Dictionary = {}
## Cells whose step runs along the line (on it or parallel to it), not back toward it.
var _forward: Dictionary = {}
var _anchor: Dictionary = {}


func _init(grid: Grid, flow: FlowField, start: Vector2i) -> void:
	route = flow.route(start)
	var cells: Array[Vector2i] = route.cells
	if cells.size() < 2:
		return
	var anchor := {}  # cell -> index of the nearest route cell
	var depth := {}   # cell -> walking distance to the route
	var toward := {}  # cell -> neighbor one step closer to the route
	for i in cells.size():
		anchor[cells[i]] = i
		depth[cells[i]] = 0
		if i + 1 < cells.size():
			_next[cells[i]] = cells[i + 1]
			_forward[cells[i]] = true
	var frontier: Array[Vector2i] = cells.duplicate()
	var head := 0
	while head < frontier.size():
		var cell := frontier[head]
		head += 1
		if depth[cell] >= BAND:
			continue
		for offset in Grid.NEIGHBORS:
			var side: Vector2i = cell + offset
			if depth.has(side) or not grid.is_open(side):
				continue
			depth[side] = depth[cell] + 1
			anchor[side] = anchor[cell]
			toward[side] = cell
			frontier.append(side)
	for cell: Vector2i in toward:
		var index: int = anchor[cell]
		var step: Vector2i = toward[cell]
		var forward := false
		if depth[cell] <= LANE and index + 1 < cells.size():
			# Walk parallel to the route while that stays in the lane.
			var ahead: Vector2i = cell + (cells[index + 1] - cells[index])
			# Never trade progress for distance: a step that stays level with the
			# same stretch of route must not move away from it, or two cells could
			# send an enemy back and forth forever.
			if _can_step(grid, cell, ahead) and depth.get(ahead, BAND + 1) <= LANE \
					and (anchor[ahead] > index or (anchor[ahead] == index and depth[ahead] <= depth[cell])):
				step = ahead
				forward = true
		if not forward:
			# Parallel is blocked (the route turns, or an obstacle sits in the lane):
			# take the neighbor that is farther along the route and closest to it,
			# rather than shuffling sideways. Far-out cells must also close in.
			var depth_limit: int = LANE if depth[cell] <= LANE else depth[cell] - 1
			var best_depth := BAND + 1
			var best_anchor := index
			for offset in Grid.NEIGHBORS + Grid.DIAGONALS:
				var other: Vector2i = cell + offset
				if not anchor.has(other) or anchor[other] <= index or depth[other] > depth_limit:
					continue
				if not _can_step(grid, cell, other):
					continue
				if depth[other] < best_depth or (depth[other] == best_depth and anchor[other] > best_anchor):
					best_depth = depth[other]
					best_anchor = anchor[other]
					step = other
					forward = true
		_next[cell] = step
		if forward:
			_forward[cell] = true
		var along := cells[mini(index + 1, cells.size() - 1)] - cells[maxi(mini(index, cells.size() - 2), 0)]
		var across := Vector2(along).cross(Vector2(cell - cells[index]))
		_offset[cell] = float(depth[cell]) * (-1.0 if across < 0.0 else 1.0)
	_anchor = anchor


## True when an enemy may step from one cell to a neighboring open cell:
## diagonal steps must not cut a corner.
static func _can_step(grid: Grid, from: Vector2i, to: Vector2i) -> bool:
	if not grid.is_open(to):
		return false
	if from.x == to.x or from.y == to.y:
		return true
	return grid.is_open(Vector2i(to.x, from.y)) and grid.is_open(Vector2i(from.x, to.y))


## How far along the route this cell is: the index of its nearest route cell,
## or -1 outside the band. Never decreases as an enemy follows next().
func progress(cell: Vector2i) -> int:
	return _anchor.get(cell, -1)


## Signed distance of this cell from the line, in cells: 0 on the line, positive
## on one side, negative on the other. Cells outside the band return fallback.
func offset(cell: Vector2i, fallback: float = 0.0) -> float:
	if _next.has(cell) or cell == route.cells[-1]:
		return _offset.get(cell, 0.0)
	return fallback


## True when an enemy here moves along the line rather than back toward it.
## Sideways drift is only safe between two such cells; otherwise an enemy could
## bounce between a lane cell and a cell that sends it straight back.
func runs_forward(cell: Vector2i) -> bool:
	return _forward.has(cell)


## Next cell for an enemy standing here, or Grid.INVALID_CELL outside the band.
func next(cell: Vector2i) -> Vector2i:
	return _next.get(cell, Grid.INVALID_CELL)

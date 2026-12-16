extends RefCounted
## The single route every enemy from one spawn gate follows, so a crowd never
## forks around an obstacle: all of it takes the side the route takes.
##
## Cells on the route step along it. Cells beside it (within LANE cells) walk
## parallel to it, which gives the crowd some width. Cells farther out, up to
## BAND cells, walk back toward the route. Cells outside the band are not
## covered: next() returns Grid.INVALID_CELL and the caller falls back to the
## shared flow field.

const Grid = preload("res://scripts/core/grid.gd")
const FlowField = preload("res://scripts/core/flow_field.gd")

const LANE := 1
const BAND := 6

## As returned by FlowField.route(): reachable, sealed, length, cells, breaches.
var route: Dictionary = {}

var _next: Dictionary = {}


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
		var step: Vector2i = toward[cell]
		var index: int = anchor[cell]
		if depth[cell] <= LANE and index + 1 < cells.size():
			# Walk parallel to the route while that stays in the lane and moves forward.
			var direction := cells[index + 1] - cells[index]
			var ahead := cell + direction
			var straight := direction.x == 0 or direction.y == 0
			if grid.is_open(ahead) and depth.get(ahead, BAND) <= LANE and anchor[ahead] >= index:
				if straight or (grid.is_open(Vector2i(ahead.x, cell.y)) and grid.is_open(Vector2i(cell.x, ahead.y))):
					step = ahead
		_next[cell] = step


## Next cell for an enemy standing here, or Grid.INVALID_CELL outside the band.
func next(cell: Vector2i) -> Vector2i:
	return _next.get(cell, Grid.INVALID_CELL)

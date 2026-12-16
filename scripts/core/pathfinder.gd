extends RefCounted
## Shortest walk for the player's own workers. Workers are stopped by level
## terrain only (rock, water, pits, trees); they pass through player structures.

const Grid = preload("res://scripts/core/grid.gd")


## Cells from `from` to `to`, both included, or empty when there is no way or
## more than max_cells cells had to be searched. Steps go in eight directions
## and never cut a corner.
static func find_path(grid: Grid, from: Vector2i, to: Vector2i, max_cells: int = 1000000) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if not grid.is_walkable(from) or not grid.is_walkable(to):
		return path
	if from == to:
		path.append(from)
		return path
	var came_from := {from: from}
	var frontier: Array[Vector2i] = [from]
	var head := 0
	var found := false
	while head < frontier.size() and not found and frontier.size() <= max_cells:
		var cell := frontier[head]
		head += 1
		for offset in Grid.NEIGHBORS + Grid.DIAGONALS:
			var next: Vector2i = cell + offset
			if came_from.has(next) or not grid.is_walkable(next):
				continue
			if offset.x != 0 and offset.y != 0:
				if not grid.is_walkable(Vector2i(next.x, cell.y)) or not grid.is_walkable(Vector2i(cell.x, next.y)):
					continue
			came_from[next] = cell
			if next == to:
				found = true
				break
			frontier.append(next)
	if not found:
		return path
	var current := to
	while current != from:
		path.append(current)
		current = came_from[current]
	path.append(from)
	path.reverse()
	return path

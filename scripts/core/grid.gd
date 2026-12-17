extends RefCounted
## Logical game board: fixed level terrain plus player-built structures.
## Rock, water and pits never change. Trees block like rock until the player's
## woodcutters fell them, which leaves open floor.

signal structure_added(cell: Vector2i)
signal structure_removed(cell: Vector2i)
signal structure_damaged(cell: Vector2i)
## The structure was upgraded: its definition and level changed.
signal structure_changed(cell: Vector2i)
## A tree was felled; the cell is open floor now.
signal terrain_changed(cell: Vector2i)
## Structures were placed or removed.
signal changed

## PASS: the mountain pass behind a spawn gate, out to the rim of the map. Nobody walks or builds there, and it is not rock, so nothing can be mounted over a gate.
enum Terrain { FLOOR, ROCK, WATER, PIT, SPAWN, KEEP, RESOURCE_WOOD, RESOURCE_STONE, TREE, RESOURCE_IRON, PASS }

const NEIGHBORS: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
const DIAGONALS: Array[Vector2i] = [Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]
const INVALID_CELL := Vector2i(-1, -1)

var width: int
var height: int
var spawns: Array[Vector2i] = []
var keep := INVALID_CELL
## The stronghold covers its cell and this many cells around it each way
## (level header keep_size 3 -> 1). Nothing is built there; an enemy that
## steps onto any of it has reached the Keep.
var keep_reach := 0
## Vector2i -> { "type": String, "def": Dictionary, "level": int, "hp": float, "max_hp": float }
## def is the definition at the structure's level (upgrades already applied).
var structures: Dictionary = {}
## Structures larger than one cell ("footprint": [wide, deep] in their
## definition) are stored once, under their top-left cell; every other cell
## they cover is listed here: cell -> that top-left cell.
var parts: Dictionary = {}
## Goes up every time terrain changes, so caches can tell they are stale.
var terrain_version := 0
## Goes up every time a path-blocking structure is placed, removed or upgraded.
## Floor traps and the like do not change it, so pathing can skip them.
var blocker_version := 0

var _terrain := PackedInt32Array()


func _init(w: int, h: int) -> void:
	width = w
	height = h
	_terrain.resize(w * h)


static func cell_to_world(cell: Vector2i) -> Vector3:
	return Vector3(cell.x + 0.5, 0.0, cell.y + 0.5)


static func world_to_cell(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x), floori(point.z))


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func index(cell: Vector2i) -> int:
	return cell.y * width + cell.x


func get_terrain(cell: Vector2i) -> int:
	return _terrain[index(cell)]


func set_terrain(cell: Vector2i, terrain: int) -> void:
	_terrain[index(cell)] = terrain
	if terrain == Terrain.SPAWN and not spawns.has(cell):
		spawns.append(cell)
	elif terrain == Terrain.KEEP:
		keep = cell


## True when the level terrain itself lets enemies walk here (structures ignored).
func is_walkable(cell: Vector2i) -> bool:
	if not in_bounds(cell):
		return false
	var terrain := get_terrain(cell)
	return terrain != Terrain.ROCK and terrain != Terrain.WATER and terrain != Terrain.PIT and terrain != Terrain.TREE and terrain != Terrain.PASS


func in_keep(cell: Vector2i) -> bool:
	return keep != INVALID_CELL and maxi(absi(cell.x - keep.x), absi(cell.y - keep.y)) <= keep_reach


## The cell a structure is stored under, given any cell it covers (or the cell itself).
func origin(cell: Vector2i) -> Vector2i:
	return parts.get(cell, cell)


static func footprint(def: Dictionary) -> Vector2i:
	var size: Array = def.get("footprint", [1, 1])
	return Vector2i(int(size[0]), int(size[1]))


## Every cell a structure with this definition covers when stored under `cell`.
static func cells_of(cell: Vector2i, def: Dictionary) -> Array[Vector2i]:
	var size := footprint(def)
	var cells: Array[Vector2i] = []
	for dy in size.y:
		for dx in size.x:
			cells.append(cell + Vector2i(dx, dy))
	return cells


## Middle of that footprint in the world.
static func center_of(cell: Vector2i, def: Dictionary) -> Vector3:
	var size := footprint(def)
	return Vector3(cell.x + size.x * 0.5, 0.0, cell.y + size.y * 0.5)


func structure_at(cell: Vector2i):
	return structures.get(parts.get(cell, cell))


## The path-blocking structure in this cell, or null.
func blocker_at(cell: Vector2i):
	var structure = structures.get(parts.get(cell, cell))
	if structure != null and structure.def.get("blocks_path", false):
		return structure
	return null


## Empty string when the structure may be placed, otherwise the reason it may not.
func place_error(cell: Vector2i, def: Dictionary) -> String:
	if footprint(def) == Vector2i.ONE:
		return _cell_error(cell, def)
	# Larger than a cell: every cell it covers must take it, and none may be built on.
	for covered in cells_of(cell, def):
		if in_bounds(covered) and (structures.has(covered) or parts.has(covered)):
			return "Cell already occupied"
		var error := _cell_error(covered, def)
		if error != "":
			return error
	return ""


func _cell_error(cell: Vector2i, def: Dictionary) -> String:
	if not in_bounds(cell):
		return "Outside the map"
	if in_keep(cell):
		return "Cannot build on the Keep"
	if parts.has(cell):
		return "Cell already occupied"
	if structures.has(cell):
		return "" if can_mount(cell, def) else "Cell already occupied"
	var terrain := get_terrain(cell)
	var placement: String = def.get("placement", "floor")
	if placement == "wood":
		return "" if terrain == Terrain.RESOURCE_WOOD else "Must be built on a wood site"
	if placement == "stone":
		return "" if terrain == Terrain.RESOURCE_STONE else "Must be built on a stone site"
	if placement == "iron":
		return "" if terrain == Terrain.RESOURCE_IRON else "Must be built on an iron site"
	if placement == "rock":
		if terrain != Terrain.ROCK:
			return "Must be mounted on rock"
		for offset in NEIGHBORS:
			if is_walkable(cell + offset):
				return ""
		return "Needs open ground beside it"
	match terrain:
		Terrain.FLOOR:
			return ""
		Terrain.ROCK:
			return "Cannot build on rock"
		Terrain.WATER:
			return "Cannot build on water"
		Terrain.PIT:
			return "Cannot build over a pit"
		Terrain.SPAWN, Terrain.PASS:
			return "Cannot build on a spawn gate"
		Terrain.TREE:
			return "Trees in the way"
		Terrain.KEEP:
			return "Cannot build on the Keep"
		_:
			return "Only resource buildings fit here"


## True when this definition may stand on top of the structure already in the
## cell: its "mount" entry names that structure's type ({ "on": type id, ... })
## and nothing is mounted there yet.
func can_mount(cell: Vector2i, def: Dictionary) -> bool:
	var below = structures.get(cell)
	return below != null and not below.has("base") and def.get("mount", {}).get("on", "") == below.type and footprint(def) == Vector2i.ONE


## Takes a mounted structure off again and returns it; what it stood on stays,
## with the same share of health left. Null when nothing is mounted here.
func unmount(cell: Vector2i):
	cell = origin(cell)
	var structure = structures.get(cell)
	if structure == null or not structure.has("base"):
		return null
	var base: Dictionary = structure.base
	base.hp = base.max_hp * clampf(structure.hp / structure.max_hp, 0.0, 1.0)
	structures[cell] = base
	structure_changed.emit(cell)
	changed.emit()
	return structure


func place(cell: Vector2i, type_id: String, def: Dictionary) -> bool:
	if place_error(cell, def) != "":
		return false
	var health := float(def.get("health", 1.0))
	var below = structures.get(cell)
	if below != null:
		# Mounted: one structure with the health of both; the lower one is kept in "base".
		structures[cell] = {"type": type_id, "def": def, "level": 0, "hp": health + below.hp, "max_hp": health + below.max_hp, "base": below}
		structure_changed.emit(cell)
		changed.emit()
		return true
	structures[cell] = {"type": type_id, "def": def, "level": 0, "hp": health, "max_hp": health}
	for covered in cells_of(cell, def):
		if covered != cell:
			parts[covered] = cell
	if def.get("blocks_path", false):
		blocker_version += 1
	structure_added.emit(cell)
	changed.emit()
	return true


## Swaps in the definition of the next level. Extra health is added on top of
## what the structure has now.
func upgrade(cell: Vector2i, def: Dictionary) -> bool:
	cell = origin(cell)
	var structure = structures.get(cell)
	if structure == null:
		return false
	var health := float(def.get("health", 1.0))
	if structure.has("base"):
		health += float(structure.base.max_hp)
	structure.hp += maxf(health - structure.max_hp, 0.0)
	structure.max_hp = health
	structure.hp = minf(structure.hp, health)
	if def.get("blocks_path", false) or structure.def.get("blocks_path", false):
		blocker_version += 1
	structure.def = def
	structure.level = int(structure.get("level", 0)) + 1
	structure_changed.emit(cell)
	changed.emit()
	return true


## Removes and returns the structure in this cell, or null when the cell is empty.
func remove(cell: Vector2i):
	cell = origin(cell)
	var structure = structures.get(cell)
	if structure == null:
		return null
	structures.erase(cell)
	for covered in cells_of(cell, structure.def):
		parts.erase(covered)
	if structure.def.get("blocks_path", false):
		blocker_version += 1
	structure_removed.emit(cell)
	changed.emit()
	return structure


## Hurts the structure in this cell. Returns true when that destroyed it.
func damage(cell: Vector2i, amount: float) -> bool:
	cell = origin(cell)
	var structure = structures.get(cell)
	if structure == null:
		return false
	structure.hp -= amount
	if structure.hp <= 0.0:
		remove(cell)
		return true
	structure_damaged.emit(cell)
	return false


## True when enemies can stand here right now: walkable terrain and no blocking structure.
func is_open(cell: Vector2i) -> bool:
	return is_walkable(cell) and blocker_at(cell) == null


## Spawn cells grouped into gates: touching spawn cells form one gate.
func gates() -> Array[Array]:
	var result: Array[Array] = []
	var seen := {}
	for start in spawns:
		if seen.has(start):
			continue
		var gate: Array[Vector2i] = []
		var queue: Array[Vector2i] = [start]
		seen[start] = true
		while not queue.is_empty():
			var cell: Vector2i = queue.pop_back()
			gate.append(cell)
			for offset in NEIGHBORS:
				var neighbor: Vector2i = cell + offset
				if in_bounds(neighbor) and get_terrain(neighbor) == Terrain.SPAWN and not seen.has(neighbor):
					seen[neighbor] = true
					queue.append(neighbor)
		gate.sort()
		result.append(gate)
	return result


## Restores the structure in this cell to full health.
func repair(cell: Vector2i) -> void:
	cell = origin(cell)
	var structure = structures.get(cell)
	if structure != null:
		structure.hp = structure.max_hp
		structure_damaged.emit(cell)


## Turns a tree cell into open floor. Returns false when there is no tree.
func fell_tree(cell: Vector2i) -> bool:
	if not in_bounds(cell) or get_terrain(cell) != Terrain.TREE:
		return false
	_terrain[index(cell)] = Terrain.FLOOR
	terrain_version += 1
	terrain_changed.emit(cell)
	return true

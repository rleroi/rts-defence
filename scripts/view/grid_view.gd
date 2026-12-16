extends Node3D
## Draws the board. Level terrain is dark and heavy; player structures are warm
## coloured so the two never get confused.

const Grid = preload("res://scripts/core/grid.gd")

const FLOOR_COLOR := Color("59604a")
const ROCK_COLOR := Color("3a3d45")
const WATER_COLOR := Color("2f6fb0")
const PIT_COLOR := Color("0b0b0d")
const SPAWN_COLOR := Color("8a2f2a")
const KEEP_COLOR := Color("d9b23c")
const WOOD_COLOR := Color("2f5a33")
const STONE_COLOR := Color("9aa0a8")

var grid: Grid
var _structure_nodes: Dictionary = {}


func setup(target_grid: Grid) -> void:
	grid = target_grid
	_build_terrain()
	grid.structure_added.connect(_on_structure_added)
	grid.structure_removed.connect(_on_structure_removed)
	for cell in grid.structures:
		_on_structure_added(cell)


func _build_terrain() -> void:
	var by_terrain := {}
	for y in grid.height:
		for x in grid.width:
			var cell := Vector2i(x, y)
			var terrain: int = grid.get_terrain(cell)
			if not by_terrain.has(terrain):
				by_terrain[terrain] = []
			by_terrain[terrain].append(cell)

	var floor_size := Vector3(0.96, 0.1, 0.96)
	_add_layer(by_terrain.get(Grid.Terrain.FLOOR, []), floor_size, -0.05, FLOOR_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.SPAWN, []), floor_size, -0.05, SPAWN_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.KEEP, []), floor_size, -0.05, KEEP_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.RESOURCE_WOOD, []), floor_size, -0.05, WOOD_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.RESOURCE_STONE, []), floor_size, -0.05, STONE_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.ROCK, []), Vector3(1.0, 1.3, 1.0), 0.65, ROCK_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.WATER, []), Vector3(1.0, 0.1, 1.0), -0.2, WATER_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.PIT, []), Vector3(1.0, 0.1, 1.0), -0.6, PIT_COLOR)
	# Landmarks standing on their tiles.
	_add_layer(by_terrain.get(Grid.Terrain.KEEP, []), Vector3(0.7, 1.0, 0.7), 0.5, KEEP_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.RESOURCE_WOOD, []), Vector3(0.3, 0.5, 0.3), 0.25, WOOD_COLOR.darkened(0.3))
	_add_layer(by_terrain.get(Grid.Terrain.RESOURCE_STONE, []), Vector3(0.45, 0.3, 0.45), 0.15, STONE_COLOR.darkened(0.3))


func _add_layer(cells: Array, size: Vector3, center_y: float, color: Color) -> void:
	if cells.is_empty():
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = cells.size()
	for i in cells.size():
		var origin := Grid.cell_to_world(cells[i]) + Vector3(0.0, center_y, 0.0)
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, origin))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	add_child(instance)


func _on_structure_added(cell: Vector2i) -> void:
	var structure = grid.structure_at(cell)
	if structure == null:
		return
	var def: Dictionary = structure.def
	var height := float(def.get("height", 0.7))
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(str(def.get("color", "b5803c")))
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.9, height, 0.9)
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = Grid.cell_to_world(cell) + Vector3(0.0, height * 0.5, 0.0)
	add_child(node)
	_structure_nodes[cell] = node


func _on_structure_removed(cell: Vector2i) -> void:
	var node = _structure_nodes.get(cell)
	if node != null:
		node.queue_free()
		_structure_nodes.erase(cell)

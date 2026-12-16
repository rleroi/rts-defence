extends Node3D
## Draws the board. Level terrain is dark and heavy; player structures are warm
## coloured so the two never get confused.

const Grid = preload("res://scripts/core/grid.gd")
const Models = preload("res://scripts/view/models.gd")

const FLOOR_COLOR := Color("59604a")
const ROCK_COLOR := Color("3a3d45")
const WATER_COLOR := Color("2f6fb0")
const PIT_COLOR := Color("0b0b0d")
const SPAWN_COLOR := Color("8a2f2a")
const KEEP_COLOR := Color("d9b23c")
const WOOD_COLOR := Color("2f5a33")
const STONE_COLOR := Color("9aa0a8")
const TREE_COLOR := Color("1f4d2b")
const IRON_COLOR := Color("b0623a")
const LEVEL_PIP_COLOR := Color("ffd84a")
const TREE_HEIGHT := 1.5
const ROCK_HEIGHT := 1.3
const HEALTH_FULL := Color("4fd65a")
const HEALTH_LOW := Color("e0392b")

var grid: Grid
var _structure_nodes: Dictionary = {}
var _trees: MultiMesh
var _tree_index: Dictionary = {}  # cell -> instance in _trees


func setup(target_grid: Grid) -> void:
	grid = target_grid
	_build_terrain()
	grid.structure_added.connect(_on_structure_added)
	grid.structure_removed.connect(_on_structure_removed)
	grid.structure_damaged.connect(_on_structure_damaged)
	grid.structure_changed.connect(_on_structure_changed)
	grid.terrain_changed.connect(_on_terrain_changed)
	for cell in grid.structures:
		_on_structure_added(cell)
	var keep_model := Models.find("keep")
	if keep_model != null:
		var keep := MeshInstance3D.new()
		keep.mesh = keep_model
		keep.position = Grid.cell_to_world(grid.keep)
		add_child(keep)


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
	# Trees stand on ordinary floor, which shows once they are felled.
	_add_layer(by_terrain.get(Grid.Terrain.TREE, []), floor_size, -0.05, FLOOR_COLOR)
	_add_trees(by_terrain.get(Grid.Terrain.TREE, []))
	_add_layer(by_terrain.get(Grid.Terrain.SPAWN, []), floor_size, -0.05, SPAWN_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.KEEP, []), floor_size, -0.05, KEEP_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.RESOURCE_WOOD, []), floor_size, -0.05, WOOD_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.RESOURCE_STONE, []), floor_size, -0.05, STONE_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.RESOURCE_IRON, []), floor_size, -0.05, IRON_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.RESOURCE_IRON, []), Vector3(0.4, 0.35, 0.4), 0.17, IRON_COLOR.darkened(0.35))
	_add_layer(by_terrain.get(Grid.Terrain.ROCK, []), Vector3(1.0, ROCK_HEIGHT, 1.0), ROCK_HEIGHT * 0.5, ROCK_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.WATER, []), Vector3(1.0, 0.1, 1.0), -0.2, WATER_COLOR)
	_add_layer(by_terrain.get(Grid.Terrain.PIT, []), Vector3(1.0, 0.1, 1.0), -0.6, PIT_COLOR)
	# Landmarks standing on their tiles.
	if Models.find("keep") == null:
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


func _add_trees(cells: Array) -> void:
	if cells.is_empty():
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = TREE_COLOR
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = 0.46
	mesh.height = TREE_HEIGHT
	mesh.radial_segments = 7
	mesh.material = material
	_trees = MultiMesh.new()
	_trees.transform_format = MultiMesh.TRANSFORM_3D
	_trees.mesh = mesh
	_trees.instance_count = cells.size()
	for i in cells.size():
		# Vary size a little by position so a forest does not look stamped.
		var scale := 0.8 + 0.4 * fposmod(sin(cells[i].x * 12.9898 + cells[i].y * 78.233) * 43758.5453, 1.0)
		var origin := Grid.cell_to_world(cells[i]) + Vector3(0.0, TREE_HEIGHT * scale * 0.5, 0.0)
		_trees.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, scale, 1.0)), origin))
		_tree_index[cells[i]] = i
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = _trees
	add_child(instance)


func _on_terrain_changed(cell: Vector2i) -> void:
	if _tree_index.has(cell):
		# A felled tree: shrink its instance to nothing.
		_trees.set_instance_transform(_tree_index[cell], Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3.ZERO))
		_tree_index.erase(cell)


func _on_structure_added(cell: Vector2i) -> void:
	var structure = grid.structure_at(cell)
	if structure == null:
		return
	var def: Dictionary = structure.def
	var height := float(def.get("height", 0.7))
	var width := float(def.get("width", 0.9))
	# Rock-mounted structures sit on top of the rock block.
	var base_y := ROCK_HEIGHT if grid.get_terrain(cell) == Grid.Terrain.ROCK else 0.0
	var node := MeshInstance3D.new()
	# Height of the model's top above the node's origin, for the bar and the pips.
	var top := height * 0.5
	var model := Models.find(structure.type)
	if model != null:
		node.mesh = model
		node.position = Grid.cell_to_world(cell) + Vector3(0.0, base_y, 0.0)
		top = model.get_aabb().end.y
	else:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(str(def.get("color", "b5803c")))
		var mesh := BoxMesh.new()
		mesh.size = Vector3(width, height, width)
		mesh.material = material
		node.mesh = mesh
		node.position = Grid.cell_to_world(cell) + Vector3(0.0, base_y + height * 0.5, 0.0)
	add_child(node)
	_structure_nodes[cell] = node
	# Health bar, hidden until the structure takes damage.
	var bar_material := StandardMaterial3D.new()
	bar_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(0.8, 0.07, 0.14)
	bar_mesh.material = bar_material
	var bar := MeshInstance3D.new()
	bar.name = "HealthBar"
	bar.mesh = bar_mesh
	bar.position = Vector3(0.0, top + 0.25, 0.0)
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.visible = false
	node.add_child(bar)
	# One bright pip on top per upgrade level.
	var level := int(structure.get("level", 0))
	for i in level:
		var pip_material := StandardMaterial3D.new()
		pip_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pip_material.albedo_color = LEVEL_PIP_COLOR
		var pip_mesh := BoxMesh.new()
		pip_mesh.size = Vector3(0.16, 0.1, 0.16)
		pip_mesh.material = pip_material
		var pip := MeshInstance3D.new()
		pip.mesh = pip_mesh
		pip.position = Vector3((i - (level - 1) * 0.5) * 0.24, top + 0.06, 0.0)
		pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(pip)
	_on_structure_damaged(cell)


## Upgraded: rebuild the model from the new definition.
func _on_structure_changed(cell: Vector2i) -> void:
	_on_structure_removed(cell)
	_on_structure_added(cell)


func _on_structure_removed(cell: Vector2i) -> void:
	var node = _structure_nodes.get(cell)
	if node != null:
		node.queue_free()
		_structure_nodes.erase(cell)


func _on_structure_damaged(cell: Vector2i) -> void:
	var node = _structure_nodes.get(cell)
	var structure = grid.structure_at(cell)
	if node == null or structure == null:
		return
	var fraction := clampf(structure.hp / structure.max_hp, 0.0, 1.0)
	var bar: MeshInstance3D = node.get_node("HealthBar")
	bar.visible = fraction < 1.0
	bar.scale.x = maxf(fraction, 0.02)
	bar.mesh.material.albedo_color = HEALTH_LOW.lerp(HEALTH_FULL, fraction)

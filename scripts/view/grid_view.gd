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
## A mounted tower sits this far down between the merlons of its wall.
const MOUNT_SINK := 0.2
## Under the trees the same grass, darker.
const FOREST_TINT := Color(0.62, 0.68, 0.6)
## Water surface under ground level, and how many cells the edge mask reaches.
const WATER_LEVEL := -0.03
const MASK_REACH := 2
const GRASS_DARK := Color("34462a")
const GRASS_LIGHT := Color("485a30")
## How dark the cell borders are drawn with a build tool in hand, and how fast they come and go.
const GRID_LINES := 0.2
const GRID_FADE_SECONDS := 0.2
const ARM_NAME := "Arm"
const HEALTH_FULL := Color("4fd65a")
const HEALTH_LOW := Color("e0392b")

var grid: Grid
var _structure_nodes: Dictionary = {}
var _trees: MultiMesh
var _tree_index: Dictionary = {}  # cell -> instance in _trees


var _grid_materials: Array[ShaderMaterial] = []
var _grid_shown := false
var _grid_tween: Tween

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

	var grass := _ground(GRASS_DARK, GRASS_LIGHT)
	_paint(grass, Color.WHITE)
	_add_ground(by_terrain.get(Grid.Terrain.FLOOR, []), grass)
	# Trees stand on darker forest floor, which shows once they are felled.
	var forest_floor := _ground(Color("3f4a30"), Color("4d4a2e"))
	_paint(forest_floor, FOREST_TINT)
	_add_ground(by_terrain.get(Grid.Terrain.TREE, []), forest_floor)
	_add_trees(by_terrain.get(Grid.Terrain.TREE, []))
	_add_ground(by_terrain.get(Grid.Terrain.SPAWN, []), _ground(SPAWN_COLOR, SPAWN_COLOR.darkened(0.3), 2.0))
	_add_ground(by_terrain.get(Grid.Terrain.KEEP, []), _ground(KEEP_COLOR.darkened(0.2), KEEP_COLOR.darkened(0.4), 2.0))
	_add_ground(by_terrain.get(Grid.Terrain.RESOURCE_WOOD, []), _ground(WOOD_COLOR, WOOD_COLOR.darkened(0.2), 2.0))
	_add_ground(by_terrain.get(Grid.Terrain.RESOURCE_STONE, []), _ground(STONE_COLOR.darkened(0.25), STONE_COLOR.darkened(0.45), 1.5))
	_add_ground(by_terrain.get(Grid.Terrain.RESOURCE_IRON, []), _ground(IRON_COLOR.darkened(0.35), Color("5a4c44"), 1.5))
	var rock := Models.terrain("rock", {"height": ROCK_HEIGHT})
	if rock != null and Models.texture("rock") != null and Models.texture("cliff") != null:
		rock.set_shader_parameter("textured", true)
		rock.set_shader_parameter("top_texture", Models.texture("rock"))
		rock.set_shader_parameter("side_texture", Models.texture("cliff"))
	# Rock: blocks along the edges, where the sides show; only a top face inside the mass.
	var rock_material: Material = rock if rock != null else _flat(ROCK_COLOR)
	var edge: Array = []
	var inside: Array = []
	for cell: Vector2i in by_terrain.get(Grid.Terrain.ROCK, []):
		var buried := true
		for offset in Grid.NEIGHBORS:
			var beside: Vector2i = cell + offset
			if grid.in_bounds(beside) and grid.get_terrain(beside) != Grid.Terrain.ROCK:
				buried = false
				break
		(inside if buried else edge).append(cell)
	_add_layer(edge, Vector3(1.0, ROCK_HEIGHT, 1.0), ROCK_HEIGHT * 0.5, rock_material)
	_add_ground(inside, rock_material, ROCK_HEIGHT)
	var water := Models.terrain("water")
	# Water lies just under the ground: its own shader draws the bank.
	_add_ground(by_terrain.get(Grid.Terrain.WATER, []), water if water != null else _flat(WATER_COLOR), WATER_LEVEL)
	var mask := _terrain_mask()
	var edged: Array = _grid_materials.duplicate()
	edged.append_array([rock, water])
	for material: ShaderMaterial in edged:
		if material != null:
			material.set_shader_parameter("terrain_mask", mask)
			material.set_shader_parameter("map_size", Vector2(grid.width, grid.height))
			material.set_shader_parameter("mask_reach", float(MASK_REACH))
	# Pits: a sunken, near-black floor with dark walls down to it.
	var chasm := Models.terrain("ground", {"color_a": PIT_COLOR, "color_b": Color("1c1a22"), "patch_size": 1.5, "grid_lines": 0.0, "speckle": 0.3})
	_add_layer(by_terrain.get(Grid.Terrain.PIT, []), Vector3(1.0, 1.0, 1.0), -0.85, chasm if chasm != null else _flat(PIT_COLOR))
	# Landmarks standing on their tiles.
	if Models.find("keep") == null:
		_add_layer(by_terrain.get(Grid.Terrain.KEEP, []), Vector3(0.7, 1.0, 0.7), 0.5, _flat(KEEP_COLOR))
	_add_layer(by_terrain.get(Grid.Terrain.RESOURCE_WOOD, []), Vector3(0.3, 0.5, 0.3), 0.25, _flat(WOOD_COLOR.darkened(0.3)))
	_add_landmarks(by_terrain.get(Grid.Terrain.RESOURCE_STONE, []), "site_stone", Vector3(0.45, 0.3, 0.45), STONE_COLOR.darkened(0.3))
	_add_landmarks(by_terrain.get(Grid.Terrain.RESOURCE_IRON, []), "site_iron", Vector3(0.4, 0.35, 0.4), IRON_COLOR.darkened(0.35))


## One pixel per cell: how far it is to the edge of water (red) and of rock
## (green), counted in cells up to MASK_REACH, 0.5 on the edge and more inside.
## The terrain shaders read it smoothed, to draw banks, foam and worn rims.
func _terrain_mask() -> ImageTexture:
	var image := Image.create(grid.width, grid.height, false, Image.FORMAT_RG8)
	var water := _edge_distances(Grid.Terrain.WATER)
	var rock := _edge_distances(Grid.Terrain.ROCK)
	for y in grid.height:
		for x in grid.width:
			var i := y * grid.width + x
			image.set_pixel(x, y, Color(0.5 + water[i] / (2.0 * MASK_REACH), 0.5 + rock[i] / (2.0 * MASK_REACH), 0.0))
	return ImageTexture.create_from_image(image)


## Per cell, the distance from its middle to the nearest edge of this terrain:
## positive inside it, negative outside, no further than MASK_REACH.
func _edge_distances(terrain: int) -> PackedFloat32Array:
	var size := grid.width * grid.height
	var inside := PackedByteArray()
	inside.resize(size)
	for y in grid.height:
		for x in grid.width:
			inside[y * grid.width + x] = 1 if grid.get_terrain(Vector2i(x, y)) == terrain else 0
	var steps := PackedInt32Array()
	steps.resize(size)
	steps.fill(-1)
	var frontier: Array[Vector2i] = []
	var around: Array[Vector2i] = []
	around.append_array(Grid.NEIGHBORS)
	around.append_array(Grid.DIAGONALS)
	# Cells that touch the other kind are half a cell from the edge.
	for y in grid.height:
		for x in grid.width:
			for offset in around:
				var beside := Vector2i(x, y) + offset
				if grid.in_bounds(beside) and inside[beside.y * grid.width + beside.x] != inside[y * grid.width + x]:
					steps[y * grid.width + x] = 0
					frontier.append(Vector2i(x, y))
					break
	for step in range(1, MASK_REACH):
		var next: Array[Vector2i] = []
		for cell in frontier:
			for offset in around:
				var beside := cell + offset
				if grid.in_bounds(beside) and steps[beside.y * grid.width + beside.x] < 0:
					steps[beside.y * grid.width + beside.x] = step
					next.append(beside)
		frontier = next
	var distances := PackedFloat32Array()
	distances.resize(size)
	for i in size:
		var far := float(MASK_REACH) if steps[i] < 0 else minf(steps[i] + 0.5, MASK_REACH)
		distances[i] = far if inside[i] == 1 else -far
	return distances


func _flat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	return material


## Patchy ground in two colours; plain colour when the shader is missing.
## Gives a ground material the painted grass and earth, if the game has them.
func _paint(material: Material, tint: Color) -> void:
	if material is ShaderMaterial and Models.texture("grass") != null and Models.texture("dirt") != null:
		material.set_shader_parameter("textured", true)
		material.set_shader_parameter("grass_texture", Models.texture("grass"))
		material.set_shader_parameter("earth_texture", Models.texture("dirt"))
		material.set_shader_parameter("tint", tint)


func _ground(color_a: Color, color_b: Color, patch_size: float = 7.0) -> Material:
	var material := Models.terrain("ground", {"color_a": color_a, "color_b": color_b, "patch_size": patch_size, "grid_lines": 0.0})
	if material == null:
		return _flat(color_a)
	_grid_materials.append(material)
	return material


## The build grid on the ground: drawn only while it is of use (a build tool in
## hand), fading in and out.
func show_grid(shown: bool) -> void:
	if shown == _grid_shown:
		return
	_grid_shown = shown
	if _grid_tween != null:
		_grid_tween.kill()
	_grid_tween = create_tween()
	_grid_tween.tween_method(_set_grid_lines, GRID_LINES if not shown else 0.0, GRID_LINES if shown else 0.0, GRID_FADE_SECONDS)


func _set_grid_lines(strength: float) -> void:
	for material in _grid_materials:
		material.set_shader_parameter("grid_lines", strength)


## A model on each cell, turned by position so they do not look stamped;
## a plain block when the model is missing.
func _add_landmarks(cells: Array, model_name: String, size: Vector3, color: Color) -> void:
	var model := Models.find(model_name)
	if model == null:
		_add_layer(cells, size, size.y * 0.5, _flat(color))
		return
	if cells.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = model
	multimesh.instance_count = cells.size()
	for i in cells.size():
		var turn := _scatter(cells[i]) * TAU
		multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, turn), Grid.cell_to_world(cells[i])))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	add_child(instance)


## A fixed pseudo-random number from 0 to 1 for a cell.
func _scatter(cell: Vector2i) -> float:
	return fposmod(sin(cell.x * 12.9898 + cell.y * 78.233) * 43758.5453, 1.0)


## One flat tile per cell, facing up. Two triangles instead of a box, and no
## shadow pass: ground does not shade anything.
func _add_ground(cells: Array, material: Material, height: float = 0.0) -> void:
	if cells.is_empty():
		return
	var mesh := PlaneMesh.new()
	mesh.size = Vector2.ONE
	mesh.material = material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = cells.size()
	for i in cells.size():
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Grid.cell_to_world(cells[i]) + Vector3(0.0, height, 0.0)))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _add_layer(cells: Array, size: Vector3, center_y: float, material: Material) -> void:
	if cells.is_empty():
		return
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
	var model := Models.find("tree")
	var mesh: Mesh = model
	if model == null:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.46
		cone.height = TREE_HEIGHT
		cone.radial_segments = 7
		cone.material = _flat(TREE_COLOR)
		mesh = cone
	_trees = MultiMesh.new()
	_trees.transform_format = MultiMesh.TRANSFORM_3D
	_trees.mesh = mesh
	_trees.instance_count = cells.size()
	for i in cells.size():
		# Vary size and turn a little by position so a forest does not look stamped.
		var scale := 0.8 + 0.4 * _scatter(cells[i])
		var basis := Basis(Vector3.UP, _scatter(cells[i] + Vector2i(7, 3)) * TAU).scaled(Vector3(1.0, scale, 1.0))
		# The model stands on its origin; the fallback cone is centred on it.
		var lift := 0.0 if model != null else TREE_HEIGHT * scale * 0.5
		_trees.set_instance_transform(i, Transform3D(basis, Grid.cell_to_world(cells[i]) + Vector3(0.0, lift, 0.0)))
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
	var below: MeshInstance3D = null
	if structure.has("base"):
		# Mounted: what it stands on is drawn underneath and lifts it up.
		var base_model := Models.find(structure.base.type)
		var base_height := float(structure.base.def.get("height", 1.0))
		below = MeshInstance3D.new()
		if base_model != null:
			below.mesh = base_model
			base_height = base_model.get_aabb().end.y - MOUNT_SINK
		else:
			var block := BoxMesh.new()
			block.size = Vector3(1.0, base_height, 1.0)
			block.material = _flat(Color(str(structure.base.def.get("color", "cfc6ac"))))
			below.mesh = block
			below.position.y = base_height * 0.5
		below.position.y -= base_y + base_height if model != null else base_y + base_height + height * 0.5
		base_y += base_height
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
	if below != null:
		node.add_child(below)
	_structure_nodes[cell] = node
	if def.get("connects", false):
		_link(cell)
		for offset in Grid.NEIGHBORS:
			_link(cell + offset)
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
	for offset in Grid.NEIGHBORS:
		_link(cell + offset)


## Structures marked "connects" (barricades) are drawn joined to neighbours of
## their own type: a post with one arm toward each of them, from the models
## "<type>_post" and "<type>_arm" (the arm points along +X). One standing
## alone, or a type without those models, keeps its ordinary model.
func _link(cell: Vector2i) -> void:
	var node: MeshInstance3D = _structure_nodes.get(cell)
	var structure = grid.structure_at(cell)
	if node == null or structure == null or not structure.def.get("connects", false):
		return
	var post := Models.find("%s_post" % structure.type)
	var arm := Models.find("%s_arm" % structure.type)
	if post == null or arm == null:
		return
	for child in node.get_children():
		if child.name.begins_with(ARM_NAME):
			node.remove_child(child)
			child.queue_free()
	var sides: Array[Vector2i] = []
	for offset in Grid.NEIGHBORS:
		var other = grid.structure_at(cell + offset)
		if other != null and other.type == structure.type and _structure_nodes.has(cell + offset):
			sides.append(offset)
	node.mesh = Models.find(structure.type) if sides.is_empty() else post
	for side in sides:
		var piece := MeshInstance3D.new()
		piece.name = "%s_%d_%d" % [ARM_NAME, side.x, side.y]
		piece.mesh = arm
		# Board y runs along world z; the arm model points along +x.
		piece.rotation.y = atan2(-float(side.y), float(side.x))
		node.add_child(piece)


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

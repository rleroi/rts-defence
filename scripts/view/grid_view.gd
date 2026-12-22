extends Node3D
## Draws the board. Level terrain is dark and heavy; player structures are warm
## coloured so the two never get confused.

const Grid = preload("res://scripts/core/grid.gd")
const Models = preload("res://scripts/view/models.gd")
## How far behind the middle of its weapon a worker stands.
const CREW_BEHIND := 0.42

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
## The pass beyond the rim of the map: how far it is drawn, and its rock walls.
const PASS_COLOR := Color("6a583c")
const PASS_LENGTH := 18.0
const PASS_WALL := 6.0
const PASS_WALL_HEIGHT := 1.3
## Models are made for one cell. On more cells they are stretched: this share of the
## width, and this share of that in height so they do not tower.
const LARGE_FILL := 0.95
const LARGE_RISE := 0.7
const SITE_FILL := 0.9
const FULL_SIZE_WIDTH := 1.3
## Roads worn along the enemy routes: half their width in cells.
const ROAD_HALF_WIDTH := 1.1
## An instance put out of sight.
const GONE := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)
## Rock: how far the top edge leans in from the foot, how much lower its rim may sit.
const ROCK_LEAN := 0.2
const ROCK_RIM_DROP := 0.16
## Trees: models to mix (those that exist), and small things strewn on open ground:
## [model, one cell in this many].
const TREE_MODELS := ["tree", "tree_b", "tree_c"]
const STREWN := [["scatter_tuft", 5], ["scatter_flowers", 23], ["scatter_stone", 29], ["scatter_bush", 37]]
## Share of the cells at the foot of rock that have a crag lying there.
const CRAG_SHARE := 0.22
## Trees and small things are drawn in blocks of this many cells a side.
const CHUNK := 12
const GRASS_DARK := Color("34462a")
const GRASS_LIGHT := Color("485a30")
## How dark the cell borders are drawn with a build tool in hand, and how fast they come and go.
const GRID_LINES := 0.2
const GRID_FADE_SECONDS := 0.2
const ARM_NAME := "Arm"
## Structures with parts that move, from the models "<type>_base" and
## "<type>_<part>" (tools/models/, moving()). at: where the part's pivot sits
## in the model (as given there, turned to the game's axes). kind:
##   spin    turns while the trap is cutting and runs down after (speed in radians per second)
##   aim     turns toward what it shoots at and kicks back (the part points along +Z)
##   load    rides on the part before it: gone with the shot, slides back in (by)
##   pop     lies "by" lower and jumps up when the trap goes off
##   hinge   swings open or shut by "angle" about "axis" when the trap goes off
##   flare   flames that shoot up from a low burn (low: their height at rest)
##   swing   swings out about its pivot toward the side it strikes
##   thrust  is driven out by "by" toward the side it strikes (points along +Z)
##   launch  vanishes when it strikes and grows back
##   turn    turns all the time (speed), about "axis"
##   sway    turns slowly to and fro (angle, speed)
const MOVING := {
	"blade_wheel": [{"part": "part", "kind": "spin", "speed": 10.0}],
	"ballista": [{"part": "part", "kind": "aim", "at": Vector3(0.0, 0.55, 0.0), "kick": 0.14}, {"part": "bolt", "kind": "load", "by": 0.3}],
	"mortar": [{"part": "part", "kind": "aim", "at": Vector3(0.0, 0.14, 0.0), "kick": 0.1}],
	"archer_post": [{"part": "part", "kind": "aim", "at": Vector3(0.0, 0.88, 0.06), "kick": 0.03}],
	"spike_trap": [{"part": "part", "kind": "pop", "by": 0.34}],
	"trapdoor": [{"part": "part", "kind": "hinge", "at": Vector3(-0.385, 0.06, 0.0), "axis": Vector3.FORWARD, "angle": 1.45},
			{"part": "part_b", "kind": "hinge", "at": Vector3(0.385, 0.06, 0.0), "axis": Vector3.FORWARD, "angle": -1.45}],
	"snare": [{"part": "part", "kind": "hinge", "at": Vector3(0.0, 0.05, 0.0), "axis": Vector3.RIGHT, "angle": 1.3},
			{"part": "part_b", "kind": "hinge", "at": Vector3(0.0, 0.05, 0.0), "axis": Vector3.RIGHT, "angle": -1.3}],
	"fire_vent": [{"part": "part", "kind": "flare", "low": 0.32}],
	"swing_log": [{"part": "part", "kind": "swing", "at": Vector3(0.0, 0.98, 0.0)}],
	"push_plate": [{"part": "part", "kind": "thrust", "by": 0.75}],
	"boulder": [{"part": "part", "kind": "launch", "at": Vector3(0.0, 0.46, 0.0)}],
	"farm": [{"part": "part", "kind": "turn", "at": Vector3(0.6, 0.74, 0.02), "axis": Vector3.BACK, "speed": 0.55}],
	"quarry": [{"part": "part", "kind": "sway", "at": Vector3(0.66, 0.74, -0.4), "angle": 0.35, "speed": 0.5}],
}
## How long a part takes to settle after it went off, how fast aiming parts turn.
const MOVE_SECONDS := 0.9
const AIM_TURN := 9.0
const SWING_ANGLE := 1.35
const SWING_SPEED := 9.0
const HEALTH_FULL := Color("4fd65a")
const HEALTH_LOW := Color("e0392b")

var grid: Grid
var _structure_nodes: Dictionary = {}
var _trees: MultiMesh
var _tree_index: Dictionary = {}  # cell -> instance in _trees


var _grid_materials: Array[ShaderMaterial] = []
var _grid_shown := false
var _routes: Array = []
var _stumps: MultiMesh
var _site_index: Dictionary = {}  # top-left cell of a site -> [MultiMesh, instance, transform]
var _stump_index: Dictionary = {}  # cell -> instance in _stumps
var _felled := 0
var _scatter_index: Dictionary = {}  # cell -> [MultiMesh, instance]
var _grid_tween: Tween
## Game speed, set by the game scene: 0 while paused.
var time_scale := 1.0
var _moving: Dictionary = {}  # cell -> { parts: [{ node, rule }], left, yaw, side, time }
var _clock := 0.0

## `routes`: the enemy routes of the untouched level (sim.routes()), worn into the ground as roads.
func setup(target_grid: Grid, routes: Array = []) -> void:
	grid = target_grid
	_routes = routes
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
		if Models.texture("crag") != null:
			rock.set_shader_parameter("crag_texture", Models.texture("crag"))
			rock.set_shader_parameter("has_crag", true)
	var rock_material: Material = rock if rock != null else _flat(ROCK_COLOR)
	_add_rock(by_terrain.get(Grid.Terrain.ROCK, []), rock_material)
	_add_crags(by_terrain.get(Grid.Terrain.FLOOR, []))
	_add_strewn(by_terrain.get(Grid.Terrain.FLOOR, []))
	_add_passes(by_terrain.get(Grid.Terrain.PASS, []), rock_material)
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


## One pixel per cell: how far it is to the edge of water (red), of rock (green)
## and of the roads along the enemy routes (blue), counted in cells up to MASK_REACH, 0.5 on the edge and more inside.
## The terrain shaders read it smoothed, to draw banks, foam and worn rims.
func _terrain_mask() -> ImageTexture:
	var image := Image.create(grid.width, grid.height, false, Image.FORMAT_RGB8)
	var road := _road_distances()
	var water := _edge_distances(Grid.Terrain.WATER)
	var rock := _edge_distances(Grid.Terrain.ROCK)
	for y in grid.height:
		for x in grid.width:
			var i := y * grid.width + x
			image.set_pixel(x, y, Color(0.5 + water[i] / (2.0 * MASK_REACH), 0.5 + rock[i] / (2.0 * MASK_REACH), 0.5 + road[i] / (2.0 * MASK_REACH)))
	return ImageTexture.create_from_image(image)


## Per cell, how far inside a road it lies: ROAD_HALF_WIDTH on a route's line,
## falling off to either side, negative beyond the verge.
func _road_distances() -> PackedFloat32Array:
	var distances := PackedFloat32Array()
	distances.resize(grid.width * grid.height)
	distances.fill(-float(MASK_REACH))
	var reach := int(ceil(ROAD_HALF_WIDTH + MASK_REACH))
	for route in _routes:
		for on_route: Vector2i in route.get("cells", []):
			for y in range(maxi(on_route.y - reach, 0), mini(on_route.y + reach + 1, grid.height)):
				for x in range(maxi(on_route.x - reach, 0), mini(on_route.x + reach + 1, grid.width)):
					var inside := ROAD_HALF_WIDTH - Vector2(x - on_route.x, y - on_route.y).length()
					var i := y * grid.width + x
					distances[i] = clampf(maxf(distances[i], inside), -MASK_REACH, MASK_REACH)
	return distances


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


## Rock as one mesh: flat on top, the sides leaning in unevenly from the foot,
## so a mass of rock reads as a crag and a single cell as a boulder. The foot
## stays exactly on the cell borders: that is where enemies and buildings stop.
func _add_rock(cells: Array, material: Material) -> void:
	if cells.is_empty():
		return
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cell: Vector2i in cells:
		var top: Array[Vector3] = []
		var foot: Array[Vector3] = []
		for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			top.append(_rock_corner(cell + corner))
			foot.append(Vector3(cell.x + corner.x, 0.0, cell.y + corner.y))
		_face(tool, top[0], top[1], top[2], Vector3.UP)
		_face(tool, top[0], top[2], top[3], Vector3.UP)
		# Sides only where the rock ends. Corners run 0,1,2,3 around the cell; side i joins i and i + 1.
		for side in 4:
			var out: Vector2i = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)][side]
			if _is_rock(cell + out):
				continue
			var next := (side + 1) % 4
			var outward := Vector3(out.x, 0.0, out.y)
			_face(tool, foot[side], foot[next], top[next], outward)
			_face(tool, foot[side], top[next], top[side], outward)
	var mesh := tool.commit()
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	add_child(instance)


## The mountain pass behind each gate: trodden earth on its cells and on out
## beyond the rim of the map, between two walls of rock, into the dark.
func _add_passes(cells: Array, rock_material: Material) -> void:
	if cells.is_empty():
		return
	var earth := _ground(PASS_COLOR, PASS_COLOR.darkened(0.2), 3.0)
	_add_ground(cells, earth)
	# One run per side of the map: the cells on that rim, grouped where they touch.
	for side: Vector2i in Grid.NEIGHBORS:
		var on_rim: Array = cells.filter(func(cell: Vector2i) -> bool: return not grid.in_bounds(cell + side))
		on_rim.sort()
		var start := 0
		while start < on_rim.size():
			var end := start
			while end + 1 < on_rim.size() and (on_rim[end + 1] - on_rim[end]).length_squared() == 1:
				end += 1
			var first: Vector2i = on_rim[start]
			var last: Vector2i = on_rim[end]
			var middle := (Grid.cell_to_world(first) + Grid.cell_to_world(last)) * 0.5
			var out := Vector3(side.x, 0.0, side.y)
			var across := Vector3(absf(side.y), 0.0, absf(side.x))
			var wide := float(end - start + 1)
			var floor_mesh := PlaneMesh.new()
			floor_mesh.size = Vector2(wide if side.x == 0 else PASS_LENGTH, PASS_LENGTH if side.x == 0 else wide)
			floor_mesh.material = earth
			var floor_part := MeshInstance3D.new()
			floor_part.mesh = floor_mesh
			floor_part.position = middle + out * (0.5 + PASS_LENGTH * 0.5)
			add_child(floor_part)
			for flank in [-1.0, 1.0]:
				var wall_mesh := BoxMesh.new()
				var thick := PASS_WALL
				wall_mesh.size = Vector3(thick if side.x == 0 else PASS_LENGTH, PASS_WALL_HEIGHT, PASS_LENGTH if side.x == 0 else thick)
				wall_mesh.material = rock_material
				var wall := MeshInstance3D.new()
				wall.mesh = wall_mesh
				wall.position = middle + out * (0.5 + PASS_LENGTH * 0.5) + across * flank * (wide * 0.5 + thick * 0.5) + Vector3(0.0, PASS_WALL_HEIGHT * 0.5, 0.0)
				add_child(wall)
			start = end + 1


## Rock, or beyond the map (so rock at the rim of the map has no wall there).
func _is_rock(cell: Vector2i) -> bool:
	return not grid.in_bounds(cell) or grid.get_terrain(cell) == Grid.Terrain.ROCK


## Where the top of the rock has its corner at this grid corner: pushed away
## from every cell around it that is not rock, by an uneven amount.
func _rock_corner(corner: Vector2i) -> Vector3:
	var away := Vector2.ZERO
	for offset in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
		if not _is_rock(corner + offset):
			away += Vector2(corner) - (Vector2(corner + offset) + Vector2(0.5, 0.5))
	if away.is_zero_approx():
		return Vector3(corner.x, ROCK_HEIGHT, corner.y)
	var lean := ROCK_LEAN * (0.45 + 1.1 * _scatter(corner))
	var drop := ROCK_RIM_DROP * _scatter(corner + Vector2i(5, 11))
	return Vector3(corner.x + signf(away.x) * lean, ROCK_HEIGHT - drop, corner.y + signf(away.y) * lean)


## One flat-shaded triangle facing `outward`.
func _face(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3) -> void:
	var normal := (b - a).cross(c - a).normalized()
	if normal.dot(outward) < 0.0:
		var swap := b
		b = c
		c = swap
		normal = -normal
	# Counterclockwise seen from outside now; Godot's front faces run clockwise.
	for point in [a, c, b]:
		tool.set_normal(normal)
		tool.add_vertex(point)


## Tufts, stones and bushes on a share of the open cells, gone once something is built there.
## Many of one model on the board, in one MultiMesh per block of CHUNK by CHUNK
## cells: blocks out of sight are skipped and far ones drawn coarser.
## items: [cell, transform]; index gets cell -> [multimesh, instance].
func _add_in_chunks(mesh: Mesh, items: Array, index: Dictionary, shadows: bool) -> void:
	var chunks := {}
	for item: Array in items:
		var chunk: Vector2i = item[0] / CHUNK
		if not chunks.has(chunk):
			chunks[chunk] = []
		chunks[chunk].append(item)
	for chunk in chunks:
		var here: Array = chunks[chunk]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.instance_count = here.size()
		for i in here.size():
			multimesh.set_instance_transform(i, here[i][1])
			index[here[i][0]] = [multimesh, i]
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		if not shadows:
			instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)


func _add_strewn(cells: Array) -> void:
	for entry in STREWN:
		var model := Models.find(entry[0])
		if model == null:
			continue
		var chosen: Array = []
		for cell: Vector2i in cells:
			if not grid.in_keep(cell) and not _scatter_index.has(cell) and int(_scatter(cell + Vector2i(entry[1], 3)) * entry[1]) == 0:
				chosen.append(cell)
		if chosen.is_empty():
			continue
		var items: Array = []
		for cell: Vector2i in chosen:
			var size := 0.7 + 0.6 * _scatter(cell + Vector2i(2, 9))
			var basis := Basis(Vector3.UP, _scatter(cell + Vector2i(4, 1)) * TAU).scaled(Vector3.ONE * size)
			var nudge := Vector3(_scatter(cell + Vector2i(8, 2)) - 0.5, 0.0, _scatter(cell + Vector2i(1, 6)) - 0.5) * 0.5
			items.append([cell, Transform3D(basis, Grid.cell_to_world(cell) + nudge)])
		_add_in_chunks(model, items, _scatter_index, false)


## Broken rock lying against the foot of cliffs, on some of the open cells beside them.
func _add_crags(cells: Array) -> void:
	var model := Models.find("scatter_crag")
	if model == null:
		return
	var items: Array = []
	for cell: Vector2i in cells:
		if _scatter_index.has(cell) or grid.in_keep(cell) or _scatter(cell + Vector2i(21, 8)) > CRAG_SHARE:
			continue
		for offset: Vector2i in Grid.NEIGHBORS:
			if _same_terrain(cell + offset, Grid.Terrain.ROCK):
				var basis := Basis(Vector3.UP, _scatter(cell + Vector2i(4, 12)) * TAU).scaled(Vector3.ONE * (0.75 + 0.6 * _scatter(cell + Vector2i(6, 2))))
				items.append([cell, Transform3D(basis, Grid.cell_to_world(cell) + Vector3(offset.x, 0.0, offset.y) * 0.46)])
				break
	_add_in_chunks(model, items, _scatter_index, true)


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
	# A site is a block of cells; one model stands on the whole block, as large as it.
	var terrain: int = grid.get_terrain(cells[0]) if not cells.is_empty() else -1
	var blocks: Array = []
	for cell: Vector2i in cells:
		if _same_terrain(cell + Vector2i(-1, 0), terrain) or _same_terrain(cell + Vector2i(0, -1), terrain):
			continue
		var wide := 1
		while _same_terrain(cell + Vector2i(wide, 0), terrain):
			wide += 1
		var deep := 1
		while _same_terrain(cell + Vector2i(0, deep), terrain):
			deep += 1
		blocks.append([cell, Vector2i(wide, deep)])
	if blocks.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = model
	multimesh.instance_count = blocks.size()
	for i in blocks.size():
		var cell: Vector2i = blocks[i][0]
		var span: Vector2i = blocks[i][1]
		# Quarter turns only: the block is square to the grid.
		var turn := floorf(_scatter(cell) * 4.0) * PI * 0.5
		var grown := Basis(Vector3.UP, turn).scaled(Vector3(span.x, (span.x + span.y) * 0.5, span.y) * SITE_FILL)
		var placed := Transform3D(grown, Vector3(cell.x + span.x * 0.5, 0.0, cell.y + span.y * 0.5))
		multimesh.set_instance_transform(i, placed)
		_site_index[cell] = [multimesh, i, placed]
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	add_child(instance)


func _same_terrain(cell: Vector2i, terrain: int) -> bool:
	return grid.in_bounds(cell) and grid.get_terrain(cell) == terrain


## How a model is stretched for a structure that covers more cells. Models
## made at the full size already (wider than a cell and a bit) are left alone.
static func model_scale(def: Dictionary, model: Mesh = null) -> Vector3:
	var size := Grid.footprint(def)
	if size == Vector2i.ONE or (model != null and model.get_aabb().size.x > FULL_SIZE_WIDTH):
		return Vector3.ONE
	return Vector3(size.x * LARGE_FILL, (size.x + size.y) * 0.5 * LARGE_RISE, size.y * LARGE_FILL)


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
	var meshes: Array[Mesh] = []
	for model_name: String in TREE_MODELS:
		var model := Models.find(model_name)
		if model != null:
			meshes.append(model)
	var has_models := not meshes.is_empty()
	if not has_models:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.46
		cone.height = TREE_HEIGHT
		cone.radial_segments = 7
		cone.material = _flat(TREE_COLOR)
		meshes.append(cone)
	# One MultiMesh per kind of tree; which kind stands where is fixed by the cell.
	var by_kind: Array = []
	for mesh in meshes:
		by_kind.append([])
	for cell: Vector2i in cells:
		by_kind[int(_scatter(cell + Vector2i(13, 5)) * meshes.size()) % meshes.size()].append(cell)
	for kind in meshes.size():
		var standing: Array = by_kind[kind]
		if standing.is_empty():
			continue
		var items: Array = []
		for cell: Vector2i in standing:
			# Size, turn and place vary by position so a forest does not look stamped.
			var tall := 0.8 + 0.5 * _scatter(cell)
			var wide := 0.85 + 0.3 * _scatter(cell + Vector2i(3, 17))
			var basis := Basis(Vector3.UP, _scatter(cell + Vector2i(7, 3)) * TAU).scaled(Vector3(wide, tall, wide))
			var nudge := Vector3(_scatter(cell + Vector2i(9, 4)) - 0.5, 0.0, _scatter(cell + Vector2i(2, 15)) - 0.5) * 0.3
			# The models stand on their origin; the fallback cone is centred on it.
			var lift := 0.0 if has_models else TREE_HEIGHT * tall * 0.5
			items.append([cell, Transform3D(basis, Grid.cell_to_world(cell) + nudge + Vector3(0.0, lift, 0.0))])
		_add_in_chunks(meshes[kind], items, _tree_index, true)
	# A stump for every tree, out of sight until it is felled.
	var stump := Models.find("stump")
	if stump != null:
		_stumps = MultiMesh.new()
		_stumps.transform_format = MultiMesh.TRANSFORM_3D
		_stumps.mesh = stump
		_stumps.instance_count = cells.size()
		for i in cells.size():
			_stumps.set_instance_transform(i, GONE)
		var stumps := MultiMeshInstance3D.new()
		stumps.multimesh = _stumps
		stumps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(stumps)


func _on_terrain_changed(cell: Vector2i) -> void:
	if _tree_index.has(cell):
		# A felled tree: its instance shrinks to nothing and a stump takes its place.
		var tree: Array = _tree_index[cell]
		var stood: Transform3D = tree[0].get_instance_transform(tree[1])
		tree[0].set_instance_transform(tree[1], GONE)
		_tree_index.erase(cell)
		if _stumps != null:
			_stumps.set_instance_transform(_felled, Transform3D(Basis(Vector3.UP, _scatter(cell) * TAU), stood.origin))
			_stump_index[cell] = _felled
			_felled += 1


func _on_structure_added(cell: Vector2i) -> void:
	var structure = grid.structure_at(cell)
	if structure == null:
		return
	# Whatever lay or stood there makes way; a deposit is covered by its quarry or mine.
	for covered in Grid.cells_of(cell, structure.def):
		if _scatter_index.has(covered):
			_scatter_index[covered][0].set_instance_transform(_scatter_index[covered][1], GONE)
			_scatter_index.erase(covered)
		if _stump_index.has(covered):
			_stumps.set_instance_transform(_stump_index[covered], GONE)
			_stump_index.erase(covered)
		if _site_index.has(covered):
			_site_index[covered][0].set_instance_transform(_site_index[covered][1], GONE)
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
	var rules: Array = MOVING.get(structure.type, [])
	var still_model := Models.find(structure.type + "_base") if not rules.is_empty() else null
	if model != null:
		node.mesh = still_model if still_model != null else model
		if still_model != null:
			var parts: Array = []
			for rule: Dictionary in rules:
				var part := MeshInstance3D.new()
				part.mesh = Models.find("%s_%s" % [structure.type, rule.part])
				# What is loaded into a weapon rides on it.
				(parts[-1].node if rule.kind == "load" else node).add_child(part)
				parts.append({"node": part, "rule": rule})
			_moving[cell] = {"parts": parts, "left": 0.0, "yaw": 0.0, "side": 0.0, "time": _scatter(cell) * TAU}
			_pose(_moving[cell], 0.0)
		node.position = Grid.center_of(cell, def) + Vector3(0.0, base_y, 0.0)
		node.scale = model_scale(def, model)
		top = model.get_aabb().end.y
	else:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(str(def.get("color", "b5803c")))
		var mesh := BoxMesh.new()
		mesh.size = Vector3(width, height, width)
		mesh.material = material
		node.mesh = mesh
		node.position = Grid.center_of(cell, def) + Vector3(0.0, base_y + height * 0.5, 0.0)
		node.scale = Vector3(Grid.footprint(def).x, 1.0, Grid.footprint(def).y)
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
	# A deposit shows again once nothing stands on it.
	for at in [cell, cell + Vector2i(1, 0), cell + Vector2i(0, 1), cell + Vector2i(1, 1)]:
		if _site_index.has(at) and grid.structure_at(at) == null:
			_site_index[at][0].set_instance_transform(_site_index[at][1], _site_index[at][2])
	var node = _structure_nodes.get(cell)
	if node != null:
		node.queue_free()
		_structure_nodes.erase(cell)
	_moving.erase(cell)
	for offset in Grid.NEIGHBORS:
		_link(cell + offset)


## The trap or tower at this cell went off: its moving parts play their move,
## toward the first of the cells that were hit where that matters.
func strike(cell: Vector2i, hit_cells: Array = []) -> void:
	var moving = _moving.get(grid.origin(cell))
	if moving == null:
		return
	moving.left = MOVE_SECONDS
	if not hit_cells.is_empty():
		var way: Vector2i = hit_cells[0] - cell
		moving.side = atan2(float(way.x), float(way.y))


## The tower at this cell shot at this enemy (anything with `pos` in cells and
## `hp`): its moving part faces it at once, so the shot leaves the way it
## points, kicks back, and keeps following that enemy until the next shot.
func aim(cell: Vector2i, enemy) -> void:
	var moving = _moving.get(grid.origin(cell))
	if moving == null or moving.parts[0].rule.kind != "aim":
		return
	var part: MeshInstance3D = moving.parts[0].node
	moving["target"] = enemy
	moving.yaw = _yaw_to(part, enemy)
	part.rotation.y = moving.yaw
	moving.left = MOVE_SECONDS


## Where the worker who serves the weapon in this cell stands: { place, yaw }, on
## top of the wall when it is mounted, always behind the way it points.
func crew_stand(cell: Vector2i) -> Dictionary:
	var node: MeshInstance3D = _structure_nodes.get(cell)
	if node == null:
		return {}
	var yaw := 0.0
	if _moving.has(cell):
		yaw = _moving[cell].parts[0].node.rotation.y
	var lift := node.position.y if grid.structures[cell].has("base") else 0.0
	return {"place": Vector3(node.position.x - sin(yaw) * CREW_BEHIND, lift, node.position.z - cos(yaw) * CREW_BEHIND), "yaw": yaw + PI}


func _yaw_to(part: MeshInstance3D, enemy) -> float:
	var from: Vector3 = part.global_position
	return atan2(enemy.pos.x - from.x, enemy.pos.y - from.z)


func _process(delta: float) -> void:
	delta *= time_scale
	if delta <= 0.0:
		return
	_clock += delta
	Models.set_clock(_clock)
	for cell in _moving:
		var moving: Dictionary = _moving[cell]
		var kind: String = moving.parts[0].rule.kind
		if moving.left <= 0.0 and kind != "aim" and kind != "turn" and kind != "sway":
			continue
		moving.left = maxf(moving.left - delta, 0.0)
		if kind == "aim":
			var part: MeshInstance3D = moving.parts[0].node
			var target = moving.get("target")
			if target != null and target.hp > 0.0:
				moving.yaw = _yaw_to(part, target)
			elif moving.left <= 0.0 and absf(angle_difference(part.rotation.y, moving.yaw)) < 0.001:
				continue
			part.rotation.y = lerp_angle(part.rotation.y, moving.yaw, minf(1.0, AIM_TURN * delta))
		_pose(moving, delta)


## Puts the moving parts where they belong "left" seconds before they are at rest again.
func _pose(moving: Dictionary, delta: float) -> void:
	var left: float = moving.left / MOVE_SECONDS
	# Time since it went off, 0 to 1.
	var gone := 1.0 - left
	# Out at once with a little overshoot, held for a moment, then easing back.
	var out := smoothstep(0.0, 0.55, left)
	var snap := out * (1.0 + 0.18 * sin(minf(gone * 14.0, PI)))
	if moving.left <= 0.0:
		snap = 0.0
	for entry: Dictionary in moving.parts:
		var part: MeshInstance3D = entry.node
		var rule: Dictionary = entry.rule
		var pivot: Vector3 = rule.get("at", Vector3.ZERO)
		match rule.kind:
			"spin":
				part.rotate_y(float(rule.speed) * minf(1.0, left * 2.0) * delta)
			"aim":
				var back := Vector3(sin(part.rotation.y), 0.0, cos(part.rotation.y)) * -float(rule.get("kick", 0.0)) * left * left
				part.position = pivot + back
				part.rotation.x = -0.12 * left * left
			"load":
				# The next one is laid in once the weapon has settled.
				part.visible = left < 0.55
				part.position = Vector3(0.0, 0.0, -float(rule.by) * smoothstep(0.0, 0.55, left))
			"pop":
				part.position = pivot + Vector3(0.0, -float(rule.by) * (1.0 - snap), 0.0)
			"hinge":
				part.transform = Transform3D(Basis(rule.axis, float(rule.angle) * minf(snap, 1.06)), pivot)
			"flare":
				var low: float = rule.low
				part.scale = Vector3(lerpf(0.7, 1.0, out), lerpf(low, 1.25, snap), lerpf(0.7, 1.0, out))
			"swing":
				# Flung out on a longer chain toward what it hits, then swinging out.
				var angle := sin(gone * SWING_SPEED) * SWING_ANGLE * left
				part.transform = Transform3D(Basis(Vector3.UP, moving.side) * Basis(Vector3.RIGHT, -angle) * Basis.from_scale(Vector3(1.0, 1.0 + 0.9 * maxf(sin(gone * SWING_SPEED), 0.0) * left, 1.0)), pivot)
			"thrust":
				part.transform = Transform3D(Basis(Vector3.UP, moving.side), pivot + Vector3(sin(moving.side), 0.0, cos(moving.side)) * float(rule.by) * minf(snap, 1.1))
			"launch":
				part.position = pivot
				part.scale = Vector3.ONE * maxf(1.0 - smoothstep(0.0, 0.3, left), 0.001)
			"turn":
				part.position = pivot
				part.rotate(rule.axis, float(rule.speed) * delta)
			"sway":
				moving.time += delta * float(rule.speed)
				part.position = pivot
				part.rotation.y = sin(moving.time) * float(rule.angle)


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

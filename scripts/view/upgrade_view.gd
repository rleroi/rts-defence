extends Node3D
## A small gold arrow over every tower, trap and work building whose next
## upgrade can be paid for right now. Walls are left out: a marked maze would
## drown the rest. One MultiMesh, refreshed a few times a second.

const Grid = preload("res://scripts/core/grid.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")

const REFRESH_SECONDS := 0.5
const SKIPPED_GROUPS := ["Walls"]
const COLOR := Color("ffd84a")
const SIZE := 0.34
const HEIGHT := 1.25
const ROCK_LIFT := 1.3
const TEXTURE_PIXELS := 32

var _sim: Simulation
var _marks: MultiMesh
var _wait := 0.0
var _time := 0.0
var _cells: Array[Vector2i] = []


func setup(simulation: Simulation) -> void:
	_sim = simulation
	# Something new shows its mark at once, not at the next slow refresh.
	_sim.grid.structure_added.connect(func(_cell: Vector2i) -> void: _wait = 0.0)
	_sim.grid.structure_changed.connect(func(_cell: Vector2i) -> void: _wait = 0.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(SIZE, SIZE)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.billboard_keep_scale = true
	material.no_depth_test = true
	material.albedo_texture = _arrow()
	material.albedo_color = COLOR
	quad.material = material
	_marks = MultiMesh.new()
	_marks.transform_format = MultiMesh.TRANSFORM_3D
	_marks.mesh = quad
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = _marks
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## Cells that carry a mark at the moment. For checks.
func marked() -> Array[Vector2i]:
	return _cells


func refresh() -> void:
	_cells = []
	for cell: Vector2i in _sim.grid.structures:
		var structure: Dictionary = _sim.grid.structures[cell]
		if SKIPPED_GROUPS.has(structure.def.get("group", "")):
			continue
		if not _sim.next_upgrade(cell).is_empty() and _sim.upgrade_error(cell) == "":
			_cells.append(cell)
	_marks.instance_count = _cells.size()
	_place()


func _process(delta: float) -> void:
	if _sim == null:
		return
	_time += delta
	_wait -= delta
	if _wait <= 0.0:
		_wait = REFRESH_SECONDS
		refresh()
	else:
		_place()


func _place() -> void:
	for i in _cells.size():
		var cell := _cells[i]
		var structure: Dictionary = _sim.grid.structures.get(cell, {})
		var lift := float(structure.get("def", {}).get("height", 0.7)) + HEIGHT - 0.7
		if _sim.grid.get_terrain(cell) == Grid.Terrain.ROCK:
			lift += ROCK_LIFT
		lift += sin(_time * 3.0 + cell.x * 0.7 + cell.y * 0.3) * 0.06
		_marks.set_instance_transform(i, Transform3D(Basis.IDENTITY, Grid.center_of(cell, structure.get("def", {})) + Vector3(0.0, lift, 0.0)))


## White double chevron pointing up, dark rim, drawn here so it needs no file.
func _arrow() -> ImageTexture:
	var image := Image.create(TEXTURE_PIXELS, TEXTURE_PIXELS, true, Image.FORMAT_RGBA8)
	var middle := TEXTURE_PIXELS / 2.0
	for y in TEXTURE_PIXELS:
		for x in TEXTURE_PIXELS:
			var best := 9.0
			for top in [5.0, 15.0]:
				# Distance to a "^" whose tip is at (middle, top).
				best = minf(best, absf((y - top) - absf(x + 0.5 - middle) * 0.9))
			var across := absf(x + 0.5 - middle)
			var alpha := 0.0 if across > 12.0 else clampf(4.5 - best, 0.0, 1.0)
			var shade := clampf(3.2 - best, 0.0, 1.0)
			image.set_pixel(x, y, Color(shade, shade, shade, alpha))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

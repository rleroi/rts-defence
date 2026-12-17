extends Node3D
## Short-lived combat visuals: arrows, ballista bolts, mortar blasts, flames
## over fire vents, spikes popping up, dust where area hits land.

const Grid = preload("res://scripts/core/grid.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")
const Enemy = preload("res://scripts/sim/enemy.gd")

const SHOT_COLOR := Color(1.0, 0.95, 0.6, 0.95)
const TRAP_COLOR := Color(1.0, 0.35, 0.2, 0.8)
const SHOT_SECONDS := 0.09
const TRAP_SECONDS := 0.18
const SHOT_HALF_WIDTH := 0.035
const BOLT_COLOR := Color(0.85, 0.9, 1.0, 0.95)
const BOLT_SECONDS := 0.18
const BOLT_HALF_WIDTH := 0.08
const BLAST_COLOR := Color(1.0, 0.55, 0.15, 0.75)
const BLAST_SECONDS := 0.4
const FIRE_COLOR := Color(1.0, 0.5, 0.1, 0.8)
const FIRE_SECONDS := 0.4
const SPIKE_COLOR := Color(0.85, 0.88, 0.95, 0.7)
const SNARE_COLOR := Color(0.85, 0.75, 0.5, 0.7)
const COMBO_COLOR := Color("ffd84a")
const COMBO_SECONDS := 0.9
const HOLE_COLOR := Color(0.03, 0.02, 0.02, 0.95)
const HOLE_SECONDS := 1.2
const BLADE_COLOR := Color(0.85, 0.9, 1.0, 0.45)
const MACE_COLOR := Color(0.25, 0.25, 0.28)
const MACE_RADIUS := 0.32
const MACE_SECONDS := 0.22
const BOULDER_COLOR := Color(0.5, 0.5, 0.52)
const BOULDER_RADIUS := 0.45
const BOULDER_SECONDS := 0.7
const BEAM_COLOR := Color(0.5, 0.36, 0.2)
const BEAM_SECONDS := 0.12
## Where wall traps sit and how high above the ground their blow lands.
const PERCH_HEIGHT := 1.2
const STRIKE_HEIGHT := 0.4
const DUST_COLOR := Color(0.9, 0.85, 0.7, 0.55)

var _sim: Simulation


func setup(simulation: Simulation) -> void:
	_sim = simulation
	simulation.shot_fired.connect(_on_shot)
	simulation.trap_triggered.connect(_on_trap)
	simulation.combo_scored.connect(_on_combo)
	simulation.area_struck.connect(_on_area)


func _on_shot(from_cell: Vector2i, enemy: Enemy) -> void:
	var structure = _sim.grid.structure_at(from_cell)
	var type_id: String = structure.type if structure != null else ""
	var at := enemy.position()
	var to := Vector3(at.x, 2.0 if enemy.flying else 0.4, at.y)
	if type_id == "mortar":
		# The shell is not drawn; the blast is.
		var splash := float(structure.def.attack.get("splash", 1.0))
		_burst(Vector3(to.x, 0.2, to.z), splash, BLAST_COLOR, BLAST_SECONDS)
		return
	var heavy := type_id == "ballista"
	var lift := 1.5 if _sim.grid.get_terrain(from_cell) == Grid.Terrain.ROCK else 1.0
	var from := Grid.cell_to_world(from_cell) + Vector3(0.0, lift, 0.0)
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if flat.length() < 0.001:
		return
	var side := Vector3(-flat.z, 0.0, flat.x).normalized() * (BOLT_HALF_WIDTH if heavy else SHOT_HALF_WIDTH)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material(BOLT_COLOR if heavy else SHOT_COLOR))
	for vertex in [from - side, from + side, to + side, from - side, to + side, to - side]:
		mesh.surface_add_vertex(vertex)
	mesh.surface_end()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	_show_briefly(node, BOLT_SECONDS if heavy else SHOT_SECONDS)
	if heavy:
		_burst(to, 0.35, BOLT_COLOR, BOLT_SECONDS)


func _on_trap(cell: Vector2i) -> void:
	var structure = _sim.grid.structure_at(cell)
	var ground := Grid.cell_to_world(cell)
	match structure.type if structure != null else "":
		"fire_vent":
			_column(ground, 0.7, 1.3, FIRE_COLOR, FIRE_SECONDS)
		"spike_trap":
			_column(ground, 0.8, 0.45, SPIKE_COLOR, TRAP_SECONDS)
		"snare":
			_burst(ground + Vector3(0.0, 0.15, 0.0), 0.6, SNARE_COLOR, TRAP_SECONDS * 2.0)
		"trapdoor":
			_slab(ground, 0.9, HOLE_COLOR, HOLE_SECONDS)
		"blade_wheel":
			_slab(ground, 2.8, BLADE_COLOR, TRAP_SECONDS)
		"":
			# A hit from a swinging mace or a blast: dust where the enemy stood.
			_burst(ground + Vector3(0.0, 0.2, 0.0), 0.5, DUST_COLOR, TRAP_SECONDS)
		_:
			_column(ground, 0.85, 0.5, TRAP_COLOR, TRAP_SECONDS)


## Mace, battering beam and boulder: something visibly leaves the structure
## toward the side(s) where it hit, down from its perch to where enemies walk.
func _on_area(cell: Vector2i, hit_cells: Array) -> void:
	var structure = _sim.grid.structure_at(cell)
	if structure == null:
		return
	var perch := Grid.cell_to_world(cell) + Vector3(0.0, PERCH_HEIGHT, 0.0)
	var reach: Array[Vector2i] = _sim.covered_cells(cell, structure.type)
	var sides := {}
	for hit: Vector2i in hit_cells:
		sides[(hit - cell).sign()] = true
	for side: Vector2i in sides:
		# The far end of the lane on that side.
		var far := cell + side
		for covered in reach:
			if (covered - cell).sign() == side and (covered - cell).length_squared() > (far - cell).length_squared():
				far = covered
		var end := Grid.cell_to_world(far) + Vector3(0.0, STRIKE_HEIGHT, 0.0)
		match structure.type:
			"boulder":
				_throw(_ball(BOULDER_RADIUS, BOULDER_COLOR), perch, end, BOULDER_SECONDS, false)
			"push_plate":
				_throw(_bar(perch, end, BEAM_COLOR), perch, perch.lerp(end, 0.5), BEAM_SECONDS, true)
			_:
				_throw(_ball(MACE_RADIUS, MACE_COLOR), perch, end, MACE_SECONDS, true)


func _ball(radius: float, color: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 10
	mesh.rings = 5
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	return node


## A beam as long as the way from one point to the other, lying along it.
func _bar(from: Vector3, to: Vector3, color: Color) -> MeshInstance3D:
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.3, 0.3, 0.3) + flat.abs()
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	return node


## Moves a node from one point to another (and back again), then removes it.
func _throw(node: MeshInstance3D, from: Vector3, to: Vector3, seconds: float, back: bool) -> void:
	node.position = from
	add_child(node)
	var tween := create_tween()
	tween.tween_property(node, "position", to, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	if back:
		tween.tween_property(node, "position", from, seconds * 1.5)
	tween.tween_callback(node.queue_free)


## A flat square on the ground that fades.
func _slab(ground: Vector3, width: float, color: Color, seconds: float) -> void:
	var material := _material(color)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, 0.08, width)
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = ground + Vector3(0.0, 0.06, 0.0)
	_fade(node, material, Vector3.ONE, seconds)


## Bonus gold rising from where the enemy fell.
func _on_combo(enemy: Enemy, kinds: int, gold: int) -> void:
	var label := Label3D.new()
	label.text = "+%d%s" % [gold, " x%d" % kinds if kinds > 2 else ""]
	label.modulate = COMBO_COLOR
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.font_size = 22
	label.outline_size = 8
	var at := enemy.position()
	label.position = Vector3(at.x, 1.0, at.y)
	add_child(label)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", 2.2, COMBO_SECONDS)
	tween.tween_property(label, "modulate:a", 0.0, COMBO_SECONDS).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)


## A ball that swells to the given radius while it fades.
func _burst(at: Vector3, radius: float, color: Color, seconds: float) -> void:
	var material := _material(color)
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.scale = Vector3.ONE * radius * 0.3
	_fade(node, material, Vector3.ONE * radius, seconds)


## A block that shoots up from the ground while it fades.
func _column(ground: Vector3, width: float, height: float, color: Color, seconds: float) -> void:
	var material := _material(color)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, 1.0, width)
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = ground + Vector3(0.0, height * 0.5, 0.0)
	node.scale = Vector3(1.0, height * 0.3, 1.0)
	_fade(node, material, Vector3(0.8, height, 0.8), seconds)


func _fade(node: MeshInstance3D, material: StandardMaterial3D, to_scale: Vector3, seconds: float) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(node, "scale", to_scale, seconds)
	tween.tween_property(material, "albedo_color:a", 0.0, seconds)
	tween.chain().tween_callback(node.queue_free)


func _show_briefly(node: MeshInstance3D, seconds: float) -> void:
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	get_tree().create_timer(seconds).timeout.connect(node.queue_free)


func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	return material

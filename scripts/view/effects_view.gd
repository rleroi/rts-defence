extends Node3D
## Short-lived combat visuals: shot tracers and trap flashes.

const Grid = preload("res://scripts/core/grid.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")
const Enemy = preload("res://scripts/sim/enemy.gd")

const SHOT_COLOR := Color(1.0, 0.95, 0.6, 0.95)
const TRAP_COLOR := Color(1.0, 0.35, 0.2, 0.8)
const SHOT_SECONDS := 0.09
const TRAP_SECONDS := 0.18
const SHOT_HALF_WIDTH := 0.035

var _sim: Simulation


func setup(simulation: Simulation) -> void:
	_sim = simulation
	simulation.shot_fired.connect(_on_shot)
	simulation.trap_triggered.connect(_on_trap)


func _on_shot(from_cell: Vector2i, enemy: Enemy) -> void:
	var lift := 1.5 if _sim.grid.get_terrain(from_cell) == Grid.Terrain.ROCK else 1.3
	var from := Grid.cell_to_world(from_cell) + Vector3(0.0, lift, 0.0)
	var at := enemy.position()
	var to := Vector3(at.x, 2.0 if enemy.flying else 0.4, at.y)
	var flat := Vector3(to.x - from.x, 0.0, to.z - from.z)
	if flat.length() < 0.001:
		return
	var side := Vector3(-flat.z, 0.0, flat.x).normalized() * SHOT_HALF_WIDTH
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _material(SHOT_COLOR))
	for vertex in [from - side, from + side, to + side, from - side, to + side, to - side]:
		mesh.surface_add_vertex(vertex)
	mesh.surface_end()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	_show_briefly(node, SHOT_SECONDS)


func _on_trap(cell: Vector2i) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.85, 0.5, 0.85)
	mesh.material = _material(TRAP_COLOR)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = Grid.cell_to_world(cell) + Vector3(0.0, 0.25, 0.0)
	_show_briefly(node, TRAP_SECONDS)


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

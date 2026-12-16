extends Node3D
## Draws the one route all enemies from each spawn gate follow, as a line with
## pulses running toward the stronghold.
## Green: open route. Red with markers: sealed, enemies break the marked structures.
## Light blue, raised: the straight line flyers take from a gate.

const Grid = preload("res://scripts/core/grid.gd")

const OPEN_COLOR := Color(0.35, 0.95, 0.45, 0.9)
const SEALED_COLOR := Color(1.0, 0.25, 0.2, 0.9)
## Lines of gates the coming wave does not use are faded this much.
const INACTIVE_ALPHA := 0.3
const HALF_WIDTH := 0.12
const RIBBON_Y := 0.12
const MARKER_Y := 1.25
## Flyers: a straight line in the sky, in another colour.
const FLIGHT_COLOR := Color(0.5, 0.85, 1.0, 0.85)
const FLIGHT_Y := 1.6

var _shader: Shader


func show_routes(routes: Array) -> void:
	for child in get_children():
		child.queue_free()
	for route in routes:
		var cells: Array = route.cells
		if cells.size() < 2:
			continue
		var color := SEALED_COLOR if route.sealed else OPEN_COLOR
		if not route.get("active", true):
			color.a *= INACTIVE_ALPHA
		_add_ribbon(cells, color)
		for cell in route.breaches:
			_add_marker(cell)


## Straight lines from each of these cells to the Keep, at flying height.
## Call after show_routes, which clears everything drawn before.
func show_flights(from_cells: Array, keep: Vector2i) -> void:
	for from: Vector2i in from_cells:
		_add_ribbon([from, keep], FLIGHT_COLOR, FLIGHT_Y)


func _add_ribbon(cells: Array, color: Color, height: float = RIBBON_Y) -> void:
	var material := ShaderMaterial.new()
	material.shader = _flow_shader()
	material.set_shader_parameter("color", color)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, material)
	var walked := 0.0
	for i in cells.size() - 1:
		var from := Grid.cell_to_world(cells[i]) + Vector3(0.0, height, 0.0)
		var to := Grid.cell_to_world(cells[i + 1]) + Vector3(0.0, height, 0.0)
		var length := from.distance_to(to)
		var along := (to - from).normalized() * HALF_WIDTH
		var side := Vector3(-along.z, 0.0, along.x)
		# Overshoot both ends so corners join without gaps.
		var a := from - along - side
		var b := from - along + side
		var c := to + along + side
		var d := to + along - side
		var corners := [a, b, c, a, c, d]
		var distances := [walked, walked, walked + length, walked, walked + length, walked + length]
		for k in corners.size():
			mesh.surface_set_uv(Vector2(distances[k], 0.0))
			mesh.surface_add_vertex(corners[k])
		walked += length
	mesh.surface_end()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


## Unshaded ribbon with bright pulses that run from the gate toward the stronghold.
func _flow_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 color : source_color = vec4(1.0);
void fragment() {
	float phase = fract(UV.x / 3.0 - TIME * 0.8);
	float pulse = smoothstep(0.0, 0.1, phase) * (1.0 - smoothstep(0.45, 0.6, phase));
	ALBEDO = color.rgb;
	ALPHA = color.a * mix(0.3, 1.0, pulse);
}
"""
	return _shader


func _add_marker(cell: Vector2i) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.2
	mesh.height = 0.4
	mesh.material = _flat_material(SEALED_COLOR)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = Grid.cell_to_world(cell) + Vector3(0.0, MARKER_Y, 0.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _flat_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	return material

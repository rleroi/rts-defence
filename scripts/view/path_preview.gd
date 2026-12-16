extends Node3D
## Draws where enemies from each spawn gate are expected to walk.
## Green tiles: every cell the crowd crosses, including forks around obstacles.
## Green ribbon: the main line through that area.
## Red ribbon with markers: sealed, enemies break the marked structures.

const Grid = preload("res://scripts/core/grid.gd")

const OPEN_COLOR := Color(0.35, 0.95, 0.45, 0.9)
const AREA_COLOR := Color(0.35, 0.95, 0.45, 0.2)
const SEALED_COLOR := Color(1.0, 0.25, 0.2, 0.9)
const HALF_WIDTH := 0.09
const AREA_Y := 0.02
const RIBBON_Y := 0.12
const MARKER_Y := 1.25


func show_routes(routes: Array) -> void:
	for child in get_children():
		child.queue_free()
	var area := {}
	for route in routes:
		for cell in route.get("area", []):
			area[cell] = true
		var cells: Array = route.cells
		if cells.size() < 2:
			continue
		_add_ribbon(cells, SEALED_COLOR if route.sealed else OPEN_COLOR)
		for cell in route.breaches:
			_add_marker(cell)
	_add_area(area.keys())


func _add_area(cells: Array) -> void:
	if cells.is_empty():
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.96, 0.02, 0.96)
	mesh.material = _flat_material(AREA_COLOR)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = cells.size()
	for i in cells.size():
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Grid.cell_to_world(cells[i]) + Vector3(0.0, AREA_Y, 0.0)))
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _add_ribbon(cells: Array, color: Color) -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _flat_material(color))
	for i in cells.size() - 1:
		var from := Grid.cell_to_world(cells[i]) + Vector3(0.0, RIBBON_Y, 0.0)
		var to := Grid.cell_to_world(cells[i + 1]) + Vector3(0.0, RIBBON_Y, 0.0)
		var along := (to - from).normalized() * HALF_WIDTH
		var side := Vector3(-along.z, 0.0, along.x)
		# Overshoot both ends so corners join without gaps.
		var a := from - along - side
		var b := from - along + side
		var c := to + along + side
		var d := to + along - side
		for vertex in [a, b, c, a, c, d]:
			mesh.surface_add_vertex(vertex)
	mesh.surface_end()
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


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

extends MultiMeshInstance3D
## Highlights the cells a ranged structure covers.

const Grid = preload("res://scripts/core/grid.gd")

const COLOR := Color(1.0, 0.85, 0.25, 0.35)


func _init() -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = COLOR
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.9, 0.02, 0.9)
	mesh.material = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func show_cells(cells: Array) -> void:
	multimesh.instance_count = cells.size()
	for i in cells.size():
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, Grid.cell_to_world(cells[i]) + Vector3(0.0, 0.03, 0.0)))

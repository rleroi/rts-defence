extends Node3D
## Smoke, dust, sparks, embers and chips: every one an instance of a single
## MultiMesh, so a whole battle's worth is one draw call. Moves at game speed.

const Models = preload("res://scripts/view/models.gd")

const MOST := 900

var time_scale := 1.0
var _mesh: MultiMesh
## One Array per puff: [place, speed, age, life, size, growth, colour, pull, hard, shine]
var _puffs: Array = []


func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	var material: Material = Models.terrain("puff")
	if material == null:
		var plain := StandardMaterial3D.new()
		plain.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		plain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		plain.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		plain.billboard_keep_scale = true
		plain.vertex_color_use_as_albedo = true
		material = plain
	quad.material = material
	_mesh = MultiMesh.new()
	_mesh.transform_format = MultiMesh.TRANSFORM_3D
	_mesh.use_colors = true
	_mesh.use_custom_data = true
	_mesh.mesh = quad
	_mesh.instance_count = MOST
	_mesh.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = _mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-1000.0, -10.0, -1000.0), Vector3(2000.0, 40.0, 2000.0))
	add_child(node)


## One puff. growth: how many times its size it has at the end; pull: falls (above 0) or rises.
func add(place: Vector3, speed: Vector3, life: float, size: float, growth: float, color: Color, pull := 0.0, hard := 0.0, shine := 0.0) -> void:
	if _puffs.size() < MOST:
		_puffs.append([place, speed, 0.0, life, size, growth, color, pull, hard, shine])


## Dust rolling outward from a point.
func dust(place: Vector3, wide: float, count: int, color := Color(0.6, 0.5, 0.37, 0.32)) -> void:
	for i in count:
		var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		add(place + way * wide * 0.25 * randf(), way * wide * randf_range(0.8, 1.8) + Vector3(0.0, randf_range(0.2, 0.7), 0.0),
				randf_range(0.4, 0.8), wide * randf_range(0.35, 0.6), 2.0, color, -0.2)


## Chips and splinters thrown up and falling back.
func chips(place: Vector3, color: Color, count: int, force := 2.4, size := 0.07) -> void:
	for i in count:
		var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(0.3, 1.0)
		add(place, Vector3(way.x * force, randf_range(0.7, 1.5) * force, way.z * force), randf_range(0.35, 0.7), size * randf_range(0.6, 1.4), 0.6,
				color * Color(randf_range(0.7, 1.2), randf_range(0.7, 1.2), randf_range(0.7, 1.2), 1.0), 9.0, 1.0)


## Fire that rises and turns to smoke.
func fire(place: Vector3, wide: float, count: int, rise := 1.6) -> void:
	for i in count:
		var off := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * wide
		add(place + off, Vector3(off.x * 0.5, rise * randf_range(0.6, 1.3), off.z * 0.5), randf_range(0.25, 0.55), wide * randf_range(0.5, 0.9) + 0.06, 0.4,
				Color(1.0, randf_range(0.35, 0.75), 0.1, 0.85), -1.0, 0.0, 1.0)


func count() -> int:
	return _puffs.size()


func _process(delta: float) -> void:
	delta *= time_scale
	if delta > 0.0:
		var kept := 0
		for puff: Array in _puffs:
			puff[2] += delta
			if puff[2] < puff[3]:
				puff[1].y -= puff[7] * delta
				puff[0] += puff[1] * delta
				if puff[0].y < 0.03 and puff[7] > 0.0:
					puff[0].y = 0.03
					puff[1] = Vector3.ZERO
				_puffs[kept] = puff
				kept += 1
		_puffs.resize(kept)
	for i in _puffs.size():
		var puff: Array = _puffs[i]
		var age: float = puff[2] / puff[3]
		var color: Color = puff[6]
		color.a *= 1.0 - age * age
		_mesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * float(puff[4]) * lerpf(1.0, puff[5], age)), puff[0]))
		_mesh.set_instance_color(i, color)
		_mesh.set_instance_custom_data(i, Color(puff[8], puff[9], 0.0, 0.0))
	_mesh.visible_instance_count = _puffs.size()

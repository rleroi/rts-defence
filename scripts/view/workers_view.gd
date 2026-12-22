extends Node3D
## Draws the player's workers with one MultiMesh, and what they carry home on
## their shoulder with another. Limbs are moved by the model shader, as for
## enemies (scripts/view/enemies_view.gd).

const Workforce = preload("res://scripts/sim/workforce.gd")
const Worker = preload("res://scripts/sim/worker.gd")
const Models = preload("res://scripts/view/models.gd")

const BODY_COLOR := Color("3f7fd9")
const STRIDE := 10.0
const STRIKE_SPEED := 6.0
const GROW := 16

var time_scale := 1.0
var _workforce: Workforce
var _people: MultiMesh
var _loads: MultiMesh
var _top := 0.6
var _lift := 0.0
var _poses: Dictionary = {}  # Worker -> [place, yaw, stride, walk, strike, how much it strikes]


func setup(workforce: Workforce) -> void:
	_workforce = workforce
	workforce.worker_removed.connect(func(worker: Worker) -> void: _poses.erase(worker))
	var body := Models.find("worker")
	if body == null:
		var material := StandardMaterial3D.new()
		material.albedo_color = BODY_COLOR
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.16
		capsule.height = 0.6
		capsule.material = material
		body = capsule
		_lift = 0.3
	_top = body.get_aabb().end.y + _lift
	var burden := Models.find("load_wood")
	if burden == null:
		var box := BoxMesh.new()
		box.size = Vector3(0.3, 0.16, 0.16)
		burden = box
	_people = _add(body)
	_loads = _add(burden)


func _process(delta: float) -> void:
	if _workforce == null:
		return
	delta *= time_scale
	var count: int = _workforce.workers.size()
	for multimesh: MultiMesh in [_people, _loads]:
		if multimesh.instance_count < count:
			multimesh.instance_count = count + GROW
	var used := 0
	var loaded := 0
	for worker: Worker in _workforce.workers:
		if not _poses.has(worker):
			_poses[worker] = [worker.pos, 0.0, 0.0, 0.0, 0.0, 0.0]
		var pose: Array = _poses[worker]
		var way: Vector2 = worker.pos - pose[0]
		pose[0] = worker.pos
		var working: bool = worker.state == Worker.State.CHOP or worker.state == Worker.State.MINE
		if delta > 0.0:
			var walks := way.length_squared() > 0.000001
			if walks:
				pose[1] = lerp_angle(pose[1], atan2(-way.x, -way.y), minf(1.0, 12.0 * delta))
			elif worker.state == Worker.State.CHOP:
				var to_tree := Vector2(worker.tree) + Vector2(0.5, 0.5) - worker.pos
				if to_tree.length_squared() > 0.01:
					pose[1] = lerp_angle(pose[1], atan2(-to_tree.x, -to_tree.y), minf(1.0, 12.0 * delta))
			pose[2] += way.length() * STRIDE
			pose[3] = move_toward(pose[3], 1.0 if walks else 0.0, delta * 6.0)
			pose[4] += delta * STRIKE_SPEED if working else 0.0
			pose[5] = move_toward(pose[5], 1.0 if working else 0.0, delta * 5.0)
		var stand := Transform3D(Basis(Vector3.UP, pose[1]), Vector3(worker.pos.x, _lift, worker.pos.y))
		_people.set_instance_transform(used, stand)
		_people.set_instance_custom_data(used, Color(pose[2], pose[3], pose[4], pose[5]))
		used += 1
		if worker.carrying > 0:
			_loads.set_instance_transform(loaded, stand.translated_local(Vector3(-0.17, _top * 0.76 - _lift + absf(cos(pose[2])) * 0.03, 0.0)))
			_loads.set_instance_custom_data(loaded, Color(0.0, 0.0, 0.0, 0.0))
			loaded += 1
	_people.visible_instance_count = used
	_loads.visible_instance_count = loaded


func _add(mesh: Mesh) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	var node := MultiMeshInstance3D.new()
	node.multimesh = multimesh
	node.custom_aabb = AABB(Vector3(-1000.0, -10.0, -1000.0), Vector3(2000.0, 40.0, 2000.0))
	add_child(node)
	return multimesh

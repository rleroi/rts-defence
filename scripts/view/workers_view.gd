extends Node3D
## Draws the player's workers: blue figures, with a small load on their head
## while they carry something home.

const Workforce = preload("res://scripts/sim/workforce.gd")
const Worker = preload("res://scripts/sim/worker.gd")

const BODY_COLOR := Color("3f7fd9")
const LOAD_COLORS := {"wood": Color("8a5a2b"), "stone": Color("b9b4a6")}

var _nodes: Dictionary = {}  # Worker -> MeshInstance3D


func setup(workforce: Workforce) -> void:
	workforce.worker_added.connect(_on_added)
	workforce.worker_removed.connect(_on_removed)
	for worker in workforce.workers:
		_on_added(worker)


func _process(_delta: float) -> void:
	for worker: Worker in _nodes:
		var node: MeshInstance3D = _nodes[worker]
		node.position = Vector3(worker.pos.x, 0.3, worker.pos.y)
		node.get_node("Load").visible = worker.carrying > 0


func _on_added(worker: Worker) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = BODY_COLOR
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.16
	mesh.height = 0.6
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = Vector3(worker.pos.x, 0.3, worker.pos.y)
	var load_material := StandardMaterial3D.new()
	load_material.albedo_color = LOAD_COLORS.get(worker.resource, Color.WHITE)
	var load_mesh := BoxMesh.new()
	load_mesh.size = Vector3(0.3, 0.16, 0.16)
	load_mesh.material = load_material
	var carried := MeshInstance3D.new()
	carried.name = "Load"
	carried.mesh = load_mesh
	carried.position = Vector3(0.0, 0.42, 0.0)
	carried.visible = false
	node.add_child(carried)
	add_child(node)
	_nodes[worker] = node


func _on_removed(worker: Worker) -> void:
	var node = _nodes.get(worker)
	if node != null:
		node.queue_free()
		_nodes.erase(worker)

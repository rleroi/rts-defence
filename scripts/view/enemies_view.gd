extends Node3D
## Draws every living enemy as a coloured capsule that follows its simulation position.

const Simulation = preload("res://scripts/sim/simulation.gd")
const Enemy = preload("res://scripts/sim/enemy.gd")

var _nodes: Dictionary = {}  # Enemy -> MeshInstance3D


func setup(simulation: Simulation) -> void:
	simulation.enemy_spawned.connect(_on_spawned)
	simulation.enemy_removed.connect(_on_removed)


func _process(_delta: float) -> void:
	for enemy: Enemy in _nodes:
		var node: MeshInstance3D = _nodes[enemy]
		var at := enemy.position()
		node.position = Vector3(at.x, node.mesh.height * 0.5, at.y)


func _on_spawned(enemy: Enemy) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(str(enemy.def.get("color", "7fae4a")))
	var mesh := CapsuleMesh.new()
	mesh.radius = float(enemy.def.get("radius", 0.22))
	mesh.height = float(enemy.def.get("height", 0.7))
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var at := enemy.position()
	node.position = Vector3(at.x, mesh.height * 0.5, at.y)
	add_child(node)
	_nodes[enemy] = node


func _on_removed(enemy: Enemy) -> void:
	var node = _nodes.get(enemy)
	if node != null:
		node.queue_free()
		_nodes.erase(enemy)

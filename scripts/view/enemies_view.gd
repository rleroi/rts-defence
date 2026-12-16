extends Node3D
## Draws every living enemy as a coloured capsule that follows its simulation position.

const Simulation = preload("res://scripts/sim/simulation.gd")
const Enemy = preload("res://scripts/sim/enemy.gd")

## Flyers are drawn this far above the ground.
const FLY_HEIGHT := 1.6
const HEALTH_FULL := Color("4fd65a")
const HEALTH_LOW := Color("e0392b")
const BURNING_COLOR := Color("ff7a1a")
const STUNNED_COLOR := Color("f2f2f2")

var _nodes: Dictionary = {}  # Enemy -> MeshInstance3D


func setup(simulation: Simulation) -> void:
	simulation.enemy_spawned.connect(_on_spawned)
	simulation.enemy_removed.connect(_on_removed)


func _process(_delta: float) -> void:
	for enemy: Enemy in _nodes:
		var node: MeshInstance3D = _nodes[enemy]
		var at := enemy.position()
		node.position = Vector3(at.x, node.mesh.height * 0.5 + (FLY_HEIGHT if enemy.flying else 0.0), at.y)
		var tint: Color = node.get_meta("color")
		if enemy.burn_time > 0.0:
			tint = BURNING_COLOR
		elif enemy.stun_time > 0.0:
			tint = STUNNED_COLOR
		elif enemy.tar_time > 0.0:
			tint = tint.darkened(0.55)
		node.mesh.material.albedo_color = tint
		var fraction := clampf(enemy.hp / enemy.max_hp, 0.0, 1.0)
		var bar: MeshInstance3D = node.get_node("HealthBar")
		bar.visible = fraction < 1.0
		if bar.visible:
			bar.scale.x = maxf(fraction, 0.02)
			bar.mesh.material.albedo_color = HEALTH_LOW.lerp(HEALTH_FULL, fraction)


func _on_spawned(enemy: Enemy) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(str(enemy.def.get("color", "7fae4a")))
	var mesh := CapsuleMesh.new()
	mesh.radius = float(enemy.def.get("radius", 0.22))
	mesh.height = float(enemy.def.get("height", 0.7))
	mesh.material = material
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.set_meta("color", material.albedo_color)
	var at := enemy.position()
	node.position = Vector3(at.x, mesh.height * 0.5, at.y)
	add_child(node)
	_nodes[enemy] = node
	var bar_material := StandardMaterial3D.new()
	bar_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var bar_mesh := BoxMesh.new()
	bar_mesh.size = Vector3(0.5, 0.06, 0.1)
	bar_mesh.material = bar_material
	var bar := MeshInstance3D.new()
	bar.name = "HealthBar"
	bar.mesh = bar_mesh
	bar.position = Vector3(0.0, mesh.height * 0.5 + 0.2, 0.0)
	bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.visible = false
	node.add_child(bar)


func _on_removed(enemy: Enemy) -> void:
	var node = _nodes.get(enemy)
	if node != null:
		node.queue_free()
		_nodes.erase(enemy)

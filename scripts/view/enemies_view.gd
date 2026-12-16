extends Node3D
## Draws every living enemy. One MultiMesh per enemy type, so a horde of
## hundreds costs a handful of draw calls; status shows as a tint per instance.

const Simulation = preload("res://scripts/sim/simulation.gd")
const Enemy = preload("res://scripts/sim/enemy.gd")
const Models = preload("res://scripts/view/models.gd")

## Flyers are drawn this far above the ground.
const FLY_HEIGHT := 1.6
const HEALTH_FULL := Color("4fd65a")
const HEALTH_LOW := Color("e0392b")
## Tints multiply the model's own colours.
const BURNING_TINT := Color(1.7, 0.75, 0.3)
const STUNNED_TINT := Color(1.6, 1.6, 1.8)
const TARRED_TINT := Color(0.42, 0.36, 0.3)
const TURN_SPEED := 10.0
const BAR_SIZE := Vector3(0.5, 0.06, 0.1)
const GROW := 64

var _sim: Simulation
## type id -> { multimesh, lift (origin above ground), top (height), color, count, used }
var _kinds: Dictionary = {}
var _bars: MultiMesh
var _facing: Dictionary = {}  # Enemy -> yaw
var _time := 0.0


func setup(simulation: Simulation) -> void:
	_sim = simulation
	simulation.enemy_removed.connect(func(enemy): _facing.erase(enemy))
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	var mesh := BoxMesh.new()
	mesh.size = BAR_SIZE
	mesh.material = material
	_bars = _add_multimesh(mesh, false)


func _process(delta: float) -> void:
	if _sim == null:
		return
	_time += delta
	# Count first: growing a MultiMesh wipes it, so it must happen before writing.
	for kind: Dictionary in _kinds.values():
		kind.count = 0
		kind.used = 0
	for enemy: Enemy in _sim.enemies:
		if not _kinds.has(enemy.type_id):
			_add_kind(enemy)
		_kinds[enemy.type_id].count += 1
	for kind: Dictionary in _kinds.values():
		_fit(kind.multimesh, kind.count)
	_fit(_bars, _sim.enemies.size())
	var bars := 0
	var turn := minf(1.0, TURN_SPEED * delta)
	for enemy: Enemy in _sim.enemies:
		var kind: Dictionary = _kinds[enemy.type_id]
		var at := enemy.position()
		var yaw: float = _facing.get(enemy, 0.0)
		var moving := enemy.vel.length_squared() > 0.01
		if moving:
			yaw = lerp_angle(yaw, atan2(-enemy.vel.x, -enemy.vel.y), turn)
			_facing[enemy] = yaw
		var height: float = kind.lift + (FLY_HEIGHT if enemy.flying else 0.0)
		if moving or enemy.flying:
			# A small hop in step with its speed, out of phase per enemy.
			height += absf(sin(_time * enemy.speed * 3.5 + enemy.id)) * kind.top * 0.07
		var tint: Color = kind.color
		if enemy.burn_time > 0.0:
			tint *= BURNING_TINT
		elif enemy.stun_time > 0.0:
			tint *= STUNNED_TINT
		elif enemy.tar_time > 0.0:
			tint *= TARRED_TINT
		var multimesh: MultiMesh = kind.multimesh
		multimesh.set_instance_transform(kind.used, Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, height, at.y)))
		multimesh.set_instance_color(kind.used, tint)
		kind.used += 1
		if enemy.hp < enemy.max_hp:
			var fraction := clampf(enemy.hp / enemy.max_hp, 0.02, 1.0)
			var above := Vector3(at.x, kind.top + 0.2 + (FLY_HEIGHT if enemy.flying else 0.0), at.y)
			_bars.set_instance_transform(bars, Transform3D(Basis.from_scale(Vector3(fraction, 1.0, 1.0)), above))
			_bars.set_instance_color(bars, HEALTH_LOW.lerp(HEALTH_FULL, fraction))
			bars += 1
	for kind: Dictionary in _kinds.values():
		kind.multimesh.visible_instance_count = kind.used
	_bars.visible_instance_count = bars


## Number of enemies drawn in the last frame, per type id. For checks.
func drawn() -> Dictionary:
	var counts := {}
	for type_id in _kinds:
		counts[type_id] = _kinds[type_id].multimesh.visible_instance_count
	return counts


func _add_kind(enemy: Enemy) -> void:
	var model := Models.find("enemy_%s" % enemy.type_id)
	var kind := {"count": 0, "used": 0, "lift": 0.0, "color": Color.WHITE}
	if model != null:
		kind["top"] = model.get_aabb().end.y
		kind["multimesh"] = _add_multimesh(model, true)
	else:
		# No model: a capsule in the type's colour.
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		var capsule := CapsuleMesh.new()
		capsule.radius = float(enemy.def.get("radius", 0.22))
		capsule.height = float(enemy.def.get("height", 0.7))
		capsule.material = material
		kind["lift"] = capsule.height * 0.5
		kind["top"] = capsule.height
		kind["color"] = Color(str(enemy.def.get("color", "7fae4a")))
		kind["multimesh"] = _add_multimesh(capsule, true)
	_kinds[enemy.type_id] = kind


func _add_multimesh(mesh: Mesh, shadows: bool) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = mesh
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	# Instances move all over the map; skip culling by a stale bounding box.
	instance.custom_aabb = AABB(Vector3(-1000.0, -10.0, -1000.0), Vector3(2000.0, 40.0, 2000.0))
	if not shadows:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return multimesh


func _fit(multimesh: MultiMesh, wanted: int) -> void:
	if multimesh.instance_count < wanted:
		multimesh.instance_count = wanted + GROW

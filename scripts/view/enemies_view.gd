extends Node3D
## Draws every living enemy. One MultiMesh per enemy type, so a horde of
## hundreds costs a handful of draw calls; status shows as a tint per instance.
## Limbs are moved by the model shader: each instance only hands it four numbers
## (stride, how much it walks, strike, how much it strikes).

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
## Radians of stride per metre walked, for a model one metre tall; wheels and insect legs have their own.
const STRIDE := 6.0
const STRIDES := {"ram": 6.4, "scuttler": 16.0, "brood_mother": 6.0}
const STRIKE_SPEED := 7.0
const FLASH_SECONDS := 0.14
## The dead topple over, lie a moment and sink away.
const FALL_SECONDS := 0.35
const DEAD_SECONDS := 1.3
const MOST_DEAD := 120
const BAR_SIZE := Vector3(0.5, 0.06, 0.1)
const GROW := 64

var _sim: Simulation
## type id -> { multimesh, lift (origin above ground), top (height), color, count, used }
var _kinds: Dictionary = {}
var _bars: MultiMesh
var _poses: Dictionary = {}  # Enemy -> Pose
## The fallen: [type id, place, yaw, age]
var _dead: Array = []
var time_scale := 1.0
var _sim_time := 0.0


## How an enemy holds itself; kept apart from the simulation.
class Pose:
	var yaw := 0.0
	var at := Vector2.ZERO
	var stride := 0.0
	var walk := 0.0
	var strike := 0.0
	var hit := 0.0
	var hp := 0.0
	var flash := 0.0


func setup(simulation: Simulation) -> void:
	_sim = simulation
	simulation.enemy_removed.connect(_on_removed)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	var mesh := BoxMesh.new()
	mesh.size = BAR_SIZE
	mesh.material = material
	_bars = _add_multimesh(mesh, false, false)


func _on_removed(enemy: Enemy) -> void:
	var pose: Pose = _poses.get(enemy)
	_poses.erase(enemy)
	# Reached the Keep alive: just gone.
	if pose != null and enemy.hp <= 0.0 and _dead.size() < MOST_DEAD:
		_dead.append([enemy.type_id, Vector3(enemy.pos.x, FLY_HEIGHT if enemy.flying else 0.0, enemy.pos.y), pose.yaw, 0.0])


func _process(delta: float) -> void:
	if _sim == null:
		return
	delta *= time_scale
	# Count first: growing a MultiMesh wipes it, so it must happen before writing.
	for kind: Dictionary in _kinds.values():
		kind.count = 0
		kind.used = 0
		kind.low = Vector2.INF
		kind.high = -Vector2.INF
	for enemy: Enemy in _sim.enemies:
		if not _kinds.has(enemy.type_id):
			_add_kind(enemy)
		_kinds[enemy.type_id].count += 1
	for fallen: Array in _dead:
		_kinds[fallen[0]].count += 1
	for kind: Dictionary in _kinds.values():
		_fit(kind.multimesh, kind.count)
	_fit(_bars, _sim.enemies.size())
	var bars := 0
	for enemy: Enemy in _sim.enemies:
		var kind: Dictionary = _kinds[enemy.type_id]
		var pose: Pose = _poses.get(enemy)
		if pose == null:
			pose = Pose.new()
			pose.at = enemy.pos
			pose.hp = enemy.hp
			pose.stride = enemy.id * 1.7
			pose.strike = enemy.id * 0.9
			if enemy.vel.length_squared() > 0.01:
				pose.yaw = atan2(-enemy.vel.x, -enemy.vel.y)
			_poses[enemy] = pose
		if delta > 0.0:
			_move(enemy, pose, kind, delta)
		kind.low = kind.low.min(enemy.pos)
		kind.high = kind.high.max(enemy.pos)
		var height: float = kind.lift + (FLY_HEIGHT if enemy.flying else 0.0)
		if enemy.flying:
			height += sin(_sim_time * 3.0 + enemy.id) * 0.12
		var tint: Color = kind.color
		if enemy.burn_time > 0.0:
			tint *= BURNING_TINT
		elif enemy.stun_time > 0.0:
			tint *= STUNNED_TINT
		elif enemy.tar_time > 0.0:
			tint *= TARRED_TINT
		# The shader reads less than full alpha as a white flash.
		tint.a = 1.0 - pose.flash / FLASH_SECONDS
		var multimesh: MultiMesh = kind.multimesh
		multimesh.set_instance_transform(kind.used, Transform3D(Basis(Vector3.UP, pose.yaw), Vector3(enemy.pos.x, height, enemy.pos.y)))
		multimesh.set_instance_color(kind.used, tint)
		multimesh.set_instance_custom_data(kind.used, Color(pose.stride, pose.walk, pose.strike, pose.hit))
		kind.used += 1
		if enemy.hp < enemy.max_hp:
			var fraction := clampf(enemy.hp / enemy.max_hp, 0.02, 1.0)
			var above := Vector3(enemy.pos.x, kind.top + 0.2 + (FLY_HEIGHT if enemy.flying else 0.0), enemy.pos.y)
			_bars.set_instance_transform(bars, Transform3D(Basis.from_scale(Vector3(fraction, 1.0, 1.0)), above))
			_bars.set_instance_color(bars, HEALTH_LOW.lerp(HEALTH_FULL, fraction))
			bars += 1
	_sim_time += delta
	_lay_out_dead(delta)
	for kind: Dictionary in _kinds.values():
		kind.multimesh.visible_instance_count = kind.used
		if kind.used > 0:
			# The real bounds of the crowd: out of sight it is skipped, from afar drawn coarser.
			var from: Vector2 = kind.low - Vector2.ONE * 2.0
			var to: Vector2 = kind.high + Vector2.ONE * 2.0
			kind.node.custom_aabb = AABB(Vector3(from.x, -1.0, from.y), Vector3(to.x - from.x, 2.0 + kind.top + FLY_HEIGHT, to.y - from.y))
	_bars.visible_instance_count = bars


## Turns, strides and strikes by what the enemy did since the last frame.
func _move(enemy: Enemy, pose: Pose, kind: Dictionary, delta: float) -> void:
	var way := enemy.pos - pose.at
	var walked := way.length()
	pose.at = enemy.pos
	# Shoved or dropped: that is not walking.
	var walks := walked > delta * 0.15 and enemy.stun_time <= 0.0 and enemy.knock == Vector2.ZERO
	if walks:
		pose.stride += minf(walked, 0.5) * kind.stride
		pose.yaw = lerp_angle(pose.yaw, atan2(-enemy.vel.x, -enemy.vel.y), minf(1.0, TURN_SPEED * delta))
	pose.walk = move_toward(pose.walk, 1.0 if walks and not enemy.attacking else 0.0, delta * 6.0)
	pose.hit = move_toward(pose.hit, 1.0 if enemy.attacking else 0.0, delta * 5.0)
	if enemy.attacking:
		pose.strike += delta * STRIKE_SPEED
	if enemy.hp < pose.hp and enemy.burn_time <= 0.0:
		pose.flash = FLASH_SECONDS
	pose.hp = enemy.hp
	pose.flash = maxf(pose.flash - delta, 0.0)


func _lay_out_dead(delta: float) -> void:
	var kept := 0
	for fallen: Array in _dead:
		fallen[3] += delta
		var age: float = fallen[3]
		if age >= DEAD_SECONDS:
			continue
		_dead[kept] = fallen
		kept += 1
		var kind: Dictionary = _kinds[fallen[0]]
		kind.low = kind.low.min(Vector2(fallen[1].x, fallen[1].z))
		kind.high = kind.high.max(Vector2(fallen[1].x, fallen[1].z))
		var fall := minf(age / FALL_SECONDS, 1.0)
		var at: Vector3 = fallen[1]
		at.y *= 1.0 - fall * fall
		at.y += kind.lift + 0.1 * fall * kind.top - 0.6 * kind.top * smoothstep(DEAD_SECONDS * 0.55, DEAD_SECONDS, age)
		# Over backwards, faster and faster.
		var basis := Basis(Vector3.UP, fallen[2]) * Basis(Vector3.RIGHT, fall * fall * 1.45)
		kind.multimesh.set_instance_transform(kind.used, Transform3D(basis, at))
		kind.multimesh.set_instance_color(kind.used, kind.color * Color(0.7, 0.66, 0.62, 1.0))
		kind.multimesh.set_instance_custom_data(kind.used, Color(0.9, 1.0 - fall * 0.3, 0.0, 0.0))
		kind.used += 1
	_dead.resize(kept)


## Number of enemies drawn in the last frame, per type id. For checks.
func drawn() -> Dictionary:
	var counts := {}
	for type_id in _kinds:
		counts[type_id] = _kinds[type_id].multimesh.visible_instance_count
	return counts


func _add_kind(enemy: Enemy) -> void:
	var model := Models.find("enemy_%s" % enemy.type_id)
	var kind := {"count": 0, "used": 0, "lift": 0.0, "color": Color.WHITE, "stride": STRIDE}
	if model != null:
		kind["top"] = model.get_aabb().end.y
		kind["stride"] = STRIDES.get(enemy.type_id, STRIDE / maxf(kind.top, 0.3))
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
	kind["node"] = get_child(get_child_count() - 1)
	kind["low"] = Vector2.INF
	kind["high"] = -Vector2.INF
	_kinds[enemy.type_id] = kind


func _add_multimesh(mesh: Mesh, shadows: bool, moves := true) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = moves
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

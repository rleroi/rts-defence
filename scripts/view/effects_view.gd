extends Node3D
## Short-lived combat visuals: arrows, bolts and shells in flight, blasts,
## fire, dust, splinters, bonus gold. Everything moves at game speed and
## stands still while paused.

const Grid = preload("res://scripts/core/grid.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")
const Enemy = preload("res://scripts/sim/enemy.gd")
const Models = preload("res://scripts/view/models.gd")
const PuffsView = preload("res://scripts/view/puffs_view.gd")

const COMBO_COLOR := Color("ffd84a")
const COMBO_SECONDS := 0.9
## What flies: model, metres per second, how high it arcs for its distance, turns per second.
const SHOTS := {
	"arrow": {"model": "shot_arrow", "speed": 26.0, "arc": 0.06, "spin": 0.0},
	"bolt": {"model": "shot_bolt", "speed": 34.0, "arc": 0.0, "spin": 0.0},
	"shell": {"model": "shot_shell", "speed": 20.0, "arc": 0.45, "spin": 1.0},
	"boulder": {"model": "boulder_part", "speed": 9.0, "arc": 0.05, "spin": 1.6},
}
const MOST_SHOTS := 160
const LAUNCH_HEIGHT := {"archer_post": 1.25, "ballista": 0.7, "mortar": 0.8, "arrow_slits": 0.3}
const BLOOD := {"scuttler": Color("a8b84a"), "brood_mother": Color("a8b84a"), "ram": Color("6b4a2c")}
const BLOOD_COLOR := Color("7a2418")
const WOOD_COLOR := Color("87552f")
const STONE_COLOR := Color("8f877a")
const SMOKE_COLOR := Color(0.35, 0.33, 0.32, 0.6)
const STRIKE_HEIGHT := 0.4

var time_scale := 1.0
var puffs: PuffsView
var _sim: Simulation
var _meshes: Dictionary = {}  # shot name -> MultiMesh
## In flight: [shot name, from, to, age, seconds, what to do on arrival (Callable or null)]
var _flying: Array = []


func setup(simulation: Simulation) -> void:
	_sim = simulation
	puffs = PuffsView.new()
	add_child(puffs)
	for shot: String in SHOTS:
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		var model := Models.find(SHOTS[shot].model)
		if model == null:
			var stick := BoxMesh.new()
			stick.size = Vector3(0.05, 0.05, 0.4)
			model = stick
		multimesh.mesh = model
		multimesh.instance_count = MOST_SHOTS
		multimesh.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.multimesh = multimesh
		node.custom_aabb = AABB(Vector3(-1000.0, -10.0, -1000.0), Vector3(2000.0, 40.0, 2000.0))
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_meshes[shot] = multimesh
	simulation.shot_fired.connect(_on_shot)
	simulation.trap_triggered.connect(_on_trap)
	simulation.combo_scored.connect(_on_combo)
	simulation.area_struck.connect(_on_area)
	simulation.enemy_removed.connect(_on_enemy_removed)
	simulation.grid.structure_added.connect(_on_built)
	simulation.grid.structure_removed.connect(_on_gone)


func _process(delta: float) -> void:
	if _sim == null:
		return
	puffs.time_scale = time_scale
	delta *= time_scale
	if delta > 0.0:
		_burn(delta)
	var used := {}
	for shot in _meshes:
		used[shot] = 0
	var kept := 0
	for flight: Array in _flying:
		flight[3] += delta
		if flight[3] >= flight[4]:
			if flight[5] != null:
				flight[5].call()
			continue
		_flying[kept] = flight
		kept += 1
		var shot: Dictionary = SHOTS[flight[0]]
		if used[flight[0]] >= MOST_SHOTS:
			continue
		var from: Vector3 = flight[1]
		var to: Vector3 = flight[2]
		var t: float = flight[3] / flight[4]
		var rise: float = float(shot.arc) * from.distance_to(to)
		var at := from.lerp(to, t) + Vector3.UP * rise * 4.0 * t * (1.0 - t)
		var way := (to - from) + Vector3.UP * rise * 4.0 * (1.0 - 2.0 * t)
		if way.length_squared() < 0.0001:
			way = Vector3.FORWARD
		var up := Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.RIGHT
		var basis := Basis.looking_at(way, up)
		if shot.spin > 0.0:
			basis = basis * Basis(Vector3.LEFT, flight[3] * float(shot.spin) * TAU)
		_meshes[flight[0]].set_instance_transform(used[flight[0]], Transform3D(basis, at))
		used[flight[0]] += 1
	_flying.resize(kept)
	for shot in _meshes:
		_meshes[shot].visible_instance_count = used[shot]


func _fly(shot: String, from: Vector3, to: Vector3, on_arrival = null) -> void:
	_flying.append([shot, from, to, 0.0, maxf(from.distance_to(to) / float(SHOTS[shot].speed), 0.05), on_arrival])


## Burning enemies trail fire.
func _burn(delta: float) -> void:
	for enemy: Enemy in _sim.enemies:
		if enemy.burn_time > 0.0 and randf() < delta * 14.0:
			puffs.fire(_body(enemy), enemy.radius * 0.8, 1, 1.2)


## The middle of an enemy's body.
func _body(enemy: Enemy) -> Vector3:
	var at := enemy.position()
	return Vector3(at.x, 2.0 if enemy.flying else float(enemy.def.get("height", 0.7)) * 0.55, at.y)


func _on_shot(from_cell: Vector2i, enemy: Enemy) -> void:
	var structure = _sim.grid.structure_at(from_cell)
	var type_id: String = structure.type if structure != null else ""
	var to := _body(enemy)
	var base := 1.3 if _sim.grid.get_terrain(from_cell) == Grid.Terrain.ROCK else 0.0
	if structure != null and structure.has("base"):
		base += float(structure.base.def.get("height", 1.0))
	var from := Grid.cell_to_world(from_cell) + Vector3(0.0, base + float(LAUNCH_HEIGHT.get(type_id, 1.0)), 0.0)
	var way := (Vector3(to.x, from.y, to.z) - from).normalized()
	match type_id:
		"mortar":
			var mouth := from + way * 0.3
			puffs.fire(mouth, 0.12, 4, 1.5)
			for i in 6:
				puffs.add(mouth, way * randf_range(0.3, 1.2) + Vector3(randf_range(-0.3, 0.3), randf_range(0.8, 1.6), randf_range(-0.3, 0.3)), randf_range(0.6, 1.1), 0.25, 2.6, SMOKE_COLOR, -0.3)
			var splash := float(structure.def.attack.get("splash", 1.0))
			_fly("shell", mouth, Vector3(to.x, 0.1, to.z), _blast.bind(Vector3(to.x, 0.15, to.z), splash))
		"ballista":
			_fly("bolt", from + way * 0.5, to, func() -> void: puffs.chips(to, BLOOD_COLOR, 5, 2.0, 0.06))
			puffs.dust(from + way * 0.4, 0.25, 2)
		_:
			_fly("arrow", from + way * 0.3, to)


func _blast(at: Vector3, radius: float) -> void:
	puffs.add(at + Vector3(0.0, 0.2, 0.0), Vector3.ZERO, 0.14, minf(radius, 1.5) * 0.8, 1.5, Color(1.0, 0.7, 0.32, 0.6), 0.0, 0.0, 0.3)
	puffs.fire(at, minf(radius, 1.5) * 0.45, 10, 1.8)
	puffs.dust(at, radius * 0.9, 9, Color(0.42, 0.36, 0.3, 0.6))
	puffs.chips(at, Color("4a3826"), 9, 3.6)


func _on_trap(cell: Vector2i) -> void:
	var structure = _sim.grid.structure_at(cell)
	var ground := Grid.cell_to_world(cell)
	match structure.type if structure != null else "":
		"fire_vent":
			puffs.fire(ground + Vector3(0.0, 0.2, 0.0), 0.36, 9, 2.0)
			puffs.add(ground + Vector3(0.0, 1.0, 0.0), Vector3(0.1, 0.8, 0.0), 0.9, 0.4, 2.2, SMOKE_COLOR, -0.2)
		"spike_trap":
			puffs.dust(ground, 0.45, 3)
			puffs.chips(ground + Vector3(0.0, 0.3, 0.0), BLOOD_COLOR, 5, 2.0, 0.06)
		"snare":
			puffs.dust(ground, 0.5, 5)
		"trapdoor":
			puffs.dust(ground, 0.6, 7)
		"blade_wheel":
			for i in 5:
				var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
				puffs.add(Grid.center_of(cell, structure.def) + way * 0.8 + Vector3(0.0, 0.25, 0.0), way.rotated(Vector3.UP, PI * 0.5) * 2.6 + Vector3(0.0, 1.2, 0.0), 0.3, 0.06, 0.4,
						Color(1.0, 0.85, 0.45), 6.0, 1.0, 0.8)
		"":
			# A hit from a swinging mace or a blast: dust where the enemy stood.
			puffs.dust(ground, 0.5, 3)
			puffs.chips(ground + Vector3(0.0, 0.3, 0.0), BLOOD_COLOR, 3, 2.0, 0.06)
		_:
			puffs.dust(ground, 0.4, 3)


## Mace, beam and boulder: the parts of the structure play the blow themselves
## (grid_view.strike); here the boulder rolls off and the dust flies.
func _on_area(cell: Vector2i, hit_cells: Array) -> void:
	var structure = _sim.grid.structure_at(cell)
	if structure == null:
		return
	if structure.type != "boulder":
		for hit: Vector2i in hit_cells:
			puffs.dust(Grid.cell_to_world(hit) + Vector3(0.0, 0.1, 0.0), 0.55, 4)
		return
	var perch := Grid.cell_to_world(cell) + Vector3(0.0, 1.3, 0.0)
	var sides := {}
	for hit: Vector2i in hit_cells:
		sides[(hit - cell).sign()] = true
	var reach: Array[Vector2i] = _sim.covered_cells(cell, structure.type)
	for side: Vector2i in sides:
		# The far end of the lane on that side.
		var far := cell + side
		for covered in reach:
			if (covered - cell).sign() == side and (covered - cell).length_squared() > (far - cell).length_squared():
				far = covered
		var near := Grid.cell_to_world(cell + side) + Vector3(0.0, STRIKE_HEIGHT, 0.0)
		var end := Grid.cell_to_world(far) + Vector3(0.0, STRIKE_HEIGHT, 0.0)
		_fly("boulder", perch, near, func() -> void:
			puffs.dust(near, 0.7, 6)
			_fly("boulder", near, end, func() -> void:
				puffs.dust(end, 0.9, 8)
				puffs.chips(end, STONE_COLOR, 12, 3.0, 0.12)))


func _on_enemy_removed(enemy: Enemy) -> void:
	if enemy.hp > 0.0:
		return
	var color: Color = BLOOD.get(enemy.type_id, BLOOD_COLOR)
	puffs.chips(_body(enemy), color, 4 + int(enemy.radius * 14.0), 2.0, 0.05 + enemy.radius * 0.08)
	puffs.dust(Vector3(enemy.pos.x, 0.08, enemy.pos.y), enemy.radius * 1.6, 2)


func _on_built(cell: Vector2i) -> void:
	var structure = _sim.grid.structure_at(cell)
	if structure != null:
		puffs.dust(Grid.center_of(cell, structure.def), 0.6 * Grid.footprint(structure.def).x, 6 * Grid.footprint(structure.def).x)


## Sold or broken down: splinters and dust.
func _on_gone(cell: Vector2i) -> void:
	var at := Grid.cell_to_world(cell) + Vector3(0.0, 0.3, 0.0)
	puffs.dust(at, 0.8, 8)
	puffs.chips(at, WOOD_COLOR, 7, 2.8, 0.1)
	puffs.chips(at, STONE_COLOR, 5, 2.4, 0.09)


## Bonus gold rising from where the enemy fell.
func _on_combo(enemy: Enemy, kinds: int, gold: int) -> void:
	var label := Label3D.new()
	label.text = "+%d%s" % [gold, " x%d" % kinds if kinds > 2 else ""]
	label.modulate = COMBO_COLOR
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0011
	label.font_size = 22
	label.outline_size = 8
	var at := enemy.position()
	label.position = Vector3(at.x, 1.0, at.y)
	add_child(label)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "position:y", 2.2, COMBO_SECONDS)
	tween.tween_property(label, "modulate:a", 0.0, COMBO_SECONDS).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(label.queue_free)

extends Control
## Small map of the whole board: terrain, player structures, enemies, the
## camera's position and the spawn gates. Gates the coming wave uses pulse.
## Click or drag on it to move the camera there.

const Grid = preload("res://scripts/core/grid.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")

signal jump(cell: Vector2i)

## Screen pixels per board cell.
const CELL_PIXELS := 2.0
const REDRAW_SECONDS := 0.1
const COLORS := {
	Grid.Terrain.FLOOR: Color("59604a"),
	Grid.Terrain.ROCK: Color("2a2c33"),
	Grid.Terrain.WATER: Color("2f6fb0"),
	Grid.Terrain.PIT: Color("0b0b0d"),
	Grid.Terrain.SPAWN: Color("8a2f2a"),
	Grid.Terrain.KEEP: Color("d9b23c"),
	Grid.Terrain.RESOURCE_WOOD: Color("2f5a33"),
	Grid.Terrain.RESOURCE_STONE: Color("c4c8ce"),
	Grid.Terrain.RESOURCE_IRON: Color("c46a3a"),
	Grid.Terrain.TREE: Color("1f4d2b"),
	Grid.Terrain.PASS: Color("5a4a34"),
}
const ENEMY_COLOR := Color("ff4a3a")
const FLYER_COLOR := Color("7fe6ff")
const WORKER_COLOR := Color("6aa8ff")
const KEEP_COLOR := Color("ffd84a")
const GATE_ACTIVE := Color("ff5a3a")
const GATE_IDLE := Color(1.0, 1.0, 1.0, 0.35)
const CAMERA_COLOR := Color(1.0, 1.0, 1.0, 0.9)

## Indexes of the gates the coming (or running) wave uses.
var active_gates: Array[int] = []

var _sim: Simulation
var _rig: Node3D
var _image: Image
var _texture: ImageTexture
var _clock := 0.0
var _stale := false


func setup(simulation: Simulation, camera_rig: Node3D) -> void:
	_sim = simulation
	_rig = camera_rig
	var grid := _sim.grid
	custom_minimum_size = Vector2(grid.width, grid.height) * CELL_PIXELS
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_image = Image.create(grid.width, grid.height, false, Image.FORMAT_RGB8)
	for y in grid.height:
		for x in grid.width:
			_image.set_pixel(x, y, COLORS.get(grid.get_terrain(Vector2i(x, y)), Color.BLACK))
	_texture = ImageTexture.create_from_image(_image)
	grid.terrain_changed.connect(_on_terrain_changed)


func _on_terrain_changed(cell: Vector2i) -> void:
	_image.set_pixelv(cell, COLORS.get(_sim.grid.get_terrain(cell), Color.BLACK))
	_stale = true


func _process(delta: float) -> void:
	_clock += delta
	if _clock >= REDRAW_SECONDS:
		_clock = 0.0
		if _stale:
			_stale = false
			_texture.update(_image)
		queue_redraw()


func _draw() -> void:
	if _sim == null:
		return
	draw_rect(Rect2(Vector2(-3.0, -3.0), size + Vector2(6.0, 6.0)), Color(0.0, 0.0, 0.0, 0.75))
	draw_texture_rect(_texture, Rect2(Vector2.ZERO, size), false)
	var dot := Vector2(CELL_PIXELS, CELL_PIXELS)
	for cell: Vector2i in _sim.grid.structures:
		var def: Dictionary = _sim.grid.structures[cell].def
		draw_rect(Rect2(Vector2(cell) * CELL_PIXELS, dot * Vector2(Grid.footprint(def))), Color(str(def.get("color", "b5803c"))))
	for worker in _sim.workforce.workers:
		draw_rect(Rect2(worker.pos * CELL_PIXELS - dot * 0.5, dot), WORKER_COLOR)
	for enemy in _sim.enemies:
		draw_rect(Rect2(enemy.pos * CELL_PIXELS - dot * 0.5, dot), FLYER_COLOR if enemy.flying else ENEMY_COLOR)
	draw_rect(Rect2((Vector2(_sim.grid.keep) - Vector2.ONE) * CELL_PIXELS, dot * 3.0), KEEP_COLOR)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.006)
	for i in _sim.gates.size():
		var gate: Array = _sim.gates[i]
		var at := (Vector2(gate[gate.size() / 2]) + Vector2(0.5, 0.5)) * CELL_PIXELS
		at = at.clamp(Vector2(6.0, 6.0), size - Vector2(6.0, 6.0))
		if active_gates.has(i):
			draw_circle(at, 5.0 + 4.0 * pulse, Color(GATE_ACTIVE, 0.35))
			draw_circle(at, 4.0, GATE_ACTIVE)
			draw_arc(at, 8.0 + 6.0 * pulse, 0.0, TAU, 24, Color(GATE_ACTIVE, 1.0 - pulse), 1.5)
		else:
			draw_circle(at, 3.0, GATE_IDLE)
	if _rig != null:
		var look := Vector2(_rig.position.x, _rig.position.z) * CELL_PIXELS
		# Roughly what the camera sees: wider than deep, growing with zoom distance.
		var view := Vector2(1.1, 0.6) * clampf(float(_rig.get("distance")), 6.0, 120.0) * CELL_PIXELS
		# Drawn side by side, each cut off at the rim of the map.
		var turn := Transform2D(_rig.rotation.y * -1.0, look)
		var corners: Array[Vector2] = []
		for corner in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			corners.append(turn * (corner * view))
		for i in 4:
			var side := _clipped(corners[i], corners[(i + 1) % 4], Rect2(Vector2.ZERO, size))
			if not side.is_empty():
				draw_line(side[0], side[1], CAMERA_COLOR, 1.5)


## The part of the line from `from` to `to` that lies inside `rect`: two points, or none.
static func _clipped(from: Vector2, to: Vector2, rect: Rect2) -> Array[Vector2]:
	var step := to - from
	var enter := 0.0
	var leave := 1.0
	for bound in [[-step.x, from.x - rect.position.x], [step.x, rect.end.x - from.x], [-step.y, from.y - rect.position.y], [step.y, rect.end.y - from.y]]:
		var along: float = bound[0]
		var room: float = bound[1]
		if is_zero_approx(along):
			if room < 0.0:
				return []
		elif along < 0.0:
			enter = maxf(enter, room / along)
		else:
			leave = minf(leave, room / along)
	if enter > leave:
		return []
	return [from + step * enter, from + step * leave]


func _gui_input(event: InputEvent) -> void:
	var pressed: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed
	var dragged: bool = event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT
	if pressed or dragged:
		var cell := Vector2i((event.position / CELL_PIXELS).floor())
		if _sim.grid.in_bounds(cell):
			jump.emit(cell)
		accept_event()

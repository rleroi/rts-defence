extends Node3D
## Game root. Builds the scene in code, owns the build-phase input and gold.

const Grid = preload("res://scripts/core/grid.gd")
const FlowField = preload("res://scripts/core/flow_field.gd")
const LevelLoader = preload("res://scripts/core/level_loader.gd")
const Data = preload("res://scripts/core/data.gd")
const GridView = preload("res://scripts/view/grid_view.gd")
const CameraRig = preload("res://scripts/view/camera_rig.gd")
const PathPreview = preload("res://scripts/view/path_preview.gd")
const Hud = preload("res://scripts/ui/hud.gd")

const LEVEL_PATH := "res://data/levels/level_01.txt"
const CURSOR_OK := Color(0.4, 1.0, 0.5, 0.45)
const CURSOR_BAD := Color(1.0, 0.3, 0.25, 0.45)

enum Paint { NONE, PLACE, SELL }

var grid: Grid
var flow: FlowField
var structure_defs: Dictionary = {}
var level_name := ""
var gold := 0
var selected_type := "barricade"

var _camera_rig: CameraRig
var _preview: PathPreview
var _hud: Hud
var _cursor: MeshInstance3D
var _cursor_material: StandardMaterial3D
var _paint: int = Paint.NONE
var _last_painted := Grid.INVALID_CELL
var _routes: Array = []


func _ready() -> void:
	structure_defs = Data.load_json("res://data/structures.json")
	var enemy_defs := Data.load_json("res://data/enemies.json")
	var level := LevelLoader.load_level(LEVEL_PATH)
	if level.error != "":
		push_error(level.error)
		return
	grid = level.grid
	level_name = level.name
	gold = level.gold

	var grunt: Dictionary = enemy_defs.get("grunt", {})
	var cost_per_hp := float(grunt.get("speed", 2.0)) / maxf(float(grunt.get("structure_dps", 10.0)), 0.001)
	flow = FlowField.new(grid, cost_per_hp)

	_add_environment()
	var view := GridView.new()
	add_child(view)
	view.setup(grid)
	_preview = PathPreview.new()
	add_child(_preview)
	_camera_rig = CameraRig.new()
	add_child(_camera_rig)
	_camera_rig.frame_board(grid.width, grid.height)
	_camera_rig.camera.make_current()
	_add_cursor()
	_hud = Hud.new()
	add_child(_hud)

	grid.changed.connect(_on_grid_changed)
	_on_grid_changed()


func _process(_delta: float) -> void:
	if grid == null:
		return
	var cell := _mouse_cell()
	_update_cursor(cell)
	if _paint == Paint.NONE or cell == _last_painted:
		return
	_last_painted = cell
	if _paint == Paint.PLACE:
		_try_place(cell)
	else:
		_try_sell(cell)


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return
	var wanted: int = Paint.NONE
	if event.button_index == MOUSE_BUTTON_LEFT:
		wanted = Paint.PLACE
	elif event.button_index == MOUSE_BUTTON_RIGHT:
		wanted = Paint.SELL
	else:
		return
	if event.pressed:
		_paint = wanted
		_last_painted = Grid.INVALID_CELL
	elif _paint == wanted:
		_paint = Paint.NONE


func _try_place(cell: Vector2i) -> void:
	var def: Dictionary = structure_defs.get(selected_type, {})
	var error: String = grid.place_error(cell, def)
	if error != "":
		if grid.in_bounds(cell):
			_hud.flash(error)
		return
	var cost := _gold_cost(def)
	if gold < cost:
		_hud.flash("Not enough gold")
		return
	gold -= cost
	grid.place(cell, selected_type, def)


func _try_sell(cell: Vector2i) -> void:
	if not grid.in_bounds(cell):
		return
	var structure = grid.structure_at(cell)
	if structure == null:
		return
	gold += _gold_cost(structure.def)
	grid.remove(cell)


func _gold_cost(def: Dictionary) -> int:
	return int(def.get("cost", {}).get("gold", 0))


func _on_grid_changed() -> void:
	flow.recompute()
	_routes.clear()
	for spawn in grid.spawns:
		_routes.append(flow.route(spawn))
	_preview.show_routes(_routes)
	_hud.set_status(level_name, gold, _routes)


func _mouse_cell() -> Vector2i:
	var camera: Camera3D = _camera_rig.camera
	var mouse := get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(mouse)
	var direction := camera.project_ray_normal(mouse)
	if absf(direction.y) < 0.0001:
		return Grid.INVALID_CELL
	var distance := -origin.y / direction.y
	if distance < 0.0:
		return Grid.INVALID_CELL
	return Grid.world_to_cell(origin + direction * distance)


func _update_cursor(cell: Vector2i) -> void:
	_cursor.visible = grid.in_bounds(cell)
	if not _cursor.visible:
		return
	var def: Dictionary = structure_defs.get(selected_type, {})
	var ok: bool = grid.place_error(cell, def) == "" and gold >= _gold_cost(def)
	_cursor_material.albedo_color = CURSOR_OK if ok else CURSOR_BAD
	_cursor.position = Grid.cell_to_world(cell) + Vector3(0.0, 0.08, 0.0)


func _add_cursor() -> void:
	_cursor_material = StandardMaterial3D.new()
	_cursor_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cursor_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_cursor_material.albedo_color = CURSOR_OK
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.0, 0.06, 1.0)
	mesh.material = _cursor_material
	_cursor = MeshInstance3D.new()
	_cursor.mesh = mesh
	_cursor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cursor.visible = false
	add_child(_cursor)


func _add_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("15171c")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("aab4c8")
	environment.ambient_light_energy = 0.6
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55.0, -35.0, 0.0)
	sun.shadow_enabled = true
	add_child(sun)

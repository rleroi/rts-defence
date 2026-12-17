extends Node3D
## Top-down strategy camera. The rig sits on the ground at the look-at point;
## the camera hangs behind and above it.
## WASD / arrows or middle-button drag pan, Q / E rotate, mouse wheel or trackpad pinch zooms.

const PITCH := deg_to_rad(58.0)
const PAN_SPEED := 0.9  # board cells per second, per unit of camera distance
const ROTATE_SPEED := 1.8
const DRAG_SPEED := 0.0012  # board cells per pixel, per unit of camera distance
const MIN_DISTANCE := 6.0
## In full screen, the pointer this close to the window edge pans the view.
const EDGE_PIXELS := 6.0
const MAX_DISTANCE := 130.0
const START_DISTANCE := 48.0

var camera: Camera3D
var distance := 24.0
var bounds := Rect2(0.0, 0.0, 1.0, 1.0)


func _init() -> void:
	camera = Camera3D.new()
	camera.fov = 50.0
	add_child(camera)
	_apply()


## Limits panning to the board and starts looking at the given cell.
func frame_board(width: int, height: int, focus: Vector2i) -> void:
	bounds = Rect2(0.0, 0.0, width, height)
	position = Vector3(focus.x + 0.5, 0.0, focus.y + 0.5)
	distance = clampf(maxf(width * 0.75, height * 1.2), MIN_DISTANCE, START_DISTANCE)
	_apply()


## Edge scrolling is on exactly when the game fills the screen.
func edge_scroll() -> bool:
	return get_window().mode == Window.MODE_FULLSCREEN or get_window().mode == Window.MODE_EXCLUSIVE_FULLSCREEN


func _process(delta: float) -> void:
	var pan := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		pan.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		pan.z += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		pan.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		pan.x += 1.0
	if edge_scroll() and get_window().has_focus():
		# The pointer as the screen sees it, not the window: on a display with a
		# camera notch the window ends below the top bar, and a pointer pushed
		# up into that bar has left the window but still means "scroll up".
		var window := get_window()
		var mouse := Vector2(DisplayServer.mouse_get_position() - window.position)
		pan += edge_pan(mouse, Vector2(window.size))
	if pan != Vector3.ZERO:
		position += basis * pan.normalized() * PAN_SPEED * distance * delta
		position.x = clampf(position.x, bounds.position.x, bounds.end.x)
		position.z = clampf(position.z, bounds.position.y, bounds.end.y)
	if Input.is_physical_key_pressed(KEY_Q):
		rotation.y -= ROTATE_SPEED * delta
	if Input.is_physical_key_pressed(KEY_E):
		rotation.y += ROTATE_SPEED * delta


## Which way a pointer at `mouse` pushes the view in a window of `size`.
static func edge_pan(mouse: Vector2, size: Vector2) -> Vector3:
	var pan := Vector3.ZERO
	if mouse.x <= EDGE_PIXELS:
		pan.x -= 1.0
	elif mouse.x >= size.x - EDGE_PIXELS:
		pan.x += 1.0
	if mouse.y <= EDGE_PIXELS:
		pan.z -= 1.0
	elif mouse.y >= size.y - EDGE_PIXELS:
		pan.z += 1.0
	return pan


func look_at_cell(cell: Vector2i) -> void:
	position = Vector3(cell.x + 0.5, 0.0, cell.y + 0.5)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		# Drag the ground with the middle button.
		var drag := Vector3(-event.relative.x, 0.0, -event.relative.y) * distance * DRAG_SPEED
		position += basis * drag
		position.x = clampf(position.x, bounds.position.x, bounds.end.x)
		position.z = clampf(position.z, bounds.position.y, bounds.end.y)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_at(0.9, event.position)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_at(1.1, event.position)
	elif event is InputEventMagnifyGesture:
		_zoom(1.0 / event.factor)
	elif event is InputEventPanGesture:
		_zoom(1.0 + event.delta.y * 0.05)


## Zooms and keeps the ground under the pointer under the pointer.
func _zoom_at(factor: float, pointer: Vector2) -> void:
	var before := ground_point(pointer)
	_zoom(factor)
	var after := ground_point(pointer)
	if before != Vector3.INF and after != Vector3.INF:
		position += before - after
		position.x = clampf(position.x, bounds.position.x, bounds.end.x)
		position.z = clampf(position.z, bounds.position.y, bounds.end.y)


## Where the ray through this screen point meets the ground, or Vector3.INF.
func ground_point(pointer: Vector2) -> Vector3:
	if not camera.is_inside_tree():
		return Vector3.INF
	var origin := camera.project_ray_origin(pointer)
	var direction := camera.project_ray_normal(pointer)
	if direction.y > -0.0001:
		return Vector3.INF
	return origin + direction * (-origin.y / direction.y)


func _zoom(factor: float) -> void:
	distance = clampf(distance * factor, MIN_DISTANCE, MAX_DISTANCE)
	_apply()


func _apply() -> void:
	camera.position = Vector3(0.0, sin(PITCH) * distance, cos(PITCH) * distance)
	camera.rotation = Vector3(-PITCH, 0.0, 0.0)

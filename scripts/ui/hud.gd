extends CanvasLayer
## Text overlay: level status top-left, controls bottom-left, short notices top-centre.

const FLASH_SECONDS := 2.0
const HELP_TEXT := "Left mouse: place barricade (drag to paint)   Right mouse: sell   WASD: pan   Q/E: rotate   Wheel: zoom"

var _status: Label
var _help: Label
var _flash: Label
var _flash_left := 0.0


func _init() -> void:
	_status = _make_label(22)
	_status.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_help = _make_label(16)
	_help.text = HELP_TEXT
	_help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_flash = _make_label(24)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 16)
	_flash.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_flash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_flash.add_theme_color_override("font_color", Color("ffb347"))


func _process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		_flash.modulate.a = clampf(_flash_left, 0.0, 1.0)


func set_status(level_name: String, gold: int, routes: Array) -> void:
	var lines: Array[String] = [level_name, "Gold: %d" % gold]
	for i in routes.size():
		lines.append("Gate %d: %s" % [i + 1, _describe_route(routes[i])])
	_status.text = "\n".join(lines)


func flash(message: String) -> void:
	_flash.text = message
	_flash_left = FLASH_SECONDS
	_flash.modulate.a = 1.0


func _describe_route(route: Dictionary) -> String:
	if not route.reachable:
		return "no way to the Keep"
	var steps: int = route.cells.size() - 1
	if route.sealed:
		var count: int = route.breaches.size()
		return "SEALED, enemies break %d structure%s (%d cells)" % [count, "" if count == 1 else "s", steps]
	return "route %d cells" % steps


func _make_label(font_size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	add_child(label)
	return label

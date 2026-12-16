extends CanvasLayer
## Overlay: level status top-left, controls bottom-left, notices top-centre,
## start-wave button top-right.

const Simulation = preload("res://scripts/sim/simulation.gd")

signal start_wave_pressed
signal structure_selected(type_id: String)

const FLASH_SECONDS := 2.0
const HELP_TEXT := "Left mouse: build (drag to paint)   Right mouse: sell   F: repair   G: repair all   1-9: pick structure   Space: start wave / pause   [ ]: speed   WASD: pan   Q/E: rotate   Wheel: zoom   R: restart"

var _status: Label
var _help: Label
var _flash: Label
var _banner: Label
var _start_button: Button
var _flash_left := 0.0
var _menu: HBoxContainer
var _menu_buttons: Dictionary = {}


func _init() -> void:
	_status = _make_label(22)
	_status.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_help = _make_label(15)
	_help.text = HELP_TEXT
	_help.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	_help.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_flash = _make_label(24)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 16)
	_flash.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_flash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_flash.add_theme_color_override("font_color", Color("ffb347"))
	_banner = _make_label(56)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.visible = false
	_start_button = Button.new()
	_start_button.text = "Start wave (Space)"
	_start_button.focus_mode = Control.FOCUS_NONE
	_start_button.add_theme_font_size_override("font_size", 22)
	_start_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_start_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_start_button.pressed.connect(func(): start_wave_pressed.emit())
	add_child(_start_button)


func _process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		_flash.modulate.a = clampf(_flash_left, 0.0, 1.0)


func set_status(level_name: String, simulation: Simulation, routes: Array, speed: float, paused: bool) -> void:
	var wave_count: int = simulation.waves.size()
	var lines: Array[String] = [level_name]
	match simulation.phase:
		Simulation.Phase.BUILD:
			lines.append("Wave %d of %d: build phase" % [simulation.wave_index + 1, wave_count])
		Simulation.Phase.WAVE:
			lines.append("Wave %d of %d: %d enemies on the board" % [simulation.wave_index + 1, wave_count, simulation.enemies.size()])
		_:
			lines.append("All %d waves done" % wave_count if simulation.phase == Simulation.Phase.WON else "Wave %d of %d" % [simulation.wave_index + 1, wave_count])
	lines.append("Keep: %d / %d" % [simulation.keep_health, simulation.max_keep_health])
	var income := simulation.income_per_wave()
	var owned: Array[String] = []
	for resource in Simulation.RESOURCES:
		var text := "%s: %d" % [resource.capitalize(), simulation.stock[resource]]
		if income.has(resource):
			text += " (+%d per wave)" % income[resource]
		owned.append(text)
	lines.append("   ".join(owned))
	lines.append("Speed: %s" % ("paused" if paused else "%dx" % int(speed)))
	for i in routes.size():
		lines.append("Gate %d: %s" % [i + 1, _describe_route(routes[i])])
	_status.text = "\n".join(lines)
	_start_button.visible = simulation.phase == Simulation.Phase.BUILD
	_banner.visible = simulation.phase == Simulation.Phase.WON or simulation.phase == Simulation.Phase.LOST
	if simulation.phase == Simulation.Phase.WON:
		_banner.text = "VICTORY\nPress R to play again"
	elif simulation.phase == Simulation.Phase.LOST:
		_banner.text = "THE KEEP HAS FALLEN\nPress R to try again"


## One toggle button per structure type, numbered in file order.
func set_build_menu(structure_defs: Dictionary) -> void:
	_menu = HBoxContainer.new()
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_theme_constant_override("separation", 8)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	_menu.offset_top = -100.0
	_menu.offset_bottom = -52.0
	_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_menu)
	var group := ButtonGroup.new()
	var number := 1
	for type_id: String in structure_defs:
		var def: Dictionary = structure_defs[type_id]
		var button := Button.new()
		button.text = "%d  %s  %s" % [number, def.get("name", type_id), price_text(def.get("cost", {}))]
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 16)
		button.pressed.connect(func(): structure_selected.emit(type_id))
		_menu.add_child(button)
		_menu_buttons[type_id] = button
		number += 1


## Short price label such as "60g 30w".
static func price_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for resource in Simulation.RESOURCES:
		if int(cost.get(resource, 0)) > 0:
			parts.append("%d%s" % [int(cost[resource]), resource[0]])
	return " ".join(parts) if not parts.is_empty() else "free"


func set_selected(type_id: String) -> void:
	if _menu_buttons.has(type_id):
		_menu_buttons[type_id].set_pressed_no_signal(true)


func flash(message: String) -> void:
	_flash.text = message
	_flash_left = FLASH_SECONDS
	_flash.modulate.a = 1.0


func _describe_route(route: Dictionary) -> String:
	if not route.reachable:
		return "no way to the Keep"
	var steps := int(round(route.length))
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

extends CanvasLayer
## Overlay: level status top-left, controls bottom-left, notices top-centre,
## start-wave button top-right.

const Simulation = preload("res://scripts/sim/simulation.gd")

signal start_wave_pressed
signal structure_selected(type_id: String)
signal group_chosen(group_name: String)

const FLASH_SECONDS := 2.0
const HELP_TEXT := "Left mouse: build (drag to paint)   Right mouse: sell   F: repair   G: repair all   Tab: build group   1-9: pick structure\nSpace: call wave now   P: pause   [ ]: speed   WASD or middle-drag: pan   Home: stronghold   Q/E: rotate   Wheel: zoom   R: restart"

var _status: Label
var _help: Label
var _flash: Label
var _banner: Label
var _start_button: Button
var _flash_left := 0.0
var active_group := ""
var _menu: VBoxContainer
var _menu_buttons: Dictionary = {}
var _groups: Array[String] = []
var _group_rows: Dictionary = {}
var _group_types: Dictionary = {}
var _tab_buttons: Dictionary = {}
var _type_group: Dictionary = {}


func _init() -> void:
	_status = _make_label(18)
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
	_start_button.text = "Call wave now (Space)"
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
	var wave_text := "Wave %d of %d" % [mini(simulation.wave_index + 1, wave_count), wave_count]
	match simulation.phase:
		Simulation.Phase.BUILD:
			if simulation.has_countdown():
				var left := int(ceil(maxf(simulation.countdown, 0.0)))
				lines.append("%s arrives in %d:%02d" % [wave_text, left / 60, left % 60])
			else:
				lines.append("%s: preparing" % wave_text)
		Simulation.Phase.WAVE:
			lines.append("%s: %d enemies on the board" % [wave_text, simulation.enemies.size()])
		Simulation.Phase.WON:
			lines.append("All %d waves beaten" % wave_count)
		_:
			lines.append(wave_text)
	lines.append("Keep: %d / %d" % [simulation.keep_health, simulation.max_keep_health])
	var owned: Array[String] = []
	for resource in Simulation.RESOURCES:
		owned.append("%s: %d" % [resource.capitalize(), simulation.stock[resource]])
	lines.append("   ".join(owned))
	var workers: int = simulation.workforce.workers.size()
	if workers > 0:
		var idle: int = simulation.workforce.idle_count()
		lines.append("Workers: %d%s" % [workers, " (%d idle: no trees in reach)" % idle if idle > 0 else ""])
	lines.append("Speed: %s" % ("paused" if paused else "%dx" % int(speed)))
	var coming := simulation.describe_wave(simulation.wave_index)
	if coming != "" and simulation.phase != Simulation.Phase.WON and simulation.phase != Simulation.Phase.LOST:
		lines.append("%s: %s" % ["Next wave" if simulation.phase == Simulation.Phase.BUILD else "This wave", coming])
	for i in routes.size():
		var marker := "  << this wave" if routes[i].get("active", false) else ""
		lines.append("%s gate: %s%s" % [simulation.gate_name(i), _describe_route(routes[i]), marker])
	_status.text = "\n".join(lines)
	_start_button.visible = simulation.phase == Simulation.Phase.BUILD
	if simulation.has_countdown():
		_start_button.text = "Call wave now (Space)  +%d gold" % int(maxf(simulation.countdown, 0.0) * Simulation.EARLY_CALL_BONUS)
	_banner.visible = simulation.phase == Simulation.Phase.WON or simulation.phase == Simulation.Phase.LOST
	if simulation.phase == Simulation.Phase.WON:
		var stars := simulation.stars()
		_banner.text = "VICTORY\n%s%s\nPress R to play again" % ["★".repeat(stars), "☆".repeat(3 - stars)]
	elif simulation.phase == Simulation.Phase.LOST:
		_banner.text = "THE KEEP HAS FALLEN\nPress R to try again"


## Build menu: one tab per group ("group" in the structure definition) and,
## under it, one toggle button per structure type of the shown group,
## numbered from 1 in file order.
func set_build_menu(structure_defs: Dictionary) -> void:
	_menu = VBoxContainer.new()
	_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu.add_theme_constant_override("separation", 6)
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	_menu.offset_top = -140.0
	_menu.offset_bottom = -52.0
	_menu.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_menu.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_menu)
	var tabs := _menu_row()
	var tab_group := ButtonGroup.new()
	var type_group := ButtonGroup.new()
	for type_id: String in structure_defs:
		var def: Dictionary = structure_defs[type_id]
		var group_name: String = def.get("group", "Build")
		if not _group_rows.has(group_name):
			_groups.append(group_name)
			_group_rows[group_name] = _menu_row()
			_group_types[group_name] = []
			var tab := _menu_button("%s  (Tab)" % group_name, tab_group)
			tab.pressed.connect(func(): group_chosen.emit(group_name))
			tabs.add_child(tab)
			_tab_buttons[group_name] = tab
		_group_types[group_name].append(type_id)
		_type_group[type_id] = group_name
		var number: int = _group_types[group_name].size()
		var button := _menu_button("%d  %s  %s" % [number, def.get("name", type_id), price_text(def.get("cost", {}))], type_group)
		button.pressed.connect(func(): structure_selected.emit(type_id))
		button.tooltip_text = _tooltip(def)
		_group_rows[group_name].add_child(button)
		_menu_buttons[type_id] = button
	if not _groups.is_empty():
		show_group(_groups[0])


func show_group(group_name: String) -> void:
	if not _group_rows.has(group_name):
		return
	active_group = group_name
	for other in _groups:
		_group_rows[other].visible = other == group_name
	_tab_buttons[group_name].set_pressed_no_signal(true)


## Structure types of the shown group, in menu order.
func types_in_group(group_name: String) -> Array:
	return _group_types.get(group_name, [])


func next_group() -> String:
	if _groups.is_empty():
		return ""
	return _groups[(_groups.find(active_group) + 1) % _groups.size()]


## Hover text for a menu button: what the structure does and its numbers.
func _tooltip(def: Dictionary) -> String:
	var lines: Array[String] = [def.get("description", "")]
	if def.has("health"):
		lines.append("Health %d" % int(def.health))
	if def.has("damage"):
		lines.append("Damage %d every %.1f s" % [int(def.damage), float(def.get("cooldown", 1.0))])
	if def.has("slow"):
		lines.append("Slows to %d%% speed" % int(float(def.slow) * 100.0))
	if def.has("attack"):
		var attack: Dictionary = def.attack
		lines.append("Damage %d every %.1f s, reach %s cells" % [int(attack.get("damage", 0)), float(attack.get("cooldown", 1.0)), str(attack.get("range", 1))])
	if def.has("gather"):
		var gather: Dictionary = def.gather
		lines.append("%d %s per %.0f s of work" % [int(gather.get("amount", 0)), gather.get("resource", ""), float(gather.get("work_seconds", 1.0))])
	return "\n".join(lines)


func _menu_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	_menu.add_child(row)
	return row


func _menu_button(text: String, group: ButtonGroup) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.button_group = group
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 16)
	return button


## Short price label such as "60g 30w".
static func price_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for resource in Simulation.RESOURCES:
		if int(cost.get(resource, 0)) > 0:
			parts.append("%d%s" % [int(cost[resource]), resource[0]])
	return " ".join(parts) if not parts.is_empty() else "free"


func set_selected(type_id: String) -> void:
	if _menu_buttons.has(type_id):
		show_group(_type_group[type_id])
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

extends CanvasLayer
## Overlay.
##   top left:      resource bar (stock and income per minute), status lines under it
##   top centre:    countdown, wave counter, Keep health, call-wave button, notices
##   top right:     minimap, market buttons under it
##   bottom left:   build menu: group tabs beside one card per structure
##   bottom right:  what is under the cursor, and the controls

const Simulation = preload("res://scripts/sim/simulation.gd")
const Minimap = preload("res://scripts/ui/minimap.gd")
const Icons = preload("res://scripts/ui/icons.gd")
const UiSkin = preload("res://scripts/ui/skin.gd")

signal start_wave_pressed
signal structure_selected(type_id: String)
signal group_chosen(group_name: String)
## One of the buttons for the selected structure: "upgrade", "repair" or "sell".
signal structure_action(action: String)
signal trade_pressed(resource: String, buying: bool)
## A button of the pause menu or the end screen: "resume", "retry", "next" or "menu".
signal menu_action(action: String)
## A notice was shown because something the player tried is not possible.
signal flashed(is_error: bool)
signal sound_changed(volume: float, muted: bool)
signal fullscreen_changed(on: bool)

const FLASH_SECONDS := 2.0
const GATE_ACTIVE := Color("ff8a6a")
const SEALED_COLOR := Color("ff5a4a")
const MARGIN := 12.0
const RESULT_BUTTONS_DROP := 130.0
## The damage chart under the result buttons.
const SUMMARY_DROP := 175.0
const SUMMARY_ROWS := 10
const SUMMARY_BAR := Vector2(220.0, 12.0)
const SUMMARY_BAR_COLOR := Color("d9b23c")
const SUMMARY_NAME_WIDTH := 130.0
const SUMMARY_NUMBER_WIDTH := 150.0
const INTRO_TITLE := Color("e8d9a8")
const INTRO_ICON := 44.0
const INTRO_WIDTH := 520.0
## Cards wrap after this many, so the row never runs under the panels bottom right.
const CARDS_PER_ROW := 6
const HELP_TEXT := "Left mouse: build (drag paints) / select    Right mouse or Esc: cancel
X or Delete: sell (hold X and move: sell a row)    U: upgrade (Shift: all alike)
F: repair    G: repair all    Tab: group    1-9: structure    Space: call wave
P: pause    [ ]: speed    R: restart    Esc: menu
WASD / middle-drag: pan    Q/E: rotate    Wheel: zoom to pointer    Home: stronghold"
const PANEL_COLOR := Color(0.07, 0.08, 0.1, 0.9)
const BORDER_COLOR := Color("6b5a3a")
const ACCENT_COLOR := Color("3d8bff")
const DIM_TEXT := Color("9aa3ad")
const GAIN_COLOR := Color("7fd67a")
const LOSS_COLOR := Color("e0735a")
const RESOURCE_COLORS := {"gold": Color("ffd24a"), "wood": Color("b5803c"), "stone": Color("c4c8ce"), "iron": Color("7f93a8"), "food": Color("e07a4a")}
const KEEP_FULL := Color("4fd65a")
const KEEP_LOW := Color("e0392b")
## Where the trough sits inside the health bar frame art, as shares of its size.
const KEEP_TROUGH := Rect2(0.175, 0.3, 0.69, 0.4)
const KEEP_ART_WIDTH := 210.0

var active_group := ""
## Extra damage per other kind of trap ("combo" in the rules), for the card texts.
var chain_bonus := 0.0
var minimap: Minimap

var _status: Label
var _flash: Label
var _banner: Label
var _card_panel: PanelContainer
## Rows of the Esc menu; the game scene may add its own (sound settings).
var pause_box: VBoxContainer
var volume_slider: HSlider
var mute_box: CheckBox
var fullscreen_box: CheckBox
var _result_buttons: HBoxContainer
var _summary_panel: PanelContainer
var _next_button: Button
var _pause_panel: PanelContainer
var _intro_panel: PanelContainer
var intro_button: Button
## Whether a level follows this one; set by the game scene.
var has_next_level := false
var _info: Label
var _start_button: Button
var _timer_title: Label
var _timer_value: Label
var _wave_value: Label
var _keep_value: Label
var _keep_bar: ProgressBar
var _keep_fill: StyleBoxFlat
var _keep_art_fill: TextureRect
var _amounts: Dictionary = {}
var _rates: Dictionary = {}
var _trade: GridContainer
var _wave_panel: PanelContainer
var _wave_rows: VBoxContainer
var _wave_shown := ""
var _speed_icon: TextureRect
var _speed_label: Label
var _workers_label: Label
var _hunger_icon: TextureRect
var _stars: HBoxContainer
var _info_panel: PanelContainer
var _actions: HBoxContainer
var _action_buttons: Dictionary = {}  # action id -> Button
var _level_label: Label
var _flash_left := 0.0
var _menu_buttons: Dictionary = {}
var _groups: Array[String] = []
var _group_rows: Dictionary = {}
var _group_types: Dictionary = {}
var _tab_buttons: Dictionary = {}
var _type_group: Dictionary = {}


func _init() -> void:
	_build_resource_bar()
	_build_centre()
	# Speed and people in one row of small icons, warnings as text under it.
	var facts := HBoxContainer.new()
	facts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	facts.add_theme_constant_override("separation", 6)
	facts.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE)
	facts.position = Vector2(MARGIN + 4.0, 76.0)
	add_child(facts)
	_speed_icon = Icons.make("ui_play", 26.0)
	if _speed_icon != null:
		facts.add_child(_speed_icon)
	_speed_label = _make_label(16, facts)
	_speed_label.custom_minimum_size.x = 64.0
	var worker_icon := Icons.make("ui_worker", 26.0)
	if worker_icon != null:
		worker_icon.tooltip_text = "Workers / housing"
		worker_icon.mouse_filter = Control.MOUSE_FILTER_PASS
		facts.add_child(worker_icon)
	_workers_label = _make_label(16, facts)
	_hunger_icon = Icons.make("ui_hunger", 26.0)
	if _hunger_icon != null:
		_hunger_icon.visible = false
		facts.add_child(_hunger_icon)
	# Warnings, then the gate panel, stacked so neither covers the other.
	var left := VBoxContainer.new()
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_theme_constant_override("separation", 6)
	left.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE)
	left.position = Vector2(MARGIN, 108.0)
	add_child(left)
	_level_label = _make_label(14, facts)
	_level_label.add_theme_color_override("font_color", DIM_TEXT)
	_status = _make_label(15, left)
	_status.add_theme_color_override("font_color", Color("ffcf6a"))
	# Who comes through which gate, with portraits; sits under the status lines.
	_wave_panel = _make_panel()
	_wave_panel.add_theme_stylebox_override("panel", UiSkin.parchment_style())
	_wave_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_panel.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	left.add_child(_wave_panel)
	_wave_rows = VBoxContainer.new()
	_wave_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_rows.add_theme_constant_override("separation", 2)
	_wave_panel.add_child(_wave_rows)
	_banner = _make_label(56)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.visible = false
	_stars = HBoxContainer.new()
	_stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stars.alignment = BoxContainer.ALIGNMENT_CENTER
	_stars.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_stars.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_stars.grow_vertical = Control.GROW_DIRECTION_BOTH
	_stars.visible = false
	add_child(_stars)
	# Under the banner once the level is over.
	_result_buttons = HBoxContainer.new()
	_result_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_result_buttons.add_theme_constant_override("separation", 14)
	_result_buttons.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_result_buttons.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_result_buttons.position.y += RESULT_BUTTONS_DROP
	_result_buttons.visible = false
	add_child(_result_buttons)
	_next_button = _action_button(_result_buttons, "Next level", "next")
	_action_button(_result_buttons, "Retry (R)", "retry")
	_action_button(_result_buttons, "Menu", "menu")
	# Esc menu.
	_pause_panel = _make_panel()
	_pause_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_pause_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pause_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_pause_panel.visible = false
	add_child(_pause_panel)
	pause_box = VBoxContainer.new()
	pause_box.add_theme_constant_override("separation", 10)
	_pause_panel.add_child(pause_box)
	var pause_title := _make_label(26, pause_box)
	pause_title.text = "Paused"
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_action_button(pause_box, "Resume (Esc)", "resume")
	_action_button(pause_box, "Restart level", "retry")
	_action_button(pause_box, "Back to menu", "menu")
	# Bottom right: controls in a panel, hover info above it.
	var corner := VBoxContainer.new()
	corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner.alignment = BoxContainer.ALIGNMENT_END
	corner.add_theme_constant_override("separation", 8)
	corner.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	corner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	corner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(corner)
	# Same frame as the rest of the HUD.
	_info_panel = _make_panel()
	_info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_info_panel.visible = false
	corner.add_child(_info_panel)
	var info_box := VBoxContainer.new()
	info_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_box.add_theme_constant_override("separation", 8)
	(_info_panel if _info_panel != null else corner).add_child(info_box)
	_info = _make_label(16, info_box)
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_actions = HBoxContainer.new()
	_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_actions.alignment = BoxContainer.ALIGNMENT_END
	_actions.add_theme_constant_override("separation", 8)
	_actions.visible = false
	info_box.add_child(_actions)


func _process(delta: float) -> void:
	if _flash_left > 0.0:
		_flash_left -= delta
		_flash.modulate.a = clampf(_flash_left, 0.0, 1.0)


func _build_resource_bar() -> void:
	var panel := _make_panel()
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE)
	panel.position = Vector2(MARGIN, 8.0)
	add_child(panel)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)
	for resource in Simulation.RESOURCES:
		var cell := HBoxContainer.new()
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_theme_constant_override("separation", 5)
		cell.tooltip_text = resource.capitalize()
		row.add_child(cell)
		var icon := Icons.make(resource, 32.0)
		if icon != null:
			cell.add_child(icon)
		else:
			var swatch := ColorRect.new()
			swatch.color = RESOURCE_COLORS.get(resource, Color.WHITE)
			swatch.custom_minimum_size = Vector2(16.0, 16.0)
			swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(swatch)
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_theme_constant_override("separation", -2)
		cell.add_child(column)
		var amount := _make_label(20, column)
		amount.custom_minimum_size.x = 54.0
		var rate := _make_label(12, column)
		rate.add_theme_constant_override("outline_size", 0)
		_amounts[resource] = amount
		_rates[resource] = rate


func _build_centre() -> void:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	column.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE)
	column.offset_top = 8.0
	column.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(column)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	var timer := _boxed(row, 140.0)
	_timer_title = _small_title(timer, "Next wave in")
	_timer_value = _big_value(timer)
	var wave := _boxed(row, 90.0)
	_small_title(wave, "Wave")
	_wave_value = _big_value(wave)
	var keep := _boxed(row, 190.0)
	_small_title(keep, "Keep health")
	var frame_art := Icons.frame("health_frame")
	var fill_art := Icons.frame("health_fill")
	if frame_art != null and fill_art != null:
		var art := TextureRect.new()
		art.texture = frame_art
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.custom_minimum_size = Vector2(KEEP_ART_WIDTH, KEEP_ART_WIDTH * frame_art.get_height() / frame_art.get_width())
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		keep.add_child(art)
		_keep_art_fill = TextureRect.new()
		_keep_art_fill.texture = fill_art
		_keep_art_fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_keep_art_fill.stretch_mode = TextureRect.STRETCH_SCALE
		_keep_art_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_keep_art_fill.anchor_left = KEEP_TROUGH.position.x
		_keep_art_fill.anchor_top = KEEP_TROUGH.position.y
		_keep_art_fill.anchor_bottom = KEEP_TROUGH.end.y
		_keep_art_fill.anchor_right = KEEP_TROUGH.end.x
		art.add_child(_keep_art_fill)
		_keep_value = _make_label(14, art)
		_keep_value.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_keep_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_keep_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_keep_bar = ProgressBar.new()
	_keep_bar.visible = _keep_art_fill == null
	_keep_bar.show_percentage = false
	_keep_bar.custom_minimum_size = Vector2(150.0, 24.0)
	_keep_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.0, 0.0, 0.0, 0.6)
	back.set_corner_radius_all(4)
	_keep_fill = StyleBoxFlat.new()
	_keep_fill.bg_color = KEEP_FULL
	_keep_fill.set_corner_radius_all(4)
	_keep_bar.add_theme_stylebox_override("background", back)
	_keep_bar.add_theme_stylebox_override("fill", _keep_fill)
	keep.add_child(_keep_bar)
	if _keep_art_fill == null:
		_keep_value = _make_label(15, _keep_bar)
		_keep_value.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_keep_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_keep_value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_start_button = Button.new()
	_start_button.text = "Call wave now (Space)"
	_start_button.focus_mode = Control.FOCUS_NONE
	_start_button.add_theme_font_size_override("font_size", 16)
	_style_button(_start_button)
	_start_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_start_button.pressed.connect(func(): start_wave_pressed.emit())
	column.add_child(_start_button)
	_flash = _make_label(22, column)
	_flash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_flash.add_theme_color_override("font_color", Color("ffb347"))


func set_status(level_name: String, simulation: Simulation, routes: Array, speed: float, paused: bool) -> void:
	for resource in Simulation.RESOURCES:
		_amounts[resource].text = _thousands(simulation.stock[resource])
		var rate := simulation.income_per_minute(resource)
		_rates[resource].text = "%s%d / min" % ["+" if rate >= 0 else "", rate]
		_rates[resource].add_theme_color_override("font_color", LOSS_COLOR if rate < 0 else (GAIN_COLOR if rate > 0 else DIM_TEXT))
	var wave_count: int = simulation.waves.size()
	if simulation.endless.is_empty():
		_wave_value.text = "%d / %d" % [mini(simulation.wave_index + 1, wave_count), wave_count]
	else:
		_wave_value.text = "%d" % (simulation.wave_index + 1)
	match simulation.phase:
		Simulation.Phase.BUILD:
			_timer_title.text = "Next wave in"
			if simulation.has_countdown():
				var left := int(ceil(maxf(simulation.countdown, 0.0)))
				_timer_value.text = "%02d:%02d" % [left / 60, left % 60]
			else:
				_timer_value.text = "--:--"
		Simulation.Phase.WAVE:
			_timer_title.text = "Enemies"
			_timer_value.text = str(simulation.enemies.size())
		_:
			_timer_title.text = "Battle"
			_timer_value.text = "over"
	var share := float(simulation.keep_health) / maxf(float(simulation.max_keep_health), 1.0)
	_keep_bar.value = share * 100.0
	_keep_fill.bg_color = KEEP_LOW.lerp(KEEP_FULL, share)
	if _keep_art_fill != null:
		_keep_art_fill.anchor_right = KEEP_TROUGH.position.x + KEEP_TROUGH.size.x * share
		_keep_art_fill.offset_right = 0.0
		_keep_art_fill.visible = share > 0.0
		_keep_art_fill.modulate = Color(1.0, 0.35, 0.3) if share < 0.34 else Color.WHITE
	_keep_value.text = "%d / %d" % [simulation.keep_health, simulation.max_keep_health]

	var lines: Array[String] = []
	_level_label.text = "   %s" % level_name
	_speed_label.text = "paused" if paused else "%dx" % int(speed)
	if _speed_icon != null:
		_speed_icon.texture = Icons.find("ui_pause" if paused else ("ui_play" if speed <= 1.0 else "ui_fast"))
	var workers: int = simulation.workforce.workers.size()
	var housing := simulation.housing()
	_workers_label.text = ("%d" % workers if housing < 0 else "%d / %d" % [workers, housing]) if _speed_icon != null else ("Workers: %d" % workers if housing < 0 else "Workers: %d / %d housed" % [workers, housing])
	if _hunger_icon != null:
		_hunger_icon.visible = simulation.hungry
	if workers > 0 or housing >= 0:
		var idle: int = simulation.workforce.idle_count()
		if idle > 0:
			lines.append("%d woodcutter%s idle: no trees in reach" % [idle, "" if idle == 1 else "s"])
		if simulation.workforce.unstaffed > 0:
			lines.append("%d building%s or weapon%s without a worker: build houses" % [simulation.workforce.unstaffed, "" if simulation.workforce.unstaffed == 1 else "s", "" if simulation.workforce.unstaffed == 1 else "s"])
		var cut_off: int = simulation.workforce.vacant_count("route")
		if cut_off > 0:
			lines.append("%d building%s without a worker: no way there from the stronghold" % [cut_off, "" if cut_off == 1 else "s"])
		if simulation.hungry:
			lines.append("Workers are hungry: half speed, no tax. Build farms")
	var trade_advice := simulation.trade_advice()
	if trade_advice != "":
		lines.append(trade_advice)
	if simulation.phase == Simulation.Phase.BUILD:
		lines.append_array(simulation.wave_advice(simulation.wave_index))
		var hint_at := int(simulation.rules.get("advice", {}).get("upgrade_hint_at", 0))
		var upgradable := simulation.upgradable_count() if hint_at > 0 else 0
		if upgradable >= hint_at and hint_at > 0:
			lines.append("%d structures can be upgraded now: click one, or U over it (Shift+U: all alike)" % upgradable)
	var over := simulation.phase == Simulation.Phase.WON or simulation.phase == Simulation.Phase.LOST
	_show_wave(simulation, routes, over)
	_status.text = "\n".join(lines)
	_status.visible = not lines.is_empty()
	_start_button.visible = simulation.phase == Simulation.Phase.BUILD
	if simulation.has_countdown():
		var bonus := simulation.early_call_bonus()
		_start_button.text = "Call wave now (Space)" + ("  +%d gold" % bonus if bonus > 0 else "")
	else:
		_start_button.text = "Start the first wave (Space)" if simulation.wave_index == 0 else "Start wave (Space)"
	if _trade != null:
		_trade.visible = simulation.has_market()
	_banner.visible = over
	_result_buttons.visible = over
	if over and _summary_panel == null:
		show_group("")
		_show_summary(simulation.damage_summary())
	_next_button.visible = has_next_level and simulation.phase == Simulation.Phase.WON
	if simulation.phase == Simulation.Phase.WON:
		var stars := simulation.stars()
		if Icons.find("ui_star") != null:
			_banner.text = "VICTORY\n\n"
			if _stars.get_child_count() == 0:
				for i in 3:
					_stars.add_child(Icons.make("ui_star" if i < stars else "ui_star_empty", 72.0))
			_stars.visible = true
		else:
			_banner.text = "VICTORY\n%s%s\n" % ["★".repeat(stars), "☆".repeat(3 - stars)]
	elif simulation.phase == Simulation.Phase.LOST:
		_banner.text = "THE KEEP HAS FALLEN\n%s\n" % ("" if simulation.endless.is_empty() else "%d waves survived" % simulation.wave_index)


## What worked: one bar per weapon type built this game, by damage dealt, with
## how many were built and their kills. Shown once, when the level ends.
func _show_summary(rows: Array) -> void:
	_summary_panel = _make_panel()
	_summary_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_summary_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_summary_panel.grow_vertical = Control.GROW_DIRECTION_END
	_summary_panel.position.y += SUMMARY_DROP
	_summary_panel.visible = not rows.is_empty()
	add_child(_summary_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	_summary_panel.add_child(box)
	box.add_child(UiSkin.make_label("Damage dealt by your structures", 14, UiSkin.DIM_TEXT))
	var most := 1
	for row: Dictionary in rows:
		most = maxi(most, int(row.dealt))
	for row: Dictionary in rows.slice(0, SUMMARY_ROWS):
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		box.add_child(line)
		if Icons.find(row.type) != null:
			line.add_child(Icons.make(row.type, 20.0))
		var title := UiSkin.make_label("%s x%d" % [row.name, row.built], 14)
		title.custom_minimum_size.x = SUMMARY_NAME_WIDTH
		line.add_child(title)
		var track := Control.new()
		track.custom_minimum_size = SUMMARY_BAR
		track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(track)
		var bar := ColorRect.new()
		bar.color = SUMMARY_BAR_COLOR
		bar.size = Vector2(maxf(SUMMARY_BAR.x * float(row.dealt) / float(most), 2.0), SUMMARY_BAR.y)
		track.add_child(bar)
		var numbers := UiSkin.make_label("%d damage, %d kills" % [row.dealt, row.kills], 14, UiSkin.DIM_TEXT)
		numbers.custom_minimum_size.x = SUMMARY_NUMBER_WIDTH
		line.add_child(numbers)


## Fills the gate panel: one row per gate with the length of its route (the
## number to push up when building a maze) and, for gates the wave uses, a
## badge and a count per enemy type. Gates that sit this wave out are dimmed.
func _show_wave(simulation: Simulation, routes: Array, over: bool) -> void:
	_wave_panel.visible = not over and not routes.is_empty()
	if not _wave_panel.visible:
		return
	var key := "%d %d" % [simulation.wave_index, simulation.phase]
	for route in routes:
		key += " %s %d %s %d" % [route.get("active", false), int(round(route.length)), route.sealed, route.breaches.size()]
	if key == _wave_shown:
		return
	_wave_shown = key
	for child in _wave_rows.get_children():
		_wave_rows.remove_child(child)
		child.queue_free()
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave_rows.add_child(heading)
	var alarm := Icons.make("ui_alarm", 22.0)
	if alarm != null:
		heading.add_child(alarm)
	var title := _make_label(13, heading)
	title.text = "Next wave" if simulation.phase == Simulation.Phase.BUILD else "This wave"
	title.uppercase = true
	title.add_theme_color_override("font_color", UiSkin.INK)
	title.add_theme_constant_override("outline_size", 0)
	for i in routes.size():
		var route: Dictionary = routes[i]
		var active: bool = route.get("active", false)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 4)
		row.custom_minimum_size.y = 34.0
		_wave_rows.add_child(row)
		var gate := _make_label(15, row)
		gate.text = simulation.gate_name(i)
		gate.custom_minimum_size.x = 52.0
		gate.add_theme_color_override("font_color", UiSkin.INK_ALERT if active else UiSkin.INK_DIM)
		gate.add_theme_constant_override("outline_size", 0)
		var way := _make_label(13, row)
		way.custom_minimum_size.x = 74.0
		way.text = _describe_route(route)
		way.add_theme_color_override("font_color", UiSkin.INK_ALERT if route.sealed or not route.reachable else (UiSkin.INK if active else UiSkin.INK_DIM))
		way.add_theme_constant_override("outline_size", 0)
		way.tooltip_text = "Length of the way from this gate to the Keep"
		way.mouse_filter = Control.MOUSE_FILTER_PASS
		if not active:
			continue
		for group in simulation.gate_groups(simulation.wave_index, i):
			var portrait := Icons.make("enemy_%s" % group.type, 34.0)
			if portrait != null:
				var enemy_def: Dictionary = simulation.enemy_defs.get(group.type, {})
				portrait.tooltip_text = "%s\n%s" % [enemy_def.get("name", group.type), enemy_def.get("description", "")]
				portrait.mouse_filter = Control.MOUSE_FILTER_PASS
				row.add_child(portrait)
			var count := _make_label(15, row)
			count.text = ("%d" if portrait != null else "%d " + str(simulation.enemy_defs.get(group.type, {}).get("name", group.type))) % group.count
			count.custom_minimum_size.x = 30.0
			count.add_theme_color_override("font_color", UiSkin.INK)
			count.add_theme_constant_override("outline_size", 0)


## Build menu, bottom left: a column of group tabs ("group" in the structure
## definition) and, beside it, one card per structure type of the shown group,
## numbered from 1 in file order.
func set_build_menu(structure_defs: Dictionary) -> void:
	var menu := HBoxContainer.new()
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_theme_constant_override("separation", 6)
	menu.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	menu.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(menu)
	var tab_panel := _make_panel()
	menu.add_child(tab_panel)
	var tabs := VBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	tab_panel.add_child(tabs)
	_card_panel = _make_panel()
	menu.add_child(_card_panel)
	var rows := VBoxContainer.new()
	_card_panel.add_child(rows)
	var tab_group := ButtonGroup.new()
	var type_group := ButtonGroup.new()
	for type_id: String in structure_defs:
		var def: Dictionary = structure_defs[type_id]
		var group_name: String = def.get("group", "Build")
		if not _group_rows.has(group_name):
			_groups.append(group_name)
			var row := GridContainer.new()
			row.columns = CARDS_PER_ROW
			row.add_theme_constant_override("h_separation", 6)
			row.add_theme_constant_override("v_separation", 6)
			rows.add_child(row)
			_group_rows[group_name] = row
			_group_types[group_name] = []
			var tab := _menu_button(group_name, tab_group, 18)
			tab.custom_minimum_size = Vector2(150.0, 44.0)
			tab.icon = Icons.find("tab_%s" % group_name.to_lower())
			tab.expand_icon = true
			tab.add_theme_constant_override("icon_max_width", 36)
			tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
			tab.tooltip_text = "Tab: next group. Click again to close."
			tab.pressed.connect(func(): group_chosen.emit(group_name))
			tabs.add_child(tab)
			_tab_buttons[group_name] = tab
		_group_types[group_name].append(type_id)
		_type_group[type_id] = group_name
		var number: int = _group_types[group_name].size()
		var card := _menu_button("", type_group, 14)
		card.custom_minimum_size = Vector2(122.0, 158.0)
		card.pressed.connect(func(): structure_selected.emit(type_id))
		card.tooltip_text = _tooltip(def)
		_fill_card(card, number, type_id, def)
		_group_rows[group_name].add_child(card)
		_menu_buttons[type_id] = card
	if not _groups.is_empty():
		# A level opens with nothing in hand and no group open.
		show_group("")


## Card face: hotkey number, the structure's icon (or a block in its colour), name, price.
func _fill_card(card: Button, number: int, type_id: String, def: Dictionary) -> void:
	var face := VBoxContainer.new()
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 13)
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.add_theme_constant_override("separation", 3)
	card.add_child(face)
	var key := _make_label(12, face)
	key.text = str(number)
	key.add_theme_color_override("font_color", DIM_TEXT)
	key.add_theme_constant_override("outline_size", 0)
	var icon := Icons.make(type_id, 68.0)
	if icon != null:
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
		face.add_child(icon)
	var swatch := ColorRect.new()
	swatch.visible = icon == null
	swatch.color = Color(str(def.get("color", "b5803c")))
	var side := 26.0 + 20.0 * clampf(float(def.get("width", 0.8)), 0.3, 1.0)
	swatch.custom_minimum_size = Vector2(side, 14.0 + 26.0 * clampf(float(def.get("height", 0.5)), 0.1, 1.4) / 1.4)
	swatch.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	swatch.size_flags_vertical = Control.SIZE_SHRINK_END | Control.SIZE_EXPAND
	swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_child(swatch)
	var title := _make_label(14, face)
	title.text = def.get("name", "")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var price := _make_label(13, face)
	price.text = price_text(def.get("cost", {}))
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	price.add_theme_color_override("font_color", RESOURCE_COLORS.gold)


## Shows the cards of one build group; "" closes the card panel.
func show_group(group_name: String) -> void:
	if group_name != "" and not _group_rows.has(group_name):
		return
	active_group = group_name
	_card_panel.visible = group_name != ""
	for other in _groups:
		_group_rows[other].visible = other == group_name
		_tab_buttons[other].set_pressed_no_signal(other == group_name)


## Structure types of the shown group, in menu order.
func types_in_group(group_name: String) -> Array:
	return _group_types.get(group_name, [])


func next_group() -> String:
	if _groups.is_empty():
		return ""
	return _groups[(_groups.find(active_group) + 1) % _groups.size()]


## Hover text for a menu card: what the structure does and its numbers.
func _tooltip(def: Dictionary) -> String:
	var lines: Array[String] = [def.get("description", "")]
	if def.has("good_against"):
		lines.append("Good against: %s" % def.good_against)
	if def.has("poor_against"):
		lines.append("Poor against: %s" % def.poor_against)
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
	if def.has("burn"):
		lines.append("Burns for %d a second over %.0f s, every %.0f s" % [int(def.burn.get("dps", 0)), float(def.burn.get("seconds", 1.0)), float(def.get("cooldown", 1.0))])
	if def.has("drop"):
		lines.append("Drops %d enemies, then resets for %.0f s. Heavy ones walk over it" % [int(def.drop.get("max", 1)), float(def.get("cooldown", 1.0))])
	if def.has("reach"):
		lines.append("Catches everything within %d cell%s around it" % [int(def.reach), "" if int(def.reach) == 1 else "s"])
	if def.get("attack", {}).has("push"):
		lines.append("Shoves %d cells; into a pit or water kills. Heavy enemies stand firm" % int(def.attack.push.get("cells", 1)))
	if def.has("stun"):
		lines.append("Holds for %.1f s, every %.0f s" % [float(def.stun), float(def.get("cooldown", 1.0))])
	if def.has("max_hits"):
		lines.append("Cuts at most %d enemies at a time" % int(def.max_hits))
	if def.has("crew"):
		lines.append("Needs one worker: a bed and food. Cannot fire until the worker is there")
	if def.get("combo", false) and chain_bonus > 0.0:
		lines.append("Trap chain: +%d%% damage for each other kind of trap that got the enemy first" % int(round(chain_bonus * 100.0)))
	if def.has("housing"):
		lines.append("Houses %d workers" % int(def.housing))
	for upgrade in def.get("upgrades", []):
		lines.append("Upgrade (U): %s  %s" % [upgrade.get("name", ""), price_text(upgrade.get("cost", {}))])
	return "\n".join(lines)


func _menu_button(text: String, group: ButtonGroup, font_size: int) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.button_group = group
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", font_size)
	var plain := Icons.frame("button")
	var selected := Icons.frame("button_selected")
	if plain != null and selected != null:
		button.add_theme_stylebox_override("normal", _texture_style(plain, 16, 6, 0, Color(0.8, 0.8, 0.8)))
		button.add_theme_stylebox_override("hover", _texture_style(plain, 16, 6, 0, Color(1.25, 1.25, 1.25)))
		for state in ["pressed", "hover_pressed"]:
			button.add_theme_stylebox_override(state, _texture_style(selected, 20, 6, 4, Color.WHITE))
		return button
	var chosen := StyleBoxFlat.new()
	chosen.bg_color = Color(ACCENT_COLOR, 0.35)
	chosen.border_color = ACCENT_COLOR
	chosen.set_border_width_all(2)
	chosen.set_corner_radius_all(5)
	chosen.set_content_margin_all(6)
	button.add_theme_stylebox_override("pressed", chosen)
	return button


func _style_button(button: Button) -> void:
	UiSkin.style_button(button)


func _texture_style(texture: Texture2D, slice: int, content: int, grow: int, tint: Color) -> StyleBoxTexture:
	return UiSkin.texture_style(texture, slice, content, grow, tint)


## A button that reports itself through menu_action.
func _action_button(parent: Control, text: String, action: String) -> Button:
	var button := UiSkin.make_button(text)
	button.custom_minimum_size.x = 170.0
	button.pressed.connect(func(): menu_action.emit(action))
	parent.add_child(button)
	return button


## Volume slider and mute box in the pause menu.
func add_sound_settings(volume: float, muted: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	pause_box.add_child(row)
	var label := _make_label(15, row)
	label.text = "Sound"
	volume_slider = HSlider.new()
	volume_slider.min_value = 0.0
	volume_slider.max_value = 1.0
	volume_slider.step = 0.05
	volume_slider.value = volume
	volume_slider.custom_minimum_size = Vector2(110.0, 24.0)
	volume_slider.focus_mode = Control.FOCUS_NONE
	row.add_child(volume_slider)
	mute_box = CheckBox.new()
	mute_box.text = "Mute"
	mute_box.button_pressed = muted
	mute_box.focus_mode = Control.FOCUS_NONE
	row.add_child(mute_box)
	volume_slider.value_changed.connect(func(_value: float): sound_changed.emit(volume_slider.value, mute_box.button_pressed))
	mute_box.toggled.connect(func(_on: bool): sound_changed.emit(volume_slider.value, mute_box.button_pressed))


## Check box in the pause menu for panning at the window edge.
## Full screen also turns edge scrolling on: in a window the pointer at the
## edge is on its way to something else.
func add_fullscreen_setting(on: bool) -> void:
	fullscreen_box = CheckBox.new()
	fullscreen_box.text = "Full screen (F11): pointer at the edge scrolls"
	fullscreen_box.button_pressed = on
	fullscreen_box.focus_mode = Control.FOCUS_NONE
	fullscreen_box.toggled.connect(func(pressed: bool): fullscreen_changed.emit(pressed))
	pause_box.add_child(fullscreen_box)


## The list of keys and mouse controls, at the foot of the pause menu.
func add_controls_help() -> void:
	var help := _make_label(13, pause_box)
	help.text = HELP_TEXT
	help.add_theme_color_override("font_color", DIM_TEXT)
	help.add_theme_constant_override("outline_size", 0)


## What a level brings for the first time: a panel in the middle of the screen
## with one row per entry ({icon, name, text}) under each heading, and a button
## that puts it away. sections: [{title, rows}].
func show_intro(title: String, sections: Array) -> void:
	hide_intro()
	_intro_panel = _make_panel()
	_intro_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_intro_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_intro_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_intro_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_intro_panel.add_child(box)
	box.add_child(UiSkin.make_label(title, 26, INTRO_TITLE))
	for section: Dictionary in sections:
		box.add_child(UiSkin.make_label(section.title, 14, UiSkin.DIM_TEXT))
		for row: Dictionary in section.rows:
			var line := HBoxContainer.new()
			line.add_theme_constant_override("separation", 10)
			box.add_child(line)
			if Icons.find(row.icon) != null:
				line.add_child(Icons.make(row.icon, INTRO_ICON))
			var words := VBoxContainer.new()
			words.add_theme_constant_override("separation", 0)
			line.add_child(words)
			words.add_child(UiSkin.make_label(row.name, 17))
			var text := UiSkin.make_label(row.text, 14, UiSkin.DIM_TEXT)
			text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			text.custom_minimum_size.x = INTRO_WIDTH
			words.add_child(text)
	intro_button = UiSkin.make_button("Start", 18)
	intro_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	intro_button.pressed.connect(hide_intro)
	box.add_child(intro_button)


func hide_intro() -> void:
	if _intro_panel != null:
		_intro_panel.queue_free()
		_intro_panel = null


func intro_shown() -> bool:
	return _intro_panel != null


func show_pause_menu(shown: bool) -> void:
	_pause_panel.visible = shown


func pause_menu_shown() -> bool:
	return _pause_panel.visible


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
	for other in _menu_buttons:
		_menu_buttons[other].set_pressed_no_signal(other == type_id)


## Text about whatever is under the cursor, shown bottom right.
func set_info(text: String) -> void:
	if _info.text != text:
		_info.text = text
	if _info_panel != null and _info_panel.visible != (text != ""):
		_info_panel.visible = text != ""


## Buttons under the info text for the selected structure. Each entry:
## { id, text, tip, enabled }. An empty list hides the row.
func set_actions(actions: Array) -> void:
	# Called several times a second: only touch what differs. Hiding and showing
	# a button again would drop its hover and swallow a click in progress.
	if _actions.visible == actions.is_empty():
		_actions.visible = not actions.is_empty()
	var wanted := {}
	for action: Dictionary in actions:
		wanted[action.id] = true
	for id in _action_buttons:
		if _action_buttons[id].visible != wanted.has(id):
			_action_buttons[id].visible = wanted.has(id)
	for action: Dictionary in actions:
		if not _action_buttons.has(action.id):
			var button := Button.new()
			button.focus_mode = Control.FOCUS_NONE
			button.add_theme_font_size_override("font_size", 15)
			button.icon = Icons.find("ui_%s" % action.get("icon", action.id))
			button.custom_minimum_size = Vector2(0.0, 38.0)
			button.add_theme_constant_override("icon_max_width", 26)
			_style_button(button)
			var id: String = action.id
			button.pressed.connect(func(): structure_action.emit(id))
			_actions.add_child(button)
			_action_buttons[id] = button
		var shown: Button = _action_buttons[action.id]
		if shown.text != action.text:
			shown.text = action.text
		if shown.tooltip_text != action.get("tip", ""):
			shown.tooltip_text = action.get("tip", "")
		if shown.disabled == action.get("enabled", true):
			shown.disabled = not action.get("enabled", true)


## Minimap in the top right corner.
func add_minimap(simulation: Simulation, camera_rig: Node3D) -> void:
	minimap = Minimap.new()
	add_child(minimap)
	minimap.setup(simulation, camera_rig)
	minimap.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	minimap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var art := Icons.frame("minimap_wide")
	if art != null:
		var border := NinePatchRect.new()
		border.texture = art
		border.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			border.set_patch_margin(side, 24)
		border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		border.offset_left = -9.0
		border.offset_top = -9.0
		border.offset_right = 9.0
		border.offset_bottom = 9.0
		minimap.add_child(border)


## Market buttons, on the right under the minimap: buy and sell one lot per click.
## Hidden until the player owns a market.
func set_trade(simulation: Simulation) -> void:
	_trade = GridContainer.new()
	_trade.columns = 2
	_trade.visible = false
	_trade.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, int(MARGIN))
	_trade.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_trade.offset_top = (minimap.size.y if minimap != null else 0.0) + MARGIN * 2.0
	add_child(_trade)
	var lot := simulation.trade_lot()
	for resource in Simulation.RESOURCES:
		for buying in [true, false]:
			var price := simulation.trade_price(resource, buying)
			if price <= 0:
				continue
			var button := Button.new()
			button.text = "%s %d %s  %s%dg" % ["Buy" if buying else "Sell", lot, resource, "-" if buying else "+", price]
			button.focus_mode = Control.FOCUS_NONE
			button.add_theme_font_size_override("font_size", 13)
			_style_button(button)
			button.pressed.connect(func(): trade_pressed.emit(resource, buying))
			_trade.add_child(button)


## A short notice top centre. `is_error`: the player tried something that cannot be done.
func flash(message: String, seconds: float = FLASH_SECONDS, is_error: bool = false) -> void:
	if is_error:
		flashed.emit(true)
	_flash.text = message
	_flash_left = seconds
	_flash.modulate.a = 1.0


func _describe_route(route: Dictionary) -> String:
	if not route.reachable:
		return "no way in"
	var steps := int(round(route.length))
	if route.sealed:
		var count: int = route.breaches.size()
		return "SEALED: breaks %d" % count
	return "%d cells" % steps


static func _thousands(value: int) -> String:
	var digits := str(absi(value))
	var out := ""
	while digits.length() > 3:
		out = "," + digits.right(3) + out
		digits = digits.left(digits.length() - 3)
	return ("-" if value < 0 else "") + digits + out


func _make_panel() -> PanelContainer:
	return UiSkin.make_panel()


## A framed column in the top centre row.
func _boxed(row: HBoxContainer, width: float) -> VBoxContainer:
	var panel := _make_panel()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.custom_minimum_size.x = width
	row.add_child(panel)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	panel.add_child(column)
	return column


func _small_title(parent: Control, text: String) -> Label:
	var label := _make_label(13, parent)
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", DIM_TEXT)
	label.add_theme_constant_override("outline_size", 0)
	return label


func _big_value(parent: Control) -> Label:
	var label := _make_label(26, parent)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _make_label(font_size: int, parent: Node = null) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	if parent == null:
		add_child(label)
	else:
		parent.add_child(label)
	return label

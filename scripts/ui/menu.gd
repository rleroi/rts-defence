extends Control
## Start screen: one card per level from data/levels/index.json with its size,
## gates, waves and the best result so far. Levels open in order; endless play
## opens for a level once it is beaten.

const Session = preload("res://scripts/session.gd")
const Progress = preload("res://scripts/core/progress.gd")
const LevelLoader = preload("res://scripts/core/level_loader.gd")
const UiSkin = preload("res://scripts/ui/skin.gd")
const Icons = preload("res://scripts/ui/icons.gd")

const BACKGROUND_TOP := Color("1b2430")
const BACKGROUND_BOTTOM := Color("0c0f14")
const TITLE_COLOR := Color("e8d9a8")
const GOLD := Color("ffd84a")
const CARD_WIDTH := 290.0
const CARDS_PER_ROW := 4

## Tests switch this off to stay in the menu after a choice.
var change_scenes := true
## level id -> { "play": Button, "endless": Button }
var buttons := {}

var _progress: Progress


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if Session.progress_path == Session.DEFAULT_PROGRESS_PATH:
		var folder := OS.get_user_data_dir()
		Progress.bring_over(folder.get_base_dir().path_join(Session.OLD_FOLDER), folder)
	_progress = Progress.open(Session.progress_path)
	if bool(_progress.setting("fullscreen", false)):
		Session.set_fullscreen(true)
	var gradient := Gradient.new()
	gradient.set_color(0, BACKGROUND_TOP)
	gradient.set_color(1, BACKGROUND_BOTTOM)
	var fill := GradientTexture2D.new()
	fill.gradient = gradient
	fill.fill_to = Vector2(0.0, 1.0)
	var background := TextureRect.new()
	background.texture = fill
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var title := UiSkin.make_label("MAZEKEEP", 60, TITLE_COLOR)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var motto := UiSkin.make_label("Wall them out. Wear them down. Hold the Keep.", 18, UiSkin.DIM_TEXT)
	motto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(motto)
	column.add_child(_spacer(18.0))

	var cards := GridContainer.new()
	cards.columns = CARDS_PER_ROW
	cards.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cards.add_theme_constant_override("h_separation", 18)
	cards.add_theme_constant_override("v_separation", 18)
	column.add_child(cards)
	var ids: Array = []
	for entry: Dictionary in Session.levels():
		ids.append(entry.id)
	var number := 0
	for entry: Dictionary in Session.levels():
		number += 1
		cards.add_child(_card(number, entry, ids))

	column.add_child(_spacer(18.0))
	var quit := UiSkin.make_button("Quit")
	quit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	quit.custom_minimum_size.x = 160.0
	quit.pressed.connect(func(): get_tree().quit())
	column.add_child(quit)


func _card(number: int, entry: Dictionary, ids: Array) -> Control:
	var id: String = entry.id
	var level := LevelLoader.load_level(entry.file)
	var open := _progress.unlocked(ids, id)
	var panel := UiSkin.make_panel()
	panel.custom_minimum_size = Vector2(CARD_WIDTH, 0.0)
	if not open:
		panel.modulate = Color(0.6, 0.6, 0.6)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(UiSkin.make_label("LEVEL %d" % number, 13, UiSkin.DIM_TEXT))
	box.add_child(UiSkin.make_label(level.get("name", id), 24, TITLE_COLOR))
	if level.get("error", "") == "":
		var gates: int = level.grid.gates().size()
		box.add_child(UiSkin.make_label("%d x %d   %d gate%s   %d waves" % [level.grid.width, level.grid.height, gates, "" if gates == 1 else "s", level.wave_lines.size()], 15))
	var blurb := UiSkin.make_label(entry.get("blurb", ""), 15, UiSkin.DIM_TEXT)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.custom_minimum_size = Vector2(CARD_WIDTH - 30.0, 46.0)
	box.add_child(blurb)

	var earned := _progress.stars(id)
	var stars := HBoxContainer.new()
	stars.custom_minimum_size.y = 30.0
	box.add_child(stars)
	if Icons.find("ui_star") != null:
		for i in 3:
			stars.add_child(Icons.make("ui_star" if i < earned else "ui_star_empty", 30.0))
	else:
		stars.add_child(UiSkin.make_label("★".repeat(earned) + "☆".repeat(3 - earned), 30, GOLD))

	var play := UiSkin.make_button("Play" if open else "Beat level %d first" % (number - 1), 20)
	play.disabled = not open
	play.pressed.connect(func(): start(id, false))
	box.add_child(play)
	var best := _progress.best_endless(id)
	var endless := UiSkin.make_button("Endless" if best == 0 else "Endless   best: wave %d" % best, 16)
	endless.disabled = not _progress.beaten(id)
	endless.tooltip_text = "The level's waves, then ever larger ones until the Keep falls." if not endless.disabled else "Beat the level to open endless play."
	endless.pressed.connect(func(): start(id, true))
	box.add_child(endless)
	buttons[id] = {"play": play, "endless": endless}
	return panel


func start(level_id: String, endless: bool) -> void:
	Session.level_id = level_id
	Session.endless = endless
	if change_scenes:
		get_tree().change_scene_to_file(Session.GAME_SCENE)


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size.y = height
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer

extends RefCounted
## What the menu chose and the game scene plays. Static, so it survives scene
## changes without an autoload. Defaults start level 1, which is what the dev
## tools that open the game scene directly get.

const Data = preload("res://scripts/core/data.gd")

const INDEX_PATH := "res://data/levels/index.json"
const ENDLESS_PATH := "res://data/endless.json"
const MENU_SCENE := "res://scenes/menu.tscn"
const DEFAULT_PROGRESS_PATH := "user://progress.json"
## The game was called Bulwark up to Alpha 02 and saved in a folder of that name.
const OLD_FOLDER := "Bulwark"
const GAME_SCENE := "res://scenes/main.tscn"

static var level_id := "four_passes"
## Play on with generated waves after the level's own.
static var endless := false
## Where progress is saved; tests point this at a scratch file.
static var progress_path := DEFAULT_PROGRESS_PATH


## The level list in play order: [{ id, file, blurb }].
static func levels() -> Array:
	return Data.load_json(INDEX_PATH).get("levels", [])


static func level_file(id: String) -> String:
	for entry: Dictionary in levels():
		if entry.id == id:
			return entry.file
	return ""


## Full screen or back to a window. Does nothing without a display (headless).
static func set_fullscreen(on: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	# Exclusive: in plain full screen macOS slides its menu bar and dock in when the
	# pointer touches an edge, which is exactly where edge scrolling sends it.
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


## A level id from what a dev tool was given: an id, or its number in play order.
static func resolve(text: String) -> String:
	var all := levels()
	if text.is_valid_int():
		var at := int(text) - 1
		return all[at].id if at >= 0 and at < all.size() else ""
	return text if level_file(text) != "" else ""


## Id of the level after this one, or "" for the last.
static func next_level(id: String) -> String:
	var all := levels()
	for i in all.size() - 1:
		if all[i].id == id:
			return all[i + 1].id
	return ""

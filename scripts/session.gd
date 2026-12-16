extends RefCounted
## What the menu chose and the game scene plays. Static, so it survives scene
## changes without an autoload. Defaults start level 1, which is what the dev
## tools that open the game scene directly get.

const Data = preload("res://scripts/core/data.gd")

const INDEX_PATH := "res://data/levels/index.json"
const ENDLESS_PATH := "res://data/endless.json"
const MENU_SCENE := "res://scenes/menu.tscn"
const GAME_SCENE := "res://scenes/main.tscn"

static var level_id := "level_01"
## Play on with generated waves after the level's own.
static var endless := false
## Where progress is saved; tests point this at a scratch file.
static var progress_path := "user://progress.json"


## The level list in play order: [{ id, file, blurb }].
static func levels() -> Array:
	return Data.load_json(INDEX_PATH).get("levels", [])


static func level_file(id: String) -> String:
	for entry: Dictionary in levels():
		if entry.id == id:
			return entry.file
	return ""


## Id of the level after this one, or "" for the last.
static func next_level(id: String) -> String:
	var all := levels()
	for i in all.size() - 1:
		if all[i].id == id:
			return all[i + 1].id
	return ""

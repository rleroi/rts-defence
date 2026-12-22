extends RefCounted
## Saved progress: stars and best endless wave per level, and settings.
## Plain JSON: { "levels": { id: { "stars", "endless" } }, "settings": { ... } }.

var path := ""
var data := {"levels": {}, "settings": {}}


## Reads the file at `path`; a missing or broken file gives empty progress.
static func open(file_path: String) -> RefCounted:
	var progress := new()
	progress.path = file_path
	if FileAccess.file_exists(file_path):
		var json := JSON.new()
		var parsed = json.data if json.parse(FileAccess.get_file_as_string(file_path)) == OK else null
		if typeof(parsed) == TYPE_DICTIONARY:
			for key in ["levels", "settings"]:
				if typeof(parsed.get(key)) == TYPE_DICTIONARY:
					progress.data[key] = parsed[key]
	return progress


## Copies progress and replays from the folder the game saved in under an older
## name, once: never over progress that is already there. Returns true when it did.
static func bring_over(from_dir: String, to_dir: String) -> bool:
	if FileAccess.file_exists(to_dir.path_join("progress.json")) or not FileAccess.file_exists(from_dir.path_join("progress.json")):
		return false
	var replays := to_dir.path_join("replays")
	DirAccess.make_dir_recursive_absolute(replays)
	for file_name in DirAccess.get_files_at(from_dir.path_join("replays")):
		if not FileAccess.file_exists(replays.path_join(file_name)):
			DirAccess.copy_absolute(from_dir.path_join("replays").path_join(file_name), replays.path_join(file_name))
	return DirAccess.copy_absolute(from_dir.path_join("progress.json"), to_dir.path_join("progress.json")) == OK


func save() -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true


func stars(level_id: String) -> int:
	return int(data.levels.get(level_id, {}).get("stars", 0))


func beaten(level_id: String) -> bool:
	return stars(level_id) > 0


## Most waves survived in endless play.
func best_endless(level_id: String) -> int:
	return int(data.levels.get(level_id, {}).get("endless", 0))


## Keeps the better result. Returns true when it was a new best.
func record_win(level_id: String, earned: int) -> bool:
	return _keep_best(level_id, "stars", earned)


func record_endless(level_id: String, waves: int) -> bool:
	return _keep_best(level_id, "endless", waves)


## A level opens when the one before it in `ids` is beaten; the first is always open.
func unlocked(ids: Array, level_id: String) -> bool:
	var at := ids.find(level_id)
	return at == 0 or (at > 0 and beaten(ids[at - 1]))


func setting(key: String, fallback: Variant) -> Variant:
	return data.settings.get(key, fallback)


func set_setting(key: String, value: Variant) -> void:
	data.settings[key] = value
	save()


func _keep_best(level_id: String, key: String, value: int) -> bool:
	if not data.levels.has(level_id):
		data.levels[level_id] = {}
	if value <= int(data.levels[level_id].get(key, 0)):
		return false
	data.levels[level_id][key] = value
	save()
	return true

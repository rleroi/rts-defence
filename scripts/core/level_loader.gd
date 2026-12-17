extends RefCounted
## Reads ASCII level files.
##
## File layout: "key: value" header lines, then "map:" followed by map rows,
## then "waves:" followed by wave lines. Lines starting with ";" are comments
## in the header and waves sections.
## Map legend: # rock  ~ water  ^ pit  . floor  T tree  S spawn gate  K keep  s stone site  i iron site
## Header keys: name, gold, wood, stone, iron, food, keep_health, prep_seconds (countdown before each wave),
## health_growth (enemy health rises by this share with every wave after the first),
## wave_gold (paid for every wave beaten), structures (type ids that can be built here; all when left out), new_enemies and
## new_structures (type ids introduced by this level, shown to the player at the start).

const Grid = preload("res://scripts/core/grid.gd")


## Returns { error, name, gold, wood, stone, iron, food, keep_health, prep_seconds, grid, wave_lines }. error is empty on success.
static func load_level(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"error": "Cannot open level file %s" % path}
	return parse_level(file.get_as_text())


static func parse_level(text: String) -> Dictionary:
	var header := {}
	var rows: Array[String] = []
	var wave_lines: Array[String] = []
	var section := "header"
	for raw_line in text.split("\n"):
		var line := raw_line.strip_edges()
		if line == "map:":
			section = "map"
			continue
		if line == "waves:":
			section = "waves"
			continue
		if line.is_empty():
			continue
		match section:
			"map":
				rows.append(line)
			"waves":
				if not line.begins_with(";"):
					wave_lines.append(line)
			_:
				if line.begins_with(";"):
					continue
				var colon := line.find(":")
				if colon > 0:
					header[line.substr(0, colon).strip_edges()] = line.substr(colon + 1).strip_edges()
	var parsed := parse_map(rows)
	if parsed.error != "":
		return {"error": parsed.error}
	# keep_size 3: the stronghold covers its cell and one more each way.
	parsed.grid.keep_reach = (int(header.get("keep_size", "1")) - 1) / 2
	return {
		"error": "",
		"name": header.get("name", "Unnamed"),
		"gold": int(header.get("gold", "0")),
		"wood": int(header.get("wood", "0")),
		"stone": int(header.get("stone", "0")),
		"iron": int(header.get("iron", "0")),
		"food": int(header.get("food", "0")),
		"keep_health": int(header.get("keep_health", "20")),
		"prep_seconds": float(header.get("prep_seconds", "-1")),
		"health_growth": float(header.get("health_growth", "0")),
		"wave_gold": int(header.get("wave_gold", "0")),
		"structures": _list(header.get("structures", "")),
		"new_enemies": _list(header.get("new_enemies", "")),
		"new_structures": _list(header.get("new_structures", "")),
		"grid": parsed.grid,
		"wave_lines": wave_lines,
	}


## "a, b, c" as ["a", "b", "c"]; "" as [].
static func _list(text: String) -> Array[String]:
	var items: Array[String] = []
	for part in text.split(",", false):
		if part.strip_edges() != "":
			items.append(part.strip_edges())
	return items


## Returns { error, grid }. error is empty on success.
static func parse_map(rows: Array) -> Dictionary:
	if rows.is_empty():
		return {"error": "Map has no rows", "grid": null}
	var width: int = rows[0].length()
	var grid := Grid.new(width, rows.size())
	for y in rows.size():
		var row: String = rows[y]
		if row.length() != width:
			return {"error": "Map row %d has %d cells, expected %d" % [y + 1, row.length(), width], "grid": null}
		for x in width:
			var terrain := _terrain_for(row[x])
			if terrain < 0:
				return {"error": "Unknown map symbol '%s' in row %d" % [row[x], y + 1], "grid": null}
			if terrain == Grid.Terrain.KEEP and grid.keep != Grid.INVALID_CELL:
				return {"error": "Map has more than one Keep", "grid": null}
			grid.set_terrain(Vector2i(x, y), terrain)
	if grid.keep == Grid.INVALID_CELL:
		return {"error": "Map has no Keep (K)", "grid": null}
	if grid.spawns.is_empty():
		return {"error": "Map has no spawn gate (S)", "grid": null}
	return {"error": "", "grid": grid}


static func _terrain_for(symbol: String) -> int:
	match symbol:
		".":
			return Grid.Terrain.FLOOR
		"#":
			return Grid.Terrain.ROCK
		"~":
			return Grid.Terrain.WATER
		"^":
			return Grid.Terrain.PIT
		"S":
			return Grid.Terrain.SPAWN
		"K":
			return Grid.Terrain.KEEP
		"w":
			return Grid.Terrain.RESOURCE_WOOD
		"s":
			return Grid.Terrain.RESOURCE_STONE
		"T":
			return Grid.Terrain.TREE
		"i":
			return Grid.Terrain.RESOURCE_IRON
		"C":
			return Grid.Terrain.PASS
	return -1

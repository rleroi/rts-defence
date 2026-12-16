extends RefCounted
## Base class for test suites. Every method named test_* runs once.

const LevelLoader = preload("res://scripts/core/level_loader.gd")
const FlowField = preload("res://scripts/core/flow_field.gd")
const Grid = preload("res://scripts/core/grid.gd")

const BARRICADE := {"health": 100, "blocks_path": true}

var failures: Array[String] = []
## Set by done(). A test that stops early on a script error never sets it.
var finished := false


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func check_eq(actual, expected, message: String) -> void:
	if actual != expected:
		failures.append("%s: expected %s, got %s" % [message, str(expected), str(actual)])


## Every test calls this as its last statement.
func done() -> void:
	finished = true


func make_grid(rows: Array) -> Grid:
	var parsed := LevelLoader.parse_map(rows)
	check_eq(parsed.error, "", "map should parse")
	return parsed.grid

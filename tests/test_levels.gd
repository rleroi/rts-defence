extends "res://tests/test_base.gd"
## The shipped levels, the level list and saved progress.

const Simulation = preload("res://scripts/sim/simulation.gd")
const Data = preload("res://scripts/core/data.gd")
const Session = preload("res://scripts/session.gd")
const Progress = preload("res://scripts/core/progress.gd")


func test_every_level_loads_and_every_gate_has_a_route() -> void:
	var levels := Session.levels()
	check(levels.size() >= 3, "three levels listed, got %d" % levels.size())
	for entry: Dictionary in levels:
		var level := LevelLoader.load_level(entry.file)
		check_eq(level.error, "", "%s loads" % entry.id)
		if level.error != "":
			continue
		var sim := Simulation.new(level, Data.load_json("res://data/structures.json"), Data.load_json("res://data/enemies.json"), 1, Data.load_json("res://data/economy.json"))
		check_eq(sim.errors.size(), 0, "%s: no errors %s" % [entry.id, str(sim.errors)])
		var keep: Vector2i = sim.grid.keep
		check(absi(keep.x - sim.grid.width / 2) <= 2 and absi(keep.y - sim.grid.height / 2) <= 2, "%s: stronghold in the middle" % entry.id)
		var routes := sim.routes()
		check_eq(routes.size(), sim.gates.size(), "%s: one route per gate" % entry.id)
		for route: Dictionary in routes:
			check(not route.get("sealed", false) and route.cells.size() > 10, "%s: gate reaches the stronghold over open ground" % entry.id)
		check(sim.waves.size() >= 8, "%s: at least 8 waves" % entry.id)
		check_eq(Session.level_file(entry.id), entry.file, "file found by id")
	check_eq(Session.next_level("level_01"), "level_02", "level 2 follows level 1")
	check_eq(Session.next_level(levels[-1].id), "", "nothing follows the last")
	done()


func test_progress_round_trip() -> void:
	var path := "user://test_progress_%d.json" % Time.get_ticks_usec()
	var ids := ["a", "b", "c"]
	var progress := Progress.open(path)
	check_eq(progress.stars("a"), 0, "nothing yet")
	check(progress.unlocked(ids, "a"), "first level is open")
	check(not progress.unlocked(ids, "b"), "second is locked")
	check(progress.record_win("a", 2), "first win is a best")
	check(not progress.record_win("a", 1), "a worse win is not")
	check(progress.record_endless("a", 14), "endless best")
	check(not progress.record_endless("a", 9), "a shorter run is not")
	progress.set_setting("volume", 0.4)
	var again := Progress.open(path)
	check_eq(again.stars("a"), 2, "stars saved")
	check_eq(again.best_endless("a"), 14, "endless wave saved")
	check(again.beaten("a") and again.unlocked(ids, "b"), "level 2 opens")
	check(not again.unlocked(ids, "c"), "level 3 still locked")
	check_eq(again.setting("volume", 1.0), 0.4, "setting saved")
	check_eq(again.setting("muted", false), false, "missing setting gives the fallback")
	DirAccess.remove_absolute(path)
	# A broken file must not break the game.
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	check_eq(Progress.open(path).stars("a"), 0, "broken file reads as empty")
	DirAccess.remove_absolute(path)
	done()

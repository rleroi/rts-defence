extends SceneTree
## Dev tool: times the costly operations on level 1.
## godot --headless --path . --script tests/benchmark.gd

const LevelLoader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/session.gd")
const Data = preload("res://scripts/core/data.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")


func _init() -> void:
	# A level id or its number in play order; the Four Passes when left out.
	var level_id := "four_passes"
	for arg in OS.get_cmdline_user_args():
		if Session.resolve(arg) != "":
			level_id = Session.resolve(arg)
	var level := LevelLoader.load_level(Session.level_file(level_id))
	var sim := Simulation.new(level, Data.load_json("res://data/structures.json"), Data.load_json("res://data/enemies.json"))
	var start := Time.get_ticks_usec()
	for i in 10:
		sim.flow.recompute()
	print("flow recompute: %.1f ms" % ((Time.get_ticks_usec() - start) / 10000.0))
	start = Time.get_ticks_usec()
	for i in 10:
		sim.routes()
	print("route preview:  %.1f ms" % ((Time.get_ticks_usec() - start) / 10000.0))
	sim.wave_index = sim.waves.size() - 1
	sim.start_wave()
	var worst := 0.0
	var total := 0.0
	var peak := 0
	var steps := 0
	while sim.phase == Simulation.Phase.WAVE and steps < 60 * 240:
		start = Time.get_ticks_usec()
		sim.step(1.0 / 60.0)
		var took := (Time.get_ticks_usec() - start) / 1000.0
		worst = maxf(worst, took)
		total += took
		peak = maxi(peak, sim.enemies.size())
		steps += 1
	print("last wave: peak %d enemies, step average %.2f ms, worst %.2f ms (budget at 1x speed: 16.7 ms)" % [peak, total / steps, worst])
	quit()

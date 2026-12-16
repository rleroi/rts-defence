extends SceneTree
## Dev tool: a scripted player plays level 1 headless and prints how each wave went.
## godot --headless --path . --script tests/playtest.gd -- [idle|economy|turtle|ring]
##   idle:    builds nothing
##   economy: woodcutters and a quarry only
##   turtle:  economy, then spends everything on traps and archer posts near the stronghold
##   ring:    economy, a barricade ring around the stronghold with one opening, archer
##            posts inside it and traps at the opening, so most enemies walk the ring under fire

const LevelLoader = preload("res://scripts/core/level_loader.gd")
const Data = preload("res://scripts/core/data.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")

const STEP := 1.0 / 60.0
const HUTS: Array[Vector2i] = [Vector2i(63, 38), Vector2i(88, 59), Vector2i(59, 59), Vector2i(62, 36)]
const FAR_HUTS: Array[Vector2i] = [Vector2i(30, 28), Vector2i(33, 28), Vector2i(29, 35), Vector2i(26, 28), Vector2i(36, 27)]
const QUARRY := Vector2i(95, 34)

var sim: Simulation
var plan := "turtle"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		plan = args[0]
	var level := LevelLoader.load_level("res://data/levels/level_01.txt")
	sim = Simulation.new(level, Data.load_json("res://data/structures.json"), Data.load_json("res://data/enemies.json"))
	print("plan: %s   start: %s" % [plan, str(sim.stock)])
	while sim.phase == Simulation.Phase.BUILD:
		var wave := sim.wave_index
		# Prepare: act every 5 seconds until the countdown ends.
		while sim.phase == Simulation.Phase.BUILD:
			_act()
			for i in 300:
				sim.step(STEP)
				if sim.phase != Simulation.Phase.BUILD:
					break
		var keep_before := sim.keep_health
		var spawned := 0
		for group in sim.waves[wave]:
			spawned += int(group.count)
		var seconds := 0.0
		var ticks := 0
		while sim.phase == Simulation.Phase.WAVE and seconds < 600.0:
			sim.step(STEP)
			seconds += STEP
			ticks += 1
			if ticks % 300 == 0:
				_act()
		print("wave %d: %3d enemies, keep %2d -> %2d, %3.0f s, stock after %s, structures %d, workers %d" % [
			wave + 1, spawned, keep_before, sim.keep_health, seconds, str(sim.stock), sim.grid.structures.size(), sim.workforce.workers.size()])
	print("result: %s" % ["BUILD", "WAVE", "WON", "LOST"][sim.phase])
	quit()


func _act() -> void:
	if plan == "idle":
		return
	for hut in HUTS:
		if sim.grid.structure_at(hut) == null:
			sim.try_place(hut, "woodcutter")
	# Groves near the stronghold run out: move on to the big forests.
	if sim.workforce.idle_count() > 0:
		for hut in FAR_HUTS:
			if sim.grid.structure_at(hut) == null:
				sim.try_place(hut, "woodcutter")
				break
	sim.repair_all()
	if sim.grid.structure_at(QUARRY) == null:
		sim.try_place(QUARRY, "quarry")
	if plan == "ring":
		_act_ring()
		return
	if plan != "turtle":
		return
	var keep := sim.grid.keep
	# Archer posts in a ring around the stronghold, off the route lines.
	var on_route := {}
	for route in sim.routes():
		for cell in route.cells:
			on_route[cell] = true
	for radius in [3, 5]:
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius or (dx + dy) % 2 != 0:
					continue
				var cell := keep + Vector2i(dx, dy)
				if not on_route.has(cell) and sim.grid.structure_at(cell) == null:
					sim.try_place(cell, "archer_post")
	# Spikes and tar on the last stretch of every route.
	for route in sim.routes():
		var cells: Array = route.cells
		for back in range(3, 14):
			var index := cells.size() - 1 - back
			if index <= 0:
				break
			if sim.grid.structure_at(cells[index]) == null and sim.gold >= 150:
				sim.try_place(cells[index], "tar_pit" if back % 3 == 0 else "spike_trap")


func _act_ring() -> void:
	var keep := sim.grid.keep
	var opening := keep + Vector2i(0, 4)
	# Posts first: they are what kills.
	for offset in [Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(2, 2), Vector2i(0, -2), Vector2i(-2, 0), Vector2i(2, 0)]:
		if sim.grid.structure_at(keep + offset) == null and sim.gold >= 40:
			sim.try_place(keep + offset, "archer_post")
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var cell := keep + Vector2i(dx, dy)
			if maxi(absi(dx), absi(dy)) == 4 and cell != opening and sim.grid.structure_at(cell) == null:
				sim.try_place(cell, "barricade")
	for cell in [opening, opening + Vector2i(0, 1), opening + Vector2i(1, 1), opening + Vector2i(-1, 1), opening + Vector2i(0, -1)]:
		if sim.grid.structure_at(cell) == null:
			sim.try_place(cell, "tar_pit" if cell == opening + Vector2i(0, 1) else "spike_trap")
	# Outer posts along the ring once the inner ones stand.
	for offset in [Vector2i(-6, -3), Vector2i(6, -3), Vector2i(-6, 3), Vector2i(6, 3), Vector2i(-3, 6), Vector2i(3, 6), Vector2i(-3, -6), Vector2i(3, -6),
			Vector2i(-6, 0), Vector2i(6, 0), Vector2i(0, -6), Vector2i(-6, 6), Vector2i(6, 6), Vector2i(-6, -6), Vector2i(6, -6), Vector2i(-2, 7), Vector2i(2, 7)]:
		if sim.grid.structure_at(keep + offset) == null and sim.gold >= 80:
			sim.try_place(keep + offset, "archer_post")

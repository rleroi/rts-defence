extends SceneTree
## Dev tool: runs waves on level 1 with no defenses and reports where enemies
## make poor progress (less than a third of their speed over one second).
## godot --headless --path . --script tests/stall_check.gd -- [barricades]

const LevelLoader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/session.gd")
const Data = preload("res://scripts/core/data.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")

const STEP := 1.0 / 60.0


func _init() -> void:
	# A level id or its number in play order; the Four Passes when left out.
	var level_id := "four_passes"
	for arg in OS.get_cmdline_user_args():
		if Session.resolve(arg) != "":
			level_id = Session.resolve(arg)
	var level := LevelLoader.load_level(Session.level_file(level_id))
	level.keep_health = 100000
	level.prep_seconds = -1.0
	var sim := Simulation.new(level, Data.load_json("res://data/structures.json"), Data.load_json("res://data/enemies.json"))
	sim.stock = {"gold": 100000, "wood": 100000, "stone": 100000, "iron": 100000, "food": 100000}
	if OS.get_cmdline_user_args().has("barricades"):
		# Zigzag walls across each entrance of the plain: lots of sharp corners.
		for y in range(46, 50):
			sim.try_place(Vector2i(100, y), "barricade")
		for y in range(47, 51):
			sim.try_place(Vector2i(98, y), "barricade")
		for y in range(38, 42):
			sim.try_place(Vector2i(50, y), "barricade")
		for y in range(39, 43):
			sim.try_place(Vector2i(46, y), "barricade")
		for x in range(69, 81):
			sim.try_place(Vector2i(x, 66), "barricade")
		for x in range(70, 82):
			sim.try_place(Vector2i(x, 68), "barricade")
		for y in range(24, 31):
			sim.try_place(Vector2i(63, y), "stone_wall")
		for x in range(86, 90):
			sim.try_place(Vector2i(x, 28), "stone_wall")
	var stalls := {}
	var samples := 0
	var stalled := 0
	var last := {}
	for wave in sim.waves.size():
		sim.wave_index = wave
		sim.start_wave()
		var steps := 0
		while sim.phase == Simulation.Phase.WAVE and steps < 60 * 400:
			sim.step(STEP)
			steps += 1
			if steps % 60 != 0:
				continue
			for enemy in sim.enemies:
				if last.has(enemy) and not enemy.attacking:
					samples += 1
					var moved: float = enemy.pos.distance_to(last[enemy])
					var underfoot = sim.grid.structure_at(enemy.occupied_cell())
					var expected: float = enemy.speed * (float(underfoot.def.slow) if underfoot != null and underfoot.def.has("slow") else 1.0)
					if moved < expected / 3.0:
						stalled += 1
						stalls[enemy.occupied_cell()] = int(stalls.get(enemy.occupied_cell(), 0)) + 1
				last[enemy] = enemy.pos
		print("wave %d: %s after %.0f s, %d enemies left on the board" % [wave + 1, "cleared" if sim.phase != Simulation.Phase.WAVE else "NOT cleared", steps * STEP, sim.enemies.size()])
		if sim.phase == Simulation.Phase.WAVE:
			break
	print("%d of %d one-second samples were stalls (%.1f%%)" % [stalled, samples, 100.0 * stalled / maxi(samples, 1)])
	var cells := stalls.keys()
	cells.sort_custom(func(a, b): return stalls[a] > stalls[b])
	for i in mini(cells.size(), 12):
		var cell: Vector2i = cells[i]
		print("  %s x%d" % [str(cell), stalls[cell]])
	quit()

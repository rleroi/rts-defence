extends "res://tests/test_base.gd"
## The shipped levels, the level list and saved progress.

const Simulation = preload("res://scripts/sim/simulation.gd")
const Data = preload("res://scripts/core/data.gd")
const Session = preload("res://scripts/session.gd")
const Progress = preload("res://scripts/core/progress.gd")
const CameraRig = preload("res://scripts/view/camera_rig.gd")
const Sounds = preload("res://scripts/audio/sounds.gd")
const SoundPlayer = preload("res://scripts/audio/sound_player.gd")


func test_every_level_loads_and_every_gate_has_a_route() -> void:
	var levels := Session.levels()
	check(levels.size() >= 3, "three levels listed, got %d" % levels.size())
	var seen := {}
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
		check(sim.waves.size() >= 5, "%s: at least 5 waves" % entry.id)
		for type_id: String in level.structures + level.new_structures:
			check(sim.structure_defs.has(type_id), "%s: structure '%s' exists" % [entry.id, type_id])
		for type_id: String in level.new_structures:
			check(sim.can_build(type_id), "%s: introduces '%s' and lets it be built" % [entry.id, type_id])
		for type_id: String in level.new_enemies:
			check(sim.enemy_defs.has(type_id), "%s: enemy '%s' exists" % [entry.id, type_id])
			check(not seen.has(type_id), "%s: '%s' is introduced once" % [entry.id, type_id])
		# Nothing may turn up in a wave before a level has introduced it.
		for type_id: String in level.new_enemies:
			seen[type_id] = true
		for wave: Array in sim.waves:
			for group: Dictionary in wave:
				check(seen.has(group.type), "%s: '%s' appears only after its introduction" % [entry.id, group.type])
		check_eq(Session.level_file(entry.id), entry.file, "file found by id")
	check_eq(Session.next_level(levels[0].id), levels[1].id, "level 2 follows level 1")
	check_eq(Session.resolve("2"), levels[1].id, "dev tools may name a level by its number")
	check_eq(Session.resolve(levels[1].id), levels[1].id, "or by its id")
	check_eq(Session.resolve("nonsense"), "", "and nothing else")
	var first := Simulation.new(LevelLoader.load_level(levels[0].file), Data.load_json("res://data/structures.json"), Data.load_json("res://data/enemies.json"))
	check(first.can_build("barricade") and not first.can_build("mortar"), "the first level offers only part of the build menu")
	check_eq(first.try_place(first.grid.keep + Vector2i(4, 0), "mortar"), "Not available in this level", "and refuses the rest")
	check_eq(Session.next_level(levels[-1].id), "", "nothing follows the last")
	done()


func test_progress_is_brought_over_from_the_old_name() -> void:
	var base := OS.get_user_data_dir().path_join("test_move_%d" % Time.get_ticks_usec())
	var old := base.path_join("old")
	var new_dir := base.path_join("new")
	DirAccess.make_dir_recursive_absolute(old.path_join("replays"))
	DirAccess.make_dir_recursive_absolute(new_dir)
	check(not Progress.bring_over(old, new_dir), "nothing saved, nothing to bring")
	var progress := Progress.open(old.path_join("progress.json"))
	progress.record_win("a", 2)
	progress.save()
	FileAccess.open(old.path_join("replays/replay_1.jsonl"), FileAccess.WRITE).store_string("{}")
	check(Progress.bring_over(old, new_dir), "brought over")
	check_eq(Progress.open(new_dir.path_join("progress.json")).stars("a"), 2, "stars are there")
	check(FileAccess.file_exists(new_dir.path_join("replays/replay_1.jsonl")), "and the replays")
	check(FileAccess.file_exists(old.path_join("progress.json")), "the old folder is left alone")
	progress.record_win("a", 3)
	progress.save()
	check(not Progress.bring_over(old, new_dir), "only once")
	check_eq(Progress.open(new_dir.path_join("progress.json")).stars("a"), 2, "newer progress is not overwritten")
	for path in ["old/replays/replay_1.jsonl", "new/replays/replay_1.jsonl", "old/progress.json", "new/progress.json", "old/replays", "new/replays", "old", "new", ""]:
		DirAccess.remove_absolute(base.path_join(path) if path != "" else base)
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


func test_every_sound_can_be_made() -> void:
	check(Sounds.names().size() >= 17, "at least 17 sounds, got %d" % Sounds.names().size())
	for sound_name: String in Sounds.names():
		var stream := Sounds.find(sound_name) as AudioStreamWAV
		check(stream != null and stream.data.size() > 400, "%s has samples" % sound_name)
		if stream != null:
			var loudest := 0
			for i in range(0, stream.data.size() - 1, 2):
				loudest = maxi(loudest, absi(stream.data.decode_s16(i)))
			check(loudest > 2000 and loudest <= 30000, "%s is audible and not clipped harder than the limit: %d" % [sound_name, loudest])
	check(Sounds.find("no_such_sound") == null, "unknown name gives nothing")
	for table: Dictionary in [SoundPlayer.SHOT_SOUNDS, SoundPlayer.TRAP_SOUNDS]:
		for sound_name: String in table.values():
			check(Sounds.RECIPES.has(sound_name), "%s is a known sound" % sound_name)
	done()


func test_sound_player_limits_repeats() -> void:
	var level := {"grid": make_grid(["#####", "#S.K#", "#####"]), "gold": 10, "keep_health": 5, "wave_lines": ["grunt x1"]}
	var sim := Simulation.new(level, {}, {"grunt": {"name": "Grunt", "speed": 2.0, "health": 10, "keep_damage": 1, "reward": 1}})
	var player := SoundPlayer.new()
	player.setup(sim)
	var started := 0
	for i in 50:
		if player.play("death"):
			started += 1
	check_eq(started, 1, "fifty deaths at once make one sound")
	player._process(1.0)
	check(player.play("death"), "and again after the gap")
	check(not player.play("no_such_sound"), "unknown sounds are refused")
	# Far from where the camera looks nothing is heard.
	player.focus = func() -> Vector2: return Vector2.ZERO
	player._process(1.0)
	check(not player.play("death", Vector2(500.0, 0.0)), "too far away to hear")
	check(player.play("death", Vector2(3.0, 0.0)), "close by is heard")
	# The game drives it: the horn at wave start, the Keep taking a hit.
	sim.start_wave()
	check_eq(player.played.get("horn", 0), 1, "horn when the wave starts")
	for i in 600:
		sim.step(1.0 / 60.0)
		player._process(1.0 / 60.0)
	check_eq(player.played.get("keep_hit", 0), 1, "Keep hit is heard")
	player.muted = true
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "mute silences the master bus")
	player.muted = false
	player.free()
	done()


func test_edge_scrolling_direction() -> void:
	var size := Vector2(1600.0, 900.0)
	check_eq(CameraRig.edge_pan(Vector2(800.0, 450.0), size), Vector3.ZERO, "middle of the window: no pan")
	check_eq(CameraRig.edge_pan(Vector2(2.0, 450.0), size), Vector3(-1.0, 0.0, 0.0), "left edge pans left")
	check_eq(CameraRig.edge_pan(Vector2(1599.0, 899.0), size), Vector3(1.0, 0.0, 1.0), "bottom right corner pans both ways")
	check_eq(CameraRig.edge_pan(Vector2(800.0, 0.0), size), Vector3(0.0, 0.0, -1.0), "top edge pans up")
	done()


## Behind every gate the pass runs to the rim of the map, and nothing can be
## built or mounted beside a gate: no rock at the enemy's back, no trap in its face.
func test_gates_are_open_passes_with_nothing_built_beside_them() -> void:
	for entry: Dictionary in Session.levels():
		var level := LevelLoader.load_level(entry.file)
		var sim := Simulation.new(level, Data.load_json("res://data/structures.json"), Data.load_json("res://data/enemies.json"), 1, Data.load_json("res://data/economy.json"))
		var grid: Grid = sim.grid
		for gate in sim.gates:
			var reaches_rim := false
			for spawn: Vector2i in gate:
				for offset in Grid.NEIGHBORS:
					var behind: Vector2i = spawn + offset
					if grid.in_bounds(behind) and grid.get_terrain(behind) == Grid.Terrain.PASS:
						while grid.in_bounds(behind + offset):
							behind += offset
							check_eq(grid.get_terrain(behind), Grid.Terrain.PASS, "%s: pass runs on to the rim at %s" % [entry.id, str(behind)])
						reaches_rim = true
			check(reaches_rim, "%s: a gate has a pass behind it" % entry.id)
			for spawn: Vector2i in gate:
				for dy in range(-3, 4):
					for dx in range(-3, 4):
						var near: Vector2i = spawn + Vector2i(dx, dy)
						for type_id in ["arrow_slits", "archer_post", "barricade"]:
							if sim.spot_error(near, sim.structure_defs[type_id]) == "":
								check(false, "%s: %s can be built at %s beside a gate" % [entry.id, type_id, str(near)])
	done()


## Gold piling up while upgrades wait for wood: the HUD points to the market.
func test_trade_advice_points_to_the_market() -> void:
	var level := LevelLoader.load_level(Session.level_file("narrows"))
	var sim := Simulation.new(level, Data.load_json("res://data/structures.json"), Data.load_json("res://data/enemies.json"), 1, Data.load_json("res://data/economy.json"))
	sim.stock = {"gold": 5000, "wood": 5000, "stone": 5000, "iron": 5000, "food": 5000}
	var keep: Vector2i = sim.grid.keep
	for i in 4:
		check_eq(sim.try_place(keep + Vector2i(-3 + i * 2, 6), "archer_post"), "", "archer post %d built" % i)
	check_eq(sim.trade_advice(), "", "nothing to say while upgrades can be paid")
	sim.stock.wood = 0
	check(sim.trade_advice().contains("build a market"), "no wood, no market: %s" % sim.trade_advice())
	sim.stock.wood = 100
	check_eq(sim.try_place(keep + Vector2i(-6, 8), "market"), "", "market built")
	sim.stock.wood = 0
	check(sim.trade_advice().contains("buy wood at the market"), "with a market: %s" % sim.trade_advice())
	sim.stock.gold = 100
	check_eq(sim.trade_advice(), "", "no hint without gold to spare")
	done()


## The market is the way out when a resource runs dry, so it must never need
## anything but gold: the owner sat on 7000 gold with no wood to build one.
func test_market_costs_gold_only() -> void:
	var cost: Dictionary = Data.load_json("res://data/structures.json").market.cost
	check_eq(cost.keys(), ["gold"], "market costs gold alone, got %s" % str(cost))
	done()

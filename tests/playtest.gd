extends SceneTree
## Dev tool: a scripted player plays a level headless and prints how each wave went.
## godot --headless --path . --script tests/playtest.gd -- [idle|economy|turtle|lane|ring|maze] [level id or number]
##   idle:    builds nothing
##   economy: work buildings, farms and houses only
##   turtle:  economy, then archer posts and traps near the stronghold, no maze
##   lane:    economy, then traps along the last stretch of every route, arrow slits in the
##            rock beside it and towers a step back; works on any map
##   ring:    economy, a barricade ring around the stronghold with one opening, towers
##            inside it, traps at the opening, and upgrades with what is left over
##   maze:    economy, rings of barricades around the stronghold with openings on opposite
##            sides, the way between them full of traps of every kind, few towers

const LevelLoader = preload("res://scripts/core/level_loader.gd")
const Session = preload("res://scripts/session.gd")
const Data = preload("res://scripts/core/data.gd")
const Simulation = preload("res://scripts/sim/simulation.gd")
const Grid = preload("res://scripts/core/grid.gd")

const STEP := 1.0 / 60.0
## Economy build order: [type, cell]. Built strictly in this order.
const ECONOMY := [
	["woodcutter", Vector2i(63, 38)], ["woodcutter", Vector2i(88, 59)], ["farm", Vector2i(68, 35)], ["quarry", Vector2i(95, 34)],
	["house", Vector2i(80, 34)], ["iron_mine", Vector2i(90, 36)], ["woodcutter", Vector2i(59, 59)], ["woodcutter", Vector2i(62, 36)],
	["house", Vector2i(82, 34)], ["market", Vector2i(77, 34)], ["farm", Vector2i(70, 35)], ["iron_mine", Vector2i(60, 42)], ["quarry", Vector2i(62, 62)],
	["house", Vector2i(84, 34)], ["woodcutter", Vector2i(30, 28)], ["woodcutter", Vector2i(33, 28)], ["farm", Vector2i(72, 35)],
	["house", Vector2i(86, 34)], ["woodcutter", Vector2i(29, 35)], ["woodcutter", Vector2i(26, 27)],
	["farm", Vector2i(74, 33)], ["house", Vector2i(80, 32)], ["woodcutter", Vector2i(36, 27)], ["woodcutter", Vector2i(23, 27)],
]
## Economy buildings stay this many cells clear of every route.
const ROUTE_MARGIN := 5
const UPGRADE_ORDER: Array[String] = ["archer_post", "ballista", "spike_trap", "fire_vent", "mortar", "tar_pit", "farm", "woodcutter", "iron_mine", "barricade"]

var sim: Simulation
var plan := "ring"
## Structures enemies destroyed this wave, by type.
var _lost := {}
var _types := {}
var _selling := false
## Economy build order in use: the hand-picked one on level 1, found spots elsewhere.
var _economy: Array = ECONOMY
## True on maps where the bot finds its own economy spots.
var _found_spots := false
## What the economy is saving for: resource -> amount the defence must leave.
var _reserve := {}
var _by_distance: Array[Vector2i] = []


func _init() -> void:
	var level_id := "four_passes"
	for arg in OS.get_cmdline_user_args():
		if Session.resolve(arg) != "":
			level_id = Session.resolve(arg)
		else:
			plan = arg
	var level := LevelLoader.load_level(Session.level_file(level_id))
	sim = Simulation.new(level, Data.load_json("res://data/structures.json"), Data.load_json("res://data/enemies.json"), 1, Data.load_json("res://data/economy.json"))
	print("plan: %s   level %s: %s   start: %s" % [plan, level_id, level.name, str(sim.stock)])
	_found_spots = level_id != "four_passes"
	sim.grid.structure_added.connect(func(cell): _types[cell] = sim.grid.structures[cell].type)
	sim.grid.structure_removed.connect(func(cell):
		if not _selling:
			_lost[_types[cell]] = int(_lost.get(_types[cell], 0)) + 1)
	while sim.phase == Simulation.Phase.BUILD:
		var wave := sim.wave_index
		# Prepare: act every 5 seconds until the countdown ends.
		var waited := 0.0
		while sim.phase == Simulation.Phase.BUILD:
			_act()
			for i in 300:
				sim.step(STEP)
				if sim.phase != Simulation.Phase.BUILD:
					break
			waited += 5.0
			# A wave that waits for the player gets the usual preparation time.
			if not sim.has_countdown() and waited >= maxf(sim.prep_seconds, 5.0):
				sim.start_wave()
		var keep_before := sim.keep_health
		var spawned := 0
		for group in sim.waves[wave]:
			spawned += int(group.count)
		var seconds := 0.0
		var ticks := 0
		while sim.phase == Simulation.Phase.WAVE and seconds < 900.0:
			sim.step(STEP)
			seconds += STEP
			ticks += 1
			if ticks % 300 == 0:
				_act()
		print("wave %2d: %3d enemies, keep %2d -> %2d, %3.0f s, %s, structures %d, workers %d/%d%s" % [
			wave + 1, spawned, keep_before, sim.keep_health, seconds, _stock_text(), sim.grid.structures.size(),
			sim.workforce.workers.size(), sim.housing(), " HUNGRY" if sim.hungry else ""])
		if sim.phase == Simulation.Phase.WAVE:
			# Ran out of time: say who is still on the board and what they are doing.
			print("         still on the board: %d" % sim.enemies.size())
			for enemy in sim.enemies.slice(0, 8):
				print("           %s at %s, health %d, attacking %s, hunting %s, sealed in %s" % [enemy.type_id, str(enemy.pos.round()), int(enemy.hp),
						str(enemy.attacking), str(enemy.hunt_cell), str(not sim.flow.has_solid_route(enemy.occupied_cell()))])
		if not _lost.is_empty():
			print("         destroyed: %s" % str(_lost))
			_lost = {}
		if not sim.wave_report.leaks.is_empty():
			print("         got through: %s" % str(sim.wave_report.leaks))
	var levels := {}
	for cell in sim.grid.structures:
		var structure: Dictionary = sim.grid.structures[cell]
		var key := "%s L%d" % [structure.type, int(structure.level) + 1]
		levels[key] = int(levels.get(key, 0)) + 1
	print("built: %s" % str(levels))
	var tally := {}
	for cell in sim.grid.structures:
		var structure: Dictionary = sim.grid.structures[cell]
		if structure.has("dealt"):
			var entry: Array = tally.get(structure.type, [0, 0, 0.0])
			tally[structure.type] = [entry[0] + 1, entry[1] + int(structure.get("kills", 0)), entry[2] + float(structure.dealt)]
	for type_id in tally:
		print("  %-12s x%-3d kills %5d  damage %7d  (%d damage each)" % [type_id, tally[type_id][0], tally[type_id][1], int(tally[type_id][2]), int(tally[type_id][2] / tally[type_id][0])])
	print("damage: %s" % str(sim.damage_summary()))
	print("result: keep %d, %s" % [sim.keep_health, str(["BUILD", "WAVE", "WON", "LOST"][sim.phase])])
	quit()


func _sell(cell: Vector2i) -> bool:
	_selling = true
	var sold := sim.try_sell(cell)
	_selling = false
	return sold


func _stock_text() -> String:
	var parts: Array[String] = []
	for resource in Simulation.RESOURCES:
		parts.append("%s %d" % [resource, sim.stock[resource]])
	return ", ".join(parts)


func _free(cell: Vector2i) -> bool:
	return sim.grid.structure_at(cell) == null


func _act() -> void:
	if plan == "idle":
		return
	sim.repair_all()
	# Woodcutters whose trees are gone are sold; the build order moves on to the forests.
	for worker in sim.workforce.workers:
		if worker.is_idle():
			_sell(worker.home)
			break
	# Gold piles up late: buy what runs short.
	for resource in ["wood", "stone", "food"]:
		while sim.has_market() and sim.stock[resource] >= 350:
			if sim.try_trade(resource, false) != "":
				break
	for resource in ["wood", "iron", "stone"]:
		while sim.has_market() and sim.stock[resource] < 80 and sim.gold >= 300:
			if sim.try_trade(resource, true) != "":
				break
	# On maps short of something: turn the surplus into what is missing.
	for short in ["wood"]:
		if not sim.has_market() or sim.stock[short] >= 20:
			continue
		for surplus in ["stone", "wood", "food", "iron"]:
			while surplus != short and sim.stock[surplus] >= 200 and sim.stock[short] < 60:
				if sim.try_trade(surplus, false) != "":
					break
		while sim.stock[short] < 60 and sim.gold >= 90:
			if sim.try_trade(short, true) != "":
				break
	# Grow the economy a few buildings per wave, so defence gets its share of the gold.
	_reserve.clear()
	if _found_spots:
		_grow_economy()
	else:
		for i in mini(_economy.size(), 5 + sim.wave_index * 3):
			if _free(_economy[i][1]) and sim.try_place(_economy[i][1], _economy[i][0]) != "":
				if not (_economy[i][0] == "woodcutter" and sim.covered_cells(_economy[i][1], "woodcutter").is_empty()):
					break
		# The crews of ballistas and mortars need beds and food on top of that.
		if sim.workforce.unstaffed > 0:
			for type_id in ["house"] + (["farm"] if sim.hungry or _count("farm") * 5 < sim.workforce.workers.size() else []):
				var spot := _economy_spot(type_id)
				if spot != Grid.INVALID_CELL:
					sim.try_place(spot, type_id)
	if plan == "ring":
		_act_ring()
	elif plan == "maze":
		_act_maze()
	elif plan == "turtle":
		_act_turtle()
	elif plan == "lane":
		_act_lane()


## Defence purchases go through here: they may not eat what the economy is
## saving up for (see _grow_economy).
func _buy(cell: Vector2i, type_id: String) -> String:
	var cost := sim.cost_of(type_id)
	for resource: String in _reserve:
		if int(cost.get(resource, 0)) > 0 and sim.stock[resource] - int(cost[resource]) < int(_reserve[resource]):
			return "saving"
	return sim.try_place(cell, type_id)


func _count(type_id: String) -> int:
	var count := 0
	for structure: Dictionary in sim.grid.structures.values():
		if structure.type == type_id:
			count += 1
	return count


## Economy for maps without a hand-picked build order: decides each time what
## is wanted most (wood first, beds and food as the workforce grows, sites and
## a market when the level has them), finds a spot for it and, when it cannot
## be paid yet, makes the defence leave its price alone.
func _grow_economy() -> void:
	var workers: int = sim.workforce.workers.size() + sim.workforce.unstaffed
	var wanted: Array[String] = []
	if sim.workforce.unstaffed > 0 or sim.housing() - workers < 1:
		wanted.append("house")
	if _count("farm") < 1 + workers / 4:
		wanted.append("farm")
	if _count("woodcutter") < mini(2 + sim.wave_index, 6):
		wanted.append("woodcutter")
	if _count("market") < 1:
		wanted.append("market")
	for site_type in ["quarry", "iron_mine"]:
		if _count(site_type) < (1 if sim.wave_index < 3 else 2):
			wanted.append(site_type)
	for type_id in wanted:
		if not sim.can_build(type_id):
			continue
		var spot := _economy_spot(type_id)
		if spot == Grid.INVALID_CELL:
			continue
		if sim.try_place(spot, type_id) != "":
			# Not affordable yet: save for it, and for nothing after it.
			_reserve = sim.cost_of(type_id).duplicate()
			return


## Best free spot for an economy building: woodcutters where they reach the
## most trees, sites nearest the stronghold, the rest on open ground a little
## way out. All well clear of the enemy routes, which grunts leave to wreck
## buildings beside their way.
func _economy_spot(type_id: String) -> Vector2i:
	var keep := sim.grid.keep
	var near_route := {}
	for route in sim.routes():
		for cell: Vector2i in route.cells:
			for dy in range(-ROUTE_MARGIN, ROUTE_MARGIN + 1):
				for dx in range(-ROUTE_MARGIN, ROUTE_MARGIN + 1):
					near_route[cell + Vector2i(dx, dy)] = true
	if _by_distance.is_empty():
		for y in sim.grid.height:
			for x in sim.grid.width:
				_by_distance.append(Vector2i(x, y))
		_by_distance.sort_custom(func(a: Vector2i, b: Vector2i): return (a - keep).length_squared() < (b - keep).length_squared())
	var def: Dictionary = sim.structure_defs[type_id]
	var on_site: bool = def.get("placement", "floor") != "floor"
	var best := Grid.INVALID_CELL
	var best_trees := 5
	for cell in _by_distance:
		var away := maxi(absi(cell.x - keep.x), absi(cell.y - keep.y))
		if away < (12 if plan == "maze" else 7) or near_route.has(cell) or sim.grid.place_error(cell, def) != "":
			continue
		if type_id == "woodcutter":
			var trees := sim.covered_cells(cell, type_id).size()
			if trees > best_trees:
				best_trees = trees
				best = cell
			continue
		if not on_site and (cell.x + cell.y) % 2 != 0:
			continue
		return cell
	return best


## Works on any map: turns the last stretch of every route into a killing lane.
## Spikes and tar on the route itself, arrow slits in rock beside it, archer
## posts and later ballistas a step back, fire on tarred ground, then upgrades.
func _act_lane() -> void:
	var keep := sim.grid.keep
	var on_route := {}
	for route in sim.routes():
		for cell: Vector2i in route.cells:
			on_route[cell] = true
	# Gates of the coming wave first.
	var order: Array[int] = []
	for i in sim.gates_in_wave(sim.wave_index):
		order.append(i)
	for i in sim.gates.size():
		if not order.has(i):
			order.append(i)
	var depth := 14 + sim.wave_index * 3
	for gate_index in order:
		var cells: Array = sim.routes()[gate_index].cells
		for back in range(3, depth):
			var index := cells.size() - 1 - back
			if index <= 2:
				break
			var cell: Vector2i = cells[index]
			if _free(cell):
				if back % 5 == 0:
					_buy(cell, "tar_pit")
				elif back % 5 == 1 and sim.stock["iron"] >= 5 and sim.gold >= 80:
					_buy(cell, "fire_vent")
				elif back % 2 == 0 and sim.gold >= 40:
					_buy(cell, "spike_trap")
			for offset in Grid.NEIGHBORS:
				var beside: Vector2i = cell + offset
				if sim.grid.get_terrain(beside) == Grid.Terrain.ROCK and _free(beside) and sim.gold >= 60:
					_buy(beside, "arrow_slits")
			if back % 3 == 0:
				for offset in [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
					var post: Vector2i = cell + offset
					if on_route.has(post) or not _free(post) or (post - keep).length() < 2.0:
						continue
					var near_route := false
					for step in Grid.NEIGHBORS:
						if on_route.has(post + step):
							near_route = true
					if near_route:
						continue
					if back % 9 == 0 and sim.wave_index >= 3 and sim.gold >= 160:
						_buy(post, "ballista")
					elif sim.gold >= 60:
						_buy(post, "archer_post")
					break
	for type_id in UPGRADE_ORDER:
		for cell: Vector2i in sim.grid.structures.keys():
			if sim.grid.structures[cell].type == type_id and sim.gold >= 200:
				sim.try_upgrade(cell)


func _act_turtle() -> void:
	var keep := sim.grid.keep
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
				if not on_route.has(cell) and _free(cell):
					_buy(cell, "archer_post")
	for route in sim.routes():
		var cells: Array = route.cells
		for back in range(3, 14):
			var index := cells.size() - 1 - back
			if index <= 0:
				break
			if _free(cells[index]) and sim.gold >= 150:
				_buy(cells[index], "tar_pit" if back % 3 == 0 else "spike_trap")


## Concentric rings, openings on opposite sides, so every enemy walks half way
## round between two rings; the kinds of trap change from cell to cell.
func _act_maze() -> void:
	var keep := sim.grid.keep
	# A few posts inside against flyers, ballistas against armour.
	for offset in [Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(2, 2)]:
		if _free(keep + offset) and sim.gold >= 40:
			_buy(keep + offset, "archer_post")
	var rings := [[4, 1], [7, -1]] if sim.wave_index < 4 else [[4, 1], [7, -1], [10, 1]]
	for ring in rings:
		var radius: int = ring[0]
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				var cell := keep + Vector2i(dx, dy)
				if maxi(absi(dx), absi(dy)) != radius or (dx == 0 and dy == radius * int(ring[1])) or not _free(cell):
					continue
				_buy(cell, "stone_wall" if sim.stock["wood"] < 30 and sim.stock["stone"] >= 150 else "barricade")
	var kinds: Array[String] = ["tar_pit", "fire_vent", "spike_trap", "snare", "blade_wheel", "spike_trap", "tar_pit", "fire_vent", "trapdoor", "spike_trap"]
	var done_cells := {}
	for gate_index in sim.gates.size():
		var cells: Array = sim.routes()[gate_index].cells
		for back in range(2, 48):
			var index := cells.size() - 1 - back
			if index <= 2 or sim.gold < 60:
				break
			var cell: Vector2i = cells[index]
			if done_cells.has(cell) or maxi(absi(cell.x - keep.x), absi(cell.y - keep.y)) > 10:
				continue
			done_cells[cell] = true
			var kind: String = kinds[back % kinds.size()]
			if not sim.can_build(kind):
				kind = "spike_trap"
			# Both lanes of the way, so nobody walks past.
			for at in [cell, cell + Vector2i(1, 0), cell + Vector2i(0, 1), cell - Vector2i(1, 0), cell - Vector2i(0, 1)]:
				if _free(at) and sim.grid.is_open(at) and maxi(absi(at.x - keep.x), absi(at.y - keep.y)) > 1:
					_buy(at, kind)
	if sim.wave_index >= 2:
		for offset in [Vector2i(-3, 3), Vector2i(3, 3), Vector2i(-3, -3), Vector2i(3, -3)]:
			if _free(keep + offset) and sim.gold >= 120:
				_buy(keep + offset, "ballista")
	for type_id in ["spike_trap", "fire_vent", "blade_wheel", "archer_post", "ballista", "tar_pit", "snare", "trapdoor"]:
		for cell: Vector2i in sim.grid.structures.keys():
			if sim.grid.structures[cell].type == type_id and sim.gold >= 200:
				sim.try_upgrade(cell)


func _act_ring() -> void:
	var keep := sim.grid.keep
	var opening := keep + Vector2i(0, 4)
	# Posts first: they are what kills.
	for offset in [Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(2, 2), Vector2i(0, -2), Vector2i(-2, 0), Vector2i(2, 0)]:
		if _free(keep + offset) and sim.gold >= 40:
			_buy(keep + offset, "archer_post")
	for dy in range(-4, 5):
		for dx in range(-4, 5):
			var cell := keep + Vector2i(dx, dy)
			if maxi(absi(dx), absi(dy)) == 4 and cell != opening and _free(cell):
				# Stone only when the wood is gone.
				_buy(cell, "stone_wall" if sim.stock["wood"] < 30 and sim.stock["stone"] >= 200 else "barricade")
	# Killing ground at the opening: tar, then fire and spikes on tarred enemies.
	var ground := {
		opening + Vector2i(0, 2): "tar_pit", opening + Vector2i(-1, 2): "tar_pit", opening + Vector2i(1, 2): "tar_pit",
		opening + Vector2i(0, 1): "fire_vent", opening + Vector2i(-1, 1): "spike_trap", opening + Vector2i(1, 1): "spike_trap",
		opening: "spike_trap", opening + Vector2i(0, -1): "snare",
	}
	for cell: Vector2i in ground:
		if _free(cell) and _buy(cell, ground[cell]) != "" and ground[cell] == "fire_vent":
			_buy(cell, "spike_trap")
	for offset in [Vector2i(-1, 3), Vector2i(1, 3), Vector2i(-3, 3), Vector2i(3, 3), Vector2i(-3, 0), Vector2i(3, 0), Vector2i(0, -3), Vector2i(-3, 1), Vector2i(3, 1)]:
		if _free(keep + offset):
			_buy(keep + offset, "ballista")
	for offset in [Vector2i(-3, -3), Vector2i(3, -3)]:
		if _free(keep + offset):
			_buy(keep + offset, "mortar")
	# Outer posts along the ring once the inner ones stand.
	for offset in [Vector2i(-6, -3), Vector2i(6, -3), Vector2i(-6, 3), Vector2i(6, 3), Vector2i(-3, 6), Vector2i(3, 6), Vector2i(-3, -6), Vector2i(3, -6),
			Vector2i(-6, 0), Vector2i(6, 0), Vector2i(0, -6), Vector2i(-6, 6), Vector2i(6, 6), Vector2i(-6, -6), Vector2i(6, -6), Vector2i(-2, 7), Vector2i(2, 7)]:
		if _free(keep + offset) and sim.gold >= 80:
			_buy(keep + offset, "archer_post")
	# Spend what is left on upgrades, keeping a reserve for repairs.
	for type_id in UPGRADE_ORDER:
		for cell: Vector2i in sim.grid.structures.keys():
			if sim.grid.structures[cell].type == type_id and sim.gold >= 150:
				sim.try_upgrade(cell)

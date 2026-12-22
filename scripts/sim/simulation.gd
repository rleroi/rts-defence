extends RefCounted
## All game rules, with no rendering: building, resources, workers, the
## countdown between waves, enemy movement, breaching and Keep damage. Advance it with step(); it runs headless in tests.

const Grid = preload("res://scripts/core/grid.gd")
const FlowField = preload("res://scripts/core/flow_field.gd")
const GateRoute = preload("res://scripts/core/gate_route.gd")
const Enemy = preload("res://scripts/sim/enemy.gd")
const Waves = preload("res://scripts/sim/waves.gd")
const Workforce = preload("res://scripts/sim/workforce.gd")

signal enemy_spawned(enemy: Enemy)
signal enemy_removed(enemy: Enemy)
## A ranged structure hit an enemy.
signal shot_fired(from_cell: Vector2i, enemy: Enemy)
## A floor trap went off.
signal trap_triggered(cell: Vector2i)
## A structure that hits a whole stretch at once (mace, beam, boulder) went off; hit_cells are where its victims stood.
signal area_struck(cell: Vector2i, hit_cells: Array)
## Gold, Keep health, phase or wave number changed.
signal state_changed
## Flow fields were recomputed; predicted routes may differ.
signal routes_changed
## An enemy died after several kinds of trap worked on it; `gold` is the bonus paid.
signal combo_scored(enemy: Enemy, kinds: int, gold: int)
## Something the player did succeeded: place, sell, upgrade, repair, repair_all,
## trade, wave_start. For replay logs.
signal player_action(kind: String, data: Dictionary)
## A wave was beaten. report: { wave, kills, gold, keep_lost, leaks { enemy type: count } }.
signal wave_ended(report: Dictionary)

enum Phase { BUILD, WAVE, WON, LOST }

const MID_WAVE_REFUND := 0.5
## Repairing costs this share of the build price, scaled by the damage.
const REPAIR_PRICE := 0.5
const RESOURCES: Array[String] = ["gold", "wood", "stone", "iron", "food"]
## A ranged structure with nothing in reach looks again after this long.
const IDLE_SCAN_SECONDS := 0.1
## How often a hunter looks around for something to wreck.
const HUNT_SCAN_SECONDS := 0.5
## Income shown per minute is summed over this many buckets of this length.
const INCOME_BUCKET_SECONDS := 5.0
const INCOME_BUCKETS := 12
## Damaged structures change breach costs; refresh the fields at most this often.
const FLOW_REFRESH_SECONDS := 0.5
const SPAWN_SCATTER := 0.3
## How quickly enemies swing onto a new heading, per second.
const TURN_RATE := 12.0
## Enemies within this distance of the Keep centre have arrived.
const KEEP_REACH := 0.9
## Gap an enemy can strike across when breaking a structure.
const ATTACK_REACH := 0.3
## How strongly an enemy drifts sideways toward its own lane beside the line.
const LANE_PULL := 0.5
## An enemy that covers less than this share of its speed over STALL_WATCH_SECONDS
## counts as stuck and walks straight for cell centres for STALL_RECOVER_SECONDS.
const STALL_SHARE := 0.25
const STALL_WATCH_SECONDS := 1.0
const STALL_RECOVER_SECONDS := 2.0
## Fraction of their combined radius two enemies may overlap before pushing apart.
const CROWD_SPACING := 0.9

var grid: Grid
var flow: FlowField
var structure_defs: Dictionary = {}
var enemy_defs: Dictionary = {}
## What the player owns, per resource in RESOURCES.
var stock := {"gold": 0, "wood": 0, "stone": 0, "iron": 0, "food": 0}
## Economy rules from data/economy.json: base_housing, food_per_worker_per_minute,
## hungry_speed, tax_per_worker_per_minute, trade { lot, buy { resource: gold }, sell { ... } }. Without them there is no housing limit,
## no eating and no tax.
var rules: Dictionary = {}
## True while the workers have nothing to eat: they slow down and pay no tax.
var hungry := false
var gold: int:
	get:
		return stock.gold
	set(value):
		stock.gold = value
var keep_health := 0
var max_keep_health := 0
var phase: int = Phase.BUILD
## Index of the wave that is running, or that starts next.
var wave_index := 0
var waves: Array = []
var enemies: Array[Enemy] = []
var workforce: Workforce
## Seconds of preparation before each wave; negative means waves only start when called.
var prep_seconds := -1.0
## Seconds until the next wave starts by itself (only while preparing with a timer).
var countdown := 0.0
## Enemy health rises by this share with every wave after the first.
var health_growth := 0.0
## Gold the level pays for every wave beaten.
var wave_gold := 0
## Structure types this level lets the player build; empty means all of them.
var allowed: Dictionary = {}
## Rules for endless play (data/endless.json). When set, beating the last wave
## adds a generated one instead of winning. See Waves.generate.
var endless: Dictionary = {}
## Waves the level itself brought; later ones were generated.
var scripted_waves := 0
## Keep health when the last of the level's own waves was beaten (endless play).
var keep_at_scripted_end := 0
## Spawn gates: each is a list of touching spawn cells.
var gates: Array[Array] = []
## One shared route per gate; every enemy from that gate follows it.
var gate_routes: Array[GateRoute] = []
var errors: Array[String] = []

var _pending: Array[Dictionary] = []
var _wave_time := 0.0
## Seconds of simulation since the level began.
var clock := 0.0
var _spawn_count := 0
var _flow_dirty := false
## The game scene sets this: path fields are then recomputed a slice per frame
## through advance_paths() instead of all at once, so building does not stall a
## frame. Enemies follow the old field for the few frames that takes.
var async_paths := false
var _paths_wanted := false
var _job_flow: FlowField
var _job_routes: Array[GateRoute] = []
var _flow_timer := 0.0
var _rng := RandomNumberGenerator.new()
var _def_cache: Dictionary = {}
var _seen_blockers := 0
## True while the player's own sale removes a structure (not an enemy).
var selling := false
## Tally of the running wave, sent with wave_ended.
## What each structure type did over the whole game, kept when the structure is
## sold or destroyed: type id -> { built, dealt, kills }. See damage_summary().
var tally := {}
var wave_report := {"wave": 0, "kills": 0, "gold": 0, "keep_lost": 0, "leaks": {}, "combos": 0, "combo_gold": 0}
var _cover_version := 0
var _food_owed := 0.0
var _income: Dictionary = {}
var _income_slot := 0
var _income_clock := 0.0
var _tax_owed := 0.0


func _init(level: Dictionary, structures: Dictionary, enemy_types: Dictionary, rng_seed: int = 1, economy_rules: Dictionary = {}) -> void:
	grid = level.grid
	rules = economy_rules
	structure_defs = structures
	enemy_defs = enemy_types
	for resource in RESOURCES:
		stock[resource] = int(level.get(resource, 0))
		var buckets := PackedInt32Array()
		buckets.resize(INCOME_BUCKETS)
		_income[resource] = buckets
	max_keep_health = int(level.get("keep_health", 20))
	keep_health = max_keep_health
	_rng.seed = rng_seed
	gates = grid.gates()
	grid.structure_added.connect(func(cell: Vector2i) -> void: _tally_of(grid.structures[cell].type).built += 1)
	for line in level.get("wave_lines", []):
		var parsed := Waves.parse_line(line)
		if parsed.error != "":
			errors.append(parsed.error)
			continue
		for group in parsed.groups:
			if not enemy_defs.has(group.type):
				errors.append("Unknown enemy '%s' in waves" % group.type)
			if group.gate >= gates.size():
				errors.append("Wave uses gate %d but the map has %d" % [group.gate + 1, gates.size()])
		waves.append(parsed.groups)
	var reference: Dictionary = enemy_defs.get("grunt", {})
	var cost_per_hp := float(reference.get("speed", 2.0)) / maxf(float(reference.get("structure_dps", 10.0)), 0.001)
	flow = FlowField.new(grid, cost_per_hp)
	_rebuild_gate_routes()
	prep_seconds = float(level.get("prep_seconds", -1.0))
	health_growth = float(level.get("health_growth", 0.0))
	wave_gold = int(level.get("wave_gold", 0))
	for type_id: String in level.get("structures", []):
		allowed[type_id] = true
	scripted_waves = waves.size()
	countdown = prep_seconds
	workforce = Workforce.new(grid)
	workforce.delivered.connect(_on_delivered)
	workforce.capacity = housing()
	workforce.sync()
	grid.changed.connect(_on_structures_changed)
	grid.terrain_changed.connect(func(_cell): _mark_flow_dirty())


func routes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for gate_route in gate_routes:
		result.append(gate_route.route)
	return result


# --- Building ---------------------------------------------------------------

func can_build(type_id: String) -> bool:
	return allowed.is_empty() or allowed.has(type_id)


## Build price of a structure type: { resource: amount }.
func cost_of(type_id: String) -> Dictionary:
	return structure_defs.get(type_id, {}).get("cost", {})


func gold_cost(type_id: String) -> int:
	return int(cost_of(type_id).get("gold", 0))


## The first resource the player is short of for this price, or "" when affordable.
func missing_resource(cost: Dictionary) -> String:
	for resource in RESOURCES:
		if stock[resource] < int(cost.get(resource, 0)):
			return resource
	return ""


## Empty string when the structure can be built now, otherwise the reason it cannot.
func place_error(cell: Vector2i, type_id: String) -> String:
	if phase == Phase.WON or phase == Phase.LOST:
		return "The battle is over"
	if not structure_defs.has(type_id):
		return "Unknown structure"
	if not can_build(type_id):
		return "Not available in this level"
	var error := spot_error(cell, structure_defs[type_id])
	if error != "":
		return error
	if structure_defs[type_id].get("blocks_path", false):
		for covered in Grid.cells_of(cell, structure_defs[type_id]):
			for enemy in enemies:
				if not enemy.flying and _distance_to_cell(enemy.pos, covered) < enemy.radius:
					return "Enemies in the way"
	var missing := missing_resource(cost_of(type_id))
	if missing != "":
		return "Not enough %s" % missing
	return ""


## Whether the ground takes this structure here, money and enemies aside: the
## grid's own rules, and nothing within "gate_clearance_cells" of a spawn gate
## (on rock or not), so nobody is cut down the moment they come out of the pass.
func spot_error(cell: Vector2i, def: Dictionary) -> String:
	var error := grid.place_error(cell, def)
	if error != "":
		return error
	var clearance := int(rules.get("gate_clearance_cells", 0))
	if clearance > 0:
		for covered in Grid.cells_of(cell, def):
			for gate in gates:
				for spawn: Vector2i in gate:
					if maxi(absi(covered.x - spawn.x), absi(covered.y - spawn.y)) <= clearance:
						return "Too close to a spawn gate"
	return ""


## Builds and pays. Returns the same text as place_error.
func try_place(cell: Vector2i, type_id: String) -> String:
	var error := place_error(cell, type_id)
	if error != "":
		return error
	_pay(cost_of(type_id))
	var def: Dictionary = structure_defs[type_id]
	grid.place(cell, type_id, _mounted(def) if grid.can_mount(cell, def) else def)
	state_changed.emit()
	player_action.emit("place", {"cell": [cell.x, cell.y], "type": type_id})
	return ""


## What selling returns: the full price between waves, part of it while a wave
## runs, and in both cases less for a damaged structure.
func sell_value(cell: Vector2i) -> Dictionary:
	var value := {}
	var structure = grid.structure_at(cell)
	if structure == null:
		return value
	var share := clampf(structure.hp / structure.max_hp, 0.0, 1.0)
	if phase != Phase.BUILD:
		share *= MID_WAVE_REFUND
	var cost := invested(structure)
	for resource in cost:
		value[resource] = int(float(cost[resource]) * share)
	return value


func try_sell(cell: Vector2i) -> bool:
	if phase == Phase.WON or phase == Phase.LOST or grid.structure_at(cell) == null:
		return false
	var value := sell_value(cell)
	for resource in value:
		stock[resource] += value[resource]
	var sold_type: String = grid.structure_at(cell).type
	selling = true
	if grid.unmount(cell) == null:
		grid.remove(cell)
	selling = false
	state_changed.emit()
	player_action.emit("sell", {"cell": [cell.x, cell.y], "type": sold_type, "value": value})
	return true


## Price of bringing the structure in this cell back to full health.
func repair_cost(cell: Vector2i) -> Dictionary:
	var price := {}
	var structure = grid.structure_at(cell)
	if structure == null or structure.hp >= structure.max_hp:
		return price
	var damage := 1.0 - clampf(structure.hp / structure.max_hp, 0.0, 1.0)
	var cost := invested(structure)
	for resource in cost:
		price[resource] = int(ceil(float(cost[resource]) * damage * REPAIR_PRICE))
	return price


## Repairs and pays. Returns "" on success, otherwise the reason it failed.
func try_repair(cell: Vector2i) -> String:
	var structure = grid.structure_at(cell)
	if structure == null:
		return "Nothing to repair here"
	if structure.hp >= structure.max_hp:
		return "Not damaged"
	if under_attack(cell):
		return "Under attack: cannot repair now"
	var price := repair_cost(cell)
	var missing := missing_resource(price)
	if missing != "":
		return "Not enough %s to repair" % missing
	_pay(price)
	grid.repair(cell)
	_refresh_flow()
	state_changed.emit()
	player_action.emit("repair", {"cell": [cell.x, cell.y], "type": structure.type})
	return ""


## Repairs every damaged structure the player can pay for. Returns how many.
func repair_all() -> int:
	var repaired := 0
	for cell: Vector2i in grid.structures.keys():
		var structure: Dictionary = grid.structures[cell]
		if structure.hp >= structure.max_hp or under_attack(cell) or missing_resource(repair_cost(cell)) != "":
			continue
		_pay(repair_cost(cell))
		grid.repair(cell)
		repaired += 1
	if repaired > 0:
		_refresh_flow()
		state_changed.emit()
		player_action.emit("repair_all", {"count": repaired})
	return repaired


func _pay(cost: Dictionary) -> void:
	for resource in cost:
		stock[resource] -= int(cost[resource])


# --- Upgrades ---------------------------------------------------------------
# A structure type may list "upgrades": [{ name, cost, set }, ...]. Each level's
# "set" is merged over the definition of the level before it.

## Definition of a structure type after this many upgrades.
func def_at_level(type_id: String, level: int) -> Dictionary:
	var key := "%s:%d" % [type_id, level]
	if not _def_cache.has(key):
		var def: Dictionary = structure_defs.get(type_id, {})
		var upgrades: Array = def.get("upgrades", [])
		for i in mini(level, upgrades.size()):
			def = _merged(def, upgrades[i].get("set", {}))
		_def_cache[key] = def
	return _def_cache[key]


## The definition as it works on top of a wall: "mount": { "on", "range_bonus" }.
static func _mounted(def: Dictionary) -> Dictionary:
	var mount: Dictionary = def.get("mount", {})
	# "set" is merged over the definition while mounted, as upgrades are: a wall
	# trap set into a wall has to go on blocking the way like the wall did.
	var result: Dictionary = _merged(def, mount["set"]) if mount.has("set") else def
	var bonus := float(mount.get("range_bonus", 0.0))
	if bonus == 0.0 or not result.has("attack"):
		return result
	return _merged(result, {"attack": {"range": float(result.attack.get("range", 1.0)) + bonus}})


static func _merged(base: Dictionary, overrides: Dictionary) -> Dictionary:
	var result := base.duplicate()
	for key in overrides:
		if overrides[key] is Dictionary and result.get(key) is Dictionary:
			result[key] = _merged(result[key], overrides[key])
		else:
			result[key] = overrides[key]
	return result


## The upgrade the structure in this cell can get next ({ name, cost, set }), or {}.
func next_upgrade(cell: Vector2i) -> Dictionary:
	var structure = grid.structure_at(cell)
	if structure == null:
		return {}
	var upgrades: Array = structure_defs.get(structure.type, {}).get("upgrades", [])
	var level := int(structure.get("level", 0))
	return upgrades[level] if level < upgrades.size() else {}


func upgrade_error(cell: Vector2i) -> String:
	if phase == Phase.WON or phase == Phase.LOST:
		return "The battle is over"
	if grid.structure_at(cell) == null:
		return "Nothing to upgrade here"
	var upgrade := next_upgrade(cell)
	if upgrade.is_empty():
		return "Fully upgraded"
	var missing := missing_resource(upgrade.get("cost", {}))
	if missing != "":
		return "Not enough %s to upgrade" % missing
	return ""


## Upgrades and pays. Returns "" on success, otherwise the reason it failed.
func try_upgrade(cell: Vector2i) -> String:
	var error := upgrade_error(cell)
	if error != "":
		return error
	var structure: Dictionary = grid.structure_at(cell)
	_pay(next_upgrade(cell).get("cost", {}))
	var next_def := def_at_level(structure.type, int(structure.get("level", 0)) + 1)
	grid.upgrade(cell, _mounted(next_def) if structure.has("base") else next_def)
	state_changed.emit()
	player_action.emit("upgrade", {"cell": [cell.x, cell.y], "type": structure.type, "level": int(structure.level)})
	return ""


## Upgrades every structure of the same type and level as the one in this cell,
## as far as the stock goes. Returns how many were upgraded.
func upgrade_all_like(cell: Vector2i) -> int:
	var model = grid.structure_at(cell)
	if model == null:
		return 0
	var type_id: String = model.type
	var level := int(model.get("level", 0))
	var count := 0
	for other: Vector2i in grid.structures.keys():
		var structure: Dictionary = grid.structures[other]
		if structure.type == type_id and int(structure.get("level", 0)) == level and try_upgrade(other) == "":
			count += 1
	return count


## How many structures share this one's type and level (itself included).
func count_like(cell: Vector2i) -> int:
	var model = grid.structure_at(cell)
	if model == null:
		return 0
	var count := 0
	for structure: Dictionary in grid.structures.values():
		if structure.type == model.type and int(structure.get("level", 0)) == int(model.get("level", 0)):
			count += 1
	return count


## How many structures could be upgraded right now, each on its own.
func upgradable_count() -> int:
	var count := 0
	for cell: Vector2i in grid.structures:
		if not next_upgrade(cell).is_empty() and upgrade_error(cell) == "":
			count += 1
	return count


## A line for the HUD when gold piles up while upgrades wait for another
## resource that the market sells ("trade_hint_gold" and "trade_hint_blocked"
## under "advice"): the owner lost the Narrows with 7000 gold and no wood.
func trade_advice() -> String:
	var advice: Dictionary = rules.get("advice", {})
	var at_gold := int(advice.get("trade_hint_gold", 0))
	if at_gold <= 0 or stock.gold < at_gold or trade_lot() <= 0:
		return ""
	if not has_market() and not (structure_defs.has("market") and can_build("market")):
		return ""
	var waiting := {}
	for cell: Vector2i in grid.structures:
		var cost: Dictionary = next_upgrade(cell).get("cost", {})
		var missing := missing_resource(cost)
		if missing != "" and missing != "gold" and trade_price(missing, true) > 0:
			waiting[missing] = int(waiting.get(missing, 0)) + 1
	var worst := ""
	for resource: String in waiting:
		if worst == "" or waiting[resource] > waiting[worst]:
			worst = resource
	if worst == "" or waiting[worst] < int(advice.get("trade_hint_blocked", 1)):
		return ""
	if has_market():
		return "%d gold unspent, %d upgrades wait for %s: buy %s at the market (buttons on the right)" % [int(stock.gold), waiting[worst], worst, worst]
	return "%d gold unspent, %d upgrades wait for %s: build a market (Economy) to buy %s with gold" % [int(stock.gold), waiting[worst], worst, worst]


func _tally_of(type_id: String) -> Dictionary:
	if not tally.has(type_id):
		tally[type_id] = {"built": 0, "dealt": 0.0, "kills": 0}
	return tally[type_id]


## Every weapon the player built this game with what it did, best first:
## [{ type, name, built, dealt, kills }]. Shown when the level ends.
func damage_summary() -> Array:
	var rows: Array = []
	for type_id: String in tally:
		var def: Dictionary = structure_defs.get(type_id, {})
		var entry: Dictionary = tally[type_id]
		if entry.dealt <= 0.0 and not (def.has("attack") or def.has("damage") or def.has("burn")):
			continue
		rows.append({"type": type_id, "name": def.get("name", type_id), "built": maxi(int(entry.built), 1), "dealt": int(entry.dealt), "kills": int(entry.kills)})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.dealt > b.dealt)
	return rows


## Everything paid for a structure: its build price plus the upgrades it has.
func invested(structure: Dictionary) -> Dictionary:
	var total: Dictionary = cost_of(structure.type).duplicate()
	var upgrades: Array = structure_defs.get(structure.type, {}).get("upgrades", [])
	for i in mini(int(structure.get("level", 0)), upgrades.size()):
		var cost: Dictionary = upgrades[i].get("cost", {})
		for resource in cost:
			total[resource] = int(total.get(resource, 0)) + int(cost[resource])
	return total


# --- People -----------------------------------------------------------------

## How many workers can be housed, or -1 when the rules set no limit.
func housing() -> int:
	if not rules.has("base_housing"):
		return -1
	var total := int(rules.base_housing)
	for cell in grid.structures:
		total += int(grid.structures[cell].def.get("housing", 0))
	return total


## True when the player owns a structure with "market": true.
func has_market() -> bool:
	for cell in grid.structures:
		if grid.structures[cell].def.get("market", false):
			return true
	return false


## Units per trade.
func trade_lot() -> int:
	return int(rules.get("trade", {}).get("lot", 0))


## Gold paid (buying) or received (selling) for one lot; 0 when the resource is not traded.
func trade_price(resource: String, buying: bool) -> int:
	return int(rules.get("trade", {}).get("buy" if buying else "sell", {}).get(resource, 0))


## Buys or sells one lot at the market. Returns "" on success, otherwise the reason it failed.
func try_trade(resource: String, buying: bool) -> String:
	if phase == Phase.WON or phase == Phase.LOST:
		return "The battle is over"
	if not has_market():
		return "Build a market first"
	var price := trade_price(resource, buying)
	var lot := trade_lot()
	if price <= 0 or lot <= 0:
		return "%s is not traded" % resource.capitalize()
	if buying:
		if stock.gold < price:
			return "Not enough gold"
		stock.gold -= price
		stock[resource] += lot
	else:
		if stock[resource] < lot:
			return "Not enough %s to sell" % resource
		stock[resource] -= lot
		stock.gold += price
	state_changed.emit()
	player_action.emit("trade", {"resource": resource, "buying": buying})
	return ""


## Adds to the stock and to the income shown in the resource bar. Negative
## amounts (food eaten) count against the income without touching the stock.
func _earn(resource: String, amount: int) -> void:
	if amount > 0:
		stock[resource] = int(stock.get(resource, 0)) + amount
	_income[resource][_income_slot] += amount


## What came in over the last minute from work, tax and kills, less food eaten.
func income_per_minute(resource: String) -> int:
	var total := 0
	for amount in _income[resource]:
		total += amount
	return total


## Workers eat and, while fed, pay tax.
func _step_economy(delta: float) -> void:
	_income_clock += delta
	if _income_clock >= INCOME_BUCKET_SECONDS:
		_income_clock -= INCOME_BUCKET_SECONDS
		_income_slot = (_income_slot + 1) % INCOME_BUCKETS
		for resource in RESOURCES:
			_income[resource][_income_slot] = 0
	var workers := workforce.workers.size()
	_food_owed += float(rules.get("food_per_worker_per_minute", 0.0)) * workers * delta / 60.0
	if _food_owed >= 1.0:
		var due := int(_food_owed)
		_food_owed -= due
		var eaten := mini(due, stock.food)
		stock.food -= eaten
		_earn("food", -eaten)
		if (eaten < due) != hungry:
			hungry = eaten < due
			state_changed.emit()
	elif hungry and workers == 0:
		hungry = false
	workforce.pace = float(rules.get("hungry_speed", 1.0)) if hungry else 1.0
	if not hungry:
		# The crews of weapons eat but pay nothing: more ballistas must not mean more gold.
		_tax_owed += float(rules.get("tax_per_worker_per_minute", 0.0)) * workforce.gatherer_count() * delta / 60.0
		if _tax_owed >= 1.0:
			_earn("gold", int(_tax_owed))
			_tax_owed -= int(_tax_owed)


## Cells a ranged structure of this type would cover from this cell.
## line: straight out in four directions until rock, water, pit or a blocking structure.
## radius: every walkable cell within range; shots fly over obstacles.
func covered_cells(cell: Vector2i, type_id: String) -> Array[Vector2i]:
	var existing = grid.structure_at(cell)
	if existing != null and existing.type == type_id:
		return _covered(cell, existing.def)
	var def: Dictionary = structure_defs.get(type_id, {})
	return _covered(cell, _mounted(def) if grid.can_mount(cell, def) else def)


func _covered(cell: Vector2i, def: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var attack: Dictionary = def.get("attack", {})
	if attack.is_empty():
		if def.has("reach"):
			# Floor trap that also catches the cells around it (around all of it, when it covers several).
			var around := int(def.reach)
			var size := Grid.footprint(def)
			for dy in range(-around, size.y + around):
				for dx in range(-around, size.x + around):
					if grid.is_walkable(cell + Vector2i(dx, dy)):
						cells.append(cell + Vector2i(dx, dy))
			return cells
		var gather: Dictionary = def.get("gather", {})
		return workforce.trees_in_reach(cell, gather) if gather.has("radius") else cells
	var reach := float(attack.get("range", 1.0))
	var min_range := float(attack.get("min_range", 0.0))
	if attack.get("pattern", "radius") == "line":
		for offset in Grid.NEIGHBORS:
			for i in range(1, int(reach) + 1):
				var covered: Vector2i = cell + offset * i
				if not grid.is_walkable(covered) or grid.blocker_at(covered) != null:
					break
				cells.append(covered)
	else:
		var span := int(ceil(reach))
		for dy in range(-span, span + 1):
			for dx in range(-span, span + 1):
				var covered := cell + Vector2i(dx, dy)
				var away := Vector2(dx, dy).length()
				if (dx != 0 or dy != 0) and away <= reach and away >= min_range and grid.is_walkable(covered):
					cells.append(covered)
	return cells


# --- Waves ------------------------------------------------------------------

func start_wave() -> bool:
	if phase != Phase.BUILD or wave_index >= waves.size():
		return false
	_pending = Waves.schedule(waves[wave_index])
	_wave_time = 0.0
	wave_report = {"wave": wave_index, "kills": 0, "gold": 0, "keep_lost": 0, "leaks": {}, "combos": 0, "combo_gold": 0}
	phase = Phase.WAVE
	state_changed.emit()
	return true


## Starts the next wave now and pays a bonus for the countdown time given up.
func call_wave_early() -> bool:
	var bonus := early_call_bonus()
	var early := maxf(countdown, 0.0) if has_countdown() else 0.0
	if not start_wave():
		return false
	stock.gold += bonus
	player_action.emit("call_early", {"wave": wave_index, "seconds_early": snappedf(early, 0.1), "bonus": bonus})
	state_changed.emit()
	return true


## Seconds since the running (or last) wave began.
func wave_seconds() -> float:
	return _wave_time


## Compass name of a gate, from where it lies on the map: North, East, South or West.
func gate_name(gate_index: int) -> String:
	var gate: Array = gates[gate_index]
	var middle: Vector2i = gate[gate.size() / 2]
	var across := (middle.x + 0.5) / grid.width - 0.5
	var down := (middle.y + 0.5) / grid.height - 0.5
	if absf(across) > absf(down):
		return "East" if across > 0.0 else "West"
	return "South" if down > 0.0 else "North"


## Gate indexes the given wave comes through.
func gates_in_wave(index: int) -> Array[int]:
	var used: Array[int] = []
	if index < 0 or index >= waves.size():
		return used
	for group in waves[index]:
		for gate_index in gates.size():
			if (group.gate < 0 or group.gate == gate_index) and not used.has(gate_index):
				used.append(gate_index)
	used.sort()
	return used


## Short description of a wave, such as "16 Grunt (East), 10 Runner (North)".
func describe_wave(index: int) -> String:
	if index < 0 or index >= waves.size():
		return ""
	var parts: Array[String] = []
	for group in waves[index]:
		var enemy_name: String = enemy_defs.get(group.type, {}).get("name", group.type)
		var from := gate_name(group.gate) if group.gate >= 0 else "all gates"
		parts.append("%d %s (%s)" % [group.count, enemy_name, from])
	return ", ".join(parts)


## Warnings about the given wave that the present defence does not answer:
## armoured enemies without enough armour-piercing or fire, flyers without
## enough structures that can shoot up, wall breakers. Ratios come from
## "advice" in the rules; without them nothing is said.
func wave_advice(index: int) -> Array[String]:
	var lines: Array[String] = []
	var advice: Dictionary = rules.get("advice", {})
	if advice.is_empty() or index < 0 or index >= waves.size():
		return lines
	var armoured := 0
	var flyers := 0
	var breakers := 0
	for group in waves[index]:
		var def: Dictionary = enemy_defs.get(group.type, {})
		var count := int(group.count)
		if float(def.get("armor", 0.0)) > 0.0:
			armoured += count
		if def.get("flying", false):
			flyers += count
		if def.get("sapper", false):
			breakers += count
	var piercers := 0
	var shooters := 0
	for cell: Vector2i in grid.structures:
		if workforce.vacant.has(cell):
			continue
		var def: Dictionary = grid.structures[cell].def
		if def.has("burn") or def.get("attack", {}).get("pierce", false):
			piercers += 1
		if def.has("attack") and not def.attack.get("ground_only", false):
			shooters += 1
	if armoured > piercers * int(advice.get("armoured_per_piercer", 0)):
		lines.append("%d armoured enemies next wave: arrows barely hurt them. You have %d ballistas and fire vents" % [armoured, piercers])
	if flyers > shooters * int(advice.get("flyers_per_shooter", 0)):
		lines.append("%d flyers next wave: only archer posts, ballistas and arrow slits reach them. You have %d" % [flyers, shooters])
	if breakers > 0:
		lines.append("%d wall breakers next wave: they walk through the maze. Tar and ballistas near the stronghold" % breakers)
	return lines


## What one gate sends in a wave, such as "16 Grunt, 4 Flyer". Groups without a
## gate are shared out over all gates, so their numbers are per gate and rounded.
func describe_gate(wave: int, gate_index: int) -> String:
	var parts: Array[String] = []
	for group in gate_groups(wave, gate_index):
		parts.append("%d %s" % [group.count, enemy_defs.get(group.type, {}).get("name", group.type)])
	return ", ".join(parts)


## What one gate sends in a wave: [{ type, count }].
func gate_groups(wave: int, gate_index: int) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	if wave < 0 or wave >= waves.size():
		return groups
	for group in waves[wave]:
		if group.gate >= 0 and group.gate != gate_index:
			continue
		var count: int = group.count if group.gate >= 0 else int(ceil(float(group.count) / maxi(gates.size(), 1)))
		groups.append({"type": group.type, "count": count})
	return groups


## Gates that send flyers in the given wave. Flyers go straight from the gate
## to the Keep over everything, so the walking route says nothing about them.
func flight_gates(wave: int) -> Array[int]:
	var found: Array[int] = []
	if wave < 0 or wave >= waves.size():
		return found
	for group in waves[wave]:
		if not enemy_defs.get(group.type, {}).get("flying", false):
			continue
		for i in gates.size():
			if (group.gate < 0 or group.gate == i) and not found.has(i):
				found.append(i)
	return found


## Rating after a victory: 3 stars with at least 80% of the Keep left, 2 with 40%, else 1.
func stars() -> int:
	return stars_for(keep_health)


## Stars for ending the level with this much Keep health left.
func stars_for(health: int) -> int:
	var share := float(health) / maxf(float(max_keep_health), 1.0)
	return 3 if share >= 0.8 else (2 if share >= 0.4 else 1)


## False while waves only start when called: levels without prep_seconds, and
## the first wave when the rules say it waits ("early_call": { "first_wave_waits" }).
func has_countdown() -> bool:
	if wave_index == 0 and rules.get("early_call", {}).get("first_wave_waits", false):
		return false
	return prep_seconds >= 0.0 and phase == Phase.BUILD


## Gold for calling the wave now: countdown seconds given up times
## "early_call": { "gold_per_second" } from the rules.
func early_call_bonus() -> int:
	if not has_countdown():
		return 0
	return int(maxf(countdown, 0.0) * float(rules.get("early_call", {}).get("gold_per_second", 0.0)))


func step(delta: float) -> void:
	if phase == Phase.WON or phase == Phase.LOST:
		return
	clock += delta
	_step_economy(delta)
	workforce.step(delta)
	if _flow_dirty:
		_flow_timer -= delta
		if _flow_timer <= 0.0:
			_refresh_flow()
	if phase == Phase.BUILD:
		if has_countdown():
			countdown -= delta
			if countdown <= 0.0:
				start_wave()
		return
	_wave_time += delta
	while not _pending.is_empty() and _pending[0].time <= _wave_time:
		var event: Dictionary = _pending.pop_front()
		_spawn(event.type, event.gate)
	_step_structures(delta)
	for i in range(enemies.size() - 1, -1, -1):
		var enemy := enemies[i]
		enemy.tar_time = maxf(enemy.tar_time - delta, 0.0)
		if enemy.burn_time > 0.0:
			enemy.burn_time -= delta
			_hurt(enemy, enemy.burn_dps * delta, true, enemy.burn_source)
		if enemy.heal_amount > 0.0 and enemy.hp > 0.0:
			enemy.heal_timer -= delta
			if enemy.heal_timer <= 0.0:
				enemy.heal_timer += enemy.heal_seconds
				_heal_around(enemy)
		if enemy.hp <= 0.0:
			_earn("gold", int(enemy.def.get("reward", 0)))
			wave_report.kills += 1
			wave_report.gold += int(enemy.def.get("reward", 0))
			_pay_combo(enemy)
			enemies.remove_at(i)
			enemy_removed.emit(enemy)
			_spawn_brood(enemy)
			state_changed.emit()
			continue
		if _step_enemy(enemy, delta):
			enemies.remove_at(i)
			enemy_removed.emit(enemy)
	_separate_crowd()
	for enemy in enemies:
		_keep_out_of_walls(enemy)
	if keep_health <= 0:
		phase = Phase.LOST
		state_changed.emit()
	elif _pending.is_empty() and enemies.is_empty():
		wave_report["wave_gold"] = wave_gold
		_earn("gold", wave_gold)
		wave_ended.emit(wave_report)
		wave_index += 1
		if _flow_dirty:
			_refresh_flow()
		if wave_index == scripted_waves:
			keep_at_scripted_end = keep_health
		if wave_index >= waves.size() and not endless.is_empty():
			var made := Waves.generate(wave_index - scripted_waves, endless, _rng, enemy_defs)
			if not made.is_empty():
				waves.append(made)
		phase = Phase.WON if wave_index >= waves.size() else Phase.BUILD
		countdown = prep_seconds
		state_changed.emit()


func _spawn(type_id: String, gate_index: int) -> void:
	if not enemy_defs.has(type_id) or gates.is_empty():
		return
	if gate_index < 0 or gate_index >= gates.size():
		gate_index = _spawn_count % gates.size()
	var gate: Array = gates[gate_index]
	var cell: Vector2i = gate[_rng.randi_range(0, gate.size() - 1)]
	var scatter := Vector2(_rng.randf_range(-SPAWN_SCATTER, SPAWN_SCATTER), _rng.randf_range(-SPAWN_SCATTER, SPAWN_SCATTER))
	_add_enemy(type_id, gate_index, Vector2(cell) + Vector2(0.5, 0.5) + scatter)


func _add_enemy(type_id: String, gate_index: int, at: Vector2) -> void:
	var enemy := Enemy.new(_spawn_count, type_id, enemy_defs[type_id], at)
	enemy.max_hp *= 1.0 + health_growth * wave_index
	enemy.hp = enemy.max_hp
	enemy.gate = gate_index
	enemy.lane = _rng.randf_range(-1.0, 1.0)
	_spawn_count += 1
	enemies.append(enemy)
	enemy_spawned.emit(enemy)


## What a dying enemy leaves behind: "spawn_on_death": { type, count }.
func _spawn_brood(parent: Enemy) -> void:
	var brood: Dictionary = parent.def.get("spawn_on_death", {})
	if brood.is_empty() or not enemy_defs.has(brood.get("type", "")):
		return
	for i in int(brood.get("count", 1)):
		_add_enemy(brood.type, parent.gate, parent.pos + Vector2.RIGHT.rotated(i * 2.4) * 0.05)


## A healer restores health to the other enemies around it.
func _heal_around(healer: Enemy) -> void:
	var reach := healer.heal_radius * healer.heal_radius
	for other in enemies:
		if other != healer and other.hp > 0.0 and other.hp < other.max_hp and other.pos.distance_squared_to(healer.pos) <= reach:
			other.hp = minf(other.hp + healer.heal_amount, other.max_hp)


## Notes that a combo structure ("combo": true in its definition) worked on this enemy.
func _touch(enemy: Enemy, structure: Dictionary) -> void:
	if structure.def.get("combo", false):
		enemy.touched[structure.type] = true


## Bonus gold for a kill that several kinds of trap had a part in. Rules:
## "combo": { "min_kinds", "bonus_per_kind" }; the bonus is the reward times
## bonus_per_kind for each kind from min_kinds on.
func _pay_combo(enemy: Enemy) -> void:
	var combo: Dictionary = rules.get("combo", {})
	var least := int(combo.get("min_kinds", 0))
	var kinds := enemy.touched.size()
	if least <= 0 or kinds < least:
		return
	var bonus := int(ceil(float(enemy.def.get("reward", 0)) * float(combo.get("bonus_per_kind", 0.0)) * (kinds - least + 1)))
	if bonus <= 0:
		return
	_earn("gold", bonus)
	wave_report.combos += 1
	wave_report.combo_gold += bonus
	combo_scored.emit(enemy, kinds, bonus)


## Traps hit harder when other kinds of trap had the enemy before: each kind adds
## "damage_per_kind" ("combo" in the rules). Towers gain nothing.
func _chain_factor(enemy: Enemy, source: Dictionary) -> float:
	if enemy.touched.is_empty() or not source.def.get("combo", false):
		return 1.0
	var others := enemy.touched.size() - (1 if enemy.touched.has(source.type) else 0)
	return 1.0 + others * float(rules.get("combo", {}).get("damage_per_kind", 0.0))


## Damage from a hit. Armour takes its share off unless the hit pierces.
## `source` is the structure that dealt it; it keeps a tally in "dealt" and "kills".
func _hurt(enemy: Enemy, amount: float, pierce: bool = false, source: Dictionary = {}) -> void:
	if enemy.hp <= 0.0:
		return
	if source.has("def"):
		amount *= _chain_factor(enemy, source)
	if not pierce:
		amount = maxf(amount - enemy.armor, minf(amount, 1.0))
	if not source.is_empty():
		_touch(enemy, source)
		source["dealt"] = float(source.get("dealt", 0.0)) + minf(amount, enemy.hp)
		var entry: Dictionary = _tally_of(source.type)
		entry.dealt += minf(amount, enemy.hp)
		if amount >= enemy.hp:
			source["kills"] = int(source.get("kills", 0)) + 1
			entry.kills += 1
	enemy.hp -= amount


## Steers one enemy. Returns true when it left the board (reached the Keep or died).
## Enemies head the way their cell points, so a crowd keeps some width instead
## of walking single file.
func _step_enemy(enemy: Enemy, delta: float) -> bool:
	if enemy.hp <= 0.0:
		return true
	enemy.attacking = false
	enemy.previous_pos = enemy.pos
	var cell := enemy.occupied_cell()
	if grid.in_keep(cell) or enemy.pos.distance_to(Vector2(grid.keep) + Vector2(0.5, 0.5)) <= KEEP_REACH:
		keep_health = maxi(keep_health - int(enemy.def.get("keep_damage", 1)), 0)
		wave_report.keep_lost += int(enemy.def.get("keep_damage", 1))
		wave_report.leaks[enemy.type_id] = int(wave_report.leaks.get(enemy.type_id, 0)) + 1
		state_changed.emit()
		return true
	if enemy.knock != Vector2.ZERO:
		_slide(enemy, delta)
		enemy.vel = Vector2.ZERO
		return false
	# Follow the gate's shared route. Off that route (after the player rebuilt, or
	# when walled in) take the shortest open way; only a sealed-in enemy breaks things.
	if enemy.flying:
		var straight := (Vector2(grid.keep) + Vector2(0.5, 0.5) - enemy.pos).normalized()
		enemy.vel = enemy.vel.lerp(straight * enemy.speed, minf(1.0, TURN_RATE * delta))
		enemy.pos += enemy.vel * delta
		return false
	if enemy.stun_time > 0.0:
		enemy.stun_time -= delta
		enemy.vel = Vector2.ZERO
		return false
	if enemy.hunt_radius > 0.0 and _step_hunt(enemy, cell, delta):
		return false
	var shared: GateRoute = gate_routes[enemy.gate]
	var next: Vector2i = Grid.INVALID_CELL if enemy.sapper else shared.next(cell)
	var on_shared_route := next != Grid.INVALID_CELL
	if enemy.sapper:
		# Sappers weigh breaking against walking with their own strength, so they
		# cut through walls wherever that is quicker for them.
		next = flow.next_cell(cell, true, enemy.speed / maxf(enemy.structure_dps, 0.001))
	elif not on_shared_route:
		next = flow.next_cell(cell, not flow.has_solid_route(cell))
	var heading := Vector2.ZERO
	if next != cell:
		if grid.blocker_at(next) != null:
			if _distance_to_cell(enemy.pos, next) <= enemy.radius + ATTACK_REACH:
				enemy.attacking = true
				enemy.vel = Vector2.ZERO
				if not _strike(next, enemy.structure_dps * delta):
					_mark_flow_dirty()
				return false
			heading = (Vector2(next) + Vector2(0.5, 0.5) - enemy.pos).normalized()
		else:
			if enemy.recover_time > 0.0:
				# Stuck a moment ago: aim for the middle of the next cell, which
				# always gets around a corner, and skip the sideways drift.
				heading = (Vector2(next) + Vector2(0.5, 0.5) - enemy.pos).normalized()
			else:
				heading = Vector2(next - cell).normalized()
				if on_shared_route:
					heading = _drift_to_lane(enemy, shared, cell, heading)
	var pace := enemy.speed
	var underfoot = grid.structure_at(cell)
	if underfoot != null and underfoot.def.has("slow"):
		pace *= float(underfoot.def.slow)
		enemy.tar_time = float(underfoot.def.get("tarred_seconds", 0.0))
		_touch(enemy, underfoot)
	enemy.recover_time = maxf(enemy.recover_time - delta, 0.0)
	enemy.watch_time += delta
	if enemy.watch_time >= STALL_WATCH_SECONDS:
		if enemy.pos.distance_to(enemy.watch_pos) < pace * enemy.watch_time * STALL_SHARE:
			enemy.recover_time = STALL_RECOVER_SECONDS
		enemy.watch_pos = enemy.pos
		enemy.watch_time = 0.0
	enemy.vel = enemy.vel.lerp(heading * pace, minf(1.0, TURN_RATE * delta))
	enemy.pos += enemy.vel * delta
	return false


## An enemy hits a structure. Returns true when that destroyed it.
## The hit is timed, so a structure under attack cannot be repaired.
func _strike(cell: Vector2i, amount: float) -> bool:
	var structure = grid.structure_at(cell)
	if structure != null:
		structure["hit_at"] = _wave_time
	return grid.damage(cell, amount)


## True while enemies are hitting the structure in this cell, or did moments ago.
func under_attack(cell: Vector2i) -> bool:
	var structure = grid.structure_at(cell)
	if structure == null or phase != Phase.WAVE or not structure.has("hit_at"):
		return false
	return _wave_time - float(structure.hit_at) < float(rules.get("repair_lockout_seconds", 0.0))


## Hunters go for a structure of their kind that they can see. Returns true
## while the enemy is busy with one, so it skips its normal walk this step.
func _step_hunt(enemy: Enemy, cell: Vector2i, delta: float) -> bool:
	enemy.hunt_timer -= delta
	if enemy.hunt_timer <= 0.0:
		enemy.hunt_timer = HUNT_SCAN_SECONDS
		enemy.hunt_cell = _find_prey(enemy, cell)
	if enemy.hunt_cell == Grid.INVALID_CELL:
		return false
	if grid.structure_at(enemy.hunt_cell) == null:
		enemy.hunt_cell = Grid.INVALID_CELL
		return false
	if _distance_to_cell(enemy.pos, enemy.hunt_cell) <= enemy.radius + ATTACK_REACH:
		enemy.attacking = true
		enemy.vel = Vector2.ZERO
		if _strike(enemy.hunt_cell, enemy.structure_dps * delta):
			enemy.hunt_cell = Grid.INVALID_CELL
			if enemy.hunt_left > 0:
				enemy.hunt_left -= 1
				if enemy.hunt_left == 0:
					enemy.hunt_radius = 0.0
		else:
			_mark_flow_dirty()
		return true
	var heading := (Vector2(enemy.hunt_cell) + Vector2(0.5, 0.5) - enemy.pos).normalized()
	enemy.vel = enemy.vel.lerp(heading * enemy.speed, minf(1.0, TURN_RATE * delta))
	enemy.pos += enemy.vel * delta
	return true


## The nearest structure of the hunter's kind within its radius that it can
## walk straight at, or INVALID_CELL. A target already chosen is kept while it stays valid.
func _find_prey(enemy: Enemy, cell: Vector2i) -> Vector2i:
	if enemy.hunt_cell != Grid.INVALID_CELL and _is_prey(enemy, enemy.hunt_cell) and _clear_run(enemy.pos, enemy.hunt_cell):
		return enemy.hunt_cell
	var best := Grid.INVALID_CELL
	var best_distance := enemy.hunt_radius
	var span := int(ceil(enemy.hunt_radius))
	for dy in range(-span, span + 1):
		for dx in range(-span, span + 1):
			var other := cell + Vector2i(dx, dy)
			# Any cell of a building will do: a large one is hit where it is nearest.
			if grid.structure_at(other) == null or not _is_prey(enemy, other):
				continue
			var distance := enemy.pos.distance_to(Vector2(other) + Vector2(0.5, 0.5))
			if distance < best_distance and _clear_run(enemy.pos, other):
				best_distance = distance
				best = other
	return best


func _is_prey(enemy: Enemy, cell: Vector2i) -> bool:
	var structure = grid.structure_at(cell)
	if structure == null or not structure.def.get("blocks_path", false):
		return false
	var def: Dictionary = structure.def
	if enemy.hunt_what == "tower":
		# A tower on a wall is out of reach.
		return def.has("attack") and not structure.has("base")
	return def.has("gather") or def.has("housing") or def.get("market", false)


## True when nothing but open ground lies on the straight line to the target cell.
func _clear_run(from: Vector2, target: Vector2i) -> bool:
	var to := Vector2(target) + Vector2(0.5, 0.5)
	var steps := int(ceil(from.distance_to(to) * 3.0))
	for i in range(1, steps):
		var point := from.lerp(to, float(i) / steps)
		var at := Vector2i(floori(point.x), floori(point.y))
		if at != target and not grid.is_open(at) and grid.origin(at) != grid.origin(target):
			return false
	return true


## In the open, enemies spread out beside the line instead of walking on it:
## each drifts toward its own lane, as long as the cell on that side is open
## and still within the lane width.
func _drift_to_lane(enemy: Enemy, shared: GateRoute, cell: Vector2i, heading: Vector2) -> Vector2:
	var have := shared.offset(cell)
	var drift := clampf(enemy.lane * GateRoute.LANE - have, -1.0, 1.0)
	if absf(drift) < 0.05 or not shared.runs_forward(cell):
		return heading
	var sideways := Vector2(-heading.y, heading.x) * signf(drift)
	var side_cell := cell + Vector2i(roundi(sideways.x), roundi(sideways.y))
	if not shared.runs_forward(side_cell) or absf(shared.offset(side_cell, INF)) > GateRoute.LANE:
		return heading
	# The side cell must really be the next lane over: closer to the wanted lane
	# and at the same stretch of the route, not another leg of a hairpin turn.
	var want := enemy.lane * GateRoute.LANE
	if absf(want - shared.offset(side_cell)) >= absf(want - have):
		return heading
	if absi(shared.progress(side_cell) - shared.progress(cell)) > 2:
		return heading
	# And it must head the same way. A side cell that steps back toward this one
	# (a lane ending at a rock or a corner) would trap the enemy between the two.
	if shared.next(side_cell) - side_cell != shared.next(cell) - cell:
		return heading
	return (heading + sideways * absf(drift) * LANE_PULL).normalized()


## Overlapping enemies push each other apart.
func _separate_crowd() -> void:
	if enemies.size() < 2:
		return
	var buckets := {}
	for enemy in enemies:
		enemy.push = Vector2.ZERO
		if enemy.flying:
			continue
		var cell := enemy.occupied_cell()
		if not buckets.has(cell):
			buckets[cell] = []
		buckets[cell].append(enemy)
	for enemy in enemies:
		if enemy.flying:
			continue
		var cell := enemy.occupied_cell()
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				for other: Enemy in buckets.get(cell + Vector2i(dx, dy), []):
					if other == enemy:
						continue
					var apart := enemy.pos - other.pos
					var wanted := (enemy.radius + other.radius) * CROWD_SPACING
					var distance := apart.length()
					if distance >= wanted or _lets_past(enemy, other):
						continue
					if distance < 0.0001:
						apart = Vector2.RIGHT.rotated(enemy.id * 2.4)
						distance = 1.0
					enemy.push += apart / distance * (wanted - distance) * 0.5
	for enemy in enemies:
		enemy.pos += enemy.push.limit_length(enemy.radius)


## Two enemies that want opposite ways can block a narrow passage for good: a
## ram on its way to a wall and a boss walking around it. Once either is stuck
## they no longer push each other and slip past.
func _lets_past(enemy: Enemy, other: Enemy) -> bool:
	if enemy.recover_time <= 0.0 and other.recover_time <= 0.0:
		return false
	return enemy.vel.dot(other.vel) < 0.0


## Pushes an enemy out of rock, water, pits and blocking structures.
func _keep_out_of_walls(enemy: Enemy) -> void:
	# A shoved enemy is moved by _slide alone, which stops it at walls itself.
	if enemy.flying or enemy.knock != Vector2.ZERO:
		return
	var cell := enemy.occupied_cell()
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var other := cell + Vector2i(dx, dy)
			if (dx == 0 and dy == 0) or grid.is_open(other):
				continue
			var nearest := Vector2(clampf(enemy.pos.x, other.x, other.x + 1.0), clampf(enemy.pos.y, other.y, other.y + 1.0))
			var apart := enemy.pos - nearest
			var distance := apart.length()
			if distance < enemy.radius and distance > 0.0001:
				enemy.pos += apart / distance * (enemy.radius - distance)
	if not grid.is_open(enemy.occupied_cell()):
		enemy.pos = enemy.previous_pos


func _distance_to_cell(point: Vector2, cell: Vector2i) -> float:
	var nearest := Vector2(clampf(point.x, cell.x, cell.x + 1.0), clampf(point.y, cell.y, cell.y + 1.0))
	return point.distance_to(nearest)


## Floor traps and ranged structures act on enemies.
##   floor trap: top-level "damage", "burn" { dps, seconds, tar_bonus } and/or "stun";
##               goes off when a walking enemy stands on it (or within "reach" cells);
##               "drop" { max }: that many enemies that are not heavy fall through and die
##   area extras: one_way (only the side with most enemies), push { cells, speed }
##               (shoves all but heavy enemies away; into a pit or water kills)
##   ranged:     "attack" { pattern, range, damage, cooldown } plus optional min_range,
##               splash (radius around the target), area (hits everything in reach),
##               ground_only (cannot hit flyers), pierce (ignores armour),
##               target ("first": closest to the Keep, the default; "strongest": most health left)
func _step_structures(delta: float) -> void:
	if grid.structures.is_empty():
		return
	var by_cell := {}
	for enemy in enemies:
		var at := enemy.occupied_cell()
		if not by_cell.has(at):
			by_cell[at] = []
		by_cell[at].append(enemy)
	for cell: Vector2i in grid.structures:
		var structure: Dictionary = grid.structures[cell]
		var def: Dictionary = structure.def
		var is_trap := def.has("damage") or def.has("burn") or def.has("stun") or def.has("drop")
		if not is_trap and not def.has("attack"):
			continue
		if def.has("crew") and not structure.get("manned", false):
			continue
		var cooldown := float(structure.get("cooldown", 0.0))
		if cooldown > 0.0:
			structure["cooldown"] = cooldown - delta
			continue
		if is_trap:
			var caught: Array[Enemy] = []
			if def.has("reach"):
				caught = _enemies_in(_cover(cell, structure), by_cell, true)
			elif by_cell.has(cell):
				caught = _enemies_in([cell], by_cell, true)
			if caught.is_empty():
				continue
			if def.has("drop"):
				# Trapdoor: whoever steps on it and is not too heavy falls through,
				# until it has taken its fill; only then does it need resetting.
				var room := int(def.drop.get("max", 1)) - int(structure.get("dropped", 0))
				var fell := 0
				for enemy in caught:
					if not enemy.heavy and fell < room:
						_hurt(enemy, enemy.hp, true, structure)
						fell += 1
				if fell > 0:
					trap_triggered.emit(cell)
				structure["dropped"] = int(structure.get("dropped", 0)) + fell
				if fell < room:
					continue
				structure["dropped"] = 0
			# Blades jam in a crowd: only the first few are cut, the rest walks on.
			if def.has("max_hits"):
				caught = caught.slice(0, int(def.max_hits))
			for enemy in caught:
				if def.has("damage"):
					_hurt(enemy, float(def.damage), false, structure)
				if def.has("burn"):
					var burn: Dictionary = def.burn
					var dps := float(burn.get("dps", 0.0)) * (float(burn.get("tar_bonus", 1.0)) if enemy.tar_time > 0.0 else 1.0)
					enemy.burn_dps = maxf(dps, enemy.burn_dps if enemy.burn_time > 0.0 else 0.0)
					enemy.burn_time = float(burn.get("seconds", 1.0))
					enemy.burn_source = structure
				if def.has("stun") and not enemy.stun_immune:
					enemy.stun_time = float(def.stun)
					_touch(enemy, structure)
			structure["cooldown"] = float(def.get("cooldown", 1.0))
			trap_triggered.emit(cell)
			continue
		var attack: Dictionary = def.attack
		var damage := float(attack.get("damage", 0.0))
		var pierce: bool = attack.get("pierce", false)
		var ground_only: bool = attack.get("ground_only", false)
		if attack.get("area", false):
			var victims := _enemies_in(_cover(cell, structure), by_cell, ground_only)
			if attack.get("one_way", false):
				victims = _one_side(cell, victims)
			if victims.is_empty():
				structure["cooldown"] = IDLE_SCAN_SECONDS
				continue
			var flashed := {}
			for enemy in victims:
				_hurt(enemy, damage, pierce, structure)
				var at := enemy.occupied_cell()
				if attack.has("push") and not enemy.heavy:
					# Shoved straight away from the trap; _slide carries it off.
					var away := Vector2((at - cell).sign())
					enemy.knock = away * float(attack.push.get("cells", 1.0))
					enemy.knock_speed = float(attack.push.get("speed", 8.0))
					enemy.knock_source = structure
					_touch(enemy, structure)
				if not flashed.has(at):
					flashed[at] = true
					trap_triggered.emit(at)
			structure["cooldown"] = float(attack.get("cooldown", 1.0))
			area_struck.emit(cell, flashed.keys())
			continue
		var target := _pick_target(cell, structure, by_cell, ground_only)
		if target == null:
			structure["cooldown"] = IDLE_SCAN_SECONDS
			continue
		_hurt(target, damage, pierce, structure)
		var splash := float(attack.get("splash", 0.0))
		if splash > 0.0:
			var centre := target.occupied_cell()
			var span := int(ceil(splash))
			for dy in range(-span, span + 1):
				for dx in range(-span, span + 1):
					for other: Enemy in by_cell.get(centre + Vector2i(dx, dy), []):
						if other != target and other.hp > 0.0 and not (ground_only and other.flying) and other.pos.distance_to(target.pos) <= splash:
							_hurt(other, damage, pierce, structure)
			trap_triggered.emit(centre)
		structure["cooldown"] = float(attack.get("cooldown", 1.0))
		shot_fired.emit(cell, target)


## Of the enemies around a structure, those on the side where most of them stand.
func _one_side(cell: Vector2i, victims: Array[Enemy]) -> Array[Enemy]:
	var sides := {}
	for enemy in victims:
		var side := (enemy.occupied_cell() - cell).sign()
		if not sides.has(side):
			sides[side] = [] as Array[Enemy]
		sides[side].append(enemy)
	var best: Array[Enemy] = []
	for side in sides:
		if sides[side].size() > best.size():
			best = sides[side]
	return best


## Moves a shoved enemy along. A wall or structure stops it; a pit or water
## swallows it, to the credit of the trap that pushed.
func _slide(enemy: Enemy, delta: float) -> void:
	var step := minf(enemy.knock_speed * delta, enemy.knock.length())
	var heading := enemy.knock.normalized()
	var target := enemy.pos + heading * step
	var into := Vector2i(floori(target.x), floori(target.y))
	var terrain := grid.get_terrain(into) if grid.in_bounds(into) else Grid.Terrain.ROCK
	if terrain == Grid.Terrain.PIT or terrain == Grid.Terrain.WATER:
		enemy.pos = target
		enemy.knock = Vector2.ZERO
		_hurt(enemy, enemy.hp, true, enemy.knock_source)
		return
	if not grid.is_open(into):
		enemy.knock = Vector2.ZERO
		return
	enemy.pos = target
	enemy.knock -= heading * step
	if enemy.knock.length() < 0.01:
		enemy.knock = Vector2.ZERO


## Living enemies standing in these cells.
func _enemies_in(cells: Array, by_cell: Dictionary, walkers_only: bool) -> Array[Enemy]:
	var found: Array[Enemy] = []
	for cell in cells:
		for enemy: Enemy in by_cell.get(cell, []):
			if enemy.hp > 0.0 and not (walkers_only and enemy.flying):
				found.append(enemy)
	return found


## Cells the structure reaches, remembered until structures or routes change.
func _cover(cell: Vector2i, structure: Dictionary) -> Array[Vector2i]:
	if structure.get("cover_version", -1) != _cover_version:
		structure["cover"] = _covered(cell, structure.def)
		structure["cover_version"] = _cover_version
	return structure["cover"]


## The living enemy in reach that is closest to the Keep, or for
## "target": "strongest" the one with the most health left.
func _pick_target(cell: Vector2i, structure: Dictionary, by_cell: Dictionary, ground_only: bool) -> Enemy:
	var best: Enemy = null
	var best_distance := INF
	var strongest: bool = structure.def.attack.get("target", "first") == "strongest"
	for covered in _cover(cell, structure):
		if not by_cell.has(covered):
			continue
		for enemy: Enemy in by_cell[covered]:
			if enemy.hp <= 0.0 or (ground_only and enemy.flying):
				continue
			var distance := -enemy.hp if strongest else (enemy.pos.distance_to(Vector2(grid.keep)) if enemy.flying else flow.distance_to_keep(covered))
			if distance < best_distance:
				best_distance = distance
				best = enemy
	return best


func _on_structures_changed() -> void:
	workforce.capacity = housing()
	workforce.sync()
	_cover_version += 1
	# Floor traps and rock-mounted pieces do not change where anyone can walk.
	if grid.blocker_version != _seen_blockers:
		_seen_blockers = grid.blocker_version
		_refresh_flow()


func _on_delivered(resource: String, amount: int) -> void:
	_earn(resource, amount)
	state_changed.emit()


func _rebuild_gate_routes() -> void:
	gate_routes.clear()
	for gate in gates:
		gate_routes.append(GateRoute.new(grid, flow, gate[gate.size() / 2]))


func _mark_flow_dirty() -> void:
	if not _flow_dirty:
		_flow_dirty = true
		_flow_timer = FLOW_REFRESH_SECONDS


## Works for up to `budget_usec` on the pending path recompute, if there is
## one, and puts the new fields in use when they are complete.
func advance_paths(budget_usec: int) -> void:
	var deadline := Time.get_ticks_usec() + budget_usec
	if _job_flow == null:
		if not _paths_wanted:
			return
		# Board changes from here on ask for another round after this one.
		_paths_wanted = false
		_job_flow = FlowField.new(grid, flow.breach_cost_per_hp, false)
		_job_flow.begin_recompute()
		_job_routes = []
	if not _job_flow.continue_recompute(deadline):
		return
	while _job_routes.size() < gates.size():
		if Time.get_ticks_usec() >= deadline:
			return
		var gate: Array = gates[_job_routes.size()]
		_job_routes.append(GateRoute.new(grid, _job_flow, gate[gate.size() / 2]))
	flow = _job_flow
	gate_routes = _job_routes
	_job_flow = null
	_job_routes = []
	_cover_version += 1
	routes_changed.emit()


## True while a path recompute is waiting or under way (async_paths only).
func paths_pending() -> bool:
	return _paths_wanted or _job_flow != null


func _refresh_flow() -> void:
	_flow_dirty = false
	if async_paths:
		_paths_wanted = true
		return
	_cover_version += 1
	flow.recompute()
	_rebuild_gate_routes()
	routes_changed.emit()

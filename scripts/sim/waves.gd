extends RefCounted
## Parses wave lines from level files.
## One wave per line, groups separated by commas:
##   <enemy> x<count> [every <seconds>] [after <seconds>] [gate <number>]
## Without a gate the group is spread over all gates in turn.


## Returns { error, groups }. Each group is { type, count, interval, delay, gate }.
## gate counts from 0; -1 means all gates in turn.
static func parse_line(line: String) -> Dictionary:
	var pattern := RegEx.new()
	pattern.compile("^(\\w+)\\s+x(\\d+)(?:\\s+every\\s+([\\d.]+))?(?:\\s+after\\s+([\\d.]+))?(?:\\s+gate\\s+(\\d+))?$")
	var groups: Array[Dictionary] = []
	for part in line.split(","):
		var text := part.strip_edges()
		var found := pattern.search(text)
		if found == null:
			return {"error": "Cannot read wave group '%s'" % text, "groups": groups}
		groups.append({
			"type": found.get_string(1),
			"count": int(found.get_string(2)),
			"interval": float(found.get_string(3)) if found.get_string(3) != "" else 1.0,
			"delay": float(found.get_string(4)) if found.get_string(4) != "" else 0.0,
			"gate": int(found.get_string(5)) - 1 if found.get_string(5) != "" else -1,
		})
	return {"error": "", "groups": groups}


## Spawn events for one wave, earliest first: [{ time, type, gate }].
static func schedule(groups: Array) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for group in groups:
		for i in int(group.count):
			events.append({"time": float(group.delay) + i * float(group.interval), "type": group.type, "gate": int(group.get("gate", -1)), "order": events.size()})
	events.sort_custom(func(a, b): return a.time < b.time or (a.time == b.time and a.order < b.order))
	return events


## Makes up a wave for endless play, in the same form parse_line returns.
## `number` counts endless waves from 0. Rules (data/endless.json):
##   budget_start, budget_growth   points to spend: start * growth ^ number
##   types { id: { cost, weight } } what a point buys and how likely a type is picked
##   kinds_min, kinds_max          how many different types a wave mixes
##   always                        a type that is in every wave
##   spawn_seconds                 each group arrives spread over about this long
##   boss, boss_every              every so many waves the boss comes too, more each time
## Types missing from `enemy_defs` are left out.
static func generate(number: int, rules: Dictionary, rng: RandomNumberGenerator, enemy_defs: Dictionary) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	var types: Dictionary = rules.get("types", {})
	var pool: Array[String] = []
	for type_id: String in types:
		if enemy_defs.has(type_id) and float(types[type_id].get("cost", 0.0)) > 0.0:
			pool.append(type_id)
	if pool.is_empty():
		return groups
	var chosen: Array[String] = []
	var always: String = rules.get("always", "")
	if pool.has(always):
		chosen.append(always)
	var wanted := mini(rng.randi_range(int(rules.get("kinds_min", 2)), int(rules.get("kinds_max", 4))), pool.size())
	while chosen.size() < wanted:
		# Weighted draw among the types not picked yet.
		var total := 0.0
		for type_id in pool:
			if not chosen.has(type_id):
				total += float(types[type_id].get("weight", 1.0))
		var roll := rng.randf() * total
		for type_id in pool:
			if chosen.has(type_id):
				continue
			roll -= float(types[type_id].get("weight", 1.0))
			if roll <= 0.0:
				chosen.append(type_id)
				break
	var budget := float(rules.get("budget_start", 100.0)) * pow(float(rules.get("budget_growth", 1.0)), number)
	var weight_sum := 0.0
	for type_id in chosen:
		weight_sum += float(types[type_id].get("weight", 1.0))
	var spread := float(rules.get("spawn_seconds", 30.0))
	for i in chosen.size():
		var type_id := chosen[i]
		var share := budget * float(types[type_id].get("weight", 1.0)) / weight_sum
		var count := maxi(int(share / float(types[type_id].cost)), 1)
		groups.append({"type": type_id, "count": count, "interval": snappedf(clampf(spread / count, 0.1, 5.0), 0.05),
				"delay": 0.0 if i == 0 else snappedf(rng.randf_range(3.0, spread * 0.5), 0.5), "gate": -1})
	var boss: String = rules.get("boss", "")
	var every := int(rules.get("boss_every", 0))
	if every > 0 and enemy_defs.has(boss) and (number + 1) % every == 0:
		groups.append({"type": boss, "count": (number + 1) / every, "interval": 8.0, "delay": spread * 0.5, "gate": -1})
	return groups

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

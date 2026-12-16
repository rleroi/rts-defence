extends SceneTree
## Dev tool: sums up a replay log written by scripts/replay_log.gd.
## godot --headless --path . --script tests/replay_report.gd -- [latest|all|/absolute/replay.jsonl]
## "latest" (default) reads the newest file in user://replays, "all" one line per game.

const ReplayLog = preload("res://scripts/replay_log.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var which: String = args[0] if args.size() > 0 else "latest"
	var files: Array[String] = []
	if which == "latest" or which == "all":
		var names := DirAccess.get_files_at(ReplayLog.FOLDER) if DirAccess.dir_exists_absolute(ReplayLog.FOLDER) else PackedStringArray()
		names.sort()
		for file_name in names:
			if file_name.ends_with(".jsonl"):
				files.append("%s/%s" % [ReplayLog.FOLDER, file_name])
		if which == "latest" and not files.is_empty():
			files = [files[files.size() - 1]]
	else:
		files.append(which)
	if files.is_empty():
		print("no replays in %s" % ProjectSettings.globalize_path(ReplayLog.FOLDER))
	for path in files:
		var events := read(path)
		if which == "all":
			print(one_line(path, events))
		else:
			report(path, events)
	quit()


static func read(path: String) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var file := FileAccess.open(path, FileAccess.READ)
	while file != null and not file.eof_reached():
		var line := file.get_line()
		if line.strip_edges() == "":
			continue
		var parsed = JSON.parse_string(line)
		if parsed is Dictionary:
			events.append(parsed)
	return events


static func one_line(path: String, events: Array[Dictionary]) -> String:
	var result := "unfinished"
	var waves := 0
	var keep := 0
	var level := ""
	for event in events:
		match event.kind:
			"start":
				level = event.level
				keep = int(event.keep)
			"wave":
				waves += 1
				keep = int(event.keep)
			"end":
				result = event.result
				keep = int(event.keep)
	return "%s  %-18s %-10s waves beaten %2d  keep %2d  %d actions" % [path.get_file(), level, result, waves, keep, events.size()]


## Prints, per wave, what the player did before and during it and how it went.
static func report(path: String, events: Array[Dictionary]) -> void:
	print(path)
	var actions := {}
	var spent_time := 0.0
	var destroyed := {}
	var calls := ""
	var slow: Array[Dictionary] = []
	for event in events:
		match event.kind:
			"start":
				print("level %s, %d waves, start %s" % [event.level, int(event.waves), str(event.stock)])
			"place", "upgrade", "sell":
				var key := "%s %s" % [event.kind, event.type]
				actions[key] = int(actions.get(key, 0)) + 1
				spent_time = float(event.t)
			"repair", "repair_all", "trade":
				var key: String = event.kind if event.kind != "trade" else "%s %s" % ["buy" if event.buying else "sell", event.resource]
				actions[key] = int(actions.get(key, 0)) + 1
			"call_early":
				calls = "  called %d s early (+%d gold)" % [int(event.seconds_early), int(event.bonus)]
			"destroyed":
				destroyed[event.type] = int(destroyed.get(event.type, 0)) + 1
			"slow":
				slow.append(event)
			"wave", "end":
				var report: Dictionary = event if event.kind == "wave" else event.get("report", {})
				var title := "wave %2d" % int(event.wave) if event.kind == "wave" else "END: %s in wave %d" % [str(event.result).to_upper(), int(event.wave)]
				print("%s  at %4d s%s  kills %d  keep %d (-%d)  routes %s" % [title, int(event.t), calls, int(report.get("kills", 0)),
						int(event.keep), int(report.get("keep_lost", 0)), str(event.routes)])
				if not actions.is_empty():
					print("    did: %s" % _counts(actions))
				if not report.get("leaks", {}).is_empty():
					print("    got through: %s" % _counts(report.leaks))
				if not destroyed.is_empty():
					print("    destroyed: %s" % _counts(destroyed))
				print("    stock %s  workers %d/%d%s%s" % [_counts(event.stock), int(event.workers), int(event.housing),
						"  vacant %d" % int(event.vacant) if int(event.vacant) > 0 else "", "  HUNGRY" if event.hungry else ""])
				if event.kind == "end" or int(event.wave) % 3 == 0:
					print("    built: %s" % _counts(event.built))
					print("    damage dealt: %s" % _counts(event.damage))
				if not slow.is_empty():
					var worst: Dictionary = slow[0]
					for frame: Dictionary in slow:
						if float(frame.frame_ms) > float(worst.frame_ms):
							worst = frame
					print("    SLOW FRAMES: %d noted, worst %d ms (simulation %d ms in %d steps at %dx; %d enemies, %d structures, %d workers; %d draw calls, %d primitives, %d nodes)" % [
							slow.size(), int(worst.frame_ms), int(worst.sim_ms), int(worst.steps), int(worst.speed), int(worst.enemies), int(worst.structures),
							int(worst.workers), int(worst.draws), int(worst.primitives), int(worst.nodes)])
				slow = []
				actions = {}
				destroyed = {}
				calls = ""


static func _counts(counts: Dictionary) -> String:
	var parts: Array[String] = []
	for key in counts:
		parts.append("%s %d" % [key, int(counts[key])])
	return ", ".join(parts)

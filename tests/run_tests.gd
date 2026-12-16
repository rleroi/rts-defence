extends SceneTree
## Headless test runner: godot --headless --path . --script tests/run_tests.gd

const SUITES := [
	"res://tests/test_flow_field.gd",
	"res://tests/test_placement.gd",
	"res://tests/test_waves.gd",
	"res://tests/test_traps.gd",
	"res://tests/test_economy.gd",
	"res://tests/test_content.gd",
	"res://tests/test_levels.gd",
]


func _init() -> void:
	var total := 0
	var failed := 0
	for path in SUITES:
		var script = load(path)
		# A script with a parse error loads but cannot be instantiated.
		if script == null or not script.can_instantiate():
			print("FAIL  %s could not be loaded" % path)
			failed += 1
			total += 1
			continue
		var suite = script.new()
		for method in suite.get_method_list():
			var method_name: String = method.name
			if not method_name.begins_with("test_"):
				continue
			total += 1
			suite.failures.clear()
			suite.finished = false
			suite.call(method_name)
			if not suite.finished:
				suite.failures.append("stopped before done(): script error or missing done() call")
			if suite.failures.is_empty():
				print("ok    %s  %s" % [path.get_file(), method_name])
			else:
				failed += 1
				print("FAIL  %s  %s" % [path.get_file(), method_name])
				for failure in suite.failures:
					print("        %s" % failure)
	print("%d tests, %d failed" % [total, failed])
	quit(1 if failed > 0 else 0)

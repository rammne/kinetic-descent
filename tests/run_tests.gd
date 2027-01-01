extends Node
## Headless runner: godot --headless --path . res://tests/run_tests.tscn -- [suite ...] [shard=0/4]
## With no suite names every suite runs. `shard=i/n` runs every n-th test starting at i, so
## n processes can split the work. Exits non-zero if anything fails.

const SUITES: Dictionary = {
	"combat": "res://tests/test_director_and_combat.gd",
	"overclocks": "res://tests/test_overclocks_and_objectives.gd",
	"determinism": "res://tests/test_determinism.gd",
	"run": "res://tests/test_run_and_score.gd",
}


func _ready() -> void:
	var requested: PackedStringArray = []
	var shard: int = 0
	var shard_count: int = 1
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("shard="):
			var parts: PackedStringArray = arg.trim_prefix("shard=").split("/")
			shard = int(parts[0])
			shard_count = maxi(int(parts[1]), 1)
		else:
			requested.append(arg)
	var seen: int = 0
	var failed: int = 0
	var ran: int = 0
	for suite_name: String in SUITES:
		if not requested.is_empty() and not requested.has(suite_name):
			continue
		var suite := (load(SUITES[suite_name]) as GDScript).new() as TestSuite
		add_child(suite)
		for method: Dictionary in suite.get_method_list():
			var test_name: String = method["name"]
			if not test_name.begins_with("test_"):
				continue
			seen += 1
			if (seen - 1) % shard_count != shard:
				continue
			RunState.start_new_run(12345)
			suite.failures.clear()
			suite.checks = 0
			await suite.call(test_name)
			await suite.cleanup()
			ran += 1
			# A test that aborts on a script error makes no checks, so treat that as a failure too.
			if suite.failures.is_empty() and suite.checks > 0:
				print("  ok    %s.%s (%d)" % [suite_name, test_name, suite.checks])
			else:
				failed += 1
				print("  FAIL  %s.%s" % [suite_name, test_name])
				for message: String in suite.failures:
					print("          ", message)
		suite.queue_free()
	print("RESULT %d tests, %d failed" % [ran, failed])
	get_tree().quit(1 if failed > 0 or ran == 0 else 0)

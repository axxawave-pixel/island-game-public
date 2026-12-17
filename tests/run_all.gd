extends SceneTree
## Runs every tests/test_*.gd. Usage:
##   godot --headless --path <job13 folder> -s res://tests/run_all.gd
## Exit code 0 = all passed.

func _init() -> void:
	var files := []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_base.gd":
			files.append(f)
	files.sort()
	var total := 0
	var failed := 0
	for f in files:
		var scr = load("res://tests/" + f)
		if scr == null or not scr.can_instantiate():
			failed += 1
			total += 1
			print("FAIL  %s does not compile" % f)
			continue
		var t = scr.new()
		var names := []
		for m in t.get_method_list():
			if String(m["name"]).begins_with("test_"):
				names.append(m["name"])
		names.sort()
		for n in names:
			t.setup()
			var before: int = t.failures.size()
			var checks_before: int = t.checks
			t.call(n)
			total += 1
			var bad: Array = t.failures.slice(before)
			if t.checks == checks_before:
				bad.append("no checks ran (script error?)")
			if bad.is_empty():
				print("PASS  %s %s" % [f, n])
			else:
				failed += 1
				print("FAIL  %s %s" % [f, n])
				for b in bad:
					print("        " + str(b))
	print("\n%d tests, %d failed" % [total, failed])
	quit(1 if failed > 0 else 0)

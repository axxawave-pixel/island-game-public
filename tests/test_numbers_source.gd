extends TestBase
## Wave (16 Dec): one file is the truth for jobs 4, 12 and 13. The shared copies in
## shared/data/ win; ours in data/ must match. Fix a difference with tools/sync_numbers.sh.
## In the real Godot game data/ IS the truth, so a missing shared file only prints a note.

const SHARED := ["numbers.json", "input.json"]

func test_numbers_match_shared_truth() -> void:
	for f in SHARED:
		var shared := ProjectSettings.globalize_path("res://").path_join("../shared/data/" + f).simplify_path()
		if not FileAccess.file_exists(shared):
			print("        note: %s not found, nothing to compare" % shared)
			check(true, "no shared file")
			continue
		var a = JSON.parse_string(FileAccess.get_file_as_string(shared))
		var b = JSON.parse_string(FileAccess.get_file_as_string("res://data/" + f))
		check(a == b, "data/%s differs from shared/data/%s: run tools/sync_numbers.sh" % [f, f])

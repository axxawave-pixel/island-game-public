class_name TestBase
extends RefCounted
## Tiny test helper. Each test file extends this; methods named test_* are run by run_all.gd.

var failures: Array = []
var checks := 0
var data: RulesData

func setup() -> void:
	data = RulesData.load_dir("res://data")

func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failures.append(msg)

func near(a: float, b: float, tol: float, msg: String) -> void:
	check(absf(a - b) <= tol * max(1.0, absf(b)), "%s: got %s, want %s" % [msg, a, b])

func golden() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/golden.json"))

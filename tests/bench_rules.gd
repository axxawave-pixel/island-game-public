extends SceneTree
## Micro-benchmark of the per-hit rule calls (not a test). Run:
##   godot --headless --path . -s res://tests/bench_rules.gd
func _init() -> void:
	var d := RulesData.load_dir("res://data")
	var c := CombatRules.new(d)
	var r := OurRandom.seeded(1)
	var t0 := Time.get_ticks_usec()
	var s := 0
	for i in 20000:
		s += c.hit_damage(10, 1.0, 10, true, r.next_float(), r.next_float())
		s += c.damage_taken("standard", 10, 10, 1.0, true)
	var us := Time.get_ticks_usec() - t0
	print("20000 hits + 20000 hits taken: %d us (%.2f us per pair), checksum %d" % [us, float(us) / 20000.0, s])
	quit()

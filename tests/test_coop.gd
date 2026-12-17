extends TestBase
## Co-op health: one more friend always makes a fight faster, never slower.

func _coop() -> CoopRules:
	return CoopRules.new(data, CombatRules.new(data))

func test_matches_numbers_lab() -> void:
	var co := _coop()
	for row in golden()["health"]:
		near(co.health_mult(row["powers"], row["kind"]), float(row["mult"]), 1e-9, "mult %s %s" % [row["powers"], row["kind"]])

func test_plan_table() -> void:
	var co := _coop()
	near(co.health_mult([1, 1, 1, 1], "normal"), 2.0, 1e-9, "4 equal normal")
	near(co.health_mult([1, 1, 1, 1], "boss"), 2.5, 1e-9, "4 equal boss (PLAN table x2.5)")

func test_extra_player_never_slower() -> void:
	# Same check as coop_math.py, for groups of 2-4 (what we promise).
	var co := _coop()
	var steps := [0.1, 0.25, 0.5, 0.75, 1.0]
	for kind in ["normal", "boss"]:
		for k in range(2, 5):
			var combos := [[1.0]]
			for _i in k - 1:
				var next := []
				for c in combos:
					for s in steps:
						next.append(c + [s])
				combos = next
			for full in combos:
				var t := co.health_mult(full, kind) / _sum(full)
				for i in range(1, k):
					var rest: Array = full.duplicate()
					rest.remove_at(i)
					check(t < co.health_mult(rest, kind) / _sum(rest) + 1e-9, "%s %s slower than without player %d" % [kind, full, i])

func _sum(a: Array) -> float:
	var s := 0.0
	for x in a:
		s += x
	return s

func test_health_locked_when_fight_starts() -> void:
	var f := _coop().start_fight("standard", 5, {"a": 1.0})
	var before := f.max_hp
	f.join("b", 1.0)
	check(f.max_hp == before, "late helper is pure help")

func test_boss_loses_share_when_player_leaves() -> void:
	var f := _coop().start_fight("boss", 5, {"a": 1.0, "b": 1.0})
	f.apply_damage(int(f.max_hp / 2))
	var frac := f.hp / f.max_hp
	var old_max := f.max_hp
	f.leave("b")
	check(f.max_hp < old_max, "boss max health drops")
	near(f.hp / f.max_hp, frac, 1e-6, "same share of health left")

func test_boss_timing_same_for_any_group() -> void:
	var co := _coop()
	check(co.boss_group(1)["swapEvery_s"] == co.boss_group(4)["swapEvery_s"], "swap timing")
	check(co.boss_group(4)["helpersPerStage"] > 0 and co.boss_group(1)["helpersPerStage"] == 0, "helpers only for big groups")
	check(co.boss_group(4)["markTargets"] > co.boss_group(1)["markTargets"], "marks hit more players in big groups")

func test_boss_stages_and_helpers() -> void:
	var co := _coop()
	var f := co.start_fight("boss", 6, {"a": 1.0, "b": 1.0, "c": 1.0, "d": 1.0})
	check(f.stage() == 0, "starts at stage 1")
	check(f.helpers_for_new_stage() == co.boss_group(4)["helpersAtStart"], "helpers at the start")
	f.apply_damage(int(f.max_hp * 0.35))
	check(f.stage() == 1, "stage 2 below 66%")
	var hp_before := f.hp
	var n := f.helpers_for_new_stage()
	check(n == co.boss_group(4)["helpersPerStage"] and n > 0, "4 players: helpers join at the new stage, got %d" % n)
	check(f.hp < hp_before, "helpers take their health from the boss")
	check(f.helpers_for_new_stage() == 0, "only once per stage")

func test_solo_get_up_once() -> void:
	var f := _coop().start_fight("boss", 3, {"a": 1.0})
	check(f.try_solo_get_up() and not f.try_solo_get_up(), "one get-up")
	var g := _coop().start_fight("boss", 3, {"a": 1.0, "b": 1.0})
	check(not g.try_solo_get_up(), "friends pick you up instead")

func test_stagger_grows_like_health() -> void:
	var f := _coop().start_fight("boss", 5, {"a": 1.0, "b": 1.0, "c": 1.0, "d": 1.0})
	near(f.stagger_max, f.max_hp / f.base_hp, 1e-9, "stagger x health mult")

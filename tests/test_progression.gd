extends TestBase
## XP and levels match job 3; the XP plan keeps you at island level on maps 1-30.

func test_xp_need_matches_numbers_lab() -> void:
	var p := Progression.new(data)
	for row in golden()["levels"]:
		check(p.xp_need(int(row["L"])) == int(row["xpNeed"]), "xp need L%s" % row["L"])

func test_plan_path_matches_lab_and_stays_on_level() -> void:
	var p := Progression.new(data)
	var mine := p.plan_path()
	var want: Array = golden()["path"]
	check(mine.size() == want.size(), "30 maps")
	for i in want.size():
		near(mine[i]["arrive"], float(want[i]["arriveL"]), 1e-6, "arrive map %d" % (i + 1))
		check(absf(mine[i]["arrive"] - (i + 1)) <= 1.0, "map %d: arrive at level %.1f" % [i + 1, mine[i]["arrive"]])

func test_add_xp_levels_up() -> void:
	var p := Progression.new(data)
	var ch := {"level": 1, "xp": 0}
	check(p.add_xp(ch, 1634) == 0 and ch["level"] == 1, "one short")
	check(p.add_xp(ch, 1) == 1 and ch["level"] == 2 and ch["xp"] == 0, "level 2")
	check(p.add_xp(ch, 2196 + 2657 + 5) == 2 and ch["level"] == 4 and ch["xp"] == 5, "two at once")
	check(p.add_xp(ch, -50) == 0, "no negative XP")

func test_three_rounds_never_behind() -> void:
	# Rounds 1-3 carry all the round XP job 3 planned for a map; rounds 4-5 give none.
	var p := Progression.new(data)
	var planned := data.num("path.presets.ours.rxp") * data.num("path.presets.ours.rounds")
	near(p.round_xp(1) * 3.0, planned, 0.01, "3 rounds = planned round XP")

func test_bosses_every_third_map_from_6() -> void:
	var p := Progression.new(data)
	check(not p.map_has_boss(3) and p.map_has_boss(6) and p.map_has_boss(9) and not p.map_has_boss(7), "boss maps")
	check(p.kill_xp("boss", 6) > p.kill_xp("elite", 6) and p.kill_xp("elite", 1) > p.kill_xp("small", 1), "XP order")

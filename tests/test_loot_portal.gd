extends TestBase
## Loot per person with a most-kills limit; portal rounds for the group.

func test_loot_is_per_person() -> void:
	var l := Loot.new(data)
	var a := {}
	var b := {}
	var out := l.roll_for_group("standard", {"a": {"character": a, "rng": OurRandom.seeded(1)}, "b": {"character": b, "rng": OurRandom.seeded(2)}})
	check(out.has("a") and out.has("b") and out["a"].get("reed_fibre", 0) == 1 and out["b"].get("reed_fibre", 0) == 1, "both get their own")

func test_no_grinding_sure_by() -> void:
	var l := Loot.new(data)
	for seed in 200:
		var ch := {}
		var r := OurRandom.seeded(seed)
		var kills := 0
		var got := false
		while not got:
			kills += 1
			got = l.roll("elite", ch, r).has("trinket_lamp")
		check(kills <= 8, "seed %d took %d kills" % [seed, kills])
		check(not l.roll("elite", ch, r).has("trinket_lamp"), "once-only drop doesn't repeat")

func test_helped() -> void:
	var l := Loot.new(data)
	check(l.helped(5.0, 100.0) and l.helped(-1.0, 10.0) and not l.helped(-1.0, 100.0), "who helped")

func test_portal_three_of_five() -> void:
	var p := PortalRules.new(data)
	var s := p.new_state()
	check(p.set_round(s, 0, ["a"]).is_empty(), "can't set a round you haven't found")
	for i in [0, 3, 4]:
		check(p.find_round(s, i), "found %d" % i)
	check(not p.find_round(s, 3) and not p.find_round(s, 9), "no doubles, no round 9")
	var e1 := p.set_round(s, 3, ["a", "b"])
	check(p.set_round(s, 3, ["a"]).is_empty(), "can't set the same round twice")
	var e2 := p.set_round(s, 0, ["a", "b"])
	var e3 := p.set_round(s, 4, ["a", "b"])
	check(e1["lit"] == 1 and e2["lit"] == 2 and not e2["opened"], "ring lights up")
	check(e3["opened"] and s["open"] and e3["xp_to"] == ["a", "b"], "third opens it, both get XP")
	check(s["set_ids"] == [3, 0, 4], "which rounds are set, in order")
	p.find_round(s, 1)
	var e4 := p.set_round(s, 1, ["a", "b"])
	check(e4["xp_to"].is_empty() and e4["reward"] == "kite_sail_storm" and e4["reward_to"] == ["a", "b"] and s["open"], "round 4: reward, no XP, stays open")
	p.find_round(s, 2)
	var e5 := p.set_round(s, 2, ["a", "b"], {"5": "recipe_blade_1"})
	check(e5["reward"] == "recipe_blade_1" and e5["text"] == "portal_all_five", "island can choose its round 5 reward")

func test_late_friend_still_gets_round_xp() -> void:
	var p := PortalRules.new(data)
	var s := p.new_state()
	for i in 5:
		p.find_round(s, i)
	for i in 3:
		p.set_round(s, i, ["a"])
	check(p.set_round(s, 3, ["a", "c"])["xp_to"] == ["c"], "late friend gets XP for the rounds they help set")
	check(p.set_round(s, 4, ["a", "c"])["xp_to"] == ["c"], "second one too")
	check(int(s["xp_given"]["a"]) == 3, "first player capped at 3")

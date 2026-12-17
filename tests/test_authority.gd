extends TestBase
## Split authority (rule 4): own PC decides own dodges and hits; host decides enemy health.

func _host() -> HitAuthority:
	var c := CombatRules.new(data)
	var h := HitAuthority.new(data, c)
	h.add_fight("e1", CoopRules.new(data, c).start_fight("standard", 3, {"a": 1.0, "b": 1.0}))
	return h

func test_attack_sent_with_start_time() -> void:
	var h := _host()
	var atk := h.make_attack("e1", "standard", 3, ["a"], 10000)
	check(atk["start_ms"] == 10000 + int(data.get_value("authority", "attackLead_ms")), "start time ahead of now")
	check(HitAuthority.ms_until_hit(atk, atk["start_ms"]) == atk["warning_ms"], "full warning on every PC")

func test_dodged_on_your_screen_is_safe() -> void:
	var h := _host()
	var atk := h.make_attack("e1", "standard", 3, ["a", "b"], 0)
	check(h.report_attack_result(atk["attack_id"], "a", true, 3, 1.0, true)["damage"] == 0, "dodge = safe")
	check(h.report_attack_result(atk["attack_id"], "b", false, 3, 1.0, true)["damage"] > 0, "hit = hit")
	check(h.report_attack_result(atk["attack_id"], "a", false, 3, 1.0, true)["result"] == HitAuthority.RESULT_IGNORED, "can't change after")
	check(h.report_attack_result(atk["attack_id"], "zz", false, 3, 1.0, true)["result"] == HitAuthority.RESULT_IGNORED, "not marked")

func test_hit_confirmed_and_dead_is_quiet() -> void:
	var h := _host()
	var f: CoopRules.Fight = h.fights["e1"]
	var big := CombatRules.new(data).max_hit(3, 3, true)
	var t := 0
	var res := {}
	while not f.dead and t < 100000:
		res = h.report_hit({"player_id": "a", "enemy_id": "e1", "damage": big, "distance_m": 2.0, "at_ms": t, "level": 3, "in_group": true}, t)
		check(res["result"] == HitAuthority.RESULT_OK, "real hit accepted")
		t += 500
	check(f.dead and res["killed"], "enemy died")
	var late := h.report_hit({"player_id": "b", "enemy_id": "e1", "damage": 5, "distance_m": 2.0, "at_ms": t, "level": 3, "in_group": true}, t)
	check(late["result"] == HitAuthority.RESULT_IGNORED and late["applied"] == 0, "already dead: nothing odd")

func test_impossible_numbers_thrown_out() -> void:
	var h := _host()
	var ok := {"player_id": "a", "enemy_id": "e1", "damage": 5, "distance_m": 2.0, "at_ms": 1000, "level": 3, "in_group": true}
	var c := ok.duplicate(); c["damage"] = 99999
	check(h.report_hit(c, 1000)["result"] == HitAuthority.RESULT_IMPOSSIBLE, "too much damage")
	c = ok.duplicate(); c["distance_m"] = 500.0
	check(h.report_hit(c, 1000)["result"] == HitAuthority.RESULT_IMPOSSIBLE, "too far")
	c = ok.duplicate(); c["at_ms"] = 60000
	check(h.report_hit(c, 1000)["result"] == HitAuthority.RESULT_IMPOSSIBLE, "clock way off")
	check(h.report_hit(ok, 1000)["result"] == HitAuthority.RESULT_OK, "normal hit")
	c = ok.duplicate(); c["at_ms"] = 1010
	check(h.report_hit(c, 1010)["result"] == HitAuthority.RESULT_IMPOSSIBLE, "faster than any weapon")

func test_enemy_target_picks() -> void:
	var w := float(data.get_value("authority", "targetWander"))
	var counts := {}
	var r := OurRandom.seeded(9)
	for i in 2000:
		var p := HitAuthority.pick_target({"a": 10.0, "b": 2.0, "c": 1.0}, r, w)
		counts[p] = counts.get(p, 0) + 1
	check(counts.get("a", 0) > counts.get("b", 0), "biggest threat chased most")
	check(counts.get("c", 0) > 0, "others chased sometimes")
	check(HitAuthority.pick_target({}, r, w) == "", "nobody there")

func test_host_decides_all_200ms_late_roll() -> void:
	# Same attack, roll pressed 100 ms before the hit, arriving 200 ms later at the host.
	var split := _host()
	var atk := split.make_attack("e1", "standard", 3, ["a"], 0)
	var hit_at: int = atk["start_ms"] + atk["warning_ms"]
	check(split.report_attack_result(atk["attack_id"], "a", true, 3, 1.0, true)["damage"] == 0, "split: your screen saw the roll, safe")
	var host := _host()
	host.mode = "host_decides_all"
	var atk2 := host.make_attack("e1", "standard", 3, ["a", "b"], 0)
	var r := host.host_resolve_attack(atk2["attack_id"], "a", hit_at - 100 + 200, 3, 1.0, true)
	check(not r["dodged"] and r["damage"] > 0, "host mode: the late roll is a hit")
	var on_time := host.host_resolve_attack(atk2["attack_id"], "b", hit_at - 100, 3, 1.0, true)
	check(on_time["dodged"], "host mode: a roll the host got in time is safe")
	check(host.report_attack_result(atk2["attack_id"], "a", true, 3, 1.0, true)["result"] == HitAuthority.RESULT_IGNORED, "host mode ignores PC dodge reports")

func test_host_decides_all_swings() -> void:
	var h := _host()
	h.mode = "host_decides_all"
	var r := OurRandom.seeded(4)
	var f: CoopRules.Fight = h.fights["e1"]
	var before := f.hp
	var miss := h.host_resolve_swing("a", "e1", 3.0, 2.0, 3, 1.0, true, r)
	check(miss["missed"] and f.hp == before, "too far on the host's screen: miss")
	var hit := h.host_resolve_swing("a", "e1", 2.2, 2.0, 3, 1.0, true, r)
	check(not hit["missed"] and hit["applied"] > 0 and f.hp < before, "in reach: host rolls damage")
	var claim := {"player_id": "a", "enemy_id": "e1", "damage": 5, "distance_m": 2.0, "at_ms": 1000, "level": 3, "in_group": true}
	check(h.report_hit(claim, 1000)["result"] == HitAuthority.RESULT_IGNORED, "host mode ignores PC hit claims")

# --- Wave's bugs 1, 2 and 6 --------------------------------------------------

func _host3() -> HitAuthority:
	var c := CombatRules.new(data)
	var h := HitAuthority.new(data, c)
	var co := CoopRules.new(data, c)
	for e in ["e1", "e2", "e3"]:
		h.add_fight(e, co.start_fight("standard", 1, {"a": 1.0}))
	return h

func _claim(enemy: String, attack: String, attack_id: String, part: int, dmg: int, t: int) -> Dictionary:
	return {"player_id": "a", "enemy_id": enemy, "attack": attack, "attack_id": attack_id, "part": part,
		"damage": dmg, "distance_m": 2.0, "at_ms": t, "level": 1, "in_group": false}

func test_one_swing_hits_several_enemies() -> void:
	var h := _host3()
	check(h.report_hit(_claim("e1", "sword_1", "s1", 0, 12, 1000), 1000)["result"] == HitAuthority.RESULT_OK, "swing hits e1")
	check(h.report_hit(_claim("e2", "sword_1", "s1", 0, 12, 1000), 1000)["result"] == HitAuthority.RESULT_OK, "same swing hits e2")
	check(h.report_hit(_claim("e1", "sword_1", "s1", 0, 12, 1001), 1001)["result"] == HitAuthority.RESULT_IMPOSSIBLE, "same swing can't hit e1 twice")
	check(h.report_hit(_claim("e1", "sword_2", "s2", 0, 12, 1010), 1010)["result"] == HitAuthority.RESULT_IMPOSSIBLE, "a new swing on e1 10 ms later is too fast")
	check(h.report_hit(_claim("e3", "sword_2", "s2", 0, 12, 1010), 1010)["result"] == HitAuthority.RESULT_OK, "but on another enemy it's fine")

func test_arrow_fan_lands_all_five() -> void:
	var h := _host3()
	var ok := 0
	for i in 5:
		if h.report_hit(_claim("e1", "hop_back_fan", "f1", i, 8, 2000 + i), 2000 + i)["result"] == HitAuthority.RESULT_OK:
			ok += 1
	check(ok == 5, "all 5 arrows count, got %d" % ok)
	check(h.report_hit(_claim("e1", "hop_back_fan", "f1", 5, 8, 2006), 2006)["result"] == HitAuthority.RESULT_IMPOSSIBLE, "no sixth arrow")
	check(h.report_hit(_claim("e1", "hop_back_fan", "f1", 2, 8, 2007), 2007)["result"] == HitAuthority.RESULT_IMPOSSIBLE, "same arrow twice")

func test_strong_abilities_are_not_thrown_out() -> void:
	var h := _host3()
	var crit3 := roundi(20 * data.num("player.critMult"))
	check(h.report_hit(_claim("e1", "catch", "c1", 0, 36, 1000), 1000)["result"] == HitAuthority.RESULT_OK, "Catch 36 at level 1")
	check(h.report_hit(_claim("e2", "sun_mark", "m1", 0, 34, 1000), 1000)["result"] == HitAuthority.RESULT_OK, "Sun mark 34 at level 1")
	check(h.report_hit(_claim("e3", "sword_3", "s3", 0, crit3, 1000), 1000)["result"] == HitAuthority.RESULT_OK, "critical third sword hit %d" % crit3)
	var c := CombatRules.new(data)
	check(c.max_hit_for("catch", 1, 1, false) > c.max_hit(1, 1, false), "strong attack gets more room")
	check(h.report_hit(_claim("e1", "sword_1", "s9", 0, 36, 3000), 3000)["result"] == HitAuthority.RESULT_IMPOSSIBLE, "36 from a first sword hit is still impossible")
	check(h.report_hit(_claim("e2", "made_up", "x1", 0, 5, 3000), 3000)["result"] == HitAuthority.RESULT_IMPOSSIBLE, "unknown attack thrown out")

func test_attacks_match_job4() -> void:
	var path := ProjectSettings.globalize_path("res://").path_join("../job4/data/classes.json").simplify_path()
	if not FileAccess.file_exists(path):
		print("        note: %s not found, nothing to compare" % path)
		check(true, "no job 4 file")
		return
	var j: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var want := {
		"sword_1": j["blade"]["combo"][0]["dmg"], "sword_2": j["blade"]["combo"][1]["dmg"], "sword_3": j["blade"]["combo"][2]["dmg"],
		"charge": j["blade"]["abilities"][0]["dmg"], "catch": j["blade"]["abilities"][1]["dmg"],
		"bow_shot": j["bow"]["shot"]["maxDmg"], "pin": j["bow"]["abilities"][0]["dmg"], "hop_back_fan": j["bow"]["abilities"][1]["dmg"],
		"spark_bolt": j["spark"]["bolt"]["dmg"], "sun_mark": j["spark"]["abilities"][0]["dmg"], "mirage_pop": j["spark"]["abilities"][1]["popDmg"]}
	for k in want:
		check(int(data.get_value("attacks", k)["dmg1"]) == int(want[k]), "%s: ours %s, job 4 %s" % [k, data.get_value("attacks", k)["dmg1"], want[k]])
	check(int(data.get_value("attacks", "hop_back_fan")["parts"]) == int(j["bow"]["abilities"][1]["arrows"]), "fan arrows match")

func test_old_attacks_are_forgotten() -> void:
	var h := _host()
	var t := 0
	for i in 2000:   # an evening of attacks, one every 2 s
		h.make_attack("e1", "standard", 3, ["a"], t)
		t += 2000
	check(h.attacks.size() < 10, "only recent attacks kept, have %d" % h.attacks.size())
	var old := h.make_attack("e1", "standard", 3, ["a"], t)
	h.make_attack("e1", "standard", 3, ["a"], t + 60000)
	check(not h.attacks.has(old["attack_id"]), "an old attack is gone")
	check(h.report_attack_result(old["attack_id"], "a", false, 3, 1.0, true)["result"] == HitAuthority.RESULT_IGNORED, "late report on it is ignored")

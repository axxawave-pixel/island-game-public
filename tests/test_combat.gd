extends TestBase
## Damage and health match job 3's numbers lab.

func test_matches_numbers_lab() -> void:
	var c := CombatRules.new(data)
	for row in golden()["levels"]:
		var L := int(row["L"])
		check(c.section(L) == int(row["section"]), "section L%d" % L)
		near(c.player_hit(L), float(row["hit"]), 1e-9, "hit L%d" % L)
		near(c.player_hp(L), float(row["hp"]), 1e-9, "hp L%d" % L)

func test_level_30_enemy_health() -> void:
	# Wave asked: 1,350 or 1,731? The formula gives 1,731 (job 3 confirmed).
	near(CombatRules.new(data).enemy_hp("standard", 30), 1731.0, 0.001, "level 30 normal enemy")

func test_fair_weapon_kills_in_4_to_6_hits() -> void:
	var c := CombatRules.new(data)
	for L in range(1, 31):
		var hits := c.enemy_hp("standard", L) / c.player_hit(L)
		check(hits >= data.num("gear.tooStrongHits") and hits <= 6.0, "hits to kill at L%d = %.2f" % [L, hits])

func test_hits_never_beat_max_hit() -> void:
	var c := CombatRules.new(data)
	var r := OurRandom.seeded(3)
	for L in [1, 10, 30]:
		for i in 300:
			var d := c.hit_damage(L, 1.2, L - 2, true, r.next_float(), r.next_float())
			check(d >= 1 and d <= c.max_hit(L, L - 2, true), "hit %d at L%d" % [d, L])

func test_level_gap_clamped() -> void:
	var c := CombatRules.new(data)
	check(c.diff_dealt(30, 1) == 1.6 and c.diff_dealt(1, 30) == 0.4, "dealt clamp")
	check(c.diff_taken(1, 30) == 2.5 and c.diff_taken(30, 1) == 0.5, "taken clamp")
	check(c.eff_level(20, 5, true) == 7 and c.eff_level(20, 5, false) == 20, "level sync")

func test_boss_armour_floor() -> void:
	var c := CombatRules.new(data)
	check(c.damage_taken("boss", 10, 10, 0.2, false) == c.damage_taken("boss", 10, 10, 0.6, false), "weak friend floored at 60%")
	check(c.damage_taken("standard", 10, 10, 0.2, false) > c.damage_taken("standard", 10, 10, 0.6, false), "no floor outside bosses")

func test_third_upgrade_changes_play() -> void:
	var c := CombatRules.new(data)
	check(c.upgrade_changes_play(3) and c.upgrade_changes_play(6) and not c.upgrade_changes_play(4), "third map of each section")
	check(c.gear_at("weapon", 2) > c.gear_at("weapon", 1), "small upgrade every map")

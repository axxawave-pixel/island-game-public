class_name CombatRules
extends RefCounted
## Damage, health and level maths. Same formulas as job 3's numbers lab (src/sim.js),
## checked against it by tests/test_combat.gd. Every number comes from numbers.json.

var data: RulesData

func _init(d: RulesData) -> void:
	data = d

# --- gear steps --------------------------------------------------------------

func section(level: int) -> int:
	return max(1, ceili(float(level) / data.num("gear.levelsPerSection")))

## Step value for section t of list "weapon" or "armour"; past the list, x afterLast per section.
func tier_val(list: String, t: int) -> float:
	var a: Array = data.arr("gear." + list)
	if t <= a.size():
		return float(a[t - 1])
	return float(a[-1]) * pow(data.num("gear.afterLast"), t - a.size())

## A fair set at this level: the section's step, grown a little on every map of the section.
func gear_at(list: String, level: int) -> float:
	var t := section(level)
	var k := data.numi("gear.levelsPerSection")
	var i := (level - 1) % k
	return tier_val(list, t) * pow(tier_val(list, t + 1) / tier_val(list, t), float(i) / k)

## Wave: the third upgrade of each section also changes how the weapon plays.
func upgrade_changes_play(level: int) -> bool:
	var k := data.numi("gear.levelsPerSection")
	return ((level - 1) % k) + 1 == data.numi("gear.playChangeMap")

# --- player ------------------------------------------------------------------

func player_hit(level: int) -> float:
	return data.num("player.hitBase") * pow(data.num("player.hitGrowth"), level - 1) * gear_at("weapon", level)

## gear_frac: 1.0 = a fair set for the level. Armour counts by its square root.
func player_hp(level: int, gear_frac: float = 1.0) -> float:
	return (data.num("player.hpBase") + data.num("player.hpPerLevel") * (level - 1)) * gear_at("armour", level) * sqrt(gear_frac)

func potion_heal(level: int, gear_frac: float = 1.0) -> float:
	return data.num("player.potionHeal") * player_hp(level, gear_frac) / player_hp(1, 1.0)

## Level sync: in a group, a player far above the island fights at enemy level + syncAbove.
func eff_level(player_level: int, enemy_level: int, in_group: bool) -> int:
	if not in_group:
		return player_level
	return min(player_level, enemy_level + data.numi("scale.syncAbove"))

func diff_dealt(pl: int, el: int) -> float:
	return clampf(1.0 + data.num("scale.diffDealt") * (pl - el), 0.4, 1.6)

func diff_taken(pl: int, el: int) -> float:
	return clampf(1.0 + data.num("scale.diffTaken") * (el - pl), 0.5, 2.5)

## Power used by the co-op health rule.
func power(level: int, gear_frac: float, enemy_level: int, in_group: bool) -> float:
	var l := eff_level(level, enemy_level, in_group)
	return gear_frac * player_hit(l) * diff_dealt(l, enemy_level)

# --- enemies -----------------------------------------------------------------

func enemy_hp(kind: String, level: int) -> float:
	return float(data.get_value("numbers", "enemy.%s.hp" % kind)) * pow(data.num("scale.enemyHp"), level - 1)

func enemy_dmg(kind: String, level: int) -> float:
	return float(data.get_value("numbers", "enemy.%s.dmg" % kind)) * pow(data.num("scale.enemyDmg"), level - 1)

# --- one hit -----------------------------------------------------------------

## Damage a player's hit does. Rolls come from the attacker's own PC (it decides its own
## hits); the host only checks the number is possible (see HitAuthority).
## crit_roll and spread_roll are 0..1 from OurRandom.
func hit_damage(level: int, gear_frac: float, enemy_level: int, in_group: bool, crit_roll: float, spread_roll: float) -> int:
	var l := eff_level(level, enemy_level, in_group)
	var dmg := player_hit(l) * gear_frac * diff_dealt(l, enemy_level)
	if crit_roll < data.num("player.critChance"):
		dmg *= data.num("player.critMult")
	dmg *= 0.8 + 0.4 * spread_roll
	return max(1, roundi(dmg))

## Biggest number a fair hit could ever show (crit, top spread, full gear x1.2). Used to throw out impossible claims.
func max_hit(level: int, enemy_level: int, in_group: bool) -> int:
	var l := eff_level(level, enemy_level, in_group)
	return ceili(player_hit(l) * 1.2 * diff_dealt(l, enemy_level) * data.num("player.critMult") * 1.2)

## Biggest number a fair hit with this attack could ever show (data/attacks.json):
## the attack's own damage, grown like a normal hit, with crit, top spread and full gear.
func max_hit_for(attack: String, level: int, enemy_level: int, in_group: bool) -> int:
	var a = data.get_value("attacks", attack)
	if not (a is Dictionary):
		return 0
	var mult := float(a["dmg1"]) / data.num("player.hitBase")
	return ceili(max_hit(level, enemy_level, in_group) * mult)

## Damage an enemy attack does to a player. Armour fraction is floored for bosses
## (boss.defFloor) so a weak friend is not knocked down all fight.
func damage_taken(kind: String, enemy_level: int, player_level: int, gear_frac: float, in_group: bool, mark_mult: float = 1.0) -> int:
	var l := eff_level(player_level, enemy_level, in_group)
	var arm := gear_frac
	if kind == "boss":
		arm = max(arm, data.num("boss.defFloor"))
	var dmg := enemy_dmg(kind, enemy_level) * diff_taken(l, enemy_level) / sqrt(max(arm, 0.01)) * mark_mult
	return max(1, roundi(dmg))

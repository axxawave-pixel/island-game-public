class_name CoopRules
extends RefCounted
## Co-op health and the group rules for bosses (PLAN.md, coop_math.py, Wave 15 Dec 9:26 PM).
## One more friend always makes a fight faster, never slower. Host-side only.

var data: RulesData
var combat: CombatRules

func _init(d: RulesData, c: CombatRules) -> void:
	data = d
	combat = c

## Health multiplier. powers: one value per player in the fight. The strongest counts fully,
## each extra player adds their share x (their power / strongest power).
func health_mult(powers: Array, kind: String) -> float:
	if powers.size() < 2:
		return 1.0
	var add: Array = data.arr("coop.boss" if kind == "boss" else "coop.normal")
	var p := powers.duplicate()
	p.sort()
	p.reverse()
	var top: float = p[0]
	var h := 1.0
	for i in range(1, p.size()):
		var share: float = add[min(i - 1, add.size() - 1)]
		h += share * (float(p[i]) / top if top > 0.0 else 0.0)
	return h

## Boss pressure by group size, from numbers.json bossGroup (tuned in job 4). Timing and
## warnings never change with group size, only these (Wave). n = players 1..4+.
func boss_group(n: int) -> Dictionary:
	var gi: int = clampi(n, 1, 4) - 1
	var g: Dictionary = data.get_value("numbers", "bossGroup")
	return {
		"markEvery": int(g["markEvery"][gi]),
		"markTargets": int(g["markTargets"][gi]),
		"markArea": float(g["markArea"][gi]),
		"markDamage": float(g["markDamage"][gi]),
		"helpersAtStart": int(g["helpersAtStart"][gi]),
		"helpersPerStage": int(g["helpersPerStage"][gi]),
		"swapEvery_s": data.num("boss.swapEvery"),
	}

## Health of one boss helper (bossGroup.helpers: kind and health multiplier).
func helper_hp(level: int) -> float:
	var h: Dictionary = data.get_value("numbers", "bossGroup.helpers")
	return combat.enemy_hp(String(h["kind"]), level) * float(h["health"])

## Stage index 0,1,2 from the boss's health fraction (new stage at 66% and 33%).
func boss_stage(hp_frac: float) -> int:
	var stages: Array = data.arr("boss.stages")
	var s := 0
	for i in range(1, stages.size()):
		if hp_frac <= float(stages[i]):
			s = i
	return s


## One fight's health, kept by the host. Health is set when the fight starts and never goes up:
## whoever walks up later is pure help. If a player leaves a boss fight, the boss loses that share.
class Fight:
	extends RefCounted
	var coop: CoopRules
	var kind: String
	var level: int
	var base_hp: float
	var powers: Dictionary = {}   # player_id -> power at fight start
	var max_hp: float
	var hp: float
	var stagger_max: float
	var solo_getups_left: int = 0
	var dead := false

	func _init(c: CoopRules, enemy_kind: String, enemy_level: int, players: Dictionary) -> void:
		coop = c
		kind = enemy_kind
		level = enemy_level
		base_hp = c.combat.enemy_hp(kind, level)
		powers = players.duplicate()
		max_hp = base_hp * c.health_mult(powers.values(), kind)
		hp = max_hp
		# Stagger grows the same way as health, so four players can't freeze a boss forever.
		stagger_max = max_hp / base_hp
		if kind == "boss" and players.size() == 1:
			solo_getups_left = c.data.numi("boss.soloGetUp")

	func join(_player_id: String, _power: float) -> void:
		pass  # on purpose: health never goes up after the fight starts

	func leave(player_id: String) -> void:
		if kind != "boss" or not powers.has(player_id) or powers.size() < 2:
			powers.erase(player_id)
			return
		var frac := hp / max_hp
		powers.erase(player_id)
		max_hp = base_hp * coop.health_mult(powers.values(), kind)
		hp = max_hp * frac
		stagger_max = max_hp / base_hp

	## Returns damage actually applied (0 if already dead).
	func apply_damage(amount: int) -> int:
		if dead:
			return 0
		var done: float = min(float(amount), hp)
		hp -= done
		if hp <= 0.0:
			hp = 0.0
			dead = true
		return int(done)

	func stage() -> int:
		return coop.boss_stage(hp / max_hp)

	var _seen_stage := -1
	## Call when the fight starts and after damage. Returns how many helpers join now:
	## helpersAtStart at the start, helpersPerStage at each new stage (bigger groups only).
	## Helpers take their health from the boss, so they add danger, not work.
	func helpers_for_new_stage() -> int:
		if kind != "boss":
			return 0
		var s := stage()
		if s <= _seen_stage:
			return 0
		var g := coop.boss_group(powers.size())
		var n: int = g["helpersAtStart"] if _seen_stage < 0 else g["helpersPerStage"]
		_seen_stage = s
		hp = max(1.0, hp - coop.helper_hp(level) * n)
		return n

	## Alone in a boss fight you get back up once (friends pick you up in co-op).
	func try_solo_get_up() -> bool:
		if solo_getups_left > 0:
			solo_getups_left -= 1
			return true
		return false

func start_fight(kind: String, enemy_level: int, players: Dictionary) -> Fight:
	return Fight.new(self, kind, enemy_level, players)

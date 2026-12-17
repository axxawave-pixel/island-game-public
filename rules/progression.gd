class_name Progression
extends RefCounted
## XP and levels (job 3 RULES.md steps 14-15). XP is per person. Levels 1-30 now, no cap in code.

var data: RulesData

func _init(d: RulesData) -> void:
	data = d

## XP needed to go from level L to L+1.
func xp_need(level: int) -> int:
	var notes: Array = data.arr("path.xpNeedNotes")
	if level <= notes.size():
		return int(notes[level - 1])
	return roundi(float(notes[-1]) * pow(data.num("path.xpGrowth"), level - notes.size()) / 10.0) * 10

## Rewards grow per map (path.presets.ours.xg). Map 1 = x1.
func reward_mult(map_index: int) -> float:
	return pow(data.num("path.presets.ours.xg"), map_index - 1)

## XP for a kill: the enemy's own XP in numbers.json (fitted to the balanced path), grown per map.
func kill_xp(kind: String, map_index: int) -> int:
	return max(1, roundi(float(data.get_value("numbers", "enemy.%s.xp" % kind)) * reward_mult(map_index)))

## XP for one of rounds 1-3. Job 3 planned rxp x rounds per map; the same total now comes
## from the xpRounds rounds that give XP, so setting only 3 never leaves you behind.
func round_xp(map_index: int) -> int:
	var per_map := data.num("path.presets.ours.rxp") * data.num("path.presets.ours.rounds")
	return roundi(per_map / float(data.get_value("portal", "xpRounds")) * reward_mult(map_index))

## Adds XP to a character dict {level, xp}. Returns how many levels were gained.
func add_xp(ch: Dictionary, amount: int) -> int:
	var gained := 0
	ch["xp"] = int(ch.get("xp", 0)) + max(0, amount)
	while ch["xp"] >= xp_need(ch["level"]):
		ch["xp"] -= xp_need(ch["level"])
		ch["level"] += 1
		gained += 1
	return gained

## True on maps that end in a boss (every third map from path.bossFrom).
func map_has_boss(map_index: int) -> bool:
	return map_index >= data.numi("path.bossFrom") and map_index % 3 == 0

## Planning check: the level you arrive at on each map if you do the map's worthwhile things
## (path.presets.ours). Same as job 3's path(). Returns [{map, arrive, leave}].
func plan_path() -> Array:
	var p: Dictionary = data.get_value("numbers", "path.presets.ours")
	var mins: Array = p["mins"]
	var out := []
	var ch := {"level": 1, "xp": 0}
	for m in range(1, mins.size() + 1):
		var arrive: float = ch["level"] + float(ch["xp"]) / xp_need(ch["level"])
		var g: float = pow(float(p["xg"]), m - 1)
		var kills := roundi(float(p["kpm"]) * float(mins[m - 1]))
		var gained := kills * float(p["kxp"]) * g + float(p["rounds"]) * float(p["rxp"]) * g + float(p["oxp"]) * float(mins[m - 1]) * g
		if map_has_boss(m):
			gained += float(data.get_value("numbers", "enemy.boss.xp")) * g
		# kept as a float like job 3, so the plan matches the lab exactly
		ch["xp"] = float(ch["xp"]) + gained
		while ch["xp"] >= xp_need(ch["level"]):
			ch["xp"] -= xp_need(ch["level"])
			ch["level"] += 1
		out.append({"map": m, "arrive": arrive, "leave": ch["level"] + float(ch["xp"]) / xp_need(ch["level"])})
	return out

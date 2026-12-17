class_name Loot
extends RefCounted
## Loot is per person. The host rolls once for each player who helped, using that player's
## own counters, so nobody fights over drops. No grinding for random drops: every "maybe"
## drop has sureBy, the most kills it can ever take (counter is saved with the character).

var data: RulesData

func _init(d: RulesData) -> void:
	data = d

## Did this player help? hit_ago_s: seconds since their last hit (-1 = never); dist_m: distance at the kill.
func helped(hit_ago_s: float, dist_m: float) -> bool:
	if hit_ago_s >= 0.0 and hit_ago_s <= float(data.get_value("loot", "helpedWithin_s")):
		return true
	return dist_m <= float(data.get_value("loot", "helpedRange_m"))

## character: the player's character dict; uses/creates character["lootCounters"] and ["lootOnce"].
## Returns {item_id: count}.
func roll(kind: String, character: Dictionary, rng: OurRandom) -> Dictionary:
	var table: Dictionary = data.files["loot"]["tables"].get(kind, {})
	var out := {}
	var always: Dictionary = table.get("always", {})
	for id in always:
		var c: Array = always[id]
		out[id] = out.get(id, 0) + rng.int_range(int(c[0]), int(c[1]))
	var counters: Dictionary = character.get_or_add("lootCounters", {})
	var once: Array = character.get_or_add("lootOnce", [])
	for m in table.get("maybe", []):
		var id: String = m["id"]
		if m.get("once", false) and once.has(id):
			continue
		var key := kind + ":" + id
		var misses: int = int(counters.get(key, 0))
		var got := rng.chance(float(m["chance"])) or misses + 1 >= int(m["sureBy"])
		if got:
			out[id] = out.get(id, 0) + rng.int_range(int(m["count"][0]), int(m["count"][1]))
			counters[key] = 0
			if m.get("once", false):
				once.append(id)
		else:
			counters[key] = misses + 1
	return out

## Host: one roll per helper. helpers: player_id -> {"character": dict, "rng": OurRandom}.
func roll_for_group(kind: String, helpers: Dictionary) -> Dictionary:
	var out := {}
	var ids := helpers.keys()
	ids.sort()
	for pid in ids:
		out[pid] = roll(kind, helpers[pid]["character"], helpers[pid]["rng"])
	return out

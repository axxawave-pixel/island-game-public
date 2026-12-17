class_name Crafting
extends RefCounted
## Crafting at a station. Uses your bag first, then chests within chestReach_m of the station.
## All or nothing: if anything is missing or the result won't fit, nothing is taken.
## In co-op the host runs this, because chests and blocks are the host's.

var data: RulesData

func _init(d: RulesData) -> void:
	data = d

func recipe(id: String) -> Dictionary:
	return data.files["recipes"]["recipes"].get(id, {})

## chests: Array of {"bag": Bag, "pos": Vector3}. Returns the chests in reach of station_pos.
func chests_in_reach(chests: Array, station_pos: Vector3) -> Array:
	var reach := float(data.get_value("recipes", "chestReach_m"))
	var out := []
	for c in chests:
		if (c["pos"] as Vector3).distance_to(station_pos) <= reach:
			out.append(c["bag"])
	return out

## Checks without changing anything. Returns {"ok": bool, "reason": text key, "args": {}}.
func check(recipe_id: String, bag: Bag, station_id: String, station_pos: Vector3, chests: Array, level: int) -> Dictionary:
	var r := recipe(recipe_id)
	if r.is_empty():
		return {"ok": false, "reason": "craft_unknown", "args": {}}
	if r["station"] != station_id:
		return {"ok": false, "reason": "craft_no_station", "args": {"station": r["station"]}}
	if level < int(r.get("minLevel", 1)):
		return {"ok": false, "reason": "craft_level", "args": {"n": int(r["minLevel"])}}
	var near := chests_in_reach(chests, station_pos)
	for id in r["needs"]:
		var have := bag.count(id)
		for c in near:
			have += c.count(id)
		var need := int(r["needs"][id])
		if have < need:
			return {"ok": false, "reason": "craft_missing", "args": {"n": need - have, "item": id}}
	# Will the result fit once the bag's share of the inputs is gone? Try it on a copy.
	var test := Bag.from_dict(data, bag.to_dict())
	for id in r["needs"]:
		test.remove(id, int(r["needs"][id]))
	for id in r["makes"]:
		if test.add(id, int(r["makes"][id])) > 0:
			return {"ok": false, "reason": "craft_bag_full", "args": {}}
	return {"ok": true, "reason": "", "args": {}}

func craft(recipe_id: String, bag: Bag, station_id: String, station_pos: Vector3, chests: Array, level: int) -> Dictionary:
	var res := check(recipe_id, bag, station_id, station_pos, chests, level)
	if not res["ok"]:
		return res
	var r := recipe(recipe_id)
	var near := chests_in_reach(chests, station_pos)
	for id in r["needs"]:
		var left := int(r["needs"][id]) - bag.remove(id, int(r["needs"][id]))
		for c in near:
			if left <= 0:
				break
			left -= c.remove(id, left)
	for id in r["makes"]:
		bag.add(id, int(r["makes"][id]))
	return res

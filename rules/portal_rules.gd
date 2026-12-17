class_name PortalRules
extends RefCounted
## Portal rounds (PLAN.md). Each island hides 5 rounds; any 3 open the ring.
## Rounds and opened portals count for the whole group (host decides). XP goes to each player,
## but only for rounds 1-3; rounds 4 and 5 give a special reward instead (Wave, 16 Dec).

var data: RulesData

func _init(d: RulesData) -> void:
	data = d

## A fresh portal state for one island. Saved in the world save.
## set_ids: which rounds are in the ring, in order. xp_given: player_id -> round XP rewards had here.
func new_state() -> Dictionary:
	return {"found": [], "set_ids": [], "open": false, "xp_given": {}}

## A player picks up round round_id (0..4). Counts for the group. Returns false if already found.
func find_round(state: Dictionary, round_id: int) -> bool:
	if round_id < 0 or round_id >= data.get_value("portal", "roundsPerIsland") or state["found"].has(round_id):
		return false
	state["found"].append(round_id)
	return true

## Someone sets found round round_id in the ring. helpers: player ids in the group there now.
## Returns {} if it can't be set, otherwise events for drawing, sound and rewards:
## {"lit": 1..3 thirds lit, "opened": bool, "xp_to": [ids], "reward": id or "", "reward_to": [ids], "text": key}.
## Round XP goes to each helper for the first xpRounds rounds THEY help set on this island, so a
## friend who arrives late still gets 3 rounds of XP from the rounds left. Rounds 4 and 5 of the
## ring give a special reward to everyone there.
## island_rewards: optional {"4": id, "5": id} overriding portal.json extraRewards.
func set_round(state: Dictionary, round_id: int, helpers: Array, island_rewards: Dictionary = {}) -> Dictionary:
	var need := int(data.get_value("portal", "roundsToOpen"))
	var total := int(data.get_value("portal", "roundsPerIsland"))
	var set_ids: Array = state["set_ids"]
	if not state["found"].has(round_id) or set_ids.has(round_id) or set_ids.size() >= total:
		return {}
	set_ids.append(round_id)
	var n := set_ids.size()
	var xp_rounds := int(data.get_value("portal", "xpRounds"))
	var xp_to := []
	var given: Dictionary = state["xp_given"]
	var ids := helpers.duplicate()
	ids.sort()
	for pid in ids:
		if int(given.get(pid, 0)) < xp_rounds:
			given[pid] = int(given.get(pid, 0)) + 1
			xp_to.append(pid)
	var rewards: Dictionary = (data.get_value("portal", "extraRewards") as Dictionary).duplicate()
	rewards.merge(island_rewards, true)
	var reward: String = rewards.get(str(n), "")
	var ev := {"lit": min(n, need), "opened": false, "xp_to": xp_to, "reward": reward,
		"reward_to": ids if reward != "" else [], "text": "portal_round_set"}
	if n == need and not state["open"]:
		state["open"] = true   # open once, open for good, both ways
		ev["opened"] = true
		ev["text"] = "portal_open"
	if n == total:
		ev["text"] = "portal_all_five"
	return ev

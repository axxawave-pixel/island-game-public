class_name PlayerLife
extends RefCounted
## Player health in co-op (Wave, 16 Dec 2026).
## - Own PC keeps its own health (OwnHealth). It tells the host after every change with a
##   growing number (seq), so the host and every other PC show the same hearts.
## - Your own PC says when you go down.
## - The host (GroupLife) handles who is picking you up, whether everyone is down, and
##   dropped internet while down.
## - Heals and pick-ups from a friend are events with an id. The host keeps each one until
##   the player's PC confirms it, sends it again every life.resend_ms, and the PC applies
##   each id once. So none is lost and none counts twice.
## - GroupLife.mode = "host_decides_all" keeps health on the host instead, for job 6 to compare.

const SPLIT := "split"
const HOST_ALL := "host_decides_all"

## Runs on the player's own PC.
class OwnHealth:
	extends RefCounted
	var player_id: String
	var hp: float
	var max_hp: float
	var down := false
	var seq := 0
	var applied: Dictionary = {}   # event ids already applied

	func _init(id: String, max_health: float) -> void:
		player_id = id
		max_hp = max_health
		hp = max_health

	func report() -> Dictionary:
		return {"player_id": player_id, "hp": hp, "max_hp": max_hp, "down": down, "seq": seq}

	## A hit landed on your own screen. Returns the report for the host.
	func take_hit(damage: int) -> Dictionary:
		if not down:
			hp = maxf(0.0, hp - damage)
			if hp <= 0.0:
				down = true   # your PC decides you are down
			seq += 1
		return report()

	## Your own potion.
	func heal_self(amount: float) -> Dictionary:
		if not down:
			hp = minf(max_hp, hp + amount)
			seq += 1
		return report()

	## A heal or pick-up from a friend, sent by the host. Always answers with a confirm,
	## even for an id already applied (the first confirm may have been lost).
	func apply_event(ev: Dictionary) -> Dictionary:
		var id := String(ev["event_id"])
		if not applied.has(id):
			applied[id] = true
			if ev["kind"] == "revive" and down:
				down = false
				hp = minf(max_hp, float(ev["amount"]))
				seq += 1
			elif ev["kind"] == "heal" and not down:
				hp = minf(max_hp, hp + float(ev["amount"]))
				seq += 1
			elif ev["kind"] == "heal" and down:
				# Arrived before the pick-up it was meant to follow. Don't confirm it:
				# the host sends it again, and it counts once you're back up.
				applied.erase(id)
				return {"ack": "", "report": report()}
			# a pick-up when already up does nothing
		return {"ack": id, "report": report()}

## Runs on the host.
class GroupLife:
	extends RefCounted
	var data: RulesData
	var mode := SPLIT
	var players: Dictionary = {}    # id -> {hp, max_hp, down, seq, connected, dropped_ms, left}
	var pickups: Dictionary = {}    # target id -> {reviver, start_ms}
	var pending: Dictionary = {}    # event id -> {event, sent_ms}
	var _next_event := 1
	var session_tag: String

	## session_tag makes event ids unique across fights and hosts: give the host's player id
	## plus something new each time (the default adds the clock and a random number).
	func _init(d: RulesData, tag: String = "") -> void:
		data = d
		if tag == "":
			tag = "%d-%08x" % [int(Time.get_unix_time_from_system() * 1000.0), randi()]
		session_tag = tag

	func add_player(id: String, max_hp: float) -> void:
		players[id] = {"hp": max_hp, "max_hp": max_hp, "down": false, "seq": 0,
			"connected": true, "dropped_ms": -1, "left": false}

	## Hearts everyone sees: the host passes this on to every PC.
	func hearts(id: String) -> Dictionary:
		var p: Dictionary = players[id]
		return {"player_id": id, "hp": p["hp"], "max_hp": p["max_hp"], "down": p["down"], "seq": p["seq"]}

	## A player's PC reports its health. Only newer reports count, so late or repeated
	## packets can't make hearts jump back. Returns true if hearts changed.
	func on_report(r: Dictionary) -> bool:
		if mode == HOST_ALL or not players.has(r["player_id"]):
			return false
		var p: Dictionary = players[r["player_id"]]
		if int(r["seq"]) <= int(p["seq"]):
			return false
		p["seq"] = int(r["seq"])
		p["hp"] = float(r["hp"])
		p["max_hp"] = float(r["max_hp"])
		var was_down: bool = p["down"]
		p["down"] = bool(r["down"])
		if p["down"] and not was_down:
			_cancel_pickups_by(r["player_id"])   # you can't pick someone up while down
		if not p["down"]:
			pickups.erase(r["player_id"])
		return true

	## host_decides_all mode only: the host applies the hit itself.
	func host_take_hit(id: String, damage: int) -> Dictionary:
		var p: Dictionary = players[id]
		if not p["down"]:
			p["hp"] = maxf(0.0, float(p["hp"]) - damage)
			p["down"] = float(p["hp"]) <= 0.0
			p["seq"] = int(p["seq"]) + 1
			if p["down"]:
				_cancel_pickups_by(id)
		return hearts(id)

	# --- heals and pick-ups that must not get lost ----------------------------

	## A friend heals `target`. In split mode this becomes an event that waits for the
	## target's PC to confirm it. Returns the event (or {} in host mode, applied at once).
	func send_heal(target: String, amount: float, now_ms: int) -> Dictionary:
		return _event("heal", target, amount, now_ms)

	func _event(kind: String, target: String, amount: float, now_ms: int) -> Dictionary:
		if mode == HOST_ALL:
			var p: Dictionary = players[target]
			if kind == "revive" and p["down"]:
				p["down"] = false
				p["hp"] = minf(float(p["max_hp"]), amount)
			elif kind == "heal" and not p["down"]:
				p["hp"] = minf(float(p["max_hp"]), float(p["hp"]) + amount)
			p["seq"] = int(p["seq"]) + 1
			return {}
		var ev := {"event_id": "%s-%d" % [session_tag, _next_event], "kind": kind, "target": target, "amount": amount}
		pending[ev["event_id"]] = {"event": ev, "sent_ms": -1, "n": _next_event}
		_next_event += 1
		return ev

	## Events to send now: new ones, and unconfirmed ones older than life.resend_ms,
	## only to players who are connected. Keeps them until confirmed.
	func outbox(now_ms: int) -> Array:
		var gap := int(data.get_value("life", "resend_ms"))
		var out: Array = []
		var ids := pending.keys()
		ids.sort_custom(func(x, y): return int(pending[x]["n"]) < int(pending[y]["n"]))   # by number, oldest first
		for eid in ids:
			var e: Dictionary = pending[eid]
			var t: String = e["event"]["target"]
			if not players[t]["connected"]:
				continue
			if int(e["sent_ms"]) < 0 or now_ms - int(e["sent_ms"]) >= gap:
				e["sent_ms"] = now_ms
				out.append(e["event"])
		return out

	## The player's PC confirmed an event (and sent its new health with it).
	func on_ack(ack: Dictionary) -> void:
		if String(ack["ack"]) != "":
			pending.erase(ack["ack"])
		on_report(ack["report"])

	func _revive_pending(target: String) -> bool:
		for eid in pending:
			var ev: Dictionary = pending[eid]["event"]
			if ev["target"] == target and ev["kind"] == "revive":
				return true
		return false

	# --- picking someone up (host) --------------------------------------------

	## Returns true if the pick-up starts. Only one friend at a time picks a player up.
	func start_pickup(reviver: String, target: String, now_ms: int) -> bool:
		if not players.has(reviver) or not players.has(target) or reviver == target:
			return false
		var r: Dictionary = players[reviver]
		var t: Dictionary = players[target]
		if r["down"] or not r["connected"] or not t["down"] or not t["connected"]:
			return false
		if pickups.has(target) or _revive_pending(target) or is_picking_up(reviver) != "":
			return false
		pickups[target] = {"reviver": reviver, "start_ms": now_ms}
		return true

	func who_is_picking_up(target: String) -> String:
		return pickups[target]["reviver"] if pickups.has(target) else ""

	func is_picking_up(reviver: String) -> String:
		for t in pickups:
			if pickups[t]["reviver"] == reviver:
				return t
		return ""

	## The reviver rolled, walked off or was hit away: the pick-up stops (bossGroup.rules.reviverCanDodge).
	func cancel_pickup(reviver: String) -> void:
		_cancel_pickups_by(reviver)

	func reviver_dodged(reviver: String) -> void:
		var rules: Dictionary = data.get_value("numbers", "bossGroup.rules")
		if not bool(rules["reviverCanDodge"]):
			_cancel_pickups_by(reviver)

	func _cancel_pickups_by(id: String) -> void:
		for t in pickups.keys():
			if pickups[t]["reviver"] == id or t == id:
				pickups.erase(t)

	# --- dropped internet ------------------------------------------------------

	func on_disconnect(id: String, now_ms: int) -> void:
		var p: Dictionary = players[id]
		p["connected"] = false
		p["dropped_ms"] = now_ms
		_cancel_pickups_by(id)   # a pick-up on them or by them stops; any finished one stays pending

	## They come back with what their own PC says. A drop never picks you up for free:
	## if your PC says down, you are still down. Unconfirmed heals and pick-ups go out again.
	func on_reconnect(id: String, r: Dictionary) -> void:
		var p: Dictionary = players[id]
		p["connected"] = true
		p["dropped_ms"] = -1
		for eid in pending:
			if pending[eid]["event"]["target"] == id:
				pending[eid]["sent_ms"] = -1   # send at once
		if mode == SPLIT:
			# the PC's own state wins on return (its count may have restarted), then
			# only its newer reports count again
			p["seq"] = int(r["seq"]) - 1
			on_report(r)

	# --- each host frame -------------------------------------------------------

	## Finishes pick-ups after player.reviveTime and marks long drops as left.
	## Returns {revived: [ids], left: [ids], all_down: bool}.
	func tick(now_ms: int) -> Dictionary:
		var need := int(data.num("player.reviveTime") * 1000.0)
		var frac := data.num("player.reviveHP")
		var revived: Array = []
		for t in pickups.keys():
			if now_ms - int(pickups[t]["start_ms"]) >= need:
				pickups.erase(t)
				_event("revive", t, frac * float(players[t]["max_hp"]), now_ms)
				revived.append(t)
		var leave_ms := int(data.get_value("life", "dropLeave_s")) * 1000
		var left: Array = []
		for id in players:
			var p: Dictionary = players[id]
			if not p["connected"] and not p["left"] and now_ms - int(p["dropped_ms"]) >= leave_ms:
				p["left"] = true
				left.append(id)
		return {"revived": revived, "left": left, "all_down": all_down()}

	## What happens when everyone is down. Alone in a boss fight you get up once
	## (boss.soloGetUp): the host sends you a pick-up like a friend would. Otherwise
	## everyone goes back to the landing place.
	func on_all_down(fight: CoopRules.Fight, now_ms: int) -> String:
		if fight != null and fight.try_solo_get_up():
			for id in players:
				if players[id]["connected"] and players[id]["down"]:
					_event("revive", id, data.num("player.reviveHP") * float(players[id]["max_hp"]), now_ms)
			return "get_up"
		return "back_to_landing"

	## Everyone is down when no connected player is up. A player whose pick-up already
	## finished counts as up even before their PC confirms. Dropped players don't count:
	## a dropped player who is down can't keep the group alive, and can't end it either.
	func all_down() -> bool:
		var anyone := false
		for id in players:
			var p: Dictionary = players[id]
			if not p["connected"] or p["left"]:
				continue
			anyone = true
			if not p["down"] or _revive_pending(id):
				return false
		return anyone

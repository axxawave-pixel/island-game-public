class_name HitAuthority
extends RefCounted
## Host side of the split authority rule (STANDARDS rule 4).
## - Each player's own PC decides its dodges and whether its own hits landed.
## - The host decides enemy health, deaths, loot, rounds, blocks and who enemies chase.
## - Enemy attacks are sent with a start time so every PC shows the warning in step.
## - No heavy cheat checks: only impossible numbers are thrown out.
## Network code calls these; nothing here sends packets. `mode` lets job 6 switch to
## "host_decides_all" to feel the difference.

const RESULT_OK := "ok"
const RESULT_IGNORED := "ignored"        # enemy was already dead: show nothing odd
const RESULT_IMPOSSIBLE := "impossible"  # thrown out

var data: RulesData
var combat: CombatRules
var mode := "split"   # or "host_decides_all"

var fights: Dictionary = {}          # enemy_id -> CoopRules.Fight
var last_attack: Dictionary = {}     # "player|enemy" -> {attack_id, at_ms} of the last attack that hit
var hit_parts: Dictionary = {}       # "player|attack_id|enemy" -> parts already counted
var attacks: Dictionary = {}         # attack_id -> attack dict
var _next_attack := 1

func _init(d: RulesData, c: CombatRules) -> void:
	data = d
	combat = c

func add_fight(enemy_id: String, fight: CoopRules.Fight) -> void:
	fights[enemy_id] = fight

# --- enemy attacks -----------------------------------------------------------

## The host makes an attack. Every PC receives the same dict and shows the warning
## from start_ms (host clock). targets: player ids marked by this attack.
func make_attack(enemy_id: String, kind: String, level: int, targets: Array, now_ms: int, mark_mult: float = 1.0) -> Dictionary:
	forget_old(now_ms)
	var a: Dictionary = data.get_value("numbers", "enemy.%s.attack" % kind)
	var atk := {
		"attack_id": _next_attack,
		"enemy_id": enemy_id,
		"kind": kind,
		"level": level,
		"targets": targets.duplicate(),
		"start_ms": now_ms + int(data.get_value("authority", "attackLead_ms")),
		"warning_ms": int(a["warning_ms"]),
		"hit_ms": int(a["hit_ms"]),
		"rest_ms": int(a["rest_ms"]),
		"mark_mult": mark_mult,
		"resolved": {},   # player_id -> "dodged" | "hit"
	}
	attacks[_next_attack] = atk
	_next_attack += 1
	return atk

## Drops attacks that ended more than authority.attackKeep_ms ago, and old hit records.
func forget_old(now_ms: int) -> void:
	var keep := int(data.get_value("authority", "attackKeep_ms"))
	for id in attacks.keys():
		var a: Dictionary = attacks[id]
		if now_ms > int(a["start_ms"]) + int(a["warning_ms"]) + int(a["hit_ms"]) + int(a["rest_ms"]) + keep:
			attacks.erase(id)
	for k in last_attack.keys():
		if now_ms - int(last_attack[k]["at_ms"]) > keep:
			last_attack.erase(k)
	for k in hit_parts.keys():
		if now_ms - int(hit_parts[k]["at_ms"]) > keep:
			hit_parts.erase(k)

## On any PC: when does the hit window open, in that PC's estimate of the host clock?
static func ms_until_hit(atk: Dictionary, host_now_ms: int) -> int:
	return atk["start_ms"] + atk["warning_ms"] - host_now_ms

## The victim's PC reports what happened on its own screen. Dodged = safe, always.
## Hit = hit. The victim's PC applies the damage to itself; this returns that damage
## so both agree on the number. Reports for players not marked are ignored.
func report_attack_result(attack_id: int, player_id: String, dodged: bool, player_level: int, gear_frac: float, in_group: bool) -> Dictionary:
	if mode != "split" or not attacks.has(attack_id):
		return {"result": RESULT_IGNORED, "damage": 0}
	var atk: Dictionary = attacks[attack_id]
	if not atk["targets"].has(player_id) or atk["resolved"].has(player_id):
		return {"result": RESULT_IGNORED, "damage": 0}
	atk["resolved"][player_id] = "dodged" if dodged else "hit"
	if dodged:
		return {"result": RESULT_OK, "damage": 0}
	var dmg := combat.damage_taken(atk["kind"], atk["level"], player_level, gear_frac, in_group, atk["mark_mult"])
	return {"result": RESULT_OK, "damage": dmg}

# --- player hits -------------------------------------------------------------

## A player's PC says its hit landed. claim: {player_id, enemy_id, attack (name in
## data/attacks.json), attack_id (one per swing, shot or ability use), part (arrow 0..parts-1),
## damage, distance_m, at_ms, level, in_group}. The attacker already showed the hit; the host
## confirms damage. One attack may hit many enemies, and each part once per enemy.
func report_hit(claim: Dictionary, host_now_ms: int) -> Dictionary:
	if mode != "split":
		return {"result": RESULT_IGNORED, "applied": 0}
	var fight: CoopRules.Fight = fights.get(claim["enemy_id"])
	if fight == null or fight.dead:
		return {"result": RESULT_IGNORED, "applied": 0}
	if not _possible(claim, fight, host_now_ms):
		return {"result": RESULT_IMPOSSIBLE, "applied": 0}
	var pe := "%s|%s" % [claim["player_id"], claim["enemy_id"]]
	last_attack[pe] = {"attack_id": _attack_id(claim), "at_ms": int(claim["at_ms"])}
	var key := "%s|%s|%s" % [claim["player_id"], _attack_id(claim), claim["enemy_id"]]
	var rec: Dictionary = hit_parts.get(key, {"parts": [], "at_ms": int(claim["at_ms"])})
	rec["parts"].append(int(claim.get("part", 0)))
	hit_parts[key] = rec
	var applied := fight.apply_damage(int(claim["damage"]))
	return {"result": RESULT_OK, "applied": applied, "killed": fight.dead, "hp": fight.hp}

static func _attack_id(claim: Dictionary) -> String:
	return str(claim.get("attack_id", "t%d" % int(claim["at_ms"])))

func _possible(claim: Dictionary, fight: CoopRules.Fight, host_now_ms: int) -> bool:
	var attack := String(claim.get("attack", "basic"))
	if attack.begins_with("_") or not data.files["attacks"].has(attack):
		return false
	var a: Dictionary = data.files["attacks"][attack]
	var dmg := int(claim["damage"])
	if dmg < 1 or dmg > combat.max_hit_for(attack, int(claim["level"]), fight.level, bool(claim["in_group"])):
		return false
	if float(claim["distance_m"]) > float(data.get_value("authority", "maxReach_m")):
		return false
	if absi(int(claim["at_ms"]) - host_now_ms) > int(data.get_value("authority", "maxClockSkew_ms")):
		return false
	var part := int(claim.get("part", 0))
	if part < 0 or part >= int(a["parts"]):
		return false
	var aid := _attack_id(claim)
	var key := "%s|%s|%s" % [claim["player_id"], aid, claim["enemy_id"]]
	if hit_parts.has(key) and hit_parts[key]["parts"].has(part):
		return false   # the same arrow or swing can't hit the same enemy twice
	var pe := "%s|%s" % [claim["player_id"], claim["enemy_id"]]
	if last_attack.has(pe) and last_attack[pe]["attack_id"] != aid:
		if int(claim["at_ms"]) - int(last_attack[pe]["at_ms"]) < int(data.get_value("authority", "minHitGap_ms")):
			return false
	return true

# --- "host decides everything" mode (for job 6 to compare) -----------------
# Here the PCs only send button presses and positions. The host alone decides dodges,
# hits and damage, on the host's clock. With lag, a roll you saw in time can still be a hit.

## press_host_ms: when the host received the roll press (-1 = no roll).
func host_resolve_attack(attack_id: int, player_id: String, press_host_ms: int, player_level: int, gear_frac: float, in_group: bool) -> Dictionary:
	if mode != "host_decides_all" or not attacks.has(attack_id):
		return {"result": RESULT_IGNORED, "damage": 0}
	var atk: Dictionary = attacks[attack_id]
	if not atk["targets"].has(player_id) or atk["resolved"].has(player_id):
		return {"result": RESULT_IGNORED, "damage": 0}
	var hit_at: int = int(atk["start_ms"]) + int(atk["warning_ms"])
	var safe := int(data.get_value("life", "hostDodgeWindow_ms"))
	var dodged := press_host_ms >= 0 and press_host_ms <= hit_at and press_host_ms + safe >= hit_at
	atk["resolved"][player_id] = "dodged" if dodged else "hit"
	if dodged:
		return {"result": RESULT_OK, "damage": 0, "dodged": true}
	var dmg := combat.damage_taken(atk["kind"], atk["level"], player_level, gear_frac, in_group, atk["mark_mult"])
	return {"result": RESULT_OK, "damage": dmg, "dodged": false}

## The host decides whether a swing landed, from the distance the host sees, and rolls
## the damage with the host's own random numbers. reach_m comes from the weapon's data.
func host_resolve_swing(player_id: String, enemy_id: String, host_distance_m: float, reach_m: float, level: int, gear_frac: float, in_group: bool, rng: OurRandom, attack: String = "basic") -> Dictionary:
	var fight: CoopRules.Fight = fights.get(enemy_id)
	if mode != "host_decides_all" or fight == null or fight.dead:
		return {"result": RESULT_IGNORED, "applied": 0}
	if host_distance_m > reach_m + float(data.get_value("life", "hostReachSlack_m")):
		return {"result": RESULT_OK, "applied": 0, "missed": true, "hp": fight.hp}
	var mult := float(data.files["attacks"][attack]["dmg1"]) / data.num("player.hitBase")
	var dmg := maxi(1, roundi(combat.hit_damage(level, gear_frac, fight.level, in_group, rng.next_float(), rng.next_float()) * mult))
	var applied := fight.apply_damage(dmg)
	return {"result": RESULT_OK, "applied": applied, "missed": false, "killed": fight.dead, "hp": fight.hp}

# --- who enemies chase (host) ------------------------------------------------

## Enemies choose between targets: mostly whoever hurt the group most recently,
## sometimes someone else, never assuming one player. threat: player_id -> number.
static func pick_target(threat: Dictionary, rng: OurRandom, wander_chance: float) -> String:
	# wander_chance = authority.json targetWander
	var ids := threat.keys()
	if ids.is_empty():
		return ""
	ids.sort()   # same order on every host
	if rng.chance(wander_chance):
		return rng.pick(ids)
	var best: String = ids[0]
	for id in ids:
		if float(threat[id]) > float(threat[best]):
			best = id
	return best

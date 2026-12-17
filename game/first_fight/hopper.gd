class_name Hopper
extends Mob
## Turfhopper: a lump of turf that pretends to be ground. Eyes peek out, it shakes the dirt off, and then it is a fight.
## Three moves picked by distance and what you are doing: leap slam, shoulder bump, burrow and burst.
## The body and the ground are the warning (plus a sound). No red shapes.

enum S { THINK, HOP, SQUAT, LEAP, REST, STAGGER, DEAD, KICK_WARN, KICK, HOP_BACK, DISGUISE, WAKE, DIG_IN, DIG, DIG_HOLD, BURST, ROAR }

const DIRT := Color("6d5138")
const DIRT_ANGRY := Color("7d4a35")
const SOD := Color("7d9440")
const SOD_ANGRY := Color("8f8a3a")

var state := S.DISGUISE
var st := 0.0
var wait := 0.0
var aim := Vector3.ZERO
var angry := false
var _angry_pending := false
var _eyes: Array = []
var _pupils: Array = []
var _lids: Array = []
var _legs: Array = []
var _body: MeshInstance3D
var _tufts: Array = []
var _mound: Node3D
var _squash := 0.4
var _squash_v := 0.0
var _taken := 0
var _steady_until := 0.0
var _now := 0.0
var _wobble := 0.0
var _last_move := ""
var _repeat := 0
var _blocked := 0
var _decide_from := Vector3.ZERO
var _approached := false
var _shook := false
var _still := 0.0
var _hero_last := Vector3.ZERO
var _side := 1.0
var _shiver_in := 3.0
var _blink_in := 2.0
var _blink := 0.0
var _rumble := 0.0
var _chain := false
var _dust_t := 0.0
var _hit_this_move: Array = []

func setup(d: RulesData) -> void:
	_base_setup(d, "hopper", d.files["first_fight"].hopper.kind, float(d.files["first_fight"].hopper.hp_mult))
	_build()
	_side = 1.0 if randf() < 0.5 else -1.0
	facing = randf() * TAU
	_go(S.DISGUISE)

func _room_ok() -> bool:
	return state not in [S.LEAP, S.KICK, S.DEAD, S.DIG, S.DIG_IN, S.DIG_HOLD, S.BURST, S.DISGUISE]

func _physics_process(dt: float) -> void:
	if freeze > 0.0:
		freeze -= dt
		return
	st += dt
	_now += dt
	_pick()
	_watch_hero(dt)
	var g := true
	match state:
		S.DISGUISE:
			_stop(dt)
			if st > 0.4 and target != null and flat_to(target).length() < float(_k.wake_radius): _go(S.WAKE)
		S.WAKE:
			_stop(dt)
			_face(dt, 3.0)
			if st > float(_k.peek) and not _shook:
				_shook = true
				_shake_off(14)
			if st >= float(_k.peek) + float(_k.shake): _to_think(0.2)
		S.THINK:
			_stop(dt)
			_face(dt, 6.0)
			_idle(dt)
			if st >= wait: _decide()
		S.HOP:
			if st > 0.06 and is_on_floor():
				_squash_v = -3.0
				_to_think(float(_k.hop_wait))
		S.SQUAT:
			_stop(dt)
			var aim_t := _scaled(float(_k.leap_aim))
			if st < aim_t and target != null:
				aim = target.global_position
				_face(dt, 14.0)
			if st >= aim_t + float(_k.leap_hold): _leap()
		S.LEAP:
			if st > 0.1 and is_on_floor(): _land()
		S.REST:
			_stop(dt)
			if st >= wait: _after_rest()
		S.STAGGER:
			_stop(dt)
			if st >= wait: _to_think(0.1)
		S.KICK_WARN:
			_stop(dt)
			var pull := _scaled(float(_k.bump_pull))
			if st < pull: _face(dt, 12.0)
			if st >= pull + float(_k.bump_hold): _bump()
		S.KICK:
			_bump_check()
			if st >= float(_k.bump_dash):
				velocity.x = 0.0
				velocity.z = 0.0
				give_turn(float(_k.turn_gap))
				_go(S.REST, float(_k.bump_rest))
		S.HOP_BACK:
			if st > 0.08 and is_on_floor(): _to_think(0.05)
		S.DIG_IN:
			_stop(dt)
			_rumble_tick(dt)
			if st >= float(_k.dig_in): _dig_start()
		S.DIG:
			g = false
			_dig_move(dt)
		S.DIG_HOLD:
			g = false
			_rumble_tick(dt)
			if st >= float(_k.dig_hold): _burst()
		S.BURST:
			if st > 0.15 and is_on_floor():
				velocity = Vector3.ZERO
				landed.emit(global_position)
				give_turn(float(_k.turn_gap))
				_go(S.REST, float(_k.burst_rest) * (float(_k.angry_rest) / float(_k.rest) if angry else 1.0))
		S.ROAR:
			_stop(dt)
			_face(dt, 4.0)
			if st >= float(_k.roar): _to_think(0.2)
		S.DEAD:
			_stop(dt)
			_die_step()
	if g and not is_on_floor(): velocity.y -= float(_k.gravity) * dt
	if global_position.y < -145.0: queue_free()
	if state != S.DEAD or is_inside_tree():
		if g: move_and_slide()
		_make_room(dt)
	_pose(dt)

func _go(s: S, w := 0.0) -> void:
	state = s
	st = 0.0
	wait = w

func _to_think(w: float) -> void:
	if _angry_pending and not dead:
		_angry_pending = false
		angry = true
		_apply_anger()
		sfx.emit("roar", global_position)
		landed.emit(global_position)
		MobFx.bits(get_parent(), global_position + Vector3.UP * 0.8, Color("c9c2ad"), 18, 3.0, 60.0, 1.4)
		_go(S.ROAR)
		return
	_go(S.THINK, w)

func _scaled(t: float) -> float:
	return t * (float(_k.angry_warn) if angry else 1.0)

func _watch_hero(dt: float) -> void:
	if target == null: return
	if target.global_position.distance_to(_hero_last) < 0.3 * dt: _still += dt
	else: _still = 0.0
	_hero_last = target.global_position

## Looks around, blinks, shakes a little dirt off now and then.
func _idle(dt: float) -> void:
	_shiver_in -= dt
	_blink_in -= dt
	if _blink_in <= 0.0:
		_blink = 0.12
		_blink_in = randf_range(1.8, 4.0)
	if _shiver_in <= 0.0:
		_shiver_in = randf_range(3.0, 6.0)
		_shake_off(5)

func _shake_off(n: int) -> void:
	_wobble = 1.4
	_squash_v += 3.0
	sfx.emit("shake", global_position)
	MobFx.bits(get_parent(), global_position + Vector3.UP * 1.0, DIRT, n, 2.6, 85.0)

# ---- choosing ------------------------------------------------------------------------------------------------------

func _decide() -> void:
	if target == null:
		_go(S.THINK, 0.5)
		return
	var to := flat_to(target)
	var d := to.length()
	# Did the last approach get anywhere? Blocks in the way: go under (burrow) or over (leap).
	if _approached:
		_blocked = _blocked + 1 if global_position.distance_to(_decide_from) < float(_k.hop_dist) * 0.4 and d > 3.0 else 0
	_approached = false
	if not turn_free():
		_wait_hop(to, d)
		return
	match _pick_move(d):
		"bump": _start_bump()
		"back": _jump_back(to)
		"leap":
			aim = target.global_position
			_start("leap")
			_go(S.SQUAT)
			announce("warn")
		"dig": _dig_in()
		_: _approach(to)

func _pick_move(d: float) -> String:
	var opts := {}
	if _blocked >= 2 and d > 3.0:
		_blocked = 0
		return "dig"
	if d <= float(_k.bump_range):
		opts = {"bump": 0.6, "back": 0.4}
	elif d <= float(_k.leap_max):
		opts = {"leap": 0.6}
		if d >= float(_k.dig_min): opts["dig"] = 0.4 + (0.6 if _still > 1.2 else 0.0)
	elif d > 9.0:
		opts = {"dig": 0.5, "hop": 0.5}
	else:
		return "hop"
	if _last_move != "" and _repeat >= 1 and opts.has(_last_move) and opts.size() > 1: opts.erase(_last_move)
	var total := 0.0
	for k: String in opts: total += float(opts[k])
	var r := randf() * total
	for k: String in opts:
		r -= float(opts[k])
		if r <= 0.0: return k
	return String(opts.keys()[0])

func _start(move: String) -> void:
	_repeat = _repeat + 1 if move == _last_move else 0
	_last_move = move
	_taken = 0
	_hit_this_move = []
	take_turn()

func _approach(to: Vector3) -> void:
	_approached = true
	_decide_from = global_position
	_hop(to.normalized().rotated(Vector3.UP, randf_range(-0.5, 0.5)))

func _wait_hop(to: Vector3, d: float) -> void:
	# Another enemy has the turn: circle at a distance, closing in a little, so the fight stays on you.
	var dir := to.normalized().rotated(Vector3.UP, _side * 1.25)
	if d > float(_k.strafe_far): dir = to.normalized().rotated(Vector3.UP, _side * 0.5)
	elif d < float(_k.strafe_near): dir = -to.normalized().rotated(Vector3.UP, -_side * 0.6)
	_hop(dir)

func _hop(dir: Vector3) -> void:
	facing = atan2(dir.x, dir.z)
	velocity = dir * float(_k.hop_dist) / float(_k.hop_time)
	velocity.y = float(_k.gravity) * float(_k.hop_time) * 0.5
	_squash_v = 4.0
	_go(S.HOP)

func _jump_back(to: Vector3) -> void:
	_taken = 0
	var dir := -to.normalized() if to.length() > 0.1 else Vector3.BACK
	velocity = dir * float(_k.hop_back) / 0.36
	velocity.y = float(_k.gravity) * 0.18
	_squash_v = 6.0
	_go(S.HOP_BACK)

# ---- leap slam -----------------------------------------------------------------------------------------------------

func _leap() -> void:
	var t: float = _k.leap
	var to := aim - global_position
	var up := to.y
	to.y = 0
	var dist := clampf(to.length(), float(_k.leap_min), float(_k.leap_max))
	var dir := to.normalized() if to.length() > 0.1 else Vector3(sin(facing), 0, cos(facing))
	velocity = dir * dist / t
	velocity.y = up / t + float(_k.gravity) * t * 0.5
	_squash_v = 7.0
	sfx.emit("hop", global_position)
	_go(S.LEAP)

func _land() -> void:
	velocity = Vector3.ZERO
	_squash_v = -9.0
	landed.emit(global_position)
	struck.emit(global_position)
	sfx.emit("land", global_position)
	var p := get_parent()
	MobFx.ring(p, global_position, DIRT, float(_k.land_radius) * 0.9, 46, 6.0)
	MobFx.bits(p, global_position + Vector3.UP * 0.3, Color("a58a63"), 14, 2.2, 70.0, 2.2)     # dust
	MobFx.bits(p, global_position + Vector3.UP * 0.1, SOD, 16, 4.0, 60.0)
	MobFx.stain(p, global_position, float(_k.land_radius) * 1.1, Color("5a4a2c"), 3.0)
	for h: Node3D in get_tree().get_nodes_in_group("heroes"):
		var to := h.global_position - global_position
		var up := to.y
		to.y = 0
		if to.length() <= float(_k.land_radius) and up < float(_k.land_clear_height) and up > -1.2:
			hurt_hero(h, _k.dmg_slam, to)
	give_turn(float(_k.turn_gap))
	# Angry: if you are close it comes straight back with a bump instead of resting long.
	_chain = angry and target != null and flat_to(target).length() < 3.2
	_go(S.REST, 0.3 if _chain else (float(_k.angry_rest) if angry else float(_k.rest)))

func _after_rest() -> void:
	if _chain and target != null and turn_free() and flat_to(target).length() < 3.6:
		_chain = false
		_start_bump()
		return
	_chain = false
	_to_think(0.15)

# ---- shoulder bump -------------------------------------------------------------------------------------------------

func _start_bump() -> void:
	_start("bump")
	_go(S.KICK_WARN)
	announce("bump_warn")

func _bump() -> void:
	_hit_this_move = []
	var dir := Vector3(sin(facing), 0, cos(facing))
	velocity = dir * float(_k.bump_dist) / float(_k.bump_dash)
	velocity.y = 1.2
	_squash_v = 5.0
	sfx.emit("bump", global_position)
	_go(S.KICK)
	struck.emit(global_position)

func _bump_check() -> void:
	for h: Node3D in get_tree().get_nodes_in_group("heroes"):
		var to := h.global_position - global_position
		var up := absf(to.y)
		to.y = 0
		if h in _hit_this_move or to.length() > float(_k.bump_reach) or up > float(_k.land_clear_height): continue
		if to.length() > 0.5 and Vector3(sin(facing), 0, cos(facing)).angle_to(to) > 1.3: continue
		_hit_this_move.append(h)
		hurt_hero(h, _k.dmg_bump, to)

# ---- burrow and burst ----------------------------------------------------------------------------------------------

func _dig_in() -> void:
	_start("dig")
	_go(S.DIG_IN)
	_rumble = 0.0
	_mound.visible = true
	announce("rumble")

func _dig_start() -> void:
	collision_mask = 0
	velocity = Vector3.ZERO
	_go(S.DIG)

func _ground_y(at: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 4.0, at + Vector3.DOWN * 8.0, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if hit else global_position.y

func _dig_move(dt: float) -> void:
	_rumble_tick(dt)
	if target == null:
		_go(S.DIG_HOLD)
		return
	var to := flat_to(target)
	if st >= float(_k.dig_move_max) or to.length() < 1.2:
		aim = global_position
		_go(S.DIG_HOLD)
		return
	facing = atan2(to.x, to.z)
	var p := global_position + to.normalized() * float(_k.dig_speed) * dt
	p.y = lerpf(p.y, _ground_y(p), 0.5)
	global_position = p

func _rumble_tick(dt: float) -> void:
	_rumble -= dt
	if _rumble <= 0.0:
		_rumble = 0.38
		sfx.emit("rumble", global_position)
		MobFx.bits(get_parent(), global_position + Vector3.UP * 0.2, DIRT, 3, 1.8, 50.0, 0.8)

func _burst() -> void:
	collision_mask = 1
	_mound.visible = false
	velocity = Vector3(0, 9.0, 0)
	_squash_v = 8.0
	sfx.emit("burst", global_position)
	landed.emit(global_position)
	struck.emit(global_position)
	var p := get_parent()
	MobFx.ring(p, global_position, DIRT, float(_k.burst_radius) * 0.7, 30, 5.0)
	MobFx.bits(p, global_position + Vector3.UP * 0.2, SOD, 20, 6.5, 40.0, 1.2)
	MobFx.stain(p, global_position, float(_k.burst_radius), Color("4b3a22"), 3.0)
	for h: Node3D in get_tree().get_nodes_in_group("heroes"):
		var to := h.global_position - global_position
		var up := to.y
		to.y = 0
		if to.length() <= float(_k.burst_radius) and up < float(_k.land_clear_height) and up > -1.2:
			hurt_hero(h, _k.dmg_burst, to)
	_go(S.BURST)

# ---- being hit -----------------------------------------------------------------------------------------------------

func take_hit(dmg: int, push: Vector3, heavy: bool, stop: float) -> void:
	if state == S.DEAD: return
	if state == S.DISGUISE: _go(S.WAKE)
	hp -= dmg
	freeze = stop
	_flash_on()
	_squash_v = -5.0
	_wobble = 1.0
	_taken += 1
	MobFx.bits(get_parent(), global_position + Vector3.UP * 0.9, DIRT, 5 if heavy else 3, 2.8, 80.0, 0.8)
	var f := 0.35
	match state:
		S.LEAP, S.DIG, S.BURST: f = 0.0
		S.SQUAT, S.KICK_WARN, S.DIG_IN, S.DIG_HOLD, S.KICK: f = 0.08      # committed: it does not budge
		S.REST: f = 0.15                                                   # tired: stays put so the whole combo lands
	velocity += push * (1.0 if heavy and f > 0.2 else f)
	if hp <= 0.0:
		_die()
		return
	if not angry and hp / hp_max <= float(_k.angry_below): _angry_pending = true
	if state == S.DIG:
		_pop()
	elif heavy and _now >= _steady_until and state in [S.THINK, S.HOP, S.REST, S.HOP_BACK]:
		_steady_until = _now + float(_k.stagger_wait)
		_taken = 0
		give_turn(0.2)
		_go(S.STAGGER, float(_k.stagger))
	elif _taken >= int(_k.hits_before_bump) and state in [S.THINK, S.REST] and turn_free():
		_chain = false
		_start_bump()                    # normal hits never stop it: it answers
	elif state in [S.THINK, S.HOP]:
		_face(1.0, 30.0)
		if state == S.THINK and _angry_pending: _to_think(0.0)

## You hit the bulge: it is thrown out of the ground and lies there stunned.
func _pop() -> void:
	collision_mask = 1
	_mound.visible = false
	velocity = Vector3(0, 6.0, 0)
	_squash_v = 6.0
	sfx.emit("burst", global_position)
	MobFx.bits(get_parent(), global_position + Vector3.UP * 0.2, DIRT, 16, 5.0, 50.0)
	give_turn(0.3)
	_go(S.STAGGER, float(_k.popped))

func _die() -> void:
	dead = true
	hp = 0.0
	give_turn(0.0)
	collision_layer = 0
	if state == S.DIG or state == S.DIG_HOLD or state == S.DIG_IN: collision_mask = 1
	_mound.visible = false
	_go(S.DEAD)
	died.emit(global_position)

func _die_step() -> void:
	if st > 0.3 and _looks.visible:
		_looks.visible = false
		var p := get_parent()
		var at := global_position + Vector3.UP * 0.7
		sfx.emit("pop", global_position)
		MobFx.bits(p, at, DIRT, 34, 6.0, 80.0, 1.2)
		MobFx.bits(p, at + Vector3.UP * 0.5, SOD, 24, 5.0, 60.0, 1.3)
		MobFx.bits(p, at, Color("efe3c2"), 2, 5.5, 40.0, 3.2)     # the eyes pop out
		MobFx.ring(p, global_position, DIRT, 0.9, 14, 3.5)
		MobFx.stain(p, global_position, 1.1, Color("4a5c22"), 2.5)
	if st > 0.5: queue_free()

func _apply_anger() -> void:
	_body.material_override = MobFx.mat(DIRT_ANGRY)
	for t: MeshInstance3D in _tufts: t.material_override = MobFx.mat(SOD_ANGRY)
	_wobble = 2.0
	_squash_v = 8.0

# ---- body ----------------------------------------------------------------------------------------------------------

func _pose(dt: float) -> void:
	var goal := 1.0
	var shake := 0.0
	var lean := 0.0
	var rise := 0.0
	var eye := 1.0
	var legs := 0.0
	match state:
		S.DISGUISE:
			goal = 0.4
			eye = 0.0
		S.WAKE:
			var k := clampf(st / float(_k.peek), 0.0, 1.0)
			goal = lerpf(0.45, 0.6, k) if st < float(_k.peek) else 1.1
			eye = k if st < float(_k.peek) else 1.0
			if st >= float(_k.peek): shake = 0.12
			rise = -0.1 * (1.0 - k)
		S.SQUAT:
			var aim_t := _scaled(float(_k.leap_aim))
			goal = lerpf(1.0, 0.58, ease(clampf(st / 0.3, 0, 1), 0.4))
			lean = -0.3 * ease(clampf(st / aim_t, 0, 1), 0.5)                  # pulls back
			if st > aim_t:
				goal = 0.5                                                      # HOLD: flat, still, trembling, dirt dribbling off it
				shake = 0.04
				eye = 1.3
				_dust_t -= dt
				if _dust_t <= 0.0:
					_dust_t = 0.1
					MobFx.bits(get_parent(), global_position + Vector3(randf_range(-0.5, 0.5), 0.3, randf_range(-0.5, 0.5)), DIRT, 2, 1.6, 40.0, 0.8)
			legs = 0.8
		S.LEAP:
			goal = 1.28 if velocity.y > 0 else 1.1
			lean = clampf(-velocity.y * 0.04, -0.4, 0.4)
			legs = 1.1
		S.REST:
			goal = 0.8 + sin(st * 9.0) * 0.04                                    # panting
			lean = 0.18
			eye = 0.3
		S.STAGGER:
			shake = 0.06 * (1.0 - clampf(st / maxf(wait, 0.1), 0, 1))
			eye = 0.25
			goal = 0.9
		S.KICK_WARN:
			var pull := _scaled(float(_k.bump_pull))
			goal = 1.3
			lean = -0.5 * ease(clampf(st / pull, 0, 1), 0.4)
			rise = 0.75
			shake = 0.02 if st > pull else 0.0
			eye = 1.25 if st > pull else 1.0
		S.KICK:
			goal = 0.8
			lean = 0.55
			legs = 1.5
		S.HOP, S.HOP_BACK: legs = 1.1
		S.DIG_IN:
			goal = lerpf(1.0, 0.35, clampf(st / float(_k.dig_in), 0, 1))
			rise = -1.6 * clampf(st / float(_k.dig_in), 0, 1)
			shake = 0.05
		S.DIG, S.DIG_HOLD:
			rise = -1.7
			goal = 0.4
		S.BURST:
			goal = 1.3 if velocity.y > 0 else 0.9
		S.ROAR:
			goal = 1.4
			rise = 0.25
			shake = 0.09
			eye = 1.3
			lean = -0.2
		S.DEAD:
			goal = 1.5
			shake = 0.14
	_squash_v += ((goal - _squash) * 420.0 - _squash_v * 24.0) * dt
	_squash = clampf(_squash + _squash_v * dt, 0.08, 1.7)
	_wobble = maxf(0.0, _wobble - dt * 4.0)
	var wide := 1.0 / sqrt(maxf(_squash, 0.3))
	_looks.scale = Vector3(wide, _squash, wide)
	var trembling := sin(st * 90.0) * shake + sin(st * 40.0) * _wobble * 0.22
	_looks.rotation = Vector3(lean, facing, trembling)
	_looks.position.y = lerpf(_looks.position.y, rise, 1.0 - exp(-(16.0 if state == S.KICK_WARN else 22.0) * dt))
	for l: Node3D in _legs: l.rotation.x = lerpf(l.rotation.x, legs, 1.0 - exp(-20.0 * dt))
	_blink = maxf(0.0, _blink - dt)
	var open := 0.1 if _blink > 0.0 else eye
	for e: Node3D in _eyes: e.scale = Vector3(1, open, 1) if open <= 1.0 else Vector3(open, open, open)
	_look_around()
	var mad := 0.55 if angry else 0.0
	var droop := 0.12 if state in [S.REST, S.STAGGER] else 0.0
	for i in _lids.size():
		var lid: Node3D = _lids[i]
		lid.rotation.z = (1.0 if i == 0 else -1.0) * mad
		lid.position.y = 0.9 - droop
	_mound_pose()
	_tick_flash(dt)

func _look_around() -> void:
	var off := 0.0
	if target != null and state != S.DISGUISE:
		var to := flat_to(target)
		off = clampf(angle_difference(facing, atan2(to.x, to.z)) * 0.06, -0.05, 0.05)
	for p: Node3D in _pupils: p.position.x = off

func _mound_pose() -> void:
	if not _mound.visible: return
	var big := 1.0
	var tremble := 0.0
	var tall := 1.0
	match state:
		S.DIG_IN: big = lerpf(0.4, 1.0, clampf(st / float(_k.dig_in), 0, 1))
		S.DIG: big = 1.0 + sin(st * 18.0) * 0.06
		S.DIG_HOLD:
			var k := clampf(st / float(_k.dig_hold), 0, 1)
			big = 1.0 + k * 0.5                                              # it swells and shakes: now
			tall = 1.0 + k * 0.8
			tremble = 0.06 + k * 0.08
	_mound.scale = Vector3(big, big * tall, big)
	_mound.position = Vector3(sin(st * 70.0) * tremble, 0.0, cos(st * 63.0) * tremble)

func _build() -> void:
	_body = _mesh(MobFx.ball(0.72, 1.1), Vector3(0, 0.6, 0), DIRT, null, true)
	# The sod it wears: lumpy, overhanging like a hat.
	_tufts.append(_mesh(MobFx.ball(0.76, 0.6), Vector3(0, 0.98, -0.05), SOD, null, true))
	_tufts.append(_mesh(MobFx.ball(0.5, 0.36), Vector3(-0.38, 0.86, 0.12), SOD, null, true))
	_tufts.append(_mesh(MobFx.ball(0.46, 0.34), Vector3(0.4, 0.9, -0.18), SOD, null, true))
	_tufts.append(_mesh(MobFx.ball(0.4, 0.3), Vector3(0.02, 0.86, 0.46), SOD, null, true))
	for i in 20:
		var a := i * 2.399
		var r := sqrt(i / 20.0) * 0.58
		var tuft := _mesh(MobFx.cone(0.05, 0.3), Vector3(cos(a) * r, 1.28 - r * r * 0.5, sin(a) * r - 0.06), Color("93a84a"))
		tuft.rotation = Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5)
	# A flower, stones in the dirt, roots hanging off the underside.
	_mesh(MobFx.ball(0.07, 0.14), Vector3(-0.3, 1.36, 0.05), Color("e8c85a"))
	for sp: Vector3 in [Vector3(0.55, 0.45, 0.35), Vector3(-0.5, 0.35, 0.4), Vector3(0.1, 0.3, -0.68), Vector3(-0.62, 0.55, -0.2)]:
		_mesh(MobFx.ball(0.1, 0.14), sp, Color("8a8478"))
	for rx: float in [-0.35, 0.0, 0.35]:
		var root := _mesh(MobFx.cone(0.04, 0.4), Vector3(rx, 0.1, -0.35), Color("4a3524"))
		root.rotation = Vector3(PI, 0, rx)
	for x: float in [-0.27, 0.27]:
		var eye := _pivot(Vector3(x, 0.78, 0.58))
		_eyes.append(eye)
		_mesh(MobFx.ball(0.14, 0.28), Vector3.ZERO, Color("efe3c2"), eye)
		_pupils.append(_mesh(MobFx.ball(0.065, 0.14), Vector3(0, 0, 0.11), Color("221a14"), eye))
		var lid := _pivot(Vector3(x, 0.9, 0.6))
		_mesh(MobFx.ball(0.17, 0.2), Vector3(0, 0.0, 0.0), SOD, lid)
		_lids.append(lid)
	# four root legs: two short front arms, two back legs
	for pos: Vector3 in [Vector3(-0.62, 0.34, 0.25), Vector3(0.62, 0.34, 0.25), Vector3(-0.55, 0.3, -0.2), Vector3(0.55, 0.3, -0.2)]:
		var leg := _pivot(pos)
		_mesh(MobFx.ball(0.2, 0.55), Vector3(0, -0.12, 0), Color("5a4330"), leg)
		_legs.append(leg)
	_mound = _pivot(Vector3.ZERO, self)
	_mesh(MobFx.ball(0.95, 0.8), Vector3(0, 0.0, 0), SOD, _mound)
	for i in 8:
		var a := i * 2.399
		var tuft := _mesh(MobFx.cone(0.05, 0.3), Vector3(cos(a) * 0.5, 0.3, sin(a) * 0.5), Color("93a84a"), _mound)
		tuft.rotation = Vector3(sin(a) * 0.4, 0, -cos(a) * 0.4)
	_mound.visible = false

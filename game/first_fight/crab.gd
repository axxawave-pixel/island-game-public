class_name Crab
extends Mob
## Shieldcrab: a porcelain crab whose big claw is a shield. Hits from the front bounce off (tink), so you have to roll round to its side.
## Warning: two loud claps, then it holds still with the claw up, then the claw pinch. Afterwards the claw hangs open and the shell is bare.

enum C { WALK, CLAP, PINCH, TIRED, BROKEN, DEAD }

const SHELL := Color("d9ceb4")
const SPECK := Color("8a6f4a")
const CLAW := Color("e6dcc2")
const CLAW_TIP := Color("b8703a")
const SMALL := Color("c99a62")
const LEGS := Color("a78558")

var state := C.WALK
var st := 0.0
var wait := 0.0
var _now := 0.0
var _side := 1.0
var _side_in := 2.0
var _cool := 1.5
var _taken := 0
var _steady_until := 0.0
var _claw: Node3D
var _jaw: Node3D
var _small: Node3D
var _eyes: Array = []
var _legs: Array = []
var _clap_at := -1.0
var _claps_done := 0
var _guard := 1.0                # 1 shield up in front, 0 claw hanging open
var _squash := 1.0
var _squash_v := 0.0
var _wobble := 0.0
var _hit_this_move: Array = []
var _jump_cool := 0.0
var _flip := 0.0
var _wake := 0.0

func setup(d: RulesData) -> void:
	_base_setup(d, "crab", d.files["first_fight"].crab.kind, float(d.files["first_fight"].crab.hp_mult))
	radius = 0.7
	_build()
	_side = 1.0 if randf() < 0.5 else -1.0
	facing = randf() * TAU
	_cool = randf_range(1.2, 2.2)

func _room_ok() -> bool:
	return state not in [C.PINCH, C.DEAD]

func is_guarding() -> bool:
	return state == C.WALK or state == C.CLAP

func _physics_process(dt: float) -> void:
	if freeze > 0.0:
		freeze -= dt
		return
	st += dt
	_now += dt
	_cool -= dt
	_jump_cool -= dt
	_pick()
	match state:
		C.WALK: _walk(dt)
		C.CLAP: _clap(dt)
		C.PINCH:
			_pinch_check()
			if st >= float(_k.pinch_dash):
				velocity.x = 0.0
				velocity.z = 0.0
				give_turn(float(_k.turn_gap))
				_go(C.TIRED, float(_k.pinch_rest))
		C.TIRED:
			_stop(dt, 18.0)
			_turn(dt, float(_k.turn_open))
			if st >= wait: _go(C.WALK)
		C.BROKEN:
			_stop(dt, 18.0)
			if st >= wait: _go(C.WALK)
		C.DEAD:
			_stop(dt)
			_die_step()
	if not is_on_floor(): velocity.y -= float(_k.gravity) * dt
	if global_position.y < -145.0: queue_free()
	move_and_slide()
	if state != C.DEAD:
		_step_up()
		_make_room(dt)
	_pose(dt)

func _go(s: C, w := 0.0) -> void:
	state = s
	st = 0.0
	wait = w
	if s == C.WALK:
		_cool = randf_range(0.4, 1.1)

func _turn(dt: float, rate: float) -> void:
	if target == null: return
	var to := flat_to(target)
	var want := atan2(to.x, to.z)
	var diff := angle_difference(facing, want)
	facing += clampf(diff, -rate * dt, rate * dt)

## Sideways walking, claw toward you. Circles you, keeps its distance, steps in when it has the turn.
func _walk(dt: float) -> void:
	if target == null:
		_stop(dt)
		return
	_turn(dt, float(_k.turn_guard))
	var to := flat_to(target)
	var d := to.length()
	var dir := to.normalized()
	_side_in -= dt
	if _side_in <= 0.0:
		_side = -_side
		_side_in = randf_range(1.5, 3.2)
	var want := dir.rotated(Vector3.UP, _side * PI * 0.5)
	if d > float(_k.keep_far): want = (want * 0.4 + dir).normalized()
	elif d < float(_k.keep_near): want = (want * 0.5 - dir).normalized()
	var sp: float = _k.speed
	if is_on_floor():
		velocity.x = move_toward(velocity.x, want.x * sp, 14.0 * dt)
		velocity.z = move_toward(velocity.z, want.z * sp, 14.0 * dt)
	if _cool <= 0.0 and d < 6.5 and turn_free():
		_start_clap()

func _start_clap() -> void:
	take_turn()
	_taken = 0
	_claps_done = 0
	_clap_at = -1.0
	_hit_this_move = []
	_go(C.CLAP)
	announce("clack")
	_claps_done = 1
	_clap_at = 0.0

func _clap(dt: float) -> void:
	_stop(dt, 20.0)
	var gap: float = _k.clap_gap
	var n: int = _k.clap_count
	var tracking := gap * float(n - 1)
	if st < tracking: _turn(dt, float(_k.turn_guard))
	if _claps_done < n and st >= gap * _claps_done:
		_claps_done += 1
		_clap_at = st
		sfx.emit("clack", global_position)
	if st >= tracking + float(_k.hold): _pinch()

func _pinch() -> void:
	_hit_this_move = []
	var dir := Vector3(sin(facing), 0, cos(facing))
	velocity = dir * float(_k.pinch_dist) / float(_k.pinch_dash)
	_squash_v = 4.0
	sfx.emit("claw", global_position)
	_go(C.PINCH)
	struck.emit(global_position)

func _pinch_check() -> void:
	for h: Node3D in get_tree().get_nodes_in_group("heroes"):
		var to := h.global_position - global_position
		var up := absf(to.y)
		to.y = 0
		if h in _hit_this_move or to.length() > float(_k.pinch_reach) or up > 1.0: continue
		if to.length() > 0.5 and Vector3(sin(facing), 0, cos(facing)).angle_to(to) > 1.2: continue
		_hit_this_move.append(h)
		hurt_hero(h, _k.dmg_pinch, to)

## It has to climb on a one-block step by itself; two high it walks round.
func _step_up() -> void:
	if is_on_floor() and is_on_wall() and _jump_cool <= 0.0 and state == C.WALK:
		velocity.y = sqrt(2.0 * float(_k.gravity) * float(_k.step_jump))
		_jump_cool = 0.8
		_squash_v = 3.0

# ---- being hit -----------------------------------------------------------------------------------------------------

func take_hit(dmg: int, push: Vector3, heavy: bool, stop: float) -> void:
	if state == C.DEAD: return
	var from := -push
	from.y = 0
	var front := true
	if from.length() > 0.01:
		front = Vector3(sin(facing), 0, cos(facing)).angle_to(from.normalized()) <= deg_to_rad(float(_k.guard_arc_deg))
	if is_guarding() and front:
		if heavy and _now >= _steady_until:
			_steady_until = _now + float(_k.guard_break_wait)    # the third hit knocks the shield aside, once in a while
			dmg = maxi(1, dmg / 2)
			give_turn(0.2)
			_go(C.BROKEN, float(_k.guard_break))
			velocity += push * 0.8
			sfx.emit("tink", global_position)
		else:
			freeze = stop
			_squash_v = -2.0
			_wobble = 0.6
			velocity += push * float(_k.block_push) * 0.3
			blocked.emit(global_position)
			sfx.emit("tink", global_position)
			MobFx.bits(get_parent(), global_position + Vector3.UP * 0.8 + from.normalized() * 0.8, Color("fff3d0"), 6, 3.5, 70.0, 0.7)
			_taken += 1
			if _taken >= int(_k.hits_before_pinch) and state == C.WALK and turn_free():
				_start_clap()                  # hammering the shield makes it answer
			return
	hp -= dmg
	freeze = stop
	_flash_on()
	_squash_v = -5.0
	_wobble = 1.0
	MobFx.bits(get_parent(), global_position + Vector3.UP * 0.7, SHELL, 6 if heavy else 4, 3.0, 80.0, 0.8)
	var f := 0.35
	if state == C.CLAP: f = 0.08
	velocity += push * (1.0 if heavy and f > 0.2 else f)
	if hp <= 0.0:
		dead = true
		hp = 0.0
		give_turn(0.0)
		collision_layer = 0
		_go(C.DEAD)
		died.emit(global_position)

func _die_step() -> void:
	_flip = minf(1.0, st / 0.35)
	if st > 0.7 and _looks.visible:
		_looks.visible = false
		var p := get_parent()
		var at := global_position + Vector3.UP * 0.5
		sfx.emit("pop", global_position)
		MobFx.bits(p, at, SHELL, 26, 5.0, 80.0, 1.2)
		MobFx.bits(p, at, SPECK, 10, 4.0, 80.0, 1.0)
		MobFx.bits(p, at + Vector3.UP * 0.3, CLAW, 2, 5.0, 40.0, 3.4)     # the big claw flies off
		MobFx.ring(p, global_position, SHELL, 0.8, 10, 3.0)
	if st > 0.9: queue_free()

# ---- body ----------------------------------------------------------------------------------------------------------

func _pose(dt: float) -> void:
	var goal := 1.0
	var lean := 0.0
	var shake := 0.0
	var guard := 1.0
	var jaw := 0.0
	match state:
		C.WALK:
			goal = 1.0 + sin(_now * 14.0) * 0.03 * minf(1.0, velocity.length())
		C.CLAP:
			goal = 0.85
			lean = -0.1
			guard = 1.0
			if st > float(_k.clap_gap) * float(int(_k.clap_count) - 1):
				shake = 0.03                                                    # HOLD: claw up, quivering
				goal = 0.75
				jaw = 0.5
		C.PINCH:
			guard = 0.0
			jaw = 0.9
			lean = 0.25
			goal = 0.8
		C.TIRED:
			guard = 0.0
			goal = 0.8 + sin(st * 8.0) * 0.03
			jaw = 0.5
		C.BROKEN:
			guard = 0.1
			shake = 0.05
			goal = 0.9
		C.DEAD:
			goal = 0.8
			shake = 0.05
	if _clap_at >= 0.0 and state == C.CLAP:
		var since := st - _clap_at
		jaw = maxf(jaw, 0.7 * clampf(1.0 - since / 0.14, 0.0, 1.0))
	_guard = lerpf(_guard, guard, 1.0 - exp(-14.0 * dt))
	_squash_v += ((goal - _squash) * 380.0 - _squash_v * 22.0) * dt
	_squash = clampf(_squash + _squash_v * dt, 0.3, 1.5)
	_wobble = maxf(0.0, _wobble - dt * 4.0)
	var wide := 1.0 / sqrt(maxf(_squash, 0.4))
	_looks.scale = Vector3(wide, _squash, wide)
	var tr := sin(st * 90.0) * shake + sin(st * 40.0) * _wobble * 0.18
	_looks.rotation = Vector3(lean, facing, tr + _flip * PI)
	_looks.position.y = _flip * 0.55
	_claw.rotation.y = lerpf(0.0, -1.35, 1.0 - _guard)
	_claw.position = Vector3(lerpf(-0.15, -1.0, 1.0 - _guard), 0.55, lerpf(0.95, 0.55, 1.0 - _guard))
	_jaw.rotation.x = jaw
	_small.rotation.x = -0.4 * sin(_now * 3.0) * 0.2 + (-0.7 if state == C.CLAP else 0.0)
	var walk := minf(1.0, velocity.length() / 2.0)
	for i in _legs.size():
		var l: Node3D = _legs[i]
		l.rotation.z = (0.55 if i % 2 == 0 else -0.55) * 0.0 + sin(_now * 16.0 + i * 1.3) * 0.3 * walk + (0.25 if state == C.DEAD else 0.0) * sin(_now * 30.0)
	var look_off := 0.0
	if target != null:
		var to := flat_to(target)
		look_off = clampf(angle_difference(facing, atan2(to.x, to.z)) * 0.3, -0.3, 0.3)
	for i in _eyes.size():
		var e: Node3D = _eyes[i]
		e.rotation.y = look_off + sin(_now * 1.3 + i * 2.1) * 0.15
		e.scale.y = 1.0 + (0.3 if state == C.CLAP else 0.0)
	_tick_flash(dt)

func _build() -> void:
	var shell := _mesh(MobFx.ball(0.8, 1.0), Vector3(0, 0.45, 0), SHELL, null, true)
	shell.scale = Vector3(1.25, 0.62, 0.9)
	var dome := _mesh(MobFx.ball(0.6, 0.7), Vector3(0, 0.68, -0.08), Color("c9a977"), null, true)     # darker shell top, speckled
	dome.scale = Vector3(1.35, 0.7, 0.95)
	for sp: Vector3 in [Vector3(0.4, 0.98, 0.0), Vector3(-0.3, 1.0, -0.3), Vector3(0.0, 1.02, -0.2), Vector3(0.65, 0.8, 0.25), Vector3(-0.65, 0.85, 0.15), Vector3(0.2, 0.98, 0.3), Vector3(-0.35, 0.95, 0.25)]:
		_mesh(MobFx.ball(0.09, 0.1), sp, SPECK)
	for x: float in [-0.2, 0.2]:
		var stalk := _pivot(Vector3(x, 0.8, 0.5))
		_mesh(MobFx.cone(0.04, 0.4), Vector3(0, 0.2, 0), LEGS, stalk).scale = Vector3(1, -1, 1)
		_mesh(MobFx.ball(0.11, 0.22), Vector3(0, 0.46, 0.02), Color("efe3c2"), stalk)
		_mesh(MobFx.ball(0.055, 0.11), Vector3(0, 0.46, 0.1), Color("221a14"), stalk)
		_eyes.append(stalk)
	# the shield: a big claw on a short arm, held up in front. Two jaws, orange tip, and a bright rim so it reads from far away.
	_claw = _pivot(Vector3(-0.15, 0.55, 0.95))
	var arm := _mesh(MobFx.ball(0.14, 0.5), Vector3(0.55, -0.15, -0.35), CLAW, _claw)
	arm.scale = Vector3(1, 1, 2.0)
	var palm := _mesh(MobFx.ball(0.5, 1.0), Vector3(0, 0.0, 0), CLAW, _claw, true)
	palm.scale = Vector3(1.25, 1.25, 0.55)
	var rim := _mesh(MobFx.ball(0.52, 1.04), Vector3(0, 0.0, -0.05), CLAW_TIP, _claw)
	rim.scale = Vector3(1.32, 1.32, 0.45)
	_jaw = _pivot(Vector3(0, 0.3, 0.12), _claw)
	var jaw_mesh := _mesh(MobFx.ball(0.3, 0.6), Vector3(0, 0.2, 0.05), CLAW, _jaw)
	jaw_mesh.scale = Vector3(1.4, 1.0, 0.7)
	_mesh(MobFx.cone(0.14, 0.34), Vector3(-0.28, 0.42, 0.05), CLAW_TIP, _jaw)
	_mesh(MobFx.cone(0.14, 0.34), Vector3(0.28, 0.42, 0.05), CLAW_TIP, _jaw)
	_small = _pivot(Vector3(0.75, 0.45, 0.7))
	_mesh(MobFx.ball(0.2, 0.4), Vector3(0, 0, 0.22), SMALL, _small).scale = Vector3(0.8, 0.8, 1.3)
	_mesh(MobFx.cone(0.08, 0.25), Vector3(0, 0, 0.5), CLAW_TIP, _small).rotation.x = PI / 2
	# eight bent legs, splayed so the silhouette says crab
	for i in 8:
		var side := -1.0 if i < 4 else 1.0
		var leg := _pivot(Vector3(side * 0.8, 0.3, -0.5 + (i % 4) * 0.33))
		var up := _mesh(MobFx.ball(0.05, 0.5), Vector3(side * 0.25, 0.1, 0), LEGS, leg)
		up.rotation.z = side * -0.9
		var down := _mesh(MobFx.ball(0.045, 0.5), Vector3(side * 0.62, -0.05, 0), LEGS, leg)
		down.rotation.z = side * 0.35
		_legs.append(leg)

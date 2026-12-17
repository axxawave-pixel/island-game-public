class_name Hero
extends CharacterBody3D
## One player. Reads only `wish` and `input`, so a person, a test or the network can drive it.

signal swung(n: int)
signal landed_hit(enemy: Node3D, damage: int, heavy: bool)
signal dodged_hit
signal was_hit(damage: int)
signal went_down
signal rolled

enum S { MOVE, SWING, DODGE, HURT, DOWN }

var data: RulesData
var combat: CombatRules
var input: InputSteps
var wish := Vector3.ZERO          # where the player wants to go, length 0..1
var lock_target: Node3D
var level := 1
var hp := 0.0
var hp_max := 0.0
var state := S.MOVE
var st := 0.0                     # time in this state
var now := 0.0
var freeze := 0.0                 # hit freeze: only this body stops, never the world
var safe_until := 0.0
var facing := 0.0
var swing_i := 0
var swing_hit: Array = []
var dodge_dir := Vector3.FORWARD
var dodge_ready := 0.0
var home := Vector3(0, 1, 4)       # where he comes back after falling off
var fall_y := -12.0
var digging := false               # swings his tool while true
var climb_left := 0.0             # meters still to go up the side of a block
var climb_speed := 0.0            # how fast he goes forward while going up
var carry := 0.0                  # time left being carried over the edge of a block
var body: HeroBody
var _f: Dictionary

func setup(d: RulesData) -> void:
	data = d
	_f = d.files["first_fight"]
	combat = CombatRules.new(d)
	input = InputSteps.new(d)
	hp_max = combat.player_hp(level)
	hp = hp_max
	collision_layer = 2                      # only blocks stop him, never enemies or friends
	collision_mask = 1
	var shape := CollisionShape3D.new()
	var cap := CylinderShape3D.new()
	cap.radius = 0.34
	cap.height = _f.hero.height
	shape.shape = cap
	shape.position.y = cap.height * 0.5
	add_child(shape)
	body = HeroBody.new()
	add_child(body)
	body.build(d)
	add_to_group("heroes")

func _physics_process(dt: float) -> void:
	now += dt
	if freeze > 0.0:
		freeze -= dt
		return
	st += dt
	input.ground(is_on_floor(), now)
	match state:
		S.MOVE: _move(dt)
		S.SWING: _swing(dt)
		S.DODGE: _dodge(dt)
		S.HURT:
			_slow(dt, 14.0)
			if st >= _f.hurt.time: _go(S.MOVE)
		S.DOWN:
			_slow(dt, 14.0)
			if st >= _f.hero.respawn_s: get_up()
	_fall(dt)
	var down := -velocity.y
	var flying := not is_on_floor()
	move_and_slide()
	if flying and is_on_floor() and down > 2.5: body.land(down)
	body.pose(self, dt)

func _go(s: S) -> void:
	state = s
	st = 0.0
	climb_left = 0.0
	carry = 0.0

func _move(dt: float) -> void:
	var h: Dictionary = _f.hero
	var want: Vector3 = wish * float(h.run)
	var rate: float = h.accel if wish.length() > 0.05 else h.stop
	if not is_on_floor(): rate = h.air_accel
	# the push of a roll carries on into the run and fades slowly, so rolling is a way to travel
	if wish.length() > 0.05 and Vector2(velocity.x, velocity.z).length() > float(h.run) + 0.1 and Vector3(velocity.x, 0, velocity.z).normalized().dot(wish.normalized()) > 0.5: rate = _f.dodge.glide
	var flat := Vector3(velocity.x, 0, velocity.z).move_toward(want, rate * dt)
	velocity.x = flat.x
	velocity.z = flat.z
	if is_instance_valid(lock_target) and is_on_floor(): _turn(lock_target.global_position - global_position, dt, h.turn)
	elif wish.length() > 0.05: _turn(wish, dt, h.turn)
	if input.use_jump(now):
		velocity.y = sqrt(2.0 * float(h.gravity) * float(h.jump_height))
	if _try_dodge(): return
	if input.use("attack", now, is_on_floor()): _start_swing(0)

func _start_swing(i: int) -> void:
	swing_i = i
	swing_hit = []
	_go(S.SWING)
	var dir := wish
	var near := _aim_help()
	if near != null: dir = near.global_position - global_position
	dir.y = 0
	if dir.length() > 0.1: facing = atan2(dir.x, dir.z)
	swung.emit(i)

## The locked enemy, or the closest one roughly in front.
func _aim_help() -> Node3D:
	if is_instance_valid(lock_target) and global_position.distance_to(lock_target.global_position) < 5.0:
		return lock_target
	var look := wish if wish.length() > 0.1 else forward()
	var best: Node3D = null
	var best_d := 3.4
	for e: Node3D in get_tree().get_nodes_in_group("enemies"):
		var to := e.global_position - global_position
		to.y = 0
		if not e.is_dead() and to.length() < best_d and look.angle_to(to) < 1.2:
			best = e
			best_d = to.length()
	return best

func _swing(dt: float) -> void:
	var s: Dictionary = _f.sword[swing_i]
	if st < s.hit_to:
		var v: Vector3 = forward() * float(s.step)
		var near := _aim_help()
		if near != null and global_position.distance_to(near.global_position) < 1.3: v = Vector3.ZERO
		velocity.x = v.x
		velocity.z = v.z
	else:
		_slow(dt, 30.0)
	if st >= s.hit_from and st <= s.hit_to + dt: _hit_check(s)
	if st >= s.dodge_from and _try_dodge(): return
	if st >= s.next_from and swing_i < 2 and input.use("attack", now):
		_start_swing(swing_i + 1)
		return
	if st >= s.time: _go(S.MOVE)

func _hit_check(s: Dictionary) -> void:
	for e: Node3D in get_tree().get_nodes_in_group("enemies"):
		if e in swing_hit or e.is_dead(): continue
		var to := e.global_position - global_position
		var up := absf(to.y)
		to.y = 0
		if up > 1.9 or to.length() > float(s.reach) + e.radius: continue
		if to.length() > 0.6 and forward().angle_to(to) > deg_to_rad(float(s.arc_deg)) * 0.5: continue
		swing_hit.append(e)
		var one := combat.hit_damage(level, 1.0, e.level, false, randf(), randf())
		var mult := float(data.files["attacks"][s.attack].dmg1) / data.num("player.hitBase")
		var dmg := maxi(1, roundi(one * mult))
		var heavy := swing_i == 2
		freeze = s.freeze
		e.take_hit(dmg, forward() * float(s.push), heavy, s.freeze)
		landed_hit.emit(e, dmg, heavy)

func _try_dodge() -> bool:
	if now < dodge_ready or not is_on_floor() or not input.use("dodge", now): return false
	dodge_dir = wish.normalized() if wish.length() > 0.1 else -forward()
	if wish.length() > 0.1: facing = atan2(dodge_dir.x, dodge_dir.z)
	_go(S.DODGE)
	rolled.emit()
	return true

func _dodge(dt: float) -> void:
	var d: Dictionary = _f.dodge
	var k := clampf(st / float(d.time), 0.0, 1.0)
	var speed := float(d.distance) / float(d.time) * (1.35 - 0.7 * k)   # a push at the start, still faster than running at the end
	if climb_left > 0.0:                                                # going up costs him speed
		speed = climb_speed
		velocity.y = float(d.climb_speed)
		climb_left -= velocity.y * dt
		if climb_left <= 0.0: carry = 0.13
	elif carry > 0.0:
		carry -= dt
		speed = maxf(speed, 4.5)
		velocity.y = 0.0
	else:
		_look_for_step()
	velocity.x = dodge_dir.x * speed
	velocity.z = dodge_dir.z * speed
	var busy := climb_left > 0.0 or carry > 0.0
	if st >= d.attack_from and not busy and input.use("attack", now):
		dodge_ready = now + float(d.wait)
		_start_swing(0)
	elif st >= d.time and not busy:
		dodge_ready = now + float(d.wait)
		_go(S.MOVE)

## Rolling at a block one high takes him up and over its edge, and on up stairs. Two high stops him.
## He really travels up past the block, he is never put on top of it. Only blocks count, not enemies or friends.
func _look_for_step() -> void:
	if velocity.y > 0.1 or velocity.y < -3.0: return
	var d: Dictionary = _f.dodge
	var wall := KinematicCollision3D.new()
	if not test_move(global_transform, dodge_dir * float(d.climb_look), wall) or not wall.get_collider() is StaticBody3D: return
	var up := Vector3.UP * float(d.step_up)
	if test_move(global_transform, up): return
	var gap := wall.get_travel().length()
	var over := global_transform.translated(up)
	var onto := dodge_dir * (gap + 0.42)                        # far enough that he really stands on it
	if test_move(over, onto): return
	var hit := KinematicCollision3D.new()
	if not test_move(over.translated(onto), -up, hit) or not hit.get_collider() is StaticBody3D: return
	climb_left = up.y + hit.get_travel().y + 0.02
	if climb_left < 0.05:
		climb_left = 0.0
		return
	climb_speed = maxf(gap / (climb_left / float(d.climb_speed)), 0.5)   # reaches the edge just as he is high enough

func is_safe() -> bool:
	return state == S.DOWN or now < safe_until or (state == S.DODGE and st >= _f.dodge.safe_from and st <= _f.dodge.safe_to)

## Decided on this player's own PC. Returns false if it missed.
func take_hit(kind: String, enemy_level: int, push: Vector3) -> bool:
	if is_safe():
		if state == S.DODGE: dodged_hit.emit()
		return false
	var dmg := combat.damage_taken(kind, enemy_level, level, 1.0, false)
	hp = maxf(0.0, hp - dmg)
	velocity += push.normalized() * float(_f.hurt.push)
	freeze = 0.05
	safe_until = now + float(_f.hurt.safe)
	body.flash()
	was_hit.emit(dmg)
	_go(S.DOWN if hp <= 0.0 else S.HURT)
	if hp <= 0.0: went_down.emit()
	return true

func get_up() -> void:
	hp = hp_max
	safe_until = now + 1.5
	_go(S.MOVE)

func forward() -> Vector3:
	return Vector3(sin(facing), 0, cos(facing))

func _turn(dir: Vector3, dt: float, rate: float) -> void:
	facing = lerp_angle(facing, atan2(dir.x, dir.z), 1.0 - exp(-rate * dt))

func _slow(dt: float, rate: float) -> void:
	velocity.x = move_toward(velocity.x, 0, rate * dt)
	velocity.z = move_toward(velocity.z, 0, rate * dt)

func _fall(dt: float) -> void:
	if not is_on_floor() and not (state == S.DODGE and (climb_left > 0.0 or carry > 0.0)):
		velocity.y -= float(_f.hero.gravity) * (float(_f.hero.fall_mult) if velocity.y < 0 else 1.0) * dt
	if global_position.y < fall_y:
		global_position = home
		velocity = Vector3.ZERO
		reset_physics_interpolation()

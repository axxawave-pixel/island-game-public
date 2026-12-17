class_name FightCamera
extends Camera3D
## Mouse turns at once, only following is smooth. Lock-on keeps the hero and the enemy in view.

var hero: Hero
var yaw := 0.0
var pitch := -0.28
var shake := 0.0
var _at := Vector3.ZERO
var _push := 0.0
var _c: Dictionary

func setup(h: Hero, d: RulesData) -> void:
	hero = h
	_c = d.files["first_fight"].camera
	pitch = _c.pitch
	_at = h.global_position
	process_mode = Node.PROCESS_MODE_ALWAYS          # so the settings menu shows camera changes at once
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func flat_basis() -> Basis:
	return Basis(Vector3.UP, yaw)

func toggle_lock() -> void:
	if is_instance_valid(hero.lock_target):
		hero.lock_target = null
		return
	var best := float(_c.lock_range)
	for e: Node3D in get_tree().get_nodes_in_group("enemies"):
		var to := e.global_position - hero.global_position
		var score := to.length() * (1.0 + (-global_basis.z).angle_to(to))
		if not e.is_dead() and to.length() < float(_c.lock_range) and score < best * 2.0:
			best = score * 0.5
			hero.lock_target = e

func _process(dt: float) -> void:
	if hero == null: return
	# Field of view is the number players know: across a normal 16:9 screen. Godot wants it up and down.
	fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(float(GameSettings.of("fov"))) * 0.5) * 9.0 / 16.0))
	_push = lerpf(_push, 1.0 if hero.state == Hero.S.DODGE else 0.0, 1.0 - exp(-(14.0 if hero.state == Hero.S.DODGE else 5.0) * dt))
	fov += _push * float(_c.roll_fov)                  # the view opens up a little: you feel the speed
	var m := hero.input.take_mouse() * float(_c.mouse) * GameSettings.part("mouse")
	var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down") * float(_c.stick) * GameSettings.part("stick") * dt
	if get_tree().paused:
		m = Vector2.ZERO
		stick = Vector2.ZERO
	var flip := Vector2(-1.0 if GameSettings.of("flip_x") else 1.0, -1.0 if GameSettings.of("flip_y") else 1.0)
	m *= flip
	stick *= flip
	yaw -= m.x + stick.x
	pitch = clampf(pitch - m.y - stick.y, _c.pitch_min, _c.pitch_max)
	var t := hero.lock_target
	if t != null and (not is_instance_valid(t) or t.is_dead()):
		hero.lock_target = null
	elif t != null:
		var to := t.global_position - hero.global_position
		if to.length() > 1.0: yaw = lerp_angle(yaw, atan2(-to.x, -to.z), 1.0 - exp(-float(_c.lock_turn) * dt))
	var want := hero.get_global_transform_interpolated().origin
	var follow := lerpf(45.0, 7.0, pow(GameSettings.part("smooth"), 0.5))      # 50% is about 18
	if _at.distance_to(want) < 6.0:
		var up := lerpf(_at.y, want.y, 1.0 - exp(-7.0 * dt))     # steps and stairs glide, they never jerk the view
		_at = _at.lerp(want, 1.0 - exp(-follow * dt))
		_at.y = up
	else:
		_at = want
	var look := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var from := _at + Vector3.UP * float(_c.height)
	var to_cam := from + look * Vector3(float(_c.side) + GameSettings.part("shoulder") * 1.6, 0, float(_c.distance) * GameSettings.part("distance"))
	var q := PhysicsRayQueryParameters3D.create(from, to_cam, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit: to_cam = from.lerp(to_cam, maxf(0.15, from.distance_to(hit.position) / from.distance_to(to_cam) - 0.05))
	shake = move_toward(shake, 0.0, dt * 1.6)
	var s := shake * shake * float(_c.shake) * GameSettings.part("shake")
	global_transform = Transform3D(look, to_cam + look * Vector3(randf_range(-s, s), randf_range(-s, s), 0))

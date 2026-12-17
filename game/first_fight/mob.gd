class_name Mob
extends CharacterBody3D
## What every enemy of the first island shares: health, picking a hero, the turn rule (two enemies never hit within 0.3 s of each other),
## a sound before every attack, shuffling out of bodies, the hit flash.

signal warned(at: Vector3, onscreen: bool)    # every attack announces itself: sound at the body, louder if you cannot see it
signal landed(at: Vector3)                    # something heavy hit the ground: camera nudges by distance
signal struck(at: Vector3)                    # the moment damage is checked
signal sfx(id: String, at: Vector3)
signal blocked(at: Vector3)
signal died(at: Vector3)

var data: RulesData
var level := 1
var radius := 0.65
var hp := 0.0
var hp_max := 0.0
var dead := false
var freeze := 0.0
var target: Node3D
var facing := 0.0
var committed := false            # holds the attack turn: from the first warning to the end of the hit
var free_at := 0.0                # nobody else may start a warning before this time
var _k: Dictionary
var _looks: Node3D
var _flash := 0.0
var _flash_nodes: Array = []

static func clock() -> float:
	return Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)

func is_dead() -> bool:
	return dead

func looks_up() -> float:
	return _looks.position.y if _looks != null else 0.0

func _base_setup(d: RulesData, key: String, kind_hp: String, hp_mult: float) -> void:
	data = d
	_k = d.files["first_fight"][key]
	hp_max = CombatRules.new(d).enemy_hp(kind_hp, level) * hp_mult
	hp = hp_max
	collision_layer = 4                      # bodies pass through each other: only blocks stop anyone
	collision_mask = 1
	var c := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = radius
	c.shape = s
	c.position.y = radius
	add_child(c)
	_looks = Node3D.new()
	add_child(_looks)
	add_to_group("enemies")

## Closest hero still standing. Works for one or four.
func _pick() -> void:
	target = null
	var best := 40.0
	for h: Node3D in get_tree().get_nodes_in_group("heroes"):
		var d := global_position.distance_to(h.global_position)
		if h.state != Hero.S.DOWN and d < best:
			best = d
			target = h

func flat_to(t: Node3D) -> Vector3:
	var to := t.global_position - global_position
	to.y = 0
	return to

## True when nobody else is attacking or just did. Call before starting any warning.
func turn_free() -> bool:
	var now := clock()
	for o: Node in get_tree().get_nodes_in_group("enemies"):
		if o != self and o is Mob and not o.dead and (o.committed or now < o.free_at): return false
	return true

func take_turn() -> void:
	committed = true

## gap: seconds after the hit when the next enemy may start its warning.
func give_turn(gap: float) -> void:
	committed = false
	free_at = clock() + gap

func onscreen() -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(global_position + Vector3.UP) and not cam.is_position_behind(global_position)

## Sound before every attack. Out of sight it is a different, louder cry, so nothing hits you from off screen in silence.
func announce(id: String) -> void:
	var seen := onscreen()
	warned.emit(global_position, seen)
	sfx.emit(id if seen else "warn_far", global_position)

func hurt_hero(h: Node3D, kind: String, push: Vector3) -> bool:
	var to := push
	to.y = 0
	if to.length() < 0.1: to = Vector3(sin(facing), 0, cos(facing))
	return h.take_hit(kind, level, to)

func _stop(dt: float, rate := 22.0) -> void:
	if is_on_floor():
		velocity.x = move_toward(velocity.x, 0, rate * dt)
		velocity.z = move_toward(velocity.z, 0, rate * dt)

func _face(dt: float, rate: float) -> void:
	if target == null: return
	var to := target.global_position - global_position
	facing = lerp_angle(facing, atan2(to.x, to.z), 1.0 - exp(-rate * dt))

func _room_ok() -> bool:
	return true

## Nobody bumps into anybody, but on the ground it politely shuffles out of a hero or another enemy instead of standing inside them.
func _make_room(dt: float) -> void:
	if not is_on_floor() or not _room_ok(): return
	for other: Node3D in get_tree().get_nodes_in_group("heroes") + get_tree().get_nodes_in_group("enemies"):
		if other == self: continue
		var away := global_position - other.global_position
		if absf(away.y) > 1.2: continue
		away.y = 0.0
		var gap := away.length()
		if gap > 0.75: continue
		if gap < 0.01: away = Vector3(sin(get_instance_id()), 0, cos(get_instance_id()))
		move_and_collide(away.normalized() * (0.75 - gap) * 6.0 * dt)

func _tick_flash(dt: float) -> void:
	if _flash > 0.0:
		_flash -= dt
		if _flash <= 0.0:
			for n: MeshInstance3D in _flash_nodes: n.material_overlay = null

func _flash_on() -> void:
	_flash = 0.09
	for n: MeshInstance3D in _flash_nodes: n.material_overlay = MobFx.flash()

func _mesh(m: Mesh, at: Vector3, c: Color, parent: Node3D = null, flashes := false) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = m
	n.material_override = MobFx.mat(c)
	(parent if parent != null else _looks).add_child(n)
	n.position = at
	if flashes: _flash_nodes.append(n)
	return n

func _pivot(at: Vector3, parent: Node3D = null) -> Node3D:
	var n := Node3D.new()
	(parent if parent != null else _looks).add_child(n)
	n.position = at
	return n

## Overridden by each enemy.
func take_hit(_dmg: int, _push: Vector3, _heavy: bool, _stop: float) -> void:
	pass

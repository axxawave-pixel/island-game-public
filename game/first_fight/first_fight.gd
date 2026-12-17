extends Node3D
## The first fight: one hero, one Turfhopper. Run this scene to play.

var data: RulesData
var hero: Hero
var cam: FightCamera
var hud: FightHud
var bot := false                 # tests drive the hero themselves
var beaten := 0
var sounds: FightSounds
var menu: SettingsMenu
var _sun: DirectionalLight3D
var _env: Environment
var _grass: ShaderMaterial
var _blades: MultiMesh
var _respawn := 0.0
var round_i := 0
var _lead: Mob
var _pending_join := ""
var _join_hp := 0.6
var _join_clock := 0.0
var rounds_on := true
var _waiting := false

func _ready() -> void:
	data = RulesData.load_dir()
	_keys()
	if DisplayServer.get_name() != "headless" and not bot: GameSettings.open()
	_world()
	sounds = FightSounds.new()
	add_child(sounds)
	hero = Hero.new()
	add_child(hero)
	hero.setup(data)
	hero.global_position = Vector3(0, 0.1, 5)
	hero.facing = PI
	hero.reset_physics_interpolation()
	cam = FightCamera.new()
	add_child(cam)
	cam.setup(hero, data)
	cam.make_current()
	hud = FightHud.new()
	hud.hero = hero
	hud.cam = cam
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	menu = SettingsMenu.new()
	layer.add_child(menu)
	menu.opened.connect(func() -> void:
		get_tree().paused = true                 # fine while you play alone; with friends the world must keep going
		if GameSettings.live: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE)
	menu.closed.connect(func() -> void:
		get_tree().paused = false
		hero.input.take_mouse()
		if GameSettings.live: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	menu.quit_pressed.connect(func() -> void: get_tree().quit())
	GameSettings.hub.changed.connect(_picture)
	_picture("")
	hero.landed_hit.connect(func(e: Node3D, dmg: int, heavy: bool) -> void:
		cam.shake = 0.32 if heavy else 0.18
		_rumble(0.5 if heavy else 0.2, 0.12)
		if GameSettings.of("lock_on_hit") and not is_instance_valid(hero.lock_target) and not e.is_dead(): hero.lock_target = e
		sounds.play("heavy" if heavy else "hit", e.global_position)
		hud.number(e.global_position + Vector3.UP * 1.5, str(dmg), heavy))
	hero.was_hit.connect(func(_d: int) -> void:
		cam.shake = 0.45
		_rumble(0.9, 0.25)
		sounds.play("hurt", hero.global_position))
	hero.swung.connect(func(_n: int) -> void: sounds.play("swing", hero.global_position))
	hero.rolled.connect(func() -> void: sounds.play("dodge", hero.global_position))
	if DisplayServer.get_name() != "headless" and not bot:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## Starts one enemy of a kind ("hopper" or "crab") somewhere on the far side of the arena.
func spawn(kind := "hopper") -> Mob:
	var e: Mob = Hopper.new() if kind == "hopper" else Crab.new()
	add_child(e)
	e.setup(data)
	var f: Dictionary = data.files["first_fight"].fight
	e.global_position = Vector3(randf_range(-float(f.spread_x), float(f.spread_x)), 0.2, float(f.spawn_z))
	e.reset_physics_interpolation()
	e.sfx.connect(func(id: String, at: Vector3) -> void: sounds.play(id, at))
	e.landed.connect(func(at: Vector3) -> void:
		cam.shake = maxf(cam.shake, clampf(0.62 - at.distance_to(hero.global_position) * 0.045, 0.0, 0.6)))
	e.blocked.connect(func(_at: Vector3) -> void: cam.shake = maxf(cam.shake, 0.1))
	e.died.connect(func(at: Vector3) -> void:
		beaten += 1
		if e == _lead: _lead = null
		_bits(at + Vector3.UP * 0.5, Color("93a84a"), 20, 5.5))
	return e

## Rounds from data: some enemies start, another joins once the first is hurt (or after a while).
func _run_rounds(dt: float) -> void:
	var f: Dictionary = data.files["first_fight"].fight
	var alive := get_tree().get_nodes_in_group("enemies").filter(func(n: Node) -> bool: return not n.is_dead())
	if alive.is_empty():
		_pending_join = ""
		if not _waiting:
			_waiting = true
			_respawn = 0.0 if round_i == 0 else float(f.respawn)
		_respawn -= dt
		if _respawn <= 0.0:
			_waiting = false
			var r: Dictionary = f.rounds[round_i % f.rounds.size()]
			round_i += 1
			_lead = null
			for k: String in r.start: _lead = spawn(k)
			_pending_join = r.join
			_join_hp = float(r.join_hp)
			_join_clock = 0.0
	elif _pending_join != "":
		_join_clock += dt
		var low: bool = _lead != null and is_instance_valid(_lead) and _lead.hp / _lead.hp_max <= _join_hp
		if low or _join_clock > float(f.join_after_s):
			spawn(_pending_join)
			_pending_join = ""

func _input(ev: InputEvent) -> void:
	if bot or hero == null: return
	var t := hero.now
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: hero.input.mouse_moved(ev.relative)
	for a: String in ["jump", "dodge", "attack"]:
		if ev.is_action_pressed(a) and not ev.is_echo(): hero.input.press(a, t)
	if ev.is_action_pressed("lock"): cam.toggle_lock()
	if ev.is_action_pressed("free_mouse"): menu.open()
	elif ev is InputEventMouseButton and ev.pressed: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT: GameSettings.looked_away(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN: GameSettings.looked_away(false)
	elif what == NOTIFICATION_WM_CLOSE_REQUEST: GameSettings.save()

func _rumble(strong: float, time: float) -> void:
	var v := GameSettings.part("rumble") * strong
	if v > 0.0 and GameSettings.live: Input.start_joy_vibration(0, v * 0.6, v, time)

## Puts the picture settings on this scene. Called again for every change.
func _picture(id: String) -> void:
	if not id in ["", "shadows", "light", "edges", "grass", "sharpness", "brightness"]: return
	var sh: Dictionary = GameSettings.info().shadows[GameSettings.of("shadows")]
	_sun.directional_shadow_max_distance = sh.far
	RenderingServer.directional_shadow_atlas_set_size(int(sh.size), true)
	_env.ssao_enabled = true
	var ao: int = {"low": RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, "medium": RenderingServer.ENV_SSAO_QUALITY_LOW, "high": RenderingServer.ENV_SSAO_QUALITY_MEDIUM}[GameSettings.of("light")]
	RenderingServer.environment_set_ssao_quality(ao, true, 0.5, 2, 50, 300)
	_env.adjustment_enabled = GameSettings.of("brightness") != 100.0
	_env.adjustment_brightness = GameSettings.part("brightness")
	_blades.visible_instance_count = int(_blades.instance_count * GameSettings.part("grass"))
	var v := get_viewport()
	v.scaling_3d_scale = GameSettings.part("sharpness")
	var edges: String = GameSettings.of("edges")
	v.msaa_3d = {"fxaa": Viewport.MSAA_DISABLED, "msaa2": Viewport.MSAA_2X, "msaa4": Viewport.MSAA_4X}[edges]
	v.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if edges == "fxaa" else Viewport.SCREEN_SPACE_AA_DISABLED

func _physics_process(dt: float) -> void:
	if not bot:
		var v := Input.get_vector("left", "right", "forward", "back")
		hero.wish = cam.flat_basis() * Vector3(v.x, 0, v.y)
	if rounds_on: _run_rounds(dt)

func _bits(at: Vector3, c: Color, n: int, speed: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = n
	p.lifetime = 0.6
	p.direction = Vector3.UP
	p.spread = 75.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var m := HeroBody._ball(0.07, 0.12)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.roughness = 1.0
	m.surface_set_material(0, mat)
	p.mesh = m
	add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)

func _world() -> void:
	var sun := DirectionalLight3D.new()
	_sun = sun
	sun.rotation = Vector3(-1.05, 0.6, 0)
	sun.light_color = Color("fff0d2")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	_env = env
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("5f93b8")
	sm.sky_horizon_color = Color("e9dcbc")
	sm.ground_horizon_color = Color("e9dcbc")
	sm.ground_bottom_color = Color("a9b79a")
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	we.environment = env
	add_child(we)
	_block(Vector3(44, 4, 44), Vector3(0, -2, 0), Color("4a5c22"))
	for b: Array in [[4, 1, 3, 9, -6], [2, 2, 2, 11, -7], [5, 1, 2, -11, 2], [2, 1, 2, -6, -10], [3, 2, 2, -13, 1], [1, 1, 1, 5, 9]]:
		_block(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[1] * 0.5, b[4]), Color("8b7a5c"))
	var blade := PlaneMesh.new()
	blade.size = Vector2(0.1, 0.34)
	blade.orientation = PlaneMesh.FACE_Z
	blade.center_offset = Vector3(0, 0.17, 0)
	_grass = ShaderMaterial.new()
	_grass.shader = load("res://game/first_fight/grass.gdshader")
	blade.material = _grass
	var mm := MultiMesh.new()
	_blades = mm
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = blade
	mm.instance_count = 110000
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in mm.instance_count:
		var s := rng.randf_range(0.6, 1.25)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(rng.randf_range(-21.8, 21.8), 0, rng.randf_range(-21.8, 21.8))))
	var g := MultiMeshInstance3D.new()
	g.multimesh = mm
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)

func _block(size: Vector3, at: Vector3, c: Color) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var m := MeshInstance3D.new()
	m.mesh = HeroBody._box(size)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.roughness = 1.0
	m.material_override = mat
	body.add_child(m)
	add_child(body)
	body.position = at

func _keys() -> void:
	var keys := {"forward": [KEY_W], "back": [KEY_S], "left": [KEY_A], "right": [KEY_D], "jump": [KEY_SPACE], "dodge": [KEY_SHIFT], "attack": [], "lock": [KEY_Q], "free_mouse": [KEY_ESCAPE], "look_left": [], "look_right": [], "look_up": [], "look_down": []}
	var pad := {"jump": JOY_BUTTON_A, "dodge": JOY_BUTTON_B, "attack": JOY_BUTTON_X, "lock": JOY_BUTTON_RIGHT_STICK, "free_mouse": JOY_BUTTON_START}
	var axes := {"left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0], "forward": [JOY_AXIS_LEFT_Y, -1.0], "back": [JOY_AXIS_LEFT_Y, 1.0], "look_left": [JOY_AXIS_RIGHT_X, -1.0], "look_right": [JOY_AXIS_RIGHT_X, 1.0], "look_up": [JOY_AXIS_RIGHT_Y, -1.0], "look_down": [JOY_AXIS_RIGHT_Y, 1.0]}
	for a: String in keys:
		if InputMap.has_action(a): continue
		InputMap.add_action(a, 0.2)
		for k: Key in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
		if pad.has(a):
			var e := InputEventJoypadButton.new()
			e.button_index = pad[a]
			InputMap.action_add_event(a, e)
		if axes.has(a):
			var e := InputEventJoypadMotion.new()
			e.axis = axes[a][0]
			e.axis_value = axes[a][1]
			InputMap.action_add_event(a, e)
	if InputMap.action_get_events("attack").size() < 2:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", e)

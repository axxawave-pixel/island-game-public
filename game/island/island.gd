extends "res://game/first_fight/first_fight.gd"
## Map 1: a floating island you can run over, fight on and dig all the way through.
## The fight, camera, settings and screen come from first_fight.gd; this adds the land.

var land := IslandLand.new()
var tool := 0                              # 0 sword, 1 pickaxe, 2 and up: a block from the bag
var bag := {}                              # block number -> how many
var slots: Array[int] = []                 # block numbers in the order you found them
var bar: IslandBar
var sack: IslandBag
var portal: IslandPortal
var mobs_wanted := 4
var _tiles: Array = []
var _chunks := {}                          # Vector3i -> MeshInstance3D
var _tris := {}                            # Vector3i -> collision triangles
var _bodies := {}                          # Vector3i -> StaticBody3D
var _block_mat: ShaderMaterial
var _grass_of := {}                        # Vector2i -> [grass, flowers]
var _blade: Mesh
var _flower: Mesh
var _tree_nodes := {}                      # Vector3i of the lowest trunk block -> [multimesh, index, kind]
var _tree_of := {}                         # trunk block -> lowest trunk block
var _tree_mesh: Array = []
var _aim: MeshInstance3D
var _aim_at := Vector3i(0, 999, 0)
var _aim_next := Vector3i.ZERO
var _dug := 0.0
var _pick: Node3D
var _lamp: OmniLight3D
var _dark := 0.0
var _thin := false
var _jobs: Array = []                      # [task id, chunk, result holder]
var _want := {}                            # chunks changed again while their mesh was being made
var _mob_wait := 1.0
var load_ms := 0

func _ready() -> void:
	rounds_on = false                          # the island keeps its own mobs around you
	super()
	var s: Array = land.info.spawn
	hero.home = Vector3(s[0] + 0.5, land.ground(s[0], s[1]) + 0.2, s[1] + 0.5)
	hero.fall_y = IslandLand.LOW - 25.0
	hero.global_position = hero.home
	hero.facing = PI
	hero.reset_physics_interpolation()
	cam.yaw = 0.0
	cam._at = hero.home
	_pick = IslandProps.pickaxe()
	hero.body.sword.get_parent().add_child(_pick)
	_pick.position = hero.body.sword.position
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color("ffc47a")
	_lamp.omni_range = 17.0
	_lamp.omni_attenuation = 1.2
	_lamp.shadow_enabled = true
	_lamp.position = Vector3(0.5, 1.9, 0.5)
	hero.add_child(_lamp)
	bar = IslandBar.new()
	bar.island = self
	hud.add_sibling(bar)
	hud.get_parent().move_child(bar, hud.get_index() + 1)
	sack = IslandBag.new()
	sack.island = self
	bar.add_sibling(sack)
	portal.hero = hero
	_choose(0)
	_near_bodies(true)

# ---------- the world ----------
func _world() -> void:
	var t0 := Time.get_ticks_msec()
	land.make(data.files["island_1"])
	_tiles.resize(16)
	for k: String in land.info.blocks: _tiles[int(k)] = land.info.blocks[k].tiles
	_light()
	_block_mat = ShaderMaterial.new()
	_block_mat.shader = load("res://game/island/block.gdshader")
	_block_mat.set_shader_parameter("tiles", _pictures())
	_all_chunks()
	_green()
	_things()
	_aim = MeshInstance3D.new()
	_aim.mesh = HeroBody._box(Vector3.ONE * 1.012)
	var am := ShaderMaterial.new()
	am.shader = load("res://game/island/aim.gdshader")
	am.set_shader_parameter("tiles", _block_mat.get_shader_parameter("tiles"))
	_aim.material_override = am
	_aim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_aim.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_aim.hide()
	add_child(_aim)
	load_ms = Time.get_ticks_msec() - t0
	print("Island ready in %d ms" % load_ms)

func _light() -> void:
	_sun = DirectionalLight3D.new()
	_sun.rotation = Vector3(-0.72, 0.75, 0)
	_sun.light_color = Color("ffe2b0")
	_sun.light_energy = 1.75
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.2
	_sun.directional_shadow_split_1 = 0.08
	_sun.directional_shadow_split_2 = 0.22
	_sun.directional_shadow_split_3 = 0.5
	_sun.directional_shadow_blend_splits = true
	add_child(_sun)
	_env = Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = load("res://game/island/sky.gdshader")
	sky.sky_material = sm
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.95
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_white = 6.0
	_env.fog_enabled = true
	_env.fog_light_color = Color("d9d6c4")
	_env.fog_density = 0.0011
	_env.fog_aerial_perspective = 0.35
	_env.fog_sky_affect = 0.0
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.12
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)

func _picture(id: String) -> void:
	if id == "" or id == "grass":
		for k: Vector2i in _grass_of:
			for m: MultiMeshInstance3D in _grass_of[k]: m.multimesh.visible_instance_count = int(m.multimesh.instance_count * GameSettings.part("grass"))
	_blades = MultiMesh.new()                       # the test field's grass isn't here
	super(id)
	_env.adjustment_enabled = true

func _pictures() -> Texture2DArray:
	var all: Image = (load("res://game/island/blocks.png") as Texture2D).get_image()
	if all.is_compressed(): all.decompress()
	var out: Array[Image] = []
	for i in all.get_height() / 256:
		var im := all.get_region(Rect2i(0, i * 256, 256, 256))
		im.convert(Image.FORMAT_RGBA8)
		im.generate_mipmaps()
		out.append(im)
	var t := Texture2DArray.new()
	t.create_from_images(out)
	return t

func _all_chunks() -> void:
	var n := IslandLand.COLS * IslandLand.COLS * IslandLand.FLOORS
	var out: Array = []
	out.resize(n)
	var lock := Mutex.new()
	var job := WorkerThreadPool.add_group_task(func(i: int) -> void:
		var r := IslandLand.mesh(land.cut(_chunk(i)), _tiles)
		lock.lock()
		out[i] = r
		lock.unlock(), n, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(job)
	for i in n: _show_chunk(_chunk(i), out[i])

static func _chunk(i: int) -> Vector3i:
	var c := IslandLand.COLS
	return Vector3i(i % c, i / (c * c), (i / c) % c)

static func corner(c: Vector3i) -> Vector3:
	return Vector3(c.x * 16 - IslandLand.HALF, c.y * 16 + IslandLand.LOW, c.z * 16 - IslandLand.HALF)

func _show_chunk(c: Vector3i, r: Array) -> void:
	_tris[c] = r[1]
	var m: MeshInstance3D = _chunks.get(c)
	if r[0].is_empty():
		if m: m.mesh = null
	else:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, r[0])
		mesh.surface_set_material(0, _block_mat)
		if m == null:
			m = MeshInstance3D.new()
			m.position = corner(c)
			if c.y * 16 + IslandLand.LOW < -40: m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # the sun never gets there
			add_child(m)
			_chunks[c] = m
		m.mesh = mesh
	if _bodies.has(c): _shape(c)

# ---------- plants ----------
func _green() -> void:
	var b := ArrayMesh.new()                        # a blade with a bend, three steps high
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 2:
		for q: Array in [[0, 0], [0, 1], [1, 0], [1, 0], [0, 1], [1, 1]]:
			var v: float = (i + q[1]) / 2.0
			st.set_uv(Vector2(q[0], 1.0 - v))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3((q[0] - 0.5) * 0.105, v * 0.40, v * v * 0.10))
	st.commit(b)
	var gm := ShaderMaterial.new()
	gm.shader = load("res://game/island/blade.gdshader")
	b.surface_set_material(0, gm)
	_blade = b
	_flower = IslandProps.flower()
	for x in IslandLand.COLS:
		for z in IslandLand.COLS: _grow(Vector2i(x, z))
	var leaves := ShaderMaterial.new()
	leaves.shader = load("res://game/island/leaf.gdshader")
	leaves.set_shader_parameter("leaves", load("res://game/island/leaves.png"))
	var bark := IslandProps.picture(9, 1.2)
	bark.uv1_triplanar = false
	for k in 3: _tree_mesh.append(IslandProps.tree(k, bark, leaves))
	# trees share one draw per kind and area, so the far ones cost nothing
	var groups := {}
	for t: Dictionary in land.trees:
		var key := Vector3i(t.kind, floori(t.at.x / 48.0), floori(t.at.z / 48.0))
		if not groups.has(key): groups[key] = []
		groups[key].append(t)
	var tints := [Color(1, 1, 1), Color(0.86, 0.98, 0.9), Color(1.12, 1.05, 0.8), Color(1.0, 0.95, 0.82), Color(1.5, 0.92, 0.55)]
	for key: Vector3i in groups:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _tree_mesh[key.x]
		mm.instance_count = groups[key].size()
		for i in mm.instance_count:
			var t: Dictionary = groups[key][i]
			mm.set_instance_transform(i, _tree_place(t))
			var h := hash(t.at) % 23
			mm.set_instance_color(i, tints[4] if h == 0 else tints[h % 4])
			_tree_nodes[t.at] = [mm, i, t]
			for k in int(3.0 * float(t.size)): _tree_of[t.at + Vector3i(0, k, 0)] = t.at
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		add_child(mi)

static func _tree_place(t: Dictionary) -> Transform3D:
	# only turned a little, so they still all lean with the wind
	return Transform3D(Basis(Vector3.UP, sin(t.turn) * 0.7).scaled(Vector3.ONE * float(t.size)), Vector3(t.at) + Vector3(0.5, 0, 0.5))

## Grass and flowers of one column of chunks. Made again when someone digs there.
func _grow(c: Vector2i) -> void:
	var grass := PackedFloat32Array()
	var flowers := PackedFloat32Array()
	var fcol: Array = []
	var o := Vector2i(c.x * 16 - IslandLand.HALF, c.y * 16 - IslandLand.HALF)
	var low := 999.0
	var tall := -999.0
	for x in 16:
		for z in 16:
			var gx := o.x + x
			var gz := o.y + z
			var y := land.ground(gx, gz)
			if land.block(gx, y - 1, gz) != 1 or not land.block(gx, y, gz) in [0, IslandLand.TRUNK]: continue
			low = minf(low, y)
			tall = maxf(tall, y)
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(Vector2i(gx, gz))
			var thick := 0.7 + 0.6 * (land._n2.get_noise_2d(gx * 1.3, gz * 1.3) + 0.5)
			for i in int(17 * thick):
				var a := rng.randf() * TAU
				var s := rng.randf_range(0.65, 1.2) * thick
				var w := rng.randf_range(0.8, 1.15)
				grass.append_array([cos(a) * w, 0, sin(a) * w, x + rng.randf(), 0, s, 0, y, -sin(a) * w, 0, cos(a) * w, z + rng.randf()])
			if rng.randf() < 0.035 + 0.22 * maxf(0.0, land._n.get_noise_2d(gx * 3.0, gz * 3.0 + 70.0)):
				for i in rng.randi_range(1, 3):
					var s := rng.randf_range(0.8, 1.35)
					var a := rng.randf() * TAU
					flowers.append_array([cos(a) * s, 0, sin(a) * s, x + rng.randf(), 0, s, 0, y, -sin(a) * s, 0, cos(a) * s, z + rng.randf()])
					fcol.append([Color("f4ead2"), Color("e8b04a"), Color("d8603f"), Color("f1c9c0")][(hash(Vector2i(gx >> 3, gz >> 3)) + int(rng.randf() < 0.15)) % 4])
	var old: Array = _grass_of.get(c, [])
	for m: Node in old: m.queue_free()
	_grass_of.erase(c)
	if grass.is_empty(): return
	var made: Array = []
	for part: Array in [[grass, _blade, 70.0], [flowers, _flower, 60.0]]:
		if part[0].is_empty(): continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part[1]
		if part[1] == _flower: mm.use_colors = true
		mm.instance_count = part[0].size() / 12
		if part[1] == _flower:
			for i in mm.instance_count:
				var f: PackedFloat32Array = flowers.slice(i * 12, i * 12 + 12)
				mm.set_instance_transform(i, Transform3D(Vector3(f[0], f[4], f[8]), Vector3(f[1], f[5], f[9]), Vector3(f[2], f[6], f[10]), Vector3(f[3], f[7], f[11])))
				mm.set_instance_color(i, fcol[i])
		else: mm.buffer = part[0]
		mm.visible_instance_count = int(mm.instance_count * GameSettings.part("grass"))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.position = Vector3(o.x, 0, o.y)
		mi.custom_aabb = AABB(Vector3(-1, low - 1, -1), Vector3(18, tall - low + 3, 18))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = part[2]
		mi.visibility_range_end_margin = 8.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(mi)
		made.append(mi)
	_grass_of[c] = made

# ---------- things people built ----------
func _things() -> void:
	var p: Array = land.info.portal
	portal = IslandPortal.new()
	add_child(portal)
	portal.position = Vector3(p[0] + 0.5, land.ground(p[0], p[1]), p[1] + 0.5)
	portal.rotation.y = 0.15
	portal.moved.connect(func(open: bool) -> void:
		sounds.play("heavy" if open else "land", portal.global_position)
		if open: cam.shake = maxf(cam.shake, 0.35))
	var water := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 12.0
	disc.bottom_radius = 12.0
	disc.height = 0.01
	water.mesh = disc
	var wm := ShaderMaterial.new()
	wm.shader = load("res://game/island/water.gdshader")
	water.material_override = wm
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.position = Vector3(land.info.pond[0], 0.72, land.info.pond[1])
	add_child(water)

# ---------- solid ground near people ----------
func _near_bodies(all := false) -> void:
	var want := {}
	var at := hero.global_position
	var c := IslandLand.chunk_of(int(floorf(at.x)), int(floorf(at.y)), int(floorf(at.z)))
	var made := 0
	for r in 3:                                              # closest first
		for x in range(-r, r + 1):
			for z in range(-r, r + 1):
				for y in range(-1, 2):
					if maxi(absi(x), absi(z)) != r: continue
					var k := c + Vector3i(x, y, z)
					if not _tris.has(k) or _tris[k].is_empty(): continue
					want[k] = true
					if not _bodies.has(k) and (all or made < 2 or r == 0):
						made += 1
						var b := StaticBody3D.new()
						b.position = corner(k)
						var s := CollisionShape3D.new()
						b.add_child(s)
						add_child(b)
						_bodies[k] = b
						_shape(k)
	for k: Vector3i in _bodies.keys():
		if not want.has(k) and (absi(k.x - c.x) > 3 or absi(k.z - c.z) > 3 or absi(k.y - c.y) > 2):
			_bodies[k].queue_free()
			_bodies.erase(k)

func _shape(c: Vector3i) -> void:
	var s: CollisionShape3D = _bodies[c].get_child(0)
	if _tris[c].is_empty():
		s.shape = null
		return
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(_tris[c])
	s.shape = shape

# ---------- mobs ----------
func spawn(kind := "hopper") -> Mob:
	var e := super(kind)
	if land.info.is_empty() or hud == null: return e
	for i in 30:
		var a := randf() * TAU
		var r := randf_range(13.0, 24.0)
		var x := int(hero.global_position.x + cos(a) * r)
		var z := int(hero.global_position.z + sin(a) * r)
		var y := land.ground(x, z)
		if y < 0 or absf(y - hero.global_position.y) > 9.0 or land.block(x, y - 1, z) != 1 or land.block(x, y, z) != 0: continue
		e.global_position = Vector3(x + 0.5, y + 0.2, z + 0.5)
		e.reset_physics_interpolation()
		return e
	e.queue_free()
	return e

func _keep_mobs(dt: float) -> void:
	_mob_wait -= dt
	if _mob_wait > 0.0: return
	_mob_wait = 2.5
	var n := 0
	for e: Node3D in get_tree().get_nodes_in_group("enemies"):
		if e.global_position.distance_to(hero.global_position) > 38.0: e.queue_free()
		elif not e.is_dead(): n += 1
	if n < mobs_wanted and land.lit(int(hero.global_position.x), int(hero.global_position.y) + 1, int(hero.global_position.z)) > 10: spawn("crab" if randf() < 0.3 else "hopper")

# ---------- tools ----------
func _choose(i: int) -> void:
	tool = posmod(i, 2 + slots.size())
	hero.body.sword.visible = tool == 0
	_pick.visible = tool == 1
	_dug = 0.0

func _input(ev: InputEvent) -> void:
	if bot or hero == null: return
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode in [KEY_TAB, KEY_I]:
		sack.toggle()
		return
	if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_choose(tool + (1 if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1))
		return
	if ev is InputEventJoypadButton and ev.pressed and ev.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		_choose(tool + (1 if ev.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1))
		return
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode >= KEY_1 and ev.physical_keycode <= KEY_9:
		if ev.physical_keycode - KEY_1 < 2 + slots.size(): _choose(ev.physical_keycode - KEY_1)
	if ev.is_action_pressed("place"): place()
	if ev.is_action_pressed("attack") and tool > 1:
		place()
		return
	if ev.is_action_pressed("attack") and tool == 1: return          # held down, see _dig
	super(ev)

func _look() -> void:
	_aim_at = Vector3i(0, 999, 0)
	if tool == 0: return
	var mid := get_viewport().get_visible_rect().size * 0.5
	var from := cam.project_ray_origin(mid)
	var dir := cam.project_ray_normal(mid)
	var chest := hero.global_position + Vector3.UP * 1.1
	var reach: float = land.info.dig.reach
	var skip := maxf(0.0, (chest - from).dot(dir) - 0.4)
	var hit := land.ray(from, dir, skip + reach + 2.0, skip)
	if hit.is_empty() or chest.distance_to(Vector3(hit.at) + Vector3.ONE * 0.5) > reach: return
	_aim_at = hit.at
	_aim_next = hit.next

func _dig(dt: float) -> void:
	var was := _aim_at
	_look()
	var holding := tool == 1 and not bot and not sack.visible and not get_tree().paused and Input.is_action_pressed("attack")
	hero.digging = holding and hero.state == Hero.S.MOVE
	if was != _aim_at or not hero.digging: _dug = 0.0
	if _aim_at.y == 999: return
	if hero.digging:
		hero.facing = lerp_angle(hero.facing, atan2(_aim_at.x + 0.5 - hero.global_position.x, _aim_at.z + 0.5 - hero.global_position.z), 1.0 - exp(-14.0 * dt))
		var b: Dictionary = land.info.blocks[str(land.block(_aim_at.x, _aim_at.y, _aim_at.z))]
		var before := int(_dug * 3.0)
		_dug += dt / float(b.dig_s)
		if int(_dug * 3.0) != before or _dug == dt / float(b.dig_s):
			sounds.play("hit", Vector3(_aim_at))
			_bits(Vector3(_aim_at) + Vector3.ONE * 0.5, _colour(land.block(_aim_at.x, _aim_at.y, _aim_at.z)), 5, 2.5)
		if _dug >= 1.0:
			dig(_aim_at)
			_dug = 0.0

func _colour(b: int) -> Color:
	return [Color.WHITE, Color("6f8a3c"), Color("6e4e34"), Color("a0623f"), Color("77716b"), Color("4d4a55"), Color("cfae76"), Color("94836d"), Color("94693f"), Color("6d5039"), Color("b8964f"), Color("7d766f"), Color("c98a3c"), Color("b9ad98"), Color("45342a"), Color("6d5039")][b]

func dig(at: Vector3i) -> void:
	var b := land.block(at.x, at.y, at.z)
	if b == 0 or at.y <= IslandLand.LOW + 1: return
	_bits(Vector3(at) + Vector3.ONE * 0.5, _colour(b), 16, 3.5)
	sounds.play("heavy", Vector3(at))
	if b == IslandLand.TRUNK:
		_fell(_tree_of.get(at, at))
		return
	_give(int(land.info.blocks[str(b)].get("gives", b)), 1)
	set_block(at, 0)
	if land.block(at.x, at.y + 1, at.z) == IslandLand.TRUNK: _fell(at + Vector3i(0, 1, 0))

func _fits(at: Vector3i) -> bool:
	if not IslandLand.inside(at.x, at.y, at.z) or land.block(at.x, at.y, at.z) != 0: return false
	var me := AABB(hero.global_position - Vector3(0.33, 0.0, 0.33), Vector3(0.66, 1.7, 0.66))
	return not me.intersects(AABB(Vector3(at), Vector3.ONE).grow(-0.02))

func place() -> bool:
	_look()
	if tool < 2 or _aim_at.y == 999: return false
	var at := _aim_next
	var b := slots[tool - 2]
	if not _fits(at): return false
	set_block(at, b)
	sounds.play("land", Vector3(at))
	_give(b, -1)
	return true

func _give(b: int, n: int) -> void:
	bag[b] = int(bag.get(b, 0)) + n
	if n > 0 and not b in slots: slots.append(b)
	if bag[b] <= 0:
		bag.erase(b)
		var i := slots.find(b)
		slots.remove_at(i)
		if tool >= 2: _choose(1 if slots.is_empty() else mini(tool, 1 + slots.size()))
	if bar: bar.got(b, n)

## Everyone who changes the ground goes through here.
func set_block(at: Vector3i, b: int) -> void:
	var cs := land.change(at.x, at.y, at.z, b)
	var i := (at.z + IslandLand.HALF) * IslandLand.SIDE + at.x + IslandLand.HALF
	if b != 0 and at.y > land.top[i]: land.top[i] = at.y
	elif b == 0 and at.y == land.top[i]:
		while land.top[i] > IslandLand.LOW and land.block(at.x, land.top[i], at.z) == 0: land.top[i] -= 1
	for c: Vector3i in cs: _again(c)
	_grow(Vector2i((at.x + IslandLand.HALF) >> 4, (at.z + IslandLand.HALF) >> 4))

func _again(c: Vector3i) -> void:
	for j: Array in _jobs:
		if j[1] == c:
			_want[c] = true
			return
	var holder: Array = [null]
	var cutout := land.cut(c)
	var tiles := _tiles
	var id := WorkerThreadPool.add_task(func() -> void: holder[0] = IslandLand.mesh(cutout, tiles), true)
	_jobs.append([id, c, holder])

## All blocks around one change show up in the same frame, so you never see a gap.
func _finish_jobs() -> void:
	if _jobs.is_empty(): return
	for j: Array in _jobs:
		if not WorkerThreadPool.is_task_completed(j[0]): return
	for j: Array in _jobs:
		WorkerThreadPool.wait_for_task_completion(j[0])
		_show_chunk(j[1], j[2][0])
	_jobs.clear()
	var more := _want.keys()
	_want.clear()
	for c: Vector3i in more: _again(c)

func _fell(root: Vector3i) -> void:
	if not _tree_nodes.has(root): return
	var n: Array = _tree_nodes[root]
	_tree_nodes.erase(root)
	var t: Dictionary = n[2]
	n[0].set_instance_transform(n[1], Transform3D(Basis().scaled(Vector3.ONE * 0.0001), Vector3(0, -500, 0)))
	for k in int(3.0 * float(t.size)):
		var at: Vector3i = root + Vector3i(0, k, 0)
		_tree_of.erase(at)
		if land.block(at.x, at.y, at.z) == IslandLand.TRUNK: set_block(at, 0)
	_give(9, int(round(8.0 * float(t.size))))          # big trees give more
	var m := MeshInstance3D.new()
	m.mesh = _tree_mesh[t.kind]
	add_child(m)
	m.global_transform = _tree_place(t)
	var away := Vector3(t.at) + Vector3(0.5, 0, 0.5) - hero.global_position
	away.y = 0
	var axis := Vector3.UP.cross(away.normalized()).normalized()
	var start := m.global_transform.basis
	var tw := create_tween()
	tw.tween_method(func(a: float) -> void: m.global_transform.basis = Basis(axis, a) * start, 0.0, 1.5, 0.95).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		sounds.play("land", m.global_position)
		cam.shake = maxf(cam.shake, 0.3)
		_bits(m.global_position + away.normalized() * 4.0 + Vector3.UP * 0.5, Color("7b8f3c"), 50, 5.0))
	tw.tween_interval(0.5)
	tw.tween_property(m, "scale", Vector3.ONE * 0.01, 0.35)
	tw.tween_callback(m.queue_free)

# ---------- every step ----------
func _physics_process(dt: float) -> void:
	super(dt)
	if not hero.is_inside_tree(): return
	_near_bodies()
	_keep_mobs(dt)
	_dig(dt)

func _process(dt: float) -> void:
	_finish_jobs()
	var p := hero.global_position
	var l := land.lit(int(floorf(p.x)), int(floorf(p.y)) + 1, int(floorf(p.z))) / 15.0
	_dark = lerpf(_dark, 1.0 - smoothstep(0.15, 0.85, l), 1.0 - exp(-2.5 * dt))
	_env.ambient_light_energy = lerpf(0.95, 0.25, _dark)
	_lamp.light_energy = _dark * 5.0
	_lamp.visible = _dark > 0.02
	_aim.visible = _aim_at.y != 999
	if _aim.visible:
		var m := _aim.material_override as ShaderMaterial
		_aim.global_position = Vector3(_aim_next if tool > 1 else _aim_at) + Vector3.ONE * 0.5
		m.set_shader_parameter("done", _dug)
		m.set_shader_parameter("ghost", 0.0 if tool < 2 else (1.0 if _fits(_aim_next) else 0.35))
		if tool > 1:
			var t: Array = _tiles[slots[tool - 2]]
			m.set_shader_parameter("pics", Vector3(t[0], t[1], t[2]))
	# looking down past yourself: he turns see-through while you dig or build
	var thin := tool > 0 and cam.pitch < -0.95
	if thin != _thin:
		_thin = thin
		for g: GeometryInstance3D in hero.body.find_children("*", "GeometryInstance3D", true, false): g.transparency = 0.72 if thin else 0.0

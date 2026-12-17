extends SceneTree
## Run: godot --headless --path . -s res://tests/hero_look_test.gd
## Every choice builds, fix() copes with junk, random looks are valid, budget numbers are printed.
var fails := 0
func check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: fails += 1

func _initialize() -> void:
	var d := RulesData.load_dir()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# --- data
	for k: String in HeroLook.KEYS:
		var cat: String = HeroLook.KEYS[k]
		var ids := HeroLook.ids(cat)
		var seen := {}
		var dup := false
		for i in ids: 
			if seen.has(i): dup = true
			seen[i] = true
		check(not dup and ids.size() >= 2, "%s: %d unique ids" % [cat, ids.size()])
	var minimum := {"hair": 10, "beards": 5, "hair_colors": 14, "skins": 10, "eye_shapes": 8, "eye_colors": 12, "mouths": 8, "brows": 5, "marks": 6, "ears": 4, "outfits": 6, "bodies": 2}
	for cat: String in minimum:
		check(HeroLook.ids(cat).size() >= minimum[cat], "%s has at least %d" % [cat, minimum[cat]])
	# --- fix
	var junk: Array = [null, 5, "x", [], {}, {"body": 7, "hair": "nope", "skin": null, "extra": 1}, {"hair": "afro", "beard": "full"}]
	var all_ok := true
	for j: Variant in junk:
		var f := HeroLook.fix(j)
		for k: String in HeroLook.KEYS:
			if not HeroLook.ids(HeroLook.KEYS[k]).has(f[k]): all_ok = false
		if f.size() != HeroLook.KEYS.size(): all_ok = false
	check(all_ok, "fix() turns junk into valid looks")
	check(HeroLook.fix({"hair": "afro"}).hair == "afro" and HeroLook.fix({"hair": "nope"}).hair == HeroLook.default_look().hair, "fix() keeps good ids, defaults bad ones")
	var rl_ok := true
	for i in 200:
		var l := HeroLook.random(rng)
		if not HeroLook.same(l, HeroLook.fix(l)): rl_ok = false
	check(rl_ok, "200 random looks are valid")
	check(HeroLook.same(HeroLook.random(_seeded(5)), HeroLook.random(_seeded(5))), "same seed, same look")
	# --- build everything
	var body := HeroBody.new()
	root.add_child(body)
	var t0 := Time.get_ticks_usec()
	body.build(d)
	var cold := (Time.get_ticks_usec() - t0) / 1000.0
	print("INFO  first build (everything made from scratch): %.1f ms" % cold)
	check(body.hips != null and body.chest != null and body.head != null and body.sword != null and body.trail != null and body.scarf.size() == 4, "skeleton pieces exist")
	check(body._order.size() == 15, "15 animated parts in order")
	var tris := _tris(body)
	print("INFO  default hero: %d triangles, %d meshes" % [tris, _count_meshes(body)])
	check(tris < 25000, "default hero under 25k triangles")
	# every single choice, one at a time, on top of the default
	var def := HeroLook.default_look()
	var worst := 0
	var errors := 0
	for k: String in HeroLook.KEYS:
		for id: String in HeroLook.ids(HeroLook.KEYS[k]):
			var l := def.duplicate()
			l[k] = id
			body.set_look(l)
			var t := _tris(body)
			worst = maxi(worst, t)
			if _count_meshes(body) < 20 or _bad_mesh(body): errors += 1; print("  bad: ", k, "=", id)
	check(errors == 0, "every single choice builds")
	# the heavy hair and beards together
	body.set_look({"hair": "afro", "beard": "long", "body": "girl", "ears": "pointy"})
	var heavy := _tris(body)
	print("INFO  heaviest tried: %d triangles (afro + long beard)" % maxi(worst, heavy))
	check(maxi(worst, heavy) < 25000, "heaviest look under 25k triangles")
	# random looks, time the warm switch
	var ms := 0.0
	var n := 0
	var bad := 0
	for i in 60:
		body.set_look(HeroLook.random(rng))
		ms += body.last_build_ms
		n += 1
		if _bad_mesh(body): bad += 1
	print("INFO  look switch with cached meshes: %.1f ms average" % (ms / n))
	check(bad == 0, "60 random looks build clean")
	check(body._all_mats.size() > 0 and body.get_child_count() > 0, "materials made")
	# flash and blink run
	body.flash()
	for i in 20: body._process(0.016)
	check(true, "blink and flash run")
	print("RESULT  %s" % ("ALL PASSED" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)

func _seeded(s: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = s
	return r

func _meshes(n: Node, out: Array) -> void:
	for c in n.get_children():
		if c is MeshInstance3D and c != null and (c as MeshInstance3D).mesh != null and c.name != "":
			out.append(c)
		_meshes(c, out)

func _count_meshes(body: HeroBody) -> int:
	var a: Array = []
	_meshes(body, a)
	return a.size()

func _tris(body: HeroBody) -> int:
	var a: Array = []
	_meshes(body, a)
	var t := 0
	for m: MeshInstance3D in a:
		var am := m.mesh as ArrayMesh
		if am == null: continue
		for s in am.get_surface_count():
			var arr := am.surface_get_arrays(s)
			t += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return t

func _bad_mesh(body: HeroBody) -> bool:
	var a: Array = []
	_meshes(body, a)
	for m: MeshInstance3D in a:
		var am := m.mesh as ArrayMesh
		if am == null or am.get_surface_count() == 0: return true
		var arr := am.surface_get_arrays(0)
		for p: Vector3 in arr[Mesh.ARRAY_VERTEX]:
			if is_nan(p.x) or is_nan(p.y) or is_nan(p.z) or p.length() > 3.0: return true
	return false

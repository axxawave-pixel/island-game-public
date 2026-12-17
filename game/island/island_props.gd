class_name IslandProps
extends RefCounted
## Models made in code: trees that lean with the wind, flowers, kites, the portal ring, the pickaxe.

static func _ring(st: SurfaceTool, path: Array, sides: int, v_len: float) -> void:      # path: [[Vector3, radius], ...]
	for i in path.size() - 1:
		for s in sides:
			var q: Array = []
			for c: Array in [[i, s], [i + 1, s], [i, s + 1], [i + 1, s + 1]]:
				var a: float = TAU * (c[1] % sides) / sides
				var d := Vector3(sin(a), 0, cos(a))
				q.append([path[c[0]][0] + d * float(path[c[0]][1]), Vector2(float(c[1]) / sides * 2.0, c[0] * v_len), d])
			for k: int in [0, 1, 2, 2, 1, 3]:
				st.set_normal(q[k][2])
				st.set_uv(q[k][1])
				st.add_vertex(q[k][0])

## Three trees: broad, tall, and an old one with two crowns. They all lean the way the wind blows.
static func tree(kind: int, bark: Material, leaves: Material) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + kind
	var high: float = [4.0, 5.6, 3.6][kind]
	var lean: float = [0.55, 0.8, 1.1][kind]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var trunk: Array = []
	for i in 8:
		var k := i / 7.0
		trunk.append([Vector3(lean * k * k, high * k - 0.15, 0.12 * sin(k * 5.0)), lerpf(0.30, 0.11, pow(k, 0.7)) * (1.55 if i == 0 else 1.0)])
	_ring(st, trunk, 9, 0.5)
	var blobs: Array = [                                     # middle, size
		[[Vector3(0.6, 4.3, 0), Vector3(1.9, 1.35, 1.8)], [Vector3(1.6, 3.7, 0.7), Vector3(1.2, 0.85, 1.1)], [Vector3(-0.5, 3.6, -0.6), Vector3(1.15, 0.85, 1.1)], [Vector3(1.0, 5.2, -0.2), Vector3(1.2, 0.85, 1.1)]],
		[[Vector3(0.45, 3.0, 0), Vector3(1.35, 0.75, 1.3)], [Vector3(0.65, 4.1, 0.1), Vector3(1.2, 0.8, 1.15)], [Vector3(0.85, 5.2, 0), Vector3(0.95, 0.75, 0.9)], [Vector3(1.05, 6.1, 0), Vector3(0.6, 0.65, 0.6)]],
		[[Vector3(1.6, 3.9, 0.3), Vector3(1.7, 0.95, 1.5)], [Vector3(-0.7, 3.2, -0.5), Vector3(1.2, 0.75, 1.1)], [Vector3(2.5, 3.4, -0.5), Vector3(0.95, 0.6, 0.9)]]][kind]
	for b: Array in blobs.slice(1):                          # a branch to each crown
		var from: Vector3 = trunk[4][0]
		_ring(st, [[from, 0.12], [from.lerp(b[0], 0.5) + Vector3(0, -0.12, 0), 0.08], [b[0], 0.04]], 5, 0.5)
	var mesh := ArrayMesh.new()
	st.commit(mesh)
	mesh.surface_set_material(0, bark)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b: Array in blobs:
		var size: Vector3 = b[1]
		var n := int(38.0 * (size.x * size.y + size.x * size.z + size.y * size.z) / 3.0)
		for i in n:
			var y := 1.0 - 2.0 * (i + 0.5) / n
			var a := i * 2.39996 + rng.randf_range(-0.2, 0.2)
			var d := Vector3(cos(a) * sqrt(1 - y * y), y, sin(a) * sqrt(1 - y * y))
			if d.y < -0.75: continue
			var at: Vector3 = b[0] + d * size * rng.randf_range(0.78, 1.0)
			var look := (d + Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.3, 0.5), rng.randf_range(-0.5, 0.5))).normalized()
			var side := look.cross(Vector3.UP if absf(look.y) < 0.9 else Vector3.RIGHT).normalized().rotated(look, rng.randf() * TAU)
			var up := side.cross(look)
			var s := rng.randf_range(0.42, 0.62)
			var light := clampf((d.y * 0.5 + 0.5) * 0.8 + (at.y - 2.5) * 0.06, 0, 1)
			var q := [[at - side * s - up * s, Vector2(0, 1)], [at - side * s + up * s, Vector2(0, 0)], [at + side * s - up * s, Vector2(1, 1)], [at + side * s + up * s, Vector2(1, 0)]]
			for k: int in [0, 1, 2, 2, 1, 3]:
				st.set_normal((d / size).normalized())
				st.set_uv(q[k][1])
				st.set_uv2(Vector2(light, 0))
				st.set_color(Color.WHITE)
				st.add_vertex(q[k][0])
	st.commit(mesh)
	mesh.surface_set_material(1, leaves)
	return mesh

static func paint(c: Color, rough := 0.95) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

## A material that puts one of the block pictures on any model.
static func picture(tile: int, size := 1.0, tint := Color.WHITE) -> StandardMaterial3D:
	var all: Image = (load("res://game/island/blocks.png") as Texture2D).get_image()
	if all.is_compressed(): all.decompress()
	var im := all.get_region(Rect2i(0, tile * 256, 256, 256))
	im.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(im)
	m.albedo_color = tint
	m.uv1_triplanar = true
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3.ONE * size
	m.roughness = 0.95
	return m

static func flower() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var green := Color(0.25, 0.36, 0.10)
	for a: float in [0.0, PI * 0.5]:
		var d := Vector3(cos(a), 0, sin(a)) * 0.012
		for v: Vector3 in [-d, d, Vector3(0, 0.36, 0)]:
			st.set_color(green)
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	for i in 6:
		var a := TAU * i / 6.0
		var d := Vector3(cos(a), 0.25, sin(a))
		var s := Vector3(-sin(a), 0, cos(a)) * 0.05
		for v: Vector3 in [Vector3(0, 0.35, 0), d * Vector3(0.09, 0.14, 0.09) + s + Vector3(0, 0.35, 0), d * Vector3(0.09, 0.14, 0.09) - s + Vector3(0, 0.35, 0), d * Vector3(0.13, 0.2, 0.13) + Vector3(0, 0.35, 0), d * Vector3(0.09, 0.14, 0.09) - s + Vector3(0, 0.35, 0), d * Vector3(0.09, 0.14, 0.09) + s + Vector3(0, 0.35, 0)]:
			st.set_color(Color.WHITE)
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	for i in 5:
		var a := TAU * i / 5.0
		for v: Vector3 in [Vector3(0, 0.385, 0), Vector3(cos(a) * 0.035, 0.36, sin(a) * 0.035), Vector3(cos(a + TAU / 5) * 0.035, 0.36, sin(a + TAU / 5) * 0.035)]:
			st.set_color(Color(0.85, 0.60, 0.12))
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = "shader_type spatial; render_mode cull_disabled; varying vec3 c; void vertex(){ c = COLOR.rgb; VERTEX *= 0.72; NORMAL = vec3(0.0, 1.0, 0.0); } void fragment(){ ALBEDO = c * c; NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz); ROUGHNESS = 1.0; SPECULAR = 0.0; BACKLIGHT = c * 0.2; }"
	var mesh := st.commit()
	mesh.surface_set_material(0, m)
	return mesh

## A kite high over its post, with a tail of bows. Looks down the wind.
static func kite(a: Color, b: Color, string: float) -> Node3D:
	var root := Node3D.new()
	var at := Vector3(string * 0.55, string * 0.83, 0)
	var line := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var path: Array = []
	for i in 9:
		var k := i / 8.0
		path.append([at * k + Vector3(0, -sin(k * PI) * string * 0.05, 0), 0.018])
	_ring(st, path, 3, 1.0)
	line.mesh = st.commit()
	line.material_override = paint(Color("d9c9a0"))
	root.add_child(line)
	var k2 := Node3D.new()
	k2.name = "Kite"
	k2.position = at
	root.add_child(k2)
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p := [Vector3(0, 1.1, 0), Vector3(0.12, 0.25, 0.75), Vector3(0, -1.2, 0), Vector3(0.12, 0.25, -0.75), Vector3(-0.1, 0.25, 0)]
	for t: Array in [[0, 1, 4, a], [1, 2, 4, b], [2, 3, 4, a], [3, 0, 4, b]]:
		for i in 3:
			st2.set_color(t[3])
			st2.add_vertex(p[t[i]])
	for i in 6:                                          # tail
		var y := -1.45 - i * 0.42
		var x := 0.15 * i + 0.12 * sin(i * 1.4)
		for v: Vector3 in [Vector3(x, y, 0), Vector3(x + 0.05, y + 0.13, 0.22), Vector3(x + 0.05, y - 0.13, 0.22), Vector3(x, y, 0), Vector3(x + 0.05, y - 0.13, -0.22), Vector3(x + 0.05, y + 0.13, -0.22)]:
			st2.set_color(a if i % 2 else b)
			st2.add_vertex(v)
	st2.generate_normals()
	var cloth := paint(Color.WHITE)
	cloth.vertex_color_use_as_albedo = true
	cloth.backlight_enabled = true
	cloth.backlight = Color(0.4, 0.35, 0.28)
	var m := MeshInstance3D.new()
	m.mesh = st2.commit()
	m.material_override = cloth
	k2.add_child(m)
	k2.rotation = Vector3(0, 0, -0.5)
	return root

static func _block(to: Node3D, size: Vector3, at: Vector3, m: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var i := MeshInstance3D.new()
	i.mesh = b
	i.material_override = m
	to.add_child(i)
	i.position = at
	i.rotation = rot
	return i

## The portal, asleep: a ring of old stones held together with rope, one stone hanging loose, and flags.
static func portal() -> Node3D:
	var root := Node3D.new()
	var stone := picture(14, 0.7)
	var dark := picture(4, 0.7)
	var rope := paint(Color("b08d55"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var n := 15
	for i in n:
		var a := TAU * i / n + PI * 0.5
		var r := 3.6
		var loose := i == 3
		var s := Vector3(rng.randf_range(1.05, 1.3), rng.randf_range(1.35, 1.48), rng.randf_range(1.0, 1.25))
		var b := _block(root, s, Vector3(cos(a) * r, 3.9 + sin(a) * r, 0), dark if i % 4 == 2 else stone, Vector3(rng.randf_range(-0.04, 0.04), rng.randf_range(-0.06, 0.06), a))
		if loose:
			b.position += Vector3(0.75, 0.55, 0.15)
			b.rotation.z += 0.35
		for k in 2 if i % 2 == 0 else 0:                  # rope around the joints
			_block(root, Vector3(s.x + 0.1, 0.09, s.z + 0.1), Vector3(cos(a) * r, 3.9 + sin(a) * r, 0) + Vector3(-sin(a), cos(a), 0) * (0.12 * k - 0.06), rope, Vector3(0, 0, a))
	for side: float in [-1.0, 1.0]:
		_block(root, Vector3(2.0, 1.1, 1.9), Vector3(side * 2.9, 0.5, 0), dark, Vector3(0, side * 0.1, 0))
		_block(root, Vector3(0.16, 7.6, 0.16), Vector3(side * 6.4, 3.8, 0.4), picture(9, 1.2), Vector3(0, 0, side * -0.04))
		for k in 4:
			var f := _block(root, Vector3(0.9 - k * 0.13, 0.5, 0.03), Vector3(side * 6.2 + 0.55, 7.0 - k * 0.55, 0.4), paint([Color("b8402e"), Color("e0b65a"), Color("3f6f73"), Color("f0e2c0")][k]), Vector3(0, 0.2, -0.12))
			f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return root

## Grip at 0, head toward +Z, like the sword.
static func pickaxe() -> Node3D:
	var root := Node3D.new()
	_block(root, Vector3(0.05, 0.05, 0.95), Vector3(0, 0, 0.35), picture(9, 3.0))
	var iron := paint(Color("8d9499"), 0.5)
	iron.metallic = 0.4
	for side: float in [-1.0, 1.0]:
		_block(root, Vector3(0.07, 0.26, 0.09), Vector3(0, side * 0.13, 0.78), iron, Vector3(side * 0.22, 0, 0))
		_block(root, Vector3(0.05, 0.2, 0.055), Vector3(0, side * 0.32, 0.72), iron, Vector3(side * 0.5, 0, 0))
	_block(root, Vector3(0.1, 0.12, 0.13), Vector3(0, 0, 0.78), paint(Color("5f4228")))
	return root

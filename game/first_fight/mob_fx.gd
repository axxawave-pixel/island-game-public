class_name MobFx
extends RefCounted
## Dirt, bits and stains for enemies. Meshes and materials are shared: 20 enemies cost the same few objects.

static var _mats := {}
static var _mesh_bit: Mesh
static var _mesh_disc: Mesh
static var flash_mat: StandardMaterial3D

static func mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 1.0
		_mats[key] = m
	return _mats[key]

static func flash() -> StandardMaterial3D:
	if flash_mat == null:
		flash_mat = StandardMaterial3D.new()
		flash_mat.albedo_color = Color(1, 0.95, 0.85, 0.55)
		flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return flash_mat

static var _cache := {}

## Shared meshes: every enemy of one kind uses the same few objects.
static func ball(r: float, h: float) -> Mesh:
	var key := "b%.3f_%.3f" % [r, h]
	if not _cache.has(key):
		var m := SphereMesh.new()
		m.radius = r
		m.height = h
		m.radial_segments = 14
		m.rings = 8
		_cache[key] = m
	return _cache[key]

static func cone(r: float, h: float) -> Mesh:
	var key := "c%.3f_%.3f" % [r, h]
	if not _cache.has(key):
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = r
		c.height = h
		c.radial_segments = 6
		c.rings = 1
		_cache[key] = c
	return _cache[key]

static func box(s: Vector3) -> Mesh:
	var key := "x%.3f_%.3f_%.3f" % [s.x, s.y, s.z]
	if not _cache.has(key):
		var m := BoxMesh.new()
		m.size = s
		_cache[key] = m
	return _cache[key]

## Bits of dirt thrown up from a point.
static func bits(parent: Node, at: Vector3, c: Color, n: int, speed: float, spread := 75.0, size := 1.0) -> void:
	var p := _particles(n, 0.7)
	p.direction = Vector3.UP
	p.spread = spread
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.scale_amount_min = 0.5 * size
	p.scale_amount_max = 1.3 * size
	p.mesh = _bit(c)
	_fire(parent, p, at)

## A ring of dirt flung outward and up along the ground. The landing you can see from the side.
static func ring(parent: Node, at: Vector3, c: Color, radius: float, n: int, speed: float) -> void:
	var p := _particles(n, 0.75)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = radius
	p.emission_ring_inner_radius = radius * 0.8
	p.emission_ring_height = 0.1
	p.direction = Vector3.UP
	p.spread = 35.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.radial_accel_min = speed * 0.8
	p.radial_accel_max = speed * 1.4
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.8
	p.mesh = _bit(c)
	_fire(parent, p, at + Vector3.UP * 0.08)

## Pressed-down turf where something heavy landed. Not a warning: it only shows up afterwards, then fades.
static func stain(parent: Node, at: Vector3, radius: float, c: Color, life: float) -> void:
	if _mesh_disc == null:
		var cy := CylinderMesh.new()
		cy.top_radius = 1.0
		cy.bottom_radius = 1.0
		cy.height = 0.03
		cy.radial_segments = 20
		cy.rings = 1
		_mesh_disc = cy
	var n := MeshInstance3D.new()
	n.mesh = _mesh_disc
	n.material_override = mat(c)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	n.global_position = at + Vector3.UP * 0.02
	n.scale = Vector3(radius * 0.5, 1, radius * 0.5)
	var t := n.create_tween()
	t.tween_property(n, "scale", Vector3(radius, 1, radius), 0.12)
	t.tween_interval(life)
	t.tween_property(n, "scale", Vector3(radius * 0.2, 1, radius * 0.2), 1.2)
	t.tween_callback(n.queue_free)

static func _particles(n: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = n
	p.lifetime = life
	p.gravity = Vector3(0, -15, 0)
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

static func _fire(parent: Node, p: CPUParticles3D, at: Vector3) -> void:
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)

static func _bit(c: Color) -> Mesh:
	var key := "bit" + c.to_html()
	if not _cache.has(key):
		var m := SphereMesh.new()
		m.radius = 0.07
		m.height = 0.12
		m.radial_segments = 6
		m.rings = 3
		m.material = mat(c)
		_cache[key] = m
	return _cache[key]

class_name FightHud
extends Control
## Hearts, hit numbers, lock mark, enemy health and fps. Plain for now.

var hero: Hero
var cam: Camera3D
var _nums: Array = []
var _shown := 1.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func number(at: Vector3, text: String, big: bool) -> void:
	_nums.append({"at": at + Vector3(randf_range(-0.3, 0.3), 0, 0), "text": text, "big": big, "t": 0.0})

func _process(dt: float) -> void:
	for n: Dictionary in _nums: n.t += dt
	_nums = _nums.filter(func(n: Dictionary) -> bool: return n.t < 0.8)
	_shown = move_toward(_shown, hero.hp / hero.hp_max, dt * 1.5)
	queue_redraw()

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var big := GameSettings.part("hud_size") * maxf(0.6, size.y / 1440.0)
	var bars: String = GameSettings.of("bars")
	draw_set_transform(Vector2.ZERO, 0, Vector2(big, big))
	var per := hero.data.num("player.heartHP")
	var left := _shown * hero.hp_max
	for i in int(ceil(hero.hp_max / per)):
		_heart(Vector2(64 + i * 62, 64), clampf((left - i * per) / per, 0, 1))
	draw_set_transform(Vector2.ZERO)
	for e: Node3D in get_tree().get_nodes_in_group("enemies"):
		var p: Vector3 = e.global_position + Vector3.UP * (1.85 + e.looks_up())
		if e.is_dead() or cam.is_position_behind(p): continue
		var s := cam.unproject_position(p)
		draw_set_transform(s, 0, Vector2(big, big))
		s = Vector2.ZERO
		if bars == "all" or (bars == "locked" and e == hero.lock_target):
			draw_rect(Rect2(s - Vector2(42, 5), Vector2(84, 10)), Color("2b211a"))
			draw_rect(Rect2(s - Vector2(40, 3), Vector2(80 * clampf(e.hp / e.hp_max, 0, 1), 6)), Color("d8913a"))
		if e == hero.lock_target: draw_colored_polygon(PackedVector2Array([s + Vector2(-9, -24), s + Vector2(9, -24), s + Vector2(0, -11)]), Color("f4e6c4"))
	draw_set_transform(Vector2.ZERO)
	for n: Dictionary in _nums:
		if not GameSettings.of("numbers") or cam.is_position_behind(n.at): continue
		var px := int(big * (46 if n.big else 32) * (1.0 + 0.5 * maxf(0.0, 1.0 - n.t * 9.0)))
		var at := cam.unproject_position(n.at + Vector3.UP * ease(n.t / 0.8, 0.4) * 0.8)
		var a := clampf((0.8 - n.t) * 4.0, 0, 1)
		draw_string_outline(font, at, n.text, HORIZONTAL_ALIGNMENT_CENTER, -1, px, 8, Color(0.15, 0.1, 0.07, a))
		draw_string(font, at, n.text, HORIZONTAL_ALIGNMENT_CENTER, -1, px, Color(1, 0.83, 0.4, a) if n.big else Color(1, 0.97, 0.9, a))
	var w := get_viewport_rect().size.x
	if GameSettings.of("show_fps"): draw_string(font, Vector2(w - 120 * big, 40 * big), "%d fps" % Engine.get_frames_per_second(), HORIZONTAL_ALIGNMENT_LEFT, -1, int(22 * big), Color(1, 1, 1, 0.8))
	if GameSettings.of("help"):
		var line: String = hero.data.text("first_fight.help")
		for id: String in ["jump", "dodge", "attack", "lock"]: line = line.replace("{%s}" % id, GameSettings.key_name(GameSettings.of("key_" + id)))
		draw_string(font, Vector2(34, get_viewport_rect().size.y - 30), line, HORIZONTAL_ALIGNMENT_LEFT, -1, int(20 * big), Color(1, 1, 1, 0.75))

func _heart(c: Vector2, fill: float) -> void:
	var pts := PackedVector2Array()
	for i in 40:
		var a := i / 40.0 * TAU
		pts.append(c + Vector2(16 * pow(sin(a), 3), -(13 * cos(a) - 5 * cos(2 * a) - 2 * cos(3 * a) - cos(4 * a))) * 1.5)
	draw_colored_polygon(pts, Color("3a2420"))
	if fill > 0.01:
		var top := c.y + 26.0 - 46.0 * fill
		var box := PackedVector2Array([Vector2(c.x - 30, top), Vector2(c.x + 30, top), Vector2(c.x + 30, c.y + 30), Vector2(c.x - 30, c.y + 30)])
		for p: PackedVector2Array in Geometry2D.intersect_polygons(pts, box): draw_colored_polygon(p, Color("c8403a"))
	pts.append(pts[0])
	draw_polyline(pts, Color("1f1411"), 3.0, true)

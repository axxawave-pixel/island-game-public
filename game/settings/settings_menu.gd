class_name SettingsMenu
extends Control
## A wooden board on two ropes. It hangs on the left so you still see your hero while you move the camera sliders.
## Mouse, keyboard and controller all work. Everything in it comes from data/settings.json.
## Drawn on a 1080-high page that is scaled to the window.

signal opened
signal closed
signal quit_pressed

const W := 800.0
const X := 70.0
const TOP := 92.0
const ROW := 66.0
const ROWS_Y := 262.0
const FOOT := 936.0
const INK := Color("2a1b12")
const PAINT := Color("f3e3c0")
const RED := Color("b8402e")
const WOOD := [Color("94693f"), Color("8a6039"), Color("9b7045"), Color("87603b"), Color("936a41"), Color("8d633c")]

var is_open := false
var tab := 0
var at := 0                      # chosen row; after the rows come reset, back, quit
var waiting := ""                # the key setting that waits for a key
var _drag := ""
var _swing := 0.0
var _swing_v := 0.0
var _drop := 0.0                 # 0 hidden above the screen, 1 hanging in place
var _sure := 0.0
var _hold := 0.0
var _beads := {}                 # where each switch bead is right now, so it slides
var _f: Font
var _fb: Font

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()
	var serif := SystemFont.new()
	serif.font_names = ["Palatino Linotype", "Book Antiqua", "Georgia", "serif"]
	serif.font_weight = 500
	_f = serif
	var bold := serif.duplicate()
	bold.font_weight = 700
	_fb = bold

func open() -> void:
	if is_open: return
	is_open = true
	at = 0
	waiting = ""
	_drag = ""
	_sure = 0.0
	_drop = 1.0 if GameSettings.of("calm") else 0.0
	_swing = 0.0 if GameSettings.of("calm") else 0.05
	_swing_v = 0.0
	show()
	opened.emit()

func close() -> void:
	if not is_open: return
	is_open = false
	waiting = ""
	_drag = ""
	GameSettings.save()
	if GameSettings.of("calm"): hide()
	closed.emit()

func rows() -> Array:
	return GameSettings.info().tabs[tab].rows

func go_tab(i: int) -> void:
	tab = posmod(i, GameSettings.info().tabs.size())
	at = 0
	waiting = ""

## One step left or right on a row.
func nudge(r: Dictionary, dir: int) -> void:
	match r.kind:
		"slide": GameSettings.put(r.id, float(GameSettings.of(r.id)) + float(r.step) * dir)
		"switch": GameSettings.put(r.id, not GameSettings.of(r.id))
		"pick":
			var n: int = r.picks.size()
			for i in n:
				if r.picks[i][0] == GameSettings.of(r.id):
					var to := posmod(i + dir, n)
					if r.picks[to][0] == "custom": to = posmod(to + dir, n)      # nobody picks Custom, it happens
					GameSettings.put(r.id, r.picks[to][0])
					return

func press(i: int) -> void:
	var n := rows().size()
	if i < n:
		var r: Dictionary = rows()[i]
		if r.kind == "key": waiting = r.id
		elif r.kind != "slide": nudge(r, 1)
	elif i == n: GameSettings.reset(tab)
	elif i == n + 1: close()
	elif i == n + 2:
		if _sure > 0.0:
			GameSettings.save()
			quit_pressed.emit()
		_sure = 3.0

func _input(ev: InputEvent) -> void:
	if not is_open: return
	if ev is InputEventMouseMotion:
		_mouse_moved(_page(ev.position))
		return                                   # the camera ignores the mouse by itself while the menu is open
	get_viewport().set_input_as_handled()
	if waiting != "":
		_take_key(ev)
		return
	if ev is InputEventMouseButton:
		_mouse_button(ev, _page(ev.position))
	elif ev is InputEventKey and ev.pressed:
		var n := rows().size()
		match ev.physical_keycode:
			KEY_ESCAPE: if not ev.echo: close()
			KEY_UP, KEY_W: at = posmod(at - 1, n + 3)
			KEY_DOWN, KEY_S: at = posmod(at + 1, n + 3)
			KEY_LEFT, KEY_A: if at < n: nudge(rows()[at], -1)
			KEY_RIGHT, KEY_D: if at < n: nudge(rows()[at], 1)
			KEY_TAB, KEY_E: if not ev.echo: go_tab(tab + 1)
			KEY_Q: if not ev.echo: go_tab(tab - 1)
			KEY_ENTER, KEY_SPACE, KEY_KP_ENTER: if not ev.echo: press(at)
	elif ev is InputEventJoypadButton and ev.pressed:
		_pad(ev.button_index)

func _pad(b: JoyButton) -> void:
	var n := rows().size()
	match b:
		JOY_BUTTON_B, JOY_BUTTON_START: close()
		JOY_BUTTON_A: press(at)
		JOY_BUTTON_LEFT_SHOULDER: go_tab(tab - 1)
		JOY_BUTTON_RIGHT_SHOULDER: go_tab(tab + 1)
		JOY_BUTTON_DPAD_UP: at = posmod(at - 1, n + 3)
		JOY_BUTTON_DPAD_DOWN: at = posmod(at + 1, n + 3)
		JOY_BUTTON_DPAD_LEFT: if at < n: nudge(rows()[at], -1)
		JOY_BUTTON_DPAD_RIGHT: if at < n: nudge(rows()[at], 1)

func _take_key(ev: InputEvent) -> void:
	if not ev.is_pressed() or ev.is_echo(): return
	if (ev is InputEventKey and ev.physical_keycode == KEY_ESCAPE) or ev is InputEventJoypadButton:
		waiting = ""
		return
	var s := GameSettings.from_event(ev)
	if s == "": return
	GameSettings.rebind(waiting, s)
	waiting = ""

# ---------- mouse ----------
func _scale() -> float:
	return minf(size.y / 1080.0, size.x / 1300.0)

func _page(p: Vector2) -> Vector2:
	return p / _scale()

func _tab_rect(i: int) -> Rect2:
	var n: int = GameSettings.info().tabs.size()
	var w := (W - 60.0) / n
	return Rect2(X + 30 + i * w, TOP + 88, w - 8, 52)

func _row_rect(i: int) -> Rect2:
	return Rect2(X + 26, ROWS_Y + i * ROW, W - 52, ROW - 6)

func _foot_rect(i: int) -> Rect2:
	return Rect2(X + 30 + i * 250.0, FOOT, 236, 54)

func _track(i: int) -> Vector2:           # left and right end of a slider
	return Vector2(X + 410, X + W - 150)

func _mouse_moved(p: Vector2) -> void:
	if _drag != "":
		_slide_to(p.x)
		return
	if waiting != "": return
	for i in rows().size():
		if _row_rect(i).has_point(p): at = i
	for i in 3:
		if _foot_rect(i).has_point(p): at = rows().size() + i

func _slide_to(x: float) -> void:
	var r := GameSettings.row(_drag)
	var t := _track(0)
	GameSettings.put(_drag, lerpf(float(r.min), float(r.max), clampf((x - t.x) / (t.y - t.x), 0, 1)))

func _mouse_button(ev: InputEventMouseButton, p: Vector2) -> void:
	if not ev.pressed:
		_drag = ""
		return
	if ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if at < rows().size() and rows()[at].kind == "slide" and _row_rect(at).has_point(p):
			nudge(rows()[at], 1 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		return
	if ev.button_index != MOUSE_BUTTON_LEFT: return
	for i: int in GameSettings.info().tabs.size():
		if _tab_rect(i).has_point(p):
			go_tab(i)
			return
	for i in rows().size():
		if not _row_rect(i).has_point(p): continue
		at = i
		var r: Dictionary = rows()[i]
		if r.kind == "slide":
			if p.x > _track(i).x - 25:
				_drag = r.id
				_slide_to(p.x)
		elif r.kind == "pick": nudge(r, -1 if p.x < X + 530 and p.x > X + 400 else 1)
		else: press(i)
		return
	for i in 3:
		if _foot_rect(i).has_point(p): press(rows().size() + i)

# ---------- motion ----------
func _process(dt: float) -> void:
	if not visible: return
	var calm: bool = GameSettings.of("calm")
	_drop = move_toward(_drop, 1.0 if is_open else 0.0, dt * (4.5 if is_open else 7.0))
	if _drop <= 0.0 and not is_open:
		hide()
		return
	_sure = maxf(0.0, _sure - dt)
	_swing_v += (-70.0 * _swing - 5.0 * _swing_v) * dt
	_swing = 0.0 if calm else _swing + _swing_v * dt
	for r: Dictionary in rows():
		if r.kind == "switch":
			var want := 1.0 if GameSettings.of(r.id) else 0.0
			_beads[r.id] = want if calm or not _beads.has(r.id) else lerpf(_beads[r.id], want, 1.0 - exp(-18.0 * dt))
	_stick(dt)
	queue_redraw()

func _stick(dt: float) -> void:             # holding the stick keeps moving
	if not is_open or waiting != "": return
	var v := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
	if v.length() < 0.55:
		_hold = 0.0
		return
	var first := _hold == 0.0
	_hold += dt
	if not first and _hold < 0.35: return
	if not first: _hold -= 0.07
	var n := rows().size()
	if absf(v.y) > absf(v.x): at = posmod(at + (1 if v.y > 0 else -1), n + 3)
	elif at < n and (first or rows()[at].kind == "slide"): nudge(rows()[at], 1 if v.x > 0 else -1)

# ---------- drawing ----------
func _draw() -> void:
	var s := _scale()
	var words: Dictionary = GameSettings.info().words
	var page := Vector2(size.x / s, 1080)
	draw_set_transform(Vector2.ZERO, 0, Vector2(s, s))
	var shade := Color(0.10, 0.07, 0.04)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(X + W + 260, 0), Vector2(X + W + 260, page.y), Vector2(0, page.y)]),
		PackedColorArray([Color(shade, 0.55 * _drop), Color(shade, 0.0), Color(shade, 0.0), Color(shade, 0.55 * _drop)]))
	# the board hangs from the middle of the top edge and swings around that point
	var pin := Vector2(X + W * 0.5, -60)
	var fall := (1.0 - ease(_drop, 0.35)) * -1120.0
	var tr := Transform2D(0, Vector2(s, s), 0, Vector2.ZERO) * Transform2D(_swing, pin + Vector2(0, fall)) * Transform2D(0, -pin)
	draw_set_transform_matrix(tr)
	_board()
	_text(_fb, Vector2(X + W * 0.5, TOP + 62), words.title, 48, PAINT, true)
	var tabs: Array = GameSettings.info().tabs
	for i in tabs.size(): _tab(i, tabs[i].name)
	for i in rows().size(): _row(i, rows()[i], words)
	_hint(words)
	for i in 3:
		var t: String = [words.reset, words.back, words.sure if _sure > 0.0 else words.quit][i]
		_button(_foot_rect(i), t, at == rows().size() + i, i == 2 and _sure > 0.0)

func _board() -> void:
	for x: float in [X + 90, X + W - 90]:
		for y in range(-60, int(TOP) + 14, 13):          # twisted rope
			draw_line(Vector2(x - 6, y + 9), Vector2(x + 6, y), Color("c9a871"), 7.0)
			draw_line(Vector2(x - 6, y + 14), Vector2(x + 6, y + 5), Color("8d6c3f"), 2.0)
	# cut so a crack never runs through a word: the top, three rows each, the bottom
	var cuts := [TOP, ROWS_Y - 8, ROWS_Y + ROW * 3 - 3, ROWS_Y + ROW * 6 - 3, ROWS_Y + ROW * 9 - 1, 1020.0]
	draw_rect(Rect2(X + 8, TOP + 12, W, 1020 - TOP), Color(0, 0, 0, 0.28))
	for i in cuts.size() - 1:
		var y: float = cuts[i]
		var h: float = cuts[i + 1] - y
		var r := hash(i * 7 + 3) % 9 - 4.0
		var c: Color = WOOD[i]
		# sawn by hand: no two ends are equal
		var p := PackedVector2Array([Vector2(X + r, y + 2), Vector2(X + W - r * 1.4, y), Vector2(X + W + r, y + h * 0.55), Vector2(X + W - 3 - r, y + h - 3), Vector2(X + 4 - r, y + h - 2), Vector2(X - 3 + r * 0.5, y + h * 0.4)])
		draw_colored_polygon(p, c)
		for g in 7:                                     # grain
			var gy := y + h * (g + 0.6) / 7.4
			var line := PackedVector2Array()
			for k in 17:
				line.append(Vector2(X + 12 + (W - 24) * k / 16.0, gy + sin(k * 0.9 + g * 2.1 + i * 5.0) * 2.6 + sin(k * 0.37 + i) * 3.0))
			draw_polyline(line, c.darkened(0.16 if g % 2 else 0.09), 1.6 + (g * 3 + i) % 3 * 0.6, true)
		draw_line(p[0] + Vector2(2, 1), p[1] + Vector2(-2, 1), c.lightened(0.22), 2.5, true)
		draw_line(p[4], p[3], c.darkened(0.45), 4.0, true)
	for x: float in [X + 90, X + W - 90]:                # pegs that hold the ropes
		draw_circle(Vector2(x, TOP + 22), 15, Color("5a3c22"), true, -1, true)
		draw_circle(Vector2(x - 2, TOP + 19), 11, Color("b98d55"), true, -1, true)
		draw_arc(Vector2(x, TOP + 22), 5, 0.4, 3.3, 10, Color("7d5832"), 2.0, true)

func _tab(i: int, name: String) -> void:
	var r := _tab_rect(i)
	var on := i == tab
	var c := PAINT if on else Color("5f4228")
	if on: r = r.grow_individual(0, 4, 0, 4)
	# a strip of painted cloth with a torn end
	var p := PackedVector2Array([r.position, r.position + Vector2(r.size.x, 2)])
	for k in 7: p.append(r.position + Vector2(r.size.x * (1.0 - k / 6.0), r.size.y + (6.0 if k % 2 else 0.0) + (hash(i * 11 + k) % 4)))
	draw_colored_polygon(p, c)
	_text(_fb if on else _f, r.position + Vector2(r.size.x * 0.5, 37), name, 27, INK if on else PAINT, true)

func _row(i: int, r: Dictionary, words: Dictionary) -> void:
	var box := _row_rect(i)
	var on := i == at
	var y := box.position.y + box.size.y * 0.5
	if on:                                              # a brush stroke behind the chosen row
		var p := PackedVector2Array()
		for k in 13: p.append(Vector2(box.position.x + box.size.x * k / 12.0, box.position.y + 3 + hash(k) % 5))
		for k in 13: p.append(Vector2(box.end.x - box.size.x * k / 12.0 + hash(k + 40) % 6, box.end.y - 2 - hash(k + 20) % 5))
		draw_colored_polygon(p, Color(0.16, 0.10, 0.06, 0.55))
	_text(_fb if on else _f, Vector2(box.position.x + 20, y + 10), r.name, 29, PAINT)
	var v: Variant = GameSettings.of(r.id)
	var t := _track(i)
	match r.kind:
		"slide":
			var k := (float(v) - float(r.min)) / (float(r.max) - float(r.min))
			_string(t.x, t.y, y)
			var x := lerpf(t.x, t.y, k)
			draw_line(Vector2(t.x, y), Vector2(x, y), RED, 6.0, true)
			_bead(Vector2(x, y), 15, on)
			_text(_f, Vector2(X + W - 84, y + 10), "%d%s" % [roundi(float(v)), r.unit], 27, PAINT, true)
		"switch":
			var b: float = _beads.get(r.id, 1.0 if v else 0.0)
			_string(X + 560, X + 650, y)
			_bead(Vector2(lerpf(X + 574, X + 636, b), y), 17, on, b)
			_text(_f, Vector2(X + W - 84, y + 10), words.on if v else words.off, 27, PAINT, true)
		"pick":
			var label := ""
			for p: Array in r.picks:
				if p[0] == v: label = p[1]
			_text(_f, Vector2(X + 585, y + 10), label, 28, PAINT, true)
			for side: float in [-1.0, 1.0]:
				var c := Vector2(X + 585 + side * 150, y)
				draw_colored_polygon(PackedVector2Array([c + Vector2(side * 11, 0), c + Vector2(-side * 7, -12), c + Vector2(-side * 7, 12)]), PAINT if on else Color(PAINT, 0.55))
		"key":
			var wait: bool = waiting == r.id
			var label: String = words.press if wait else GameSettings.key_name(v)
			var w := maxf(84.0, _f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 40)
			var cap := Rect2(X + 585 - w * 0.5, y - 23, w, 44)
			draw_rect(Rect2(cap.position + Vector2(0, 5), cap.size), Color("3c2817"))
			draw_rect(cap, RED if wait else PAINT)
			_text(_f, Vector2(X + 585, y + 8), label, 26, PAINT if wait else INK, true)

func _string(x0: float, x1: float, y: float) -> void:
	draw_line(Vector2(x0, y + 3), Vector2(x1, y + 3), Color(0, 0, 0, 0.25), 5.0, true)
	draw_line(Vector2(x0, y), Vector2(x1, y), Color("d9c08d"), 5.0, true)
	for x: float in [x0, x1]: draw_circle(Vector2(x, y), 7, Color("4a3019"), true, -1, true)

func _bead(c: Vector2, r: float, on: bool, red := 1.0) -> void:
	draw_circle(c + Vector2(2, 4), r, Color(0, 0, 0, 0.3), true, -1, true)
	var col := Color("6d5a45").lerp(RED, red)
	if on: draw_circle(c, r + 4, PAINT, true, -1, true)
	draw_circle(c, r, col.darkened(0.25), true, -1, true)
	draw_circle(c - Vector2(1, 2), r - 3, col, true, -1, true)
	draw_circle(c - Vector2(5, 6), r * 0.22, col.lightened(0.45), true, -1, true)

func _hint(words: Dictionary) -> void:
	var t := ""
	if at < rows().size():
		var r: Dictionary = rows()[at]
		t = r.get("hint", words.press_hint if waiting != "" else words.key_hint)
	_text(_f, Vector2(X + 46, FOOT - 24), t, 23, Color(PAINT, 0.92))

func _button(r: Rect2, label: String, on: bool, red: bool) -> void:
	draw_rect(Rect2(r.position + Vector2(0, 5), r.size), Color("3c2817"))
	draw_rect(r, RED if red else (PAINT if on else Color("5f4228")))
	_text(_fb if on else _f, r.position + Vector2(r.size.x * 0.5, 36), label, 25, INK if on and not red else PAINT, true)

func _text(f: Font, p: Vector2, t: String, px: int, c: Color, middle := false) -> void:
	if middle: p.x -= f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5
	if c.get_luminance() > 0.4: draw_string(f, p + Vector2(1.5, 2), t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.12, 0.07, 0.04, 0.6 * c.a))
	draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)

class_name InputSteps
extends RefCounted
## Input timing for the real game (Wave, 16 Dec, after the job 4 arena bugs).
## - Presses are kept until a game step uses them, each exactly once, never cleared per drawn frame.
## - A press that comes a little early waits input.pressBuffer_s and happens as soon as it's allowed.
## - Jump still works input.coyote_s after walking off an edge.
## - Mouse movement is added up as it comes and used once per drawn frame, so turning is
##   instant and the same at any frame rate. Don't smooth turning; smooth only following,
##   zoom and lock-on.
## - FixedClock runs input.stepHz steps a second and gives the blend amount for drawing
##   between the last two steps.
## The game feeds this from _input() (with a time) and reads it in _physics_process().

var buffer_s: float
var coyote_s: float
var queue: Array = []          # {action, t}, oldest first, not yet used
var frame_presses: Array = []  # presses since the last drawn frame, for instant sound and flash only
var _mouse := Vector2.ZERO
var _left_ground_t := -INF
var _on_ground := true
var _jumped_since_ground := false

func _init(d: RulesData) -> void:
	buffer_s = float(d.get_value("input", "pressBuffer_s"))
	coyote_s = float(d.get_value("input", "coyote_s"))

## From _input(): a button went down at time t (seconds).
func press(action: String, t: float) -> void:
	queue.append({"action": action, "t": t})
	frame_presses.append(action)

## From _input(): relative mouse movement, added up until the next drawn frame.
func mouse_moved(delta: Vector2) -> void:
	_mouse += delta

## Once per drawn frame, in _process(): the whole movement since the last frame, then cleared.
## Turn the camera by this times the sensitivity straight away.
func take_mouse() -> Vector2:
	var m := _mouse
	_mouse = Vector2.ZERO
	return m

## Once per drawn frame, after playing instant feedback for each: cleared every frame,
## which is fine because the game itself reads `queue`, not this.
func take_frame_presses() -> Array:
	var p := frame_presses
	frame_presses = []
	return p

## In a game step at time t: use the oldest press of `action` if the move is allowed now.
## Too-old presses are dropped. Returns true at most once per press.
func use(action: String, t: float, allowed: bool = true) -> bool:
	_drop_old(t)
	if not allowed:
		return false
	for i in queue.size():
		if queue[i]["action"] == action:
			queue.remove_at(i)
			return true
	return false

func _drop_old(t: float) -> void:
	while not queue.is_empty() and t - float(queue[0]["t"]) > buffer_s:
		queue.remove_at(0)

## Each game step: tell it whether the player stands on something.
func ground(on_ground: bool, t: float) -> void:
	if _on_ground and not on_ground:
		_left_ground_t = t
	if on_ground:
		_jumped_since_ground = false
	_on_ground = on_ground

## In a game step: jump if pressed (or pressed up to pressBuffer_s ago) and on the ground,
## or off an edge for less than coyote_s. One jump per time on the ground.
func use_jump(t: float) -> bool:
	var can := not _jumped_since_ground and (_on_ground or t - _left_ground_t <= coyote_s)
	if use("jump", t, can):
		_jumped_since_ground = true
		return true
	return false

## Steps at a fixed rate. Each drawn frame: steps = advance(frame_dt); run that many
## steps; draw with alpha() between the last two step states.
class FixedClock:
	extends RefCounted
	var step_s: float
	var max_steps: int
	var _acc := 0.0

	func _init(d: RulesData) -> void:
		step_s = 1.0 / float(d.get_value("input", "stepHz"))
		max_steps = int(d.get_value("input", "maxStepsPerFrame"))

	func advance(frame_dt: float) -> int:
		_acc += frame_dt
		var n := int(floor(_acc / step_s + 1e-9))
		_acc -= n * step_s
		if n > max_steps:
			_acc = 0.0
			n = max_steps
		return n

	## 0..1: how far between the previous step and the latest one to draw.
	func alpha() -> float:
		return clampf(_acc / step_s, 0.0, 1.0)

static func blend(prev: Vector3, cur: Vector3, a: float) -> Vector3:
	return prev.lerp(cur, a)

## Like blend, but something that jumped further than input.blendTeleport_m in one step
## was placed, not moved, so it is drawn at its new spot.
static func blend_moved(prev: Vector3, cur: Vector3, a: float, teleport_m: float) -> Vector3:
	return cur if prev.distance_to(cur) > teleport_m else prev.lerp(cur, a)

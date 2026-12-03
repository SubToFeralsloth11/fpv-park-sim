class_name TouchControls
extends Control
## Phone controls. Floating thumbsticks appear where a thumb lands: left half is
## climb/sink (up/down) and yaw, right half is pitch and roll. Pushing the right
## stick to its rim throws a flip or roll in HORIZON. Buttons send the same input
## actions as the keyboard.
##
## Optional TILT steering: the phone's tilt (relative to how it was held when
## calibrated) drives pitch and roll, capped below the flip zone so tilting alone
## never flips. A deliberate flick (fast and far) throws one flip in that
## direction: flick the top toward you for a backflip, away for a front flip,
## sideways for a roll. Flicks only count with height to spare, and the wrist
## coming back after a flick is ignored, so the quad only flips when asked to.

const STICK_RADIUS := 0.15  # of the screen height
const BUTTONS := [["MENU", "pause"], ["CAM", "camera"], ["RESET", "reset"], ["RACE", "race"], ["REPLAY", "replay"]]
const SLOW_BUTTON := ["SLOW-MO", "slowmo"]
const CAL_BUTTON := ["CALIBRATE", "_calibrate"]
## Tilt: degrees of phone tilt for full self-levelled stick, deadzone, and the
## cap that keeps tilt out of the flip zone.
const TILT_FULL := 28.0
const TILT_DEAD := 3.0
const TILT_CAP := 0.85
## Flick: the phone must turn faster than FLICK_RATE (°/s) and at least
## FLICK_ANGLE degrees within FLICK_WINDOW s, clearly about one axis.
const FLICK_RATE := 260.0
const FLICK_ANGLE := 24.0
const FLICK_WINDOW := 0.2
const FLICK_MIN_HEIGHT := 2.5  # m above the ground
const FLICK_COOLDOWN := 1.1  # s after a flip starts: covers the wrist coming back
const FLIP_DEGREES := 300.0  # let go of the stick here; HORIZON levels the rest
const FLIP_MAX_TIME := 1.0

var drone: Drone
var left := Vector2.ZERO  # x yaw right, y climb
var right := Vector2.ZERO  # x roll right, y pitch forward
var tilt_enabled := false
var tilt := Vector2.ZERO  # x roll, y pitch from the phone, -TILT_CAP..TILT_CAP
var flip := Vector2.ZERO  # stick held by a flick flip (x roll, y pitch)

var _touches := {}  # touch index -> {kind, origin, pos, action}
var _js: JavaScriptObject
var _neutral := Vector2.INF  # (roll, pitch) angles of the phone when calibrated
var _history: Array[Vector3] = []  # (time, roll°, pitch°)
var _cooldown := 0.0
var _flip_turned := 0.0
var _flip_time := 0.0
var _font := SystemFont.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font.font_weight = 700


## The sticks as the drone reads them: (climb, yaw, pitch, roll). A touched
## right stick beats tilt; a flick flip beats both on its axis.
func axes() -> Vector4:
	var pr := right if right != Vector2.ZERO or not tilt_enabled else tilt
	if flip.x != 0.0:
		pr.x = flip.x
	if flip.y != 0.0:
		pr.y = flip.y
	return Vector4(left.y, left.x, pr.y, pr.x)


func release_all() -> void:
	for t: Dictionary in _touches.values():
		if t.kind == "hold":
			Input.action_release(t.action)
	_touches.clear()
	left = Vector2.ZERO
	right = Vector2.ZERO
	queue_redraw()


func set_tilt(on: bool) -> void:
	tilt_enabled = on
	tilt = Vector2.ZERO
	flip = Vector2.ZERO
	_neutral = Vector2.INF
	_history.clear()
	if on and OS.has_feature("web"):
		# iOS only grants motion data from a tap; the page asks on the next one.
		JavaScriptBridge.eval("window.fpvTilt && (window.fpvTilt.want = true)", true)
	queue_redraw()


func tilt_ready() -> bool:
	return _neutral != Vector2.INF


func _radius() -> float:
	return size.y * STICK_RADIUS


func _button_rects() -> Array:
	var out := []
	var h := size.y * 0.075
	var w := h * 2.1
	var gap := h * 0.25
	# A column down the right edge, below the OSD's battery/link block.
	var y := size.y * 0.19
	for b: Array in BUTTONS:
		out.append([Rect2(size.x - gap - w, y, w, h), b[0], b[1], false])
		y += h + gap
	var sw := w * 1.3
	out.append([Rect2(size.x * 0.5 - sw * 0.5, size.y - h * 1.2 - gap, sw, h * 1.2), SLOW_BUTTON[0], SLOW_BUTTON[1], true])
	if tilt_enabled:
		out.append([Rect2(gap, gap + h * 1.6, w * 1.4, h), CAL_BUTTON[0], CAL_BUTTON[1], false])
	return out


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var e := event as InputEventScreenTouch
		if e.pressed:
			_press(e.index, e.position)
		else:
			_release(e.index)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var e := event as InputEventScreenDrag
		if _touches.has(e.index):
			_touches[e.index].pos = e.position
			_update_sticks()
		get_viewport().set_input_as_handled()


func _press(index: int, pos: Vector2) -> void:
	for b: Array in _button_rects():
		if (b[0] as Rect2).grow(8.0).has_point(pos):
			var action: String = b[2]
			if action == "_calibrate":
				_neutral = Vector2.INF
				_touches[index] = {"kind": "button", "action": action}
			elif b[3]:
				Input.action_press(action)
				_touches[index] = {"kind": "hold", "action": action}
			else:
				var ev := InputEventAction.new()
				ev.action = action
				ev.pressed = true
				Input.parse_input_event(ev)
				_touches[index] = {"kind": "button", "action": action}
			queue_redraw()
			return
	var kind := "left" if pos.x < size.x * 0.5 else "right"
	for t: Dictionary in _touches.values():
		if t.kind == kind:
			return  # that stick already has a thumb on it
	_touches[index] = {"kind": kind, "origin": pos, "pos": pos}
	_update_sticks()


func _release(index: int) -> void:
	if not _touches.has(index):
		return
	var t: Dictionary = _touches[index]
	_touches.erase(index)
	if t.kind == "hold":
		Input.action_release(t.action)
	elif t.kind == "button":
		var ev := InputEventAction.new()
		ev.action = t.action
		ev.pressed = false
		Input.parse_input_event(ev)
	_update_sticks()


func _update_sticks() -> void:
	left = Vector2.ZERO
	right = Vector2.ZERO
	var r := _radius()
	for t: Dictionary in _touches.values():
		if t.kind != "left" and t.kind != "right":
			continue
		var v: Vector2 = (t.pos - t.origin) / r
		v = v.limit_length(1.0)
		v.y = -v.y  # screen y grows down, the sticks push up
		if t.kind == "left":
			left = v
		else:
			right = v
	queue_redraw()


func _process(delta: float) -> void:
	if not tilt_enabled or drone == null:
		return
	_update_tilt(delta)


## Phone attitude from the browser's gravity vector, turned into screen axes:
## roll is how far the right edge has dropped, pitch how far the top edge has
## tipped away. Returns INF when no sensor data has arrived.
func _phone_angles() -> Vector2:
	if not OS.has_feature("web"):
		return Vector2.INF
	if _js == null:
		_js = JavaScriptBridge.get_interface("fpvTilt")
		if _js == null:
			return Vector2.INF
	if not bool(_js.ok):
		return Vector2.INF
	var a := deg_to_rad(float(_js.angle))
	var x := float(_js.x)
	var y := float(_js.y)
	var z := float(_js.z)
	var u := Vector3(x * cos(a) - y * sin(a), x * sin(a) + y * cos(a), z)
	if u.length_squared() < 1.0:
		return Vector2.INF
	# The sign of the vector differs between iOS and Android; both angles are
	# used relative to the calibrated pose, so make it consistent first.
	if u.dot(Vector3(0, 1, 1)) < 0.0:
		u = -u
	u = u.normalized()
	return Vector2(rad_to_deg(asin(-u.x)), rad_to_deg(atan2(u.z, u.y)))


func _update_tilt(delta: float) -> void:
	var ang := _phone_angles()
	if ang == Vector2.INF:
		tilt = Vector2.ZERO
		return
	if _neutral == Vector2.INF:
		_neutral = ang
		_history.clear()
		_cooldown = 0.5
		queue_redraw()
	var rel := Vector2(wrapf(ang.x - _neutral.x, -180.0, 180.0), wrapf(ang.y - _neutral.y, -180.0, 180.0))
	var target := Vector2(_tilt_axis(rel.x), _tilt_axis(rel.y))
	tilt = tilt.lerp(target, 1.0 - exp(-delta / 0.04))

	var now := Time.get_ticks_msec() / 1000.0
	_history.append(Vector3(now, rel.x, rel.y))
	while _history.size() > 2 and now - _history[0].x > FLICK_WINDOW:
		_history.pop_front()
	_cooldown = maxf(0.0, _cooldown - delta)

	if flip != Vector2.ZERO:
		var spin := drone.global_basis.transposed() * drone.angular_velocity
		_flip_turned += rad_to_deg(absf(spin.x if flip.y != 0.0 else spin.z)) * delta
		_flip_time += delta
		if _flip_turned >= FLIP_DEGREES or _flip_time >= FLIP_MAX_TIME or not drone.armed:
			flip = Vector2.ZERO
		return
	if _cooldown > 0.0 or _history.size() < 3 or not _flick_allowed():
		return
	var first: Vector3 = _history[0]
	var span := now - first.x
	if span <= 0.0:
		return
	var d_roll := rel.x - first.y
	var d_pitch := rel.y - first.z
	var prev: Vector3 = _history[_history.size() - 2]
	var step := maxf(now - prev.x, 0.001)
	var rate := Vector2((rel.x - prev.y) / step, (rel.y - prev.z) / step)
	# One clear axis: the bigger turn must be twice the other.
	if absf(d_pitch) >= FLICK_ANGLE and absf(d_pitch) > 2.0 * absf(d_roll) and absf(rate.y) > FLICK_RATE:
		# Top tipped toward you (pitch back) = backflip.
		_start_flip(Vector2(0.0, signf(d_pitch)))
	elif absf(d_roll) >= FLICK_ANGLE and absf(d_roll) > 2.0 * absf(d_pitch) and absf(rate.x) > FLICK_RATE:
		_start_flip(Vector2(signf(d_roll), 0.0))


func _flick_allowed() -> bool:
	return drone.armed and drone.model.mode != FlightModel.Mode.ANGLE and not drone.model.turtle \
			and drone.model.ground_distance > FLICK_MIN_HEIGHT


func _start_flip(dir: Vector2) -> void:
	flip = dir
	_flip_turned = 0.0
	_flip_time = 0.0
	_cooldown = FLICK_COOLDOWN
	_history.clear()


func _tilt_axis(deg: float) -> float:
	var m := maxf(absf(deg) - TILT_DEAD, 0.0) / (TILT_FULL - TILT_DEAD)
	return signf(deg) * minf(m, 1.0) * TILT_CAP


func _draw() -> void:
	var r := _radius()
	for t: Dictionary in _touches.values():
		if t.kind == "left" or t.kind == "right":
			var o: Vector2 = t.origin
			draw_circle(o, r, Color(1, 1, 1, 0.08))
			draw_arc(o, r, 0, TAU, 48, Color(1, 1, 1, 0.35), 2.0, true)
			var knob: Vector2 = o + ((t.pos as Vector2) - o).limit_length(r)
			draw_circle(knob, r * 0.38, Color(1, 1, 1, 0.45))
	if _touches.is_empty():
		var hint := "LEFT THUMB: UP/DOWN + TURN" + ("" if tilt_enabled else "      RIGHT THUMB: FLY (RIM = FLIP)")
		draw_string(_font, Vector2(0, size.y - size.y * 0.16), hint, HORIZONTAL_ALIGNMENT_CENTER, size.x,
			int(size.y * 0.026), Color(1, 1, 1, 0.4))
	var fs := int(size.y * 0.028)
	for b: Array in _button_rects():
		var rect: Rect2 = b[0]
		var held := false
		for t: Dictionary in _touches.values():
			held = held or (t.get("action", "") == b[2])
		draw_rect(rect, Color(0, 0, 0, 0.55 if held else 0.35))
		draw_rect(rect, Color(1, 1, 1, 0.35), false, 2.0)
		var label: String = b[1]
		if b[2] == "_calibrate" and not tilt_ready():
			label = "TAP TO ALLOW TILT"
		draw_string(_font, rect.position + Vector2(0, rect.size.y * 0.5 + fs * 0.35), label,
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, fs, Color(1, 1, 1, 0.9))

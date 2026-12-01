class_name OSDOverlay
extends Control
## Graphic OSD elements drawn in white with a dark outline like Betaflight's:
## artificial horizon with side bars (ANGLE mode), home arrow, link-quality bar,
## and an optional pair of virtual sticks so keyboard pilots can see exactly
## what the radio is sending.

const WHITE := Color(1, 1, 1, 0.92)
const SHADOW := Color(0, 0, 0, 0.7)

var drone: Drone
var show_horizon := false
var show_sticks := true
var link_quality := 1.0
var _timer := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = 1.0 / 30.0
		queue_redraw()


func _draw() -> void:
	if drone == null:
		return
	var c := size * 0.5
	var b := drone.get_global_transform_interpolated().basis
	if show_horizon:
		_draw_horizon(c, b)
	_draw_home(c, b)
	_draw_link(Vector2(size.x - 160, 118))
	if show_sticks:
		_draw_sticks(Vector2(c.x, size.y - 70))


func _draw_horizon(c: Vector2, b: Basis) -> void:
	var fwd := -b.z
	var pitch := atan2(fwd.y, Vector2(fwd.x, fwd.z).length())
	var roll := atan2(-b.x.y, b.y.y)
	var px_per_rad := size.y * 0.9
	var offset := clampf(pitch * px_per_rad, -size.y * 0.3, size.y * 0.3)
	# The horizon turns against the quad's roll and drops as the nose comes up.
	var dir := Vector2(cos(roll), -sin(roll))
	var down := Vector2(sin(roll), cos(roll))
	var centre := c + down * offset
	for k in range(-6, 7):
		if k == 0:
			continue
		var a := centre + dir * (k * 22.0 - signf(k) * 8.0)
		_line(a, a + dir * 14.0)
	# Side bars.
	for side in [-1.0, 1.0]:
		var x: float = c.x + side * size.x * 0.22
		_line(Vector2(x, c.y - 90), Vector2(x, c.y + 90))
		_line(Vector2(x, c.y), Vector2(x - side * 10.0, c.y))


func _draw_home(c: Vector2, b: Basis) -> void:
	var to_home := drone.spawn_transform.origin - drone.global_position
	to_home.y = 0.0
	var dist := to_home.length()
	if dist < 3.0:
		return
	var fwd := -b.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		return
	var angle := fwd.normalized().signed_angle_to(to_home.normalized(), Vector3.UP)
	var p := Vector2(c.x, 96)
	var d := Vector2(sin(-angle), -cos(-angle))
	var side := Vector2(-d.y, d.x)
	var tip := p + d * 13.0
	var pts := PackedVector2Array([tip, p - d * 9.0 + side * 9.0, p - d * 4.0, p - d * 9.0 - side * 9.0])
	draw_colored_polygon(pts, SHADOW)
	var inner := PackedVector2Array()
	for q in pts:
		inner.append(p + (q - p) * 0.8)
	draw_colored_polygon(inner, WHITE)


func _draw_link(p: Vector2) -> void:
	for i in 5:
		var h := 6.0 + i * 4.0
		var r := Rect2(p.x + i * 7.0, p.y - h, 5.0, h)
		draw_rect(r.grow(1.0), SHADOW)
		draw_rect(r, WHITE if link_quality > i * 0.2 + 0.05 else Color(1, 1, 1, 0.15))


func _draw_sticks(p: Vector2) -> void:
	var s := drone.current_sticks()  # throttle, yaw, pitch, roll
	var half := 30.0
	for k in 2:
		var centre := p + Vector2((k * 2 - 1) * 46.0, 0)
		var r := Rect2(centre - Vector2(half, half), Vector2(half, half) * 2.0)
		draw_rect(r, Color(0, 0, 0, 0.35))
		draw_rect(r, Color(1, 1, 1, 0.5), false, 1.0)
		var dot := Vector2(s.y, -(s.x * 2.0 - 1.0)) if k == 0 else Vector2(s.w, -s.z)
		draw_circle(centre + dot * (half - 4.0), 5.0, SHADOW)
		draw_circle(centre + dot * (half - 4.0), 3.5, WHITE)


func _line(a: Vector2, b: Vector2) -> void:
	draw_line(a, b, SHADOW, 4.0)
	draw_line(a, b, WHITE, 2.0)

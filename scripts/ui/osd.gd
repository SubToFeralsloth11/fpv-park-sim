class_name OSD
extends Control
## Betaflight-style on-screen display drawn over the (lens-distorted) camera feed,
## plus the controls/help panel.

const HELP := """[b]FPV PARK SIM - KEYBOARD CONTROLS[/b]

[b]Left stick[/b]   W / S  throttle up / down (stays where you leave it)
               A / D  yaw left / right
[b]Right stick[/b]  Up / Down (or I / K)  pitch forward / back
               Left / Right (or J / L)  roll left / right
               Hold longer = more stick. Tap = small correction.

SPACE  hold: punch to full throttle      Q  hold: chop throttle to zero
E  arm / disarm (throttle must be low)   R  reset to pad, fresh battery
   (upside down after a crash? E arms TURTLE mode: push a stick to flip over)
F  flight mode: ACRO (real FPV) / ANGLE (self-level)
G  rates: smooth / freestyle / snappy    [ ]  stick speed slower / faster
C  camera: FPV / chase / line of sight   T  FPV camera uptilt
H  show / hide this help                 ESC  pause
V  graphics: performance / balanced / high / ultra

[b]Flips & rolls:[/b] punch up, chop throttle (Q), hold full roll or pitch until
you come round, then catch it with throttle. Power loop: pitch back while
holding throttle. Acro does not self-level - that's what real quads do."""

var drone: Drone
var camera_mode_name := "FPV"
var graphics_name := ""
var render_scale := 1.0
var _font := SystemFont.new()
var _labels := {}
var _help: RichTextLabel
var _help_panel: PanelContainer
var _blink := 0.0
var _fps_timer := 0.0
var _osd_timer := 0.0
var _notice := ""
var _notice_timer := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font.font_names = PackedStringArray(["Menlo", "Monaco", "Consolas", "DejaVu Sans Mono", "Courier New"])
	_font.font_weight = 700
	_make("mode", Control.PRESET_TOP_LEFT, Vector2(40, 28), 22)
	_make("rates", Control.PRESET_TOP_LEFT, Vector2(40, 58), 16)
	_make("battery", Control.PRESET_TOP_RIGHT, Vector2(-40, 28), 22)
	_make("mah", Control.PRESET_TOP_RIGHT, Vector2(-40, 58), 18)
	_make("timer", Control.PRESET_BOTTOM_RIGHT, Vector2(-40, -40), 22)
	_make("throttle", Control.PRESET_BOTTOM_LEFT, Vector2(40, -100), 20)
	_make("speed", Control.PRESET_BOTTOM_LEFT, Vector2(40, -70), 20)
	_make("alt", Control.PRESET_BOTTOM_LEFT, Vector2(40, -40), 20)
	_make("status", Control.PRESET_CENTER, Vector2(0, -120), 34)
	_make("warning", Control.PRESET_CENTER, Vector2(0, 120), 22)
	_make("crosshair", Control.PRESET_CENTER, Vector2(0, 0), 26)
	_make("info", Control.PRESET_BOTTOM_RIGHT, Vector2(-40, -70), 14)
	_make("fps", Control.PRESET_TOP_RIGHT, Vector2(-40, 88), 13)
	_labels.crosshair.text = "-+-"

	_help_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.62)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(22)
	_help_panel.add_theme_stylebox_override("panel", sb)
	_help_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_help_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_help_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_help_panel)
	_help = RichTextLabel.new()
	_help.bbcode_enabled = true
	_help.fit_content = true
	_help.custom_minimum_size = Vector2(760, 0)
	_help.add_theme_font_override("normal_font", _font)
	var bold := SystemFont.new()
	bold.font_names = _font.font_names
	bold.font_weight = 800
	_help.add_theme_font_override("bold_font", bold)
	_help.add_theme_font_size_override("normal_font_size", 15)
	_help.add_theme_font_size_override("bold_font_size", 16)
	_help.text = HELP
	_help_panel.add_child(_help)


## Shows a short message in the warning slot for a few seconds.
func notify(text: String) -> void:
	_notice = text
	_notice_timer = 3.0


func toggle_help() -> void:
	_help_panel.visible = not _help_panel.visible


func help_visible() -> bool:
	return _help_panel.visible



func _make(key: String, preset: int, offset: Vector2, font_size: int) -> void:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font = _font
	ls.font_size = font_size
	ls.font_color = Color(1, 1, 1, 0.95)
	ls.outline_size = 5
	ls.outline_color = Color(0, 0, 0, 0.85)
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	l.set_anchors_and_offsets_preset(preset)
	match preset:
		Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		Control.PRESET_CENTER:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.grow_horizontal = Control.GROW_DIRECTION_BOTH
			l.grow_vertical = Control.GROW_DIRECTION_BOTH
	if preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT]:
		l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	l.position += offset
	_labels[key] = l


func _process(delta: float) -> void:
	if drone == null:
		return
	_blink = fmod(_blink + delta, 1.0)
	_fps_timer -= delta
	if _fps_timer <= 0.0:
		_fps_timer = 0.5
		_labels.fps.text = "%d FPS  RES %d%%" % [Engine.get_frames_per_second(), int(round(render_scale * 100.0))]
	# Text re-layout isn't free: refresh at 20 Hz like a real OSD, not every frame.
	_osd_timer -= delta
	if _osd_timer > 0.0:
		return
	_osd_timer = 0.05
	var m := drone.model
	var cell := m.voltage / m.cells
	var mode_name := "TURTLE" if m.turtle and drone.armed else ("ACRO" if m.mode == FlightModel.Mode.ACRO else "ANGLE")
	_labels.mode.text = mode_name + "  " + camera_mode_name
	_labels.rates.text = "RATES %s  STICK %.2fs  TILT %d°" % [m.rate_preset_name(), drone.sticks.ramp_time, int(drone.uptilt_deg())]
	_labels.battery.text = "%.1fV  %.2fV/c" % [m.voltage, cell]
	var battery_color := Color(1, 0.3, 0.25) if cell < 3.5 and _blink < 0.5 else Color(1, 1, 1, 0.95)
	if _labels.battery.label_settings.font_color != battery_color:
		_labels.battery.label_settings.font_color = battery_color
	_labels.mah.text = "%4d mAh  %3d A" % [int(m.mah_used), int(m.current)]
	var t := int(drone.flight_time)
	_labels.timer.text = "%02d:%02d" % [t / 60, t % 60]
	var sticks := drone.current_sticks()
	_labels.throttle.text = "THR %3d%%" % int(round(sticks.x * 100.0))
	_labels.speed.text = "%3d km/h" % int(drone.speed_kmh())
	_labels.alt.text = "ALT %5.1f m" % (drone.global_position.y - drone.spawn_transform.origin.y + 0.08)
	_labels.info.text = "TOP %d km/h   GFX %s" % [int(drone.top_speed * 3.6), graphics_name]

	var status := ""
	if drone.is_crashed:
		status = "CRASH"
	elif not drone.armed:
		status = "DISARMED"
	_labels.status.text = status
	_labels.status.visible = status != "" and (_blink < 0.6 or not drone.is_crashed)

	var warn := ""
	_notice_timer -= 0.05
	if _notice_timer > 0.0:
		warn = _notice
	elif drone.arm_block_timer > 0.0:
		warn = "ARM BLOCKED: " + drone.arm_block_reason
	elif drone.is_crashed:
		warn = "Props broken.  R to reset"
	elif not drone.armed:
		warn = "Throttle down (S), E to arm   |   H help"
	elif cell < 3.4:
		warn = "LAND NOW - BATTERY"
	elif cell < 3.55:
		warn = "LOW BATTERY"
	_labels.warning.text = warn
	_labels.crosshair.visible = camera_mode_name == "FPV"



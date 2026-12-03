class_name OSD
extends Control
## Betaflight-style on-screen display drawn over the (lens-distorted) camera feed:
## flight data, warnings, home distance, link quality, race timer, trick and gap
## callouts, the post-flight stats screen, and the controls/help panel.

const HELP := """[b]FPV PARK SIM - HOW TO FLY[/b]

[b]1. Take off[/b]   hold W to climb, S to come down. Let go and it hovers.
               SHIFT + W / S: climb or drop fast (it brakes before the ground).
[b]2. Fly[/b]        UP/DOWN arrows fly forward/back, LEFT/RIGHT slide sideways.
               A / D turn left / right.
[b]3. Flip![/b]      hold [b]SHIFT + an arrow[/b]: SHIFT+DOWN backflip, SHIFT+UP frontflip,
               SHIFT+LEFT/RIGHT roll. Let go of the arrow when it comes round:
               the quad levels itself. Climb high first.
[b]4. Tricks[/b]     press [b]X[/b] (HORIZON): it stops levelling and holds any angle, so
               roll sideways or flip upside down and stay there. W/S thrust.
               Press X again and it levels itself.
[b]Crashed?[/b]      R back to the pad.  B flip it upright right here.

[b]When you get better[/b]
F  flight mode: HORIZON (easy, flips) / ACRO (real freestyle, no levelling)
   / ANGLE (always level, no flips)
M  throttle: AUTO-HOVER / MANUAL (W/S move the throttle and it stays put)
Z hold: full throttle   Q hold: cut throttle (chop before a flip, catch after)
SPACE hold: slow-mo   L: replay the last 30 s (L again to exit)
In ACRO the arrows alone reach full stick: hold to flip, tap to correct.

E  arm / disarm      C  camera: FPV / chase / from the ground   T  camera tilt
G  rates             [ ]  stick speed     P  next spawn spot     N  race gates
V  graphics          ESC  menu + settings     F11 fullscreen   F12 screenshot
Find the freestyle gaps: windows, slab holes, the atrium, between trees...

[b]Press ENTER (or H) to close this and fly.[/b]"""

const FEED_TIME := 2.6

var drone: Drone
var camera_mode_name := "FPV"
var graphics_name := ""
var render_scale := 1.0
var link_quality := 1.0
var race_text := ""
var gaps_text := ""
var _font := SystemFont.new()
var _labels := {}
var _help: RichTextLabel
var _help_panel: PanelContainer
var _stats_panel: PanelContainer
var _stats: RichTextLabel
var _stats_timer := 0.0
var _blink := 0.0
var _fps_timer := 0.0
var _osd_timer := 0.0
var _notice := ""
var _notice_timer := 0.0
var _feed: Array[Dictionary] = []  # {text, age}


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
	_make("fps", Control.PRESET_TOP_RIGHT, Vector2(-40, 88), 13)
	_make("lq", Control.PRESET_TOP_RIGHT, Vector2(-82, 112), 15)
	_make("race", Control.PRESET_CENTER_TOP, Vector2(0, 24), 24)
	_make("home", Control.PRESET_CENTER_TOP, Vector2(0, 112), 15)
	_make("timer", Control.PRESET_BOTTOM_RIGHT, Vector2(-40, -40), 22)
	_make("info", Control.PRESET_BOTTOM_RIGHT, Vector2(-40, -70), 14)
	_make("gaps", Control.PRESET_BOTTOM_RIGHT, Vector2(-40, -92), 14)
	_make("throttle", Control.PRESET_BOTTOM_LEFT, Vector2(40, -100), 20)
	_make("speed", Control.PRESET_BOTTOM_LEFT, Vector2(40, -70), 20)
	_make("alt", Control.PRESET_BOTTOM_LEFT, Vector2(40, -40), 20)
	_make("status", Control.PRESET_CENTER, Vector2(0, -120), 34)
	_make("warning", Control.PRESET_CENTER, Vector2(0, 120), 22)
	_make("feed", Control.PRESET_CENTER, Vector2(0, 185), 24)
	_make("crosshair", Control.PRESET_CENTER, Vector2(0, 0), 26)
	_labels.crosshair.text = "-+-"
	_labels.feed.label_settings.font_color = Color(1.0, 0.85, 0.3)

	_help_panel = _panel()
	_help = _rich(760)
	_help.text = HELP
	_help_panel.add_child(_help)
	_help_panel.visible = not Lite.touch  # keyboard help; phones get on-screen prompts
	_stats_panel = _panel()
	_stats = _rich(420)
	_stats_panel.add_child(_stats)
	_stats_panel.visible = false


## Shows a short message in the warning slot for a few seconds.
func notify(text: String, seconds := 3.0) -> void:
	_notice = text
	_notice_timer = seconds


## Adds a line to the trick/gap feed under the crosshair.
func callout(text: String) -> void:
	_feed.append({"text": text, "age": 0.0})
	if _feed.size() > 3:
		_feed.pop_front()


func show_stats(stats: Dictionary, tricks: Dictionary) -> void:
	var t := int(stats.time)
	var lines := "[b]FLIGHT STATS[/b]\n\n"
	lines += "Flight time    %02d:%02d\n" % [t / 60, t % 60]
	lines += "Top speed      %d km/h\n" % int(stats.top_speed)
	lines += "Max altitude   %.1f m\n" % stats.max_altitude
	lines += "Max distance   %d m\n" % int(stats.max_distance)
	lines += "Used           %d mAh\n" % int(stats.mah)
	lines += "Min voltage    %.2f V/cell\n" % (stats.min_voltage / drone.model.cells)
	var total := 0
	for k in tricks:
		total += tricks[k]
	lines += "Tricks         %d\n" % total
	var names := tricks.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return tricks[a] > tricks[b])
	for k in names.slice(0, 5):
		lines += "   %-18s x%d\n" % [k, tricks[k]]
	if stats.crashed:
		lines += "\n[color=#ff6040]Ended in a crash[/color]"
	_stats.text = lines
	_stats_panel.visible = true
	_stats_timer = 9.0


func hide_stats() -> void:
	_stats_panel.visible = false


## True while a panel covers the middle of the screen.
func panel_open() -> bool:
	return _help_panel.visible or _stats_panel.visible


func toggle_help() -> void:
	_help_panel.visible = not _help_panel.visible


func help_visible() -> bool:
	return _help_panel.visible


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.62)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	return panel


func _rich(width: float) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.custom_minimum_size = Vector2(width, 0)
	r.add_theme_font_override("normal_font", _font)
	var bold := SystemFont.new()
	bold.font_names = _font.font_names
	bold.font_weight = 800
	r.add_theme_font_override("bold_font", bold)
	r.add_theme_font_size_override("normal_font_size", 15)
	r.add_theme_font_size_override("bold_font_size", 16)
	return r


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
		Control.PRESET_CENTER, Control.PRESET_CENTER_TOP:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.grow_horizontal = Control.GROW_DIRECTION_BOTH
			if preset == Control.PRESET_CENTER:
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
	if _stats_panel.visible:
		_stats_timer -= delta
		if _stats_timer <= 0.0 or drone.armed:
			_stats_panel.visible = false
	for f in _feed:
		f.age += delta
	while not _feed.is_empty() and _feed[0].age > FEED_TIME:
		_feed.pop_front()
	# Text re-layout isn't free: refresh at 20 Hz like a real OSD, not every frame.
	_osd_timer -= delta
	if _osd_timer > 0.0:
		return
	_osd_timer = 0.05
	var m := drone.model
	var cell := m.voltage / m.cells
	var mode_name := "TURTLE" if m.turtle and drone.armed else m.mode_name()
	_labels.mode.text = mode_name + ("" if m.airmode else " NO-AIR") + (" AUTO-ALT" if drone.auto_hover else "") + "  " + camera_mode_name
	_labels.rates.text = "RATES %s  STICK %.2fs  TILT %d°" % [m.rate_preset_name(), drone.sticks.ramp_time, int(drone.uptilt_deg())]
	_labels.battery.text = "%.1fV  %.2fV/c" % [m.voltage, cell]
	var battery_color := Color(1, 0.3, 0.25) if cell < 3.5 and _blink < 0.5 else Color(1, 1, 1, 0.95)
	if _labels.battery.label_settings.font_color != battery_color:
		_labels.battery.label_settings.font_color = battery_color
	_labels.mah.text = "%4d mAh  %3d A" % [int(m.mah_used), int(m.current)]
	_labels.lq.text = "LQ %3d" % int(round(link_quality * 100.0))
	var t := int(drone.flight_time)
	_labels.timer.text = "%02d:%02d" % [t / 60, t % 60]
	var sticks := drone.current_sticks()
	_labels.throttle.text = "THR %3d%%" % int(round(sticks.x * 100.0))
	_labels.speed.text = "%3d km/h" % int(drone.speed_kmh())
	_labels.alt.text = "ALT %5.1f m" % (drone.global_position.y - drone.spawn_transform.origin.y + Drone.SPAWN_LIFT)
	_labels.info.text = "TOP %d km/h   GFX %s" % [int(drone.top_speed * 3.6), graphics_name]
	_labels.gaps.text = gaps_text
	_labels.race.text = race_text
	var home := drone.spawn_transform.origin - drone.global_position
	var home_dist := Vector2(home.x, home.z).length()
	_labels.home.text = "%d m" % int(home_dist) if home_dist >= 3.0 else ""

	var status := ""
	if drone.is_crashed:
		status = "CRASH"
	elif not drone.armed:
		status = "DISARMED"
	_labels.status.text = status
	_labels.status.visible = status != "" and (_blink < 0.6 or not drone.is_crashed) and not panel_open()

	var warn := ""
	_notice_timer -= 0.05
	if _notice_timer > 0.0:
		warn = _notice
	elif drone.arm_block_timer > 0.0:
		warn = "ARM BLOCKED: " + drone.arm_block_reason
	elif drone.is_crashed:
		warn = "Props broken.  Tap RESET" if Lite.touch else "Props broken.  R to reset   B to set it upright here"
	elif not drone.armed:
		if Lite.touch:
			warn = "Push your LEFT thumb up to take off"
		elif drone.auto_hover:
			warn = "Hold W to take off   |   H help   ESC menu"
		else:
			warn = "Throttle down (S), E to arm   |   H help   ESC menu"
	elif cell < 3.4:
		warn = "LAND NOW - BATTERY"
	elif cell < 3.55:
		warn = "LOW BATTERY"
	elif drone.worst_prop() < 0.75:
		warn = "PROP DAMAGE - VIBRATION"
	elif link_quality < 0.35:
		warn = "VIDEO LINK WEAK"
	_labels.warning.text = warn
	_labels.warning.visible = not _help_panel.visible
	_labels.crosshair.visible = camera_mode_name == "FPV" and not _help_panel.visible
	var feed := PackedStringArray()
	for f in _feed:
		feed.append(f.text)
	_labels.feed.text = "\n".join(feed)

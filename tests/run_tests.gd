extends SceneTree
## Headless tests: flight model physics, keyboard stick feel, and the real quad
## in the physics engine (arming, take-off, crash, reset).
## Run: godot --headless --path . -s res://tests/run_tests.gd

const DT := 1.0 / 240.0

var failures := 0
var checks := 0


class Body:
	var basis := Basis.IDENTITY
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var w := Vector3.ZERO  # world angular velocity


func _initialize() -> void:
	_run()


func _run() -> void:
	_test_rates()
	_test_hover_throttle()
	_test_roll_tracking()
	_test_flip()
	_test_airmode_at_zero_throttle()
	_test_angle_mode_levels()
	_test_horizon_mode()
	_test_top_speed()
	_test_battery_sag()
	_test_keyboard_sticks()
	_test_ground_effect()
	_test_prop_damage_model()
	_test_airmode_off()
	_test_tricks()
	_test_settings_roundtrip()
	await _test_physics_integration()
	await _test_auto_hover()
	await _test_fly_into_buildings()
	print("\n%d checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)


func check(cond: bool, what: String) -> void:
	checks += 1
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		print("  FAIL ", what)


func sim(m: FlightModel, b: Body, thr: float, yaw: float, pitch: float, roll: float,
		armed := true, lock_rotation := false) -> void:
	m.step(DT, b.basis, b.vel, b.w, thr, yaw, pitch, roll, armed)
	b.vel += (m.force / m.mass + Vector3(0, -9.8, 0)) * DT
	b.pos += b.vel * DT
	if lock_rotation:
		return
	var inv := b.basis.transposed()
	var wb := inv * b.w
	var tb := inv * m.torque
	var wdot := (tb - wb.cross(m.inertia * wb)) / m.inertia
	wb += wdot * DT
	b.w = b.basis * wb
	if b.w.length() > 1e-6:
		b.basis = (Basis(b.w.normalized(), b.w.length() * DT) * b.basis).orthonormalized()


func body_rate(b: Body) -> Vector3:
	return b.basis.transposed() * b.w


func _test_rates() -> void:
	print("rates")
	var m := FlightModel.new()
	check(is_zero_approx(m.actual_rate(0.0, 0)), "centre stick gives zero rate")
	check(absf(rad_to_deg(m.actual_rate(1.0, 2)) - m.max_rate.z) < 0.01, "full stick gives max rate")
	check(absf(m.actual_rate(-1.0, 2) + m.actual_rate(1.0, 2)) < 1e-6, "rates are symmetric")
	var a := m.actual_rate(0.25, 0)
	var b := m.actual_rate(0.5, 0)
	var c := m.actual_rate(0.75, 0)
	check(a < b and b < c, "rates are monotonic")
	check(rad_to_deg(m.actual_rate(0.1, 0)) < 25.0, "fine control near centre (< 25 deg/s at 10% stick)")


func hover_throttle() -> float:
	var lo := 0.0
	var hi := 1.0
	for _i in 18:
		var t := (lo + hi) * 0.5
		var m := FlightModel.new()
		var b := Body.new()
		for _s in 240:
			sim(m, b, t, 0, 0, 0, true, true)
		if b.vel.y > 0.0:
			hi = t
		else:
			lo = t
	return (lo + hi) * 0.5


func _test_hover_throttle() -> void:
	print("hover")
	var t := hover_throttle()
	print("    hover throttle %.3f" % t)
	check(t > 0.2 and t < 0.42, "hovers at a realistic 20-42%% throttle (got %.0f%%)" % (t * 100.0))


func _test_roll_tracking() -> void:
	print("rate tracking")
	var m := FlightModel.new()
	var b := Body.new()
	var t := hover_throttle()
	for _i in 96:  # 0.4 s full right roll
		sim(m, b, t, 0, 0, 1.0)
	var rate := rad_to_deg(-body_rate(b).z)
	print("    roll rate after 0.4 s: %.0f deg/s (max %.0f)" % [rate, m.max_rate.z])
	check(absf(rate - m.max_rate.z) < m.max_rate.z * 0.1, "full roll reaches max rate within 10%")
	check(absf(rad_to_deg(body_rate(b).x)) < 40.0, "pitch stays quiet during a roll")


func _test_flip() -> void:
	print("flip")
	var m := FlightModel.new()
	var b := Body.new()
	m._rng.seed = 7  # prop-wash turbulence is random; keep the test repeatable
	var sticks := KeyboardSticks.new()
	var angle := 0.0
	var time := 0.0
	# Keyboard: hold right arrow until the quad has gone all the way round.
	while angle < TAU and time < 2.0:
		sticks.update(DT, false, false, false, false, false, false, false, true, false, false)
		sim(m, b, 0.3, 0, 0, sticks.roll)
		angle += -body_rate(b).z * DT
		time += DT
	print("    360 deg keyboard roll took %.2f s" % time)
	check(time < 0.9, "keyboard roll flip completes in under 0.9 s")
	for _i in 84:  # release for 0.35 s
		sticks.update(DT, false, false, false, false, false, false, false, false, false, false)
		sim(m, b, 0.3, 0, 0, sticks.roll)
	var residual := rad_to_deg(body_rate(b).length())
	print("    residual rate after release: %.1f deg/s" % residual)
	# Sinking after the roll puts it in its own prop wash, which shakes it a little.
	check(residual < 15.0, "rotation stops cleanly after the stick is released")


func _test_airmode_at_zero_throttle() -> void:
	print("airmode")
	var m := FlightModel.new()
	var b := Body.new()
	for _i in 72:
		sim(m, b, 0.0, 0, 1.0, 0)
	var rate := rad_to_deg(-body_rate(b).x)
	print("    pitch rate at zero throttle: %.0f deg/s" % rate)
	check(rate > m.max_rate.x * 0.8, "full authority at zero throttle (airmode)")


func _test_angle_mode_levels() -> void:
	print("angle mode")
	var m := FlightModel.new()
	m.mode = FlightModel.Mode.ANGLE
	var b := Body.new()
	b.basis = Basis(Vector3.FORWARD, deg_to_rad(70.0))
	var t := hover_throttle()
	for _i in 360:
		sim(m, b, t, 0, 0, 0)
	check(b.basis.y.y > 0.995, "self-levels from 70 deg bank in 1.5 s")
	for _i in 480:
		sim(m, b, t, 0, 1.0, 0)
	var tilt := rad_to_deg(acos(clampf(b.basis.y.y, -1, 1)))
	check(absf(tilt - m.angle_max_deg) < 4.0, "full stick holds the angle limit (%.0f deg)" % tilt)


func _test_top_speed() -> void:
	print("top speed")
	var best := 0.0
	for tilt in [55.0, 65.0, 75.0]:
		var m := FlightModel.new()
		var b := Body.new()
		b.basis = Basis(Vector3.RIGHT, deg_to_rad(-tilt))
		for _i in 240 * 12:
			sim(m, b, 1.0, 0, 0, 0, true, true)
		var horizontal := Vector2(b.vel.x, b.vel.z).length() * 3.6
		print("    %d deg nose-down, full throttle: %.0f km/h, climb %.1f m/s" % [tilt, horizontal, b.vel.y])
		best = maxf(best, horizontal)
	check(best > 120.0 and best < 190.0, "top speed of a 5\" quad is 120-190 km/h (got %.0f)" % best)


func _test_battery_sag() -> void:
	print("battery")
	var m := FlightModel.new()
	var b := Body.new()
	var t := hover_throttle()
	for _i in 240:
		sim(m, b, t, 0, 0, 0, true, true)
	var hover_amps := m.current
	for _i in 240 * 3:
		sim(m, b, 1.0, 0, 0, 0, true, true)
	print("    hover %.0f A, punch %.0f A, %.1f V under load, %d mAh" % [hover_amps, m.current, m.voltage, int(m.mah_used)])
	check(hover_amps > 6.0 and hover_amps < 20.0, "hover current 6-20 A")
	check(m.voltage < 23.0 and m.voltage > 19.0, "full-throttle punch sags the pack below 23 V")
	check(m.mah_used > 60.0, "mAh are consumed")


func _test_keyboard_sticks() -> void:
	print("keyboard sticks")
	var s := KeyboardSticks.new()
	for _i in 12:  # 50 ms tap
		s.update(DT, false, false, false, false, false, false, false, true, false, false)
	check(s.roll > 0.0 and s.roll < 0.12, "a tap is a small correction (%.3f)" % s.roll)
	for _i in 96:
		s.update(DT, false, false, false, false, false, false, false, true, false, false)
	check(s.roll > 0.97, "holding reaches full deflection")
	for _i in 60:
		s.update(DT, false, false, false, false, false, false, false, false, false, false)
	check(absf(s.roll) < 0.02, "released stick springs back to centre")
	for _i in 240:
		s.update(DT, true, false, false, false, false, false, false, false, false, false)
	var held := s.throttle
	for _i in 120:
		s.update(DT, false, false, false, false, false, false, false, false, false, false)
	check(held > 0.35 and is_equal_approx(s.throttle, held), "throttle stays where it was left (%.2f)" % held)
	for _i in 60:
		s.update(DT, false, false, false, false, false, false, false, false, true, false)
	check(s.throttle_out > 0.95, "space punches to full throttle")
	for _i in 120:
		s.update(DT, false, false, false, false, false, false, false, false, false, true)
	check(s.throttle_out < 0.01, "Q chops throttle to zero")
	for _i in 120:
		s.update(DT, false, false, false, false, false, false, false, false, false, false)
	check(absf(s.throttle_out - held) < 0.01, "throttle returns to the held position after punch/chop")


func _test_physics_integration() -> void:
	print("physics integration")
	var root := Node3D.new()
	get_root().add_child(root)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(200, 2, 200)
	floor_shape.shape = fb
	floor_shape.position.y = -1.0
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var wb := BoxShape3D.new()
	wb.size = Vector3(40, 30, 1)
	wall_shape.shape = wb
	wall.add_child(wall_shape)
	wall.position = Vector3(0, 15, -45)
	root.add_child(wall)

	var drone: Drone = load("res://scenes/drone.tscn").instantiate()
	root.add_child(drone)
	drone.set_spawn(Transform3D.IDENTITY)
	drone.stick_override = {"throttle": 0.0}
	await _physics(120)
	check(absf(drone.global_position.y) < 0.15 and drone.linear_velocity.length() < 0.2, "quad rests on the ground disarmed")

	drone.stick_override = {"throttle": 0.6}
	await _physics(2)
	drone.toggle_arm()
	check(not drone.armed, "arming is refused with throttle up")
	drone.stick_override = {"throttle": 0.0}
	await _physics(2)
	drone.toggle_arm()
	check(drone.armed, "arms with throttle low")
	drone.stick_override = {"throttle": 0.55}
	await _physics(240)
	print("    after 1 s at 55%% throttle: y=%.2f m" % drone.global_position.y)
	check(drone.global_position.y > 1.5, "takes off")
	check(drone.global_transform.basis.y.y > 0.97, "stays level without stick input")

	drone.model.mode = FlightModel.Mode.ANGLE
	drone.stick_override = {"throttle": 0.45, "pitch": 1.0}
	var crashed := [false]
	drone.crashed.connect(func(_s: float) -> void: crashed[0] = true)
	for _i in 240 * 6:
		await physics_frame
		if crashed[0]:
			break
	print("    impact %.1f m/s at z=%.1f" % [drone.last_impact, drone.global_position.z])
	check(crashed[0] and drone.is_crashed and not drone.armed, "full-speed wall hit crashes and disarms")

	drone.reset_to_spawn()
	drone.stick_override = {"throttle": 0.0}
	await _physics(30)
	check(drone.global_position.distance_to(Vector3(0, Drone.SPAWN_LIFT, 0)) < 0.2 and not drone.is_crashed,
		"reset puts the quad back on the pad")
	check(drone.model.mah_used < 1.0, "reset gives a fresh battery")

	# Upside down on the ground: arming enters turtle mode, a stick flips it back.
	drone.set_spawn(Transform3D(Basis(Vector3.BACK, PI), Vector3(0, 0.2, 0)))
	drone.reset_to_spawn()
	drone.stick_override = {"throttle": 0.0}
	await _physics(240)
	check(drone.global_basis.y.y < -0.9, "quad lies on its back")
	drone.toggle_arm()
	check(drone.armed and drone.model.turtle, "arming upside down enters turtle mode")
	drone.stick_override = {"throttle": 0.0, "roll": 1.0}
	for _i in 240 * 3:
		await physics_frame
		if not drone.armed:
			break
	drone.stick_override = {"throttle": 0.0}
	await _physics(240)
	print("    after turtle: up.y=%.2f armed=%s turtle=%s props=%.2f impact=%.1f" % [drone.global_basis.y.y, drone.armed, drone.model.turtle, drone.worst_prop(), drone.last_impact])
	check(drone.global_basis.y.y > 0.9 and not drone.armed and not drone.model.turtle,
		"turtle flips it upright and disarms")

	# A moderate knock chips a prop instead of ending the flight.
	drone.set_spawn(Transform3D(Basis.IDENTITY, Vector3(0, 2.0, -43.2)))
	drone.reset_to_spawn()
	drone.model.mode = FlightModel.Mode.ANGLE
	drone.stick_override = {"throttle": 0.0}
	await _physics(3)
	drone.toggle_arm()
	drone.stick_override = {"throttle": 0.31}
	await _physics(20)
	drone.linear_velocity = Vector3(0, 0, -7.0)
	await _physics(90)
	print("    after a 7 m/s knock: worst prop %.2f, crashed=%s" % [drone.worst_prop(), drone.is_crashed])
	check(not drone.is_crashed and drone.worst_prop() < 0.95, "a 7 m/s wall knock chips a prop without a crash")
	drone.reset_to_spawn()
	await _physics(5)
	check(is_equal_approx(drone.worst_prop(), 1.0), "reset fits fresh props")

	# B puts a tumbled quad back upright where it is.
	drone.set_spawn(Transform3D(Basis(Vector3.BACK, PI), Vector3(5, 0.2, 0)))
	drone.reset_to_spawn()
	await _physics(120)
	drone.recover_here()
	await _physics(60)
	check(drone.global_basis.y.y > 0.95 and drone.global_position.distance_to(Vector3(5, 0, 0)) < 1.0,
		"recover puts the quad upright in place")
	root.queue_free()


func _test_horizon_mode() -> void:
	print("horizon mode")
	var m := FlightModel.new()
	m.mode = FlightModel.Mode.HORIZON
	var b := Body.new()
	var t := hover_throttle()
	var max_tilt := 0.0
	for _i in 480:
		sim(m, b, t, 0, FlightModel.HORIZON_LEVEL_STICK, 0)
		max_tilt = maxf(max_tilt, rad_to_deg(acos(clampf(b.basis.y.y, -1, 1))))
	check(absf(max_tilt - m.angle_max_deg) < 5.0, "cruise stick tilts to the angle limit without flipping (%.0f deg)" % max_tilt)
	b = Body.new()
	m.reset_controller()
	var turned := 0.0
	var steps := 0
	while turned < TAU and steps < 480:
		sim(m, b, 0.0, 0, -1.0, 0)
		turned += body_rate(b).x * DT
		steps += 1
	print("    full stick back: 360 deg in %.2f s" % (steps * DT))
	check(turned >= TAU, "full stick back flips all the way round")
	b.basis = Basis(Vector3.BACK, PI * 0.9)  # let go nearly upside down
	b.w = Vector3.ZERO
	m.reset_controller()
	for _i in 480:
		sim(m, b, t, 0, 0, 0)
	check(b.basis.y.y > 0.98, "letting go upside down levels itself in 2 s")


## Keyboard path of the real quad: W arms and climbs, hands off holds height,
## cruise stick flies forward without losing it, SHIFT throws a flip.
func _test_auto_hover() -> void:
	print("auto-hover")
	load("res://scripts/main.gd").register_bindings()
	var root := Node3D.new()
	get_root().add_child(root)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(400, 2, 400)
	floor_shape.shape = fb
	floor_shape.position.y = -1.0
	floor_body.add_child(floor_shape)
	root.add_child(floor_body)
	var drone: Drone = load("res://scenes/drone.tscn").instantiate()
	root.add_child(drone)
	drone.set_spawn(Transform3D.IDENTITY)
	drone.model.mode = FlightModel.Mode.HORIZON
	drone.auto_hover = true
	await _physics(60)
	Input.action_press("throttle_up")
	await _physics(240)
	Input.action_release("throttle_up")
	check(drone.armed, "W arms the quad")
	check(drone.global_position.y > 2.5, "holding W climbs (%.1f m)" % drone.global_position.y)
	await _physics(480)
	var y0 := drone.global_position.y
	await _physics(240)
	print("    hands off: drift %.2f m, vy %.2f m/s" % [drone.global_position.y - y0, drone.linear_velocity.y])
	check(absf(drone.global_position.y - y0) < 0.3, "hands off holds the height")
	Input.action_press("pitch_forward")
	await _physics(480)
	Input.action_release("pitch_forward")
	print("    cruising: %.1f m forward, height change %.2f m, up.y %.2f" % [-drone.global_position.z, drone.global_position.y - y0, drone.global_basis.y.y])
	check(-drone.global_position.z > 10.0 and absf(drone.global_position.y - y0) < 1.5, "cruise stick flies forward and keeps the height")
	check(drone.global_basis.y.y > 0.0, "cruise stick alone never flips")
	for _i in 240 * 8:
		await physics_frame
		if drone.linear_velocity.length() < 1.0:
			break
	print("    before the flip: %.1f m/s at %.1f m" % [drone.linear_velocity.length(), drone.global_position.y])
	var tricks := TrickDetector.new()
	var called := []
	tricks.trick.connect(func(n: String) -> void: called.append(n))
	Input.action_press("full_throw")
	Input.action_press("pitch_back")
	for _i in 240:
		await physics_frame
		tricks.update(DT, drone.global_basis.transposed() * drone.angular_velocity, drone.global_basis,
			drone.global_position, drone.linear_velocity, drone.model.ground_distance)
		if not called.is_empty():
			break
	Input.action_release("pitch_back")
	Input.action_release("full_throw")
	for _i in 240:
		await physics_frame
		tricks.update(DT, drone.global_basis.transposed() * drone.angular_velocity, drone.global_basis,
			drone.global_position, drone.linear_velocity, drone.model.ground_distance)
	print("    SHIFT+DOWN: %s, up.y %.2f, armed %s" % [called, drone.global_basis.y.y, drone.armed])
	check(called.has("BACKFLIP"), "SHIFT + DOWN does a backflip")
	check(drone.armed and drone.global_basis.y.y > 0.95, "lands the flip level and still flying")
	Input.action_press("full_throw")
	Input.action_press("throttle_up")
	await _physics(480)
	Input.action_release("throttle_up")
	var top := drone.global_position.y
	Input.action_press("throttle_down")
	var fastest := 0.0
	for _i in 240 * 8:
		await physics_frame
		fastest = minf(fastest, drone.linear_velocity.y)
	Input.action_release("throttle_down")
	Input.action_release("full_throw")
	print("    SHIFT+W to %.1f m, SHIFT+S fastest %.1f m/s, landed y=%.2f crashed=%s" % [top, fastest, drone.global_position.y, drone.is_crashed])
	check(top > 20.0 and fastest < -10.0, "SHIFT + W / S climb and drop fast")
	check(not drone.is_crashed and drone.global_position.y < 0.3, "a fast drop brakes and lands softly")
	root.queue_free()


func _physics(frames: int) -> void:
	for _i in frames:
		await physics_frame


## Flies the real quad through the real world's doorways with a simple
## altitude-hold autopilot in ANGLE mode: the openings must be flyable.
func _test_fly_into_buildings() -> void:
	print("building entrances")
	var world: Node3D = load("res://scenes/world.tscn").instantiate()
	get_root().add_child(world)
	var drone: Drone = load("res://scenes/drone.tscn").instantiate()
	world.add_child(drone)
	drone.model.mode = FlightModel.Mode.ANGLE
	var gaps := GapTracker.new()
	world.add_child(gaps)
	gaps.setup(drone, PackedStringArray())
	var flown: Array[String] = []
	gaps.gap_flown.connect(func(n: String, _first: bool) -> void: flown.append(n))
	var race := RaceCourse.new()
	world.add_child(race)
	race.setup(drone, 0.0)
	var passed: Array[int] = []
	race.gate_passed.connect(func(i: int, _total: int) -> void: passed.append(i))
	print("    %d gaps, %d race gates" % [gaps.total(), race.gate_count()])
	check(gaps.total() >= 12 and race.gate_count() >= 8, "the world has freestyle gaps and a race course")
	# Gate 5 sits in the bando loading door: arm the course as if gates 1-4 were done.
	race.set_active(true)
	race.next_gate = 4
	# name, start outside, flight direction, distance to count as inside, height
	var routes := [
		["pavilion south door", Vector3(26.5, 0, -14), Vector3.FORWARD, 10.0, 1.6],
		["bando loading door", Vector3(-22.5, 0, -14), Vector3.FORWARD, 10.0, 1.6],
		["bando back wall breach", Vector3(-32.6, 0, -46), Vector3.BACK, 10.0, 2.3],
	]
	for r in routes:
		var start: Vector3 = r[1]
		var dir: Vector3 = r[2]
		drone.set_spawn(Transform3D(Basis.looking_at(dir, Vector3.UP), start + Vector3.UP * 0.3))
		drone.reset_to_spawn()
		drone.stick_override = {"throttle": 0.0}
		await _physics(30)
		drone.toggle_arm()
		var travelled := 0.0
		for _i in 240 * 8:
			var target_y: float = r[4]
			var y := drone.global_position.y
			var thr := clampf(0.31 + 0.12 * (target_y - y) - 0.06 * drone.linear_velocity.y, 0.0, 0.7)
			var speed := drone.linear_velocity.dot(dir)
			var pitch := clampf(0.12 * (4.0 - speed), -0.3, 0.3)
			drone.stick_override = {"throttle": thr, "pitch": pitch}
			await physics_frame
			travelled = (drone.global_position - start).dot(dir)
			if drone.is_crashed or travelled > r[3]:
				break
		print("    %s: travelled %.1f m, y=%.1f, crashed=%s" % [r[0], travelled, drone.global_position.y, drone.is_crashed])
		check(not drone.is_crashed and travelled > r[3], "flies in through the " + r[0])
	print("    gaps called: %s, gates passed: %s" % [flown, passed])
	check(flown.has("Pavilion south door") and flown.has("Bando loading door"), "flying through doorways calls the gaps")
	check(passed.has(4), "the race gate in the bando door registers a pass")
	world.queue_free()


func _test_ground_effect() -> void:
	print("ground effect")
	var far := FlightModel.new()
	var near := FlightModel.new()
	near.ground_distance = 0.12
	var b := Body.new()
	for _i in 120:
		far.step(DT, b.basis, Vector3.ZERO, Vector3.ZERO, 0.3, 0, 0, 0, true)
		near.step(DT, b.basis, Vector3.ZERO, Vector3.ZERO, 0.3, 0, 0, 0, true)
	var gain := near.total_thrust / far.total_thrust
	print("    thrust at 12 cm vs free air: x%.3f" % gain)
	check(gain > 1.03 and gain < 1.3, "props push harder close to the ground")


func _test_prop_damage_model() -> void:
	print("prop damage")
	var good := FlightModel.new()
	var bad := FlightModel.new()
	bad.prop_health = Vector4(0.3, 1, 1, 1)
	var b := Body.new()
	for _i in 120:
		good.step(DT, b.basis, Vector3.ZERO, Vector3.ZERO, 0.4, 0, 0, 0, true)
		bad.step(DT, b.basis, Vector3.ZERO, Vector3.ZERO, 0.4, 0, 0, 0, true)
	check(bad.motor_thrust[0] < good.motor_thrust[1] * 0.85, "a chipped prop makes less thrust")
	check(bad.vibration > good.vibration + 0.2, "a chipped prop shakes the frame")


func _test_airmode_off() -> void:
	print("airmode off")
	var m := FlightModel.new()
	m.airmode = false
	var b := Body.new()
	for _i in 72:
		sim(m, b, 0.0, 0, 1.0, 0)
	var rate := rad_to_deg(-body_rate(b).x)
	print("    pitch rate at zero throttle without airmode: %.0f deg/s" % rate)
	check(rate < m.max_rate.x * 0.5, "without airmode a chopped quad has little authority")


func _test_tricks() -> void:
	print("trick detection")
	var calls: Array[String] = []
	var t := TrickDetector.new()
	t.trick.connect(func(n: String) -> void: calls.append(n))
	var basis := Basis.IDENTITY
	var pos := Vector3(0, 10, 0)
	# One full roll at 600 deg/s, then level off.
	for _i in int(0.62 / DT):
		t.update(DT, Vector3(0, 0, -deg_to_rad(600)), basis, pos, Vector3(0, 0, -10), INF)
	for _i in 120:
		t.update(DT, Vector3.ZERO, basis, pos, Vector3(0, 0, -10), INF)
	check(calls.has("ROLL"), "a 360 roll is called a ROLL (%s)" % [calls])
	calls.clear()
	# Two back flips in one go.
	for _i in int(1.22 / DT):
		t.update(DT, Vector3(deg_to_rad(600), 0, 0), basis, pos, Vector3.ZERO, INF)
	for _i in 120:
		t.update(DT, Vector3.ZERO, basis, pos, Vector3.ZERO, INF)
	check(calls.has("BACKFLIP") and calls.has("DOUBLE BACKFLIP"), "two flips are a DOUBLE BACKFLIP (%s)" % [calls])
	calls.clear()
	# A pitch loop that climbs 6 m at speed is a power loop.
	var steps := int(0.9 / DT)
	for i in steps:
		var climb := sin(PI * float(i) / steps) * 6.0
		t.update(DT, Vector3(deg_to_rad(420), 0, 0), basis, pos + Vector3(0, climb, 0), Vector3(0, 0, -12), INF)
	check(calls.has("POWER LOOP"), "a climbing loop is a POWER LOOP (%s)" % [calls])
	calls.clear()
	# Small corrections are not tricks.
	for i in 480:
		t.update(DT, Vector3(sin(i * 0.1), 0, cos(i * 0.1)) * 1.5, basis, pos, Vector3.ZERO, INF)
	check(calls.is_empty(), "small corrections don't count as tricks")


func _test_settings_roundtrip() -> void:
	print("settings")
	var path := "user://test_settings.cfg"
	var a := GameSettings.new(path)
	a.set_value("fov", 120.0)
	a.set_value("airmode", false)
	a.best_lap = 42.5
	a.gaps_found = PackedStringArray(["Bando window"])
	a.save_file()
	var b := GameSettings.new(path)
	b.load_file()
	check(is_equal_approx(b.get_value("fov"), 120.0) and b.get_value("airmode") == false, "settings survive a restart")
	check(is_equal_approx(b.best_lap, 42.5) and b.gaps_found.has("Bando window"), "records survive a restart")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

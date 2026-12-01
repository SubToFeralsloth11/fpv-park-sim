class_name TrickDetector
extends RefCounted
## Recognises freestyle tricks from the quad's own motion, the way a spotter
## would call them: rolls and flips (counted per continuous rotation), power
## loops (a pitch loop that climbs), yaw spins, inverted hangs, dives and
## low fast "proxy" passes. Nothing is triggered by a button.

signal trick(name: String)

const SPINNING := 2.6  # rad/s (~150 deg/s): slower than this the rotation has ended
const QUIET_TIME := 0.3  # s below SPINNING before a rotation counts as finished
const FULL_TURN := TAU * 0.92  # allow a little under 360 deg
const MULTI := ["", "DOUBLE ", "TRIPLE ", "QUAD ", "PENTA "]

var counts := {}  # trick name -> times landed this flight

var _acc := Vector3.ZERO  # body rotation accumulated per axis (rad)
var _turns := Vector3.ZERO  # full turns already called in the current rotation
var _quiet := Vector3.ZERO
var _loop_start_y := 0.0
var _loop_max_y := 0.0
var _inverted := 0.0
var _hang_called := false
var _dive_start_y := 0.0
var _diving := false
var _proxy := 0.0
var _proxy_called := false


func reset() -> void:
	counts.clear()
	_acc = Vector3.ZERO
	_turns = Vector3.ZERO
	_quiet = Vector3.ZERO
	_inverted = 0.0
	_hang_called = false
	_diving = false
	_proxy = 0.0
	_proxy_called = false


func total() -> int:
	var n := 0
	for k in counts:
		n += counts[k]
	return n


## body_rate: rad/s in body axes (x pitch, y yaw, z roll). ground: height above
## the surface below (INF if none in range).
func update(dt: float, body_rate: Vector3, basis: Basis, position: Vector3, velocity: Vector3, ground: float) -> void:
	for a in 3:
		if absf(body_rate[a]) > SPINNING:
			if _quiet[a] > QUIET_TIME:
				_acc[a] = 0.0
				_turns[a] = 0.0
				if a == 0:
					_loop_start_y = position.y
					_loop_max_y = position.y
			_quiet[a] = 0.0
			_acc[a] += body_rate[a] * dt
		else:
			_quiet[a] += dt
			if _quiet[a] > QUIET_TIME:
				_acc[a] = 0.0
				_turns[a] = 0.0
	_loop_max_y = maxf(_loop_max_y, position.y)

	# Roll axis: barrel rolls.
	if absf(_acc.z) - _turns.z * TAU >= FULL_TURN:
		_turns.z += 1.0
		_call(_multi(int(_turns.z)) + "ROLL")
	# Pitch axis: flips, or a power loop when it climbed through the rotation.
	if absf(_acc.x) - _turns.x * TAU >= FULL_TURN:
		_turns.x += 1.0
		if _loop_max_y - _loop_start_y > 3.0 and velocity.length() > 6.0:
			_call("POWER LOOP")
		else:
			_call(_multi(int(_turns.x)) + ("BACKFLIP" if _acc.x > 0.0 else "FRONTFLIP"))
	# Yaw: flat spins (only while roughly level, otherwise it's part of a roll).
	if absf(_acc.y) - _turns.y * TAU >= FULL_TURN and absf(basis.y.y) > 0.7:
		_turns.y += 1.0
		_call(_multi(int(_turns.y)) + "YAW SPIN")

	# Inverted hang: upside down and holding it.
	if basis.y.y < -0.8:
		_inverted += dt
		if _inverted > 0.8 and not _hang_called:
			_hang_called = true
			_call("INVERTED HANG")
	else:
		_inverted = 0.0
		_hang_called = false

	# Dive: nose pointing down, falling fast for a long way.
	var nose_down := -basis.z.y > 0.75
	if nose_down and velocity.y < -12.0:
		if not _diving:
			_diving = true
			_dive_start_y = position.y + velocity.y * -0.5
	elif _diving:
		_diving = false
		if _dive_start_y - position.y > 12.0:
			_call("DIVE %d m" % int(_dive_start_y - position.y))

	# Proxy: fast and very low over the ground.
	if ground < 1.2 and Vector2(velocity.x, velocity.z).length() > 14.0:
		_proxy += dt
		if _proxy > 0.6 and not _proxy_called:
			_proxy_called = true
			_call("PROXY PASS")
	else:
		_proxy = 0.0
		_proxy_called = false


func _multi(turns: int) -> String:
	return MULTI[clampi(turns - 1, 0, MULTI.size() - 1)]


func _call(name: String) -> void:
	counts[name] = counts.get(name, 0) + 1
	trick.emit(name)

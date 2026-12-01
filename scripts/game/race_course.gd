class_name RaceCourse
extends Node3D
## Time-trial course through the world's `race_gate` markers (sorted by name):
## padded gate frames (fitted to doorways, posts reaching the ground) with LED strips (next gate lit green), a trigger in each
## opening, lap timing that starts at the first gate and best lap tracking.
## Hidden and non-colliding unless race mode is on.

signal gate_passed(index: int, total: int)
signal lap_finished(time: float, is_best: bool)

const OPENING := Vector2(3.2, 2.4)
const POST := 0.18

var active := false
var running := false
var next_gate := 0
var lap_time := 0.0
var last_lap := 0.0
var best_lap := 0.0
var _drone: RigidBody3D
var _gates: Array[Node3D] = []
var _bodies: Array[StaticBody3D] = []
var _led_mats: Array[StandardMaterial3D] = []


func setup(drone: RigidBody3D, best: float) -> void:
	_drone = drone
	best_lap = best
	var markers: Array[Node3D] = []
	for m: Node3D in get_tree().get_nodes_in_group("race_gate"):
		markers.append(m)
	markers.sort_custom(func(a: Node3D, b: Node3D) -> bool: return String(a.name) < String(b.name))
	var foam := StandardMaterial3D.new()
	foam.albedo_color = Color(0.95, 0.35, 0.05)
	foam.roughness = 0.85
	var foam_dark := StandardMaterial3D.new()
	foam_dark.albedo_color = Color(0.05, 0.05, 0.06)
	foam_dark.roughness = 0.8
	var space := get_world_3d().direct_space_state
	for i in markers.size():
		var gate := Node3D.new()
		add_child(gate)
		gate.global_transform = markers[i].global_transform
		# Fit the frame to its spot: narrower in doorways, posts down to the ground.
		var b := gate.global_basis
		var c := gate.global_position
		var half_w := OPENING.x * 0.5
		for side in [b.x, -b.x]:
			var d := _ray(space, c, side, half_w + POST + 0.4)
			half_w = minf(half_w, d - POST - 0.08)
		var half_h := OPENING.y * 0.5
		half_h = minf(half_h, _ray(space, c, b.y, half_h + POST + 0.4) - POST - 0.08)
		var below := _ray(space, c, -b.y, 6.0)
		var bottom := -below if below < 6.0 else -(OPENING.y * 0.5 + POST)
		var top := half_h + POST
		var mat: Material = foam if i % 2 == 0 else foam_dark
		var alt: Material = foam_dark if i % 2 == 0 else foam
		var body := StaticBody3D.new()
		gate.add_child(body)
		_bodies.append(body)
		var post_len := top - bottom
		for sx in [-1.0, 1.0]:
			_frame_box(body, Vector3(sx * (half_w + POST * 0.5), bottom + post_len * 0.5, 0), Vector3(POST, post_len, POST), mat)
		_frame_box(body, Vector3(0, half_h + POST * 0.5, 0), Vector3(half_w * 2.0 + POST * 2.0, POST, POST), alt)
		var led := StandardMaterial3D.new()
		led.emission_enabled = true
		led.albedo_color = Color(0.1, 0.1, 0.1)
		_led_mats.append(led)
		var strip := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(half_w * 2.0, 0.04, 0.05)
		strip.mesh = sm
		strip.material_override = led
		strip.position = Vector3(0, half_h + 0.005, -POST * 0.5 - 0.01)
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		gate.add_child(strip)
		var number := Label3D.new()
		number.text = str(i + 1)
		number.font_size = 96
		number.outline_size = 18
		number.position = Vector3(0, top + 0.45, 0)
		number.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		gate.add_child(number)
		var area := Area3D.new()
		area.monitorable = false
		area.collision_layer = 0
		area.collision_mask = 1
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(half_w * 2.0, half_h * 2.0, 0.8)
		shape.shape = box
		area.add_child(shape)
		gate.add_child(area)
		area.body_entered.connect(_on_gate.bind(i))
		_gates.append(gate)
	set_active(false)


func gate_count() -> int:
	return _gates.size()


func set_active(on: bool) -> void:
	active = on and not _gates.is_empty()
	visible = active
	for b in _bodies:
		b.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	restart()


func restart() -> void:
	running = false
	next_gate = 0
	lap_time = 0.0
	_update_leds()


func _physics_process(delta: float) -> void:
	if running:
		lap_time += delta


func _on_gate(body: Node3D, index: int) -> void:
	if body != _drone or not active or index != next_gate:
		return
	if index == 0:
		if running:
			last_lap = lap_time
			var best := best_lap <= 0.0 or last_lap < best_lap
			if best:
				best_lap = last_lap
			lap_finished.emit(last_lap, best)
		running = true
		lap_time = 0.0
	gate_passed.emit(index, _gates.size())
	next_gate = (index + 1) % _gates.size()
	_update_leds()


func _update_leds() -> void:
	for i in _led_mats.size():
		var lit := i == next_gate
		_led_mats[i].emission = Color(0.1, 1.0, 0.3) if lit else Color(0.9, 0.9, 1.0)
		_led_mats[i].emission_energy_multiplier = 4.0 if lit else 0.4


func _frame_box(body: StaticBody3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	body.add_child(cs)


## Distance to the first solid thing along dir, or max_dist if nothing.
static func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, max_dist: float) -> float:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * max_dist))
	return from.distance_to(hit.position) if not hit.is_empty() else max_dist

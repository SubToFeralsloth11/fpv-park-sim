class_name GapTracker
extends Node3D
## Freestyle gaps: invisible trigger boxes at the openings the world marks with
## `gap` Marker3Ds (metadata gap_name, gap_size). Flying through one calls it
## out; the first time counts towards the collection, which is saved.

signal gap_flown(gap_name: String, first_time: bool)

const COOLDOWN := 2.5  # s before the same gap counts again

var found := {}  # gap name -> true
var names: PackedStringArray = []
var _drone: RigidBody3D
var _cooldown := {}


func setup(drone: RigidBody3D, already_found: PackedStringArray) -> void:
	_drone = drone
	for n in already_found:
		found[n] = true
	for marker: Node3D in get_tree().get_nodes_in_group("gap"):
		var gap_name := str(marker.get_meta("gap_name", marker.name))
		var size: Vector3 = marker.get_meta("gap_size", Vector3(2, 2, 0.6))
		var area := Area3D.new()
		area.monitorable = false
		area.collision_layer = 0
		area.collision_mask = 1
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(size.x, size.y, maxf(size.z, 0.6))
		shape.shape = box
		area.add_child(shape)
		add_child(area)
		area.global_transform = marker.global_transform
		area.body_entered.connect(_on_body_entered.bind(gap_name, area))
		names.append(gap_name)


func total() -> int:
	return names.size()


func found_count() -> int:
	var n := 0
	for g in names:
		if found.has(g):
			n += 1
	return n


func found_names() -> PackedStringArray:
	return PackedStringArray(found.keys())


func _process(delta: float) -> void:
	for k in _cooldown.keys():
		_cooldown[k] -= delta
		if _cooldown[k] <= 0.0:
			_cooldown.erase(k)


func _on_body_entered(body: Node3D, gap_name: String, area: Area3D) -> void:
	if body != _drone or _cooldown.has(gap_name):
		return
	# Count it only when actually flying through (not drifting in sideways).
	var through := absf(_drone.linear_velocity.normalized().dot(area.global_basis.z))
	if through < 0.4 or _drone.linear_velocity.length() < 2.0:
		return
	_cooldown[gap_name] = COOLDOWN
	var first := not found.has(gap_name)
	found[gap_name] = true
	gap_flown.emit(gap_name, first)

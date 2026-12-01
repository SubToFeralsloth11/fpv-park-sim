class_name DroneVisual
extends Node3D
## Procedural 5-inch freestyle quad: carbon X frame, motors, 3-blade props that
## blur into discs at speed, 6S pack, FPV camera, action cam and antennas.
## Lives on render layer 2 so the onboard FPV camera does not see its own frame.

const LAYER := 2
const MAX_RPM := 32000.0
const PROP_RADIUS := 0.0635

var model: FlightModel
var _props: Array[Node3D] = []
var _blades: Array[Node3D] = []
var _discs: Array[MeshInstance3D] = []
var _disc_mats: Array[StandardMaterial3D] = []
var _angles := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])


func _ready() -> void:
	var carbon := _mat(Color(0.035, 0.035, 0.04), 0.0, 0.32)
	carbon.clearcoat_enabled = true
	carbon.clearcoat = 0.5
	carbon.clearcoat_roughness = 0.2
	var alu := _mat(Color(0.42, 0.12, 0.62), 1.0, 0.28)
	var bell := _mat(Color(0.12, 0.12, 0.13), 1.0, 0.35)
	var bell_top := _mat(Color(0.85, 0.18, 0.12), 1.0, 0.3)
	var steel := _mat(Color(0.75, 0.75, 0.78), 1.0, 0.2)
	var prop_mat := _mat(Color(1.0, 0.42, 0.05), 0.0, 0.42)
	var tpu := _mat(Color(0.05, 0.55, 0.6), 0.0, 0.75)
	var black_plastic := _mat(Color(0.02, 0.02, 0.02), 0.0, 0.55)
	var lens := _mat(Color(0.02, 0.03, 0.06), 1.0, 0.04)
	var battery_mat := _mat(Color(0.95, 0.75, 0.05), 0.0, 0.5)
	var strap := _mat(Color(0.08, 0.08, 0.08), 0.0, 0.9)

	# Frame: bottom plate arms (X), centre plates, standoffs, top plate.
	for i in 4:
		var p: Vector2 = FlightModel.MOTOR_POS[i] * 0.080
		var arm := _box(Vector3(0.017, 0.005, 0.125), carbon)
		arm.position = Vector3(p.x * 0.5, 0.0, p.y * 0.5)
		arm.rotation.y = atan2(p.x, p.y)
	_box(Vector3(0.045, 0.005, 0.115), carbon).position = Vector3(0, 0, 0)
	_box(Vector3(0.040, 0.003, 0.095), carbon).position = Vector3(0, 0.029, 0)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var so := _cyl(0.0025, 0.026, alu)
			so.position = Vector3(sx * 0.016, 0.0155, sz * 0.040)
	# Electronics stack.
	_box(Vector3(0.030, 0.012, 0.030), _mat(Color(0.05, 0.2, 0.08), 0.0, 0.6)).position = Vector3(0, 0.010, 0.005)

	# Motors and props.
	for i in 4:
		var p: Vector2 = FlightModel.MOTOR_POS[i] * 0.080
		var base := Vector3(p.x, 0.0025, p.y)
		var stator := _cyl(0.0145, 0.016, bell)
		stator.position = base + Vector3(0, 0.0105, 0)
		var cap := _cyl(0.0146, 0.004, bell_top)
		cap.position = base + Vector3(0, 0.0185, 0)
		var shaft := _cyl(0.0025, 0.012, steel)
		shaft.position = base + Vector3(0, 0.024, 0)
		var hub := Node3D.new()
		hub.position = base + Vector3(0, 0.0245, 0)
		add_child(hub)
		_props.append(hub)
		var blades := Node3D.new()
		hub.add_child(blades)
		_blades.append(blades)
		var nut := _cyl(0.006, 0.006, prop_mat, blades)
		nut.position.y = 0.0
		for b in 3:
			var pivot := Node3D.new()
			pivot.rotation.y = TAU * b / 3.0
			blades.add_child(pivot)
			var blade := _box(Vector3(0.013, 0.0016, PROP_RADIUS - 0.006), prop_mat, pivot)
			blade.position = Vector3(0, 0, -(PROP_RADIUS + 0.006) * 0.5)
			blade.rotation.z = deg_to_rad(14.0) * (1 if FlightModel.MOTOR_YAW[i] > 0 else -1)
			var tip := _box(Vector3(0.009, 0.0016, 0.012), prop_mat, pivot)
			tip.position = Vector3(0.002, 0, -PROP_RADIUS + 0.004)
		var disc_mat := StandardMaterial3D.new()
		disc_mat.albedo_color = Color(1.0, 0.45, 0.08, 0.0)
		disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		disc_mat.roughness = 0.6
		disc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_disc_mats.append(disc_mat)
		var disc := MeshInstance3D.new()
		var disc_mesh := CylinderMesh.new()
		disc_mesh.top_radius = PROP_RADIUS
		disc_mesh.bottom_radius = PROP_RADIUS
		disc_mesh.height = 0.001
		disc_mesh.radial_segments = 32
		disc_mesh.rings = 1
		disc.mesh = disc_mesh
		disc.material_override = disc_mat
		disc.layers = 1 << (LAYER - 1)
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hub.add_child(disc)
		_discs.append(disc)

	# 6S pack strapped on top.
	var pack := _box(Vector3(0.036, 0.034, 0.076), battery_mat)
	pack.position = Vector3(0, 0.048, 0.006)
	_box(Vector3(0.037, 0.035, 0.03), _mat(Color(0.04, 0.04, 0.04), 0.0, 0.5)).position = Vector3(0, 0.048, 0.03)
	for z in [-0.018, 0.022]:
		_box(Vector3(0.039, 0.037, 0.012), strap).position = Vector3(0, 0.047, z)
	# XT60 lead.
	var lead := _box(Vector3(0.012, 0.008, 0.03), _mat(Color(0.9, 0.75, 0.1), 0.0, 0.5))
	lead.position = Vector3(0.018, 0.022, 0.06)

	# FPV camera in a TPU cage at the front, tilted up like the onboard camera.
	var cam := Node3D.new()
	cam.position = Vector3(0, 0.015, -0.058)
	cam.rotation.x = deg_to_rad(25.0)
	add_child(cam)
	for sx in [-1, 1]:
		_box(Vector3(0.004, 0.026, 0.026), tpu, cam).position = Vector3(sx * 0.0125, 0, 0)
	_box(Vector3(0.019, 0.019, 0.02), black_plastic, cam)
	var lens_body := _cyl(0.0065, 0.010, black_plastic, cam)
	lens_body.rotation.x = PI / 2
	lens_body.position = Vector3(0, 0, -0.014)
	var glass := _cyl(0.0052, 0.002, lens, cam)
	glass.rotation.x = PI / 2
	glass.position = Vector3(0, 0, -0.0195)

	# Action camera on a TPU mount on top.
	var gopro := Node3D.new()
	gopro.position = Vector3(0, 0.077, -0.012)
	gopro.rotation.x = deg_to_rad(20.0)
	add_child(gopro)
	_box(Vector3(0.062, 0.043, 0.032), _mat(Color(0.06, 0.06, 0.065), 0.0, 0.45), gopro)
	var gp_lens := _cyl(0.009, 0.006, lens, gopro)
	gp_lens.rotation.x = PI / 2
	gp_lens.position = Vector3(-0.015, 0.004, -0.018)
	_box(Vector3(0.05, 0.008, 0.03), tpu).position = Vector3(0, 0.067, -0.01)

	# Antennas: VTX whip at the rear, receiver tubes as a V.
	var vtx := _cyl(0.0035, 0.05, black_plastic)
	vtx.position = Vector3(0, 0.04, 0.06)
	vtx.rotation.x = deg_to_rad(-35.0)
	var cap_top := _cyl(0.007, 0.018, _mat(Color(0.1, 0.1, 0.1), 0.0, 0.6))
	cap_top.position = Vector3(0, 0.062, 0.076)
	cap_top.rotation.x = deg_to_rad(-35.0)
	for sx in [-1, 1]:
		var rx := _cyl(0.0012, 0.06, tpu)
		rx.position = Vector3(sx * 0.018, 0.02, 0.07)
		rx.rotation = Vector3(deg_to_rad(-60.0), 0, sx * deg_to_rad(30.0))


func _process(delta: float) -> void:
	if model == null:
		return
	for i in 4:
		var s := model.motor_speed[i]
		var rpm := s * MAX_RPM
		# Above ~1500 rpm the eye (and the frame rate) can't follow single blades.
		var blur := clampf((rpm - 1500.0) / 3500.0, 0.0, 1.0)
		_angles[i] = fmod(_angles[i] + rpm / 60.0 * TAU * delta * -FlightModel.MOTOR_YAW[i] * (0.15 if blur > 0.5 else 1.0), TAU)
		_blades[i].rotation.y = _angles[i]
		_blades[i].visible = blur < 0.9
		_discs[i].visible = blur > 0.05
		_disc_mats[i].albedo_color.a = 0.32 * blur


func _mat(color: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	return m


func _box(size: Vector3, mat: Material, parent: Node = self) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add(mesh, mat, parent)


func _cyl(radius: float, height: float, mat: Material, parent: Node = self) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	mesh.rings = 1
	return _add(mesh, mat, parent)


func _add(mesh: Mesh, mat: Material, parent: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = 1 << (LAYER - 1)
	parent.add_child(mi)
	return mi

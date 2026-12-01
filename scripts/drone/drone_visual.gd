class_name DroneVisual
extends Node3D
## Procedural 5-inch freestyle quad: twill carbon frame with motor pads and
## screws, aluminium standoffs, 2306 motors with visible windings, twisted and
## tapered 3-blade props that blur into discs at speed, a strapped 6S pack, FPV
## camera in a TPU cage, action camera, antennas and an LED strip that shows the
## flight-controller state. Static parts are merged into one mesh per material
## (a dozen draw calls instead of ~80). Lives on render layer 2 so the onboard
## FPV camera does not see its own frame.

enum Led { DISARMED, ARMED, TURTLE, LOW_BATTERY, CRASHED }

const LAYER := 2
const MAX_RPM := 32000.0
const PROP_RADIUS := 0.0635

var model: FlightModel
var led_state := Led.DISARMED
var _props: Array[Node3D] = []
var _blades: Array[Node3D] = []
var _discs: Array[MeshInstance3D] = []
var _disc_mats: Array[StandardMaterial3D] = []
var _angles := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _led_mat: StandardMaterial3D
var _led_clock := 0.0


func _ready() -> void:
	var carbon := _mat(Color(0.05, 0.05, 0.055), 0.0, 0.3)
	carbon.albedo_texture = _carbon_texture()
	carbon.uv1_triplanar = true
	carbon.uv1_scale = Vector3(40, 40, 40)
	carbon.clearcoat_enabled = true
	carbon.clearcoat = 0.6
	carbon.clearcoat_roughness = 0.15
	var alu := _mat(Color(0.45, 0.12, 0.65), 1.0, 0.28)
	var bell := _mat(Color(0.1, 0.1, 0.11), 1.0, 0.32)
	var bell_top := _mat(Color(0.85, 0.18, 0.12), 1.0, 0.3)
	var copper := _mat(Color(0.72, 0.4, 0.2), 1.0, 0.35)
	var steel := _mat(Color(0.75, 0.75, 0.78), 1.0, 0.2)
	var prop_mat := _mat(Color(1.0, 0.42, 0.05), 0.0, 0.35)
	prop_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tpu := _mat(Color(0.05, 0.55, 0.6), 0.0, 0.75)
	var black_plastic := _mat(Color(0.02, 0.02, 0.02), 0.0, 0.55)
	var lens := _mat(Color(0.02, 0.03, 0.06), 1.0, 0.04)
	var battery_mat := _mat(Color(0.95, 0.75, 0.05), 0.0, 0.45)
	var label_mat := _mat(Color(0.08, 0.08, 0.09), 0.0, 0.5)
	var strap := _mat(Color(0.08, 0.08, 0.08), 0.0, 0.9)
	var pcb := _mat(Color(0.04, 0.22, 0.09), 0.2, 0.5)
	_led_mat = StandardMaterial3D.new()
	_led_mat.albedo_color = Color(0.05, 0.05, 0.05)
	_led_mat.emission_enabled = true

	# Frame: 5 mm bottom plate arms with round motor pads, centre plates, screws.
	for i in 4:
		var p: Vector2 = FlightModel.MOTOR_POS[i] * 0.080
		var arm := _box(Vector3(0.017, 0.005, 0.118), carbon)
		arm.position = Vector3(p.x * 0.5, 0.0, p.y * 0.5)
		arm.rotation.y = atan2(p.x, p.y)
		var pad := _cyl(0.0165, 0.005, carbon)
		pad.position = Vector3(p.x, 0.0, p.y)
		for k in 4:
			var screw := _cyl(0.0018, 0.003, steel)
			var a := TAU * k / 4.0 + PI / 4.0
			screw.position = Vector3(p.x + cos(a) * 0.0095, -0.003, p.y + sin(a) * 0.0095)
		# LED strip under each arm.
		var led := _box(Vector3(0.008, 0.002, 0.05), _led_mat)
		led.position = Vector3(p.x * 0.55, -0.0035, p.y * 0.55)
		led.rotation.y = atan2(p.x, p.y)
		led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_box(Vector3(0.045, 0.005, 0.115), carbon)
	_box(Vector3(0.040, 0.003, 0.095), carbon).position = Vector3(0, 0.029, 0)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var so := _cyl(0.0025, 0.026, alu)
			so.position = Vector3(sx * 0.016, 0.0155, sz * 0.040)
			var cap := _cyl(0.003, 0.002, steel)
			cap.position = Vector3(sx * 0.016, 0.0315, sz * 0.040)
	# Flight controller + ESC stack, capacitor, XT60 lead.
	_box(Vector3(0.030, 0.004, 0.030), pcb).position = Vector3(0, 0.006, 0.004)
	_box(Vector3(0.030, 0.004, 0.030), pcb).position = Vector3(0, 0.014, 0.004)
	_box(Vector3(0.008, 0.006, 0.008), black_plastic).position = Vector3(0.005, 0.019, 0.0)
	var capacitor := _cyl(0.005, 0.02, black_plastic)
	capacitor.rotation.z = PI / 2
	capacitor.position = Vector3(-0.01, 0.022, 0.05)
	var lead := _box(Vector3(0.016, 0.008, 0.02), _mat(Color(0.95, 0.8, 0.1), 0.0, 0.45))
	lead.position = Vector3(0.0, 0.024, 0.066)

	# Motors (2306): stator windings visible through the bell gap, bell, shaft.
	for i in 4:
		var p: Vector2 = FlightModel.MOTOR_POS[i] * 0.080
		var base := Vector3(p.x, 0.0025, p.y)
		var stator := _cyl(0.0125, 0.009, copper)
		stator.position = base + Vector3(0, 0.006, 0)
		var bell_mesh := _cyl(0.0145, 0.009, bell)
		bell_mesh.position = base + Vector3(0, 0.0145, 0)
		var cap := _cyl(0.0146, 0.003, bell_top)
		cap.position = base + Vector3(0, 0.0205, 0)
		var shaft := _cyl(0.0025, 0.01, steel)
		shaft.position = base + Vector3(0, 0.025, 0)
		var hub := Node3D.new()
		hub.position = base + Vector3(0, 0.0245, 0)
		add_child(hub)
		_props.append(hub)
		var blades := Node3D.new()
		hub.add_child(blades)
		_blades.append(blades)
		var spin := 1.0 if FlightModel.MOTOR_YAW[i] > 0 else -1.0
		_cyl(0.0065, 0.007, prop_mat, blades)
		var nut := _cyl(0.004, 0.005, steel, blades)
		nut.position.y = 0.005
		var blade_mesh := _blade_mesh(spin)
		for b in 3:
			var blade := MeshInstance3D.new()
			blade.mesh = blade_mesh
			blade.material_override = prop_mat
			blade.layers = 1 << (LAYER - 1)
			blade.rotation.y = TAU * b / 3.0
			blades.add_child(blade)
		var disc_mat := StandardMaterial3D.new()
		disc_mat.albedo_color = Color(1.0, 0.45, 0.08, 0.0)
		disc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		disc_mat.roughness = 0.6
		disc_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		disc_mat.albedo_texture = _disc_texture()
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

	# 6S pack with a printed label band, strapped on top.
	_box(Vector3(0.036, 0.034, 0.076), battery_mat).position = Vector3(0, 0.048, 0.006)
	_box(Vector3(0.0365, 0.0345, 0.026), label_mat).position = Vector3(0, 0.048, 0.03)
	for z in [-0.018, 0.022]:
		_box(Vector3(0.039, 0.037, 0.012), strap).position = Vector3(0, 0.047, z)
	_box(Vector3(0.03, 0.004, 0.08), _mat(Color(0.1, 0.1, 0.1), 0.0, 0.95)).position = Vector3(0, 0.0315, 0.006)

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

	_merge_static()


func _process(delta: float) -> void:
	if model == null:
		return
	for i in 4:
		var s := model.motor_speed[i]
		var rpm := s * MAX_RPM
		# Above ~1500 rpm neither the eye nor the frame rate can follow single blades.
		var blur := clampf((rpm - 1500.0) / 3500.0, 0.0, 1.0)
		_angles[i] = fmod(_angles[i] + rpm / 60.0 * TAU * delta * -FlightModel.MOTOR_YAW[i] * (0.15 if blur > 0.5 else 1.0), TAU)
		_blades[i].rotation.y = _angles[i]
		_blades[i].visible = blur < 0.9
		_discs[i].visible = blur > 0.05
		_disc_mats[i].albedo_color.a = 0.32 * blur
	_update_led(delta)


func _update_led(delta: float) -> void:
	_led_clock = fmod(_led_clock + delta, 1.0)
	var color := Color(0.1, 1.0, 0.25)
	var energy := 3.0
	match led_state:
		Led.DISARMED:
			color = Color(1.0, 0.08, 0.05)
			energy = 3.0 if _led_clock < 0.5 else 0.3
		Led.TURTLE:
			color = Color(0.7, 0.1, 1.0)
		Led.LOW_BATTERY:
			color = Color(1.0, 0.5, 0.0)
			energy = 3.0 if fmod(_led_clock, 0.25) < 0.125 else 0.4
		Led.CRASHED:
			color = Color(1.0, 0.08, 0.05)
			energy = 4.0 if fmod(_led_clock, 0.3) < 0.15 else 0.0
	_led_mat.emission = color
	_led_mat.emission_energy_multiplier = energy


## Prop blade: tapered planform and twisted pitch (steep at the hub, flat at the tip).
func _blade_mesh(spin: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SEGMENTS := 8
	var r0 := 0.006
	var prev_lead := Vector3.ZERO
	var prev_trail := Vector3.ZERO
	for k in SEGMENTS + 1:
		var t := float(k) / SEGMENTS
		var r := lerpf(r0, PROP_RADIUS, t)
		var chord := lerpf(0.010, 0.014, sin(t * PI * 0.8)) * (1.0 - t * t * 0.55)
		var twist := deg_to_rad(lerpf(26.0, 9.0, t)) * spin
		var half := Vector3(chord * 0.5 * cos(twist), chord * 0.5 * sin(twist), 0.0)
		var centre := Vector3(0.002 * t, 0.0, -r)
		var lead := centre - half
		var trail := centre + half
		if k > 0:
			for tri in [[prev_lead, prev_trail, trail], [prev_lead, trail, lead]]:
				var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				for v: Vector3 in tri:
					st.set_normal(n)
					st.add_vertex(v)
		prev_lead = lead
		prev_trail = trail
	return st.commit()


## Twill weave pattern for the carbon fibre plates.
static func _carbon_texture() -> ImageTexture:
	var img := Image.create(32, 32, false, Image.FORMAT_RGB8)
	for y in 32:
		for x in 32:
			var band := ((x + y) / 4) % 2 == 0
			var along := float((x if band else y) % 4) / 4.0
			var v := (0.07 if band else 0.035) + 0.03 * sin(along * PI)
			img.set_pixel(x, y, Color(v, v, v * 1.08))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Soft radial blur for spinning prop discs (denser near the tips).
static func _disc_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.2))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.75, Color(1, 1, 1, 1.0))
	g.add_point(0.97, Color(1, 1, 1, 0.8))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	return tex


## Bakes every static part (not props, discs or LEDs' material) into one mesh
## per material.
func _merge_static() -> void:
	var tools := {}
	var order: Array[Material] = []
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		if _is_moving(mi):
			continue
		var mat := mi.material_override
		if not tools.has(mat):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[mat] = st
			order.append(mat)
		var xf := mi.transform
		var p := mi.get_parent()
		while p != self:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		(tools[mat] as SurfaceTool).append_from(mi.mesh, 0, xf)
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	var mesh := ArrayMesh.new()
	for mat in order:
		(tools[mat] as SurfaceTool).commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	var merged := MeshInstance3D.new()
	merged.mesh = mesh
	merged.layers = 1 << (LAYER - 1)
	add_child(merged)


func _is_moving(mi: MeshInstance3D) -> bool:
	for hub in _props:
		if hub.is_ancestor_of(mi):
			return true
	return false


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

class_name LabDebugGizmos extends Node3D
## Dev-only ImmediateMesh debug overlay for Lab Mode inside main.gd.
## Static layer: TrackValidator violation spikes, danger-zone guard rails, and
## CourseCameraNetwork station frustums.
## Dynamic layer: live Wheel3D 4-wheel suspension rays and velocity vectors.

var enabled: bool = false
var _static_mesh: ImmediateMesh = null
var _static_inst: MeshInstance3D = null
var _dyn_mesh: ImmediateMesh = null
var _dyn_inst: MeshInstance3D = null
var _mat: StandardMaterial3D = null


func _ready() -> void:
	name = "LabDebugGizmos"
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.vertex_color_use_as_albedo = true
	_mat.no_depth_test = true

	_static_mesh = ImmediateMesh.new()
	_static_inst = MeshInstance3D.new()
	_static_inst.name = "StaticGizmos"
	_static_inst.mesh = _static_mesh
	_static_inst.material_override = _mat
	_static_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_static_inst.visible = false
	add_child(_static_inst)

	_dyn_mesh = ImmediateMesh.new()
	_dyn_inst = MeshInstance3D.new()
	_dyn_inst.name = "DynamicGizmos"
	_dyn_inst.mesh = _dyn_mesh
	_dyn_inst.material_override = _mat
	_dyn_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dyn_inst.visible = false
	add_child(_dyn_inst)


func set_enabled(p_enabled: bool, director: ShowDirector = null) -> void:
	enabled = p_enabled
	if _static_inst != null:
		_static_inst.visible = p_enabled
	if _dyn_inst != null:
		_dyn_inst.visible = p_enabled
	if p_enabled and director != null:
		rebuild_static(director)
	elif not p_enabled:
		clear()


func clear() -> void:
	if _static_mesh != null:
		_static_mesh.clear_surfaces()
	if _dyn_mesh != null:
		_dyn_mesh.clear_surfaces()


func rebuild_static(director: ShowDirector) -> void:
	if _static_mesh == null:
		return
	_static_mesh.clear_surfaces()
	if not enabled or director == null or director.course == null:
		return
	var course := director.course
	_static_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	var report := TrackValidator.validate_course(course, director.active_blueprint, "mixed")
	for idx in report.violation_indices:
		if idx < 0 or idx >= course.samples.size():
			continue
		var p: Vector3 = course.samples[idx].pos
		_static_mesh.surface_set_color(Color(1.0, 0.2, 0.2, 1.0))
		_static_mesh.surface_add_vertex(p + Vector3.UP * 0.2)
		_static_mesh.surface_add_vertex(p + Vector3.UP * 4.5)

	for i in range(0, course.samples.size(), 4):
		var smp: SimTypes.TrackSampleData = course.samples[i]
		if smp.left_guard_intensity > 0.25:
			var lp: Vector3 = smp.pos - smp.right * smp.half_width
			_static_mesh.surface_set_color(Color(0.2, 0.95, 1.0, 1.0))
			_static_mesh.surface_add_vertex(lp)
			_static_mesh.surface_add_vertex(lp + smp.normal * (1.2 + smp.left_guard_intensity))
		if smp.right_guard_intensity > 0.25:
			var rp: Vector3 = smp.pos + smp.right * smp.half_width
			_static_mesh.surface_set_color(Color(0.2, 0.95, 1.0, 1.0))
			_static_mesh.surface_add_vertex(rp)
			_static_mesh.surface_add_vertex(rp + smp.normal * (1.2 + smp.right_guard_intensity))

	var net := director.course_camera_network
	if net != null and director.camera_modes != null and director.camera_modes._broadcast_director != null:
		var active_st := director.camera_modes._broadcast_director.active_station
		for st in net.stations:
			if st == null:
				continue
			var is_act: bool = (active_st != null and st.id == active_st.id)
			var col := Color(0.2, 1.0, 0.35, 1.0) if is_act else Color(1.0, 0.85, 0.2, 1.0)
			var fwd := Vec3Math.safe_normalize(st.focus_anchor_pos - st.pos, Vector3.FORWARD)
			var right := Vec3Math.safe_normalize(fwd.cross(Vector3.UP), Vector3.RIGHT)
			var up := Vec3Math.safe_normalize(right.cross(fwd), Vector3.UP)
			var c_tip := st.pos + fwd * 2.2
			var hw := 0.85
			var hh := 0.55
			var corners: Array[Vector3] = [
				c_tip + right * hw + up * hh,
				c_tip - right * hw + up * hh,
				c_tip - right * hw - up * hh,
				c_tip + right * hw - up * hh,
			]
			_static_mesh.surface_set_color(col)
			for ci in range(4):
				_static_mesh.surface_add_vertex(st.pos)
				_static_mesh.surface_add_vertex(corners[ci])
				_static_mesh.surface_add_vertex(corners[ci])
				_static_mesh.surface_add_vertex(corners[(ci + 1) % 4])
			_static_mesh.surface_add_vertex(st.pos)
			_static_mesh.surface_add_vertex(st.focus_anchor_pos)
	_static_mesh.surface_end()


func update_dynamic(director: ShowDirector) -> void:
	if _dyn_mesh == null:
		return
	_dyn_mesh.clear_surfaces()
	if not enabled or director == null or director.sim_v2 == null or director.sim_v2.physics == null:
		return
	var bodies := director.sim_v2.physics.bodies
	if bodies.is_empty():
		return
	_dyn_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for b in bodies:
		if b == null or b.eliminated or not b.external_active:
			continue
		var basis := Basis(b.quat)
		var origin_visual: Vector3 = b.pos - basis * b.com_local_offset
		# Velocity vector (cyan)
		_dyn_mesh.surface_set_color(Color(0.25, 0.85, 1.0, 1.0))
		_dyn_mesh.surface_add_vertex(b.pos + Vector3.UP * 0.25)
		_dyn_mesh.surface_add_vertex(b.pos + Vector3.UP * 0.25 + b.vel * 0.22)
		# 4-wheel suspension rays
		for w in range(Wheel3DBody.WHEEL_COUNT):
			var mount_local := Vector3(b.wheel_mount_x[w], b.wheel_static_y[w], b.wheel_mount_z[w])
			var mount_w: Vector3 = origin_visual + basis * mount_local
			var grounded: bool = b.wheel_grounded[w] != 0
			var end_w: Vector3 = b.wheel_contact_pos[w] if grounded else (mount_w - basis.y * (b.rest_len + b.wheel_radius[w]))
			_dyn_mesh.surface_set_color(Color(0.2, 1.0, 0.35, 1.0) if grounded else Color(1.0, 0.55, 0.15, 1.0))
			_dyn_mesh.surface_add_vertex(mount_w)
			_dyn_mesh.surface_add_vertex(end_w)
	_dyn_mesh.surface_end()

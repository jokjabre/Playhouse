class_name FinishRigProvider extends Node3D
## Base 3D finish-zone rig provider.
## Concrete rigs construct adaptive or dedicated finish props strictly inside
## `finish_pad.pad_bounds` while honoring sightline see-through (`world_prop.gdshader`)
## and a strict <= 4 draw-call budget.

const WORLD_PROP_SHADER_PATH: String = "res://src/rendering/shaders/world_prop.gdshader"

var _draw_call_estimate: int = 0
var _active_binding: String = FinishTypes.BINDING_NATIVE
var _rig_elapsed: float = 0.0


func setup_rig(
	_course: SimTypes.TrackCourseData,
	_finish_pad: LocationBlueprint.FinishPadSlot,
	binding: String,
	_finish_config: Dictionary,
	_lighting_mode: String
) -> void:
	teardown_rig()
	_active_binding = binding


func update_rig(dt: float) -> void:
	_rig_elapsed += maxf(0.0, dt)


func teardown_rig() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_draw_call_estimate = 0
	_rig_elapsed = 0.0


func apply_quality_profile(_profile: RenderQualityProfile) -> void:
	pass


func get_draw_call_estimate() -> int:
	return _draw_call_estimate


func get_active_binding() -> String:
	return _active_binding


func _create_world_prop_material(
	roughness_val: float = 0.55,
	metallic_val: float = 0.08
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(WORLD_PROP_SHADER_PATH)
	mat.set_shader_parameter(&"albedo_color", Color(1.0, 1.0, 1.0, 1.0))
	mat.set_shader_parameter(&"use_albedo_tex", 0.0)
	mat.set_shader_parameter(&"use_vertex_color", 1.0)
	mat.set_shader_parameter(&"roughness_val", roughness_val)
	mat.set_shader_parameter(&"metallic_val", metallic_val)
	mat.set_shader_parameter(&"u_prop_fade", 1.0)
	return mat


static func _append_oriented_box(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	color: Color,
	basis: Basis = Basis.IDENTITY
) -> void:
	var hx: float = maxf(0.01, size.x * 0.5)
	var hy: float = maxf(0.01, size.y * 0.5)
	var hz: float = maxf(0.01, size.z * 0.5)

	var v000 := center + basis * Vector3(-hx, -hy, -hz)
	var v100 := center + basis * Vector3(hx, -hy, -hz)
	var v110 := center + basis * Vector3(hx, hy, -hz)
	var v010 := center + basis * Vector3(-hx, hy, -hz)
	var v001 := center + basis * Vector3(-hx, -hy, hz)
	var v101 := center + basis * Vector3(hx, -hy, hz)
	var v111 := center + basis * Vector3(hx, hy, hz)
	var v011 := center + basis * Vector3(-hx, hy, hz)

	# +Y top
	_append_quad(st, v010, v110, v111, v011, (basis * Vector3.UP).normalized(), color)
	# -Y bottom
	_append_quad(st, v001, v101, v100, v000, (basis * Vector3.DOWN).normalized(), color)
	# +X right
	_append_quad(st, v101, v111, v110, v100, (basis * Vector3.RIGHT).normalized(), color)
	# -X left
	_append_quad(st, v000, v010, v011, v001, (basis * Vector3.LEFT).normalized(), color)
	# +Z front
	_append_quad(st, v001, v011, v111, v101, (basis * Vector3.BACK).normalized(), color)
	# -Z back
	_append_quad(st, v100, v110, v010, v000, (basis * Vector3.FORWARD).normalized(), color)


static func _append_quad(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	d: Vector3,
	normal: Vector3,
	color: Color
) -> void:
	st.set_color(color)
	st.set_normal(normal)
	st.add_vertex(a)
	st.set_color(color)
	st.set_normal(normal)
	st.add_vertex(b)
	st.set_color(color)
	st.set_normal(normal)
	st.add_vertex(c)

	st.set_color(color)
	st.set_normal(normal)
	st.add_vertex(a)
	st.set_color(color)
	st.set_normal(normal)
	st.add_vertex(c)
	st.set_color(color)
	st.set_normal(normal)
	st.add_vertex(d)


static func _pad_frame_basis(finish_pad: LocationBlueprint.FinishPadSlot) -> Basis:
	var fwd := Vector3(cos(finish_pad.entry_yaw), 0.0, sin(finish_pad.entry_yaw))
	if fwd.length_squared() < 1e-6:
		fwd = Vector3.RIGHT
	else:
		fwd = fwd.normalized()
	var up := Vector3.UP
	var right := fwd.cross(up).normalized()
	return Basis(right, up, -fwd)


static func _append_entry_collar(
	st: SurfaceTool,
	finish_pad: LocationBlueprint.FinishPadSlot,
	track_half_width: float,
	color: Color
) -> void:
	if finish_pad == null:
		return
	var b: AABB = finish_pad.pad_bounds
	var basis: Basis = _pad_frame_basis(finish_pad)
	var fwd: Vector3 = (-basis.z).normalized()
	var width: float = minf(maxf(track_half_width * 2.2, 4.0), minf(b.size.x, b.size.z) * 0.72)
	var collar_center: Vector3 = finish_pad.entry_pos + fwd * 0.55 + Vector3(0.0, -0.18, 0.0)
	collar_center = _clamp_point_in_bounds(collar_center, b, 0.35)
	_append_oriented_box(st, collar_center, Vector3(width, 0.28, 0.9), color, basis)


static func _compute_oriented_footprint(finish_pad: LocationBlueprint.FinishPadSlot) -> Dictionary:
	var b: AABB = finish_pad.pad_bounds
	var basis: Basis = _pad_frame_basis(finish_pad)
	var fwd: Vector3 = (-basis.z).normalized()
	var right: Vector3 = basis.x.normalized()
	var use_oriented: bool = finish_pad.local_width > 1.0 and finish_pad.local_depth > 1.0
	var width: float = finish_pad.local_width if use_oriented else maxf(2.0, minf(b.size.x, b.size.z) - 0.35)
	var depth: float = finish_pad.local_depth if use_oriented else maxf(2.0, minf(b.size.x, b.size.z) - 0.35)
	var center_xz: Vector3 = (
		Vector3(finish_pad.entry_pos.x, 0.0, finish_pad.entry_pos.z) + fwd * (finish_pad.entry_gap + depth * 0.5)
		if use_oriented
		else Vector3(b.position.x + b.size.x * 0.5, 0.0, b.position.z + b.size.z * 0.5)
	)
	return {
		"basis": basis,
		"fwd": fwd,
		"right": right,
		"width": width,
		"depth": depth,
		"center_xz": center_xz,
		"is_oriented": use_oriented,
	}


## Appends sturdy ocean/elevation support piers reaching from an elevated deck underside
## down into `floor_y` (batched into the rig's existing SurfaceTool for 0 extra draw calls).
static func _append_support_piers(
	st: SurfaceTool,
	center_xz: Vector3,
	top_y: float,
	floor_y: float,
	width: float,
	depth: float,
	basis: Basis,
	pier_col: Color,
	footing_col: Color
) -> void:
	var drop_h: float = top_y - (floor_y - 1.2)
	if drop_h <= 0.45:
		return
	var right: Vector3 = basis.x.normalized()
	var fwd: Vector3 = (-basis.z).normalized()
	var inset_x: float = maxf(0.8, width * 0.5 - 1.15)
	var inset_z: float = maxf(0.8, depth * 0.5 - 1.15)
	var pier_mid_y: float = top_y - drop_h * 0.5
	var foot_y: float = floor_y + 0.25
	var cols: Array[float] = [-inset_x, inset_x]
	var rows: Array[float] = [-inset_z, inset_z]
	if depth >= 14.0:
		rows = [-inset_z, 0.0, inset_z]
	for cx in cols:
		for cz in rows:
			var p_xz: Vector3 = center_xz + right * cx + fwd * cz
			_append_oriented_box(
				st,
				Vector3(p_xz.x, pier_mid_y, p_xz.z),
				Vector3(0.68, drop_h, 0.68),
				pier_col,
				basis
			)
			_append_oriented_box(
				st,
				Vector3(p_xz.x, foot_y, p_xz.z),
				Vector3(1.22, 0.72, 1.22),
				footing_col,
				basis
			)


static func _clamp_point_in_bounds(p: Vector3, bounds: AABB, margin: float = 0.05) -> Vector3:
	var lo := bounds.position + Vector3(margin, margin, margin)
	var hi := bounds.position + bounds.size - Vector3(margin, margin, margin)
	if hi.x < lo.x:
		var mx := bounds.position.x + bounds.size.x * 0.5
		lo.x = mx
		hi.x = mx
	if hi.y < lo.y:
		var my := bounds.position.y + bounds.size.y * 0.5
		lo.y = my
		hi.y = my
	if hi.z < lo.z:
		var mz := bounds.position.z + bounds.size.z * 0.5
		lo.z = mz
		hi.z = mz
	return Vector3(
		clampf(p.x, lo.x, hi.x),
		clampf(p.y, lo.y, hi.y),
		clampf(p.z, lo.z, hi.z)
	)

class_name PhotoshootPadFinishRig extends FinishRigProvider
## Tier 2 Assisted Finish 3D rig: studio photoshoot runway deck, painted parking marks
## aligned with AssistedStopFinish.compute_parking_slot, gantry arch, and softbox lights.
## Fits strictly inside `finish_pad.pad_bounds` in 2 draw calls total.

var _softbox_mat: StandardMaterial3D = null


func setup_rig(
	course: SimTypes.TrackCourseData,
	finish_pad: LocationBlueprint.FinishPadSlot,
	binding: String,
	finish_config: Dictionary,
	lighting_mode: String
) -> void:
	super.setup_rig(course, finish_pad, binding, finish_config, lighting_mode)
	_softbox_mat = null
	if finish_pad == null:
		return

	var b: AABB = finish_pad.pad_bounds
	if b.size.x < 1.0 or b.size.y < 1.0 or b.size.z < 1.0:
		return

	var basis: Basis = _pad_frame_basis(finish_pad)
	var fwd: Vector3 = (-basis.z).normalized()
	var right: Vector3 = basis.x.normalized()
	var pad_center: Vector3 = b.position + b.size * 0.5
	var deck_y: float = clampf(finish_pad.floor_y, b.position.y + 0.16, b.position.y + b.size.y * 0.5)
	var deck_w: float = maxf(2.0, b.size.x - 0.35)
	var deck_d: float = maxf(2.0, b.size.z - 0.35)

	# Draw Call 1: Batched runway deck, parking bay stripes, entry collar, gantry arch, stanchions.
	var st_pad := SurfaceTool.new()
	st_pad.begin(Mesh.PRIMITIVE_TRIANGLES)

	var tarmac_col := Color(0.14, 0.16, 0.2) if lighting_mode != "night" else Color(0.09, 0.11, 0.16)
	var stripe_col := Color(0.96, 0.82, 0.24)
	var white_col := Color(0.94, 0.96, 0.98)
	var truss_col := Color(0.24, 0.28, 0.34)

	# Runway deck slab.
	_append_oriented_box(
		st_pad,
		Vector3(pad_center.x, deck_y - 0.16, pad_center.z),
		Vector3(deck_w, 0.32, deck_d),
		tarmac_col
	)

	# Painted parking marks aligned to the first 6 hero slots.
	for i in range(6):
		var slot_t: FinishTypes.FinishSlotTransform = AssistedStopFinish.compute_parking_slot(finish_pad, i)
		var mark_pos: Vector3 = _clamp_point_in_bounds(
			Vector3(slot_t.landing_pos.x, deck_y + 0.02, slot_t.landing_pos.z),
			b,
			0.35
		)
		var slot_fwd: Vector3 = slot_t.forward
		slot_fwd.y = 0.0
		if slot_fwd.length_squared() < 1e-6:
			slot_fwd = fwd
		else:
			slot_fwd = slot_fwd.normalized()
		var slot_basis := Basis(slot_fwd.cross(Vector3.UP).normalized(), Vector3.UP, -slot_fwd)
		_append_oriented_box(st_pad, mark_pos + slot_basis.x * 0.72, Vector3(0.08, 0.03, 1.9), stripe_col, slot_basis)
		_append_oriented_box(st_pad, mark_pos - slot_basis.x * 0.72, Vector3(0.08, 0.03, 1.9), stripe_col, slot_basis)
		_append_oriented_box(st_pad, mark_pos + slot_fwd * 0.98, Vector3(1.52, 0.03, 0.1), white_col, slot_basis)

	# Studio gantry arch near far side of pad (clamped strictly inside bounds).
	var arch_h: float = clampf(b.size.y * 0.52, 2.8, 6.2)
	var arch_span: float = minf(minf(b.size.x, b.size.z) * 0.68, 11.0)
	var arch_base: Vector3 = _clamp_point_in_bounds(
		Vector3(pad_center.x, deck_y, pad_center.z) + fwd * minf(b.size.x, b.size.z) * 0.28,
		b,
		0.7
	)
	var left_post: Vector3 = _clamp_point_in_bounds(arch_base - right * (arch_span * 0.5) + Vector3(0.0, arch_h * 0.5, 0.0), b, 0.35)
	var right_post: Vector3 = _clamp_point_in_bounds(arch_base + right * (arch_span * 0.5) + Vector3(0.0, arch_h * 0.5, 0.0), b, 0.35)
	var beam_pos: Vector3 = (left_post + right_post) * 0.5 + Vector3(0.0, arch_h * 0.5 - 0.18, 0.0)
	beam_pos = _clamp_point_in_bounds(beam_pos, b, 0.35)

	_append_oriented_box(st_pad, left_post, Vector3(0.32, arch_h, 0.32), truss_col, basis)
	_append_oriented_box(st_pad, right_post, Vector3(0.32, arch_h, 0.32), truss_col, basis)
	_append_oriented_box(st_pad, beam_pos, Vector3(arch_span + 0.32, 0.34, 0.38), truss_col, basis)

	var track_hw: float = course.track_half_width if course != null else 3.2
	_append_entry_collar(st_pad, finish_pad, track_hw, white_col)

	var pad_inst := MeshInstance3D.new()
	pad_inst.name = "PhotoshootPadDeck"
	pad_inst.mesh = st_pad.commit()
	pad_inst.material_override = _create_world_prop_material(0.58, 0.12)
	pad_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pad_inst)

	# Draw Call 2: Unshaded studio softbox light panels mounted to the gantry.
	var st_lights := SurfaceTool.new()
	st_lights.begin(Mesh.PRIMITIVE_TRIANGLES)
	var softbox_col := Color(1.0, 0.98, 0.92)
	for offset_scale in [-0.32, 0.0, 0.32]:
		var lamp_pos: Vector3 = _clamp_point_in_bounds(
			beam_pos + right * (arch_span * offset_scale) - fwd * 0.24 - Vector3(0.0, 0.12, 0.0),
			b,
			0.25
		)
		_append_oriented_box(st_lights, lamp_pos, Vector3(1.1, 0.36, 0.12), softbox_col, basis)

	_softbox_mat = StandardMaterial3D.new()
	_softbox_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_softbox_mat.albedo_color = Color(1.0, 0.98, 0.9, 1.0)

	var lights_inst := MeshInstance3D.new()
	lights_inst.name = "PhotoshootSoftboxes"
	lights_inst.mesh = st_lights.commit()
	lights_inst.material_override = _softbox_mat
	lights_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lights_inst)

	_draw_call_estimate = 2


func update_rig(dt: float) -> void:
	super.update_rig(dt)
	if _softbox_mat != null:
		var pulse: float = 0.88 + 0.12 * sin(_rig_elapsed * 4.5)
		_softbox_mat.albedo_color = Color(pulse, pulse * 0.98, pulse * 0.92, 1.0)

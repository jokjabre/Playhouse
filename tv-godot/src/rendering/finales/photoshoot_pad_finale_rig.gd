class_name PhotoshootPadFinaleRig extends FinaleRigProvider
## Tier 2 Assisted Finale 3D rig: studio photoshoot runway deck, painted parking marks
## aligned with AssistedStopFinale.compute_parking_slot, gantry arch, and softbox lights.
## Fits strictly inside `finale_pad.pad_bounds` in 2 draw calls total.

var _softbox_mat: StandardMaterial3D = null


func setup_rig(
	course: SimTypes.TrackCourseData,
	finale_pad: LocationBlueprint.FinalePadSlot,
	binding: String,
	finale_config: Dictionary,
	lighting_mode: String
) -> void:
	super.setup_rig(course, finale_pad, binding, finale_config, lighting_mode)
	_softbox_mat = null
	if finale_pad == null:
		return

	var b: AABB = finale_pad.pad_bounds
	if b.size.x < 1.0 or b.size.y < 1.0 or b.size.z < 1.0:
		return

	var fp: Dictionary = _compute_oriented_footprint(finale_pad)
	var basis: Basis = fp["basis"]
	var fwd: Vector3 = fp["fwd"]
	var right: Vector3 = fp["right"]
	var deck_w: float = float(fp["width"])
	var deck_d: float = float(fp["depth"])
	var center_xz: Vector3 = fp["center_xz"]
	var deck_y: float = finale_pad.floor_y
	var course_floor_y: float = course.floor_y if course != null else 0.0

	# Draw Call 1: Batched oriented runway deck, curbs, parking bay stripes, gantry arch, and support piers.
	var st_pad := SurfaceTool.new()
	st_pad.begin(Mesh.PRIMITIVE_TRIANGLES)

	var tarmac_col := Color(0.14, 0.16, 0.2) if lighting_mode != "night" else Color(0.09, 0.11, 0.16)
	var stripe_col := Color(0.96, 0.82, 0.24)
	var white_col := Color(0.94, 0.96, 0.98)
	var truss_col := Color(0.24, 0.28, 0.34)
	var curb_col := Color(0.92, 0.42, 0.12)
	var pier_col := Color(0.22, 0.26, 0.32)
	var footing_col := Color(0.32, 0.36, 0.42)

	# Oriented runway deck slab flush with the track finale lip.
	var slab_h: float = 0.38
	_append_oriented_box(
		st_pad,
		Vector3(center_xz.x, deck_y - slab_h * 0.5, center_xz.z),
		Vector3(deck_w, slab_h, deck_d),
		tarmac_col,
		basis
	)

	# Low perimeter safety curbs along left, right, and far edges of the podium deck.
	var curb_h: float = 0.28
	var curb_y: float = deck_y + curb_h * 0.5
	_append_oriented_box(
		st_pad,
		Vector3(center_xz.x, curb_y, center_xz.z) - right * (deck_w * 0.5 - 0.18),
		Vector3(0.32, curb_h, deck_d),
		curb_col,
		basis
	)
	_append_oriented_box(
		st_pad,
		Vector3(center_xz.x, curb_y, center_xz.z) + right * (deck_w * 0.5 - 0.18),
		Vector3(0.32, curb_h, deck_d),
		curb_col,
		basis
	)
	_append_oriented_box(
		st_pad,
		Vector3(center_xz.x, curb_y, center_xz.z) + fwd * (deck_d * 0.5 - 0.18),
		Vector3(deck_w, curb_h, 0.32),
		curb_col,
		basis
	)

	# Ocean / elevation support piers underneath the elevated showcase platform.
	if deck_y > course_floor_y + 0.45:
		_append_support_piers(
			st_pad,
			center_xz,
			deck_y - slab_h,
			course_floor_y,
			deck_w,
			deck_d,
			basis,
			pier_col,
			footing_col
		)

	# Painted parking marks aligned to the first 8 hero slots (2 full showcase rows).
	for i in range(8):
		var slot_t: FinaleTypes.FinaleSlotTransform = AssistedStopFinale.compute_parking_slot(finale_pad, i)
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

	# Studio gantry arch framing the far end of the showcase zone.
	var arch_h: float = clampf(b.size.y * 0.52, 3.4, 6.2)
	var arch_span: float = minf(deck_w * 0.7, 14.0)
	var arch_base: Vector3 = Vector3(center_xz.x, deck_y, center_xz.z) + fwd * (deck_d * 0.42)
	var left_post: Vector3 = arch_base - right * (arch_span * 0.5) + Vector3(0.0, arch_h * 0.5, 0.0)
	var right_post: Vector3 = arch_base + right * (arch_span * 0.5) + Vector3(0.0, arch_h * 0.5, 0.0)
	var beam_pos: Vector3 = (left_post + right_post) * 0.5 + Vector3(0.0, arch_h * 0.5 - 0.18, 0.0)

	_append_oriented_box(st_pad, left_post, Vector3(0.32, arch_h, 0.32), truss_col, basis)
	_append_oriented_box(st_pad, right_post, Vector3(0.32, arch_h, 0.32), truss_col, basis)
	_append_oriented_box(st_pad, beam_pos, Vector3(arch_span + 0.32, 0.34, 0.38), truss_col, basis)

	# Flush white entry threshold strip + runway braking approach strips past the checkered arch.
	var last_hw: float = (
		course.samples[course.samples.size() - 1].half_width
		if (course != null and not course.samples.is_empty())
		else (course.track_half_width if course != null else 3.2)
	)
	var threshold_w: float = minf(deck_w - 0.8, maxf(last_hw * 2.05, 4.5))
	var threshold_pos: Vector3 = Vector3(finale_pad.entry_pos.x, deck_y + 0.015, finale_pad.entry_pos.z) + fwd * 0.55
	_append_oriented_box(st_pad, threshold_pos, Vector3(threshold_w, 0.04, 0.9), white_col, basis)
	if deck_d >= 24.0:
		for strip_i in range(3):
			var strip_dist: float = 3.2 + float(strip_i) * 3.0
			var strip_w: float = minf(deck_w - 2.4, threshold_w * (0.76 - float(strip_i) * 0.08))
			var strip_pos: Vector3 = Vector3(finale_pad.entry_pos.x, deck_y + 0.015, finale_pad.entry_pos.z) + fwd * strip_dist
			_append_oriented_box(st_pad, strip_pos, Vector3(strip_w, 0.03, 0.22), stripe_col, basis)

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
		var lamp_pos: Vector3 = beam_pos + right * (arch_span * offset_scale) - fwd * 0.24 - Vector3(0.0, 0.12, 0.0)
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

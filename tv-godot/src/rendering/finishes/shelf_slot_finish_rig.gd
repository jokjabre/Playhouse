class_name ShelfSlotFinishRig extends FinishRigProvider
## Tier 3 Scripted Finish 3D rig: 4x4 Hot Wheels collector display case aligned 1-to-1
## with ScriptedSlotFinish.compute_slot_transform(). Fits strictly inside `finish_pad.pad_bounds`
## in 2 draw calls total.

var _led_mat: StandardMaterial3D = null


func setup_rig(
	course: SimTypes.TrackCourseData,
	finish_pad: LocationBlueprint.FinishPadSlot,
	binding: String,
	finish_config: Dictionary,
	lighting_mode: String
) -> void:
	super.setup_rig(course, finish_pad, binding, finish_config, lighting_mode)
	_led_mat = null
	if finish_pad == null:
		return

	var b: AABB = finish_pad.pad_bounds
	if b.size.x < 1.0 or b.size.y < 1.0 or b.size.z < 1.0:
		return

	var basis: Basis = _pad_frame_basis(finish_pad)
	var fwd: Vector3 = (-basis.z).normalized()
	var right: Vector3 = basis.x.normalized()

	# Query canonical corner slots from ScriptedSlotFinish so shelves match landing_pos 1-to-1.
	var slot_00: FinishTypes.FinishSlotTransform = ScriptedSlotFinish.compute_slot_transform(finish_pad, 0)
	var slot_30: FinishTypes.FinishSlotTransform = ScriptedSlotFinish.compute_slot_transform(finish_pad, 3)
	var slot_03: FinishTypes.FinishSlotTransform = ScriptedSlotFinish.compute_slot_transform(finish_pad, 12)
	var col_step: float = maxf(1.8, slot_00.landing_pos.distance_to(slot_30.landing_pos) / 3.0)
	var row_step: float = maxf(1.2, (slot_03.landing_pos.y - slot_00.landing_pos.y) / 3.0)
	var case_width: float = minf(col_step * 4.0 + 0.4, maxf(b.size.x, b.size.z) - 0.3)
	var case_height: float = minf(row_step * 4.0 + 0.5, b.size.y - 0.3)
	var shelf_depth: float = 2.35
	var center_xz: Vector3 = (slot_00.landing_pos + slot_30.landing_pos) * 0.5
	var bottom_y: float = slot_00.landing_pos.y - 0.24

	# Draw Call 1: Batched display case (decks, vertical cubby dividers, backwall, roof, entry collar).
	var st_case := SurfaceTool.new()
	st_case.begin(Mesh.PRIMITIVE_TRIANGLES)

	var frame_col := Color(0.16, 0.19, 0.26) if lighting_mode != "night" else Color(0.1, 0.13, 0.2)
	var deck_col := Color(0.26, 0.3, 0.38)
	var accent_col := Color(0.95, 0.44, 0.12)

	# Horizontal shelf decks (4 car decks + top cap).
	for row in range(ScriptedSlotFinish.SLOT_ROWS + 1):
		var deck_y: float = bottom_y + float(row) * row_step
		var deck_pos := _clamp_point_in_bounds(Vector3(center_xz.x, deck_y, center_xz.z), b, 0.2)
		var col: Color = accent_col if row == ScriptedSlotFinish.SLOT_ROWS else deck_col
		_append_oriented_box(st_case, deck_pos, Vector3(case_width, 0.16, shelf_depth), col, basis)

	# Vertical dividers framing all 4 columns (5 walls total).
	var mid_y: float = bottom_y + case_height * 0.5
	for col_i in range(ScriptedSlotFinish.SLOT_COLS + 1):
		var offset_x: float = (float(col_i) - float(ScriptedSlotFinish.SLOT_COLS) * 0.5) * col_step
		var wall_pos := _clamp_point_in_bounds(
			Vector3(center_xz.x, mid_y, center_xz.z) + right * offset_x,
			b,
			0.2
		)
		var wall_thick: float = 0.22 if (col_i == 0 or col_i == ScriptedSlotFinish.SLOT_COLS) else 0.12
		_append_oriented_box(st_case, wall_pos, Vector3(wall_thick, case_height, shelf_depth), frame_col, basis)

	# Solid collector backwall behind the cars.
	var back_pos := _clamp_point_in_bounds(
		Vector3(center_xz.x, mid_y, center_xz.z) + fwd * (shelf_depth * 0.5 + 0.08),
		b,
		0.18
	)
	_append_oriented_box(st_case, back_pos, Vector3(case_width, case_height, 0.18), frame_col, basis)

	var track_hw: float = course.track_half_width if course != null else 3.2
	_append_entry_collar(st_case, finish_pad, track_hw, accent_col)

	var case_inst := MeshInstance3D.new()
	case_inst.name = "ShelfCabinetMesh"
	case_inst.mesh = st_case.commit()
	case_inst.material_override = _create_world_prop_material(0.45, 0.22)
	case_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(case_inst)

	# Draw Call 2: Unshaded LED shelf strip lights along the front rim of each tier.
	var st_led := SurfaceTool.new()
	st_led.begin(Mesh.PRIMITIVE_TRIANGLES)
	var led_col := Color(0.28, 0.82, 1.0)
	for row in range(ScriptedSlotFinish.SLOT_ROWS):
		var strip_y: float = bottom_y + float(row) * row_step + row_step - 0.14
		var strip_pos := _clamp_point_in_bounds(
			Vector3(center_xz.x, strip_y, center_xz.z) - fwd * (shelf_depth * 0.44),
			b,
			0.18
		)
		_append_oriented_box(st_led, strip_pos, Vector3(case_width - 0.45, 0.07, 0.08), led_col, basis)

	_led_mat = StandardMaterial3D.new()
	_led_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_led_mat.albedo_color = Color(0.32, 0.86, 1.0, 1.0)

	var led_inst := MeshInstance3D.new()
	led_inst.name = "ShelfLedStrips"
	led_inst.mesh = st_led.commit()
	led_inst.material_override = _led_mat
	led_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(led_inst)

	_draw_call_estimate = 2


func update_rig(dt: float) -> void:
	super.update_rig(dt)
	if _led_mat != null:
		var glow: float = 0.82 + 0.18 * sin(_rig_elapsed * 2.8)
		_led_mat.albedo_color = Color(0.28 * glow, 0.84 * glow, 1.0 * glow, 1.0)

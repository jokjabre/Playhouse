class_name WaterCanisterFinaleRig extends FinaleRigProvider
## Adaptive 3D Water Canister / Plunge Tank finale rig.
## Emits 0 geometry when binding == "native" (open ocean provides water natively).
## In "adaptive" mode (e.g. enclosed bedroom or dry canyon), renders a fitted translucent
## water tank strictly inside `finale_pad.pad_bounds` in 3 draw calls total.

var _water_mesh: MeshInstance3D = null
var _water_base_y: float = 0.0


func setup_rig(
	course: SimTypes.TrackCourseData,
	finale_pad: LocationBlueprint.FinalePadSlot,
	binding: String,
	finale_config: Dictionary,
	lighting_mode: String
) -> void:
	super.setup_rig(course, finale_pad, binding, finale_config, lighting_mode)
	_water_mesh = null
	if binding != FinaleTypes.BINDING_ADAPTIVE or finale_pad == null:
		return

	var b: AABB = finale_pad.pad_bounds
	if b.size.x < 1.0 or b.size.y < 1.0 or b.size.z < 1.0:
		return

	var fp: Dictionary = _compute_oriented_footprint(finale_pad)
	var basis: Basis = fp["basis"]
	var use_oriented: bool = bool(fp["is_oriented"])
	var tank_basis: Basis = basis if use_oriented else Basis.IDENTITY
	var tank_w: float = float(fp["width"]) if use_oriented else maxf(2.0, b.size.x - 0.3)
	var tank_d: float = float(fp["depth"]) if use_oriented else maxf(2.0, b.size.z - 0.3)
	var pad_center: Vector3 = (
		Vector3((fp["center_xz"] as Vector3).x, b.position.y + b.size.y * 0.5, (fp["center_xz"] as Vector3).z)
		if use_oriented
		else b.position + b.size * 0.5
	)
	var water_y: float = b.position.y + clampf(b.size.y * 0.45, 1.4, 4.2)
	var wall_h: float = clampf((water_y - b.position.y) + 1.6, 2.0, b.size.y - 0.25)
	var half_w: float = tank_w * 0.5
	var half_d: float = tank_d * 0.5
	var base_y: float = b.position.y

	# Draw Call 1: Opaque structural tank base, corner posts, top rim, and track entry collar.
	var st_frame := SurfaceTool.new()
	st_frame.begin(Mesh.PRIMITIVE_TRIANGLES)

	var steel_dark := Color(0.18, 0.23, 0.29)
	var steel_trim := Color(0.32, 0.42, 0.52)
	var safety_accent := Color(0.95, 0.56, 0.14)
	if lighting_mode == "night":
		steel_dark = Color(0.12, 0.16, 0.24)
		steel_trim = Color(0.24, 0.34, 0.46)

	var axis_x: Vector3 = tank_basis.x
	var axis_z: Vector3 = tank_basis.z

	# Tank floor slab.
	_append_oriented_box(
		st_frame,
		Vector3(pad_center.x, base_y + 0.18, pad_center.z),
		Vector3(tank_w, 0.36, tank_d),
		steel_dark,
		tank_basis
	)

	# 4 corner steel posts.
	var post_size := Vector3(0.38, wall_h, 0.38)
	var post_y: float = base_y + wall_h * 0.5
	var corners: Array[Vector2] = [
		Vector2(-half_w + 0.2, -half_d + 0.2),
		Vector2(half_w - 0.2, -half_d + 0.2),
		Vector2(half_w - 0.2, half_d - 0.2),
		Vector2(-half_w + 0.2, half_d - 0.2),
	]
	for corner in corners:
		var p_post: Vector3 = Vector3(pad_center.x, post_y, pad_center.z) + axis_x * corner.x + axis_z * corner.y
		_append_oriented_box(st_frame, p_post, post_size, steel_trim, tank_basis)

	# Top perimeter rim beams.
	var rim_y: float = base_y + wall_h - 0.14
	var rim_c := Vector3(pad_center.x, rim_y, pad_center.z)
	_append_oriented_box(st_frame, rim_c - axis_z * (half_d - 0.16), Vector3(tank_w, 0.28, 0.32), safety_accent, tank_basis)
	_append_oriented_box(st_frame, rim_c + axis_z * (half_d - 0.16), Vector3(tank_w, 0.28, 0.32), safety_accent, tank_basis)
	_append_oriented_box(st_frame, rim_c - axis_x * (half_w - 0.16), Vector3(0.32, 0.28, tank_d), safety_accent, tank_basis)
	_append_oriented_box(st_frame, rim_c + axis_x * (half_w - 0.16), Vector3(0.32, 0.28, tank_d), safety_accent, tank_basis)

	var track_hw: float = course.track_half_width if course != null else 3.2
	_append_entry_collar(st_frame, finale_pad, track_hw, safety_accent)

	var frame_inst := MeshInstance3D.new()
	frame_inst.name = "WaterCanisterFrame"
	frame_inst.mesh = st_frame.commit()
	frame_inst.material_override = _create_world_prop_material(0.42, 0.35)
	frame_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(frame_inst)

	# Draw Call 2: Translucent glass sidewalls.
	var st_glass := SurfaceTool.new()
	st_glass.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glass_h: float = maxf(0.8, wall_h - 0.56)
	var glass_y: float = base_y + 0.36 + glass_h * 0.5
	var glass_c := Vector3(pad_center.x, glass_y, pad_center.z)
	var glass_col := Color(0.62, 0.88, 0.98)
	_append_oriented_box(st_glass, glass_c - axis_z * (half_d - 0.14), Vector3(tank_w - 0.5, glass_h, 0.08), glass_col, tank_basis)
	_append_oriented_box(st_glass, glass_c + axis_z * (half_d - 0.14), Vector3(tank_w - 0.5, glass_h, 0.08), glass_col, tank_basis)
	_append_oriented_box(st_glass, glass_c - axis_x * (half_w - 0.14), Vector3(0.08, glass_h, tank_d - 0.5), glass_col, tank_basis)
	_append_oriented_box(st_glass, glass_c + axis_x * (half_w - 0.14), Vector3(0.08, glass_h, tank_d - 0.5), glass_col, tank_basis)

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.68, 0.92, 1.0, 0.16)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	glass_mat.roughness = 0.06
	glass_mat.metallic = 0.12

	var glass_inst := MeshInstance3D.new()
	glass_inst.name = "WaterCanisterGlass"
	glass_inst.mesh = st_glass.commit()
	glass_inst.material_override = glass_mat
	glass_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glass_inst)

	# Draw Call 3: Translucent water surface plane inside tank.
	var water_plane := PlaneMesh.new()
	water_plane.size = Vector2(maxf(1.2, tank_w - 0.55), maxf(1.2, tank_d - 0.55))
	water_plane.subdivide_width = 4
	water_plane.subdivide_depth = 4

	var water_mat := StandardMaterial3D.new()
	water_mat.albedo_color = Color(0.10, 0.66, 0.90, 0.56) if lighting_mode != "night" else Color(0.06, 0.42, 0.68, 0.64)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	water_mat.roughness = 0.10
	water_mat.metallic = 0.06
	water_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_water_mesh = MeshInstance3D.new()
	_water_mesh.name = "WaterCanisterSurface"
	_water_mesh.mesh = water_plane
	_water_mesh.material_override = water_mat
	_water_mesh.transform = Transform3D(tank_basis, Vector3(pad_center.x, water_y, pad_center.z))
	_water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water_base_y = water_y
	add_child(_water_mesh)

	_draw_call_estimate = 3


func update_rig(dt: float) -> void:
	super.update_rig(dt)
	if _water_mesh != null:
		_water_mesh.position.y = _water_base_y + sin(_rig_elapsed * 2.4) * 0.06

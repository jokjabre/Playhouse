class_name CarMeshBuilder extends Node3D
## Batched diecast car pack renderer.
## Supports all 7 chassis silhouettes via CarChassisCatalog, procedural liveries in
## car_paint.gdshader, a single 4*N MultiMeshInstance3D wheel batch updated in-place
## each frame with zero allocations, and EmergencyParts lightbars.

const GLOBAL_CAR_AABB: AABB = AABB(Vector3(-8000.0, -500.0, -8000.0), Vector3(16000.0, 2000.0, 16000.0))

const WHEEL_HALF_TRACK_X: float = 0.31
const WHEEL_FRONT_Z: float = 0.41
const WHEEL_REAR_Z: float = -0.40

const CAR_PAINT_SHADER: Shader = CarMaterials.CAR_PAINT_SHADER
const CAR_WHEEL_SHADER: Shader = CarMaterials.CAR_WHEEL_SHADER


class _PaintBatch extends RefCounted:
	var chassis: String = ""
	var multimesh_inst: MultiMeshInstance3D = null
	var racer_indices: PackedInt32Array = PackedInt32Array()


class _ChassisHardwareBatch extends RefCounted:
	var chassis: String = ""
	var hardware_mm: MultiMeshInstance3D = null
	var sunroof_mm: MultiMeshInstance3D = null
	var racer_indices: PackedInt32Array = PackedInt32Array()
	var sunroof_indices: PackedInt32Array = PackedInt32Array()


var _paint_batches: Array[_PaintBatch] = []
var _hardware_batches: Array[_ChassisHardwareBatch] = []
var _wheels_mm: MultiMeshInstance3D = null
var _headlights_mm: MultiMeshInstance3D = null
var _taillights_mm: MultiMeshInstance3D = null
var _flames_mm: MultiMeshInstance3D = null
var _contact_shadows_mm: MultiMeshInstance3D = null
var _shadow_proxy_mm: MultiMeshInstance3D = null
var _lightbar_rig: EmergencyParts.LightbarRig = null

var _paint_shader_mat: ShaderMaterial = null
var _wheel_shader_mat: ShaderMaterial = null
var _hardware_mat: StandardMaterial3D = null
var _headlight_mat: StandardMaterial3D = null
var _taillight_mat: StandardMaterial3D = null
var _flame_mat: StandardMaterial3D = null
var _contact_shadow_mat: StandardMaterial3D = null

var _quality_profile: RenderQualityProfile = null
var _last_physics_config: PresetTypes.PhysicsConfigData = null
var _last_lighting_mode: String = "day"

var _racer_count: int = 0
var _racer_chassis: PackedStringArray = PackedStringArray()
var _racer_is_monster: PackedByteArray = PackedByteArray()
var _headlight_pairs: Array = []

## Pre-allocated frame state & scratch buffers (zero allocations in update_pack).
var _car_xforms: Array[Transform3D] = []
var _body_xforms: Array[Transform3D] = []
var _visible_flags: PackedByteArray = PackedByteArray()
var _susp_offsets: PackedFloat32Array = PackedFloat32Array()
var _boost_pitches: PackedFloat32Array = PackedFloat32Array()
var _wheel_spins: PackedFloat32Array = PackedFloat32Array()

var _hidden_xf: Transform3D = Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -500.0, 0.0))
var _scratch_basis_curr: Basis = Basis.IDENTITY
var _scratch_basis_prev: Basis = Basis.IDENTITY
var _scratch_quat_curr: Quaternion = Quaternion.IDENTITY
var _scratch_quat_prev: Quaternion = Quaternion.IDENTITY
var _scratch_quat_interp: Quaternion = Quaternion.IDENTITY
var _scratch_car_xf: Transform3D = Transform3D.IDENTITY
var _scratch_body_xf: Transform3D = Transform3D.IDENTITY
var _scratch_sub_xf: Transform3D = Transform3D.IDENTITY
var _scratch_spin_basis: Basis = Basis.IDENTITY
var _scratch_flip_basis: Basis = Basis(Vector3.UP, PI)


func _init() -> void:
	name = "CarMeshBuilder"


func get_wheels_multimesh_instance() -> MultiMeshInstance3D:
	return _wheels_mm


func get_paint_batch_count() -> int:
	return _paint_batches.size()


func get_lightbar_rig() -> EmergencyParts.LightbarRig:
	return _lightbar_rig


static func get_supported_chassis() -> PackedStringArray:
	return PackedStringArray(DomainTypes.CHASSIS_IDS)


static func _scale_basis_local(b: Basis, s: Vector3) -> Basis:
	return Basis(b.x * s.x, b.y * s.y, b.z * s.z)


func setup_pack(
	racers: Array,
	physics_config: PresetTypes.PhysicsConfigData = null,
	lighting_mode: String = "day"
) -> void:
	teardown()
	_last_physics_config = physics_config
	_last_lighting_mode = lighting_mode
	_racer_count = racers.size()
	if _racer_count <= 0:
		return

	_ensure_shared_materials(physics_config, lighting_mode)
	_allocate_frame_buffers(_racer_count)

	var chassis_groups: Dictionary = {}

	for i in range(_racer_count):
		var r := racers[i] as SimTypes.RacerStateData
		var custom: SimTypes.CarCustomizationData = r.customization if (r != null and r.customization != null) else CarPresets.default_player_car()
		var cid: String = custom.chassis if custom.chassis in DomainTypes.CHASSIS_IDS else "apex-proto"
		_racer_chassis[i] = cid
		_racer_is_monster[i] = 1 if cid == "monster-truck" else 0
		_headlight_pairs[i] = EmergencyParts.get_headlight_offsets(cid)

		if not chassis_groups.has(cid):
			chassis_groups[cid] = {
				"indices": PackedInt32Array(),
				"sunroof_indices": PackedInt32Array(),
			}
		var c_arr: PackedInt32Array = chassis_groups[cid]["indices"]
		c_arr.append(i)
		chassis_groups[cid]["indices"] = c_arr
		if custom.has_sunroof:
			var s_arr: PackedInt32Array = chassis_groups[cid]["sunroof_indices"]
			s_arr.append(i)
			chassis_groups[cid]["sunroof_indices"] = s_arr

	# 1. Batched diecast glossy paint bodies: ONE MultiMeshInstance3D per unique chassis
	# regardless of paint/accent/livery (uses car_paint.gdshader + MultiMesh color/custom_data).
	for cid in chassis_groups.keys():
		var c_info: Dictionary = chassis_groups[cid]
		var c_indices: PackedInt32Array = c_info["indices"]
		var s_indices: PackedInt32Array = c_info["sunroof_indices"]
		var meshes := CarChassisCatalog.get_or_build_chassis_meshes(str(cid))

		var paint_mm_inst := _create_pack_multimesh("Paint_%s" % cid, meshes.paint_mesh, _paint_shader_mat, c_indices.size(), true, true)
		var p_mm := paint_mm_inst.multimesh
		for k in range(c_indices.size()):
			var r_idx: int = c_indices[k]
			var r := racers[r_idx] as SimTypes.RacerStateData
			var custom: SimTypes.CarCustomizationData = r.customization if (r != null and r.customization != null) else CarPresets.default_player_car()
			var paint_lin: Color = Color.from_string(custom.paint_hex, Color("#E87A3E")).srgb_to_linear()
			var accent_lin: Color = Color.from_string(custom.accent_hex, Color("#35AEE0")).srgb_to_linear()
			var lid: int = int(CarMaterials.LIVERY_SHADER_INDEX.get(custom.livery, 0))
			p_mm.set_instance_color(k, Color(paint_lin.r, paint_lin.g, paint_lin.b, 1.0))
			p_mm.set_instance_custom_data(k, Color(accent_lin.r, accent_lin.g, accent_lin.b, float(lid) / 16.0))

		var pb := _PaintBatch.new()
		pb.chassis = str(cid)
		pb.multimesh_inst = paint_mm_inst
		pb.racer_indices = c_indices
		_paint_batches.append(pb)

		# 2. Batched per-chassis hardware (trim + chrome + glass) + optional sunroofs.
		var hb := _ChassisHardwareBatch.new()
		hb.chassis = str(cid)
		hb.racer_indices = c_indices
		hb.sunroof_indices = s_indices
		hb.hardware_mm = _create_pack_multimesh("Hardware_%s" % cid, meshes.hardware_mesh, _hardware_mat, c_indices.size(), false)
		if not s_indices.is_empty() and meshes.sunroof_mesh != null:
			hb.sunroof_mm = _create_pack_multimesh("Sunroof_%s" % cid, meshes.sunroof_mesh, _hardware_mat, s_indices.size(), false)
		_hardware_batches.append(hb)

	# 3. Single-surface MultiMeshInstance3D for ALL 4 * N wheels across all racers (1 draw call!).
	var wheel_mesh := CarChassisCatalog.get_wheel_mesh()
	_wheels_mm = _create_pack_multimesh("PackWheels", wheel_mesh, _wheel_shader_mat, _racer_count * 4, true)
	for i in range(_racer_count):
		var r := racers[i] as SimTypes.RacerStateData
		var wheel_id: String = r.customization.wheels if (r != null and r.customization != null) else "chrome-5spoke"
		var rim_col: Color = (CarMaterials.RIM_COLOR_MAP.get(wheel_id, CarMaterials.RIM_COLOR_MAP["chrome-5spoke"]) as Color).srgb_to_linear()
		for w in range(4):
			_wheels_mm.multimesh.set_instance_color(i * 4 + w, rim_col)

	# 4. Pack-wide headlights, taillights, flames, contact shadows, and 1-draw-call directional shadow proxy.
	_headlights_mm = _create_pack_multimesh("PackHeadlights", CarChassisCatalog.get_unit_box_mesh(), _headlight_mat, _racer_count * 2, false)
	_taillights_mm = _create_pack_multimesh("PackTaillights", CarChassisCatalog.get_unit_box_mesh(), _taillight_mat, _racer_count, true)
	_flames_mm = _create_pack_multimesh("PackExhaustFlames", CarChassisCatalog.get_flame_mesh(), _flame_mat, _racer_count, false)
	_contact_shadows_mm = _create_pack_multimesh("PackContactShadows", CarChassisCatalog.get_shadow_disc_mesh(), _contact_shadow_mat, _racer_count, false)

	_shadow_proxy_mm = _create_pack_multimesh("PackShadowProxy", CarChassisCatalog.get_shadow_proxy_mesh(), null, _racer_count, false)
	_shadow_proxy_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

	# 5. Emergency lightbars rig (zero OmniLight3Ds).
	_lightbar_rig = EmergencyParts.LightbarRig.new()
	_lightbar_rig.name = "EmergencyLightbarRig"
	add_child(_lightbar_rig)
	_lightbar_rig.setup(racers, _headlight_mat)

	apply_quality_profile(_quality_profile)
	update_pack(racers, 0.0, 0.0, PackedFloat32Array(), 1.0, lighting_mode, true)


func apply_quality_profile(profile: RenderQualityProfile) -> void:
	_quality_profile = profile
	var allow_cc: bool = profile == null or profile.clearcoat_enabled
	var allow_shadows: bool = profile == null or profile.shadows_enabled
	CarMaterials.sync_stylized_shader_materials(_paint_shader_mat, _wheel_shader_mat, _last_physics_config, _last_lighting_mode)
	if _hardware_mat != null:
		CarMaterials.configure_hardware_material(_hardware_mat, _last_physics_config, allow_cc)
	if _shadow_proxy_mm != null:
		_shadow_proxy_mm.visible = allow_shadows


func apply_visuals(physics_config: PresetTypes.PhysicsConfigData, lighting_mode: String = "day") -> void:
	_last_physics_config = physics_config
	_last_lighting_mode = lighting_mode
	var allow_cc: bool = _quality_profile == null or _quality_profile.clearcoat_enabled
	CarMaterials.sync_stylized_shader_materials(_paint_shader_mat, _wheel_shader_mat, physics_config, lighting_mode)
	if _hardware_mat != null:
		CarMaterials.configure_hardware_material(_hardware_mat, physics_config, allow_cc)
	if _headlight_mat != null:
		_headlight_mat.emission_energy_multiplier = CarMaterials.headlight_emission_energy(lighting_mode)
	if _taillight_mat != null:
		_taillight_mat.emission_energy_multiplier = CarMaterials.taillight_emission_energy(lighting_mode)


func update_pack(
	racers: Array,
	dt: float,
	elapsed_visual: float,
	prev_poses: PackedFloat32Array = PackedFloat32Array(),
	interp_alpha: float = 1.0,
	lighting_mode: String = "day",
	emergency_lights_enabled: bool = true
) -> void:
	if _racer_count <= 0:
		return

	var active_count: int = mini(_racer_count, racers.size())
	var stride: int = FixedStep.POSE_STRIDE
	var use_interp: bool = (
		prev_poses.size() >= active_count * stride
		and interp_alpha >= 0.0
		and interp_alpha < 0.999
	)
	var t: float = interp_alpha if use_interp else 1.0
	var safe_dt: float = maxf(0.0, dt)
	var susp_blend: float = 1.0 - exp(-14.0 * safe_dt) if safe_dt > 0.0 else 1.0
	var pitch_blend: float = 1.0 - exp(-10.0 * safe_dt) if safe_dt > 0.0 else 1.0

	var wheel_mm := _wheels_mm.multimesh
	var hl_mm := _headlights_mm.multimesh
	var tl_mm := _taillights_mm.multimesh
	var flame_mm := _flames_mm.multimesh
	var shadow_mm := _contact_shadows_mm.multimesh
	var proxy_active: bool = _shadow_proxy_mm != null and _shadow_proxy_mm.visible
	var proxy_mm: MultiMesh = _shadow_proxy_mm.multimesh if proxy_active else null
	var is_dim_mode: bool = lighting_mode == "sunset" or lighting_mode == "night"
	var any_flame: bool = false
	var any_contact_shadow: bool = false

	for i in range(active_count):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null or r.hidden_for_respawn:
			_visible_flags[i] = 0
			_hide_shared_slots(i, wheel_mm, hl_mm, tl_mm, flame_mm, shadow_mm, proxy_mm)
			continue

		_visible_flags[i] = 1
		var pos: Vector3 = r.pos
		var w_spin: float = r.wheel_spin

		if r.forward.length_squared() > 1e-6 and r.up.length_squared() > 1e-6 and r.right.length_squared() > 1e-6:
			_scratch_basis_curr = Basis(-r.right, r.up, r.forward).orthonormalized()
		else:
			_scratch_basis_curr = Basis.IDENTITY
		if absf(r.pitch_offset) > 1e-5 or absf(r.yaw_offset) > 1e-5 or absf(r.roll_offset) > 1e-5:
			_scratch_basis_curr = _scratch_basis_curr * Basis.from_euler(
				Vector3(r.pitch_offset, r.yaw_offset, r.roll_offset),
				EULER_ORDER_YXZ
			)

		var final_basis: Basis = _scratch_basis_curr
		if use_interp:
			var o: int = i * stride
			pos = Vector3(
				lerpf(prev_poses[o], r.pos.x, t),
				lerpf(prev_poses[o + 1], r.pos.y, t),
				lerpf(prev_poses[o + 2], r.pos.z, t)
			)
			w_spin = lerpf(prev_poses[o + 15], r.wheel_spin, t)
			var pf := Vector3(prev_poses[o + 3], prev_poses[o + 4], prev_poses[o + 5])
			var pu := Vector3(prev_poses[o + 6], prev_poses[o + 7], prev_poses[o + 8])
			var pr := Vector3(prev_poses[o + 9], prev_poses[o + 10], prev_poses[o + 11])
			if pf.length_squared() > 1e-6 and pu.length_squared() > 1e-6 and pr.length_squared() > 1e-6:
				_scratch_basis_prev = Basis(-pr, pu, pf).orthonormalized()
				var pp: float = prev_poses[o + 12]
				var py: float = prev_poses[o + 13]
				var pr_ang: float = prev_poses[o + 14]
				if absf(pp) > 1e-5 or absf(py) > 1e-5 or absf(pr_ang) > 1e-5:
					_scratch_basis_prev = _scratch_basis_prev * Basis.from_euler(
						Vector3(pp, py, pr_ang),
						EULER_ORDER_YXZ
					)
				_scratch_quat_curr = _scratch_basis_curr.get_rotation_quaternion()
				_scratch_quat_prev = _scratch_basis_prev.get_rotation_quaternion()
				_scratch_quat_interp = _scratch_quat_prev.slerp(_scratch_quat_curr, t)
				final_basis = Basis(_scratch_quat_interp)

		_wheel_spins[i] = w_spin
		var spawn_scale: float = 0.55 + 0.45 * (1.0 - minf(1.0, r.spawn_pop_timer / 0.35)) if r.spawn_pop_timer > 0.0 else 1.0
		_scratch_car_xf.basis = final_basis.scaled(Vector3(spawn_scale, spawn_scale, spawn_scale)) if spawn_scale < 0.999 else final_basis
		_scratch_car_xf.origin = pos
		_car_xforms[i] = _scratch_car_xf

		var target_squat: float = -minf(
			0.055,
			maxf(0.0, r.g_force - 1.0) * 0.011 + (r.just_landed_impact * 0.065 if r.just_landed_impact > 0.08 else 0.0)
		)
		_susp_offsets[i] = lerpf(_susp_offsets[i], target_squat, susp_blend)
		_boost_pitches[i] = lerpf(_boost_pitches[i], -0.048 if r.in_booster else 0.0, pitch_blend)

		var local_body_b := Basis(Vector3.RIGHT, _boost_pitches[i])
		_scratch_body_xf.basis = _scratch_car_xf.basis * local_body_b
		_scratch_body_xf.origin = _scratch_car_xf * Vector3(0.0, _susp_offsets[i], 0.0)
		_body_xforms[i] = _scratch_body_xf

		var is_monster: bool = _racer_is_monster[i] == 1
		var w_mult: float = 1.38 if is_monster else 1.0
		var front_y: float = 0.225 if is_monster else 0.165
		var rear_y: float = 0.235 if is_monster else 0.180

		# Update shadow caster proxy only when directional shadows are active.
		if proxy_mm != null:
			_scratch_sub_xf.basis = _scale_basis_local(_scratch_body_xf.basis, Vector3(1.0, 1.35 if is_monster else 1.0, 1.0))
			_scratch_sub_xf.origin = _scratch_body_xf * Vector3(0.0, 0.34 if is_monster else 0.26, 0.0)
			proxy_mm.set_instance_transform(i, _scratch_sub_xf)

		# Update headlights (2 instances per car).
		var hl_pair: Array = _headlight_pairs[i]
		for h_side in range(2):
			var hl_off: Vector3 = hl_pair[h_side] as Vector3
			_scratch_sub_xf.basis = _scale_basis_local(_scratch_body_xf.basis, Vector3(0.13, 0.055, 0.04))
			_scratch_sub_xf.origin = _scratch_body_xf * hl_off
			hl_mm.set_instance_transform(i * 2 + h_side, _scratch_sub_xf)

		# Update taillights.
		_scratch_sub_xf.basis = _scale_basis_local(_scratch_body_xf.basis, Vector3(0.48, 0.045, 0.04))
		_scratch_sub_xf.origin = _scratch_body_xf * Vector3(0.0, 0.36 if is_monster else 0.23, -0.66)
		tl_mm.set_instance_transform(i, _scratch_sub_xf)
		var braking: bool = r.just_landed_impact > 0.1 or r.g_force > 2.2
		var tail_lum: float = (1.0 if is_dim_mode else 0.72) * (1.35 if braking else 0.85)
		tl_mm.set_instance_color(i, Color(minf(1.0, tail_lum), 0.10, 0.14, 1.0))

		# Update contact shadows.
		if not r.airborne and not r.in_water and not r.in_ocean and not r.respawning:
			_scratch_sub_xf.basis = _scratch_car_xf.basis
			_scratch_sub_xf.origin = _scratch_car_xf * Vector3(0.0, 0.015, 0.0)
			shadow_mm.set_instance_transform(i, _scratch_sub_xf)
			any_contact_shadow = true
		else:
			shadow_mm.set_instance_transform(i, _hidden_xf)

		# Update exhaust flames.
		if not r.in_water and not r.in_ocean and (r.in_booster or r.speed > 26.0):
			var f_len: float = (1.45 if r.in_booster else 0.72) * (0.8 + sin(elapsed_visual * 34.0 + float(i) * 1.7) * 0.22)
			_scratch_sub_xf.basis = _scale_basis_local(_scratch_body_xf.basis, Vector3(1.0, 1.0, f_len))
			_scratch_sub_xf.origin = _scratch_body_xf * Vector3(0.0, 0.22 if is_monster else 0.12, -0.66)
			flame_mm.set_instance_transform(i, _scratch_sub_xf)
			any_flame = true
		else:
			flame_mm.set_instance_transform(i, _hidden_xf)

		# Update all 4 wheels in-place inside single 4*N MultiMeshInstance3D (zero allocations!).
		_scratch_spin_basis = Basis(Vector3.RIGHT, w_spin)
		var f_scale: float = 1.0 * w_mult
		var r_scale: float = 1.08 * w_mult
		var f_x: float = WHEEL_HALF_TRACK_X * f_scale
		var r_x: float = WHEEL_HALF_TRACK_X * r_scale

		# 0: Front-Left (+X)
		_scratch_sub_xf.basis = _scale_basis_local(_scratch_car_xf.basis * _scratch_spin_basis, Vector3(f_scale, f_scale, f_scale))
		_scratch_sub_xf.origin = _scratch_car_xf * Vector3(f_x, front_y, WHEEL_FRONT_Z)
		wheel_mm.set_instance_transform(i * 4, _scratch_sub_xf)

		# 1: Front-Right (-X, flipped around Y so rim relief faces outward)
		_scratch_sub_xf.basis = _scale_basis_local(_scratch_car_xf.basis * (_scratch_spin_basis * _scratch_flip_basis), Vector3(f_scale, f_scale, f_scale))
		_scratch_sub_xf.origin = _scratch_car_xf * Vector3(-f_x, front_y, WHEEL_FRONT_Z)
		wheel_mm.set_instance_transform(i * 4 + 1, _scratch_sub_xf)

		# 2: Rear-Left (+X)
		_scratch_sub_xf.basis = _scale_basis_local(_scratch_car_xf.basis * _scratch_spin_basis, Vector3(r_scale, r_scale, r_scale))
		_scratch_sub_xf.origin = _scratch_car_xf * Vector3(r_x, rear_y, WHEEL_REAR_Z)
		wheel_mm.set_instance_transform(i * 4 + 2, _scratch_sub_xf)

		# 3: Rear-Right (-X)
		_scratch_sub_xf.basis = _scale_basis_local(_scratch_car_xf.basis * (_scratch_spin_basis * _scratch_flip_basis), Vector3(r_scale, r_scale, r_scale))
		_scratch_sub_xf.origin = _scratch_car_xf * Vector3(-r_x, rear_y, WHEEL_REAR_Z)
		wheel_mm.set_instance_transform(i * 4 + 3, _scratch_sub_xf)

	# Hide any trailing unused slots if active_count < _racer_count.
	for i in range(active_count, _racer_count):
		_visible_flags[i] = 0
		_hide_shared_slots(i, wheel_mm, hl_mm, tl_mm, flame_mm, shadow_mm, proxy_mm)

	_flames_mm.visible = any_flame
	_contact_shadows_mm.visible = any_contact_shadow

	# Update paint batches.
	for bi in range(_paint_batches.size()):
		var pb := _paint_batches[bi]
		var mm := pb.multimesh_inst.multimesh
		var r_indices := pb.racer_indices
		for k in range(r_indices.size()):
			var r_idx: int = r_indices[k]
			mm.set_instance_transform(k, _body_xforms[r_idx] if _visible_flags[r_idx] == 1 else _hidden_xf)

	# Update per-chassis hardware & sunroof batches.
	for hi in range(_hardware_batches.size()):
		var hb := _hardware_batches[hi]
		var h_mm := hb.hardware_mm.multimesh
		var r_indices := hb.racer_indices
		for k in range(r_indices.size()):
			var r_idx: int = r_indices[k]
			h_mm.set_instance_transform(k, _body_xforms[r_idx] if _visible_flags[r_idx] == 1 else _hidden_xf)
		if hb.sunroof_mm != null:
			var s_mm := hb.sunroof_mm.multimesh
			var s_indices := hb.sunroof_indices
			for k in range(s_indices.size()):
				var r_idx: int = s_indices[k]
				s_mm.set_instance_transform(k, _body_xforms[r_idx] if _visible_flags[r_idx] == 1 else _hidden_xf)

	if _lightbar_rig != null:
		_lightbar_rig.update(elapsed_visual, _body_xforms, _visible_flags, lighting_mode, emergency_lights_enabled)


func teardown() -> void:
	_paint_batches.clear()
	_hardware_batches.clear()
	_wheels_mm = null
	_headlights_mm = null
	_taillights_mm = null
	_flames_mm = null
	_contact_shadows_mm = null
	_shadow_proxy_mm = null
	_lightbar_rig = null
	_racer_count = 0
	_car_xforms.clear()
	_body_xforms.clear()
	_headlight_pairs.clear()

	for child in get_children():
		remove_child(child)
		if child.is_inside_tree():
			child.queue_free()
		else:
			child.free()


func _hide_shared_slots(
	i: int,
	wheel_mm: MultiMesh,
	hl_mm: MultiMesh,
	tl_mm: MultiMesh,
	flame_mm: MultiMesh,
	shadow_mm: MultiMesh,
	proxy_mm: MultiMesh
) -> void:
	for w in range(4):
		wheel_mm.set_instance_transform(i * 4 + w, _hidden_xf)
	hl_mm.set_instance_transform(i * 2, _hidden_xf)
	hl_mm.set_instance_transform(i * 2 + 1, _hidden_xf)
	tl_mm.set_instance_transform(i, _hidden_xf)
	flame_mm.set_instance_transform(i, _hidden_xf)
	shadow_mm.set_instance_transform(i, _hidden_xf)
	if proxy_mm != null:
		proxy_mm.set_instance_transform(i, _hidden_xf)


func _allocate_frame_buffers(count: int) -> void:
	_racer_chassis.resize(count)
	_racer_is_monster.resize(count)
	_headlight_pairs.resize(count)
	_car_xforms.resize(count)
	_body_xforms.resize(count)
	_visible_flags.resize(count)
	_susp_offsets.resize(count)
	_boost_pitches.resize(count)
	_wheel_spins.resize(count)
	for i in range(count):
		_car_xforms[i] = Transform3D.IDENTITY
		_body_xforms[i] = Transform3D.IDENTITY
		_visible_flags[i] = 0
		_susp_offsets[i] = 0.0
		_boost_pitches[i] = 0.0
		_wheel_spins[i] = 0.0


func _ensure_shared_materials(cfg: PresetTypes.PhysicsConfigData, lighting_mode: String) -> void:
	var allow_cc: bool = _quality_profile == null or _quality_profile.clearcoat_enabled
	if _hardware_mat == null:
		_hardware_mat = CarMaterials.create_hardware_material(cfg, allow_cc)
	else:
		CarMaterials.configure_hardware_material(_hardware_mat, cfg, allow_cc)

	if _headlight_mat == null:
		_headlight_mat = CarMaterials.create_headlight_material(lighting_mode)
	else:
		_headlight_mat.emission_energy_multiplier = CarMaterials.headlight_emission_energy(lighting_mode)

	if _taillight_mat == null:
		_taillight_mat = CarMaterials.create_taillight_material(lighting_mode)
	else:
		_taillight_mat.emission_energy_multiplier = CarMaterials.taillight_emission_energy(lighting_mode)

	if _flame_mat == null:
		_flame_mat = CarMaterials.create_flame_material()

	if _contact_shadow_mat == null:
		_contact_shadow_mat = CarMaterials.create_contact_shadow_material()

	if _paint_shader_mat == null:
		_paint_shader_mat = ShaderMaterial.new()
		_paint_shader_mat.shader = CAR_PAINT_SHADER
	if _wheel_shader_mat == null:
		_wheel_shader_mat = ShaderMaterial.new()
		_wheel_shader_mat.shader = CAR_WHEEL_SHADER
	CarMaterials.sync_stylized_shader_materials(_paint_shader_mat, _wheel_shader_mat, cfg, lighting_mode)


func _create_pack_multimesh(
	node_name: String,
	mesh_res: ArrayMesh,
	mat_override: Material,
	count: int,
	use_colors: bool,
	use_custom_data: bool = false
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.use_custom_data = use_custom_data
	mm.mesh = mesh_res
	mm.instance_count = count
	for i in range(count):
		mm.set_instance_transform(i, _hidden_xf)

	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	if mat_override != null:
		inst.material_override = mat_override
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = GLOBAL_CAR_AABB
	add_child(inst)
	return inst

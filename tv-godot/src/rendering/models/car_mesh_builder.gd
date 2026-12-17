class_name CarMeshBuilder extends Node3D
## PBR clearcoat diecast car mesh builder & batched pack renderer.
## Supports all 7 chassis silhouettes, procedural liveries, single 4*N MultiMeshInstance3D
## wheels updated in-place each frame with zero allocations, and EmergencyParts lightbars.

const GLOBAL_CAR_AABB: AABB = AABB(Vector3(-8000.0, -500.0, -8000.0), Vector3(16000.0, 2000.0, 16000.0))

const WHEEL_HALF_TRACK_X: float = 0.31
const WHEEL_FRONT_Z: float = 0.41
const WHEEL_REAR_Z: float = -0.40

const CAR_PAINT_SHADER: Shader = preload("res://src/rendering/models/car_paint.gdshader")
const CAR_WHEEL_SHADER: Shader = preload("res://src/rendering/models/car_wheel.gdshader")

const LIVERY_SHADER_INDEX: Dictionary = {
	"clean": 0,
	"rally-stripes": 1,
	"flames": 2,
	"checkered": 3,
	"police": 4,
	"fire-rescue": 5,
	"ambulance": 6,
}

const RIM_COLOR_MAP: Dictionary = {
	"chrome-5spoke": Color("#E2E8F0"),
	"gold-mesh": Color("#F4B942"),
	"aero-disc": Color("#38BDF8"),
	"redline": Color("#E11D48"),
}


class _ChassisMeshes extends RefCounted:
	var paint_mesh: ArrayMesh = null
	var hardware_mesh: ArrayMesh = null
	var sunroof_mesh: ArrayMesh = null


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


static var _chassis_cache: Dictionary = {}
static var _chassis_builders: Dictionary = {}
static var _wheel_mesh: ArrayMesh = null
static var _unit_box_mesh: ArrayMesh = null
static var _shadow_disc_mesh: ArrayMesh = null
static var _flame_mesh: ArrayMesh = null
static var _shadow_proxy_mesh: ArrayMesh = null
static var _contact_shadow_tex: ImageTexture = null
static var _lighting_helper: LightingPresets = null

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


static func _ensure_chassis_builders() -> void:
	if not _chassis_builders.is_empty():
		return
	_chassis_builders = {
		"twin-mill": Callable(CarMeshBuilder, "_build_twin_mill_parts"),
		"apex-proto": Callable(CarMeshBuilder, "_build_apex_proto_parts"),
		"baja-gt": Callable(CarMeshBuilder, "_build_baja_gt_parts"),
	}


static func _is_gl_compatibility() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


static func create_diecast_body_material(
	livery_tex: ImageTexture,
	cfg: PresetTypes.PhysicsConfigData = null
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.albedo_texture = livery_tex
	mat.metallic_specular = 0.72
	apply_physics_config_to_paint_material(mat, cfg)
	return mat


static func apply_physics_config_to_paint_material(
	mat: StandardMaterial3D,
	cfg: PresetTypes.PhysicsConfigData,
	allow_clearcoat: bool = true
) -> void:
	if mat == null:
		return
	var use_fast_gloss: bool = _is_gl_compatibility() or not allow_clearcoat
	if cfg == null:
		mat.metallic = 0.22
		if use_fast_gloss:
			mat.roughness = 0.27
			mat.metallic_specular = 0.86
			mat.clearcoat_enabled = false
			mat.clearcoat = 0.0
		else:
			mat.roughness = 0.36
			mat.metallic_specular = 0.72
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.85
			mat.clearcoat_roughness = 0.20
		return

	var base_rough: float = clampf(cfg.visual_car_roughness, 0.05, 1.0)
	mat.metallic = clampf(cfg.visual_car_metalness, 0.0, 1.0)
	if cfg.visual_car_clearcoat <= 0.001:
		mat.roughness = base_rough
		mat.metallic_specular = 0.72
		mat.clearcoat_enabled = false
		mat.clearcoat = 0.0
	elif use_fast_gloss:
		var cc_norm: float = clampf(cfg.visual_car_clearcoat, 0.0, 1.0)
		mat.roughness = clampf(base_rough * (1.0 - cc_norm * 0.28), 0.14, 1.0)
		mat.metallic_specular = clampf(0.72 + cc_norm * 0.22, 0.72, 0.96)
		mat.clearcoat_enabled = false
		mat.clearcoat = 0.0
	else:
		mat.roughness = base_rough
		mat.metallic_specular = 0.72
		mat.clearcoat_enabled = true
		mat.clearcoat = clampf(0.68 + cfg.visual_car_clearcoat * 0.95, 0.0, 1.0)
		mat.clearcoat_roughness = clampf(mat.roughness * 0.52, 0.08, 0.42)


static func build_standalone_car(
	custom: SimTypes.CarCustomizationData,
	cfg: PresetTypes.PhysicsConfigData = null,
	lighting_mode: String = "day"
) -> Node3D:
	var c := custom if custom != null else CarPresets.default_player_car()
	var root := Node3D.new()
	root.name = "DiecastCar_%s" % c.chassis

	var chassis_meshes := _get_or_build_chassis_meshes(c.chassis)
	var livery_tex := CarLiveryTexture.get_livery_texture(c.livery, c.paint_hex, c.accent_hex)
	var paint_mat := create_diecast_body_material(livery_tex, cfg)
	var hw_mat := _create_hardware_material(cfg)

	var body_pivot := Node3D.new()
	body_pivot.name = "BodyPivot"
	root.add_child(body_pivot)

	var paint_inst := MeshInstance3D.new()
	paint_inst.mesh = chassis_meshes.paint_mesh
	paint_inst.material_override = paint_mat
	paint_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body_pivot.add_child(paint_inst)

	var hw_inst := MeshInstance3D.new()
	hw_inst.mesh = chassis_meshes.hardware_mesh
	hw_inst.material_override = hw_mat
	hw_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body_pivot.add_child(hw_inst)

	if c.has_sunroof and chassis_meshes.sunroof_mesh != null:
		var sr_inst := MeshInstance3D.new()
		sr_inst.mesh = chassis_meshes.sunroof_mesh
		sr_inst.material_override = hw_mat
		sr_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body_pivot.add_child(sr_inst)

	var hl_mat := _create_headlight_material(lighting_mode)
	var hl_mesh := _get_unit_box_mesh()
	for hl_pos in EmergencyParts.get_headlight_offsets(c.chassis):
		var hl := MeshInstance3D.new()
		hl.mesh = hl_mesh
		hl.material_override = hl_mat
		hl.position = hl_pos as Vector3
		hl.scale = Vector3(0.13, 0.055, 0.04)
		hl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body_pivot.add_child(hl)

	EmergencyParts.attach_standalone_lightbar(body_pivot, c)

	var is_monster: bool = c.chassis == "monster-truck"
	var w_mult: float = 1.38 if is_monster else 1.0
	var front_y: float = 0.225 if is_monster else 0.165
	var rear_y: float = 0.235 if is_monster else 0.180
	var wheel_mesh := _get_wheel_mesh()
	var wheel_mat := _create_wheel_shader_material(cfg, lighting_mode)
	var rim_col: Color = (RIM_COLOR_MAP.get(c.wheels, RIM_COLOR_MAP["chrome-5spoke"]) as Color).srgb_to_linear()
	var wheel_mm := MultiMesh.new()
	wheel_mm.transform_format = MultiMesh.TRANSFORM_3D
	wheel_mm.use_colors = true
	wheel_mm.mesh = wheel_mesh
	wheel_mm.instance_count = 4

	var wheel_xfs: Array[Transform3D] = [
		Transform3D(Basis.from_scale(Vector3.ONE * w_mult), Vector3(WHEEL_HALF_TRACK_X * w_mult, front_y, WHEEL_FRONT_Z)),
		Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * w_mult), Vector3(-WHEEL_HALF_TRACK_X * w_mult, front_y, WHEEL_FRONT_Z)),
		Transform3D(Basis.from_scale(Vector3.ONE * (1.08 * w_mult)), Vector3(WHEEL_HALF_TRACK_X * 1.08 * w_mult, rear_y, WHEEL_REAR_Z)),
		Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * (1.08 * w_mult)), Vector3(-WHEEL_HALF_TRACK_X * 1.08 * w_mult, rear_y, WHEEL_REAR_Z)),
	]
	for wi in range(4):
		wheel_mm.set_instance_transform(wi, wheel_xfs[wi])
		wheel_mm.set_instance_color(wi, rim_col)

	var wheel_mm_inst := MultiMeshInstance3D.new()
	wheel_mm_inst.name = "Wheels"
	wheel_mm_inst.multimesh = wheel_mm
	wheel_mm_inst.material_override = wheel_mat
	wheel_mm_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(wheel_mm_inst)
	return root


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
		var meshes := _get_or_build_chassis_meshes(str(cid))

		var paint_mm_inst := _create_pack_multimesh("Paint_%s" % cid, meshes.paint_mesh, _paint_shader_mat, c_indices.size(), true, true)
		var p_mm := paint_mm_inst.multimesh
		for k in range(c_indices.size()):
			var r_idx: int = c_indices[k]
			var r := racers[r_idx] as SimTypes.RacerStateData
			var custom: SimTypes.CarCustomizationData = r.customization if (r != null and r.customization != null) else CarPresets.default_player_car()
			var paint_lin: Color = Color.from_string(custom.paint_hex, Color("#E87A3E")).srgb_to_linear()
			var accent_lin: Color = Color.from_string(custom.accent_hex, Color("#35AEE0")).srgb_to_linear()
			var lid: int = int(LIVERY_SHADER_INDEX.get(custom.livery, 0))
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
	var wheel_mesh := _get_wheel_mesh()
	_wheels_mm = _create_pack_multimesh("PackWheels", wheel_mesh, _wheel_shader_mat, _racer_count * 4, true)
	for i in range(_racer_count):
		var r := racers[i] as SimTypes.RacerStateData
		var wheel_id: String = r.customization.wheels if (r != null and r.customization != null) else "chrome-5spoke"
		var rim_col: Color = (RIM_COLOR_MAP.get(wheel_id, RIM_COLOR_MAP["chrome-5spoke"]) as Color).srgb_to_linear()
		for w in range(4):
			_wheels_mm.multimesh.set_instance_color(i * 4 + w, rim_col)

	# 4. Pack-wide headlights, taillights, flames, contact shadows, and 1-draw-call directional shadow proxy.
	_headlights_mm = _create_pack_multimesh("PackHeadlights", _get_unit_box_mesh(), _headlight_mat, _racer_count * 2, false)
	_taillights_mm = _create_pack_multimesh("PackTaillights", _get_unit_box_mesh(), _taillight_mat, _racer_count, true)
	_flames_mm = _create_pack_multimesh("PackExhaustFlames", _get_flame_mesh(), _flame_mat, _racer_count, false)
	_contact_shadows_mm = _create_pack_multimesh("PackContactShadows", _get_shadow_disc_mesh(), _contact_shadow_mat, _racer_count, false)

	_shadow_proxy_mm = _create_pack_multimesh("PackShadowProxy", _get_shadow_proxy_mesh(), null, _racer_count, false)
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
	_sync_stylized_shader_materials(_last_physics_config, _last_lighting_mode)
	if _hardware_mat != null:
		_configure_hardware_material(_hardware_mat, _last_physics_config, allow_cc)
	if _shadow_proxy_mm != null:
		_shadow_proxy_mm.visible = allow_shadows


func apply_visuals(physics_config: PresetTypes.PhysicsConfigData, lighting_mode: String = "day") -> void:
	_last_physics_config = physics_config
	_last_lighting_mode = lighting_mode
	var allow_cc: bool = _quality_profile == null or _quality_profile.clearcoat_enabled
	_sync_stylized_shader_materials(physics_config, lighting_mode)
	if _hardware_mat != null:
		_configure_hardware_material(_hardware_mat, physics_config, allow_cc)
	if _headlight_mat != null:
		_headlight_mat.emission_energy_multiplier = 3.8 if lighting_mode == "night" else (2.7 if lighting_mode == "sunset" else 1.25)
	if _taillight_mat != null:
		_taillight_mat.emission_energy_multiplier = 2.4 if (lighting_mode == "night" or lighting_mode == "sunset") else 1.2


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
		_hardware_mat = _create_hardware_material(cfg, allow_cc)
	else:
		_configure_hardware_material(_hardware_mat, cfg, allow_cc)

	if _headlight_mat == null:
		_headlight_mat = _create_headlight_material(lighting_mode)
	else:
		_headlight_mat.emission_energy_multiplier = 3.8 if lighting_mode == "night" else (2.7 if lighting_mode == "sunset" else 1.25)

	if _taillight_mat == null:
		_taillight_mat = StandardMaterial3D.new()
		_taillight_mat.vertex_color_use_as_albedo = true
		_taillight_mat.albedo_color = Color.WHITE
		_taillight_mat.emission_enabled = true
		_taillight_mat.emission = Color("#FF1E2D")
		_taillight_mat.roughness = 0.25
	_taillight_mat.emission_energy_multiplier = 2.4 if lighting_mode != "day" else 1.2

	if _flame_mat == null:
		_flame_mat = StandardMaterial3D.new()
		_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flame_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flame_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_flame_mat.render_priority = 2
		_flame_mat.vertex_color_use_as_albedo = true
		_flame_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.88)

	if _contact_shadow_mat == null:
		_contact_shadow_mat = StandardMaterial3D.new()
		_contact_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_contact_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_contact_shadow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_contact_shadow_mat.render_priority = 0
		_contact_shadow_mat.albedo_texture = _get_contact_shadow_texture()
		_contact_shadow_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.62)

	if _paint_shader_mat == null:
		_paint_shader_mat = ShaderMaterial.new()
		_paint_shader_mat.shader = CAR_PAINT_SHADER
	if _wheel_shader_mat == null:
		_wheel_shader_mat = ShaderMaterial.new()
		_wheel_shader_mat.shader = CAR_WHEEL_SHADER
	_sync_stylized_shader_materials(cfg, lighting_mode)


func _sync_stylized_shader_materials(cfg: PresetTypes.PhysicsConfigData, lighting_mode: String) -> void:
	if _paint_shader_mat == null and _wheel_shader_mat == null:
		return
	if _lighting_helper == null:
		_lighting_helper = LightingPresets.new()
	var preset: LightingPresets.LightingPresetData = _lighting_helper.get_preset(lighting_mode)
	var sun_dir: Vector3 = preset.sun_offset.normalized()
	var sun_int: float = clampf(cfg.visual_sun_intensity, 0.35, 2.2) if cfg != null else 1.0
	var sun_energy: float = clampf(sun_int * preset.sun_energy_mult * 1.45, 0.35, 1.85)
	var amb_energy: float = clampf(preset.ambient_energy_scale * 2.1, 0.45, 1.15)
	var sky_col: Color = _lighting_helper.resolve_sky_color(lighting_mode, cfg)
	var ground_col: Color = preset.ground_bottom_color.lerp(preset.ground_horizon_color, 0.45)

	if _paint_shader_mat != null:
		_paint_shader_mat.set_shader_parameter("sun_dir", sun_dir)
		_paint_shader_mat.set_shader_parameter("sun_color", preset.sun_color)
		_paint_shader_mat.set_shader_parameter("sky_color", sky_col)
		_paint_shader_mat.set_shader_parameter("ground_color", ground_col)
		_paint_shader_mat.set_shader_parameter("sun_energy", sun_energy)
		_paint_shader_mat.set_shader_parameter("ambient_energy", amb_energy)
		var cc: float = clampf(cfg.visual_car_clearcoat, 0.0, 1.0) if cfg != null else 0.85
		var met: float = clampf(cfg.visual_car_metalness, 0.0, 1.0) if cfg != null else 0.25
		var rough: float = clampf(cfg.visual_car_roughness, 0.08, 0.95) if cfg != null else 0.26
		_paint_shader_mat.set_shader_parameter("clearcoat_strength", cc)
		_paint_shader_mat.set_shader_parameter("metallic_strength", met)
		_paint_shader_mat.set_shader_parameter("roughness_val", rough)

	if _wheel_shader_mat != null:
		_wheel_shader_mat.set_shader_parameter("sun_dir", sun_dir)
		_wheel_shader_mat.set_shader_parameter("sun_color", preset.sun_color)
		_wheel_shader_mat.set_shader_parameter("sky_color", sky_col)
		_wheel_shader_mat.set_shader_parameter("ground_color", ground_col)
		_wheel_shader_mat.set_shader_parameter("sun_energy", sun_energy)
		_wheel_shader_mat.set_shader_parameter("ambient_energy", amb_energy)


static func _create_wheel_shader_material(cfg: PresetTypes.PhysicsConfigData, lighting_mode: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = CAR_WHEEL_SHADER
	if _lighting_helper == null:
		_lighting_helper = LightingPresets.new()
	var preset: LightingPresets.LightingPresetData = _lighting_helper.get_preset(lighting_mode)
	mat.set_shader_parameter("sun_dir", preset.sun_offset.normalized())
	mat.set_shader_parameter("sun_color", preset.sun_color)
	mat.set_shader_parameter("sky_color", _lighting_helper.resolve_sky_color(lighting_mode, cfg))
	mat.set_shader_parameter("ground_color", preset.ground_bottom_color.lerp(preset.ground_horizon_color, 0.45))
	var sun_int: float = clampf(cfg.visual_sun_intensity, 0.35, 2.2) if cfg != null else 1.0
	mat.set_shader_parameter("sun_energy", clampf(sun_int * preset.sun_energy_mult * 1.45, 0.35, 1.85))
	mat.set_shader_parameter("ambient_energy", clampf(preset.ambient_energy_scale * 2.1, 0.45, 1.15))
	return mat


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


static func _create_hardware_material(
	cfg: PresetTypes.PhysicsConfigData,
	allow_clearcoat: bool = true
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.metallic = 0.38
	_configure_hardware_material(mat, cfg, allow_clearcoat)
	return mat


static func _configure_hardware_material(
	mat: StandardMaterial3D,
	cfg: PresetTypes.PhysicsConfigData,
	allow_clearcoat: bool = true
) -> void:
	var use_fast_gloss: bool = _is_gl_compatibility() or not allow_clearcoat
	var base_spec: float = clampf(0.55 + cfg.visual_reflection * 0.45, 0.35, 1.0) if cfg != null else 0.72
	if use_fast_gloss:
		mat.roughness = 0.19
		mat.metallic_specular = clampf(base_spec + 0.12, 0.42, 1.0)
		mat.clearcoat_enabled = false
		mat.clearcoat = 0.0
	else:
		mat.roughness = 0.24
		mat.metallic_specular = base_spec
		mat.clearcoat_enabled = true
		mat.clearcoat = 0.68
		mat.clearcoat_roughness = 0.22


static func _create_headlight_material(lighting_mode: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.emission_enabled = true
	mat.emission = Color("#FFF8DC")
	mat.emission_energy_multiplier = 3.8 if lighting_mode == "night" else (2.7 if lighting_mode == "sunset" else 1.25)
	mat.roughness = 0.22
	return mat


static func _create_tire_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#161920")
	mat.roughness = 0.86
	mat.metallic = 0.06
	return mat


static func _create_rim_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	mat.metallic = 0.72
	mat.roughness = 0.26
	return mat


static func _get_or_build_chassis_meshes(chassis_id: String) -> _ChassisMeshes:
	if _chassis_cache.has(chassis_id):
		return _chassis_cache[chassis_id] as _ChassisMeshes

	var buckets := EmergencyParts.ChassisBuckets.new()
	if EmergencyParts.is_emergency_chassis(chassis_id):
		EmergencyParts.build_emergency_chassis(chassis_id, buckets)
	else:
		_ensure_chassis_builders()
		var builder: Callable = _chassis_builders.get(chassis_id, _chassis_builders["apex-proto"])
		builder.call(buckets)

	# Compute top-down UVs for body paint BEFORE merging accent parts (which use ACCENT_UV).
	buckets.paint.apply_top_down_car_uvs(0, buckets.paint.verts.size())
	_append_part_accum(buckets.paint, buckets.accent)

	var cm := _ChassisMeshes.new()
	cm.paint_mesh = ArrayMesh.new()
	buckets.paint.commit_to_mesh(cm.paint_mesh, null)

	cm.hardware_mesh = ArrayMesh.new()
	buckets.hardware.commit_to_mesh(cm.hardware_mesh, null)

	if not buckets.sunroof.is_empty():
		cm.sunroof_mesh = ArrayMesh.new()
		buckets.sunroof.commit_to_mesh(cm.sunroof_mesh, null)

	_chassis_cache[chassis_id] = cm
	return cm


static func _append_part_accum(dst: EmergencyParts.PartAccum, src: EmergencyParts.PartAccum) -> void:
	if src == null or src.is_empty():
		return
	var offset: int = dst.verts.size()
	dst.verts.append_array(src.verts)
	dst.normals.append_array(src.normals)
	dst.uvs.append_array(src.uvs)
	dst.colors.append_array(src.colors)
	for idx in src.indices:
		dst.indices.append(offset + idx)


static func _add_sport_underbody_and_fenders(b: EmergencyParts.ChassisBuckets, body_width: float) -> void:
	var hw := b.hardware
	hw.add_box(Vector3(0.0, 0.125, 0.0), Vector3(0.58, 0.075, 1.32), EmergencyParts.COL_CHROME)
	hw.add_box(Vector3(0.0, 0.095, 0.62), Vector3(0.62, 0.035, 0.16), EmergencyParts.COL_DARK_TRIM)
	hw.add_box(Vector3(0.0, 0.11, -0.62), Vector3(0.56, 0.06, 0.14), EmergencyParts.COL_DARK_TRIM)

	var ex_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		ex_xf.origin = Vector3(side * 0.14, 0.11, -0.68)
		hw.add_cylinder(0.032, 0.032, 0.12, 8, EmergencyParts.COL_CHROME, ex_xf)

	# Sculpted arched wheel-flare fenders.
	var fender_pts := PackedVector2Array([
		Vector2(-0.18, -0.065),
		Vector2(-0.15, 0.02),
		Vector2(-0.08, 0.072),
		Vector2(0.0, 0.092),
		Vector2(0.08, 0.072),
		Vector2(0.15, 0.02),
		Vector2(0.18, -0.065),
		Vector2(0.13, -0.065),
		Vector2(0.08, 0.018),
		Vector2(0.0, 0.035),
		Vector2(-0.08, 0.018),
		Vector2(-0.13, -0.065),
	])
	var f_x: float = body_width * 0.5 + 0.005
	b.paint.add_extruded_zy_profile(fender_pts, 0.085, 0.012, Color.WHITE, Vector3(-f_x, 0.225, 0.41))
	b.paint.add_extruded_zy_profile(fender_pts, 0.085, 0.012, Color.WHITE, Vector3(f_x, 0.225, 0.41))
	b.paint.add_extruded_zy_profile(fender_pts, 0.090, 0.012, Color.WHITE, Vector3(-(f_x + 0.01), 0.24, -0.40))
	b.paint.add_extruded_zy_profile(fender_pts, 0.090, 0.012, Color.WHITE, Vector3(f_x + 0.01, 0.24, -0.40))


static func _add_sport_cabin(
	b: EmergencyParts.ChassisBuckets,
	cabin_pts: PackedVector2Array,
	cabin_w: float,
	roof_y: float,
	roof_z: float,
	roof_len: float,
	a_z: float,
	a_rot_x: float,
	c_z: float,
	c_rot_x: float,
	b_z: float
) -> void:
	b.hardware.add_extruded_zy_profile(cabin_pts, cabin_w, 0.020, EmergencyParts.COL_GLASS)

	var half_rl: float = roof_len * 0.52
	var roof_pts := PackedVector2Array([
		Vector2(-half_rl, -0.008),
		Vector2(0.0, 0.022),
		Vector2(half_rl, -0.008),
		Vector2(half_rl - 0.02, -0.022),
		Vector2(0.0, 0.002),
		Vector2(-half_rl + 0.02, -0.022),
	])
	b.paint.add_extruded_zy_profile(roof_pts, cabin_w + 0.018, 0.008, Color.WHITE, Vector3(0.0, roof_y + 0.008, roof_z))

	var pillar_side_x: float = cabin_w * 0.5 + 0.015
	for side in [-1.0, 1.0]:
		var a_xf := Transform3D(Basis(Vector3.RIGHT, a_rot_x), Vector3(side * pillar_side_x, 0.385, a_z))
		b.paint.add_box(Vector3.ZERO, Vector3(0.026, 0.23, 0.028), Color.WHITE, a_xf)
		var c_xf := Transform3D(Basis(Vector3.RIGHT, c_rot_x), Vector3(side * pillar_side_x, 0.385, c_z))
		b.paint.add_box(Vector3.ZERO, Vector3(0.026, 0.23, 0.028), Color.WHITE, c_xf)
		b.hardware.add_box(Vector3(side * (pillar_side_x + 0.004), 0.39, b_z), Vector3(0.024, 0.18, 0.026), EmergencyParts.COL_DARK_TRIM)

	b.sunroof.add_box(Vector3(0.0, roof_y + 0.013, roof_z), Vector3(cabin_w * 0.70, 0.016, roof_len * 0.68), EmergencyParts.COL_DARK_TRIM)
	b.sunroof.add_box(Vector3(0.0, roof_y + 0.017, roof_z), Vector3(cabin_w * 0.58, 0.020, roof_len * 0.56), EmergencyParts.COL_GLASS)


static func _build_twin_mill_parts(b: EmergencyParts.ChassisBuckets) -> void:
	_add_sport_underbody_and_fenders(b, 0.54)
	var body_pts := PackedVector2Array([
		Vector2(-0.65, 0.13),
		Vector2(0.66, 0.13),
		Vector2(0.68, 0.19),
		Vector2(0.66, 0.245),
		Vector2(0.42, 0.295),
		Vector2(0.08, 0.30),
		Vector2(-0.34, 0.298),
		Vector2(-0.61, 0.302),
		Vector2(-0.67, 0.24),
	])
	b.paint.add_extruded_zy_profile(body_pts, 0.54, 0.024, Color.WHITE)

	var cabin_pts := PackedVector2Array([
		Vector2(0.07, 0.27),
		Vector2(-0.04, 0.42),
		Vector2(-0.14, 0.495),
		Vector2(-0.26, 0.515),
		Vector2(-0.38, 0.475),
		Vector2(-0.51, 0.40),
		Vector2(-0.61, 0.27),
	])
	_add_sport_cabin(b, cabin_pts, 0.42, 0.505, -0.26, 0.26, -0.04, 0.74, -0.49, -0.74, -0.26)

	# Signature twin supercharger blowers & intake scoops on the hood.
	var scoop_xf := Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		b.hardware.add_box(Vector3(side * 0.145, 0.33, 0.34), Vector3(0.13, 0.13, 0.32), EmergencyParts.COL_CHROME)
		scoop_xf.origin = Vector3(side * 0.145, 0.38, 0.46)
		b.accent.add_cylinder(0.04, 0.05, 0.10, 10, Color.WHITE, scoop_xf, CarLiveryTexture.ACCENT_UV)


static func _build_apex_proto_parts(b: EmergencyParts.ChassisBuckets) -> void:
	_add_sport_underbody_and_fenders(b, 0.54)
	var body_pts := PackedVector2Array([
		Vector2(-0.65, 0.12),
		Vector2(0.66, 0.12),
		Vector2(0.69, 0.16),
		Vector2(0.67, 0.20),
		Vector2(0.44, 0.26),
		Vector2(0.20, 0.30),
		Vector2(-0.08, 0.32),
		Vector2(-0.48, 0.315),
		Vector2(-0.66, 0.27),
	])
	b.paint.add_extruded_zy_profile(body_pts, 0.54, 0.024, Color.WHITE)

	var cabin_pts := PackedVector2Array([
		Vector2(0.35, 0.27),
		Vector2(0.20, 0.42),
		Vector2(0.06, 0.485),
		Vector2(-0.10, 0.51),
		Vector2(-0.26, 0.475),
		Vector2(-0.44, 0.41),
		Vector2(-0.57, 0.28),
	])
	_add_sport_cabin(b, cabin_pts, 0.40, 0.495, -0.10, 0.34, 0.20, 0.65, -0.41, -0.68, -0.10)

	# Signature dorsal shark fin + rear prototype race wing.
	b.accent.add_box(Vector3(0.0, 0.42, -0.44), Vector3(0.03, 0.13, 0.26), Color.WHITE, Transform3D.IDENTITY, CarLiveryTexture.ACCENT_UV)
	var wing_xf := Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0.0, 0.41, -0.60))
	b.hardware.add_box(Vector3.ZERO, Vector3(0.62, 0.032, 0.15), EmergencyParts.COL_DARK_TRIM, wing_xf)
	for side in [-1.0, 1.0]:
		b.hardware.add_box(Vector3(side * 0.24, 0.33, -0.58), Vector3(0.03, 0.14, 0.08), EmergencyParts.COL_CHROME)


static func _build_baja_gt_parts(b: EmergencyParts.ChassisBuckets) -> void:
	_add_sport_underbody_and_fenders(b, 0.58)
	var body_pts := PackedVector2Array([
		Vector2(-0.63, 0.13),
		Vector2(0.64, 0.13),
		Vector2(0.67, 0.19),
		Vector2(0.64, 0.265),
		Vector2(0.38, 0.312),
		Vector2(0.12, 0.32),
		Vector2(-0.26, 0.335),
		Vector2(-0.56, 0.325),
		Vector2(-0.64, 0.265),
	])
	b.paint.add_extruded_zy_profile(body_pts, 0.58, 0.025, Color.WHITE)

	var cabin_pts := PackedVector2Array([
		Vector2(0.35, 0.29),
		Vector2(0.23, 0.45),
		Vector2(0.12, 0.525),
		Vector2(-0.08, 0.545),
		Vector2(-0.28, 0.525),
		Vector2(-0.43, 0.45),
		Vector2(-0.55, 0.31),
	])
	_add_sport_cabin(b, cabin_pts, 0.46, 0.535, -0.08, 0.42, 0.23, 0.72, -0.41, -0.78, -0.08)

	# GT roof scoop + wide rear wing & endplates.
	var wing_xf := Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0.0, 0.53, -0.58))
	b.accent.add_box(Vector3.ZERO, Vector3(0.66, 0.038, 0.17), Color.WHITE, wing_xf, CarLiveryTexture.ACCENT_UV)
	b.hardware.add_box(Vector3(0.0, 0.562, -0.24), Vector3(0.16, 0.052, 0.13), EmergencyParts.COL_DARK_TRIM)
	for side in [-1.0, 1.0]:
		b.hardware.add_box(Vector3(side * 0.22, 0.42, -0.56), Vector3(0.035, 0.18, 0.07), EmergencyParts.COL_DARK_TRIM)
		b.paint.add_box(Vector3(side * 0.33, 0.52, -0.58), Vector3(0.028, 0.13, 0.19), Color.WHITE)


static func _get_wheel_mesh() -> ArrayMesh:
	if _wheel_mesh != null:
		return _wheel_mesh

	# Single-surface low-poly wheel (10 radial segments, 1 draw call):
	# UV.x = 0.0 marks matte rubber tire; UV.x = 1.0 marks metallic colored rim & spokes.
	var acc := EmergencyParts.PartAccum.new()
	var tire_xf := Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3.ZERO)
	acc.add_cylinder(0.165, 0.165, 0.125, 10, Color.WHITE, tire_xf, Vector2(0.0, 0.0))
	acc.add_cylinder(0.11, 0.11, 0.132, 10, Color.WHITE, tire_xf, Vector2(1.0, 0.0))
	acc.add_box(Vector3(0.008, 0.0, 0.0), Vector3(0.138, 0.19, 0.028), Color(0.85, 0.85, 0.85, 1.0), Transform3D.IDENTITY, Vector2(1.0, 0.0))
	acc.add_box(Vector3(0.008, 0.0, 0.0), Vector3(0.138, 0.028, 0.19), Color(0.85, 0.85, 0.85, 1.0), Transform3D.IDENTITY, Vector2(1.0, 0.0))

	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	_wheel_mesh = mesh
	return _wheel_mesh


static func _get_unit_box_mesh() -> ArrayMesh:
	if _unit_box_mesh != null:
		return _unit_box_mesh
	var acc := EmergencyParts.PartAccum.new()
	acc.add_box(Vector3.ZERO, Vector3.ONE, Color.WHITE)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	_unit_box_mesh = mesh
	return _unit_box_mesh


static func _get_shadow_proxy_mesh() -> ArrayMesh:
	if _shadow_proxy_mesh != null:
		return _shadow_proxy_mesh
	var acc := EmergencyParts.PartAccum.new()
	acc.add_box(Vector3.ZERO, Vector3(0.62, 0.40, 1.32), Color.WHITE)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	_shadow_proxy_mesh = mesh
	return _shadow_proxy_mesh


static func _get_flame_mesh() -> ArrayMesh:
	if _flame_mesh != null:
		return _flame_mesh
	var acc := EmergencyParts.PartAccum.new()
	var cone_xf := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO)
	for side in [-1.0, 1.0]:
		cone_xf.origin = Vector3(side * 0.14, 0.0, -0.19)
		acc.add_cylinder(0.005, 0.06, 0.38, 8, Color(0.22, 0.74, 0.97, 0.85), cone_xf)
		cone_xf.origin = Vector3(side * 0.14, 0.0, -0.12)
		acc.add_cylinder(0.005, 0.032, 0.24, 8, Color(1.0, 0.98, 0.92, 0.95), cone_xf)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	_flame_mesh = mesh
	return _flame_mesh


static func _get_shadow_disc_mesh() -> ArrayMesh:
	if _shadow_disc_mesh != null:
		return _shadow_disc_mesh
	var acc := EmergencyParts.PartAccum.new()
	var hx: float = 0.475
	var hz: float = 0.825
	var i0: int = acc.push_vertex(Vector3(-hx, 0.0, -hz), Vector3.UP, Vector2(0.0, 1.0), Color.WHITE)
	var i1: int = acc.push_vertex(Vector3(hx, 0.0, -hz), Vector3.UP, Vector2(1.0, 1.0), Color.WHITE)
	var i2: int = acc.push_vertex(Vector3(hx, 0.0, hz), Vector3.UP, Vector2(1.0, 0.0), Color.WHITE)
	var i3: int = acc.push_vertex(Vector3(-hx, 0.0, hz), Vector3.UP, Vector2(0.0, 0.0), Color.WHITE)
	acc.indices.append(i0)
	acc.indices.append(i1)
	acc.indices.append(i2)
	acc.indices.append(i0)
	acc.indices.append(i2)
	acc.indices.append(i3)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	_shadow_disc_mesh = mesh
	return _shadow_disc_mesh


static func _get_contact_shadow_texture() -> ImageTexture:
	if _contact_shadow_tex != null:
		return _contact_shadow_tex
	const S: int = 64
	var bytes := PackedByteArray()
	bytes.resize(S * S * 4)
	for y in range(S):
		var ny: float = (float(y) + 0.5) / float(S) * 2.0 - 1.0
		for x in range(S):
			var nx: float = (float(x) + 0.5) / float(S) * 2.0 - 1.0
			var d: float = sqrt(nx * nx + ny * ny)
			var a: float = clampf(1.0 - smoothstep(0.18, 0.95, d), 0.0, 1.0) * 0.65
			var idx: int = (y * S + x) * 4
			bytes[idx] = 15
			bytes[idx + 1] = 23
			bytes[idx + 2] = 42
			bytes[idx + 3] = int(a * 255.0)
	var img := Image.create_from_data(S, S, false, Image.FORMAT_RGBA8, bytes)
	_contact_shadow_tex = ImageTexture.create_from_image(img)
	return _contact_shadow_tex

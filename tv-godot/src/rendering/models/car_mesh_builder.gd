class_name CarMeshBuilder extends Node3D
## Unified single-pass diecast car pack renderer.
## Renders all 7 chassis silhouettes (paint + accent + trim + chrome + glass + sunroof +
## headlights + taillights) in 1 MultiMesh draw call per unique chassis via car_paint.gdshader,
## all 4*N wheels with 4 rim styles in 1 draw call via car_wheel.gdshader, and all emergency
## lightbars in 1 GPU-strobed draw call via car_lightbar.gdshader.

const GLOBAL_CAR_AABB: AABB = AABB(Vector3(-8000.0, -500.0, -8000.0), Vector3(16000.0, 2000.0, 16000.0))

const WHEEL_HALF_TRACK_X: float = 0.31
const WHEEL_FRONT_Z: float = 0.41
const WHEEL_REAR_Z: float = -0.40

const GLB_DEFAULT_VISUAL_SCALE: float = 1.18
const GLB_VISUAL_SCALE_OVERRIDES: Dictionary = {
	"apollo-gt": 1.24,
	"apollo-police": 1.24,
	"challenger-srt": 1.24,
	"gallo-99": 1.18,
	"gallo-police": 1.18,
	"phoenix-71": 1.16,
	"phoenix-police": 1.16,
	"saba-v12": 1.18,
	"saba-police": 1.18,
}

const CAR_PAINT_SHADER: Shader = CarMaterials.CAR_PAINT_SHADER
const CAR_WHEEL_SHADER: Shader = CarMaterials.CAR_WHEEL_SHADER
const CAR_LIGHTBAR_SHADER: Shader = CarMaterials.CAR_LIGHTBAR_SHADER

const HIDDEN_WHEEL: int = 1
const HIDDEN_FLAME: int = 2
const HIDDEN_CONTACT: int = 4
const HIDDEN_PROXY: int = 8
const HIDDEN_BODY: int = 16
const HIDDEN_HEADLIGHT: int = 32
const HIDDEN_ALL: int = 63
const INV_TAU: float = 1.0 / TAU


class _ChassisBatch extends RefCounted:
	var chassis: String = ""
	var multimesh_inst: MultiMeshInstance3D = null
	var racer_indices: PackedInt32Array = PackedInt32Array()
	var paint_mat: ShaderMaterial = null
	var baked_albedo_tex: Texture2D = null
	var baked_strobe_tex: Texture2D = null
	var wheel_multimesh_inst: MultiMeshInstance3D = null
	var wheel_mat: ShaderMaterial = null
	var wheel_albedo_tex: Texture2D = null


var _chassis_batches: Array[_ChassisBatch] = []
var _wheels_mm: MultiMeshInstance3D = null
var _flames_mm: MultiMeshInstance3D = null
var _contact_shadows_mm: MultiMeshInstance3D = null
var _headlight_cones_mm: MultiMeshInstance3D = null
var _shadow_proxy_mm: MultiMeshInstance3D = null
var _lightbar_rig: EmergencyParts.LightbarRig = null

var _paint_shader_mat: ShaderMaterial = null
var _wheel_shader_mat: ShaderMaterial = null
var _lightbar_shader_mat: ShaderMaterial = null
var _flame_mat: ShaderMaterial = null
var _light_pool_mat: ShaderMaterial = null
var _contact_shadow_mat: StandardMaterial3D = null

var _quality_profile: RenderQualityProfile = null
var _last_visuals: SceneTypes.VisualsConfigData = null
var _last_lighting_mode: String = "day"
var _last_visual_time: float = -1.0
var _last_siren_lights_enabled: int = -1
var _car_scale: float = 1.0

var _racer_count: int = 0
var _racer_chassis: PackedStringArray = PackedStringArray()
var _racer_is_monster: PackedByteArray = PackedByteArray()
var _racer_paint_lin: PackedColorArray = PackedColorArray()
var _racer_braking: PackedByteArray = PackedByteArray()
var _racer_braking_dirty: PackedByteArray = PackedByteArray()

## Pre-allocated frame state & scratch buffers (zero allocations in update_pack).
var _car_xforms: Array[Transform3D] = []
var _body_xforms: Array[Transform3D] = []
var _visible_flags: PackedByteArray = PackedByteArray()
var _grounded_flags: PackedByteArray = PackedByteArray()
var _slot_hidden: PackedByteArray = PackedByteArray()
var _racer_style_r: PackedFloat32Array = PackedFloat32Array()
var _racer_wheel_batch_idx: PackedInt32Array = PackedInt32Array()
var _racer_wheel_slot: PackedInt32Array = PackedInt32Array()
var _racer_hl_y_offset: PackedFloat32Array = PackedFloat32Array()
var _racer_wheel_f_scale: PackedFloat32Array = PackedFloat32Array()
var _racer_wheel_r_scale: PackedFloat32Array = PackedFloat32Array()
var _racer_wheel_f_x: PackedFloat32Array = PackedFloat32Array()
var _racer_wheel_r_x: PackedFloat32Array = PackedFloat32Array()
var _racer_wheel_f_y: PackedFloat32Array = PackedFloat32Array()
var _racer_wheel_r_y: PackedFloat32Array = PackedFloat32Array()
var _racer_body_y_offset: PackedFloat32Array = PackedFloat32Array()
var _racer_body_pitch_offset: PackedFloat32Array = PackedFloat32Array()
var _racer_visual_scale: PackedFloat32Array = PackedFloat32Array()
var _susp_offsets: PackedFloat32Array = PackedFloat32Array()
var _susp_pitch: PackedFloat32Array = PackedFloat32Array()
var _susp_roll: PackedFloat32Array = PackedFloat32Array()
var _wheel_spins: PackedFloat32Array = PackedFloat32Array()
var _last_wheel_spins: PackedFloat32Array = PackedFloat32Array()

var _hidden_xf: Transform3D = Transform3D(Basis.from_scale(Vector3(0.0001, 0.0001, 0.0001)), Vector3(0.0, -500.0, 0.0))
var _scratch_basis_curr: Basis = Basis.IDENTITY
var _scratch_basis_prev: Basis = Basis.IDENTITY
var _scratch_steer_basis: Basis = Basis.IDENTITY
var _scratch_susp_basis: Basis = Basis.IDENTITY
var _scratch_quat_curr: Quaternion = Quaternion.IDENTITY
var _scratch_quat_prev: Quaternion = Quaternion.IDENTITY
var _scratch_quat_interp: Quaternion = Quaternion.IDENTITY
var _scratch_car_xf: Transform3D = Transform3D.IDENTITY
var _scratch_body_xf: Transform3D = Transform3D.IDENTITY
var _scratch_sub_xf: Transform3D = Transform3D.IDENTITY


func _init() -> void:
	name = "CarMeshBuilder"


func get_wheels_multimesh_instance() -> MultiMeshInstance3D:
	return _wheels_mm


func get_paint_batch_count() -> int:
	return _chassis_batches.size()


func get_lightbar_rig() -> EmergencyParts.LightbarRig:
	return _lightbar_rig


static func get_supported_chassis() -> PackedStringArray:
	var cat := SceneCatalogLoader.load_catalog()
	return cat.get_chassis_ids() if cat != null else PackedStringArray()


const TINT_LUT_HEX: Array[String] = [
	"#0F1B2E",
	"#0C3B78",
	"#5E1324",
	"#0D4F43",
	"#7C4A0B",
	"#3B1C6E",
	"#A8C4DC",
	"#242933",
]


static func nearest_tint_bucket(tint_hex: String) -> int:
	var col := Color.from_string(tint_hex.strip_edges(), Color("#0F1B2E"))
	var best_idx := 0
	var best_dist := 1e9
	for i in range(TINT_LUT_HEX.size()):
		var ref := Color.from_string(TINT_LUT_HEX[i], Color("#0F1B2E"))
		var dr := col.r - ref.r
		var dg := col.g - ref.g
		var db := col.b - ref.b
		var dist := dr * dr + dg * dg + db * db
		if dist < best_dist:
			best_dist = dist
			best_idx = i
	return best_idx


static func pack_instance_flags(livery_index: int, has_sunroof: bool, tint_bucket: int = 0) -> float:
	var lid: int = clampi(livery_index, 0, 7)
	var tb: int = clampi(tint_bucket, 0, 7)
	var packed_flags: int = lid + (8 if has_sunroof else 0) + (tb * 16)
	return float(packed_flags) / 256.0


func set_exact_window_tint(
	enabled: bool,
	tint_color: Color = CarMaterials.DEFAULT_GLASS_TINT_COLOR
) -> void:
	CarMaterials.set_exact_window_tint(_paint_shader_mat, enabled, tint_color)


static func _scale_basis_local(b: Basis, s: Vector3) -> Basis:
	return Basis(b.x * s.x, b.y * s.y, b.z * s.z)


static func _scale_flipped_basis_local(b: Basis, s: float) -> Basis:
	return Basis(-b.x * s, b.y * s, -b.z * s)


static func resolve_chassis_visual_scale(chassis_id: String) -> float:
	if GLB_VISUAL_SCALE_OVERRIDES.has(chassis_id):
		return float(GLB_VISUAL_SCALE_OVERRIDES[chassis_id])
	if CarChassisCatalog.GLB_CHASSIS_PATHS.has(chassis_id):
		return GLB_DEFAULT_VISUAL_SCALE
	return 1.0


static func resolve_wheel_profile(chassis_id: String, wheel_size: String = "stock") -> Dictionary:
	var is_monster: bool = chassis_id == "monster-truck"
	var is_viviva: bool = chassis_id == "viviva-auto"
	var ws: String = wheel_size.strip_edges()
	if ws.is_empty():
		ws = "stock"

	if ws == "equal":
		if is_monster:
			return {
				"f_scale": 1.42, "r_scale": 1.42,
				"f_x": 0.435, "r_x": 0.435,
				"f_y": 0.2343, "r_y": 0.2343,
				"body_y": 0.0, "body_pitch": 0.0,
			}
		return {
			"f_scale": 1.04, "r_scale": 1.04,
			"f_x": 0.318, "r_x": 0.322 if is_viviva else 0.318,
			"f_y": 0.1716, "r_y": 0.1716,
			"body_y": 0.014 if is_viviva else 0.0,
			"body_pitch": -0.024 if is_viviva else 0.0,
		}

	if ws == "staggered" or (ws == "stock" and is_viviva):
		if is_monster:
			return {
				"f_scale": 1.18, "r_scale": 1.54,
				"f_x": 0.375, "r_x": 0.468,
				"f_y": 0.1947, "r_y": 0.2541,
				"body_y": 0.0, "body_pitch": 0.036,
			}
		if is_viviva:
			return {
				"f_scale": 0.90, "r_scale": 1.24,
				"f_x": 0.305, "r_x": 0.340,
				"f_y": 0.1485, "r_y": 0.2046,
				"body_y": 0.0, "body_pitch": 0.0,
			}
		return {
			"f_scale": 0.90, "r_scale": 1.22,
			"f_x": 0.304, "r_x": 0.345,
			"f_y": 0.1485, "r_y": 0.2013,
			"body_y": 0.022, "body_pitch": 0.040,
		}

	if ws == "oversized":
		if is_monster:
			return {
				"f_scale": 1.48, "r_scale": 1.58,
				"f_x": 0.455, "r_x": 0.480,
				"f_y": 0.2442, "r_y": 0.2607,
				"body_y": 0.025, "body_pitch": 0.0,
			}
		if is_viviva:
			return {
				"f_scale": 1.22, "r_scale": 1.32,
				"f_x": 0.346, "r_x": 0.358,
				"f_y": 0.2013, "r_y": 0.2178,
				"body_y": 0.042, "body_pitch": 0.0,
			}
		return {
			"f_scale": 1.24, "r_scale": 1.30,
			"f_x": 0.352, "r_x": 0.360,
			"f_y": 0.2046, "r_y": 0.2145,
			"body_y": 0.055, "body_pitch": 0.0,
		}

	# Stock wheel tuck profiles for imported .glb chassis.
	if ws == "stock":
		if chassis_id == "apollo-gt":
			return {
				"f_scale": 0.72, "r_scale": 0.74,
				"f_x": 0.268, "r_x": 0.272,
				"f_y": 0.119, "r_y": 0.122,
				"body_y": 0.0, "body_pitch": 0.0,
			}
		if chassis_id == "apollo-police":
			return {
				"f_scale": 0.59, "r_scale": 0.59,
				"f_x": 0.285, "r_x": 0.285,
				"f_y": 0.098, "r_y": 0.098,
				"body_y": -0.016, "body_pitch": 0.0,
			}
		if chassis_id == "phoenix-71":
			return {
				"f_scale": 0.74, "r_scale": 0.76,
				"f_x": 0.262, "r_x": 0.266,
				"f_y": 0.122, "r_y": 0.125,
				"body_y": 0.0, "body_pitch": 0.0,
			}
		if chassis_id == "phoenix-police":
			return {
				"f_scale": 0.60, "r_scale": 0.60,
				"f_x": 0.266, "r_x": 0.266,
				"f_y": 0.100, "r_y": 0.100,
				"body_y": -0.016, "body_pitch": 0.0,
			}
		if chassis_id == "saba-v12":
			return {
				"f_scale": 0.72, "r_scale": 0.78,
				"f_x": 0.242, "r_x": 0.252,
				"f_y": 0.119, "r_y": 0.129,
				"body_y": 0.0, "body_pitch": 0.0,
			}
		if chassis_id == "saba-police":
			return {
				"f_scale": 0.61, "r_scale": 0.69,
				"f_x": 0.241, "r_x": 0.249,
				"f_y": 0.101, "r_y": 0.113,
				"body_y": -0.016, "body_pitch": 0.0,
			}
		if chassis_id == "gallo-99":
			return {
				"f_scale": 0.66, "r_scale": 0.68,
				"f_x": 0.236, "r_x": 0.240,
				"f_y": 0.109, "r_y": 0.112,
				"body_y": 0.0, "body_pitch": 0.0,
			}
		if chassis_id == "gallo-police":
			return {
				"f_scale": 0.62, "r_scale": 0.62,
				"f_x": 0.240, "r_x": 0.240,
				"f_y": 0.102, "r_y": 0.102,
				"body_y": -0.016, "body_pitch": 0.0,
			}
		if chassis_id == "challenger-srt":
			return {
				"f_scale": 0.64, "r_scale": 0.66,
				"f_x": 0.228, "r_x": 0.232,
				"f_y": 0.106, "r_y": 0.109,
				"body_y": 0.0, "body_pitch": 0.0,
			}

	# Stock default for monster-truck and standard chassis (preserves exact legacy proportions).
	var w_mult: float = 1.38 if is_monster else 1.0
	var f_s: float = 1.0 * w_mult
	var r_s: float = 1.08 * w_mult
	return {
		"f_scale": f_s, "r_scale": r_s,
		"f_x": WHEEL_HALF_TRACK_X * f_s, "r_x": WHEEL_HALF_TRACK_X * r_s,
		"f_y": 0.225 if is_monster else 0.165,
		"r_y": 0.235 if is_monster else 0.180,
		"body_y": 0.0, "body_pitch": 0.0,
	}


func setup_pack(
	racers: Array,
	visuals: SceneTypes.VisualsConfigData = null,
	lighting_mode: String = "day",
	car_width_meters: float = TrackGeometry.BASE_CAR_WIDTH_M
) -> void:
	teardown()
	_last_visuals = visuals
	_last_lighting_mode = lighting_mode
	_car_scale = TrackGeometry.car_scale_for_width(car_width_meters)
	_racer_count = racers.size()
	if _racer_count <= 0:
		return

	_ensure_shared_materials(visuals, lighting_mode)
	_allocate_frame_buffers(_racer_count)

	var cat := SceneCatalogLoader.load_catalog()
	var chassis_groups: Dictionary = {}

	for i in range(_racer_count):
		var r := racers[i] as SimTypes.RacerStateData
		var custom: SimTypes.CarCustomizationData = r.customization if (r != null and r.customization != null) else CarPresets.default_player_car()
		var cid: String = custom.chassis if (cat != null and cat.has_chassis(custom.chassis)) else "apex-proto"
		_racer_chassis[i] = cid
		_racer_is_monster[i] = 1 if cid == "monster-truck" else 0
		var wp: Dictionary = resolve_wheel_profile(cid, custom.wheel_size)
		_racer_wheel_f_scale[i] = float(wp["f_scale"])
		_racer_wheel_r_scale[i] = float(wp["r_scale"])
		_racer_wheel_f_x[i] = float(wp["f_x"])
		_racer_wheel_r_x[i] = float(wp["r_x"])
		_racer_wheel_f_y[i] = float(wp["f_y"])
		_racer_wheel_r_y[i] = float(wp["r_y"])
		_racer_body_y_offset[i] = float(wp["body_y"])
		_racer_body_pitch_offset[i] = float(wp["body_pitch"])
		_racer_visual_scale[i] = resolve_chassis_visual_scale(cid)
		var hl_pair: Array = EmergencyParts.get_headlight_offsets(cid)
		_racer_hl_y_offset[i] = ((hl_pair[0] as Vector3).y - 0.20) if not hl_pair.is_empty() else 0.0
		var paint_lin: Color = Color.from_string(custom.paint_hex, Color("#E87A3E")).srgb_to_linear()
		_racer_paint_lin[i] = Color(paint_lin.r, paint_lin.g, paint_lin.b, 0.0)
		_racer_braking[i] = 0
		_racer_braking_dirty[i] = 0

		if not chassis_groups.has(cid):
			chassis_groups[cid] = PackedInt32Array()
		var c_arr: PackedInt32Array = chassis_groups[cid]
		c_arr.append(i)
		chassis_groups[cid] = c_arr

	CarMaterials.set_exact_window_tint(_paint_shader_mat, false)

	# 1. Unified single-pass chassis batches: ONE MultiMeshInstance3D per unique chassis
	# (paint + livery + accent + dark trim + chrome + glass + sunroof + headlights + taillights,
	# or per-chassis baked albedo + integrated emergency strobe mask for specialty models).
	var allow_cc: bool = _quality_profile == null or _quality_profile.clearcoat_enabled
	var ultra_pol: bool = _quality_profile != null and _quality_profile.rich_shading_enabled and _quality_profile.env_detail_level >= 3
	for cid in chassis_groups.keys():
		var c_indices: PackedInt32Array = chassis_groups[cid]
		var meshes := CarChassisCatalog.get_or_build_chassis_meshes(str(cid))
		var is_baked: bool = meshes.baked_albedo_tex != null or meshes.has_integrated_strobes
		var batch_mat: ShaderMaterial = null
		if is_baked:
			batch_mat = ShaderMaterial.new()
			batch_mat.shader = _paint_shader_mat.shader
			CarMaterials.bind_shared_textures(batch_mat, null)
			CarMaterials.bind_baked_textures(batch_mat, meshes.baked_albedo_tex, meshes.baked_strobe_tex)
			CarMaterials.sync_stylized_shader_materials(batch_mat, null, _last_visuals, _last_lighting_mode, null, allow_cc, ultra_pol)

		var body_mm_inst := _create_pack_multimesh(
			"CarBody_%s" % cid,
			meshes.paint_mesh,
			batch_mat if is_baked else _paint_shader_mat,
			c_indices.size(),
			true,
			true,
			false
		)
		var b_mm := body_mm_inst.multimesh
		for k in range(c_indices.size()):
			var r_idx: int = c_indices[k]
			var r := racers[r_idx] as SimTypes.RacerStateData
			var custom: SimTypes.CarCustomizationData = r.customization if (r != null and r.customization != null) else CarPresets.default_player_car()
			if is_baked:
				_racer_paint_lin[r_idx] = Color(1.0, 1.0, 1.0, 0.0)
				b_mm.set_instance_color(k, Color(1.0, 1.0, 1.0, 0.0))
				var s_phase: float = EmergencyParts.compute_strobe_phase_norm(r_idx)
				var s_on: float = 1.0 if EmergencyParts.LIGHTBAR_SPECS.has(custom.lightbar) else 0.0
				var s_dbl: float = 1.0 if custom.lightbar == "amber-hazard" else 0.0
				b_mm.set_instance_custom_data(k, Color(s_phase, s_on, s_dbl, 0.0))
			else:
				var paint_col: Color = _racer_paint_lin[r_idx]
				var accent_lin: Color = Color.from_string(custom.accent_hex, Color("#35AEE0")).srgb_to_linear()
				var lid: int = int(CarMaterials.LIVERY_SHADER_INDEX.get(custom.livery, 0))
				var default_tint := cat.defaults.window_tint_hex if cat != null else SceneCatalogLoader.DEFAULT_WINDOW_TINT_HEX
				var tint_bucket: int = nearest_tint_bucket(default_tint)
				var packed_alpha: float = pack_instance_flags(lid, false, tint_bucket)
				b_mm.set_instance_color(k, paint_col)
				b_mm.set_instance_custom_data(k, Color(accent_lin.r, accent_lin.g, accent_lin.b, packed_alpha))
		add_child(body_mm_inst)

		var cb := _ChassisBatch.new()
		cb.chassis = str(cid)
		cb.multimesh_inst = body_mm_inst
		cb.racer_indices = c_indices
		cb.paint_mat = batch_mat
		cb.baked_albedo_tex = meshes.baked_albedo_tex
		cb.baked_strobe_tex = meshes.baked_strobe_tex
		var batch_index: int = _chassis_batches.size()

		if meshes.wheel_mesh != null:
			var batch_w_mat := ShaderMaterial.new()
			batch_w_mat.shader = _wheel_shader_mat.shader
			CarMaterials.bind_shared_textures(null, batch_w_mat)
			CarMaterials.bind_baked_wheel_texture(batch_w_mat, meshes.wheel_albedo_tex)
			CarMaterials.sync_stylized_shader_materials(null, batch_w_mat, _last_visuals, _last_lighting_mode, null, allow_cc, ultra_pol)
			var w_mm_inst := _create_pack_multimesh(
				"CarWheels_%s" % cid,
				meshes.wheel_mesh,
				batch_w_mat,
				c_indices.size() * 4,
				true,
				true,
				true
			)
			for k in range(c_indices.size()):
				var r_idx: int = c_indices[k]
				_racer_wheel_batch_idx[r_idx] = batch_index
				_racer_wheel_slot[r_idx] = k
				for w in range(4):
					var side_flag: float = 1.0 if ((w & 1) == 1) else 0.0
					w_mm_inst.multimesh.set_instance_color(k * 4 + w, Color.WHITE)
					w_mm_inst.multimesh.set_instance_custom_data(k * 4 + w, Color(0.0, 0.0, side_flag, 0.0))
			cb.wheel_multimesh_inst = w_mm_inst
			cb.wheel_mat = batch_w_mat
			cb.wheel_albedo_tex = meshes.wheel_albedo_tex

		_chassis_batches.append(cb)

	# 2. Single-surface MultiMeshInstance3D for ALL 4 * N wheels (5 rim styles in 1 draw call!).
	var wheel_mesh := CarChassisCatalog.get_wheel_mesh()
	_wheels_mm = _create_pack_multimesh("PackWheels", wheel_mesh, _wheel_shader_mat, _racer_count * 4, true, true)
	for i in range(_racer_count):
		var r := racers[i] as SimTypes.RacerStateData
		var wheel_id: String = r.customization.wheels if (r != null and r.customization != null) else "chrome-5spoke"
		var rim_col: Color = (CarMaterials.RIM_COLOR_MAP.get(wheel_id, CarMaterials.RIM_COLOR_MAP["chrome-5spoke"]) as Color).srgb_to_linear()
		var style_id: int = int(CarMaterials.WHEEL_STYLE_INDEX.get(wheel_id, 0))
		var style_r: float = float(style_id) / 8.0
		_racer_style_r[i] = style_r
		for w in range(4):
			var side_flag: float = 1.0 if ((w & 1) == 1) else 0.0
			_wheels_mm.multimesh.set_instance_color(i * 4 + w, rim_col)
			_wheels_mm.multimesh.set_instance_custom_data(i * 4 + w, Color(style_r, 0.0, side_flag, 0.0))

	# 3. Pack-wide additive exhaust flames, alpha contact shadows, and 1-draw-call shadow proxy.
	_flames_mm = _create_pack_multimesh("PackExhaustFlames", CarChassisCatalog.get_flame_mesh(), _flame_mat, _racer_count, false, true)
	for i in range(_racer_count):
		_flames_mm.multimesh.set_instance_custom_data(i, Color(float(i) / 32.0, 0.0, 0.0, 0.0))
	_contact_shadows_mm = _create_pack_multimesh("PackContactShadows", CarChassisCatalog.get_shadow_disc_mesh(), _contact_shadow_mat, _racer_count, false)
	_headlight_cones_mm = _create_pack_multimesh("PackHeadlightCones", CarChassisCatalog.get_headlight_beam_mesh(), _light_pool_mat, _racer_count, true)
	for i in range(_racer_count):
		_headlight_cones_mm.multimesh.set_instance_color(i, Color.WHITE)
	_headlight_cones_mm.visible = false

	_shadow_proxy_mm = _create_pack_multimesh("PackShadowProxy", CarChassisCatalog.get_shadow_proxy_mesh(), null, _racer_count, false)
	_shadow_proxy_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_shadow_proxy_mm.visible = false

	# 4. Collapsed 1-draw-call GPU-strobed emergency lightbars rig (zero OmniLight3Ds).
	_lightbar_rig = EmergencyParts.LightbarRig.new()
	_lightbar_rig.name = "EmergencyLightbarRig"
	add_child(_lightbar_rig)
	_lightbar_rig.setup(racers, _lightbar_shader_mat)

	apply_quality_profile(_quality_profile)
	update_pack(racers, 0.0, 0.0, PackedFloat32Array(), 1.0, lighting_mode, true)


func apply_quality_profile(profile: RenderQualityProfile) -> void:
	_quality_profile = profile
	var allow_cc: bool = profile == null or profile.clearcoat_enabled
	var allow_shadows: bool = profile != null and profile.shadows_enabled
	var use_pbr: bool = profile != null and profile.pbr_cars_enabled
	var ultra_pol: bool = profile != null and profile.rich_shading_enabled and profile.env_detail_level >= 3
	CarMaterials.set_pbr_car_mode(_paint_shader_mat, _wheel_shader_mat, use_pbr)
	CarMaterials.sync_stylized_shader_materials(
		_paint_shader_mat,
		_wheel_shader_mat,
		_last_visuals,
		_last_lighting_mode,
		_lightbar_shader_mat,
		allow_cc,
		ultra_pol
	)
	_apply_batch_paint_shader_mode(use_pbr, allow_cc, ultra_pol)
	var body_cast: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if (allow_shadows and use_pbr)
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	var wheel_cast: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if (allow_shadows and use_pbr and profile != null and profile.env_detail_level >= 3)
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	for cb in _chassis_batches:
		if cb.multimesh_inst != null:
			cb.multimesh_inst.cast_shadow = body_cast
		if cb.wheel_multimesh_inst != null:
			cb.wheel_multimesh_inst.cast_shadow = wheel_cast
	if _wheels_mm != null:
		_wheels_mm.cast_shadow = wheel_cast
	if _shadow_proxy_mm != null:
		_shadow_proxy_mm.visible = allow_shadows and not use_pbr


func apply_visuals(visuals: SceneTypes.VisualsConfigData, lighting_mode: String = "day") -> void:
	_last_visuals = visuals
	_last_lighting_mode = lighting_mode
	var allow_cc: bool = _quality_profile == null or _quality_profile.clearcoat_enabled
	var ultra_pol: bool = _quality_profile != null and _quality_profile.rich_shading_enabled and _quality_profile.env_detail_level >= 3
	CarMaterials.sync_stylized_shader_materials(
		_paint_shader_mat,
		_wheel_shader_mat,
		visuals,
		lighting_mode,
		_lightbar_shader_mat,
		allow_cc,
		ultra_pol
	)
	_sync_batch_paint_materials(visuals, lighting_mode, allow_cc, ultra_pol)


func _apply_batch_paint_shader_mode(use_pbr: bool, allow_cc: bool, ultra_pol: bool) -> void:
	for cb in _chassis_batches:
		if cb.paint_mat != null:
			CarMaterials.set_pbr_car_mode(cb.paint_mat, null, use_pbr)
			CarMaterials.bind_baked_textures(cb.paint_mat, cb.baked_albedo_tex, cb.baked_strobe_tex)
			CarMaterials.sync_stylized_shader_materials(
				cb.paint_mat,
				null,
				_last_visuals,
				_last_lighting_mode,
				null,
				allow_cc,
				ultra_pol
			)
		if cb.wheel_mat != null:
			CarMaterials.set_pbr_car_mode(null, cb.wheel_mat, use_pbr)
			CarMaterials.bind_baked_wheel_texture(cb.wheel_mat, cb.wheel_albedo_tex)
			CarMaterials.sync_stylized_shader_materials(
				null,
				cb.wheel_mat,
				_last_visuals,
				_last_lighting_mode,
				null,
				allow_cc,
				ultra_pol
			)


func _sync_batch_paint_materials(
	visuals: SceneTypes.VisualsConfigData,
	lighting_mode: String,
	allow_cc: bool,
	ultra_pol: bool
) -> void:
	for cb in _chassis_batches:
		if cb.paint_mat != null:
			CarMaterials.sync_stylized_shader_materials(cb.paint_mat, null, visuals, lighting_mode, null, allow_cc, ultra_pol)
		if cb.wheel_mat != null:
			CarMaterials.sync_stylized_shader_materials(null, cb.wheel_mat, visuals, lighting_mode, null, allow_cc, ultra_pol)


func _set_paint_mat_param(param: String, value: Variant) -> void:
	if _paint_shader_mat != null:
		_paint_shader_mat.set_shader_parameter(param, value)
	for cb in _chassis_batches:
		if cb.paint_mat != null:
			cb.paint_mat.set_shader_parameter(param, value)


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

	if _paint_shader_mat != null:
		if absf(elapsed_visual - _last_visual_time) >= 0.0005:
			_last_visual_time = elapsed_visual
			_set_paint_mat_param("visual_time", elapsed_visual)
			if _flame_mat != null:
				_flame_mat.set_shader_parameter("visual_time", elapsed_visual)
		var siren_state: int = 1 if emergency_lights_enabled else 0
		if siren_state != _last_siren_lights_enabled:
			_last_siren_lights_enabled = siren_state
			_set_paint_mat_param("siren_lights_enabled", float(siren_state))
		var sync_lighting: bool = lighting_mode != _last_lighting_mode
		if sync_lighting:
			_last_lighting_mode = lighting_mode
			var allow_cc: bool = _quality_profile == null or _quality_profile.clearcoat_enabled
			var ultra_pol: bool = _quality_profile != null and _quality_profile.rich_shading_enabled and _quality_profile.env_detail_level >= 3
			CarMaterials.sync_stylized_shader_materials(
				_paint_shader_mat,
				_wheel_shader_mat,
				_last_visuals,
				lighting_mode,
				_lightbar_shader_mat,
				allow_cc,
				ultra_pol
			)
			_sync_batch_paint_materials(_last_visuals, lighting_mode, allow_cc, ultra_pol)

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

	var wheel_mm := _wheels_mm.multimesh
	var flame_mm := _flames_mm.multimesh
	var shadow_mm := _contact_shadows_mm.multimesh
	var hl_mm: MultiMesh = _headlight_cones_mm.multimesh if _headlight_cones_mm != null else null
	var hl_int: float = CarMaterials.headlight_pool_intensity(lighting_mode)
	if _light_pool_mat != null:
		_light_pool_mat.set_shader_parameter("pool_intensity", hl_int)
	var use_hl_cones: bool = hl_mm != null and hl_int > 0.01
	var proxy_active: bool = _shadow_proxy_mm != null and _shadow_proxy_mm.visible
	var proxy_mm: MultiMesh = _shadow_proxy_mm.multimesh if proxy_active else null
	var any_flame: bool = false
	var any_contact_shadow: bool = false
	var any_hl_cone: bool = false

	for i in range(active_count):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null or r.hidden_for_respawn:
			_visible_flags[i] = 0
			_grounded_flags[i] = 0
			_hide_shared_slots(i, wheel_mm, flame_mm, shadow_mm, proxy_mm, hl_mm)
			continue

		_visible_flags[i] = 1
		var is_grounded: bool = not r.airborne and not r.in_ocean and not r.in_water and not r.respawning
		_grounded_flags[i] = 1 if is_grounded else 0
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
				if absf(_scratch_quat_prev.dot(_scratch_quat_curr)) < 0.99999:
					_scratch_quat_interp = _scratch_quat_prev.slerp(_scratch_quat_curr, t)
					final_basis = Basis(_scratch_quat_interp)

		_wheel_spins[i] = w_spin
		var spawn_scale: float = 0.55 + 0.45 * (1.0 - minf(1.0, r.spawn_pop_timer / 0.35)) if r.spawn_pop_timer > 0.0 else 1.0
		var total_scale: float = spawn_scale * _car_scale * _racer_visual_scale[i]
		_scratch_car_xf.basis = final_basis.scaled(Vector3(total_scale, total_scale, total_scale)) if absf(total_scale - 1.0) > 0.001 else final_basis
		_scratch_car_xf.origin = pos
		_car_xforms[i] = _scratch_car_xf

		var target_squat: float = -minf(
			0.055,
			maxf(0.0, r.g_force - 1.0) * 0.011 + (r.just_landed_impact * 0.065 if r.just_landed_impact > 0.08 else 0.0)
		)
		_susp_offsets[i] = lerpf(_susp_offsets[i], target_squat, susp_blend)

		var is_monster: bool = _racer_is_monster[i] == 1
		var is_tall: bool = is_monster or _racer_chassis[i] == "santa-camper"
		var front_y: float = _racer_wheel_f_y[i]
		var rear_y: float = _racer_wheel_r_y[i]
		var h_flags: int = _slot_hidden[i]

		# Dynamic suspension squat/dive (pitch) & cornering body roll (kept planted on wheels).
		var target_pitch: float = 0.0
		var target_roll: float = 0.0
		if is_grounded:
			var roll_mult: float = 1.45 if is_tall else 1.0
			target_pitch = (
				r.brake_intensity * 0.048
				- r.throttle_intensity * 0.022
				- (0.024 if r.draft_slingshot_timer > 0.0 else 0.0)
				- (0.032 if r.booster_fx_timer > 0.05 else 0.0)
			)
			target_roll = clampf(-r.steer_visual_angle * 0.13 - r.lateral_vel * 0.010, -0.095, 0.095) * roll_mult
		_susp_pitch[i] = lerpf(_susp_pitch[i], target_pitch, susp_blend)
		_susp_roll[i] = lerpf(_susp_roll[i], target_roll, susp_blend)
		var total_pitch: float = _susp_pitch[i] + _racer_body_pitch_offset[i]
		if absf(total_pitch) > 0.0005 or absf(_susp_roll[i]) > 0.0005:
			_scratch_susp_basis = Basis.from_euler(Vector3(total_pitch, 0.0, _susp_roll[i]), EULER_ORDER_YXZ)
			_scratch_body_xf.basis = _scratch_car_xf.basis * _scratch_susp_basis
		else:
			_scratch_body_xf.basis = _scratch_car_xf.basis
		_scratch_body_xf.origin = _scratch_car_xf * Vector3(0.0, _susp_offsets[i] + _racer_body_y_offset[i], 0.0)
		_body_xforms[i] = _scratch_body_xf

		# Real continuous brake light intensity (quantized 0..10 to minimize instance-color uploads).
		var brake_val: float = clampf(maxf(r.brake_intensity, 0.85 if r.just_landed_impact > 0.15 else 0.0), 0.0, 1.0)
		var brake_q: int = roundi(brake_val * 10.0)
		if _racer_braking[i] != brake_q:
			_racer_braking[i] = brake_q
			_racer_braking_dirty[i] = 1
			var pc: Color = _racer_paint_lin[i]
			_racer_paint_lin[i] = Color(pc.r, pc.g, pc.b, float(brake_q) * 0.1)

		# Update shadow caster proxy only when directional shadows are active.
		if proxy_mm != null:
			_scratch_sub_xf.basis = _scale_basis_local(_scratch_body_xf.basis, Vector3(1.0, 1.35 if is_monster else 1.0, 1.0))
			_scratch_sub_xf.origin = _scratch_body_xf * Vector3(0.0, 0.34 if is_monster else 0.26, 0.0)
			proxy_mm.set_instance_transform(i, _scratch_sub_xf)
			h_flags &= ~HIDDEN_PROXY

		# Update contact shadows (keep softly scaled shadow briefly over small crests/hops).
		var show_contact: bool = not r.in_water and not r.in_ocean and not r.respawning and (not r.airborne or r.air_time < 0.28)
		if show_contact:
			var air_scale: float = clampf(1.0 - r.air_time * 2.2, 0.38, 1.0) if r.airborne else 1.0
			_scratch_sub_xf.basis = _scale_basis_local(_scratch_car_xf.basis, Vector3(air_scale, 1.0, air_scale)) if air_scale < 0.999 else _scratch_car_xf.basis
			_scratch_sub_xf.origin = _scratch_car_xf * Vector3(0.0, 0.015, 0.0)
			shadow_mm.set_instance_transform(i, _scratch_sub_xf)
			h_flags &= ~HIDDEN_CONTACT
			any_contact_shadow = true
		elif (h_flags & HIDDEN_CONTACT) == 0:
			shadow_mm.set_instance_transform(i, _hidden_xf)
			h_flags |= HIDDEN_CONTACT

		# Update exhaust flames (length flicker runs inside car_flame.gdshader).
		if not r.in_water and not r.in_ocean and (r.speed > 26.0 or r.booster_fx_timer > 0.05):
			_scratch_sub_xf.basis = _scratch_body_xf.basis
			_scratch_sub_xf.origin = _scratch_body_xf * Vector3(0.0, 0.22 if is_monster else 0.12, -0.66)
			flame_mm.set_instance_transform(i, _scratch_sub_xf)
			h_flags &= ~HIDDEN_FLAME
			any_flame = true
		elif (h_flags & HIDDEN_FLAME) == 0:
			flame_mm.set_instance_transform(i, _hidden_xf)
			h_flags |= HIDDEN_FLAME

		# Update twin volumetric 3D headlight cones anchored directly to car body & lens height.
		if use_hl_cones and not r.in_ocean and not r.in_water and not r.respawning:
			_scratch_sub_xf.basis = _scratch_body_xf.basis
			_scratch_sub_xf.origin = _scratch_body_xf * Vector3(0.0, _racer_hl_y_offset[i], 0.0)
			hl_mm.set_instance_transform(i, _scratch_sub_xf)
			h_flags &= ~HIDDEN_HEADLIGHT
			any_hl_cone = true
		elif hl_mm != null and (h_flags & HIDDEN_HEADLIGHT) == 0:
			hl_mm.set_instance_transform(i, _hidden_xf)
			h_flags |= HIDDEN_HEADLIGHT

		# Update all 4 wheels in-place inside either the per-chassis original-wheel batch
		# or the shared 4*N procedural wheel MultiMeshInstance3D (spin runs in car_wheel*.gdshader).
		var f_scale: float = _racer_wheel_f_scale[i]
		var r_scale: float = _racer_wheel_r_scale[i]
		var f_x: float = _racer_wheel_f_x[i]
		var r_x: float = _racer_wheel_r_x[i]
		var car_b: Basis = _scratch_car_xf.basis
		var wb_idx: int = _racer_wheel_batch_idx[i]
		var target_w_mm: MultiMesh = _chassis_batches[wb_idx].wheel_multimesh_inst.multimesh if wb_idx >= 0 else wheel_mm
		var base_w: int = _racer_wheel_slot[i] * 4
		var steer_ang: float = clampf(r.steer_visual_angle, -0.45, 0.45) if is_grounded else 0.0
		if absf(steer_ang) > 0.002:
			# Local +X is -r.right (left), +Z is forward -> positive right-turn steers around +Y by -steer_ang.
			_scratch_steer_basis = car_b * Basis(Vector3.UP, -steer_ang)
		else:
			_scratch_steer_basis = car_b

		# 0: Front-Left (+X)
		_scratch_sub_xf.basis = _scale_basis_local(_scratch_steer_basis, Vector3(f_scale, f_scale, f_scale))
		_scratch_sub_xf.origin = _scratch_car_xf * Vector3(f_x, front_y, WHEEL_FRONT_Z)
		target_w_mm.set_instance_transform(base_w, _scratch_sub_xf)

		# 1: Front-Right (-X, flipped around Y so rim face faces outward)
		_scratch_sub_xf.basis = _scale_flipped_basis_local(_scratch_steer_basis, f_scale)
		_scratch_sub_xf.origin = _scratch_car_xf * Vector3(-f_x, front_y, WHEEL_FRONT_Z)
		target_w_mm.set_instance_transform(base_w + 1, _scratch_sub_xf)

		# 2: Rear-Left (+X)
		_scratch_sub_xf.basis = _scale_basis_local(car_b, Vector3(r_scale, r_scale, r_scale))
		_scratch_sub_xf.origin = _scratch_car_xf * Vector3(r_x, rear_y, WHEEL_REAR_Z)
		target_w_mm.set_instance_transform(base_w + 2, _scratch_sub_xf)

		# 3: Rear-Right (-X)
		_scratch_sub_xf.basis = _scale_flipped_basis_local(car_b, r_scale)
		_scratch_sub_xf.origin = _scratch_car_xf * Vector3(-r_x, rear_y, WHEEL_REAR_Z)
		target_w_mm.set_instance_transform(base_w + 3, _scratch_sub_xf)

		if absf(w_spin - _last_wheel_spins[i]) > 0.002:
			_last_wheel_spins[i] = w_spin
			var spin_norm: float = fposmod(w_spin, TAU) * INV_TAU
			var style_r: float = 0.0 if wb_idx >= 0 else _racer_style_r[i]
			target_w_mm.set_instance_custom_data(base_w, Color(style_r, spin_norm, 0.0, 0.0))
			target_w_mm.set_instance_custom_data(base_w + 1, Color(style_r, spin_norm, 1.0, 0.0))
			target_w_mm.set_instance_custom_data(base_w + 2, Color(style_r, spin_norm, 0.0, 0.0))
			target_w_mm.set_instance_custom_data(base_w + 3, Color(style_r, spin_norm, 1.0, 0.0))

		h_flags &= ~HIDDEN_WHEEL
		_slot_hidden[i] = h_flags

	# Hide any trailing unused slots if active_count < _racer_count.
	for i in range(active_count, _racer_count):
		_visible_flags[i] = 0
		_grounded_flags[i] = 0
		_hide_shared_slots(i, wheel_mm, flame_mm, shadow_mm, proxy_mm, hl_mm)

	_flames_mm.visible = any_flame
	_contact_shadows_mm.visible = any_contact_shadow
	if _headlight_cones_mm != null:
		_headlight_cones_mm.visible = any_hl_cone

	# Update unified per-chassis body batches (1 transform write per car instead of 5!).
	for bi in range(_chassis_batches.size()):
		var cb := _chassis_batches[bi]
		var mm := cb.multimesh_inst.multimesh
		var r_indices := cb.racer_indices
		for k in range(r_indices.size()):
			var r_idx: int = r_indices[k]
			if _visible_flags[r_idx] == 1:
				mm.set_instance_transform(k, _body_xforms[r_idx])
				_slot_hidden[r_idx] &= ~HIDDEN_BODY
			elif (_slot_hidden[r_idx] & HIDDEN_BODY) == 0:
				mm.set_instance_transform(k, _hidden_xf)
				_slot_hidden[r_idx] |= HIDDEN_BODY
			if _racer_braking_dirty[r_idx] == 1:
				mm.set_instance_color(k, _racer_paint_lin[r_idx])
				_racer_braking_dirty[r_idx] = 0

	if _lightbar_rig != null:
		_lightbar_rig.update(elapsed_visual, _body_xforms, _visible_flags, lighting_mode, emergency_lights_enabled, _car_xforms, _grounded_flags)


func teardown() -> void:
	_chassis_batches.clear()
	_wheels_mm = null
	_flames_mm = null
	_contact_shadows_mm = null
	_headlight_cones_mm = null
	_shadow_proxy_mm = null
	_lightbar_rig = null
	_racer_count = 0
	_last_siren_lights_enabled = -1
	_car_xforms.clear()
	_body_xforms.clear()

	for child in get_children():
		remove_child(child)
		if child.is_inside_tree():
			child.queue_free()
		else:
			child.free()


func _hide_shared_slots(
	i: int,
	wheel_mm: MultiMesh,
	flame_mm: MultiMesh,
	shadow_mm: MultiMesh,
	proxy_mm: MultiMesh,
	hl_mm: MultiMesh = null
) -> void:
	var h_flags: int = _slot_hidden[i]
	if (h_flags & HIDDEN_WHEEL) == 0:
		var wb_idx: int = _racer_wheel_batch_idx[i]
		var target_w_mm: MultiMesh = _chassis_batches[wb_idx].wheel_multimesh_inst.multimesh if wb_idx >= 0 else wheel_mm
		var base_w: int = _racer_wheel_slot[i] * 4
		for w in range(4):
			target_w_mm.set_instance_transform(base_w + w, _hidden_xf)
		h_flags |= HIDDEN_WHEEL
	if (h_flags & HIDDEN_FLAME) == 0:
		flame_mm.set_instance_transform(i, _hidden_xf)
		h_flags |= HIDDEN_FLAME
	if (h_flags & HIDDEN_CONTACT) == 0:
		shadow_mm.set_instance_transform(i, _hidden_xf)
		h_flags |= HIDDEN_CONTACT
	if hl_mm != null and (h_flags & HIDDEN_HEADLIGHT) == 0:
		hl_mm.set_instance_transform(i, _hidden_xf)
		h_flags |= HIDDEN_HEADLIGHT
	if proxy_mm != null and (h_flags & HIDDEN_PROXY) == 0:
		proxy_mm.set_instance_transform(i, _hidden_xf)
		h_flags |= HIDDEN_PROXY
	_slot_hidden[i] = h_flags


func _allocate_frame_buffers(count: int) -> void:
	_racer_chassis.resize(count)
	_racer_is_monster.resize(count)
	_racer_paint_lin.resize(count)
	_racer_braking.resize(count)
	_racer_braking_dirty.resize(count)
	_car_xforms.resize(count)
	_body_xforms.resize(count)
	_visible_flags.resize(count)
	_grounded_flags.resize(count)
	_slot_hidden.resize(count)
	_racer_style_r.resize(count)
	_racer_wheel_batch_idx.resize(count)
	_racer_wheel_slot.resize(count)
	_racer_hl_y_offset.resize(count)
	_racer_wheel_f_scale.resize(count)
	_racer_wheel_r_scale.resize(count)
	_racer_wheel_f_x.resize(count)
	_racer_wheel_r_x.resize(count)
	_racer_wheel_f_y.resize(count)
	_racer_wheel_r_y.resize(count)
	_racer_body_y_offset.resize(count)
	_racer_body_pitch_offset.resize(count)
	_racer_visual_scale.resize(count)
	_susp_offsets.resize(count)
	_susp_pitch.resize(count)
	_susp_roll.resize(count)
	_wheel_spins.resize(count)
	_last_wheel_spins.resize(count)
	for i in range(count):
		_car_xforms[i] = Transform3D.IDENTITY
		_body_xforms[i] = Transform3D.IDENTITY
		_racer_paint_lin[i] = Color.WHITE
		_racer_braking[i] = 0
		_racer_braking_dirty[i] = 0
		_visible_flags[i] = 0
		_grounded_flags[i] = 0
		_slot_hidden[i] = HIDDEN_ALL
		_racer_style_r[i] = 0.0
		_racer_wheel_batch_idx[i] = -1
		_racer_wheel_slot[i] = i
		_racer_hl_y_offset[i] = 0.0
		_racer_wheel_f_scale[i] = 1.0
		_racer_wheel_r_scale[i] = 1.08
		_racer_wheel_f_x[i] = WHEEL_HALF_TRACK_X
		_racer_wheel_r_x[i] = WHEEL_HALF_TRACK_X * 1.08
		_racer_wheel_f_y[i] = 0.165
		_racer_wheel_r_y[i] = 0.180
		_racer_body_y_offset[i] = 0.0
		_racer_body_pitch_offset[i] = 0.0
		_racer_visual_scale[i] = 1.0
		_susp_offsets[i] = 0.0
		_susp_pitch[i] = 0.0
		_susp_roll[i] = 0.0
		_wheel_spins[i] = 0.0
		_last_wheel_spins[i] = -999.0


func _ensure_shared_materials(visuals: SceneTypes.VisualsConfigData, lighting_mode: String) -> void:
	var allow_cc: bool = _quality_profile == null or _quality_profile.clearcoat_enabled
	var ultra_pol: bool = _quality_profile != null and _quality_profile.rich_shading_enabled and _quality_profile.env_detail_level >= 3

	if _flame_mat == null:
		_flame_mat = CarMaterials.create_flame_material()

	if _light_pool_mat == null:
		_light_pool_mat = CarMaterials.create_light_pool_material()

	if _contact_shadow_mat == null:
		_contact_shadow_mat = CarMaterials.create_contact_shadow_material()

	var bind_tex: bool = false
	if _paint_shader_mat == null:
		_paint_shader_mat = ShaderMaterial.new()
		_paint_shader_mat.shader = CAR_PAINT_SHADER
		bind_tex = true
	if _wheel_shader_mat == null:
		_wheel_shader_mat = ShaderMaterial.new()
		_wheel_shader_mat.shader = CAR_WHEEL_SHADER
		bind_tex = true
	if _lightbar_shader_mat == null:
		_lightbar_shader_mat = ShaderMaterial.new()
		_lightbar_shader_mat.shader = CAR_LIGHTBAR_SHADER

	if bind_tex:
		CarMaterials.bind_shared_textures(_paint_shader_mat, _wheel_shader_mat)

	CarMaterials.sync_stylized_shader_materials(
		_paint_shader_mat,
		_wheel_shader_mat,
		visuals,
		lighting_mode,
		_lightbar_shader_mat,
		allow_cc,
		ultra_pol
	)


func _create_pack_multimesh(
	node_name: String,
	mesh_res: ArrayMesh,
	mat_override: Material,
	count: int,
	use_colors: bool,
	use_custom_data: bool = false,
	auto_add_child: bool = true
) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.use_custom_data = use_custom_data
	mm.mesh = mesh_res
	mm.custom_aabb = GLOBAL_CAR_AABB
	mm.instance_count = count
	mm.visible_instance_count = count
	for i in range(count):
		mm.set_instance_transform(i, _hidden_xf)

	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	if mat_override != null:
		inst.material_override = mat_override
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.custom_aabb = GLOBAL_CAR_AABB
	inst.ignore_occlusion_culling = true
	if auto_add_child:
		add_child(inst)
	return inst

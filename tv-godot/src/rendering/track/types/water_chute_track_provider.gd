class_name WaterChuteTrackProvider extends TrackRendererProvider
## Procedural TrackRendererProvider for the Water Chute (`water-chute`) Track Type:
## - Curved half-pipe U-trough with rolled top lips and glossy wet dark gutter finish
## - Seamless transition at `s_split = total_length * (1.0 - clearEndRatio)` into a
##   crystal-clear wet acrylic channel (`depth_draw_always`) for under-track sky shots
## - Continuous animated rushing water ribbon along the trough with a waterfall lip pour
## - Stage-adaptive batched MultiMesh supports (`cinder-blocks`, `indoor-blocks`, marine),
##   trough seam/transition collars, and a tilted start-mouth garden watering can pouring water.

const TRACK_TYPE_ID: String = "water-chute"

const SURFACE_SOLID_TROUGH: int = 0
const SURFACE_CLEAR_RAMP: int = 1
const SURFACE_WATER_RIBBON: int = 2

const LAYER_CHUTE_SUPPORTS: String = "chute-supports"
const LAYER_CHUTE_SEAMS: String = "chute-seams"
const LAYER_START_WATER_POUR: String = "start-water-pour"
const LAYER_START_WATER_ARC: String = "start-water-arc"

const DEFAULT_CHUTE_HEX: String = "#262B31"
const DEFAULT_SURFACE_MODE: String = "hybrid-clear"
const DEFAULT_CLEAR_END_RATIO: float = 0.30
const MIN_CLEAR_END_RATIO: float = 0.15
const MAX_CLEAR_END_RATIO: float = 0.55

const HALF_PIPE_SEGMENTS: int = 8
const SHELL_THICKNESS: float = 0.11
const LIP_OUT_WIDTH: float = 0.095
const LIP_DROP_HEIGHT: float = 0.065
const CLEAR_WALL_THICKNESS: float = 0.065
const CLEAR_FLOOR_THICKNESS: float = 0.075
const WATER_FLOOR_OFFSET: float = 0.028

const SUPPORT_SPACING_M: float = 8.5
const SEAM_SPACING_M: float = 6.5

const WATER_CHUTE_SOLID_SHADER: Shader = preload("res://src/rendering/track/water_chute_solid.gdshader")
const WATER_CHUTE_CLEAR_SHADER: Shader = preload("res://src/rendering/track/water_chute_clear.gdshader")
const WATER_CHUTE_FLOW_SHADER: Shader = preload("res://src/rendering/track/water_chute_flow.gdshader")
const TRACK_PROP_OPAQUE_SHADER: Shader = preload("res://src/rendering/track/track_prop_opaque.gdshader")
const TRACK_PROP_OPAQUE_LIT_SHADER: Shader = preload("res://src/rendering/track/track_prop_opaque_lit.gdshader")

static var _lighting_helper: LightingPresets = null

var _solid_trough_mat: ShaderMaterial = null
var _clear_ramp_mat: ShaderMaterial = null
var _water_flow_mat: ShaderMaterial = null
var _prop_mat: ShaderMaterial = null

var _surface_mode: String = DEFAULT_SURFACE_MODE
var _clear_end_ratio: float = DEFAULT_CLEAR_END_RATIO
var _chute_hex: String = DEFAULT_CHUTE_HEX
var _lighting_mode: String = "day"
var _shadow_receiving: bool = false
var _force_opaque: bool = false
var _last_animated_elapsed: float = -1.0


func get_track_type_id() -> String:
	return TRACK_TYPE_ID


func get_surface_mode() -> String:
	return _surface_mode


func get_clear_end_ratio() -> float:
	return _clear_end_ratio


func get_chute_hex() -> String:
	return _chute_hex


func setup_materials(
	course: SimTypes.TrackCourseData,
	visuals: SceneTypes.VisualsConfigData,
	track_config: Dictionary,
	lighting_mode: String
) -> void:
	_ensure_materials()
	_parse_track_config(track_config)
	_apply_lighting_and_tints(visuals, lighting_mode)
	if course != null:
		_last_animated_elapsed = -1.0


func apply_visuals(
	visuals: SceneTypes.VisualsConfigData,
	track_config: Dictionary,
	lighting_mode: String,
	_course: SimTypes.TrackCourseData = null
) -> void:
	_ensure_materials()
	_parse_track_config(track_config)
	_apply_lighting_and_tints(visuals, lighting_mode)


func set_shadow_receiving(enabled: bool) -> void:
	if _shadow_receiving == enabled:
		return
	_shadow_receiving = enabled
	if _prop_mat != null:
		_prop_mat.shader = TRACK_PROP_OPAQUE_LIT_SHADER if enabled else TRACK_PROP_OPAQUE_SHADER


func set_force_opaque(force: bool) -> void:
	_force_opaque = force
	if _clear_ramp_mat != null:
		_clear_ramp_mat.set_shader_parameter("alpha_val", 0.72 if force else 0.24)


func update_animated(elapsed: float) -> void:
	if absf(elapsed - _last_animated_elapsed) < 0.0005:
		return
	_last_animated_elapsed = elapsed
	if _solid_trough_mat != null:
		_solid_trough_mat.set_shader_parameter("visual_time", elapsed)
	if _clear_ramp_mat != null:
		_clear_ramp_mat.set_shader_parameter("visual_time", elapsed)
	if _water_flow_mat != null:
		_water_flow_mat.set_shader_parameter("visual_time", elapsed)


func get_surface_material(surface_kind: int) -> Material:
	_ensure_materials()
	if surface_kind == SURFACE_CLEAR_RAMP:
		return _clear_ramp_mat
	if surface_kind == SURFACE_WATER_RIBBON:
		return _water_flow_mat
	return _solid_trough_mat


func get_safety_barrier_material(_opaque_bars_only: bool) -> Material:
	return null


func uses_barrier_posts() -> bool:
	return false


func build_safety_barrier(
	_course: SimTypes.TrackCourseData,
	_slice: SimTypes.TrackChunkSliceData,
	_rail_height_m: float,
	_opaque_bars_only: bool = false,
	_commit_mesh: bool = true,
	_parent_circuit: SimTypes.TrackCourseData = null,
	_cutout_spur: SimTypes.TrackCourseData = null
) -> SafetyBarrierOutput:
	# Curved half-pipe lips and clear acrylic sidewalls serve as the chute's visual walls.
	return SafetyBarrierOutput.new()


func get_prop_layer_specs(
	course: SimTypes.TrackCourseData,
	blueprint: LocationBlueprint.LocationSpatialBlueprint
) -> Array[PropLayerSpec]:
	_ensure_materials()
	var hw: float = course.track_half_width if course != null else 0.7
	var wall_h: float = clampf(
		course.rail_height_meters if course != null else 0.55,
		SceneCatalogLoader.MIN_RAIL_HEIGHT_M,
		SceneCatalogLoader.MAX_RAIL_HEIGHT_M
	)
	var support_style: String = blueprint.support_style if blueprint != null else "default"
	var support_mesh: ArrayMesh
	if support_style == "cinder-blocks":
		support_mesh = build_cinder_block_support_mesh()
	elif support_style == "indoor-blocks":
		support_mesh = ToyPlasticTrackProvider.build_indoor_block_pier_mesh()
	else:
		support_mesh = ToyPlasticTrackProvider.build_marine_truss_pier_mesh()

	var seam_mesh: ArrayMesh = build_seam_collar_mesh(hw, wall_h)
	var can_mesh: ArrayMesh = build_watering_can_mesh(hw, wall_h)
	var arc_mesh: ArrayMesh = build_water_pour_arc_mesh(hw, wall_h)

	return [
		PropLayerSpec.make(
			LAYER_CHUTE_SUPPORTS,
			"ChuteSupports",
			support_mesh,
			_prop_mat,
			true,
			false,
			3.0,
			24,
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
			0,
			false
		),
		PropLayerSpec.make(
			LAYER_CHUTE_SEAMS,
			"ChuteSeams",
			seam_mesh,
			_prop_mat,
			true,
			false,
			2.0,
			32,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			0,
			false
		),
		PropLayerSpec.make(
			LAYER_START_WATER_POUR,
			"StartWaterPour",
			can_mesh,
			_prop_mat,
			true,
			false,
			3.0,
			2,
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
			0,
			true
		),
		PropLayerSpec.make(
			LAYER_START_WATER_ARC,
			"StartWaterArc",
			arc_mesh,
			_water_flow_mat,
			false,
			false,
			3.0,
			2,
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			0,
			true
		),
	]


func build_landmarks(
	course: SimTypes.TrackCourseData,
	_blueprint: LocationBlueprint.LocationSpatialBlueprint
) -> LandmarkBuildOutput:
	var out := LandmarkBuildOutput.new()
	if course == null or course.samples.is_empty():
		return out
	# Keep start/finish gantries null so the Beat 1 watering-can chute mouth stays unobstructed.
	var s0: SimTypes.TrackSampleData = course.samples[0]
	var b0: Basis = TrackMeshUtil.sample_basis(s0)
	var mouth_pos: Vector3 = s0.pos + s0.right * s0.width_offset
	var mouth_xf := Transform3D(b0, mouth_pos)
	out.get_or_create_batch(LAYER_START_WATER_POUR).append_item(mouth_xf, Color.WHITE, true)
	out.get_or_create_batch(LAYER_START_WATER_ARC).append_item(mouth_xf)
	return out


func build_chunk(
	course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	rail_height_m: float,
	blueprint: LocationBlueprint.LocationSpatialBlueprint,
	commit_mesh: bool = true,
	parent_circuit: SimTypes.TrackCourseData = null,
	_cutout_spur: SimTypes.TrackCourseData = null
) -> ChunkBuildOutput:
	var out := ChunkBuildOutput.new()
	if slice != null:
		out.chunk_id = slice.id
		out.s_start = slice.s_start
		out.s_end = slice.s_end
	if course == null or course.samples.is_empty() or slice == null:
		return out

	_ensure_materials()
	var samples: Array[SimTypes.TrackSampleData] = course.samples
	var s_idx0: int = clampi(slice.sample_start_index, 0, samples.size() - 1)
	var s_idx1: int = clampi(slice.sample_end_index, s_idx0, samples.size() - 1)
	if s_idx1 - s_idx0 < 1:
		return out

	var wall_h: float = clampf(rail_height_m, SceneCatalogLoader.MIN_RAIL_HEIGHT_M, SceneCatalogLoader.MAX_RAIL_HEIGHT_M)
	var split_s: float = compute_clear_split_s(course)

	var solid_acc := TrackMeshUtil.MeshAccum.new()
	var clear_acc := TrackMeshUtil.MeshAccum.new()
	var water_acc := TrackMeshUtil.MeshAccum.new()

	var sub_runs: Array[Dictionary] = TrackMeshUtil.split_sample_runs(samples, s_idx0, s_idx1, course.is_closed_loop)
	for sub in sub_runs:
		var run_samples: Array[SimTypes.TrackSampleData] = sub["samples"]
		if run_samples.size() < 2:
			continue
		var cap_start: bool = bool(sub["cap_start"])
		var cap_end: bool = bool(sub["cap_end"])
		var parts: Array[Dictionary] = _split_run_at_clear_boundary(run_samples, split_s, wall_h, cap_start, cap_end)
		for part in parts:
			var seg_samples: Array[SimTypes.TrackSampleData] = part["samples"]
			if seg_samples.size() < 2:
				continue
			var is_clear: bool = bool(part["is_clear"])
			var p_cap_start: bool = bool(part["cap_start"])
			var p_cap_end: bool = bool(part["cap_end"])
			if is_clear:
				_append_clear_ramp_run(clear_acc, seg_samples, wall_h, p_cap_start, p_cap_end)
			else:
				_append_solid_half_pipe_run(solid_acc, seg_samples, wall_h, p_cap_start, p_cap_end)
			var is_course_exit: bool = (
				p_cap_end
				and not course.is_endless()
				and seg_samples[seg_samples.size() - 1].s >= course.total_length - 0.65
			)
			_append_water_ribbon_run(water_acc, seg_samples, wall_h, is_clear, is_course_exit)

	_append_chunk_props(out, course, slice, split_s, blueprint, parent_circuit)

	var mesh := ArrayMesh.new() if commit_mesh else null
	var accs: Array[TrackMeshUtil.MeshAccum] = [solid_acc, clear_acc, water_acc]
	var kinds: Array[int] = [SURFACE_SOLID_TROUGH, SURFACE_CLEAR_RAMP, SURFACE_WATER_RIBBON]
	var has_aabb: bool = false
	var total_aabb := AABB()

	for i in range(accs.size()):
		var acc := accs[i]
		if acc.is_empty():
			continue
		var arrays: Array = acc.build_arrays()
		if arrays.is_empty():
			continue
		out.surface_kinds.append(kinds[i])
		out.surface_arrays.append(arrays)
		if commit_mesh and mesh != null:
			var surf_idx: int = mesh.get_surface_count()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var mat: Material = get_surface_material(kinds[i])
			if mat != null:
				mesh.surface_set_material(surf_idx, mat)
		if acc.has_aabb:
			total_aabb = acc.aabb if not has_aabb else total_aabb.merge(acc.aabb)
			has_aabb = true

	if commit_mesh and mesh != null and mesh.get_surface_count() > 0:
		out.mesh = mesh
	if has_aabb:
		out.aabb = total_aabb
	return out


func compute_clear_split_s(course: SimTypes.TrackCourseData) -> float:
	if _surface_mode == "full-clear":
		return -1.0
	if _surface_mode == "full-solid" or course == null or course.is_endless() or course.total_length <= 4.0:
		return INF
	return course.total_length * (1.0 - _clear_end_ratio)


func _ensure_materials() -> void:
	if _solid_trough_mat == null:
		_solid_trough_mat = ShaderMaterial.new()
		_solid_trough_mat.shader = WATER_CHUTE_SOLID_SHADER
		_solid_trough_mat.set_shader_parameter("chute_color", Color.from_string(DEFAULT_CHUTE_HEX, Color(0.149, 0.169, 0.192)))
		_solid_trough_mat.set_shader_parameter("spec_strength", 0.82)
		_solid_trough_mat.set_shader_parameter("wetness_strength", 0.88)
		_solid_trough_mat.set_shader_parameter("visual_time", 0.0)
	if _clear_ramp_mat == null:
		_clear_ramp_mat = ShaderMaterial.new()
		_clear_ramp_mat.shader = WATER_CHUTE_CLEAR_SHADER
		_clear_ramp_mat.render_priority = -1
		_clear_ramp_mat.set_shader_parameter("tint_color", Color("#DDF4FF"))
		_clear_ramp_mat.set_shader_parameter("alpha_val", 0.72 if _force_opaque else 0.24)
		_clear_ramp_mat.set_shader_parameter("visual_time", 0.0)
	if _water_flow_mat == null:
		_water_flow_mat = ShaderMaterial.new()
		_water_flow_mat.shader = WATER_CHUTE_FLOW_SHADER
		_water_flow_mat.render_priority = 1
		_water_flow_mat.set_shader_parameter("water_color", Color("#A4E4FC"))
		_water_flow_mat.set_shader_parameter("foam_color", Color("#F3FBFF"))
		_water_flow_mat.set_shader_parameter("flow_speed", 5.6)
		_water_flow_mat.set_shader_parameter("alpha_val", 0.52)
		_water_flow_mat.set_shader_parameter("visual_time", 0.0)
	if _prop_mat == null:
		_prop_mat = ShaderMaterial.new()
		_prop_mat.shader = TRACK_PROP_OPAQUE_LIT_SHADER if _shadow_receiving else TRACK_PROP_OPAQUE_SHADER
		_prop_mat.set_shader_parameter("albedo_color", Color.WHITE)
		_prop_mat.set_shader_parameter("spec_strength", 0.20)
		_prop_mat.set_shader_parameter("emission_color", Color.BLACK)
		_prop_mat.set_shader_parameter("emission_energy", 0.0)
		_prop_mat.set_shader_parameter("use_vertex_color", 1.0)
		_prop_mat.set_shader_parameter("use_albedo_tex", 0.0)


func _parse_track_config(track_config: Dictionary) -> void:
	# Honor Water Chute tunables (`surfaceMode`, `clearEndRatio`, `chuteColor`);
	# intentionally ignore Look Theme `clearTrack` / `trackOpacity` on solid trough.
	if track_config.is_empty():
		return
	var raw_mode: String = str(track_config.get("surfaceMode", track_config.get("surface_mode", _surface_mode))).strip_edges()
	if raw_mode == "hybrid-clear" or raw_mode == "full-clear" or raw_mode == "full-solid":
		_surface_mode = raw_mode
	if track_config.has("clearEndRatio") or track_config.has("clear_end_ratio"):
		var raw_ratio: float = float(track_config.get("clearEndRatio", track_config.get("clear_end_ratio", _clear_end_ratio)))
		_clear_end_ratio = clampf(raw_ratio, MIN_CLEAR_END_RATIO, MAX_CLEAR_END_RATIO)
	var raw_hex: String = str(track_config.get("chuteColor", track_config.get("chute_color", ""))).strip_edges()
	if not raw_hex.is_empty():
		_chute_hex = raw_hex.to_upper()


func _apply_lighting_and_tints(visuals: SceneTypes.VisualsConfigData, lighting_mode: String) -> void:
	_lighting_mode = lighting_mode
	if _lighting_helper == null:
		_lighting_helper = LightingPresets.new()
	var norm_mode: String = _lighting_helper.normalize_mode(lighting_mode)
	var preset: LightingPresets.LightingPresetData = _lighting_helper.get_preset(norm_mode)
	var sun_dir: Vector3 = preset.sun_offset.normalized()
	var sun_int: float = clampf(visuals.sun_intensity, 0.35, 3.2) if visuals != null else 1.0
	var sun_energy: float = clampf(sun_int * preset.sun_energy_mult * 1.24, 0.35, 1.72)
	var amb_mult: float = clampf(visuals.ambient_intensity / 1.5, 0.35, 1.65) if visuals != null else 1.0
	var amb_energy: float = clampf(preset.ambient_energy_scale * 2.0 * amb_mult, 0.25, 1.55)
	var sky_col: Color = _lighting_helper.resolve_sky_color(norm_mode, visuals)
	var ground_col: Color = preset.ground_bottom_color.lerp(preset.ground_horizon_color, 0.45)
	var fog_col: Color = sky_col.lerp(preset.fog_blend_color, preset.fog_blend_amount)
	var refl: float = visuals.reflection if visuals != null else 0.45

	var chute_col: Color = Color.from_string(_chute_hex, Color(0.149, 0.169, 0.192))
	if _solid_trough_mat != null:
		_solid_trough_mat.set_shader_parameter("chute_color", chute_col)
		_solid_trough_mat.set_shader_parameter("sun_dir", sun_dir)
		_solid_trough_mat.set_shader_parameter("sun_color", preset.sun_color)
		_solid_trough_mat.set_shader_parameter("sky_color", sky_col)
		_solid_trough_mat.set_shader_parameter("ground_color", ground_col)
		_solid_trough_mat.set_shader_parameter("fog_color", fog_col)
		_solid_trough_mat.set_shader_parameter("sun_energy", sun_energy)
		_solid_trough_mat.set_shader_parameter("ambient_energy", amb_energy)
		_solid_trough_mat.set_shader_parameter("spec_strength", clampf(0.68 + refl * 0.35, 0.55, 1.05))

	if _clear_ramp_mat != null:
		_clear_ramp_mat.set_shader_parameter("sun_dir", sun_dir)
		_clear_ramp_mat.set_shader_parameter("sun_color", preset.sun_color)
		_clear_ramp_mat.set_shader_parameter("sky_color", sky_col)
		_clear_ramp_mat.set_shader_parameter("fog_color", fog_col)
		_clear_ramp_mat.set_shader_parameter("sun_energy", sun_energy)
		_clear_ramp_mat.set_shader_parameter("ambient_energy", amb_energy)
		_clear_ramp_mat.set_shader_parameter("alpha_val", 0.72 if _force_opaque else (0.28 if norm_mode == "night" else 0.24))

	if _water_flow_mat != null:
		var water_tint: Color = Color("#7CCDF2") if norm_mode == "night" else (Color("#B3E3F7") if norm_mode == "sunset" else Color("#A4E4FC"))
		_water_flow_mat.set_shader_parameter("water_color", water_tint)
		_water_flow_mat.set_shader_parameter("sun_dir", sun_dir)
		_water_flow_mat.set_shader_parameter("sun_color", preset.sun_color)
		_water_flow_mat.set_shader_parameter("sky_color", sky_col)
		_water_flow_mat.set_shader_parameter("fog_color", fog_col)
		_water_flow_mat.set_shader_parameter("sun_energy", sun_energy)

	if _prop_mat != null:
		_prop_mat.set_shader_parameter("sun_dir", sun_dir)
		_prop_mat.set_shader_parameter("sun_color", preset.sun_color)
		_prop_mat.set_shader_parameter("sky_color", sky_col)
		_prop_mat.set_shader_parameter("ground_color", ground_col)
		_prop_mat.set_shader_parameter("fog_color", fog_col)
		_prop_mat.set_shader_parameter("sun_energy", sun_energy)
		_prop_mat.set_shader_parameter("ambient_energy", amb_energy)
		_prop_mat.set_shader_parameter("spec_strength", clampf(0.16 + refl * 0.14, 0.12, 0.34))


static func _split_run_at_clear_boundary(
	run_samples: Array[SimTypes.TrackSampleData],
	split_s: float,
	wall_h: float,
	cap_start: bool,
	cap_end: bool
) -> Array[Dictionary]:
	var n: int = run_samples.size()
	if n < 2:
		return []
	var s_first: float = run_samples[0].s
	var s_last: float = run_samples[n - 1].s
	if split_s <= s_first + 1e-4:
		return [{"is_clear": true, "samples": run_samples, "cap_start": cap_start, "cap_end": cap_end}]
	if split_s >= s_last - 1e-4:
		return [{"is_clear": false, "samples": run_samples, "cap_start": cap_start, "cap_end": cap_end}]

	var solid_part: Array[SimTypes.TrackSampleData] = []
	var clear_part: Array[SimTypes.TrackSampleData] = []
	for i in range(n):
		var cur: SimTypes.TrackSampleData = run_samples[i]
		if cur.s < split_s:
			solid_part.append(cur)
		else:
			if clear_part.is_empty():
				if i > 0 and run_samples[i - 1].s < split_s:
					var prev: SimTypes.TrackSampleData = run_samples[i - 1]
					var ds: float = maxf(1e-4, cur.s - prev.s)
					var t: float = clampf((split_s - prev.s) / ds, 0.0, 1.0)
					var bnd: Dictionary = TrackMeshUtil.lerp_sample_and_rg(prev, cur, t, wall_h)
					var bnd_smp: SimTypes.TrackSampleData = bnd["smp"]
					solid_part.append(bnd_smp)
					clear_part.append(bnd_smp)
			clear_part.append(cur)

	var out: Array[Dictionary] = []
	if solid_part.size() >= 2:
		out.append({"is_clear": false, "samples": solid_part, "cap_start": cap_start, "cap_end": true})
	if clear_part.size() >= 2:
		out.append({"is_clear": true, "samples": clear_part, "cap_start": true, "cap_end": cap_end})
	return out


static func _half_pipe_inner_y(u_abs: float, wall_h: float) -> float:
	# Flat wet bottom cradle across |u| <= 0.35 so cars of any width ride at y=0
	# without clipping curved rims, then smoothly sweeps upward like a half-pipe culvert.
	if u_abs <= 0.35:
		return 0.0
	var t_curve: float = clampf((u_abs - 0.35) / 0.65, 0.0, 1.0)
	return wall_h * pow(t_curve, 1.85)


static func _half_pipe_inner_normal(
	u: float,
	hw: float,
	wall_h: float,
	right_v: Vector3,
	up_v: Vector3
) -> Vector3:
	var u_abs: float = absf(u)
	if u_abs <= 0.35:
		return up_v
	var t_curve: float = clampf((u_abs - 0.35) / 0.65, 0.0, 1.0)
	var dy_du: float = wall_h * 1.85 * pow(maxf(t_curve, 1e-4), 0.85) / 0.65
	var slope: float = (dy_du / maxf(0.35, hw)) * (1.0 if u >= 0.0 else -1.0)
	return (-right_v * slope + up_v).normalized()


static func _append_solid_half_pipe_run(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	wall_h: float,
	cap_start: bool,
	cap_end: bool
) -> void:
	var n: int = run_samples.size()
	if n < 2:
		return

	# 1. Inner wet curved U-trough bowl (left -> right so (d-a)x(b-a) faces inward/upward).
	var inner_cols: int = HALF_PIPE_SEGMENTS + 1
	var inner_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var center: Vector3 = smp.pos + smp.right * smp.width_offset
		var hw: float = smp.half_width
		var v_coord: float = smp.s * 0.45
		for j in range(inner_cols):
			var u_01: float = float(j) / float(HALF_PIPE_SEGMENTS)
			var u: float = u_01 * 2.0 - 1.0
			var u_abs: float = absf(u)
			var x_off: float = u * hw
			var y_off: float = _half_pipe_inner_y(u_abs, wall_h)
			var pt: Vector3 = center + smp.right * x_off + smp.normal * y_off
			var nrm: Vector3 = _half_pipe_inner_normal(u, hw, wall_h, smp.right, smp.normal)
			var ao: float = lerpf(0.76, 1.0, pow(u_abs, 1.35))
			var wet_a: float = 1.0 if u_abs < 0.86 else 0.72
			acc.push_vertex(pt, nrm, Vector2(u_01, v_coord), Color(ao, ao, ao, wet_a))
	TrackMeshUtil.stitch_quad_strip(acc, inner_start, n, inner_cols)

	# 2. Rolled top lips (left & right, outer rounded edge for culvert realism).
	for side in [-1.0, 1.0]:
		var lip_start: int = acc.verts.size()
		for i in range(n):
			var smp := run_samples[i]
			var center: Vector3 = smp.pos + smp.right * smp.width_offset
			var hw: float = smp.half_width
			var v_coord: float = smp.s * 0.45
			var lip_col := Color(0.94, 0.94, 0.94, 0.45)
			var outer_col := Color(0.80, 0.80, 0.80, 0.25)
			var p_in: Vector3 = center + smp.right * (side * hw) + smp.normal * wall_h
			var p_top: Vector3 = center + smp.right * (side * (hw + LIP_OUT_WIDTH * 0.6)) + smp.normal * (wall_h + 0.025)
			var p_out: Vector3 = center + smp.right * (side * (hw + LIP_OUT_WIDTH)) + smp.normal * (wall_h - LIP_DROP_HEIGHT)
			var n_out: Vector3 = (smp.right * side).normalized()
			if side < 0.0:
				# Left lip: outer -> top -> inner (moves +right, so outward normal faces up/left).
				acc.push_vertex(p_out, n_out, Vector2(0.0, v_coord), outer_col)
				acc.push_vertex(p_top, smp.normal, Vector2(0.5, v_coord), lip_col)
				acc.push_vertex(p_in, smp.normal, Vector2(1.0, v_coord), lip_col)
			else:
				# Right lip: inner -> top -> outer (moves +right, so outward normal faces up/right).
				acc.push_vertex(p_in, smp.normal, Vector2(0.0, v_coord), lip_col)
				acc.push_vertex(p_top, smp.normal, Vector2(0.5, v_coord), lip_col)
				acc.push_vertex(p_out, n_out, Vector2(1.0, v_coord), outer_col)
		TrackMeshUtil.stitch_quad_strip(acc, lip_start, n, 3)

	# 3. Outer curved shell underside (right -> left so (d-a)x(b-a) faces outward/downward).
	var outer_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var center: Vector3 = smp.pos + smp.right * smp.width_offset
		var hw: float = smp.half_width + LIP_OUT_WIDTH
		var v_coord: float = smp.s * 0.45
		for j in range(inner_cols):
			var u_01: float = 1.0 - float(j) / float(HALF_PIPE_SEGMENTS)
			var u: float = u_01 * 2.0 - 1.0
			var u_abs: float = absf(u)
			var x_off: float = u * hw
			var y_inner: float = _half_pipe_inner_y(u_abs, wall_h - LIP_DROP_HEIGHT)
			var y_off: float = y_inner - SHELL_THICKNESS * (1.0 - 0.35 * u_abs)
			var pt: Vector3 = center + smp.right * x_off + smp.normal * y_off
			var nrm: Vector3 = -_half_pipe_inner_normal(u, hw, wall_h, smp.right, smp.normal)
			var ao: float = lerpf(0.60, 0.80, u_abs)
			acc.push_vertex(pt, nrm, Vector2(u_01, v_coord), Color(ao, ao, ao, 0.18))
	TrackMeshUtil.stitch_quad_strip(acc, outer_start, n, inner_cols)

	if cap_start:
		_append_half_pipe_end_cap(acc, run_samples[0], wall_h, true)
	if cap_end:
		_append_half_pipe_end_cap(acc, run_samples[n - 1], wall_h, false)


static func _append_half_pipe_end_cap(
	acc: TrackMeshUtil.MeshAccum,
	smp: SimTypes.TrackSampleData,
	wall_h: float,
	is_start: bool
) -> void:
	var center: Vector3 = smp.pos + smp.right * smp.width_offset
	var hw_in: float = smp.half_width
	var hw_out: float = smp.half_width + LIP_OUT_WIDTH
	var cap_n: Vector3 = -smp.tangent if is_start else smp.tangent
	var col := Color(0.74, 0.74, 0.74, 0.30)
	var inner_pts: Array[Vector3] = []
	var outer_pts: Array[Vector3] = []
	for j in range(HALF_PIPE_SEGMENTS + 1):
		var u: float = (float(j) / float(HALF_PIPE_SEGMENTS)) * 2.0 - 1.0
		var u_abs: float = absf(u)
		inner_pts.append(center + smp.right * (u * hw_in) + smp.normal * _half_pipe_inner_y(u_abs, wall_h))
		var y_out: float = _half_pipe_inner_y(u_abs, wall_h - LIP_DROP_HEIGHT) - SHELL_THICKNESS * (1.0 - 0.35 * u_abs)
		outer_pts.append(center + smp.right * (u * hw_out) + smp.normal * y_out)

	for j in range(HALF_PIPE_SEGMENTS):
		var i0: int = acc.push_vertex(inner_pts[j], cap_n, Vector2(0.0, 0.0), col)
		var i1: int = acc.push_vertex(inner_pts[j + 1], cap_n, Vector2(1.0, 0.0), col)
		var o1: int = acc.push_vertex(outer_pts[j + 1], cap_n, Vector2(1.0, 1.0), col)
		var o0: int = acc.push_vertex(outer_pts[j], cap_n, Vector2(0.0, 1.0), col)
		if is_start:
			acc.push_quad_cw(i0, i1, o1, o0)
		else:
			acc.push_quad_cw(i0, o0, o1, i1)


static func _append_clear_ramp_run(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	wall_h: float,
	cap_start: bool,
	cap_end: bool
) -> void:
	var n: int = run_samples.size()
	if n < 2:
		return
	var clear_h: float = wall_h * 0.92
	var floor_col := Color(0.90, 0.97, 1.0, 0.20)
	var wall_col := Color(0.94, 0.99, 1.0, 0.92)
	var rim_col := Color(0.98, 1.0, 1.0, 1.0)

	# 1. Flat clear acrylic floor top (left -> right, +normal).
	var top_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var center: Vector3 = smp.pos + smp.right * smp.width_offset
		var hw: float = smp.half_width
		var v_coord: float = smp.s * 0.45
		acc.push_vertex(center - smp.right * hw, smp.normal, Vector2(0.0, v_coord), floor_col)
		acc.push_vertex(center + smp.right * hw, smp.normal, Vector2(1.0, v_coord), floor_col)
	TrackMeshUtil.stitch_quad_strip(acc, top_start, n, 2)

	# 2. Flat clear acrylic underside (right -> left, -normal) — hero view for under-track shot.
	var bot_start: int = acc.verts.size()
	for i in range(n):
		var smp := run_samples[i]
		var center: Vector3 = smp.pos + smp.right * smp.width_offset
		var hw_ext: float = smp.half_width + CLEAR_WALL_THICKNESS
		var v_coord: float = smp.s * 0.45
		var p_r: Vector3 = center + smp.right * hw_ext - smp.normal * CLEAR_FLOOR_THICKNESS
		var p_l: Vector3 = center - smp.right * hw_ext - smp.normal * CLEAR_FLOOR_THICKNESS
		acc.push_vertex(p_r, -smp.normal, Vector2(1.0, v_coord), floor_col)
		acc.push_vertex(p_l, -smp.normal, Vector2(0.0, v_coord), floor_col)
	TrackMeshUtil.stitch_quad_strip(acc, bot_start, n, 2)

	# 3. Crisp vertical clear acrylic sidewalls (left & right).
	for side in [-1.0, 1.0]:
		# Outer face, top lip, inner face stitched cleanly.
		var w_start: int = acc.verts.size()
		for i in range(n):
			var smp := run_samples[i]
			var center: Vector3 = smp.pos + smp.right * smp.width_offset
			var hw: float = smp.half_width
			var v_coord: float = smp.s * 0.45
			var x_in: float = side * hw
			var x_out: float = side * (hw + CLEAR_WALL_THICKNESS)
			var p_ob: Vector3 = center + smp.right * x_out - smp.normal * CLEAR_FLOOR_THICKNESS
			var p_ot: Vector3 = center + smp.right * x_out + smp.normal * clear_h
			var p_it: Vector3 = center + smp.right * x_in + smp.normal * clear_h
			var p_ib: Vector3 = center + smp.right * x_in
			var n_out: Vector3 = (smp.right * side).normalized()
			var n_in: Vector3 = -n_out
			if side < 0.0:
				# Clockwise in (right, up): outer-bot -> outer-top -> inner-top -> inner-bot.
				acc.push_vertex(p_ob, n_out, Vector2(0.0, v_coord), wall_col)
				acc.push_vertex(p_ot, n_out, Vector2(0.35, v_coord), rim_col)
				acc.push_vertex(p_it, n_in, Vector2(0.65, v_coord), rim_col)
				acc.push_vertex(p_ib, n_in, Vector2(1.0, v_coord), wall_col)
			else:
				# Clockwise in (right, up): inner-bot -> inner-top -> outer-top -> outer-bot.
				acc.push_vertex(p_ib, n_in, Vector2(0.0, v_coord), wall_col)
				acc.push_vertex(p_it, n_in, Vector2(0.35, v_coord), rim_col)
				acc.push_vertex(p_ot, n_out, Vector2(0.65, v_coord), rim_col)
				acc.push_vertex(p_ob, n_out, Vector2(1.0, v_coord), wall_col)
		TrackMeshUtil.stitch_quad_strip(acc, w_start, n, 4)

	if cap_start:
		_append_clear_end_cap(acc, run_samples[0], clear_h, true)
	if cap_end:
		_append_clear_end_cap(acc, run_samples[n - 1], clear_h, false)


static func _append_clear_end_cap(
	acc: TrackMeshUtil.MeshAccum,
	smp: SimTypes.TrackSampleData,
	clear_h: float,
	is_start: bool
) -> void:
	var center: Vector3 = smp.pos + smp.right * smp.width_offset
	var hw: float = smp.half_width
	var hw_ext: float = hw + CLEAR_WALL_THICKNESS
	var cap_n: Vector3 = -smp.tangent if is_start else smp.tangent
	var col := Color(0.95, 0.99, 1.0, 0.95)

	# Floor slab cap.
	var f0: int = acc.push_vertex(center - smp.right * hw_ext, cap_n, Vector2(0.0, 0.0), col)
	var f1: int = acc.push_vertex(center + smp.right * hw_ext, cap_n, Vector2(1.0, 0.0), col)
	var f2: int = acc.push_vertex(center + smp.right * hw_ext - smp.normal * CLEAR_FLOOR_THICKNESS, cap_n, Vector2(1.0, 1.0), col)
	var f3: int = acc.push_vertex(center - smp.right * hw_ext - smp.normal * CLEAR_FLOOR_THICKNESS, cap_n, Vector2(0.0, 1.0), col)
	if is_start:
		acc.push_quad_cw(f0, f1, f2, f3)
	else:
		acc.push_quad_cw(f0, f3, f2, f1)

	# Sidewall end caps.
	for side in [-1.0, 1.0]:
		var x0: float = side * hw if side > 0.0 else side * hw_ext
		var x1: float = side * hw_ext if side > 0.0 else side * hw
		var w0: int = acc.push_vertex(center + smp.right * x0 + smp.normal * clear_h, cap_n, Vector2(0.0, 0.0), col)
		var w1: int = acc.push_vertex(center + smp.right * x1 + smp.normal * clear_h, cap_n, Vector2(1.0, 0.0), col)
		var w2: int = acc.push_vertex(center + smp.right * x1, cap_n, Vector2(1.0, 1.0), col)
		var w3: int = acc.push_vertex(center + smp.right * x0, cap_n, Vector2(0.0, 1.0), col)
		if is_start:
			acc.push_quad_cw(w0, w1, w2, w3)
		else:
			acc.push_quad_cw(w0, w3, w2, w1)


static func _append_water_ribbon_run(
	acc: TrackMeshUtil.MeshAccum,
	run_samples: Array[SimTypes.TrackSampleData],
	wall_h: float,
	is_clear: bool,
	append_exit_waterfall: bool
) -> void:
	var n: int = run_samples.size()
	if n < 2:
		return
	const WATER_COLS: int = 5
	var width_frac: float = 0.94 if is_clear else 0.86
	var start_v: int = acc.verts.size()
	var total_rows: int = n + (4 if append_exit_waterfall else 0)

	for i in range(n):
		var smp := run_samples[i]
		var center: Vector3 = smp.pos + smp.right * smp.width_offset
		var hw: float = smp.half_width * width_frac
		var v_coord: float = smp.s * 0.55
		for j in range(WATER_COLS):
			var u_01: float = float(j) / float(WATER_COLS - 1)
			var u: float = u_01 * 2.0 - 1.0
			var u_abs: float = absf(u)
			var y_h: float = WATER_FLOOR_OFFSET
			if not is_clear:
				y_h = _half_pipe_inner_y(u_abs * width_frac, wall_h) + WATER_FLOOR_OFFSET
			else:
				# Slight meniscus lift at the clear sidewalls.
				y_h = WATER_FLOOR_OFFSET + pow(u_abs, 3.0) * 0.035
			var pt: Vector3 = center + smp.right * (u * hw) + smp.normal * y_h
			var foam_a: float = 0.25 if (i == 0 and smp.s < 0.5) else 0.0
			acc.push_vertex(pt, smp.normal, Vector2(u_01, v_coord), Color(1.0, 1.0, 1.0, foam_a))

	# Graceful rushing waterfall cascade pouring off the final ramp lip into the tank!
	if append_exit_waterfall:
		var last_smp := run_samples[n - 1]
		var base_center: Vector3 = last_smp.pos + last_smp.right * last_smp.width_offset
		var base_hw: float = last_smp.half_width * width_frac
		var base_v: float = last_smp.s * 0.55
		var horiz_fwd: Vector3 = Vector3(last_smp.tangent.x, 0.0, last_smp.tangent.z)
		horiz_fwd = horiz_fwd.normalized() if horiz_fwd.length_squared() > 1e-4 else last_smp.tangent
		for step in range(1, 5):
			var frac: float = float(step) / 4.0
			var fwd_d: float = 0.58 * frac
			var drop_y: float = -0.56 * frac * frac
			var row_center: Vector3 = base_center + horiz_fwd * fwd_d + Vector3.UP * drop_y
			var row_nrm: Vector3 = (last_smp.normal.lerp(horiz_fwd, frac * 0.65)).normalized()
			var spread_hw: float = base_hw * (1.0 + frac * 0.10)
			for j in range(WATER_COLS):
				var u_01: float = float(j) / float(WATER_COLS - 1)
				var u: float = u_01 * 2.0 - 1.0
				var pt: Vector3 = row_center + last_smp.right * (u * spread_hw) + last_smp.normal * WATER_FLOOR_OFFSET
				var foam_a: float = clampf(0.35 + frac * 0.60, 0.0, 1.0)
				acc.push_vertex(pt, row_nrm, Vector2(u_01, base_v + fwd_d * 0.55), Color(1.0, 1.0, 1.0, foam_a))

	TrackMeshUtil.stitch_quad_strip(acc, start_v, total_rows, WATER_COLS)


func _append_chunk_props(
	out: ChunkBuildOutput,
	course: SimTypes.TrackCourseData,
	slice: SimTypes.TrackChunkSliceData,
	split_s: float,
	blueprint: LocationBlueprint.LocationSpatialBlueprint,
	parent_circuit: SimTypes.TrackCourseData
) -> void:
	var supports: PropBatch = out.get_or_create_batch(LAYER_CHUTE_SUPPORTS)
	var seams: PropBatch = out.get_or_create_batch(LAYER_CHUTE_SEAMS)
	var smp_scratch := SimTypes.TrackSampleData.new()

	var base_floor_y: float = blueprint.floor_y if blueprint != null else 0.0
	var support_style: String = blueprint.support_style if blueprint != null else "default"
	var foot_embed: float = 0.25 if (support_style == "cinder-blocks" or support_style == "indoor-blocks") else 4.5
	var support_col := Color("#FFFFFF") if support_style == "cinder-blocks" else Color("#5E7D9E")

	# 1. Stage-grounded supports (`cinder-blocks` on backyard, indoor risers on bedroom, piers on sea).
	var first_sup_s: float = maxf(2.5, ceil((slice.s_start - 1e-4) / SUPPORT_SPACING_M) * SUPPORT_SPACING_M)
	var sup_end: float = slice.s_end - 0.5 if course.is_endless() else minf(slice.s_end, course.total_length - 3.5)
	var ps: float = first_sup_s
	while ps < sup_end - 1e-4:
		TrackGeometry.sample_track_at_s_into(course, ps, smp_scratch)
		if not smp_scratch.is_gap and not smp_scratch.is_loop:
			var deck_center: Vector3 = smp_scratch.pos + smp_scratch.right * smp_scratch.width_offset
			var blocked: bool = (
				parent_circuit != null
				and TrackMeshUtil.is_point_inside_course_deck(deck_center, parent_circuit, 1.5)
			)
			var ground_y: float = _resolve_support_ground_y(deck_center, base_floor_y, blueprint)
			var top_y: float = deck_center.y - SHELL_THICKNESS - 0.06
			if not blocked and top_y > ground_y + 0.35:
				var total_h: float = (top_y - ground_y) + foot_embed
				var col_pos := Vector3(deck_center.x, top_y - total_h * 0.5, deck_center.z)
				var yaw_basis: Basis = _horizontal_yaw_basis(smp_scratch.tangent)
				var scale_x: float = clampf(smp_scratch.half_width * 1.15, 0.78, 2.2)
				var xf := Transform3D(TrackMeshUtil.scale_basis_local(yaw_basis, Vector3(scale_x, total_h, 0.92)), col_pos)
				supports.append_item(xf, support_col, true)
		ps += SUPPORT_SPACING_M

	# 2. Trough joint bracket collars every SEAM_SPACING_M + hero transition collar at s_split.
	var first_seam_s: float = maxf(SEAM_SPACING_M, ceil((slice.s_start - 1e-4) / SEAM_SPACING_M) * SEAM_SPACING_M)
	var seam_end: float = slice.s_end - 0.5 if course.is_endless() else minf(slice.s_end, course.total_length - 1.5)
	var ss: float = first_seam_s
	while ss < seam_end - 1e-4:
		if absf(ss - split_s) > 1.8:
			TrackGeometry.sample_track_at_s_into(course, ss, smp_scratch)
			if not smp_scratch.is_gap:
				var b: Basis = TrackMeshUtil.sample_basis(smp_scratch)
				var mp: Vector3 = smp_scratch.pos + smp_scratch.right * smp_scratch.width_offset
				var seam_col := Color("#94A3B8") if ss > split_s else Color("#334155")
				seams.append_item(Transform3D(b, mp), seam_col, true)
		ss += SEAM_SPACING_M

	if is_finite(split_s) and split_s >= slice.s_start - 1e-4 and split_s < slice.s_end - 1e-4:
		TrackGeometry.sample_track_at_s_into(course, split_s, smp_scratch)
		if not smp_scratch.is_gap:
			var sb: Basis = TrackMeshUtil.sample_basis(smp_scratch)
			var sp: Vector3 = smp_scratch.pos + smp_scratch.right * smp_scratch.width_offset
			# Slightly beefier bright-steel transition collar bridging dark half-pipe to clear acrylic.
			var collar_b := TrackMeshUtil.scale_basis_local(sb, Vector3(1.04, 1.04, 1.65))
			seams.append_item(Transform3D(collar_b, sp), Color("#64748B"), true)


static func _resolve_support_ground_y(
	deck_center: Vector3,
	base_floor_y: float,
	blueprint: LocationBlueprint.LocationSpatialBlueprint
) -> float:
	if blueprint == null:
		return base_floor_y
	var ground_y: float = base_floor_y
	for obs in blueprint.obstacles:
		if obs == null or obs.kind != "floor":
			continue
		if absf(deck_center.x - obs.center.x) <= obs.half_extents.x and absf(deck_center.z - obs.center.z) <= obs.half_extents.z:
			var obs_top: float = obs.center.y + obs.half_extents.y
			if obs_top <= deck_center.y - 0.25:
				ground_y = maxf(ground_y, obs_top)
	return ground_y


static func _horizontal_yaw_basis(tangent: Vector3) -> Basis:
	var fwd := Vector3(tangent.x, 0.0, tangent.z)
	if fwd.length_squared() < 1e-5:
		return Basis.IDENTITY
	fwd = fwd.normalized()
	var right_v: Vector3 = fwd.cross(Vector3.UP).normalized()
	return Basis(-right_v, Vector3.UP, fwd).orthonormalized()


static func build_cinder_block_support_mesh() -> ArrayMesh:
	# Normalized 1.0m-tall stacked concrete cinder-block pier with mortar joints,
	# darker hollow-core recess bands, and a warm cedar timber saddle cradle on top.
	var acc := TrackMeshUtil.MeshAccum.new()
	var concrete_a := Color("#9A9FA6")
	var concrete_b := Color("#888E96")
	var mortar := Color("#6D737B")
	var core_shadow := Color("#4B5158")
	var cedar := Color("#B88450")
	var cedar_trim := Color("#936438")

	const COURSES: int = 5
	var course_h: float = 0.88 / float(COURSES)
	for ci in range(COURSES):
		var cy: float = -0.5 + (float(ci) + 0.5) * course_h
		var rot_alt: bool = (ci & 1) == 1
		var w_x: float = 1.02 if not rot_alt else 0.90
		var w_z: float = 0.62 if not rot_alt else 0.72
		var col: Color = concrete_a if not rot_alt else concrete_b
		acc.add_box(Vector3(0.0, cy, 0.0), Vector3(w_x, course_h * 0.88, w_z), col)
		# Dark recessed mortar seam between courses.
		acc.add_box(Vector3(0.0, cy - course_h * 0.46, 0.0), Vector3(w_x * 0.96, course_h * 0.10, w_z * 0.96), mortar)
		# Hollow cinder-block side shadow indents.
		for side in [-1.0, 1.0]:
			acc.add_box(
				Vector3(side * (w_x * 0.24), cy, 0.0),
				Vector3(w_x * 0.24, course_h * 0.56, w_z + 0.02),
				core_shadow
			)

	# Warm cedar timber shim cradle on top of the cinder stack holding the chute underside.
	acc.add_box(Vector3(0.0, 0.42, 0.0), Vector3(1.18, 0.09, 0.56), cedar)
	for side in [-1.0, 1.0]:
		acc.add_box(Vector3(side * 0.52, 0.475, 0.0), Vector3(0.14, 0.05, 0.52), cedar_trim)

	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_seam_collar_mesh(hw: float, wall_h: float) -> ArrayMesh:
	# Slim galvanized/dark-steel U-bracket collar wrapping under the chute & clamping the outer lips.
	var acc := TrackMeshUtil.MeshAccum.new()
	var bracket := Color("#E2E8F0")
	var bolt := Color("#CBD5E1")
	var hw_out: float = hw + LIP_OUT_WIDTH + 0.04
	acc.add_box(Vector3(0.0, -SHELL_THICKNESS - 0.04, 0.0), Vector3(hw_out * 2.0, 0.08, 0.26), bracket)
	for side in [-1.0, 1.0]:
		var sx: float = side * (hw_out + 0.03)
		acc.add_box(Vector3(sx, wall_h * 0.46, 0.0), Vector3(0.08, wall_h + 0.14, 0.24), bracket)
		acc.add_box(Vector3(sx + side * 0.04, wall_h * 0.72, 0.0), Vector3(0.06, 0.10, 0.12), bolt)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_watering_can_mesh(hw: float, wall_h: float) -> ArrayMesh:
	# Classic green garden watering can perched on a timber stand beside the start mouth,
	# tilted inward so its brass rose spout pours continuously into the top of the chute.
	var acc := TrackMeshUtil.MeshAccum.new()
	var can_green := Color("#3B7F4C")
	var can_dark := Color("#2A5E37")
	var brass_rose := Color("#D1B67A")
	var wood_stand := Color("#8B5E3C")

	# Compact side timber stand outside the left rim (+X in sample_basis is -right, so use +X for left side).
	var side_x: float = hw + 0.82
	acc.add_box(Vector3(side_x, 0.18, -0.45), Vector3(0.76, 0.92, 0.76), wood_stand)
	acc.add_box(Vector3(side_x, 0.68, -0.45), Vector3(0.86, 0.08, 0.86), Color("#A6754B"))

	# Tilted watering can body leaning toward the chute center (-X).
	var tilt := Basis(Vector3.FORWARD, 0.46)
	var can_pos := Vector3(side_x - 0.06, wall_h + 0.78, -0.35)
	var can_xf := Transform3D(tilt, can_pos)
	acc.add_cylinder(0.32, 0.36, 0.68, 12, can_green, can_xf, true)
	acc.add_cylinder(0.34, 0.34, 0.05, 12, can_dark, can_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.33, 0.0)), true)
	acc.add_cylinder(0.37, 0.37, 0.05, 12, can_dark, can_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.32, 0.0)), true)

	# Rear loop handle & top carry arch.
	acc.add_box(Vector3(0.38, 0.04, 0.0), Vector3(0.07, 0.44, 0.08), can_dark, can_xf)
	acc.add_box(Vector3(0.24, 0.24, 0.0), Vector3(0.30, 0.07, 0.08), can_dark, can_xf)
	acc.add_box(Vector3(0.24, -0.18, 0.0), Vector3(0.30, 0.07, 0.08), can_dark, can_xf)
	acc.add_box(Vector3(0.0, 0.46, 0.0), Vector3(0.46, 0.06, 0.07), can_dark, can_xf)

	# Long angled pouring spout reaching over the chute mouth + flared brass rose head.
	var spout_xf := can_xf * Transform3D(Basis(Vector3.FORWARD, 0.78), Vector3(-0.56, 0.14, 0.0))
	acc.add_cylinder(0.045, 0.09, 0.88, 10, can_green, spout_xf, true)
	var rose_xf := spout_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.48, 0.0))
	acc.add_cylinder(0.14, 0.05, 0.13, 12, brass_rose, rose_xf, true)

	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


static func build_water_pour_arc_mesh(hw: float, wall_h: float) -> ArrayMesh:
	# Animated translucent water stream arching cleanly out of the watering-can rose
	# into the center of the chute start mouth, plus a frothy splash pool disc.
	var acc := TrackMeshUtil.MeshAccum.new()
	var side_x: float = hw + 0.82
	var start_pt := Vector3(side_x - 0.92, wall_h + 0.66, -0.35)
	var end_pt := Vector3(0.0, WATER_FLOOR_OFFSET + 0.04, 0.25)

	const ARC_STEPS: int = 8
	const ARC_COLS: int = 4
	var strip_start: int = acc.verts.size()
	for i in range(ARC_STEPS + 1):
		var t: float = float(i) / float(ARC_STEPS)
		var p: Vector3 = start_pt.lerp(end_pt, t)
		# Parabolic gravity arc peaking gently near the spout exit.
		p.y += sin(t * PI) * 0.24
		var width_r: float = lerpf(0.09, minf(hw * 0.65, 0.46), t)
		var v_coord: float = t * 2.2
		for j in range(ARC_COLS):
			var u_01: float = float(j) / float(ARC_COLS - 1)
			var u: float = u_01 * 2.0 - 1.0
			var pt := Vector3(p.x, p.y, p.z + u * width_r)
			var foam_a: float = clampf(0.28 + t * 0.62, 0.0, 1.0)
			acc.push_vertex(pt, Vector3.UP, Vector2(u_01, v_coord), Color(1.0, 1.0, 1.0, foam_a))
	TrackMeshUtil.stitch_quad_strip(acc, strip_start, ARC_STEPS + 1, ARC_COLS)

	# Frothy splash pool ring right where the pour hits the chute mouth.
	var pool_r: float = minf(hw * 0.72, 0.56)
	var p0: int = acc.push_vertex(Vector3(-pool_r, WATER_FLOOR_OFFSET + 0.04, -0.15), Vector3.UP, Vector2(0.0, 0.0), Color(1.0, 1.0, 1.0, 0.92))
	var p1: int = acc.push_vertex(Vector3(pool_r, WATER_FLOOR_OFFSET + 0.04, -0.15), Vector3.UP, Vector2(1.0, 0.0), Color(1.0, 1.0, 1.0, 0.92))
	var p2: int = acc.push_vertex(Vector3(pool_r, WATER_FLOOR_OFFSET + 0.04, 0.95), Vector3.UP, Vector2(1.0, 1.0), Color(1.0, 1.0, 1.0, 0.55))
	var p3: int = acc.push_vertex(Vector3(-pool_r, WATER_FLOOR_OFFSET + 0.04, 0.95), Vector3.UP, Vector2(0.0, 1.0), Color(1.0, 1.0, 1.0, 0.55))
	acc.push_quad_cw(p0, p1, p2, p3)

	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh

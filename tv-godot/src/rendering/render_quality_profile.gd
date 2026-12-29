class_name RenderQualityProfile extends RefCounted
## Detached, location-agnostic and mode-agnostic 2-axis quality profile.
## Axis 1 — GPU Visual Tier (`low`/`ultra-low`, `performance`, `medium`/`balanced`, `high`, `ultra`)
##          controls resolution scale, MSAA, shadows, bloom/glow, clearcoat, ocean detail, & lit shading.
## Axis 2 — CPU Simulation Budget (`web-light` vs `native-full`)
##          controls physics tick rate, max substeps, AI tick divider, active car cap, & default FPS cap.

const TIER_ULTRA: String = "ultra"
const TIER_HIGH: String = "high"
const TIER_BALANCED: String = "balanced"
const TIER_PERFORMANCE: String = "performance"
const TIER_ULTRA_LOW: String = "ultra-low"

const LEVEL_HIGH: int = 0
const LEVEL_BALANCED: int = 1
const LEVEL_PERFORMANCE: int = 2
const LEVEL_ULTRA_LOW: int = 3
const LEVEL_ULTRA: int = 4

const CPU_PROFILE_WEB_LIGHT: String = "web-light"
const CPU_PROFILE_NATIVE_FULL: String = "native-full"

## 1080p 3D pixel ceiling for mobile/Android TV GPUs so 4K TVs never choke rendering
## 8.3M 3D pixels/frame while CanvasLayer 2D UI stays at native 4K resolution.
const MOBILE_TV_MAX_3D_PIXELS: int = 1920 * 1080
## 576p 3D pixel ceiling for low-end TV SoCs (Mali-G31/G52/G57/450, PowerVR GE83xx, <=4 cores)
## so Auto mode locks near 60 FPS with zero hitches while keeping 2D UI crisp at native 1080p/4K.
const LOW_END_TV_MAX_3D_PIXELS: int = 1024 * 576
const MIN_EFFECTIVE_SCALE: float = 0.45

const LOW_END_GPU_TOKENS: PackedStringArray = [
	"mali-g31",
	"mali-g52",
	"mali-g57",
	"mali-450",
	"mali-400",
	"mali-t",
	"powervr",
	"ge83",
	"adreno 3",
	"adreno 4",
	"adreno 5",
]

const HIGH_END_GPU_TOKENS: PackedStringArray = [
	"nvidia",
	"geforce",
	"rtx",
	"gtx",
	"radeon rx",
	"radeon pro",
	"apple m1",
	"apple m2",
	"apple m3",
	"apple m4",
	"intel arc",
	"adreno 7",
	"adreno 8",
]

const SOFTWARE_GPU_TOKENS: PackedStringArray = [
	"swiftshader",
	"llvmpipe",
	"software",
	"basic render",
	"subzero",
]

# Axis 1: GPU Visual Tier
var level_index: int = LEVEL_HIGH
var tier_name: String = TIER_HIGH
var render_scale: float = 1.0
var max_dpr: float = 1.0
var msaa_3d: int = Viewport.MSAA_2X
var shadows_enabled: bool = false
var directional_shadow_atlas_size: int = 0
var positional_shadow_atlas_size: int = 0
var shadow_max_distance: float = 0.0
var glow_enabled: bool = true
var clearcoat_enabled: bool = true
var rich_shading_enabled: bool = false
var force_opaque_track: bool = false
var ibl_enabled: bool = false
var cascaded_shadows_enabled: bool = false
var ssao_enabled: bool = false
var pbr_track_enabled: bool = false
var pbr_cars_enabled: bool = false
## Generic 0..3 environment shader/decor detail level (0=fast, 1=balanced, 2=full, 3=ultra).
var env_detail_level: int = 2
var particle_budget_scale: float = 1.0
var disable_pose_interp: bool = false
var audio_max_frames_per_tick: int = 1024

# Axis 2: CPU Simulation Budget
var cpu_profile: String = CPU_PROFILE_NATIVE_FULL
var max_physics_substeps: int = 8
var physics_hz: float = 120.0
var ai_tick_divider: int = 2
var max_active_cars: int = 16
var default_fps_cap: int = 0


static func resolve_cpu_profile(cpu_profile_override: String = "") -> String:
	var clean: String = cpu_profile_override.strip_edges().to_lower()
	if clean == CPU_PROFILE_WEB_LIGHT or clean == CPU_PROFILE_NATIVE_FULL:
		return clean
	return CPU_PROFILE_WEB_LIGHT if OS.has_feature("web") else CPU_PROFILE_NATIVE_FULL


static func for_level(
	level: int,
	is_mobile_tv: bool = false,
	cpu_profile_override: String = ""
) -> RenderQualityProfile:
	var p := RenderQualityProfile.new()
	var clamped: int = clampi(level, LEVEL_HIGH, LEVEL_ULTRA)
	p.level_index = clamped
	p.positional_shadow_atlas_size = 0
	p.disable_pose_interp = false
	p.cpu_profile = resolve_cpu_profile(cpu_profile_override)

	var is_gl_compat: bool = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var adapter_lower: String = RenderingServer.get_video_adapter_name().strip_edges().to_lower()
	var is_sw_gpu: bool = is_software_renderer(adapter_lower)
	var disable_msaa_std: bool = is_mobile_tv or is_gl_compat or is_sw_gpu

	var can_use_pbr: bool = not is_sw_gpu
	var can_use_csm: bool = not is_gl_compat and not (is_mobile_tv and is_low_end_tv_hardware(adapter_lower))

	if clamped == LEVEL_ULTRA:
		p.tier_name = TIER_ULTRA
		p.render_scale = 1.0 if is_mobile_tv else 1.25
		p.max_dpr = 1.0 if is_mobile_tv else 2.0
		p.msaa_3d = Viewport.MSAA_DISABLED if disable_msaa_std else Viewport.MSAA_2X
		p.shadows_enabled = true
		p.directional_shadow_atlas_size = 2048
		p.shadow_max_distance = 110.0
		p.glow_enabled = true
		p.clearcoat_enabled = true
		p.rich_shading_enabled = true
		p.force_opaque_track = false
		p.ibl_enabled = can_use_pbr
		p.cascaded_shadows_enabled = can_use_csm
		p.ssao_enabled = not is_gl_compat
		p.pbr_track_enabled = can_use_pbr
		p.pbr_cars_enabled = can_use_pbr
		p.env_detail_level = 3
		p.particle_budget_scale = 1.0
		p.audio_max_frames_per_tick = 1024
	elif clamped == LEVEL_HIGH:
		p.tier_name = TIER_HIGH
		p.render_scale = 1.0
		p.max_dpr = 1.0 if is_mobile_tv else 1.5
		p.msaa_3d = Viewport.MSAA_DISABLED if disable_msaa_std else Viewport.MSAA_2X
		p.shadows_enabled = not is_mobile_tv
		p.directional_shadow_atlas_size = 0 if is_mobile_tv else 1024
		p.shadow_max_distance = 0.0 if is_mobile_tv else 85.0
		p.glow_enabled = not is_mobile_tv
		p.clearcoat_enabled = not is_mobile_tv
		p.rich_shading_enabled = not is_mobile_tv
		p.force_opaque_track = false
		p.ibl_enabled = can_use_pbr
		p.cascaded_shadows_enabled = can_use_csm
		p.ssao_enabled = false
		p.pbr_track_enabled = can_use_pbr
		p.pbr_cars_enabled = can_use_pbr
		p.env_detail_level = 1 if is_mobile_tv else 2
		p.particle_budget_scale = 0.85 if is_mobile_tv else 1.0
		p.audio_max_frames_per_tick = 768 if is_mobile_tv else 1024
	elif clamped == LEVEL_BALANCED:
		p.tier_name = TIER_BALANCED
		p.render_scale = 0.85
		p.max_dpr = 1.0
		p.msaa_3d = Viewport.MSAA_DISABLED if disable_msaa_std else Viewport.MSAA_2X
		p.shadows_enabled = false
		p.directional_shadow_atlas_size = 0
		p.shadow_max_distance = 0.0
		p.glow_enabled = false
		p.clearcoat_enabled = false
		p.rich_shading_enabled = false
		p.force_opaque_track = false
		p.ibl_enabled = can_use_pbr
		p.cascaded_shadows_enabled = false
		p.ssao_enabled = false
		p.pbr_track_enabled = can_use_pbr
		p.pbr_cars_enabled = can_use_pbr
		p.env_detail_level = 1
		p.particle_budget_scale = 0.72
		p.audio_max_frames_per_tick = 640
	elif clamped == LEVEL_PERFORMANCE:
		p.tier_name = TIER_PERFORMANCE
		p.render_scale = 0.75
		p.max_dpr = 1.0
		p.msaa_3d = Viewport.MSAA_DISABLED
		p.shadows_enabled = false
		p.directional_shadow_atlas_size = 0
		p.shadow_max_distance = 0.0
		p.glow_enabled = false
		p.clearcoat_enabled = false
		p.rich_shading_enabled = false
		p.force_opaque_track = true
		p.ibl_enabled = false
		p.cascaded_shadows_enabled = false
		p.ssao_enabled = false
		p.pbr_track_enabled = false
		p.pbr_cars_enabled = false
		p.env_detail_level = 0
		p.particle_budget_scale = 0.52
		p.audio_max_frames_per_tick = 512
	else:
		p.tier_name = TIER_ULTRA_LOW
		p.render_scale = 0.48
		p.max_dpr = 1.0
		p.msaa_3d = Viewport.MSAA_DISABLED
		p.shadows_enabled = false
		p.directional_shadow_atlas_size = 0
		p.shadow_max_distance = 0.0
		p.glow_enabled = false
		p.clearcoat_enabled = false
		p.rich_shading_enabled = false
		p.force_opaque_track = true
		p.ibl_enabled = false
		p.cascaded_shadows_enabled = false
		p.ssao_enabled = false
		p.pbr_track_enabled = false
		p.pbr_cars_enabled = false
		p.env_detail_level = 0
		p.particle_budget_scale = 0.35
		p.audio_max_frames_per_tick = 448

	_apply_cpu_budget(p, is_mobile_tv)
	return p


static func _apply_cpu_budget(p: RenderQualityProfile, is_mobile_tv: bool) -> void:
	if p.cpu_profile == CPU_PROFILE_WEB_LIGHT:
		p.physics_hz = 60.0
		p.max_physics_substeps = 3
		p.ai_tick_divider = 3
		p.default_fps_cap = 60
		p.max_active_cars = 8 if p.level_index == LEVEL_ULTRA_LOW else (10 if p.level_index == LEVEL_PERFORMANCE else 16)
		return

	p.default_fps_cap = 0
	if p.level_index == LEVEL_ULTRA_LOW:
		p.physics_hz = 60.0
		p.max_physics_substeps = 2 if is_mobile_tv else 3
		p.ai_tick_divider = 3
		p.max_active_cars = 8
	elif p.level_index == LEVEL_PERFORMANCE:
		p.physics_hz = 60.0
		p.max_physics_substeps = 4
		p.ai_tick_divider = 3
		p.max_active_cars = 10
	elif p.level_index == LEVEL_BALANCED:
		p.physics_hz = 120.0
		p.max_physics_substeps = 6
		p.ai_tick_divider = 2
		p.max_active_cars = 16
	elif p.level_index == LEVEL_HIGH:
		p.physics_hz = 120.0
		p.max_physics_substeps = 6 if is_mobile_tv else 10
		p.ai_tick_divider = 2
		p.max_active_cars = 16
	else:
		p.physics_hz = 120.0
		p.max_physics_substeps = 10
		p.ai_tick_divider = 2
		p.max_active_cars = 16


static func from_tier_name(
	name_str: String,
	is_mobile_tv: bool = false,
	cpu_profile_override: String = ""
) -> RenderQualityProfile:
	var clean := name_str.strip_edges().to_lower()
	if clean == "ultra" or clean == "ultra-gpu":
		return for_level(LEVEL_ULTRA, is_mobile_tv, cpu_profile_override)
	if clean == "low" or clean == "ultra-low" or clean == "software":
		return for_level(LEVEL_ULTRA_LOW, is_mobile_tv, cpu_profile_override)
	if clean == "performance":
		return for_level(LEVEL_PERFORMANCE, is_mobile_tv, cpu_profile_override)
	if clean == "medium" or clean == "balanced":
		return for_level(LEVEL_BALANCED, is_mobile_tv, cpu_profile_override)
	return for_level(LEVEL_HIGH, is_mobile_tv, cpu_profile_override)


static func is_software_renderer(adapter_name: String = "") -> bool:
	var raw_adapter: String = adapter_name if not adapter_name.is_empty() else RenderingServer.get_video_adapter_name()
	var lower_adapter: String = raw_adapter.strip_edges().to_lower()
	for token in SOFTWARE_GPU_TOKENS:
		if lower_adapter.contains(token):
			return true
	return false


static func is_low_end_tv_hardware(adapter_name: String = "", cpu_cores: int = -1) -> bool:
	var raw_adapter: String = adapter_name if not adapter_name.is_empty() else RenderingServer.get_video_adapter_name()
	var lower_adapter: String = raw_adapter.strip_edges().to_lower()
	for token in LOW_END_GPU_TOKENS:
		if lower_adapter.contains(token):
			return true
	var cores: int = cpu_cores if cpu_cores > 0 else OS.get_processor_count()
	return cores > 0 and cores <= 4


static func is_high_end_desktop_gpu(adapter_name: String = "") -> bool:
	var raw_adapter: String = adapter_name if not adapter_name.is_empty() else RenderingServer.get_video_adapter_name()
	var lower_adapter: String = raw_adapter.strip_edges().to_lower()
	if lower_adapter.is_empty() or is_software_renderer(lower_adapter):
		return false
	for token in HIGH_END_GPU_TOKENS:
		if lower_adapter.contains(token):
			return true
	return false


static func recommended_start_level(
	is_mobile_tv: bool = false,
	adapter_name: String = "",
	cpu_cores: int = -1
) -> int:
	if is_mobile_tv:
		return LEVEL_PERFORMANCE if is_low_end_tv_hardware(adapter_name, cpu_cores) else LEVEL_HIGH
	if is_high_end_desktop_gpu(adapter_name):
		return LEVEL_ULTRA
	return LEVEL_HIGH


## Computes the effective 3D viewport scale, enforcing a pixel ceiling on 4K mobile/TV screens
## while preserving native resolution for 2D CanvasLayer UI overlays.
static func compute_effective_scale(
	viewport_size: Vector2,
	base_scale: float,
	max_3d_pixels: int = MOBILE_TV_MAX_3D_PIXELS
) -> float:
	var safe_base: float = clampf(base_scale, MIN_EFFECTIVE_SCALE, 2.0)
	if max_3d_pixels <= 0 or viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		return safe_base
	var native_pixels: float = viewport_size.x * viewport_size.y
	var pixel_cap_scale: float = minf(1.0, sqrt(float(max_3d_pixels) / native_pixels))
	if native_pixels > float(MOBILE_TV_MAX_3D_PIXELS):
		return clampf(minf(safe_base, pixel_cap_scale * minf(safe_base, 1.0)), MIN_EFFECTIVE_SCALE, 1.0)
	var eff: float = minf(safe_base, pixel_cap_scale)
	var target_min_pixels: float = float(LOW_END_TV_MAX_3D_PIXELS) * 0.42
	if safe_base < 1.0 and native_pixels * eff * eff < target_min_pixels:
		eff = minf(pixel_cap_scale, sqrt(target_min_pixels / native_pixels))
	return clampf(eff, MIN_EFFECTIVE_SCALE, 1.0)

class_name RenderQualityProfile extends RefCounted
## Detached, location-agnostic and mode-agnostic rendering & simulation quality profile.
## Any future location (room, garden, tracks), run mode (chase, drift, mud), or finish mode
## reads this single profile contract instead of hardcoding device checks or quality tiers.

const TIER_HIGH: String = "high"
const TIER_BALANCED: String = "balanced"
const TIER_PERFORMANCE: String = "performance"
const TIER_ULTRA_LOW: String = "ultra-low"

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

var level_index: int = 0
var tier_name: String = TIER_HIGH
var render_scale: float = 1.0
var msaa_3d: int = Viewport.MSAA_2X
var shadows_enabled: bool = true
var shadow_atlas_size: int = 1024
var directional_shadow_atlas_size: int = 1024
var positional_shadow_atlas_size: int = 0
var shadow_max_distance: float = 95.0
var glow_enabled: bool = true
var clearcoat_enabled: bool = true
var force_opaque_track: bool = false
## Generic 0..2 environment shader/decor detail level (0=fast, 1=balanced, 2=full).
var env_detail_level: int = 2
var particle_budget_scale: float = 1.0
var sky_radiance_size: int = Sky.RADIANCE_SIZE_128
var max_physics_substeps: int = 8
var physics_hz: float = 120.0
var disable_pose_interp: bool = false
var audio_max_frames_per_tick: int = 1024
var max_active_cars: int = 16


static func for_level(level: int, is_mobile_tv: bool = false) -> RenderQualityProfile:
	var p := RenderQualityProfile.new()
	var clamped: int = clampi(level, 0, 3)
	p.level_index = clamped
	p.positional_shadow_atlas_size = 0

	var is_gl_compat: bool = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var disable_msaa: bool = is_mobile_tv or is_gl_compat

	if clamped == 0:
		p.tier_name = TIER_HIGH
		p.render_scale = 1.0
		p.msaa_3d = Viewport.MSAA_DISABLED if disable_msaa else Viewport.MSAA_2X
		p.shadows_enabled = true
		p.directional_shadow_atlas_size = 1024 if is_mobile_tv else 2048
		p.shadow_atlas_size = p.directional_shadow_atlas_size
		p.shadow_max_distance = 90.0 if is_mobile_tv else 105.0
		p.glow_enabled = not is_mobile_tv
		p.clearcoat_enabled = not is_mobile_tv
		p.force_opaque_track = false
		p.env_detail_level = 1 if is_mobile_tv else 2
		p.particle_budget_scale = 0.85 if is_mobile_tv else 1.0
		p.sky_radiance_size = Sky.RADIANCE_SIZE_64 if is_mobile_tv else Sky.RADIANCE_SIZE_128
		p.max_physics_substeps = 6 if is_mobile_tv else 10
		p.physics_hz = 120.0
		p.disable_pose_interp = false
		p.audio_max_frames_per_tick = 768 if is_mobile_tv else 1024
		p.max_active_cars = 16
		return p

	if clamped == 1:
		p.tier_name = TIER_BALANCED
		p.render_scale = 0.85
		p.msaa_3d = Viewport.MSAA_DISABLED if disable_msaa else Viewport.MSAA_2X
		p.shadows_enabled = true
		p.directional_shadow_atlas_size = 1024
		p.shadow_atlas_size = 1024
		p.shadow_max_distance = 80.0
		p.glow_enabled = false
		p.clearcoat_enabled = false
		p.force_opaque_track = false
		p.env_detail_level = 1
		p.particle_budget_scale = 0.72
		p.sky_radiance_size = Sky.RADIANCE_SIZE_64
		p.max_physics_substeps = 6
		p.physics_hz = 120.0
		p.disable_pose_interp = false
		p.audio_max_frames_per_tick = 640
		p.max_active_cars = 16
		return p

	if clamped == 2:
		p.tier_name = TIER_PERFORMANCE
		p.render_scale = 0.75
		p.msaa_3d = Viewport.MSAA_DISABLED
		p.shadows_enabled = false
		p.directional_shadow_atlas_size = 0
		p.shadow_atlas_size = 0
		p.shadow_max_distance = 60.0
		p.glow_enabled = false
		p.clearcoat_enabled = false
		p.force_opaque_track = true
		p.env_detail_level = 0
		p.particle_budget_scale = 0.52
		p.sky_radiance_size = Sky.RADIANCE_SIZE_64
		p.max_physics_substeps = 4
		p.physics_hz = 60.0
		p.disable_pose_interp = false
		p.audio_max_frames_per_tick = 512
		p.max_active_cars = 10
		return p

	p.tier_name = TIER_ULTRA_LOW
	p.render_scale = 0.48
	p.msaa_3d = Viewport.MSAA_DISABLED
	p.shadows_enabled = false
	p.directional_shadow_atlas_size = 0
	p.shadow_atlas_size = 0
	p.shadow_max_distance = 50.0
	p.glow_enabled = false
	p.clearcoat_enabled = false
	p.force_opaque_track = true
	p.env_detail_level = 0
	p.particle_budget_scale = 0.35
	p.sky_radiance_size = Sky.RADIANCE_SIZE_64
	p.max_physics_substeps = 3
	p.physics_hz = 60.0
	p.disable_pose_interp = false
	p.audio_max_frames_per_tick = 448
	p.max_active_cars = 8
	return p


static func from_tier_name(name_str: String, is_mobile_tv: bool = false) -> RenderQualityProfile:
	var clean := name_str.strip_edges().to_lower()
	if clean == "ultra-low" or clean == "tv-low" or clean == "low" or clean == "software":
		return for_level(3, is_mobile_tv)
	if clean == "performance":
		return for_level(2, is_mobile_tv)
	if clean == "balanced" or clean == "medium":
		return for_level(1, is_mobile_tv)
	return for_level(0, is_mobile_tv)


static func is_low_end_tv_hardware(adapter_name: String = "", cpu_cores: int = -1) -> bool:
	var raw_adapter: String = adapter_name if not adapter_name.is_empty() else RenderingServer.get_video_adapter_name()
	var lower_adapter: String = raw_adapter.strip_edges().to_lower()
	for token in LOW_END_GPU_TOKENS:
		if lower_adapter.contains(token):
			return true
	var cores: int = cpu_cores if cpu_cores > 0 else OS.get_processor_count()
	return cores > 0 and cores <= 4


static func recommended_start_level(
	is_mobile_tv: bool = false,
	adapter_name: String = "",
	cpu_cores: int = -1
) -> int:
	if is_mobile_tv and is_low_end_tv_hardware(adapter_name, cpu_cores):
		return 2
	return 0


## Computes the effective 3D viewport scale, enforcing a pixel ceiling on 4K mobile/TV screens
## while preserving native resolution for 2D CanvasLayer UI overlays.
static func compute_effective_scale(
	viewport_size: Vector2,
	base_scale: float,
	max_3d_pixels: int = MOBILE_TV_MAX_3D_PIXELS
) -> float:
	var safe_base: float = clampf(base_scale, MIN_EFFECTIVE_SCALE, 1.0)
	if max_3d_pixels <= 0 or viewport_size.x <= 1.0 or viewport_size.y <= 1.0:
		return safe_base
	var native_pixels: float = viewport_size.x * viewport_size.y
	if native_pixels <= float(max_3d_pixels):
		return safe_base
	var cap_scale: float = sqrt(float(max_3d_pixels) / native_pixels)
	if native_pixels > float(MOBILE_TV_MAX_3D_PIXELS):
		return clampf(minf(safe_base, cap_scale * safe_base), MIN_EFFECTIVE_SCALE, 1.0)
	return clampf(minf(safe_base, cap_scale), MIN_EFFECTIVE_SCALE, 1.0)

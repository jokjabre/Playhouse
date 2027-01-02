class_name CameraOcclusionProber extends RefCounted
## Lightweight analytic ray-vs-obstacle camera occlusion prober.
## Drives per-prop `u_prop_fade` shader uniforms smoothly when an obstacle volume
## sits between the active camera and the focus car (zero PhysicsServer3D dependency).

const MIN_OCCLUDED_FADE: float = 0.16
const FULL_VISIBLE_FADE: float = 1.0
const FADE_OUT_RATE: float = 14.0
const FADE_IN_RATE: float = 5.0
const DEFAULT_RAY_PAD: float = 0.35


class PropEntry extends RefCounted:
	var id: String = ""
	var obstacle: LocationBlueprint.ObstacleVolume = null
	var material: ShaderMaterial = null
	var fade: float = FULL_VISIBLE_FADE
	var occluded: bool = false


var _entries: Array[PropEntry] = []
var _by_id: Dictionary = {}
var _ray_pad: float = DEFAULT_RAY_PAD
var _single_target_buf: PackedVector3Array = PackedVector3Array()


func clear() -> void:
	_entries.clear()
	_by_id.clear()


func set_ray_pad(pad: float) -> void:
	_ray_pad = maxf(0.0, pad)


func register_prop(
	prop_id: String,
	obstacle: LocationBlueprint.ObstacleVolume,
	material: ShaderMaterial = null
) -> void:
	if prop_id.is_empty() or obstacle == null:
		return
	var entry: PropEntry = _by_id.get(prop_id, null)
	if entry == null:
		entry = PropEntry.new()
		entry.id = prop_id
		_entries.append(entry)
		_by_id[prop_id] = entry
	entry.obstacle = obstacle
	entry.material = material
	entry.fade = FULL_VISIBLE_FADE
	entry.occluded = false
	if material != null:
		material.set_shader_parameter(&"u_prop_fade", FULL_VISIBLE_FADE)


func register_blueprint(
	blueprint: LocationBlueprint.LocationSpatialBlueprint,
	materials_by_id: Dictionary = {}
) -> void:
	clear()
	if blueprint == null:
		return
	for i in range(blueprint.obstacles.size()):
		var vol := blueprint.obstacles[i]
		if vol == null or not vol.blocks_camera:
			continue
		var pid: String = vol.id if not vol.id.is_empty() else ("obstacle_%d" % i)
		var mat_v: Variant = materials_by_id.get(pid, null)
		var mat: ShaderMaterial = mat_v as ShaderMaterial if mat_v is ShaderMaterial else null
		register_prop(pid, vol, mat)


func bind_material(prop_id: String, material: ShaderMaterial) -> void:
	var entry: PropEntry = _by_id.get(prop_id, null)
	if entry == null:
		return
	entry.material = material
	if material != null:
		material.set_shader_parameter(&"u_prop_fade", entry.fade)


func get_prop_fade(prop_id: String) -> float:
	var entry: PropEntry = _by_id.get(prop_id, null)
	return entry.fade if entry != null else FULL_VISIBLE_FADE


func is_prop_occluded(prop_id: String) -> bool:
	var entry: PropEntry = _by_id.get(prop_id, null)
	return entry.occluded if entry != null else false


func get_tracked_count() -> int:
	return _entries.size()


## Updates occlusion state and smoothly fades occluding props toward MIN_OCCLUDED_FADE.
## Returns the number of props currently intersecting the camera-to-focus segment.
func update_occlusion(cam_pos: Vector3, focus_pos: Vector3, dt: float) -> int:
	if _single_target_buf.size() != 1:
		_single_target_buf.resize(1)
	_single_target_buf[0] = focus_pos
	return update_occlusion_multi(cam_pos, _single_target_buf, dt)


## Tests all registered obstacles against every sightline segment (cam_pos -> targets[j]).
## Obstacles sharing the same ShaderMaterial fade together whenever any part occludes a target.
func update_occlusion_multi(cam_pos: Vector3, targets: PackedVector3Array, dt: float) -> int:
	var safe_dt: float = maxf(0.0, dt)
	var out_alpha: float = 1.0 - exp(-FADE_OUT_RATE * safe_dt)
	var in_alpha: float = 1.0 - exp(-FADE_IN_RATE * safe_dt)
	var entry_count: int = _entries.size()
	var target_count: int = targets.size()
	var occluded_count: int = 0

	for i in range(entry_count):
		var entry := _entries[i]
		if entry == null or entry.obstacle == null or not entry.obstacle.blocks_camera:
			continue
		var hit: bool = false
		if entry.obstacle.occluder_tier != LocationBlueprint.ObstacleVolume.OCCLUDER_IGNORE:
			for j in range(target_count):
				if entry.obstacle.intersects_segment(cam_pos, targets[j], _ray_pad):
					hit = true
					break
		entry.occluded = hit
		if hit:
			occluded_count += 1

	for i in range(entry_count):
		var entry := _entries[i]
		if entry == null or entry.obstacle == null or not entry.obstacle.blocks_camera:
			continue
		var effective_hit: bool = entry.occluded
		if not effective_hit and entry.material != null:
			for k in range(entry_count):
				var other := _entries[k]
				if other != null and other.material == entry.material and other.occluded:
					effective_hit = true
					break
		var target_fade: float = MIN_OCCLUDED_FADE if effective_hit else FULL_VISIBLE_FADE
		var alpha: float = out_alpha if effective_hit else in_alpha
		var prev_fade: float = entry.fade
		var next_fade: float = lerpf(prev_fade, target_fade, alpha) if safe_dt > 0.0 else prev_fade
		if absf(next_fade - target_fade) < 0.002:
			next_fade = target_fade
		entry.fade = next_fade
		if entry.material != null and absf(next_fade - prev_fade) > 0.0005:
			entry.material.set_shader_parameter(&"u_prop_fade", next_fade)

	return occluded_count


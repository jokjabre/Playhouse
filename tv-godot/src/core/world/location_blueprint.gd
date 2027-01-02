class_name LocationBlueprint extends RefCounted
## Pure RefCounted spatial contract describing a racing location's bounds,
## obstacle clearance volumes, landmark anchors, finale pads, and camera hints.
## Consumed by TrackRouter, TrackCircuitBuilder, CameraModes, and CameraOcclusionProber.


class LocationCameraHints extends RefCounted:
	var distance_scale: float = 1.0
	var height_scale: float = 1.0
	var min_cam_y: float = 2.2
	var max_cam_y: float = 999.0
	var allow_outside_bounds: bool = true
	var camera_bounds_aabb: AABB = AABB()
	var sightline_cutout_enabled: bool = false
	var sightline_cutout_radius: float = 2.6
	var fov_offset_deg: float = 0.0

	func clone() -> LocationCameraHints:
		var out := LocationCameraHints.new()
		out.distance_scale = distance_scale
		out.height_scale = height_scale
		out.min_cam_y = min_cam_y
		out.max_cam_y = max_cam_y
		out.allow_outside_bounds = allow_outside_bounds
		out.camera_bounds_aabb = camera_bounds_aabb
		out.sightline_cutout_enabled = sightline_cutout_enabled
		out.sightline_cutout_radius = sightline_cutout_radius
		out.fov_offset_deg = fov_offset_deg
		return out


class ObstacleVolume extends RefCounted:
	const OCCLUDER_AVOID: int = 0
	const OCCLUDER_ALLOW_DITHER: int = 1
	const OCCLUDER_IGNORE: int = 2

	var id: String = ""
	var kind: String = "aabb" # "aabb" | "cylinder"
	var center: Vector3 = Vector3.ZERO
	var half_extents: Vector3 = Vector3.ONE # Used when kind == "aabb"
	var radius: float = 1.0 # Used when kind == "cylinder"
	var half_height: float = 1.0 # Used when kind == "cylinder"
	var blocks_track: bool = true
	var blocks_camera: bool = true
	var occluder_tier: int = OCCLUDER_AVOID
	var surface_kind: String = "wood" # "wood" | "mattress" | "rug" | "grass" | "hedge" | "paver"

	static func get_surface_props(p_surface_kind: String) -> Vector2:
		match p_surface_kind:
			"mattress": return Vector2(0.52, 0.65)
			"rug": return Vector2(0.24, 0.80)
			"grass": return Vector2(0.26, 0.78)
			"hedge": return Vector2(0.15, 0.88)
			"paver": return Vector2(0.42, 0.50)
			_: return Vector2(0.38, 0.55) # wood

	static func make_aabb(
		p_id: String,
		p_center: Vector3,
		p_half_extents: Vector3,
		p_blocks_track: bool = true,
		p_blocks_camera: bool = true
	) -> ObstacleVolume:
		var vol := ObstacleVolume.new()
		vol.id = p_id
		vol.kind = "aabb"
		vol.center = p_center
		vol.half_extents = Vector3(absf(p_half_extents.x), absf(p_half_extents.y), absf(p_half_extents.z))
		vol.blocks_track = p_blocks_track
		vol.blocks_camera = p_blocks_camera
		return vol

	static func make_cylinder(
		p_id: String,
		p_center: Vector3,
		p_radius: float,
		p_half_height: float,
		p_blocks_track: bool = true,
		p_blocks_camera: bool = true
	) -> ObstacleVolume:
		var vol := ObstacleVolume.new()
		vol.id = p_id
		vol.kind = "cylinder"
		vol.center = p_center
		vol.radius = maxf(0.05, p_radius)
		vol.half_height = maxf(0.05, p_half_height)
		vol.blocks_track = p_blocks_track
		vol.blocks_camera = p_blocks_camera
		return vol

	func get_top_y() -> float:
		return center.y + (half_height if kind == "cylinder" else half_extents.y)

	func get_bottom_y() -> float:
		return center.y - (half_height if kind == "cylinder" else half_extents.y)

	func get_bounding_radius_xz() -> float:
		if kind == "cylinder":
			return radius
		return sqrt(half_extents.x * half_extents.x + half_extents.z * half_extents.z)

	func contains_point(p: Vector3, pad_xz: float = 0.0, pad_y_up: float = 0.0, pad_y_down: float = 0.0) -> bool:
		var hh: float = half_height if kind == "cylinder" else half_extents.y
		if p.y < center.y - hh - pad_y_down or p.y > center.y + hh + pad_y_up:
			return false
		if kind == "cylinder":
			var dx: float = p.x - center.x
			var dz: float = p.z - center.z
			var r_pad: float = radius + pad_xz
			return (dx * dx + dz * dz) <= (r_pad * r_pad)
		return (
			absf(p.x - center.x) <= (half_extents.x + pad_xz)
			and absf(p.z - center.z) <= (half_extents.z + pad_xz)
		)

	## Exact zero-allocation segment intersection test for camera occlusion probing.
	func intersects_segment(a: Vector3, b: Vector3, pad: float = 0.0) -> bool:
		var d: Vector3 = b - a
		var len_sq: float = d.length_squared()
		if len_sq <= 1e-8:
			return contains_point(a, pad, pad, pad)
		if kind == "cylinder":
			return _intersects_segment_cylinder(a, d, pad)
		return _intersects_segment_aabb(a, d, pad)

	func _intersects_segment_aabb(a: Vector3, d: Vector3, pad: float) -> bool:
		var t_min: float = 0.0
		var t_max: float = 1.0
		var min_x: float = center.x - half_extents.x - pad
		var max_x: float = center.x + half_extents.x + pad
		var min_y: float = center.y - half_extents.y - pad
		var max_y: float = center.y + half_extents.y + pad
		var min_z: float = center.z - half_extents.z - pad
		var max_z: float = center.z + half_extents.z + pad

		if absf(d.x) < 1e-7:
			if a.x < min_x or a.x > max_x:
				return false
		else:
			var inv_x: float = 1.0 / d.x
			var tx1: float = (min_x - a.x) * inv_x
			var tx2: float = (max_x - a.x) * inv_x
			t_min = maxf(t_min, minf(tx1, tx2))
			t_max = minf(t_max, maxf(tx1, tx2))
			if t_max < t_min:
				return false

		if absf(d.y) < 1e-7:
			if a.y < min_y or a.y > max_y:
				return false
		else:
			var inv_y: float = 1.0 / d.y
			var ty1: float = (min_y - a.y) * inv_y
			var ty2: float = (max_y - a.y) * inv_y
			t_min = maxf(t_min, minf(ty1, ty2))
			t_max = minf(t_max, maxf(ty1, ty2))
			if t_max < t_min:
				return false

		if absf(d.z) < 1e-7:
			if a.z < min_z or a.z > max_z:
				return false
		else:
			var inv_z: float = 1.0 / d.z
			var tz1: float = (min_z - a.z) * inv_z
			var tz2: float = (max_z - a.z) * inv_z
			t_min = maxf(t_min, minf(tz1, tz2))
			t_max = minf(t_max, maxf(tz1, tz2))
			if t_max < t_min:
				return false

		return t_max >= maxf(0.0, t_min) and t_min <= 1.0

	func _intersects_segment_cylinder(a: Vector3, d: Vector3, pad: float) -> bool:
		var t_min: float = 0.0
		var t_max: float = 1.0
		var min_y: float = center.y - half_height - pad
		var max_y: float = center.y + half_height + pad
		if absf(d.y) < 1e-7:
			if a.y < min_y or a.y > max_y:
				return false
		else:
			var inv_y: float = 1.0 / d.y
			var ty1: float = (min_y - a.y) * inv_y
			var ty2: float = (max_y - a.y) * inv_y
			t_min = maxf(t_min, minf(ty1, ty2))
			t_max = minf(t_max, maxf(ty1, ty2))
			if t_max < t_min:
				return false

		var ox: float = a.x - center.x
		var oz: float = a.z - center.z
		var r_eff: float = radius + pad
		var qa: float = d.x * d.x + d.z * d.z
		var qb: float = 2.0 * (ox * d.x + oz * d.z)
		var qc: float = ox * ox + oz * oz - r_eff * r_eff
		if qa < 1e-8:
			return qc <= 0.0
		var disc: float = qb * qb - 4.0 * qa * qc
		if disc < 0.0:
			return false
		var sqrt_disc: float = sqrt(disc)
		var inv_2a: float = 0.5 / qa
		var t0: float = (-qb - sqrt_disc) * inv_2a
		var t1: float = (-qb + sqrt_disc) * inv_2a
		var overlap_min: float = maxf(t_min, minf(t0, t1))
		var overlap_max: float = minf(t_max, maxf(t0, t1))
		return overlap_max >= overlap_min and overlap_max >= 0.0 and overlap_min <= 1.0


class PoseAnchor extends RefCounted:
	var id: String = ""
	var pos: Vector3 = Vector3.ZERO
	var yaw: float = 0.0 # Radians, consistent with TrackGeometry.BuilderCursor (cos(yaw), 0, sin(yaw))
	var elevation_tags: PackedStringArray = PackedStringArray()

	static func make(
		p_id: String,
		p_pos: Vector3,
		p_yaw: float = 0.0,
		p_elevation_tags: PackedStringArray = PackedStringArray()
	) -> PoseAnchor:
		var a := PoseAnchor.new()
		a.id = p_id
		a.pos = p_pos
		a.yaw = p_yaw
		a.elevation_tags = p_elevation_tags
		return a

	func matches_elevation(elevation_profile: String) -> bool:
		if elevation_tags.is_empty() or elevation_profile.is_empty() or elevation_profile == "any":
			return true
		if elevation_profile == "downhill":
			return elevation_tags.has("elevated")
		if elevation_profile == "flat" or elevation_profile == "rolling":
			return elevation_tags.has("grounded")
		return elevation_tags.has(elevation_profile)


class LandmarkAnchor extends RefCounted:
	var id: String = ""
	var entry_pos: Vector3 = Vector3.ZERO
	var entry_yaw: float = 0.0
	var exit_pos: Vector3 = Vector3.ZERO
	var exit_yaw: float = 0.0
	var clearance_height: float = 3.0
	var priority: float = 1.0
	var required_segments: Array[TrackGeometry.SegmentDef] = []

	static func make(
		p_id: String,
		p_entry_pos: Vector3,
		p_entry_yaw: float,
		p_exit_pos: Vector3,
		p_exit_yaw: float,
		p_priority: float = 1.0,
		p_clearance_height: float = 3.0
	) -> LandmarkAnchor:
		var a := LandmarkAnchor.new()
		a.id = p_id
		a.entry_pos = p_entry_pos
		a.entry_yaw = p_entry_yaw
		a.exit_pos = p_exit_pos
		a.exit_yaw = p_exit_yaw
		a.priority = p_priority
		a.clearance_height = p_clearance_height
		return a


class FinalePadSlot extends RefCounted:
	var id: String = "finale-pad-default"
	var entry_pos: Vector3 = Vector3.ZERO
	var entry_yaw: float = 0.0
	var pad_bounds: AABB = AABB(Vector3(-8.0, 0.0, -8.0), Vector3(16.0, 12.0, 16.0))
	var supports_natural_drop: bool = true
	var floor_y: float = 0.0
	var local_width: float = 0.0
	var local_depth: float = 0.0
	var entry_gap: float = 0.0
	var preferred_finale_ids: PackedStringArray = PackedStringArray()

	static func make(
		p_id: String,
		p_entry_pos: Vector3,
		p_entry_yaw: float,
		p_pad_bounds: AABB,
		p_floor_y: float = 0.0,
		p_supports_natural_drop: bool = true,
		p_local_width: float = 0.0,
		p_local_depth: float = 0.0,
		p_entry_gap: float = 0.0,
		p_preferred_finale_ids: PackedStringArray = PackedStringArray()
	) -> FinalePadSlot:
		var slot := FinalePadSlot.new()
		slot.id = p_id
		slot.entry_pos = p_entry_pos
		slot.entry_yaw = p_entry_yaw
		slot.pad_bounds = p_pad_bounds
		slot.floor_y = p_floor_y
		slot.supports_natural_drop = p_supports_natural_drop
		slot.local_width = p_local_width
		slot.local_depth = p_local_depth
		slot.entry_gap = p_entry_gap
		slot.preferred_finale_ids = p_preferred_finale_ids
		return slot

	func matches_finale(finale_id: String) -> bool:
		if preferred_finale_ids.is_empty() or finale_id.is_empty():
			return true
		return preferred_finale_ids.has(finale_id)


class CameraZoneDef extends RefCounted:
	var id: String = ""
	var kind: String = "landmark" # "landmark" | "establishing" | "finale"
	var pos: Vector3 = Vector3.ZERO
	var look_bias: Vector3 = Vector3.ZERO
	var fov_deg: float = 38.0
	var sway_radius: float = 1.2
	var landmark_id: String = ""
	var priority: float = 1.0
	var min_hold_sec: float = 7.5
	var max_hold_sec: float = 13.5

	static func make(
		p_id: String,
		p_kind: String,
		p_pos: Vector3,
		p_look_bias: Vector3 = Vector3.ZERO,
		p_fov_deg: float = 38.0,
		p_sway_radius: float = 1.2,
		p_landmark_id: String = "",
		p_priority: float = 1.0
	) -> CameraZoneDef:
		var z := CameraZoneDef.new()
		z.id = p_id
		z.kind = p_kind
		z.pos = p_pos
		z.look_bias = p_look_bias
		z.fov_deg = p_fov_deg
		z.sway_radius = p_sway_radius
		z.landmark_id = p_landmark_id
		z.priority = p_priority
		return z


class LocationSpatialBlueprint extends RefCounted:
	var location_id: String = "over-sea"
	var support_style: String = "default"
	var is_enclosed: bool = false
	var capabilities: PackedStringArray = PackedStringArray()
	var world_bounds: AABB = AABB(Vector3(-1200.0, -50.0, -1200.0), Vector3(2400.0, 400.0, 2400.0))
	var floor_y: float = 0.0
	var min_track_y: float = TrackGeometry.TRACK_MIN_ELEVATION
	var max_track_y: float = 32.0
	var max_scenic_track_y: float = 26.0
	var out_of_bounds_y: float = -2.0
	var oob_surface_kind: String = "water" # "water" | "hard-floor"
	var floor_surface_kind: String = "paver"
	var obstacles: Array[ObstacleVolume] = []
	var anchors: Array[LandmarkAnchor] = []
	var start_anchors: Array[PoseAnchor] = []
	var finale_pads: Array[FinalePadSlot] = []
	var camera_zones: Array[CameraZoneDef] = []
	var camera_hints: LocationCameraHints = LocationCameraHints.new()

	func has_capability(cap: String) -> bool:
		return capabilities.has(cap)

	func uses_spatial_routing() -> bool:
		return is_enclosed or not obstacles.is_empty() or not anchors.is_empty() or not finale_pads.is_empty()

	func is_point_inside_bounds(p: Vector3, pad_xz: float, pad_y_top: float = 1.6) -> bool:
		var min_p: Vector3 = world_bounds.position
		var max_p: Vector3 = world_bounds.position + world_bounds.size
		if p.x < min_p.x + pad_xz or p.x > max_p.x - pad_xz:
			return false
		if p.z < min_p.z + pad_xz or p.z > max_p.z - pad_xz:
			return false
		var lo_y: float = maxf(min_p.y, min_track_y)
		var hi_y: float = minf(max_p.y - pad_y_top, max_track_y)
		if p.y < lo_y - 0.05 or p.y > hi_y + 0.05:
			return false
		return true

	func is_point_clear_of_obstacles(p: Vector3, half_width: float, clearance_h: float = 1.6) -> bool:
		var pad_xz: float = half_width + 0.6
		for vol in obstacles:
			if vol == null or not vol.blocks_track:
				continue
			if vol.contains_point(p, pad_xz, 0.35, clearance_h):
				return false
		return true

	func is_point_clear(p: Vector3, half_width: float, clearance_h: float = 1.6) -> bool:
		if not is_point_inside_bounds(p, half_width + 1.0, clearance_h):
			return false
		return is_point_clear_of_obstacles(p, half_width, clearance_h)

	func find_blocking_obstacle(p: Vector3, half_width: float, clearance_h: float = 1.6) -> ObstacleVolume:
		var pad_xz: float = half_width + 0.6
		for vol in obstacles:
			if vol == null or not vol.blocks_track:
				continue
			if vol.contains_point(p, pad_xz, 0.35, clearance_h):
				return vol
		return null

	func pick_matching_start_anchors(elevation_profile: String) -> Array[PoseAnchor]:
		var matched: Array[PoseAnchor] = []
		for a in start_anchors:
			if a != null and a.matches_elevation(elevation_profile):
				matched.append(a)
		if not matched.is_empty():
			return matched
		return start_anchors.duplicate()

	func pick_matching_finale_pads(finale_id: String) -> Array[FinalePadSlot]:
		var matched: Array[FinalePadSlot] = []
		for p in finale_pads:
			if p != null and p.matches_finale(finale_id):
				matched.append(p)
		if not matched.is_empty():
			return matched
		return finale_pads.duplicate()

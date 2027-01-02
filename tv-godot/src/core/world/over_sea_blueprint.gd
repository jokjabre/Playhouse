class_name OverSeaBlueprint extends RefCounted
## Spatial blueprint definition for the built-in "over-sea" open-ocean location.
## Open bounds and zero obstacles guarantee 100% legacy TrackGenerator parity.


static func create() -> LocationBlueprint.LocationSpatialBlueprint:
	var bp := LocationBlueprint.LocationSpatialBlueprint.new()
	bp.location_id = "over-sea"
	bp.support_style = "marine-pier"
	bp.is_enclosed = false
	bp.capabilities = PackedStringArray(["open-water", "sky-open", "outdoor", "unbounded"])
	bp.world_bounds = AABB(Vector3(-1200.0, -50.0, -1200.0), Vector3(2400.0, 400.0, 2400.0))
	bp.floor_y = 0.0
	bp.min_track_y = TrackGeometry.TRACK_MIN_ELEVATION
	bp.max_track_y = 38.0
	bp.max_scenic_track_y = 24.0
	bp.out_of_bounds_y = -2.0
	bp.oob_surface_kind = "water"

	var hints := LocationBlueprint.LocationCameraHints.new()
	hints.distance_scale = 1.0
	hints.height_scale = 1.0
	hints.min_cam_y = 2.2
	hints.max_cam_y = 999.0
	hints.allow_outside_bounds = true
	hints.sightline_cutout_enabled = false
	hints.sightline_cutout_radius = 2.6
	hints.fov_offset_deg = 0.0
	bp.camera_hints = hints
	return bp

class_name CameraDioramaSolver extends RefCounted
## Calm, location-first Diorama overview solver, High Flat Top-Down ("top_down"),
## and High-Altitude Angled Crash Top View ("heli_top").
## Selects across multiple track-anchored Diorama stations (picking the one with the
## most cars/action), applies slow organic breathing zoom, and enforces full-track-width framing.


static func apply_diorama(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	pose: CameraTypes.CameraTargetPose,
	story_heat: float = 0.0
) -> void:
	var net := ctx.course_camera_network
	var dir := ctx.director
	var dt: float = maxf(0.0, ctx.dt)
	var chosen: CourseCameraNetwork.CameraStation = null

	if net != null and not net.diorama_stations.is_empty():
		dir.active_diorama_hold += dt
		var current_st: CourseCameraNetwork.CameraStation = null
		if not dir.active_diorama_id.is_empty():
			for st in net.diorama_stations:
				if st != null and st.id == dir.active_diorama_id:
					current_st = st
					break
		var best_st := net.pick_best_diorama_station(ctx.racers, ctx.course, shared.cam_focus)
		if current_st == null or (dir.active_diorama_hold >= 12.0 and best_st != null and best_st.id != current_st.id):
			chosen = best_st if best_st != null else current_st
			if chosen != null and chosen.id != dir.active_diorama_id:
				dir.active_diorama_id = chosen.id
				dir.active_diorama_hold = 0.0
		else:
			chosen = current_st
	elif net != null and not net.establishing_stations.is_empty():
		chosen = net.establishing_stations[0]

	var breath_wave: float = sin(ctx.tv_director_clock * 0.34)
	var heat_zoom: float = clampf(story_heat, 0.0, 1.0)
	var breath_fov: float = breath_wave * 4.8 - heat_zoom * 4.5

	if chosen != null:
		var pack_pos := shared.pack_centroid_pos if shared.pack_count >= 1 else shared.cam_focus_pos
		var drift := Vector3(
			sin(ctx.tv_director_clock * 0.08 + ctx.pointer_orbit_angle) * 2.0,
			sin(ctx.tv_director_clock * 0.06) * 0.5,
			cos(ctx.tv_director_clock * 0.07 + ctx.pointer_orbit_angle) * 2.0
		)
		var look_pt := chosen.focus_anchor_pos.lerp(pack_pos, 0.48)
		var radial_dir := Vec3Math.safe_normalize(chosen.pos - look_pt, Vector3.UP)
		var raw_cam := chosen.pos + drift + radial_dir * (breath_wave * 2.2)
		var half_w: float = ctx.course.track_half_width if ctx.course != null else 4.5
		var track_r := Vec3Math.safe_normalize(Vector3(-shared.cam_focus_fwd.z, 0.0, shared.cam_focus_fwd.x), Vector3.RIGHT)
		var framed := CourseCameraNetwork.ensure_full_track_width_visible(
			raw_cam, look_pt, track_r, half_w, chosen.fov_deg + breath_fov + shared.mobile_portrait * 6.0, ctx.aspect
		)
		pose.cam = framed["pos"] as Vector3
		pose.look = look_pt
		pose.up = Vector3.UP
		pose.fov = clampf(float(framed["fov"]), 32.0, 56.0)
		pose.use_c1_director_rig = true
		pose.pos_damp = 2.0
		pose.look_damp = 3.0
		return

	# World-anchored open-stage fallback (tracks pack centroid, never empty center).
	var focus_pos := shared.pack_centroid_pos if shared.pack_count >= 1 else shared.cam_focus_pos
	var az: float = 0.78 + sin(ctx.tv_director_clock * 0.07) * 0.18 + ctx.pointer_orbit_angle
	var pitch_rad: float = deg_to_rad(30.0)
	var dist: float = (34.0 + minf(16.0, shared.pack_span * 0.65) + breath_wave * 2.4) * lerpf(1.0, 1.12, shared.mobile_portrait)
	var cam_dir := Vector3(cos(az) * cos(pitch_rad), sin(pitch_rad), sin(az) * cos(pitch_rad)).normalized()
	pose.cam = focus_pos + cam_dir * dist
	pose.look = focus_pos + Vector3(0.0, 0.4, 0.0)
	pose.up = Vector3.UP
	pose.fov = clampf(42.0 + breath_fov + shared.mobile_portrait * 6.0, 32.0, 54.0)
	pose.use_c1_director_rig = true
	pose.pos_damp = 2.0
	pose.look_damp = 3.0


## True high flat top-down (~80 deg) world-aligned tabletop view with slow breathing zoom.
## Shows twisty sections, hazard gauntlets, and dense packs cleanly without rotating with car yaw.
static func apply_top_down(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	center_pos: Vector3,
	story_heat: float,
	pose: CameraTypes.CameraTargetPose
) -> void:
	var base_center := center_pos if center_pos != Vector3.ZERO else (shared.pack_centroid_pos if shared.pack_count >= 1 else shared.cam_focus_pos)
	var fwd_flat := Vec3Math.safe_normalize(Vector3(shared.cam_focus_fwd.x, 0.0, shared.cam_focus_fwd.z), Vector3.FORWARD)
	var look_pt := base_center + fwd_flat * 4.5 + Vector3(0.0, 0.4, 0.0)

	var half_w: float = ctx.course.track_half_width if ctx.course != null else 4.5
	var extent: float = maxf(shared.pack_span * 0.55 + 5.5, half_w * 1.55 + 4.0)
	var breath_wave: float = sin(ctx.tv_director_clock * 0.36)
	var height: float = clampf(extent * 2.35 + 18.0 + breath_wave * 2.5, 28.0, 52.0)
	# Fixed world-compass horizontal offset gives a crisp ~80 deg overhead angle without gimbal lock.
	var raw_cam := look_pt + Vector3(2.4, height, 4.8)

	var hints := ctx.location_hints
	if hints != null:
		raw_cam.y = clampf(raw_cam.y, hints.min_cam_y, hints.max_cam_y)
		if not hints.allow_outside_bounds and hints.camera_bounds_aabb.has_volume():
			var b := hints.camera_bounds_aabb
			raw_cam.x = clampf(raw_cam.x, b.position.x + 1.0, b.position.x + b.size.x - 1.0)
			raw_cam.z = clampf(raw_cam.z, b.position.z + 1.0, b.position.z + b.size.z - 1.0)

	var breath_fov: float = breath_wave * 5.0 - clampf(story_heat, 0.0, 1.0) * 5.0
	var track_r := Vec3Math.safe_normalize(Vector3(-shared.cam_focus_fwd.z, 0.0, shared.cam_focus_fwd.x), Vector3.RIGHT)
	var framed := CourseCameraNetwork.ensure_full_track_width_visible(
		raw_cam, look_pt, track_r, maxf(half_w, extent * 0.65), 46.0 + breath_fov + shared.mobile_portrait * 6.0, ctx.aspect
	)
	pose.cam = framed["pos"] as Vector3
	pose.look = look_pt
	pose.up = Vector3.UP
	pose.fov = clampf(float(framed["fov"]), 36.0, 56.0)
	pose.use_c1_director_rig = true
	pose.pos_damp = 2.0
	pose.look_damp = 3.0


## High-altitude ~60 deg bird's-eye top view for messy crashes, pileups, and spread chaos.
static func apply_heli_top(
	ctx: CameraTypes.CameraFrameContext,
	shared: CameraTypes.GameplaySharedFrame,
	chaos_pos: Vector3,
	pose: CameraTypes.CameraTargetPose
) -> void:
	var center := chaos_pos if chaos_pos != Vector3.ZERO else (shared.pack_centroid_pos if shared.pack_count >= 1 else shared.cam_focus_pos)
	var half_w: float = ctx.course.track_half_width if ctx.course != null else 4.5
	var extent: float = maxf(shared.pack_span * 0.55 + 4.5, half_w * 1.45 + 3.5)
	var breath_wave: float = sin(ctx.tv_director_clock * 0.35)
	var height: float = clampf(extent * 2.1 + 14.0 + breath_wave * 2.0, 24.0, 44.0)
	var az: float = 0.65 + sin(ctx.tv_director_clock * 0.06) * 0.14
	var horiz: float = 13.0
	var raw_cam := center + Vector3(cos(az) * horiz, height, sin(az) * horiz)

	var hints := ctx.location_hints
	if hints != null:
		raw_cam.y = clampf(raw_cam.y, hints.min_cam_y, hints.max_cam_y)
		if not hints.allow_outside_bounds and hints.camera_bounds_aabb.has_volume():
			var b := hints.camera_bounds_aabb
			raw_cam.x = clampf(raw_cam.x, b.position.x + 1.0, b.position.x + b.size.x - 1.0)
			raw_cam.z = clampf(raw_cam.z, b.position.z + 1.0, b.position.z + b.size.z - 1.0)

	var breath_fov: float = breath_wave * 4.2
	var track_r := Vec3Math.safe_normalize(Vector3(-shared.cam_focus_fwd.z, 0.0, shared.cam_focus_fwd.x), Vector3.RIGHT)
	var framed := CourseCameraNetwork.ensure_full_track_width_visible(
		raw_cam, center, track_r, maxf(half_w, extent * 0.65), 46.0 + breath_fov + shared.mobile_portrait * 6.0, ctx.aspect
	)
	pose.cam = framed["pos"] as Vector3
	pose.look = center + Vector3(0.0, 0.4, 0.0)
	pose.up = Vector3.UP
	pose.fov = clampf(float(framed["fov"]), 38.0, 56.0)
	pose.use_c1_director_rig = true
	pose.pos_damp = 2.4
	pose.look_damp = 3.4

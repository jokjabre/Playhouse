class_name CameraStationSolver extends RefCounted
## Solves fixed/subtle-jib tripod stations with broadcast focal compression
## (30-42 deg FOV), gentle approach/pass zoom, and pack-spread auto-framing.


static func apply_station(
	station: CourseCameraNetwork.CameraStation,
	ctx: CameraTypes.CameraFrameContext,
	focus_pos: Vector3,
	rival_pos: Vector3,
	has_rival: bool,
	pose: CameraTypes.CameraTargetPose
) -> void:
	var t: float = ctx.tv_director_clock
	var sway := Vector3(
		sin(t * 0.24) * station.sway_radius,
		sin(t * 0.19) * minf(0.45, station.sway_radius * 0.25),
		cos(t * 0.21) * station.sway_radius
	)
	var cam_pos := station.pos + sway
	var breath_fov: float = sin(t * 0.35) * 3.8
	if station.kind == "loop":
		# Keep loop center framed with gentle pull toward the car passing through it.
		var aim := station.focus_anchor_pos.lerp(focus_pos, 0.35)
		pose.cam = cam_pos
		pose.look = aim
		pose.fov = clampf(station.fov_deg + breath_fov + (1.0 - clampf((cam_pos.distance_to(focus_pos) - 10.0) / 28.0, 0.0, 1.0)) * 5.0, 32.0, 54.0)
	elif station.kind == "establishing":
		var aim_e := station.focus_anchor_pos.lerp(focus_pos, 0.38)
		pose.cam = cam_pos
		pose.look = aim_e
		pose.fov = clampf(station.fov_deg + breath_fov, 36.0, 54.0)
	else:
		# Tripod pan + pack-spread auto-framing (expands FOV to keep rival in frame).
		var aim_p := focus_pos + Vector3(0.0, 0.45, 0.0)
		var spread_fov: float = 0.0
		if has_rival:
			var sep: float = focus_pos.distance_to(rival_pos)
			if sep <= 18.0:
				var w: float = clampf(1.0 - (sep - 10.0) / 8.0, 0.0, 1.0)
				aim_p = aim_p.lerp(rival_pos + Vector3(0.0, 0.45, 0.0), 0.42 * w)
				spread_fov = clampf(sep * 0.55 * w, 0.0, 10.0)
		var dist: float = cam_pos.distance_to(aim_p)
		var tele_zoom: float = clampf((dist - 12.0) / 36.0, 0.0, 1.0) * 6.0
		pose.cam = cam_pos
		pose.look = aim_p
		pose.fov = clampf(station.fov_deg + breath_fov - tele_zoom + spread_fov, 28.0, 54.0)

	var hints := ctx.location_hints
	if hints != null and not hints.allow_outside_bounds and hints.camera_bounds_aabb.has_volume():
		var b := hints.camera_bounds_aabb
		pose.cam.x = clampf(pose.cam.x, b.position.x + 1.0, b.position.x + b.size.x - 1.0)
		pose.cam.y = clampf(pose.cam.y, hints.min_cam_y, hints.max_cam_y)
		pose.cam.z = clampf(pose.cam.z, b.position.z + 1.0, b.position.z + b.size.z - 1.0)

	pose.up = Vector3.UP
	pose.use_c1_director_rig = false
	pose.pos_damp = 10.0
	pose.look_damp = 7.5

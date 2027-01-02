class_name Wheel3DTrackQuery extends RefCounted
## Hint-accelerated analytical track surface, cutout, and rail collision query.
## Reuses RigidBody.find_nearest_track_s / sample_track_fast_into,
## TrackGeometry.compute_track_rail_geometry_into, and TrackHazards.is_cutout_at.
##
## Coordinate frame invariant (matches TrackGeometry & ToyPlasticTrackProvider):
## - sample.normal & sample.right = ACTUAL slanted/banked driving deck surface.
## - rail_geo.flat_up & rail_geo.flat_right = UN-banked horizontal frame used ONLY
##   by the vertical side rails (left_wall_x/right_wall_x, *_floor_y, *_top_y).
##
## Strictly rejects distant probes or rays pointing away from the deck so airborne
## cars never snap or teleport upward onto track above/below them.

const MAX_BODY_TRACK_DIST: float = 3.2
const MAX_WHEEL_LAT_MARGIN: float = 0.08
const MAX_NORMAL_HEIGHT: float = 1.6
const MIN_NORMAL_HEIGHT: float = -0.85


class SurfaceHit extends RefCounted:
	var valid: bool = false
	var dist: float = 0.0
	var s: float = 0.0
	# Slanted/banked deck coordinates (along sample.right and sample.normal)
	var flat_lat: float = 0.0
	var normal_height: float = 0.0
	var point: Vector3 = Vector3.ZERO
	var normal: Vector3 = Vector3.UP
	var tangent: Vector3 = Vector3.FORWARD
	var right: Vector3 = Vector3.RIGHT
	# Vertical rail coordinates (along rail_geo.flat_right and rail_geo.flat_up)
	var rail_right: Vector3 = Vector3.RIGHT
	var rail_x: float = 0.0
	var rail_y: float = 0.0
	var is_gap: bool = false
	var is_loop: bool = false
	var bank_angle: float = 0.0
	var half_width: float = 3.9
	var off_deck: float = 0.0
	var left_wall_x: float = -3.9
	var right_wall_x: float = 3.9
	var left_floor_y: float = 0.0
	var right_floor_y: float = 0.0
	var left_top_y: float = 0.42
	var right_top_y: float = 0.42
	var surface_mu_mult: float = 1.0
	var on_oil: bool = false
	var broken_side_mask: int = 0


class TrackQueryScratch extends RefCounted:
	var sample: SimTypes.TrackSampleData = SimTypes.TrackSampleData.new()
	var rail_geo: TrackGeometry.TrackRailGeometry = TrackGeometry.TrackRailGeometry.new()
	var rigid_scratch: RigidBody.PhysicsScratch = RigidBody.PhysicsScratch.new()
	var hit: SurfaceHit = SurfaceHit.new()


## Updates the body's track progress `s`, lateral offset, and hint index analytically.
## Returns true if the body is within the local track corridor envelope.
static func update_body_track_coords(
	course: SimTypes.TrackCourseData,
	body: Wheel3DBody,
	q: TrackQueryScratch
) -> bool:
	if course == null or course.samples.is_empty():
		return false
	var b := body.get_basis()
	var deck_pos := body.get_visual_origin(b)
	var look_back: float = 6.5
	var look_ahead: float = 12.0
	var best_s: float = RigidBody.find_nearest_track_s(
		course,
		deck_pos,
		body.track_s,
		false,
		q.sample,
		q.rigid_scratch,
		body.track_hint_lo,
		look_back,
		look_ahead
	)
	var hint_lo: int = q.rigid_scratch.nearest_sample_lo
	RigidBody.sample_track_fast_into(course, best_s, q.sample, hint_lo)
	TrackGeometry.compute_track_rail_geometry_into(q.sample, course.rail_height_meters, q.rail_geo)

	var rel: Vector3 = deck_pos - q.sample.pos
	var dist_sq: float = rel.length_squared()
	var max_lat_check: float = q.rail_geo.floor_half_width + MAX_BODY_TRACK_DIST
	if dist_sq > max_lat_check * max_lat_check:
		return false

	var closed: bool = course.is_closed_loop and course.total_length > 1e-4
	var ds: float = best_s - body.track_s
	if closed:
		var half_len: float = course.total_length * 0.5
		if ds < -half_len:
			ds += course.total_length
			body.lap += 1
		elif ds > half_len:
			ds -= course.total_length
	body.prev_track_s = body.track_s
	body.track_s = best_s
	body.total_s += ds
	body.track_hint_lo = hint_lo
	body.prev_on_loop = q.sample.is_loop
	body.last_track_up = q.sample.normal
	body.last_track_right = q.sample.right

	var deck_lat: float = rel.dot(q.sample.right)
	body.track_lateral = deck_lat
	body.track_lat_vel = body.vel.dot(q.sample.right)

	var height: float = rel.dot(q.sample.normal)
	var off_deck: float = q.sample.width_offset / maxf(0.55, cos(q.rail_geo.bank_angle))
	if (
		not q.sample.is_gap
		and absf(deck_lat - off_deck) <= maxf(0.5, q.rail_geo.floor_half_width - 0.65)
		and height >= -0.25 and height <= 0.85
		and not _has_cutout(course, best_s, deck_lat)
	):
		body.last_safe_s = best_s
	return true


## Probes the analytical slanted/banked track deck along a wheel suspension ray.
## Returns hit distance in [0, max_ray_len] via out_hit.
static func probe_wheel_ray(
	course: SimTypes.TrackCourseData,
	ray_origin: Vector3,
	ray_dir: Vector3,
	max_ray_len: float,
	body_s_hint: float,
	body_hint_lo: int,
	q: TrackQueryScratch,
	out_hit: SurfaceHit
) -> bool:
	out_hit.valid = false
	if course == null or course.samples.is_empty():
		return false

	# Project ray midpoint onto nearby track segment using tight window (prevents cross-loop jumps).
	var est_pos: Vector3 = ray_origin + ray_dir * (max_ray_len * 0.5)
	var s_hit: float = RigidBody.find_nearest_track_s(
		course,
		est_pos,
		body_s_hint,
		false,
		q.sample,
		q.rigid_scratch,
		body_hint_lo,
		3.5,
		4.5
	)
	var lo: int = q.rigid_scratch.nearest_sample_lo
	RigidBody.sample_track_fast_into(course, s_hit, q.sample, lo)
	if q.sample.is_gap:
		return false

	TrackGeometry.compute_track_rail_geometry_into(q.sample, course.rail_height_meters, q.rail_geo)
	# Use the ACTUAL slanted/banked deck plane (sample.normal / sample.right), NOT flat_up/flat_right!
	var deck_normal: Vector3 = q.sample.normal
	var deck_right: Vector3 = q.sample.right
	var denom: float = ray_dir.dot(deck_normal)
	# Reject rays pointing upward or nearly parallel to deck (car flipped upside down or vertical).
	if denom > -0.20:
		return false

	var origin_rel: Vector3 = ray_origin - q.sample.pos
	var origin_h: float = origin_rel.dot(deck_normal)
	if origin_h < -0.25 or origin_h > MAX_NORMAL_HEIGHT:
		return false

	var t_hit: float = -origin_h / denom
	if t_hit < -0.10 or t_hit > max_ray_len:
		return false

	var hit_pt: Vector3 = ray_origin + ray_dir * t_hit
	var hit_rel: Vector3 = hit_pt - q.sample.pos
	var deck_lat: float = hit_rel.dot(deck_right)
	var half_floor: float = q.rail_geo.floor_half_width
	var off_deck: float = q.sample.width_offset / maxf(0.55, cos(q.rail_geo.bank_angle))
	if absf(deck_lat - off_deck) > half_floor + MAX_WHEEL_LAT_MARGIN:
		return false
	if _has_cutout(course, s_hit, deck_lat):
		return false

	out_hit.valid = true
	out_hit.dist = clampf(t_hit, 0.0, max_ray_len)
	out_hit.s = s_hit
	out_hit.flat_lat = deck_lat
	out_hit.normal_height = origin_h
	out_hit.point = hit_pt
	out_hit.normal = deck_normal
	out_hit.tangent = q.sample.tangent
	out_hit.right = deck_right
	out_hit.rail_right = q.rail_geo.flat_right
	out_hit.rail_x = hit_rel.dot(q.rail_geo.flat_right)
	out_hit.rail_y = hit_rel.dot(q.rail_geo.flat_up)
	out_hit.is_gap = false
	out_hit.is_loop = q.sample.is_loop
	out_hit.bank_angle = q.rail_geo.bank_angle
	out_hit.half_width = half_floor
	out_hit.off_deck = off_deck
	out_hit.left_wall_x = q.rail_geo.left_wall_x
	out_hit.right_wall_x = q.rail_geo.right_wall_x
	out_hit.left_floor_y = q.rail_geo.left_floor_y
	out_hit.right_floor_y = q.rail_geo.right_floor_y
	out_hit.left_top_y = q.rail_geo.left_top_y
	out_hit.right_top_y = q.rail_geo.right_top_y
	var oil_mu: float = query_oil_mu_at(course, s_hit, deck_lat)
	out_hit.surface_mu_mult = oil_mu
	out_hit.on_oil = oil_mu < 0.99
	return true


## Fast O(1) wheel ray probe that projects along the already-sampled body track frame
## instead of running a full nearest-sample scan per wheel.
static func probe_wheel_ray_fast(
	course: SimTypes.TrackCourseData,
	ray_origin: Vector3,
	ray_dir: Vector3,
	max_ray_len: float,
	body_s_hint: float,
	body_hint_lo: int,
	body_sample: SimTypes.TrackSampleData,
	body_lat: float,
	q: TrackQueryScratch,
	out_hit: SurfaceHit
) -> bool:
	out_hit.valid = false
	if course == null or course.samples.is_empty():
		return false

	var est_pos: Vector3 = ray_origin + ray_dir * (max_ray_len * 0.5)
	var ds_scale: float = 1.0 / maxf(0.5, 1.0 - body_lat * body_sample.curvature_lateral)
	var s_hit: float = body_s_hint + (est_pos - body_sample.pos).dot(body_sample.tangent) * ds_scale
	if course.is_closed_loop and course.total_length > 1e-4:
		s_hit = fposmod(s_hit, course.total_length)
	else:
		s_hit = clampf(s_hit, 0.0, course.total_length)

	RigidBody.sample_track_fast_into(course, s_hit, q.sample, body_hint_lo)
	if q.sample.is_gap:
		return false

	var deck_normal: Vector3 = q.sample.normal
	var deck_right: Vector3 = q.sample.right
	var denom: float = ray_dir.dot(deck_normal)
	if denom > -0.20:
		return false

	var origin_rel: Vector3 = ray_origin - q.sample.pos
	var origin_h: float = origin_rel.dot(deck_normal)
	if origin_h < -0.25 or origin_h > MAX_NORMAL_HEIGHT:
		return false

	var t_hit: float = -origin_h / denom
	if t_hit < -0.10 or t_hit > max_ray_len:
		return false

	var hit_pt: Vector3 = ray_origin + ray_dir * t_hit
	var hit_rel: Vector3 = hit_pt - q.sample.pos
	var deck_lat: float = hit_rel.dot(deck_right)
	var cos_b: float = maxf(0.55, cos(q.sample.bank_angle))
	var half_floor: float = q.sample.half_width / cos_b
	var off_deck: float = q.sample.width_offset / cos_b
	if absf(deck_lat - off_deck) > half_floor + MAX_WHEEL_LAT_MARGIN:
		return false
	if _has_cutout(course, s_hit, deck_lat):
		return false

	out_hit.valid = true
	out_hit.dist = clampf(t_hit, 0.0, max_ray_len)
	out_hit.s = s_hit
	out_hit.flat_lat = deck_lat
	out_hit.normal_height = origin_h
	out_hit.point = hit_pt
	out_hit.normal = deck_normal
	out_hit.tangent = q.sample.tangent
	out_hit.right = deck_right
	out_hit.is_gap = false
	out_hit.is_loop = q.sample.is_loop
	out_hit.bank_angle = q.sample.bank_angle
	out_hit.half_width = half_floor
	out_hit.off_deck = off_deck
	var oil_mu: float = query_oil_mu_at(course, s_hit, deck_lat)
	out_hit.surface_mu_mult = oil_mu
	out_hit.on_oil = oil_mu < 0.99
	return true


## Broadphase test for a chassis corner against the body's already-sampled local
## track deck and rail frame. Skips expensive per-corner nearest-sample searches
## when the corner is clearly clear of both deck and side rails.
static func corner_needs_exact_query(
	corner_world: Vector3,
	bs: SimTypes.TrackSampleData,
	br: TrackGeometry.TrackRailGeometry
) -> bool:
	var rel: Vector3 = corner_world - bs.pos
	var deck_h: float = rel.dot(bs.normal)
	if deck_h < 0.025 and deck_h > MIN_NORMAL_HEIGHT - 0.35:
		return true
	var rail_x: float = rel.dot(br.flat_right)
	if rail_x < br.left_wall_x + 0.35 or rail_x > br.right_wall_x - 0.35:
		return true
	return false


## Probes an arbitrary chassis corner against the slanted/banked deck surface
## AND the vertical left/right side rails.
static func query_corner_sample(
	course: SimTypes.TrackCourseData,
	corner_world: Vector3,
	body_s_hint: float,
	body_hint_lo: int,
	q: TrackQueryScratch,
	out_hit: SurfaceHit
) -> bool:
	out_hit.valid = false
	if course == null or course.samples.is_empty():
		return false

	var s_c: float = RigidBody.find_nearest_track_s(
		course,
		corner_world,
		body_s_hint,
		false,
		q.sample,
		q.rigid_scratch,
		body_hint_lo,
		2.5,
		3.0
	)
	RigidBody.sample_track_fast_into(course, s_c, q.sample, q.rigid_scratch.nearest_sample_lo)
	if q.sample.is_gap:
		return false
	TrackGeometry.compute_track_rail_geometry_into(q.sample, course.rail_height_meters, q.rail_geo)

	var rel: Vector3 = corner_world - q.sample.pos
	# Slanted/banked deck frame
	var deck_lat: float = rel.dot(q.sample.right)
	var deck_height: float = rel.dot(q.sample.normal)
	if deck_height < MIN_NORMAL_HEIGHT or deck_height > MAX_NORMAL_HEIGHT:
		return false

	var off_deck: float = q.sample.width_offset / maxf(0.55, cos(q.rail_geo.bank_angle))
	out_hit.valid = true
	out_hit.s = s_c
	out_hit.flat_lat = deck_lat
	out_hit.normal_height = deck_height
	out_hit.normal = q.sample.normal
	out_hit.tangent = q.sample.tangent
	out_hit.right = q.sample.right
	# Un-banked horizontal frame for the vertical side walls (matches ToyPlasticTrackProvider)
	out_hit.rail_right = q.rail_geo.flat_right
	out_hit.rail_x = rel.dot(q.rail_geo.flat_right)
	out_hit.rail_y = rel.dot(q.rail_geo.flat_up)
	out_hit.is_loop = q.sample.is_loop
	out_hit.bank_angle = q.rail_geo.bank_angle
	out_hit.half_width = q.rail_geo.floor_half_width
	out_hit.off_deck = off_deck
	out_hit.left_wall_x = q.rail_geo.left_wall_x
	out_hit.right_wall_x = q.rail_geo.right_wall_x
	out_hit.left_floor_y = q.rail_geo.left_floor_y
	out_hit.right_floor_y = q.rail_geo.right_floor_y
	out_hit.left_top_y = q.rail_geo.left_top_y
	out_hit.right_top_y = q.rail_geo.right_top_y
	out_hit.point = q.sample.pos + q.sample.right * deck_lat
	out_hit.is_gap = _has_cutout(course, s_c, deck_lat)
	out_hit.broken_side_mask = TrackHazards.get_broken_side_mask(course.hazards, s_c) if not course.hazards.is_empty() else 0
	return true


static func _has_cutout(course: SimTypes.TrackCourseData, s_pos: float, deck_lat: float) -> bool:
	if course.hazards.is_empty():
		return false
	return TrackHazards.is_cutout_at(course.hazards, s_pos, deck_lat)


## Returns tire friction multiplier at (s_pos, deck_lat) from oil slick hazards (1.0 on dry track).
## Sweepers are intentionally ignored during transition.
static func query_oil_mu_at(course: SimTypes.TrackCourseData, s_pos: float, deck_lat: float) -> float:
	if course.hazards.is_empty():
		return 1.0
	var mu_mult: float = 1.0
	for h in course.hazards:
		if h.s_end < s_pos:
			continue
		if h.s_start > s_pos:
			break
		if h.kind != OilSlickHazard.KIND:
			continue
		if deck_lat >= h.lat_left and deck_lat <= h.lat_right:
			var sev: float = clampf(h.severity, 0.35, 1.0)
			mu_mult = minf(mu_mult, lerpf(0.42, 0.24, sev))
	return mu_mult


## Returns booster pad strength multiplier (0.0 if none) at (s_pos, flat_lat).
static func query_booster_pad_at(course: SimTypes.TrackCourseData, s_pos: float, flat_lat: float) -> float:
	if course.hazards.is_empty():
		return 0.0
	for h in course.hazards:
		if h.s_end < s_pos:
			continue
		if h.s_start > s_pos:
			break
		if h.kind != BoosterGateHazard.KIND:
			continue
		if flat_lat >= h.lat_left - 0.12 and flat_lat <= h.lat_right + 0.12:
			var mid_lat: float = (h.lat_left + h.lat_right) * 0.5
			var half_span: float = maxf(0.25, (h.lat_right - h.lat_left) * 0.5)
			var center_t: float = 1.0 - clampf(absf(flat_lat - mid_lat) / half_span, 0.0, 1.0)
			return lerpf(0.85, 1.25, clampf(h.severity, 0.0, 1.0)) * lerpf(0.84, 1.0, center_t)
	return 0.0

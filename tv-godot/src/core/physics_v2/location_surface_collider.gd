class_name LocationSurfaceCollider extends RefCounted
## Pure zero-GC analytic world collider for off-track Wheel3DBody instances.
## Collides against floor_y, room/fence world_bounds walls/ceiling, and
## LocationSpatialBlueprint ObstacleVolumes (AABBs & cylinders) with surface-specific
## restitution, sliding friction, and tumble angular impulses.

const BODY_RADIUS_PAD_M: float = 0.42
const WALL_PAD_M: float = 0.45
const MIN_BOUNCE_SPEED_MPS: float = 0.9


## Resolves off-track body collisions against blueprint floor, walls, and obstacles.
## Returns the peak normal impact speed (> 0 when a noticeable bounce occurred).
static func resolve_body(
	body: Wheel3DBody,
	bp: LocationBlueprint.LocationSpatialBlueprint,
	dt: float
) -> float:
	if body == null or bp == null:
		return 0.0

	var max_impact: float = 0.0
	var rad: float = maxf(0.32, body.box_half_extents.y * 1.15)
	var floor_props := LocationBlueprint.ObstacleVolume.get_surface_props(bp.floor_surface_kind)

	# 1. Floor plane collision
	var min_y: float = bp.floor_y + rad
	if body.pos.y < min_y:
		var imp := _apply_contact_impulse(body, Vector3.UP, min_y - body.pos.y, floor_props.x, floor_props.y, dt)
		max_impact = maxf(max_impact, imp)

	# 2. Enclosed room / perimeter fence walls & ceiling
	if bp.is_enclosed or not bp.camera_hints.allow_outside_bounds or bp.oob_surface_kind == "hard-floor":
		var lo := bp.world_bounds.position
		var hi := bp.world_bounds.position + bp.world_bounds.size
		var wall_props := LocationBlueprint.ObstacleVolume.get_surface_props("wood")
		if body.pos.x < lo.x + WALL_PAD_M:
			max_impact = maxf(max_impact, _apply_contact_impulse(body, Vector3.RIGHT, (lo.x + WALL_PAD_M) - body.pos.x, wall_props.x, wall_props.y, dt))
		elif body.pos.x > hi.x - WALL_PAD_M:
			max_impact = maxf(max_impact, _apply_contact_impulse(body, Vector3.LEFT, body.pos.x - (hi.x - WALL_PAD_M), wall_props.x, wall_props.y, dt))
		if body.pos.z < lo.z + WALL_PAD_M:
			max_impact = maxf(max_impact, _apply_contact_impulse(body, Vector3.BACK, (lo.z + WALL_PAD_M) - body.pos.z, wall_props.x, wall_props.y, dt))
		elif body.pos.z > hi.z - WALL_PAD_M:
			max_impact = maxf(max_impact, _apply_contact_impulse(body, Vector3.FORWARD, body.pos.z - (hi.z - WALL_PAD_M), wall_props.x, wall_props.y, dt))
		if bp.is_enclosed and body.pos.y > hi.y - WALL_PAD_M:
			max_impact = maxf(max_impact, _apply_contact_impulse(body, Vector3.DOWN, body.pos.y - (hi.y - WALL_PAD_M), wall_props.x, wall_props.y, dt))

	# 3. Furniture / deck / hedge / planter obstacles
	for obs in bp.obstacles:
		if obs == null or not obs.blocks_track:
			continue
		var props := LocationBlueprint.ObstacleVolume.get_surface_props(obs.surface_kind)
		if obs.kind == "cylinder":
			max_impact = maxf(max_impact, _resolve_cylinder(body, obs, rad, props.x, props.y, dt))
		else:
			max_impact = maxf(max_impact, _resolve_aabb(body, obs, rad, props.x, props.y, dt))

	return max_impact


static func _resolve_aabb(
	body: Wheel3DBody,
	obs: LocationBlueprint.ObstacleVolume,
	rad: float,
	restitution: float,
	friction: float,
	dt: float
) -> float:
	var rel := body.pos - obs.center
	var ext := obs.half_extents + Vector3(rad, rad, rad)
	if absf(rel.x) >= ext.x or absf(rel.y) >= ext.y or absf(rel.z) >= ext.z:
		return 0.0
	var px: float = ext.x - absf(rel.x)
	var py: float = ext.y - absf(rel.y)
	var pz: float = ext.z - absf(rel.z)
	if py <= px and py <= pz:
		var sy: float = 1.0 if rel.y >= 0.0 else -1.0
		return _apply_contact_impulse(body, Vector3(0.0, sy, 0.0), py, restitution, friction, dt)
	if px <= pz:
		var sx: float = 1.0 if rel.x >= 0.0 else -1.0
		return _apply_contact_impulse(body, Vector3(sx, 0.0, 0.0), px, restitution, friction, dt)
	var sz: float = 1.0 if rel.z >= 0.0 else -1.0
	return _apply_contact_impulse(body, Vector3(0.0, 0.0, sz), pz, restitution, friction, dt)


static func _resolve_cylinder(
	body: Wheel3DBody,
	obs: LocationBlueprint.ObstacleVolume,
	rad: float,
	restitution: float,
	friction: float,
	dt: float
) -> float:
	var dy: float = body.pos.y - obs.center.y
	var max_h: float = obs.half_height + rad
	if absf(dy) >= max_h:
		return 0.0
	var dx: float = body.pos.x - obs.center.x
	var dz: float = body.pos.z - obs.center.z
	var dist_sq: float = dx * dx + dz * dz
	var max_r: float = obs.radius + rad
	if dist_sq >= max_r * max_r:
		return 0.0
	var dist: float = sqrt(maxf(1e-6, dist_sq))
	var pen_r: float = max_r - dist
	var pen_y: float = max_h - absf(dy)
	if pen_y < pen_r:
		var sy: float = 1.0 if dy >= 0.0 else -1.0
		return _apply_contact_impulse(body, Vector3(0.0, sy, 0.0), pen_y, restitution, friction, dt)
	var n := Vector3(dx / dist, 0.0, dz / dist)
	return _apply_contact_impulse(body, n, pen_r, restitution, friction, dt)


static func _apply_contact_impulse(
	body: Wheel3DBody,
	normal: Vector3,
	penetration: float,
	restitution: float,
	friction: float,
	dt: float
) -> float:
	body.pos += normal * penetration
	var vn: float = body.vel.dot(normal)
	if vn >= 0.0:
		return 0.0

	var impact_spd: float = -vn
	var eff_rest: float = restitution if impact_spd > MIN_BOUNCE_SPEED_MPS else 0.0
	body.vel -= normal * ((1.0 + eff_rest) * vn)

	# Tangential sliding friction + gentle tumble spin.
	var v_tan := body.vel - normal * body.vel.dot(normal)
	var tan_spd: float = v_tan.length()
	if tan_spd > 0.02:
		var damp: float = exp(-friction * 4.2 * maxf(0.004, dt))
		body.vel -= v_tan * (1.0 - damp)
		if impact_spd > 1.8:
			var spin_axis := normal.cross(v_tan / tan_spd)
			body.ang_vel += spin_axis * clampf(impact_spd * 0.28, 0.0, 4.5)
	else:
		body.ang_vel *= exp(-5.0 * maxf(0.004, dt))

	return impact_spd

class_name KinematicArcHelper extends RefCounted
## Pure RefCounted kinematic trajectory & magnetic settle helpers for Tier 3 Scripted finishes
## (e.g., Hot Wheels Shelf slots, Stepped Podium jumps). Zero heap allocations per call.


## Evaluates a smooth C1 cubic Bezier launch arc from start_pos to exact target_pos.
## Guarantees exact landing (0.0 error) at t == 1.0 and smooth launch tangent at t == 0.0.
static func evaluate_launch_arc(
	start_pos: Vector3,
	start_vel: Vector3,
	target_pos: Vector3,
	target_fwd: Vector3,
	flight_duration: float,
	arc_apex_height: float,
	t_in: float
) -> Vector3:
	var t: float = clampf(t_in, 0.0, 1.0)
	if t <= 0.0:
		return start_pos
	if t >= 1.0:
		return target_pos

	var dur: float = maxf(0.25, flight_duration)
	var span_dist: float = start_pos.distance_to(target_pos)
	var vel_len: float = start_vel.length()
	var launch_dir: Vector3 = (
		start_vel / vel_len
		if vel_len > 0.25
		else Vec3Math.safe_normalize(target_pos - start_pos, Vector3.FORWARD)
	)
	var p1_dist: float = clampf(vel_len * dur * 0.28, span_dist * 0.2, maxf(2.0, span_dist * 0.45))
	var apex_h: float = maxf(1.2, arc_apex_height)
	var p1: Vector3 = start_pos + launch_dir * p1_dist + Vector3.UP * apex_h

	var flat_fwd: Vector3 = Vec3Math.safe_normalize(Vector3(target_fwd.x, 0.0, target_fwd.z), Vector3.FORWARD)
	var p2: Vector3 = target_pos - flat_fwd * minf(2.4, span_dist * 0.25) + Vector3.UP * (apex_h * 0.78)

	var u: float = 1.0 - t
	var u2: float = u * u
	var t2: float = t * t
	return (
		start_pos * (u2 * u)
		+ p1 * (3.0 * u2 * t)
		+ p2 * (3.0 * u * t2)
		+ target_pos * (t2 * t)
	)


## Evaluates a two-phase C1 trajectory that approaches a display cubby strictly from its open front:
## - Phase 1 (t in [0, 0.76]): dramatic open-air jump arc from start_pos to a front portal point
##   strictly in front of the shelf cabinet face, aligning laterally and vertically with the target cubby.
## - Phase 2 (t in [0.76, 1.0]): monotonic C1 constant-deceleration glide straight along +entry_dir
##   from the open portal directly into target_pos (0.0m landing error, zero clipping through other cubbies).
static func evaluate_front_entry_slot_arc(
	start_pos: Vector3,
	start_vel: Vector3,
	target_pos: Vector3,
	entry_dir: Vector3,
	portal_clearance: float,
	arc_apex_height: float,
	t_in: float
) -> Vector3:
	var t: float = clampf(t_in, 0.0, 1.0)
	if t <= 0.0:
		return start_pos
	if t >= 1.0:
		return target_pos

	var fwd: Vector3 = Vec3Math.safe_normalize(Vector3(entry_dir.x, 0.0, entry_dir.z), Vector3.RIGHT)
	var span_fwd: float = (target_pos - start_pos).dot(fwd)
	var clearance: float = clampf(portal_clearance, 1.4, maxf(1.4, span_fwd * 0.42))
	var portal_pos: Vector3 = target_pos - fwd * clearance
	const T_SPLIT: float = 0.76

	if t >= T_SPLIT:
		var w: float = clampf((t - T_SPLIT) / (1.0 - T_SPLIT), 0.0, 1.0)
		var ease_out: float = 1.0 - (1.0 - w) * (1.0 - w)
		return portal_pos.lerp(target_pos, ease_out)

	var u: float = clampf(t / T_SPLIT, 0.0, 1.0)
	var inv_u: float = 1.0 - u
	var inv_u2: float = inv_u * inv_u
	var u2: float = u * u

	var open_vec: Vector3 = portal_pos - start_pos
	var open_span: float = open_vec.length()
	var open_fwd: float = maxf(1.5, open_vec.dot(fwd))
	var vel_len: float = start_vel.length()
	var launch_dir: Vector3 = (
		start_vel / vel_len
		if vel_len > 0.25
		else Vec3Math.safe_normalize(open_vec, fwd)
	)

	# Keep Q1 strictly in open air ahead of the portal plane so the Bezier convex hull never crosses into the shelf.
	var q1_dist: float = clampf(open_span * 0.34, 1.5, maxf(2.0, open_span * 0.45))
	var apex_h: float = maxf(1.4, arc_apex_height)
	var q1: Vector3 = start_pos + launch_dir * q1_dist + Vector3.UP * apex_h
	var q1_excess_fwd: float = (q1 - portal_pos).dot(fwd) + 0.65
	if q1_excess_fwd > 0.0:
		q1 -= fwd * q1_excess_fwd

	# Match Phase 1 exit velocity along +fwd with Phase 2 initial velocity (m0 = 2.0) for C1 continuity.
	var ideal_d_in: float = (2.0 * clearance * T_SPLIT) / (3.0 * (1.0 - T_SPLIT))
	var d_in: float = clampf(ideal_d_in, 1.4, maxf(1.6, open_fwd * 0.68))
	var q2: Vector3 = portal_pos - fwd * d_in

	return (
		start_pos * (inv_u2 * inv_u)
		+ q1 * (3.0 * inv_u2 * u)
		+ q2 * (3.0 * inv_u * u2)
		+ portal_pos * (u2 * u)
	)


## Evaluates a natural ballistic parabola starting with exact (start_pos, start_vel) and applying
## only the minimal constant-acceleration correction needed to land at target_pos at t == 1.0.
## No artificial hover apex, flat portal pause, or slow-motion ease-out deceleration.
static func evaluate_ballistic_correction_arc(
	start_pos: Vector3,
	start_vel: Vector3,
	target_pos: Vector3,
	flight_duration: float,
	t_in: float
) -> Vector3:
	var t: float = clampf(t_in, 0.0, 1.0)
	if t <= 0.0:
		return start_pos
	if t >= 1.0:
		return target_pos

	var dur: float = maxf(0.25, flight_duration)
	var drift_err: Vector3 = target_pos - (start_pos + start_vel * dur)
	return start_pos + start_vel * (t * dur) + drift_err * (t * t)


## Evaluates smooth basis slerp from launch frame to target frame with optional stunt flip/spin.
## Returns exact target orientation (forward, up, right) packed as a Basis at t == 1.0.
static func evaluate_basis_slerp(
	start_fwd: Vector3,
	start_up: Vector3,
	target_fwd: Vector3,
	target_up: Vector3,
	t_in: float,
	flip_turns: float = 0.0,
	spin_turns: float = 0.0
) -> Basis:
	var sf: Vector3 = Vec3Math.safe_normalize(start_fwd, Vector3.FORWARD)
	var su: Vector3 = Vec3Math.safe_normalize(start_up - sf * start_up.dot(sf), Vector3.UP)
	var sr: Vector3 = Vec3Math.safe_normalize(sf.cross(su), Vector3.RIGHT)
	su = Vec3Math.safe_normalize(sr.cross(sf), Vector3.UP)

	var tf: Vector3 = Vec3Math.safe_normalize(target_fwd, Vector3.FORWARD)
	var tu: Vector3 = Vec3Math.safe_normalize(target_up - tf * target_up.dot(tf), Vector3.UP)
	var tr: Vector3 = Vec3Math.safe_normalize(tf.cross(tu), Vector3.RIGHT)
	tu = Vec3Math.safe_normalize(tr.cross(tf), Vector3.UP)

	var q_start := Quaternion(Basis(sr, su, -sf))
	var q_target := Quaternion(Basis(tr, tu, -tf))
	var t: float = clampf(t_in, 0.0, 1.0)
	var smooth_t: float = t * t * (3.0 - 2.0 * t)
	var q_blend: Quaternion = q_start.slerp(q_target, smooth_t).normalized()

	if absf(flip_turns) > 1e-4 and t > 0.0 and t < 1.0:
		var flip_angle: float = TAU * flip_turns * smooth_t
		q_blend = (q_blend * Quaternion(Vector3.RIGHT, flip_angle)).normalized()
	if absf(spin_turns) > 1e-4 and t > 0.0 and t < 1.0:
		var spin_angle: float = TAU * spin_turns * smooth_t
		q_blend = (q_blend * Quaternion(Vector3.UP, spin_angle)).normalized()

	return Basis(q_blend).orthonormalized()


## Returns damped magnetic suspension bounce offset (in meters) after landing in a scripted slot.
static func evaluate_magnetic_settle(settle_elapsed: float) -> float:
	if settle_elapsed <= 0.0 or settle_elapsed >= 0.6:
		return 0.0
	return absf(sin(settle_elapsed * 18.0)) * exp(-settle_elapsed * 7.5) * 0.16

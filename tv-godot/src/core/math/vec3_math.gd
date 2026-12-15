class_name Vec3Math extends RefCounted

static func clamp_f(val: float, lo: float, hi: float) -> float:
	return max(lo, min(hi, val))

static func lerp_v3(a: Vector3, b: Vector3, t: float) -> Vector3:
	return a.lerp(b, t)

static func safe_normalize(v: Vector3, fallback: Vector3 = Vector3.UP) -> Vector3:
	var length_sq: float = v.length_squared()
	if length_sq < 1e-12:
		return fallback
	return v / sqrt(length_sq)

static func project_on_plane(vector: Vector3, plane_normal: Vector3) -> Vector3:
	var n: Vector3 = safe_normalize(plane_normal)
	return vector - n * vector.dot(n)

static func signed_angle(from: Vector3, to: Vector3, axis: Vector3) -> float:
	var f: Vector3 = safe_normalize(from)
	var t: Vector3 = safe_normalize(to)
	var ang: float = f.angle_to(t)
	var cross_v: Vector3 = f.cross(t)
	if cross_v.dot(axis) < 0.0:
		ang = -ang
	return ang

static func hermite_v3(p0: Vector3, m0: Vector3, p1: Vector3, m1: Vector3, t: float) -> Vector3:
	var t2: float = t * t
	var t3: float = t2 * t
	var h00: float = 2.0 * t3 - 3.0 * t2 + 1.0
	var h10: float = t3 - 2.0 * t2 + t
	var h01: float = -2.0 * t3 + 3.0 * t2
	var h11: float = t3 - t2
	return p0 * h00 + m0 * h10 + p1 * h01 + m1 * h11

static func smoothstep(edge0: float, edge1: float, x: float) -> float:
	if edge0 >= edge1:
		return 0.0 if x < edge0 else 1.0
	var t: float = clamp_f((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

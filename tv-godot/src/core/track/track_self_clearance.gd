class_name TrackSelfClearance extends RefCounted
## Fast 2D XZ spatial bucket hash checking non-adjacent track samples for
## vertical self-overlap clearance violations (< MIN_SELF_CLEARANCE_Y).

const CELL_SIZE_M: float = 12.0


class OverlapPair extends RefCounted:
	var idx_a: int = 0
	var idx_b: int = 0
	var dist_xz: float = 0.0
	var dy: float = 0.0

	static func make(p_a: int, p_b: int, p_dxz: float, p_dy: float) -> OverlapPair:
		var p := OverlapPair.new()
		p.idx_a = p_a
		p.idx_b = p_b
		p.dist_xz = p_dxz
		p.dy = p_dy
		return p


static func _arc_distance(s_a: float, s_b: float, total_len: float, is_closed_loop: bool) -> float:
	var d: float = absf(s_a - s_b)
	if is_closed_loop and total_len > 1e-4:
		return minf(d, total_len - d)
	return d


static func find_overlaps(
	samples: Array[SimTypes.TrackSampleData],
	is_closed_loop: bool = false,
	min_clearance_y: float = TrackQualitySpec.MIN_SELF_CLEARANCE_Y,
	min_arc_gap_m: float = TrackQualitySpec.MIN_SELF_ARC_GAP_M
) -> Array[OverlapPair]:
	var out: Array[OverlapPair] = []
	var n: int = samples.size()
	if n < 8:
		return out

	var total_len: float = samples[n - 1].s if n > 0 else 0.0
	var buckets: Dictionary = {}
	var stride: int = 2 # Check every 2nd sample (~1.3m spacing) for speed.

	for i in range(0, n, stride):
		var a: SimTypes.TrackSampleData = samples[i]
		if a == null or a.is_gap or a.is_loop:
			continue
		var cx: int = int(floor(a.pos.x / CELL_SIZE_M))
		var cz: int = int(floor(a.pos.z / CELL_SIZE_M))
		for ox in range(-1, 2):
			for oz in range(-1, 2):
				var key := Vector2i(cx + ox, cz + oz)
				var list_v: Variant = buckets.get(key, null)
				if list_v == null:
					continue
				var list: PackedInt32Array = list_v as PackedInt32Array
				for k in range(list.size()):
					var j: int = list[k]
					var b: SimTypes.TrackSampleData = samples[j]
					if _arc_distance(a.s, b.s, total_len, is_closed_loop) < min_arc_gap_m:
						continue
					var dx: float = a.pos.x - b.pos.x
					var dz: float = a.pos.z - b.pos.z
					var min_xz: float = a.half_width + b.half_width + TrackQualitySpec.SELF_OVERLAP_PAD_M
					if (dx * dx + dz * dz) >= (min_xz * min_xz):
						continue
					var dy: float = absf(a.pos.y - b.pos.y)
					if dy < min_clearance_y:
						out.append(OverlapPair.make(j, i, sqrt(dx * dx + dz * dz), dy))
		var self_key := Vector2i(cx, cz)
		var existing: Variant = buckets.get(self_key, null)
		if existing == null:
			buckets[self_key] = PackedInt32Array([i])
		else:
			var arr: PackedInt32Array = existing as PackedInt32Array
			arr.append(i)
			buckets[self_key] = arr

	return out


static func is_span_clear_of_existing(
	existing_samples: Array[SimTypes.TrackSampleData],
	candidate_pts: Array[Vector3],
	half_width: float,
	min_clearance_y: float = TrackQualitySpec.MIN_SELF_CLEARANCE_Y,
	skip_tail_count: int = 24
) -> bool:
	var n: int = existing_samples.size() - skip_tail_count
	if n <= 0 or candidate_pts.is_empty():
		return true
	var pad: float = TrackQualitySpec.SELF_OVERLAP_PAD_M
	for pt in candidate_pts:
		for i in range(0, n, 3):
			var smp: SimTypes.TrackSampleData = existing_samples[i]
			if smp == null or smp.is_gap or smp.is_loop:
				continue
			var dx: float = pt.x - smp.pos.x
			var dz: float = pt.z - smp.pos.z
			var min_xz: float = half_width + smp.half_width + pad
			if (dx * dx + dz * dz) < (min_xz * min_xz):
				if absf(pt.y - smp.pos.y) < min_clearance_y:
					return false
	return true

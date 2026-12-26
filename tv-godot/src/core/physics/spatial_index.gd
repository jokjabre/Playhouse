class_name SpatialIndex extends RefCounted
## Reusable O(N) nearly-sorted spatial index over racers ordered ascending by track progress `s`.
## Zero per-tick allocations via pre-allocated buffers.


class TrackSpatialIndex extends RefCounted:
	var order: Array[int] = []
	var rank_of: Array[int] = []
	var racer_s: PackedFloat32Array = PackedFloat32Array()
	var racer_lateral: PackedFloat32Array = PackedFloat32Array()
	var racer_draft_eligible: PackedByteArray = PackedByteArray()
	var count: int = 0
	var pack_mean_s: float = 0.0
	var pack_count: int = 0
	var leader_s: float = 0.0
	var loop_length: float = 0.0


static func signed_s_delta(from_s: float, to_s: float, loop_len: float = 0.0) -> float:
	var ds: float = to_s - from_s
	if loop_len > 1e-4:
		var half: float = loop_len * 0.5
		if ds > half:
			ds -= loop_len
		elif ds < -half:
			ds += loop_len
	return ds


static func create_track_spatial_index(capacity: int = 16) -> TrackSpatialIndex:
	var safe_cap: int = maxi(1, capacity)
	var idx := TrackSpatialIndex.new()
	idx.order.resize(safe_cap)
	idx.rank_of.resize(safe_cap)
	idx.racer_s.resize(safe_cap)
	idx.racer_lateral.resize(safe_cap)
	idx.racer_draft_eligible.resize(safe_cap)
	for i in range(safe_cap):
		idx.order[i] = i
		idx.rank_of[i] = i
		idx.racer_s[i] = 0.0
		idx.racer_lateral[i] = 0.0
		idx.racer_draft_eligible[i] = 0
	return idx


## Updates `reuse` in-place from `racers` using insertion sort (O(N) on nearly-sorted packs)
## and computes pack mean/leader metrics in a single zero-allocation pass.
static func build_track_spatial_index(
	racers: Array,
	reuse: TrackSpatialIndex = null,
	grid_racers: Array[StartingGrid.GridRacerState] = [],
	loop_length: float = 0.0
) -> TrackSpatialIndex:
	var n: int = racers.size()
	var idx: TrackSpatialIndex
	if reuse != null and reuse.order.size() >= n:
		idx = reuse
	else:
		idx = create_track_spatial_index(maxi(16, n))

	var was_same_size: bool = (idx.count == n)
	idx.count = n
	idx.loop_length = maxf(0.0, loop_length)

	var order: Array[int] = idx.order
	var rank_of: Array[int] = idx.rank_of
	var use_grid: bool = grid_racers.size() == n

	if not was_same_size:
		for i in range(n):
			order[i] = i

	if use_grid:
		for i in range(n):
			var gr: StartingGrid.GridRacerState = grid_racers[i]
			if gr != null:
				idx.racer_s[i] = gr.s
				idx.racer_lateral[i] = gr.lateral
				idx.racer_draft_eligible[i] = 0 if (
					gr.airborne
					or gr.in_water
					or gr.in_ocean
					or gr.respawning
					or gr.waiting_to_start
				) else 1
			else:
				idx.racer_s[i] = 0.0
				idx.racer_lateral[i] = 0.0
				idx.racer_draft_eligible[i] = 0
	else:
		for i in range(n):
			var sr := racers[i] as SimTypes.RacerStateData
			if sr != null:
				idx.racer_s[i] = sr.s
				idx.racer_lateral[i] = sr.lateral
				var gr_fb := sr as StartingGrid.GridRacerState
				if gr_fb != null:
					idx.racer_draft_eligible[i] = 0 if (
						gr_fb.airborne
						or gr_fb.in_water
						or gr_fb.in_ocean
						or gr_fb.respawning
						or gr_fb.waiting_to_start
					) else 1
				else:
					idx.racer_draft_eligible[i] = 1
			else:
				idx.racer_s[i] = 0.0
				idx.racer_lateral[i] = 0.0
				idx.racer_draft_eligible[i] = 0

	for i in range(1, n):
		var key: int = order[i]
		var key_s: float = idx.racer_s[key]
		var j: int = i - 1
		while j >= 0:
			var cmp_idx: int = order[j]
			if idx.racer_s[cmp_idx] <= key_s:
				break
			order[j + 1] = cmp_idx
			j -= 1
		order[j + 1] = key

	var pack_sum_s: float = 0.0
	var pack_cnt: int = 0
	var lead_s: float = -INF

	if use_grid:
		for rank in range(n):
			var r_idx: int = order[rank]
			rank_of[r_idx] = rank
			var gr: StartingGrid.GridRacerState = grid_racers[r_idx]
			if gr != null and not gr.waiting_to_start and not gr.in_water and not gr.in_ocean and not gr.respawning:
				var s_val: float = gr.s
				if s_val > lead_s:
					lead_s = s_val
				pack_sum_s += s_val
				pack_cnt += 1
	else:
		for rank in range(n):
			var r_idx: int = order[rank]
			rank_of[r_idx] = rank
			var gr := racers[r_idx] as StartingGrid.GridRacerState
			if gr != null:
				if not gr.waiting_to_start and not gr.in_water and not gr.in_ocean and not gr.respawning:
					if gr.s > lead_s:
						lead_s = gr.s
					pack_sum_s += gr.s
					pack_cnt += 1
			else:
				var sr := racers[r_idx] as SimTypes.RacerStateData
				if sr != null:
					if sr.s > lead_s:
						lead_s = sr.s
					pack_sum_s += sr.s
					pack_cnt += 1

	idx.pack_count = pack_cnt
	if pack_cnt > 0:
		idx.pack_mean_s = pack_sum_s / float(pack_cnt)
		idx.leader_s = lead_s
	elif n > 0:
		var fallback_s: float = idx.racer_s[0]
		idx.pack_mean_s = fallback_s
		idx.leader_s = fallback_s
	else:
		idx.pack_mean_s = 0.0
		idx.leader_s = 0.0

	return idx


## Visits all neighbors of `racer_idx` whose `s` lies inside `[racer.s - behind_dist, racer.s + ahead_dist]`.
static func for_each_nearby_by_s(
	racers: Array,
	index: TrackSpatialIndex,
	racer_idx: int,
	behind_dist: float,
	ahead_dist: float,
	visitor: Callable
) -> void:
	if index == null or racer_idx < 0 or racer_idx >= racers.size():
		return
	var rank: int = index.rank_of[racer_idx]
	var base_s: float = index.racer_s[racer_idx]
	var order: Array[int] = index.order
	var count: int = index.count

	var loop_len: float = index.loop_length
	var is_loop: bool = loop_len > 1e-4

	for k in range(rank + 1, count):
		var other_idx: int = order[k]
		var ds: float = index.racer_s[other_idx] - base_s
		if ds > ahead_dist:
			break
		var other := racers[other_idx] as SimTypes.RacerStateData
		if other != null and bool(visitor.call(other, other_idx, ds)):
			return

	if is_loop and (base_s + ahead_dist) >= loop_len:
		for k_wrap in range(0, rank):
			var other_idx: int = order[k_wrap]
			var ds: float = (index.racer_s[other_idx] + loop_len) - base_s
			if ds > ahead_dist:
				break
			var other := racers[other_idx] as SimTypes.RacerStateData
			if other != null and bool(visitor.call(other, other_idx, ds)):
				return

	var k_back: int = rank - 1
	while k_back >= 0:
		var other_idx: int = order[k_back]
		var ds: float = index.racer_s[other_idx] - base_s
		if -ds > behind_dist:
			break
		var other := racers[other_idx] as SimTypes.RacerStateData
		if other != null and bool(visitor.call(other, other_idx, ds)):
			return
		k_back -= 1

	if is_loop and (base_s - behind_dist) < 0.0:
		var k_wrap_back: int = count - 1
		while k_wrap_back > rank:
			var other_idx: int = order[k_wrap_back]
			var ds: float = (index.racer_s[other_idx] - loop_len) - base_s
			if -ds > behind_dist:
				break
			var other := racers[other_idx] as SimTypes.RacerStateData
			if other != null and bool(visitor.call(other, other_idx, ds)):
				return
			k_wrap_back -= 1

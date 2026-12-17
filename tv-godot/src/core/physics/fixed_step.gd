class_name FixedStep extends RefCounted
## Deterministic fixed simulation accumulator (120 Hz) and flat pose interpolation buffer.

const FIXED_STEP_DT: float = 1.0 / 120.0
const MAX_FIXED_STEPS_PER_FRAME: int = 12
const POSE_STRIDE: int = 16


class PoseBuffer extends RefCounted:
	var data: PackedFloat32Array = PackedFloat32Array()

	func ensure_racers(racer_count: int) -> void:
		var needed: int = racer_count * POSE_STRIDE
		if data.size() < needed:
			data.resize(needed)


var fixed_dt: float = FIXED_STEP_DT
var physics_hz: float = 120.0
var max_steps_per_frame: int = MAX_FIXED_STEPS_PER_FRAME
var skip_pose_capture: bool = false
var _accumulator: float = 0.0
var last_steps_run: int = 0
var last_alpha: float = 0.0
var prev_poses_buf: PoseBuffer = PoseBuffer.new()


func _init(p_fixed_dt: float = FIXED_STEP_DT, p_max_steps_per_frame: int = MAX_FIXED_STEPS_PER_FRAME) -> void:
	fixed_dt = p_fixed_dt
	physics_hz = 1.0 / fixed_dt if fixed_dt > 0.0 else 120.0
	max_steps_per_frame = p_max_steps_per_frame


func get_accumulator() -> float:
	return _accumulator


func get_alpha() -> float:
	if fixed_dt <= 0.0:
		return 0.0
	return clampf(_accumulator / fixed_dt, 0.0, 1.0)


func set_max_steps_per_frame(max_steps: int) -> void:
	max_steps_per_frame = clampi(max_steps, 1, MAX_FIXED_STEPS_PER_FRAME)


func set_physics_hz(hz: float) -> void:
	physics_hz = clampf(hz, 30.0, 240.0)
	fixed_dt = 1.0 / physics_hz
	_accumulator = minf(_accumulator, fixed_dt * float(max_steps_per_frame))


func get_physics_hz() -> float:
	return physics_hz


func set_pose_interpolation_enabled(enabled: bool) -> void:
	skip_pose_capture = not enabled


func reset() -> void:
	_accumulator = 0.0
	last_steps_run = 0
	last_alpha = 0.0


func advance(
	sim_dt: float,
	on_sub_step: Callable,
	on_before_last_step: Callable = Callable()
) -> int:
	var max_frame_dt: float = fixed_dt * float(max_steps_per_frame)
	var clamped_dt: float = minf(maxf(0.0, sim_dt), max_frame_dt)
	_accumulator = minf(_accumulator + clamped_dt, max_frame_dt)
	var steps: int = int(floorf(_accumulator / fixed_dt + 1e-9))
	for i in range(steps):
		if i == steps - 1 and on_before_last_step.is_valid():
			on_before_last_step.call()
		if on_sub_step.is_valid():
			on_sub_step.call(fixed_dt, i, steps)
		_accumulator = maxf(0.0, _accumulator - fixed_dt)
	last_steps_run = steps
	last_alpha = 1.0 if skip_pose_capture else get_alpha()
	return steps


static func capture_racer_poses_into(racers: Array, buf: PoseBuffer) -> void:
	if buf == null:
		return
	var n: int = racers.size()
	buf.ensure_racers(n)
	for i in range(n):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		var o: int = i * POSE_STRIDE
		buf.data[o] = r.pos.x
		buf.data[o + 1] = r.pos.y
		buf.data[o + 2] = r.pos.z
		buf.data[o + 3] = r.forward.x
		buf.data[o + 4] = r.forward.y
		buf.data[o + 5] = r.forward.z
		buf.data[o + 6] = r.up.x
		buf.data[o + 7] = r.up.y
		buf.data[o + 8] = r.up.z
		buf.data[o + 9] = r.right.x
		buf.data[o + 10] = r.right.y
		buf.data[o + 11] = r.right.z
		buf.data[o + 12] = r.pitch_offset
		buf.data[o + 13] = r.yaw_offset
		buf.data[o + 14] = r.roll_offset
		buf.data[o + 15] = r.wheel_spin


static func snap_discontinuous_poses_into(buf: PoseBuffer, racers: Array) -> void:
	if buf == null:
		return
	@warning_ignore("integer_division")
	var max_check: int = mini(racers.size(), buf.data.size() / POSE_STRIDE)
	for i in range(max_check):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		var o: int = i * POSE_STRIDE
		var dx: float = r.pos.x - buf.data[o]
		var dy: float = r.pos.y - buf.data[o + 1]
		var dz: float = r.pos.z - buf.data[o + 2]
		var dist_sq: float = dx * dx + dy * dy + dz * dz
		if r.just_respawned or r.hidden_for_respawn or dist_sq > 6.25:
			buf.data[o] = r.pos.x
			buf.data[o + 1] = r.pos.y
			buf.data[o + 2] = r.pos.z
			buf.data[o + 3] = r.forward.x
			buf.data[o + 4] = r.forward.y
			buf.data[o + 5] = r.forward.z
			buf.data[o + 6] = r.up.x
			buf.data[o + 7] = r.up.y
			buf.data[o + 8] = r.up.z
			buf.data[o + 9] = r.right.x
			buf.data[o + 10] = r.right.y
			buf.data[o + 11] = r.right.z
			buf.data[o + 12] = r.pitch_offset
			buf.data[o + 13] = r.yaw_offset
			buf.data[o + 14] = r.roll_offset
			buf.data[o + 15] = r.wheel_spin


static func capture_racer_poses(
	racers: Array,
	target: PackedFloat32Array = PackedFloat32Array()
) -> PackedFloat32Array:
	var n: int = racers.size()
	var needed: int = n * POSE_STRIDE
	var out: PackedFloat32Array = target
	if out.size() < needed:
		out.resize(needed)
	for i in range(n):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		var o: int = i * POSE_STRIDE
		out[o] = r.pos.x
		out[o + 1] = r.pos.y
		out[o + 2] = r.pos.z
		out[o + 3] = r.forward.x
		out[o + 4] = r.forward.y
		out[o + 5] = r.forward.z
		out[o + 6] = r.up.x
		out[o + 7] = r.up.y
		out[o + 8] = r.up.z
		out[o + 9] = r.right.x
		out[o + 10] = r.right.y
		out[o + 11] = r.right.z
		out[o + 12] = r.pitch_offset
		out[o + 13] = r.yaw_offset
		out[o + 14] = r.roll_offset
		out[o + 15] = r.wheel_spin
	return out


static func snap_discontinuous_poses(
	prev_poses: PackedFloat32Array,
	racers: Array
) -> PackedFloat32Array:
	var out: PackedFloat32Array = prev_poses
	@warning_ignore("integer_division")
	var max_check: int = mini(racers.size(), out.size() / POSE_STRIDE)
	for i in range(max_check):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		var o: int = i * POSE_STRIDE
		var dx: float = r.pos.x - out[o]
		var dy: float = r.pos.y - out[o + 1]
		var dz: float = r.pos.z - out[o + 2]
		var dist_sq: float = dx * dx + dy * dy + dz * dz
		if r.just_respawned or r.hidden_for_respawn or dist_sq > 6.25:
			out[o] = r.pos.x
			out[o + 1] = r.pos.y
			out[o + 2] = r.pos.z
			out[o + 3] = r.forward.x
			out[o + 4] = r.forward.y
			out[o + 5] = r.forward.z
			out[o + 6] = r.up.x
			out[o + 7] = r.up.y
			out[o + 8] = r.up.z
			out[o + 9] = r.right.x
			out[o + 10] = r.right.y
			out[o + 11] = r.right.z
			out[o + 12] = r.pitch_offset
			out[o + 13] = r.yaw_offset
			out[o + 14] = r.roll_offset
			out[o + 15] = r.wheel_spin
	return out

class_name FreeBodyBridge extends Node3D
## On-demand Godot PhysicsServer3D bridge for Natural finishes that opt into full 3D
## rigid-body pileups or tumbling (`FinishController.uses_3d_physics() == true`).
## Keeps PhysicsServer3D completely inactive (zero CPU cost) for all standard scenes.

const MAX_POOLED_BODIES: int = 16
const CAR_COLLIDER_SIZE: Vector3 = Vector3(0.85, 0.55, 1.85)

var _active: bool = false
var _bodies: Array[RigidBody3D] = []
var _body_racer_indices: PackedInt32Array = PackedInt32Array()
var _pad_floor: StaticBody3D = null
var _pad_floor_shape: BoxShape3D = null


func _init() -> void:
	name = "FreeBodyBridge"
	_body_racer_indices.resize(MAX_POOLED_BODIES)
	for i in range(MAX_POOLED_BODIES):
		_body_racer_indices[i] = -1


func _ready() -> void:
	_ensure_pool_initialized()
	deactivate()


func is_active() -> bool:
	return _active


func activate(finish_pad: LocationBlueprint.FinishPadSlot, enabled: bool) -> void:
	_ensure_pool_initialized()
	if not enabled:
		deactivate()
		return

	_reset_all_bodies()
	_configure_pad_floor(finish_pad)
	_active = true
	PhysicsServer3D.set_active(true)


func deactivate() -> void:
	_reset_all_bodies()
	if _pad_floor != null:
		_pad_floor.collision_layer = 0
		_pad_floor.collision_mask = 0
	_active = false
	PhysicsServer3D.set_active(false)


func handoff_racer(racer_index: int, racer: StartingGrid.GridRacerState) -> bool:
	if not _active or racer == null:
		return false
	if racer_index < 0 or racer_index >= _bodies.size():
		return false

	var body: RigidBody3D = _bodies[racer_index]
	if body == null:
		return false

	var fwd: Vector3 = racer.forward
	if fwd.length_squared() < 1e-6:
		fwd = Vector3(0.0, 0.0, -1.0)
	else:
		fwd = fwd.normalized()
	var up_v: Vector3 = racer.up
	if up_v.length_squared() < 1e-6:
		up_v = Vector3.UP
	else:
		up_v = up_v.normalized()
	var right_v: Vector3 = fwd.cross(up_v)
	if right_v.length_squared() < 1e-6:
		right_v = Vector3.RIGHT
	else:
		right_v = right_v.normalized()
	up_v = right_v.cross(fwd).normalized()

	var xform := Transform3D(Basis(right_v, up_v, -fwd), racer.pos)
	body.global_transform = xform
	body.linear_velocity = racer.vel
	body.angular_velocity = Vector3(racer.ang_vel_x, racer.ang_vel_y, racer.ang_vel_z)
	body.collision_layer = 1
	body.collision_mask = 1
	body.freeze = false
	body.sleeping = false
	_body_racer_indices[racer_index] = racer_index
	racer.finish_free_body_active = true
	return true


func sync_to_racers(racers: Array) -> void:
	if not _active:
		return
	var count: int = mini(_bodies.size(), racers.size())
	for i in range(count):
		if _body_racer_indices[i] < 0:
			continue
		var raw_racer: Variant = racers[i]
		var body: RigidBody3D = _bodies[i]
		if not (raw_racer is StartingGrid.GridRacerState) or body == null:
			continue
		var racer := raw_racer as StartingGrid.GridRacerState
		if not racer.finish_free_body_active:
			continue
		var xf: Transform3D = body.global_transform
		var b: Basis = xf.basis.orthonormalized()
		racer.pos = xf.origin
		racer.right = b.x
		racer.up = b.y
		racer.forward = -b.z
		racer.vel = body.linear_velocity
		racer.speed = racer.vel.length()
		racer.ang_vel_x = body.angular_velocity.x
		racer.ang_vel_y = body.angular_velocity.y
		racer.ang_vel_z = body.angular_velocity.z


func _ensure_pool_initialized() -> void:
	if not _bodies.is_empty():
		return

	_pad_floor = StaticBody3D.new()
	_pad_floor.name = "FinishPadFloorCollider"
	_pad_floor.collision_layer = 0
	_pad_floor.collision_mask = 0
	var floor_col := CollisionShape3D.new()
	_pad_floor_shape = BoxShape3D.new()
	_pad_floor_shape.size = Vector3(40.0, 1.0, 40.0)
	floor_col.shape = _pad_floor_shape
	_pad_floor.add_child(floor_col)
	add_child(_pad_floor)

	var car_shape := BoxShape3D.new()
	car_shape.size = CAR_COLLIDER_SIZE

	for i in range(MAX_POOLED_BODIES):
		var body := RigidBody3D.new()
		body.name = "FreeCarBody_%d" % i
		body.mass = 1.2
		body.gravity_scale = 1.5
		body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		body.freeze = true
		body.collision_layer = 0
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		col.shape = car_shape
		body.add_child(col)
		add_child(body)
		_bodies.append(body)


func _configure_pad_floor(finish_pad: LocationBlueprint.FinishPadSlot) -> void:
	if _pad_floor == null or _pad_floor_shape == null:
		return
	if finish_pad != null and finish_pad.pad_bounds.has_volume():
		var b: AABB = finish_pad.pad_bounds
		_pad_floor_shape.size = Vector3(maxf(4.0, b.size.x), 1.0, maxf(4.0, b.size.z))
		_pad_floor.position = Vector3(
			b.position.x + b.size.x * 0.5,
			b.position.y - 0.5,
			b.position.z + b.size.z * 0.5
		)
	else:
		_pad_floor_shape.size = Vector3(80.0, 1.0, 80.0)
		_pad_floor.position = Vector3(0.0, -0.5, 0.0)
	_pad_floor.collision_layer = 1
	_pad_floor.collision_mask = 1


func _reset_all_bodies() -> void:
	for i in range(_bodies.size()):
		_body_racer_indices[i] = -1
		var body: RigidBody3D = _bodies[i]
		if body != null:
			body.freeze = true
			body.collision_layer = 0
			body.collision_mask = 0
			body.linear_velocity = Vector3.ZERO
			body.angular_velocity = Vector3.ZERO

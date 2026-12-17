class_name ParticlePool extends Node3D
## Single-draw-call GPU-friendly pooled particle emitter for TV hardware.
## Uses one MultiMeshInstance3D capped at 256 instances with dense active-slot
## packing and zero per-frame heap allocations in step(dt).

const MAX_PARTICLES: int = 256

const SPLASH_COLORS: Array[Color] = [
	Color(1.0, 1.0, 1.0, 1.0),
	Color(0.878, 0.949, 0.996, 1.0),
	Color(0.490, 0.827, 0.988, 1.0),
	Color(0.220, 0.741, 0.973, 1.0),
]

const BOOST_COLORS: Array[Color] = [
	Color(0.220, 0.741, 0.973, 1.0),
	Color(0.490, 0.827, 0.988, 1.0),
	Color(0.980, 0.800, 0.082, 1.0),
	Color(0.984, 0.573, 0.235, 1.0),
]

const SPARK_COLORS: Array[Color] = [
	Color(0.996, 0.941, 0.541, 1.0),
	Color(0.980, 0.800, 0.082, 1.0),
	Color(0.984, 0.573, 0.235, 1.0),
	Color(1.0, 1.0, 1.0, 1.0),
]

const DUST_COLORS: Array[Color] = [
	Color(0.996, 0.953, 0.780, 1.0),
	Color(0.992, 0.902, 0.541, 1.0),
	Color(0.992, 0.729, 0.455, 1.0),
	Color(0.886, 0.910, 0.941, 1.0),
]

const CONFETTI_COLORS: Array[Color] = [
	Color(1.0, 0.353, 0.039, 1.0),
	Color(0.980, 0.800, 0.082, 1.0),
	Color(0.055, 0.647, 0.914, 1.0),
	Color(0.133, 0.773, 0.369, 1.0),
	Color(0.957, 0.247, 0.369, 1.0),
	Color(0.659, 0.333, 0.969, 1.0),
]

var _initialized: bool = false
var _mesh_instance: MultiMeshInstance3D = null
var _multimesh: MultiMesh = null

var _active_count: int = 0
var _overwrite_cursor: int = 0
var _budget_scale: float = 1.0

## Pre-allocated SoA buffers (zero allocations during emit/step).
var _pos: PackedVector3Array = PackedVector3Array()
var _vel: PackedVector3Array = PackedVector3Array()
var _life: PackedFloat32Array = PackedFloat32Array()
var _max_life: PackedFloat32Array = PackedFloat32Array()
var _gravity: PackedFloat32Array = PackedFloat32Array()
var _size: PackedFloat32Array = PackedFloat32Array()
var _stretch: PackedFloat32Array = PackedFloat32Array()
var _color: PackedColorArray = PackedColorArray()


func _init() -> void:
	_ensure_initialized()


func _ready() -> void:
	_ensure_initialized()


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true

	_pos.resize(MAX_PARTICLES)
	_vel.resize(MAX_PARTICLES)
	_life.resize(MAX_PARTICLES)
	_max_life.resize(MAX_PARTICLES)
	_gravity.resize(MAX_PARTICLES)
	_size.resize(MAX_PARTICLES)
	_stretch.resize(MAX_PARTICLES)
	_color.resize(MAX_PARTICLES)

	var sphere := SphereMesh.new()
	sphere.radius = 0.16
	sphere.height = 0.32
	sphere.radial_segments = 8
	sphere.rings = 4

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color.WHITE
	sphere.material = mat

	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.instance_count = MAX_PARTICLES
	_multimesh.visible_instance_count = 0
	_multimesh.mesh = sphere

	_mesh_instance = MultiMeshInstance3D.new()
	_mesh_instance.name = "ParticleMultiMesh"
	_mesh_instance.multimesh = _multimesh
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_instance.custom_aabb = AABB(Vector3(-5000.0, -5000.0, -5000.0), Vector3(10000.0, 10000.0, 10000.0))
	_mesh_instance.visible = false
	add_child(_mesh_instance)


func clear() -> void:
	_ensure_initialized()
	_active_count = 0
	_overwrite_cursor = 0
	_multimesh.visible_instance_count = 0
	if _mesh_instance != null:
		_mesh_instance.visible = false


func get_active_count() -> int:
	return _active_count


func get_multimesh_instance() -> MultiMeshInstance3D:
	return _mesh_instance


func apply_quality_profile(profile: RenderQualityProfile) -> void:
	_budget_scale = clampf(profile.particle_budget_scale, 0.25, 1.0) if profile != null else 1.0


func _scaled_count(base_count: int) -> int:
	if _budget_scale >= 0.99:
		return base_count
	return maxi(1, roundi(float(base_count) * _budget_scale))


func emit_splash(pos: Vector3, intensity: float = 1.0) -> void:
	_ensure_initialized()
	var power := clampf(intensity, 0.65, 1.85)
	var plume_count := _scaled_count(mini(28, maxi(8, roundi(18.0 * power))))
	for i in range(plume_count):
		var ang := randf() * TAU
		var spd := (1.6 + randf() * 4.8) * power
		var p := Vector3(
			pos.x + (randf() - 0.5) * 1.25,
			pos.y + 0.14,
			pos.z + (randf() - 0.5) * 1.25
		)
		var v := Vector3(
			cos(ang) * spd,
			(6.2 + randf() * 7.8) * power,
			sin(ang) * spd
		)
		var col := SPLASH_COLORS[randi() % SPLASH_COLORS.size()]
		_alloc_slot(p, v, 0.85 + randf() * 0.65, 15.2, 1.15 + randf() * 1.25, 1.65, col)

	var ring_count := _scaled_count(10)
	var inv_ring: float = 1.0 / float(ring_count)
	for i in range(ring_count):
		var ang := float(i) * inv_ring * TAU + randf() * 0.3
		var spd := (4.4 + randf() * 3.4) * power
		var p := Vector3(
			pos.x + cos(ang) * 0.65,
			pos.y + 0.22,
			pos.z + sin(ang) * 0.65
		)
		var v := Vector3(
			cos(ang) * spd,
			2.4 + randf() * 2.8,
			sin(ang) * spd
		)
		var col := SPLASH_COLORS[0] if (i % 2 == 0) else SPLASH_COLORS[1]
		_alloc_slot(p, v, 0.55 + randf() * 0.45, 7.5, 1.6 + randf() * 1.0, 1.0, col)


func emit_trough_spray(pos: Vector3, vel: Vector3 = Vector3.ZERO) -> void:
	_ensure_initialized()
	var speed := vel.length()
	var scale := clampf(0.75 + speed * 0.035, 0.75, 1.6)
	var count := _scaled_count(mini(12, maxi(4, roundi(6.0 * scale))))
	for i in range(count):
		var ang := randf() * TAU
		var radial := (1.8 + randf() * 3.6) * scale
		var p := Vector3(
			pos.x + (randf() - 0.5) * 0.9,
			pos.y + 0.12,
			pos.z + (randf() - 0.5) * 0.9
		)
		var v := Vector3(
			vel.x * 0.35 + cos(ang) * radial,
			vel.y * 0.2 + (4.2 + randf() * 4.8) * scale,
			vel.z * 0.35 + sin(ang) * radial
		)
		var col := SPLASH_COLORS[randi() % SPLASH_COLORS.size()]
		_alloc_slot(p, v, 0.48 + randf() * 0.38, 13.8, 0.9 + randf() * 0.85, 1.45, col)


func emit_boost(pos: Vector3, forward: Vector3 = Vector3.FORWARD) -> void:
	_ensure_initialized()
	var fwd := forward.normalized() if forward.length_squared() > 1e-6 else Vector3.FORWARD
	var count := _scaled_count(3)
	for i in range(count):
		var p := Vector3(
			pos.x - fwd.x * 0.82 + (randf() - 0.5) * 0.24,
			pos.y + 0.15 + randf() * 0.08,
			pos.z - fwd.z * 0.82 + (randf() - 0.5) * 0.24
		)
		var back_speed := 7.0 + randf() * 4.5
		var v := Vector3(
			-fwd.x * back_speed + (randf() - 0.5) * 1.1,
			-fwd.y * 3.0 + 0.35 + randf() * 0.6,
			-fwd.z * back_speed + (randf() - 0.5) * 1.1
		)
		var col := BOOST_COLORS[randi() % BOOST_COLORS.size()]
		_alloc_slot(p, v, 0.16 + randf() * 0.10, -0.6, 0.28 + randf() * 0.18, 2.4, col)


func emit_spark(pos: Vector3, normal: Vector3 = Vector3.UP) -> void:
	_ensure_initialized()
	var nrm := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var count := _scaled_count(4)
	for i in range(count):
		var p := Vector3(
			pos.x + nrm.x * 0.18 + (randf() - 0.5) * 0.16,
			pos.y + 0.22 + randf() * 0.18,
			pos.z + nrm.z * 0.18 + (randf() - 0.5) * 0.16
		)
		var kick := 2.4 + randf() * 3.8
		var v := Vector3(
			nrm.x * kick + (randf() - 0.5) * 3.2,
			2.2 + nrm.y * 1.5 + randf() * 3.4,
			nrm.z * kick + (randf() - 0.5) * 3.2
		)
		var col := SPARK_COLORS[randi() % SPARK_COLORS.size()]
		_alloc_slot(p, v, 0.18 + randf() * 0.14, 13.5, 0.26 + randf() * 0.20, 2.4, col)


func emit_wall_sparks(pos: Vector3, right: Vector3, side_sign: float) -> void:
	var inward := -right.normalized() * side_sign if right.length_squared() > 1e-6 else Vector3.UP
	var offset_pos := pos + right.normalized() * (side_sign * 0.72)
	emit_spark(offset_pos, inward)


func emit_landing_dust(pos: Vector3, normal: Vector3 = Vector3.UP, right: Vector3 = Vector3.RIGHT, intensity: float = 1.0) -> void:
	_ensure_initialized()
	var count := _scaled_count(mini(8, maxi(3, roundi(intensity * 7.0))))
	for i in range(count):
		var side_sign := 1.0 if (i % 2 == 0) else -1.0
		var spread := 1.6 + randf() * 2.4
		var p := Vector3(
			pos.x + right.x * side_sign * 0.34 + (randf() - 0.5) * 0.35,
			pos.y + 0.08 + normal.y * 0.06,
			pos.z + right.z * side_sign * 0.34 + (randf() - 0.5) * 0.35
		)
		var v := Vector3(
			right.x * side_sign * spread + (randf() - 0.5) * 1.2,
			0.9 + randf() * 1.5,
			right.z * side_sign * spread + (randf() - 0.5) * 1.2
		)
		var col := DUST_COLORS[randi() % DUST_COLORS.size()]
		_alloc_slot(p, v, 0.32 + randf() * 0.24, 2.8, 0.75 + randf() * 0.65, 1.0, col)


func emit_confetti(pos: Vector3, count: int = 16) -> void:
	_ensure_initialized()
	var clamped_count := _scaled_count(mini(32, maxi(1, count)))
	for i in range(clamped_count):
		var p := Vector3(
			pos.x + (randf() - 0.5) * 2.8,
			pos.y + (randf() - 0.5) * 0.4,
			pos.z + (randf() - 0.5) * 2.8
		)
		var v := Vector3(
			(randf() - 0.5) * 10.0,
			4.0 + randf() * 8.0,
			(randf() - 0.5) * 10.0
		)
		var col := CONFETTI_COLORS[randi() % CONFETTI_COLORS.size()]
		_alloc_slot(p, v, 1.0 + randf() * 0.8, 10.5, 1.1 + randf() * 0.9, 1.0, col)


func step(dt: float) -> void:
	if dt <= 0.0:
		return
	if _active_count == 0:
		if _multimesh != null and _multimesh.visible_instance_count != 0:
			_multimesh.visible_instance_count = 0
		if _mesh_instance != null and _mesh_instance.visible:
			_mesh_instance.visible = false
		return

	var i: int = 0
	while i < _active_count:
		var life := _life[i] + dt
		var max_life := _max_life[i]
		if life >= max_life:
			_remove_slot_swap(i)
			continue

		_life[i] = life
		var v := _vel[i]
		v.y -= _gravity[i] * dt
		_vel[i] = v

		var p := _pos[i] + v * dt
		_pos[i] = p

		var fade := 1.0 - (life / max_life)
		var sz := _size[i] * fade
		var stretch := _stretch[i]
		var basis: Basis
		if stretch > 1.001 and v.length_squared() > 1e-4:
			basis = _stretched_basis(v, sz * 0.55, sz * stretch)
		else:
			basis = Basis(Vector3(sz, 0.0, 0.0), Vector3(0.0, sz, 0.0), Vector3(0.0, 0.0, sz))

		_multimesh.set_instance_transform(i, Transform3D(basis, p))
		i += 1

	_multimesh.visible_instance_count = _active_count
	if _mesh_instance != null:
		_mesh_instance.visible = _active_count > 0


func _alloc_slot(
	p: Vector3,
	v: Vector3,
	max_life: float,
	gravity: float,
	size: float,
	stretch: float,
	col: Color
) -> void:
	var idx: int
	if _active_count < MAX_PARTICLES:
		idx = _active_count
		_active_count += 1
	else:
		idx = _overwrite_cursor
		_overwrite_cursor = (_overwrite_cursor + 1) % MAX_PARTICLES

	_pos[idx] = p
	_vel[idx] = v
	_life[idx] = 0.0
	_max_life[idx] = maxf(0.02, max_life)
	_gravity[idx] = gravity
	_size[idx] = size
	_stretch[idx] = stretch
	_color[idx] = col

	var basis: Basis
	if stretch > 1.001 and v.length_squared() > 1e-4:
		basis = _stretched_basis(v, size * 0.55, size * stretch)
	else:
		basis = Basis(Vector3(size, 0.0, 0.0), Vector3(0.0, size, 0.0), Vector3(0.0, 0.0, size))

	_multimesh.set_instance_transform(idx, Transform3D(basis, p))
	_multimesh.set_instance_color(idx, col)
	_multimesh.visible_instance_count = _active_count
	if _mesh_instance != null and not _mesh_instance.visible:
		_mesh_instance.visible = true


func _remove_slot_swap(idx: int) -> void:
	var last := _active_count - 1
	if idx < last:
		_pos[idx] = _pos[last]
		_vel[idx] = _vel[last]
		_life[idx] = _life[last]
		_max_life[idx] = _max_life[last]
		_gravity[idx] = _gravity[last]
		_size[idx] = _size[last]
		_stretch[idx] = _stretch[last]
		var moved_col: Color = _color[last]
		_color[idx] = moved_col
		_multimesh.set_instance_color(idx, moved_col)
	_active_count = last


func _stretched_basis(vel: Vector3, radial_scale: float, length_scale: float) -> Basis:
	var y_axis := vel.normalized()
	var ref := Vector3.FORWARD if absf(y_axis.dot(Vector3.FORWARD)) < 0.99 else Vector3.RIGHT
	var x_axis := y_axis.cross(ref).normalized()
	var z_axis := x_axis.cross(y_axis).normalized()
	return Basis(x_axis * radial_scale, y_axis * length_scale, z_axis * radial_scale)

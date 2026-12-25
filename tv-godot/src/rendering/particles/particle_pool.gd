class_name ParticlePool extends Node3D
## Single-draw-call GPU-offloaded pooled particle emitter for TV & Web.
## Encodes ballistic spawn parameters once at emit time into a MultiMesh (capped at
## 256 instances). step(dt) is O(1): advances visual_time and writes a single uniform.

const MAX_PARTICLES: int = 256
const PARTICLE_SHADER: Shader = preload("res://src/rendering/particles/particle_ballistic.gdshader")

const SPLASH_COLORS: Array[Color] = [
	Color(1.0, 1.0, 1.0, 1.0),
	Color(0.878, 0.949, 0.996, 1.0),
	Color(0.490, 0.827, 0.988, 1.0),
	Color(0.220, 0.741, 0.973, 1.0),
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
var _shader_mat: ShaderMaterial = null

var _active_count: int = 0
var _overwrite_cursor: int = 0
var _budget_scale: float = 1.0
var _visual_time: float = 0.0
var _max_expiry_time: float = 0.0


func _init() -> void:
	_ensure_initialized()


func _ready() -> void:
	_ensure_initialized()


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true

	var sphere := SphereMesh.new()
	sphere.radius = 0.16
	sphere.height = 0.32
	sphere.radial_segments = 8
	sphere.rings = 4

	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = PARTICLE_SHADER
	_shader_mat.set_shader_parameter("visual_time", 0.0)
	sphere.material = _shader_mat

	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.use_custom_data = true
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
	_visual_time = 0.0
	_max_expiry_time = 0.0
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("visual_time", 0.0)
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
			pos.x + (randf() - 0.5) * 2.4,
			pos.y + (randf() - 0.5) * 0.4,
			pos.z + (randf() - 0.5) * 2.4
		)
		var v := Vector3(
			(randf() - 0.5) * 8.0,
			3.8 + randf() * 6.5,
			(randf() - 0.5) * 8.0
		)
		var col := CONFETTI_COLORS[randi() % CONFETTI_COLORS.size()]
		_alloc_slot(p, v, 0.9 + randf() * 0.7, 10.5, 0.48 + randf() * 0.42, 1.0, col)


func step(dt: float) -> void:
	if dt <= 0.0 or _active_count == 0:
		return
	_visual_time += dt
	if _visual_time >= _max_expiry_time:
		clear()
		return
	_shader_mat.set_shader_parameter("visual_time", _visual_time)


func _alloc_slot(
	p: Vector3,
	v: Vector3,
	max_life: float,
	gravity: float,
	size: float,
	stretch: float,
	col: Color
) -> void:
	var idx: int = _overwrite_cursor
	_overwrite_cursor = (_overwrite_cursor + 1) % MAX_PARTICLES
	if _active_count < MAX_PARTICLES:
		_active_count += 1

	var safe_life: float = maxf(0.02, max_life)
	var expiry: float = _visual_time + safe_life
	if expiry > _max_expiry_time:
		_max_expiry_time = expiry

	# Encode static spawn parameters once per slot:
	#   basis.x = v0, basis.z.z = stretch, origin = p0
	#   custom  = (spawn_time, max_life, gravity, size)
	var packed_basis := Basis(v, Vector3.UP, Vector3(0.0, 0.0, stretch))
	_multimesh.set_instance_transform(idx, Transform3D(packed_basis, p))
	_multimesh.set_instance_color(idx, col)
	_multimesh.set_instance_custom_data(idx, Color(_visual_time, safe_life, gravity, size))
	_multimesh.visible_instance_count = _active_count
	if _mesh_instance != null and not _mesh_instance.visible:
		_mesh_instance.visible = true

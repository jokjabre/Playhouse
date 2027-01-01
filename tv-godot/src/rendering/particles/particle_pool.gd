class_name ParticlePool extends Node3D
## 3-layer GPU-offloaded pooled particle emitter (3 draw calls total, O(1) per-frame step):
##   Layer 1 (ballistic): water droplets, trough spray, confetti, grit chips
##   Layer 2 (additive):  velocity-stretched metal sparks & slipstream air ribbons
##   Layer 3 (soft):      camera-facing billowing tire smoke, landing dust & foam mist

const MAX_PARTICLES: int = 384
const MAX_ADDITIVE: int = 384
const MAX_SOFT: int = 320

const PARTICLE_SHADER: Shader = preload("res://src/rendering/particles/particle_ballistic.gdshader")
const PARTICLE_ADDITIVE_SHADER: Shader = preload("res://src/rendering/particles/particle_additive.gdshader")
const PARTICLE_SOFT_SHADER: Shader = preload("res://src/rendering/particles/particle_soft.gdshader")

const SPLASH_COLORS: Array[Color] = [
	Color(1.0, 1.0, 1.0, 1.0),
	Color(0.878, 0.949, 0.996, 1.0),
	Color(0.490, 0.827, 0.988, 1.0),
	Color(0.220, 0.741, 0.973, 1.0),
]

const BUBBLE_COLORS: Array[Color] = [
	Color(0.98, 1.0, 1.0, 1.0),
	Color(0.88, 0.97, 1.0, 1.0),
	Color(0.74, 0.94, 1.0, 1.0),
	Color(1.0, 1.0, 1.0, 1.0),
]

const SPARK_COLORS: Array[Color] = [
	Color(1.0, 0.95, 0.62, 1.0),
	Color(1.0, 0.78, 0.16, 1.0),
	Color(1.0, 0.52, 0.18, 1.0),
	Color(1.0, 1.0, 1.0, 1.0),
]

const PALE_SPARK_COLORS: Array[Color] = [
	Color(1.0, 0.97, 0.88, 0.72),
	Color(0.98, 0.93, 0.80, 0.62),
	Color(0.95, 0.95, 0.92, 0.55),
]

const DUST_COLORS: Array[Color] = [
	Color(0.95, 0.90, 0.76, 0.42),
	Color(0.92, 0.86, 0.68, 0.36),
	Color(0.86, 0.88, 0.92, 0.32),
]

const TIRE_SMOKE_COLORS: Array[Color] = [
	Color(0.92, 0.94, 0.97, 0.46),
	Color(0.82, 0.86, 0.91, 0.40),
	Color(0.96, 0.97, 0.99, 0.38),
]

const CONFETTI_COLORS: Array[Color] = [
	Color(1.0, 0.353, 0.039, 1.0),
	Color(0.980, 0.800, 0.082, 1.0),
	Color(0.055, 0.647, 0.914, 1.0),
	Color(0.133, 0.773, 0.369, 1.0),
	Color(0.957, 0.247, 0.369, 1.0),
	Color(0.659, 0.333, 0.969, 1.0),
]

const BOOSTER_COLORS: Array[Color] = [
	Color(0.22, 0.92, 1.0, 1.0),
	Color(0.58, 0.98, 1.0, 0.95),
	Color(1.0, 0.72, 0.16, 1.0),
	Color(1.0, 0.42, 0.08, 0.95),
]

const OIL_DROPLET_COLORS: Array[Color] = [
	Color(0.06, 0.12, 0.14, 1.0),
	Color(0.11, 0.08, 0.18, 1.0),
	Color(0.08, 0.09, 0.11, 1.0),
	Color(0.07, 0.22, 0.24, 1.0),
]

const OIL_MIST_COLORS: Array[Color] = [
	Color(0.14, 0.22, 0.24, 0.46),
	Color(0.20, 0.15, 0.26, 0.40),
	Color(0.16, 0.18, 0.20, 0.36),
]

const SWEEPER_CHIP_COLORS: Array[Color] = [
	Color(1.0, 0.82, 0.08, 1.0),
	Color(0.96, 0.20, 0.14, 1.0),
	Color(1.0, 0.56, 0.10, 1.0),
	Color(0.95, 0.92, 0.82, 1.0),
]

const GLOBAL_AABB: AABB = AABB(Vector3(-5000.0, -5000.0, -5000.0), Vector3(10000.0, 10000.0, 10000.0))

var _initialized: bool = false
var _mesh_instance: MultiMeshInstance3D = null
var _multimesh: MultiMesh = null
var _shader_mat: ShaderMaterial = null
var _active_count: int = 0
var _overwrite_cursor: int = 0
var _max_expiry_time: float = 0.0

var _additive_inst: MultiMeshInstance3D = null
var _additive_mm: MultiMesh = null
var _additive_mat: ShaderMaterial = null
var _additive_active: int = 0
var _additive_cursor: int = 0
var _additive_expiry: float = 0.0

var _soft_inst: MultiMeshInstance3D = null
var _soft_mm: MultiMesh = null
var _soft_mat: ShaderMaterial = null
var _soft_active: int = 0
var _soft_cursor: int = 0
var _soft_expiry: float = 0.0

var _budget_scale: float = 1.0
var _visual_time: float = 0.0


func _init() -> void:
	_ensure_initialized()


func _ready() -> void:
	_ensure_initialized()


func _create_streak_mesh() -> ArrayMesh:
	var acc := EmergencyParts.PartAccum.new()
	# Compact elongated 6-vertex diamond streak along local Y (for velocity-aligned sparks & ribbons).
	var top := acc.push_vertex(Vector3(0.0, 0.55, 0.0), Vector3.UP, Vector2(0.5, 0.0), Color.WHITE)
	var bot := acc.push_vertex(Vector3(0.0, -0.55, 0.0), Vector3.DOWN, Vector2(0.5, 1.0), Color.WHITE)
	var r0 := acc.push_vertex(Vector3(0.11, 0.0, 0.0), Vector3.RIGHT, Vector2(1.0, 0.5), Color.WHITE)
	var r1 := acc.push_vertex(Vector3(0.0, 0.0, 0.11), Vector3.BACK, Vector2(0.5, 0.5), Color.WHITE)
	var r2 := acc.push_vertex(Vector3(-0.11, 0.0, 0.0), Vector3.LEFT, Vector2(0.0, 0.5), Color.WHITE)
	var r3 := acc.push_vertex(Vector3(0.0, 0.0, -0.11), Vector3.FORWARD, Vector2(0.5, 0.5), Color.WHITE)
	var ring: Array[int] = [r0, r1, r2, r3]
	for i in range(4):
		var a: int = ring[i]
		var b: int = ring[(i + 1) % 4]
		acc.indices.append(top)
		acc.indices.append(a)
		acc.indices.append(b)
		acc.indices.append(bot)
		acc.indices.append(b)
		acc.indices.append(a)
	var mesh := ArrayMesh.new()
	acc.commit_to_mesh(mesh, null)
	return mesh


func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true

	# Layer 1: Opaque ballistic droplets, confetti, spray & grit chips.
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
	_mesh_instance.custom_aabb = GLOBAL_AABB
	_mesh_instance.visible = false
	add_child(_mesh_instance)

	# Layer 2: Additive velocity-stretched sparks & slipstream air ribbons.
	var streak_mesh := _create_streak_mesh()
	_additive_mat = ShaderMaterial.new()
	_additive_mat.shader = PARTICLE_ADDITIVE_SHADER
	_additive_mat.set_shader_parameter("visual_time", 0.0)
	streak_mesh.surface_set_material(0, _additive_mat)

	_additive_mm = MultiMesh.new()
	_additive_mm.transform_format = MultiMesh.TRANSFORM_3D
	_additive_mm.use_colors = true
	_additive_mm.use_custom_data = true
	_additive_mm.instance_count = MAX_ADDITIVE
	_additive_mm.visible_instance_count = 0
	_additive_mm.mesh = streak_mesh

	_additive_inst = MultiMeshInstance3D.new()
	_additive_inst.name = "ParticleAdditiveMultiMesh"
	_additive_inst.multimesh = _additive_mm
	_additive_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_additive_inst.custom_aabb = GLOBAL_AABB
	_additive_inst.visible = false
	add_child(_additive_inst)

	# Layer 3: Soft camera-facing billowing tire smoke, landing dust & foam mist.
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	_soft_mat = ShaderMaterial.new()
	_soft_mat.shader = PARTICLE_SOFT_SHADER
	_soft_mat.set_shader_parameter("visual_time", 0.0)
	quad.material = _soft_mat

	_soft_mm = MultiMesh.new()
	_soft_mm.transform_format = MultiMesh.TRANSFORM_3D
	_soft_mm.use_colors = true
	_soft_mm.use_custom_data = true
	_soft_mm.instance_count = MAX_SOFT
	_soft_mm.visible_instance_count = 0
	_soft_mm.mesh = quad

	_soft_inst = MultiMeshInstance3D.new()
	_soft_inst.name = "ParticleSoftMultiMesh"
	_soft_inst.multimesh = _soft_mm
	_soft_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_soft_inst.custom_aabb = GLOBAL_AABB
	_soft_inst.visible = false
	add_child(_soft_inst)


func clear() -> void:
	_ensure_initialized()
	_visual_time = 0.0
	_clear_layer1()
	_clear_additive()
	_clear_soft()
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("visual_time", 0.0)
	if _additive_mat != null:
		_additive_mat.set_shader_parameter("visual_time", 0.0)
	if _soft_mat != null:
		_soft_mat.set_shader_parameter("visual_time", 0.0)


func _clear_layer1() -> void:
	_active_count = 0
	_overwrite_cursor = 0
	_max_expiry_time = 0.0
	if _multimesh != null:
		_multimesh.visible_instance_count = 0
	if _mesh_instance != null:
		_mesh_instance.visible = false


func _clear_additive() -> void:
	_additive_active = 0
	_additive_cursor = 0
	_additive_expiry = 0.0
	if _additive_mm != null:
		_additive_mm.visible_instance_count = 0
	if _additive_inst != null:
		_additive_inst.visible = false


func _clear_soft() -> void:
	_soft_active = 0
	_soft_cursor = 0
	_soft_expiry = 0.0
	if _soft_mm != null:
		_soft_mm.visible_instance_count = 0
	if _soft_inst != null:
		_soft_inst.visible = false


func get_active_count() -> int:
	return _active_count + _additive_active + _soft_active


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
	var plume_count := _scaled_count(mini(30, maxi(10, roundi(18.0 * power))))
	for i in range(plume_count):
		var ang := randf() * TAU
		var spd := (1.8 + randf() * 5.2) * power
		var p := Vector3(pos.x + (randf() - 0.5) * 1.25, pos.y + 0.14, pos.z + (randf() - 0.5) * 1.25)
		var v := Vector3(cos(ang) * spd, (6.4 + randf() * 8.2) * power, sin(ang) * spd)
		var col := SPLASH_COLORS[randi() % SPLASH_COLORS.size()]
		_alloc_slot(p, v, 0.85 + randf() * 0.65, 15.2, 1.15 + randf() * 1.25, 1.65, col)

	var ring_count := _scaled_count(12)
	var inv_ring: float = 1.0 / float(ring_count)
	for i in range(ring_count):
		var ang := float(i) * inv_ring * TAU + randf() * 0.3
		var spd := (4.8 + randf() * 3.8) * power
		var p := Vector3(pos.x + cos(ang) * 0.65, pos.y + 0.22, pos.z + sin(ang) * 0.65)
		var v := Vector3(cos(ang) * spd, 2.4 + randf() * 2.8, sin(ang) * spd)
		var col := SPLASH_COLORS[0] if (i % 2 == 0) else SPLASH_COLORS[1]
		_alloc_slot(p, v, 0.55 + randf() * 0.45, 7.5, 1.6 + randf() * 1.0, 1.0, col)

	# Layer 3 billowing white-turquoise foam plumes and expanding splash mist ring.
	var mist_count := _scaled_count(mini(16, maxi(6, roundi(10.0 * power))))
	for i in range(mist_count):
		var ang := randf() * TAU
		var spd := (2.2 + randf() * 4.4) * power
		var p := Vector3(pos.x + cos(ang) * 0.7, pos.y + 0.35 + randf() * 0.3, pos.z + sin(ang) * 0.7)
		var v := Vector3(cos(ang) * spd, (3.2 + randf() * 3.8) * power, sin(ang) * spd)
		var m_col := Color(0.92, 0.98, 1.0, 0.58) if (i % 2 == 0) else Color(0.56, 0.90, 0.98, 0.48)
		_alloc_soft(p, v, 0.65 + randf() * 0.45, 1.8, 1.15 + randf() * 0.85, 2.2, m_col)


func emit_underwater_bubbles(
	pos: Vector3,
	vel: Vector3 = Vector3.ZERO,
	water_y: float = 4.5,
	intensity: float = 1.0
) -> void:
	_ensure_initialized()
	var power := clampf(intensity, 0.35, 2.0)
	var base_headroom := water_y - pos.y
	if base_headroom <= 0.08:
		return

	# Layer 1 buoyant crisp white-cyan bubble spheres (negative gravity = upward buoyancy,
	# exact quadratic lifetime so bubbles pop cleanly at water_y without floating into air).
	var bubble_count := _scaled_count(mini(22, maxi(4, roundi(10.0 * power))))
	for i in range(bubble_count):
		var ang := randf() * TAU
		var spread := (0.14 + randf() * 0.52) * clampf(power, 0.7, 1.4)
		var spawn_y := minf(water_y - 0.12, pos.y + (randf() - 0.35) * 0.42)
		var p := Vector3(pos.x + cos(ang) * spread, spawn_y, pos.z + sin(ang) * spread)
		var headroom := maxf(0.10, water_y - spawn_y)
		var buoyancy := 2.4 + randf() * 2.2
		var vy := 0.85 + randf() * 1.45 + maxf(0.0, -vel.y) * 0.12
		var drift_spd := 0.25 + randf() * 0.65
		var v := Vector3(
			vel.x * 0.12 + cos(ang) * drift_spd,
			vy,
			vel.z * 0.12 + sin(ang) * drift_spd
		)
		var t_surface := (-vy + sqrt(vy * vy + 2.0 * buoyancy * headroom)) / buoyancy
		var life := clampf(t_surface * (0.86 + randf() * 0.14), 0.16, 1.75)
		var size := (0.34 + randf() * 0.56) * clampf(0.8 + power * 0.22, 0.75, 1.25)
		var col := BUBBLE_COLORS[randi() % BUBBLE_COLORS.size()]
		_alloc_slot(p, v, life, -buoyancy, size, 1.0, col)

	# Layer 3 soft frothy underwater wake puffs rising behind the plunging car (0 extra draw calls).
	var foam_count := _scaled_count(mini(8, maxi(2, roundi(3.5 * power))))
	for i in range(foam_count):
		var ang := randf() * TAU
		var spawn_y := minf(water_y - 0.18, pos.y + randf() * 0.35)
		var p := Vector3(
			pos.x + cos(ang) * (0.22 + randf() * 0.40),
			spawn_y,
			pos.z + sin(ang) * (0.22 + randf() * 0.40)
		)
		var headroom := maxf(0.12, water_y - spawn_y)
		var buoyancy := 1.4 + randf() * 0.8
		var vy := 0.65 + randf() * 0.85
		var v := Vector3(
			vel.x * 0.10 + cos(ang) * 0.45,
			vy,
			vel.z * 0.10 + sin(ang) * 0.45
		)
		var t_surface := (-vy + sqrt(vy * vy + 2.0 * buoyancy * headroom)) / buoyancy
		var life := clampf(t_surface * 0.85, 0.22, 1.35)
		var f_col := Color(0.95, 0.99, 1.0, 0.46) if (i % 2 == 0) else Color(0.76, 0.95, 1.0, 0.38)
		_alloc_soft(p, v, life, -buoyancy, (0.48 + randf() * 0.42) * clampf(power, 0.75, 1.3), 2.6, f_col)


func emit_trough_spray(pos: Vector3, vel: Vector3 = Vector3.ZERO) -> void:
	_ensure_initialized()
	var speed := vel.length()
	var scale := clampf(0.75 + speed * 0.035, 0.75, 1.6)
	var count := _scaled_count(mini(12, maxi(4, roundi(6.0 * scale))))
	for i in range(count):
		var ang := randf() * TAU
		var radial := (1.8 + randf() * 3.6) * scale
		var p := Vector3(pos.x + (randf() - 0.5) * 0.9, pos.y + 0.12, pos.z + (randf() - 0.5) * 0.9)
		var v := Vector3(vel.x * 0.35 + cos(ang) * radial, vel.y * 0.2 + (4.2 + randf() * 4.8) * scale, vel.z * 0.35 + sin(ang) * radial)
		var col := SPLASH_COLORS[randi() % SPLASH_COLORS.size()]
		_alloc_slot(p, v, 0.48 + randf() * 0.38, 13.8, 0.9 + randf() * 0.85, 1.45, col)


func emit_spark(pos: Vector3, normal: Vector3 = Vector3.UP, vel_inherit: Vector3 = Vector3.ZERO) -> void:
	_ensure_initialized()
	var nrm := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var count := _scaled_count(7)
	var base_v := vel_inherit * 0.55
	for i in range(count):
		var p := Vector3(
			pos.x + nrm.x * 0.18 + (randf() - 0.5) * 0.16,
			pos.y + 0.22 + randf() * 0.18,
			pos.z + nrm.z * 0.18 + (randf() - 0.5) * 0.16
		)
		var kick := 2.8 + randf() * 4.6
		var v := Vector3(
			base_v.x + nrm.x * kick + (randf() - 0.5) * 4.2,
			base_v.y + 2.4 + nrm.y * 1.6 + randf() * 3.8,
			base_v.z + nrm.z * kick + (randf() - 0.5) * 4.2
		)
		var col := SPARK_COLORS[randi() % SPARK_COLORS.size()]
		_alloc_additive(p, v, 0.18 + randf() * 0.16, 13.5, 0.28 + randf() * 0.22, 3.2, col)


func emit_wall_sparks(pos: Vector3, right: Vector3, side_sign: float, vel_inherit: Vector3 = Vector3.ZERO) -> void:
	var r_norm := right.normalized() if right.length_squared() > 1e-6 else Vector3.RIGHT
	var inward := -r_norm * side_sign
	var offset_pos := pos + r_norm * (side_sign * 0.62)
	emit_spark(offset_pos, inward, vel_inherit)


func emit_impact_sparks(
	pos: Vector3,
	normal: Vector3 = Vector3.UP,
	vel_inherit: Vector3 = Vector3.ZERO,
	intensity: float = 1.0
) -> void:
	_ensure_initialized()
	var nrm := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var pwr := clampf(intensity, 0.5, 1.35)
	var count := _scaled_count(mini(5, maxi(3, roundi(3.5 * pwr))))
	var base_v := vel_inherit * 0.60
	for i in range(count):
		var ang := randf() * TAU
		var radial := (0.85 + randf() * 1.10) * pwr
		var p := Vector3(
			pos.x + (randf() - 0.5) * 0.16,
			pos.y + 0.16 + randf() * 0.12,
			pos.z + (randf() - 0.5) * 0.16
		)
		var v := Vector3(
			base_v.x + cos(ang) * radial + nrm.x * 0.55,
			base_v.y + 0.50 + randf() * 1.10,
			base_v.z + sin(ang) * radial + nrm.z * 0.55
		)
		var col := PALE_SPARK_COLORS[randi() % PALE_SPARK_COLORS.size()]
		_alloc_additive(p, v, 0.07 + randf() * 0.06, 10.5, 0.11 + randf() * 0.06, 2.2, col)


func emit_tire_smoke(
	pos: Vector3,
	forward: Vector3,
	right: Vector3,
	up: Vector3,
	vel: Vector3 = Vector3.ZERO,
	intensity: float = 1.0
) -> void:
	_ensure_initialized()
	var pwr := clampf(intensity, 0.4, 1.6)
	var fwd := forward.normalized() if forward.length_squared() > 1e-6 else Vector3.FORWARD
	var rgt := right.normalized() if right.length_squared() > 1e-6 else Vector3.RIGHT
	var up_n := up.normalized() if up.length_squared() > 1e-6 else Vector3.UP
	var puffs_per_wheel := _scaled_count(1 if pwr < 0.85 else 2)
	for side_val in [-1.0, 1.0]:
		var side_sign: float = float(side_val)
		var wheel_p: Vector3 = pos - fwd * 0.42 + rgt * (side_sign * 0.32) + up_n * 0.14
		for i in range(puffs_per_wheel):
			var v: Vector3 = vel * 0.18 + up_n * (0.85 + randf() * 0.9) + rgt * (side_sign * (0.4 + randf() * 0.6))
			var col := TIRE_SMOKE_COLORS[randi() % TIRE_SMOKE_COLORS.size()]
			col.a = clampf(col.a * (0.65 + 0.35 * pwr), 0.18, 0.62)
			_alloc_soft(wheel_p + Vector3((randf() - 0.5) * 0.12, 0.0, (randf() - 0.5) * 0.12), v, 0.46 + randf() * 0.26, -0.35, (0.42 + randf() * 0.24) * pwr, 2.8, col)


func emit_slipstream_ribbon(
	pos: Vector3,
	forward: Vector3,
	right: Vector3,
	up: Vector3,
	speed: float = 24.0,
	is_slingshot: bool = false
) -> void:
	_ensure_initialized()
	var fwd := forward.normalized() if forward.length_squared() > 1e-6 else Vector3.FORWARD
	var rgt := right.normalized() if right.length_squared() > 1e-6 else Vector3.RIGHT
	var up_n := up.normalized() if up.length_squared() > 1e-6 else Vector3.UP
	var w_col := Color(0.56, 0.88, 1.0, 0.55) if is_slingshot else Color(0.86, 0.94, 1.0, 0.34)
	var trail_spd := maxf(4.0, speed * 0.22)
	for side_val in [-1.0, 1.0]:
		var side_sign: float = float(side_val)
		var tip: Vector3 = pos - fwd * 0.68 + rgt * (side_sign * 0.34) + up_n * 0.42
		var v: Vector3 = -fwd * trail_spd + up_n * 0.18
		_alloc_additive(tip, v, 0.16 if not is_slingshot else 0.22, 0.0, 0.18 if not is_slingshot else 0.24, 4.6, w_col)


func emit_landing_dust(pos: Vector3, normal: Vector3 = Vector3.UP, right: Vector3 = Vector3.RIGHT, intensity: float = 1.0) -> void:
	_ensure_initialized()
	var count := _scaled_count(mini(8, maxi(3, roundi(intensity * 6.0))))
	for i in range(count):
		var side_sign := 1.0 if (i % 2 == 0) else -1.0
		var spread := 1.6 + randf() * 2.4
		var p := Vector3(
			pos.x + right.x * side_sign * 0.34 + (randf() - 0.5) * 0.35,
			pos.y + 0.12 + normal.y * 0.06,
			pos.z + right.z * side_sign * 0.34 + (randf() - 0.5) * 0.35
		)
		var v := Vector3(
			right.x * side_sign * spread + (randf() - 0.5) * 1.2,
			0.85 + randf() * 1.2,
			right.z * side_sign * spread + (randf() - 0.5) * 1.2
		)
		var col := DUST_COLORS[randi() % DUST_COLORS.size()]
		_alloc_soft(p, v, 0.42 + randf() * 0.28, -0.4, 0.55 + randf() * 0.45, 3.0, col)
		if i < 2:
			_alloc_slot(p, v * 1.25 + Vector3.UP * 1.4, 0.28 + randf() * 0.18, 12.0, 0.35, 1.0, Color(0.88, 0.80, 0.62, 1.0))


func emit_confetti(pos: Vector3, count: int = 16) -> void:
	_ensure_initialized()
	var clamped_count := _scaled_count(mini(32, maxi(1, count)))
	for i in range(clamped_count):
		var p := Vector3(pos.x + (randf() - 0.5) * 2.4, pos.y + (randf() - 0.5) * 0.4, pos.z + (randf() - 0.5) * 2.4)
		var v := Vector3((randf() - 0.5) * 8.0, 3.8 + randf() * 6.5, (randf() - 0.5) * 8.0)
		var col := CONFETTI_COLORS[randi() % CONFETTI_COLORS.size()]
		_alloc_slot(p, v, 0.9 + randf() * 0.7, 10.5, 0.48 + randf() * 0.42, 1.0, col)


func emit_booster_burst(
	pos: Vector3,
	forward: Vector3,
	right: Vector3,
	up: Vector3,
	vel: Vector3 = Vector3.ZERO,
	intensity: float = 1.0
) -> void:
	_ensure_initialized()
	var fwd := forward.normalized() if forward.length_squared() > 1e-6 else Vector3.FORWARD
	var rgt := right.normalized() if right.length_squared() > 1e-6 else Vector3.RIGHT
	var up_n := up.normalized() if up.length_squared() > 1e-6 else Vector3.UP
	var pwr := clampf(intensity, 0.4, 1.8)
	var base_v := vel * 0.25

	var streak_count := _scaled_count(mini(22, maxi(8, roundi(14.0 * pwr))))
	for i in range(streak_count):
		var side_spread := (randf() - 0.5) * 1.15
		var height_spread := 0.14 + randf() * 0.48
		var p := pos - fwd * (0.45 + randf() * 0.35) + rgt * side_spread + up_n * height_spread
		var back_spd := (10.0 + randf() * 11.5) * pwr
		var out_spd := side_spread * (2.6 + randf() * 2.2)
		var v := base_v - fwd * back_spd + rgt * out_spd + up_n * (0.6 + randf() * 1.6)
		var col := BOOSTER_COLORS[randi() % BOOSTER_COLORS.size()]
		_alloc_additive(p, v, 0.20 + randf() * 0.16, 0.8, 0.24 + randf() * 0.18, 5.2, col)

	var core_count := _scaled_count(mini(10, maxi(4, roundi(6.0 * pwr))))
	for i in range(core_count):
		var side_sign := -1.0 if (i % 2 == 0) else 1.0
		var p := pos - fwd * (0.58 + randf() * 0.16) + rgt * (side_sign * (0.12 + randf() * 0.14)) + up_n * (0.14 + randf() * 0.14)
		var v := base_v - fwd * ((14.0 + randf() * 10.0) * pwr) + rgt * (side_sign * (0.25 + randf() * 0.55)) + up_n * (0.15 + randf() * 0.55)
		var col := Color(0.86, 0.98, 1.0, 0.95) if (i % 2 == 0) else Color(0.32, 0.92, 1.0, 0.92)
		_alloc_additive(p, v, 0.16 + randf() * 0.10, 0.4, 0.22 + randf() * 0.12, 5.8, col)


func emit_self_right_pulse(
	pos: Vector3,
	forward: Vector3,
	right: Vector3,
	up: Vector3,
	vel: Vector3 = Vector3.ZERO,
	intensity: float = 1.0
) -> void:
	_ensure_initialized()
	var fwd := forward.normalized() if forward.length_squared() > 1e-6 else Vector3.FORWARD
	var rgt := right.normalized() if right.length_squared() > 1e-6 else Vector3.RIGHT
	var up_n := up.normalized() if up.length_squared() > 1e-6 else Vector3.UP
	var pwr := clampf(intensity, 0.4, 1.6)
	var base_v := vel * 0.25
	var jet_count := _scaled_count(mini(14, maxi(6, roundi(10.0 * pwr))))
	for i in range(jet_count):
		var ang: float = (float(i) / float(jet_count)) * TAU + randf() * 0.3
		var radial: Vector3 = rgt * cos(ang) + fwd * sin(ang)
		var p := pos + radial * (0.34 + randf() * 0.14) + up_n * 0.08
		var v := base_v + radial * (1.8 + randf() * 1.4) + Vector3.UP * ((3.2 + randf() * 2.4) * pwr)
		var col := Color(0.45, 0.94, 1.0, 0.9) if (i % 2 == 0) else Color(0.92, 0.98, 1.0, 0.88)
		_alloc_additive(p, v, 0.24 + randf() * 0.12, 0.6, 0.22 + randf() * 0.12, 3.6, col)
	var puff_count := _scaled_count(mini(8, maxi(4, roundi(6.0 * pwr))))
	for i in range(puff_count):
		var ang: float = (float(i) / float(puff_count)) * TAU + randf() * 0.4
		var radial: Vector3 = rgt * cos(ang) + fwd * sin(ang)
		var p := pos + radial * 0.30 + Vector3.UP * 0.06
		var v := base_v + radial * (2.2 + randf() * 1.5) + Vector3.UP * (1.1 + randf() * 0.9)
		_alloc_soft(p, v, 0.38 + randf() * 0.18, -0.3, 0.44 + randf() * 0.22, 2.8, Color(0.84, 0.95, 1.0, 0.42))


func emit_oil_spray(
	pos: Vector3,
	forward: Vector3,
	right: Vector3,
	up: Vector3,
	vel: Vector3 = Vector3.ZERO,
	intensity: float = 1.0
) -> void:
	_ensure_initialized()
	var fwd := forward.normalized() if forward.length_squared() > 1e-6 else Vector3.FORWARD
	var rgt := right.normalized() if right.length_squared() > 1e-6 else Vector3.RIGHT
	var up_n := up.normalized() if up.length_squared() > 1e-6 else Vector3.UP
	var pwr := clampf(intensity, 0.4, 1.8)
	var base_v := vel * 0.28

	var drops_per_wheel := _scaled_count(mini(8, maxi(3, roundi(5.0 * pwr))))
	var puffs_per_wheel := _scaled_count(1 if pwr < 0.9 else 2)
	for side_val in [-1.0, 1.0]:
		var side_sign: float = float(side_val)
		var wheel_p: Vector3 = pos - fwd * 0.42 + rgt * (side_sign * 0.34) + up_n * 0.12
		for i in range(drops_per_wheel):
			var p := wheel_p + rgt * ((randf() - 0.5) * 0.14) - fwd * (randf() * 0.18)
			var back_spd := (2.6 + randf() * 4.4) * pwr
			var out_spd := side_sign * (1.4 + randf() * 2.8) * pwr
			var v := base_v - fwd * back_spd + rgt * out_spd + up_n * (2.8 + randf() * 4.2) * pwr
			var col := OIL_DROPLET_COLORS[randi() % OIL_DROPLET_COLORS.size()]
			_alloc_slot(p, v, 0.36 + randf() * 0.28, 14.5, 0.42 + randf() * 0.34, 1.35, col)

		for i in range(puffs_per_wheel):
			var p := wheel_p + Vector3((randf() - 0.5) * 0.14, 0.04, (randf() - 0.5) * 0.14)
			var v := vel * 0.16 - fwd * (0.8 + randf() * 1.4) + rgt * (side_sign * (0.5 + randf() * 0.9)) + up_n * (0.7 + randf() * 0.9)
			var m_col := OIL_MIST_COLORS[randi() % OIL_MIST_COLORS.size()]
			m_col.a = clampf(m_col.a * (0.7 + 0.3 * pwr), 0.18, 0.58)
			_alloc_soft(p, v, 0.44 + randf() * 0.24, -0.25, (0.45 + randf() * 0.25) * pwr, 2.8, m_col)


func emit_sweeper_hit(
	pos: Vector3,
	normal: Vector3 = Vector3.UP,
	vel: Vector3 = Vector3.ZERO,
	intensity: float = 1.0
) -> void:
	_ensure_initialized()
	var nrm := normal.normalized() if normal.length_squared() > 1e-6 else Vector3.UP
	var ref_axis := Vector3.UP if absf(nrm.y) < 0.92 else Vector3.RIGHT
	var tangent := nrm.cross(ref_axis).normalized()
	var bitangent := tangent.cross(nrm).normalized()
	var pwr := clampf(intensity, 0.4, 1.8)
	var base_v := vel * 0.38

	var spark_count := _scaled_count(mini(18, maxi(6, roundi(12.0 * pwr))))
	for i in range(spark_count):
		var spread_a := (randf() - 0.5) * 2.0
		var spread_b := (randf() - 0.5) * 2.0
		var p := pos + nrm * 0.16 + tangent * (spread_a * 0.16) + bitangent * (spread_b * 0.16)
		var kick := (4.2 + randf() * 6.4) * pwr
		var v := base_v + nrm * kick + tangent * (spread_a * 4.4) + bitangent * (spread_b * 3.6) + Vector3.UP * (1.8 + randf() * 2.8)
		var col := SPARK_COLORS[randi() % SPARK_COLORS.size()]
		_alloc_additive(p, v, 0.20 + randf() * 0.18, 13.8, 0.32 + randf() * 0.24, 4.0, col)

	var chip_count := _scaled_count(mini(12, maxi(4, roundi(7.0 * pwr))))
	for i in range(chip_count):
		var spread_a := (randf() - 0.5) * 2.0
		var spread_b := (randf() - 0.5) * 2.0
		var p := pos + nrm * 0.18 + tangent * (spread_a * 0.18) + bitangent * (spread_b * 0.18)
		var kick := (3.2 + randf() * 5.2) * pwr
		var v := base_v + nrm * kick + tangent * (spread_a * 4.2) + bitangent * (spread_b * 3.4) + Vector3.UP * (2.6 + randf() * 4.4)
		var col := SWEEPER_CHIP_COLORS[randi() % SWEEPER_CHIP_COLORS.size()]
		_alloc_slot(p, v, 0.48 + randf() * 0.38, 15.0, 0.46 + randf() * 0.32, 1.15, col)


func step(dt: float) -> void:
	if dt <= 0.0 or (_active_count == 0 and _additive_active == 0 and _soft_active == 0):
		return
	_visual_time += dt
	if _active_count > 0:
		if _visual_time >= _max_expiry_time:
			_clear_layer1()
		else:
			_shader_mat.set_shader_parameter("visual_time", _visual_time)
	if _additive_active > 0:
		if _visual_time >= _additive_expiry:
			_clear_additive()
		else:
			_additive_mat.set_shader_parameter("visual_time", _visual_time)
	if _soft_active > 0:
		if _visual_time >= _soft_expiry:
			_clear_soft()
		else:
			_soft_mat.set_shader_parameter("visual_time", _visual_time)
	if _active_count == 0 and _additive_active == 0 and _soft_active == 0:
		_visual_time = 0.0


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
	_max_expiry_time = maxf(_max_expiry_time, _visual_time + safe_life)
	var packed_basis := Basis(v, Vector3.UP, Vector3(0.0, 0.0, stretch))
	_multimesh.set_instance_transform(idx, Transform3D(packed_basis, p))
	_multimesh.set_instance_color(idx, col)
	_multimesh.set_instance_custom_data(idx, Color(_visual_time, safe_life, gravity, size))
	_multimesh.visible_instance_count = _active_count
	if _mesh_instance != null and not _mesh_instance.visible:
		_mesh_instance.visible = true


func _alloc_additive(
	p: Vector3,
	v: Vector3,
	max_life: float,
	gravity: float,
	size: float,
	stretch: float,
	col: Color
) -> void:
	var idx: int = _additive_cursor
	_additive_cursor = (_additive_cursor + 1) % MAX_ADDITIVE
	if _additive_active < MAX_ADDITIVE:
		_additive_active += 1
	var safe_life: float = maxf(0.02, max_life)
	_additive_expiry = maxf(_additive_expiry, _visual_time + safe_life)
	var packed_basis := Basis(v, Vector3.UP, Vector3(0.0, 0.0, stretch))
	_additive_mm.set_instance_transform(idx, Transform3D(packed_basis, p))
	_additive_mm.set_instance_color(idx, col)
	_additive_mm.set_instance_custom_data(idx, Color(_visual_time, safe_life, gravity, size))
	_additive_mm.visible_instance_count = _additive_active
	if _additive_inst != null and not _additive_inst.visible:
		_additive_inst.visible = true


func _alloc_soft(
	p: Vector3,
	v: Vector3,
	max_life: float,
	gravity: float,
	size: float,
	drag: float,
	col: Color
) -> void:
	var idx: int = _soft_cursor
	_soft_cursor = (_soft_cursor + 1) % MAX_SOFT
	if _soft_active < MAX_SOFT:
		_soft_active += 1
	var safe_life: float = maxf(0.02, max_life)
	_soft_expiry = maxf(_soft_expiry, _visual_time + safe_life)
	var packed_basis := Basis(v, Vector3.UP, Vector3(0.0, 0.0, drag))
	_soft_mm.set_instance_transform(idx, Transform3D(packed_basis, p))
	_soft_mm.set_instance_color(idx, col)
	_soft_mm.set_instance_custom_data(idx, Color(_visual_time, safe_life, gravity, size))
	_soft_mm.visible_instance_count = _soft_active
	if _soft_inst != null and not _soft_inst.visible:
		_soft_inst.visible = true

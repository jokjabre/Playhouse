class_name RescueDroneRenderer extends Node3D
## Pooled procedural chunky toybox rescue quadcopter carrying respawning cars
## along their parabolic recovery arc with a magnetic lift ring and blinking beacon.

const MAX_DRONES: int = 4


class DroneSlot extends RefCounted:
	var root: Node3D = null
	var rotors: Array[MeshInstance3D] = []
	var beacon_mat: StandardMaterial3D = null
	var ring_mesh: MeshInstance3D = null
	var active: bool = false


var _slots: Array[DroneSlot] = []
var _rotor_angle: float = 0.0
var _body_mat: StandardMaterial3D = null
var _accent_mat: StandardMaterial3D = null
var _rotor_mat: StandardMaterial3D = null
var _ring_mat: StandardMaterial3D = null


func _ready() -> void:
	name = "RescueDroneRenderer"
	_init_materials()
	for i in range(MAX_DRONES):
		_slots.append(_create_drone_slot(i))


func _init_materials() -> void:
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.98, 0.84, 0.16, 1.0) # Rescue toy yellow
	_body_mat.roughness = 0.32
	_accent_mat = StandardMaterial3D.new()
	_accent_mat.albedo_color = Color(0.16, 0.22, 0.30, 1.0)
	_accent_mat.roughness = 0.55
	_rotor_mat = StandardMaterial3D.new()
	_rotor_mat.albedo_color = Color(0.85, 0.96, 1.0, 0.42)
	_rotor_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rotor_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.albedo_color = Color(0.22, 0.92, 1.0, 0.72)
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _create_drone_slot(idx: int) -> DroneSlot:
	var slot := DroneSlot.new()
	slot.root = Node3D.new()
	slot.root.name = "RescueDrone_%d" % idx
	slot.root.visible = false
	add_child(slot.root)

	# Central body
	var body := MeshInstance3D.new()
	var b_box := BoxMesh.new()
	b_box.size = Vector3(1.15, 0.34, 0.95)
	body.mesh = b_box
	body.material_override = _body_mat
	slot.root.add_child(body)

	# Cross arms & 4 spinning rotor discs
	var arm_offsets: Array[Vector3] = [
		Vector3(0.75, 0.08, 0.65),
		Vector3(-0.75, 0.08, 0.65),
		Vector3(0.75, 0.08, -0.65),
		Vector3(-0.75, 0.08, -0.65),
	]
	for off in arm_offsets:
		var arm := MeshInstance3D.new()
		var a_box := BoxMesh.new()
		a_box.size = Vector3(0.20, 0.10, 0.20)
		arm.mesh = a_box
		arm.material_override = _accent_mat
		arm.position = off * 0.7
		slot.root.add_child(arm)

		var rotor := MeshInstance3D.new()
		var r_cyl := CylinderMesh.new()
		r_cyl.top_radius = 0.42
		r_cyl.bottom_radius = 0.42
		r_cyl.height = 0.03
		rotor.mesh = r_cyl
		rotor.material_override = _rotor_mat
		rotor.position = off + Vector3(0.0, 0.12, 0.0)
		slot.root.add_child(rotor)
		slot.rotors.append(rotor)

	# Top amber->green beacon
	slot.beacon_mat = StandardMaterial3D.new()
	slot.beacon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	slot.beacon_mat.albedo_color = Color(1.0, 0.68, 0.12, 1.0)
	var beacon := MeshInstance3D.new()
	var s_mesh := SphereMesh.new()
	s_mesh.radius = 0.16
	s_mesh.height = 0.30
	beacon.mesh = s_mesh
	beacon.material_override = slot.beacon_mat
	beacon.position = Vector3(0.0, 0.26, 0.0)
	slot.root.add_child(beacon)

	# Hanging magnetic tractor ring
	slot.ring_mesh = MeshInstance3D.new()
	var t_mesh := TorusMesh.new()
	t_mesh.inner_radius = 0.58
	t_mesh.outer_radius = 0.74
	slot.ring_mesh.mesh = t_mesh
	slot.ring_mesh.material_override = _ring_mat
	slot.ring_mesh.position = Vector3(0.0, -1.10, 0.0)
	slot.root.add_child(slot.ring_mesh)

	return slot


func hide_all() -> void:
	for s in _slots:
		if s.root != null:
			s.root.visible = false
		s.active = false


func update_from_racers(racers: Array, dt: float) -> void:
	_rotor_angle += dt * 32.0
	var used: int = 0
	for r_any in racers:
		if used >= MAX_DRONES:
			break
		var r := r_any as StartingGrid.GridRacerState
		if r == null or r.respawn_phase != 2:
			continue
		var slot: DroneSlot = _slots[used]
		used += 1
		slot.active = true
		slot.root.visible = true
		var hover_y: float = 1.65 + sin(_rotor_angle * 0.25) * 0.08
		slot.root.position = r.pos + Vector3(0.0, hover_y, 0.0)
		var tilt_x: float = clampf(r.respawn_transit_t * 2.0 - 1.0, -1.0, 1.0) * -0.14
		slot.root.rotation = Vector3(tilt_x, atan2(r.forward.x, r.forward.z), 0.0)
		var blink_green: bool = r.respawn_transit_t > 0.78
		slot.beacon_mat.albedo_color = Color(0.18, 0.95, 0.35, 1.0) if blink_green else Color(1.0, 0.68, 0.12, 1.0)
		if slot.ring_mesh != null:
			var pulse: float = 1.0 + sin(_rotor_angle * 0.4) * 0.08
			slot.ring_mesh.scale = Vector3(pulse, 1.0, pulse)
		for rot in slot.rotors:
			rot.rotation.y = _rotor_angle

	for i in range(used, MAX_DRONES):
		_slots[i].root.visible = false
		_slots[i].active = false

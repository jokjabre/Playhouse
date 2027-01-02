class_name HexRematerializeRenderer extends Node3D
## Pooled hex-energy dissolve shell, carry ribbon, and vertical re-materialize scan cylinder
## sharing the exact hex_grid_edge lattice look as Playhouse safety barriers.

const HEX_SHADER: Shader = preload("res://src/rendering/effects/hex_respawn.gdshader")
const MAX_SLOTS: int = 4


class BeamSlot extends RefCounted:
	var root: Node3D = null
	var start_shell: MeshInstance3D = null
	var end_shell: MeshInstance3D = null
	var ribbon: MeshInstance3D = null
	var mat_shell: ShaderMaterial = null
	var mat_ribbon: ShaderMaterial = null


var _slots: Array[BeamSlot] = []
var _elapsed: float = 0.0


func _ready() -> void:
	name = "HexRematerializeRenderer"
	for i in range(MAX_SLOTS):
		_slots.append(_create_slot(i))


func _create_slot(idx: int) -> BeamSlot:
	var slot := BeamSlot.new()
	slot.root = Node3D.new()
	slot.root.name = "HexBeam_%d" % idx
	slot.root.visible = false
	add_child(slot.root)

	slot.mat_shell = ShaderMaterial.new()
	slot.mat_shell.shader = HEX_SHADER
	slot.mat_ribbon = ShaderMaterial.new()
	slot.mat_ribbon.shader = HEX_SHADER

	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.92
	cyl.bottom_radius = 0.92
	cyl.height = 1.65
	cyl.radial_segments = 12
	cyl.cap_top = false
	cyl.cap_bottom = false

	slot.start_shell = MeshInstance3D.new()
	slot.start_shell.mesh = cyl
	slot.start_shell.material_override = slot.mat_shell
	slot.root.add_child(slot.start_shell)

	slot.end_shell = MeshInstance3D.new()
	slot.end_shell.mesh = cyl
	slot.end_shell.material_override = slot.mat_shell
	slot.root.add_child(slot.end_shell)

	var rib := BoxMesh.new()
	rib.size = Vector3(0.32, 0.32, 1.0)
	slot.ribbon = MeshInstance3D.new()
	slot.ribbon.mesh = rib
	slot.ribbon.material_override = slot.mat_ribbon
	slot.root.add_child(slot.ribbon)

	return slot


func hide_all() -> void:
	for s in _slots:
		if s.root != null:
			s.root.visible = false


func update_from_racers(racers: Array, dt: float) -> void:
	_elapsed += dt
	var used: int = 0
	for r_any in racers:
		if used >= MAX_SLOTS:
			break
		var r := r_any as StartingGrid.GridRacerState
		if r == null or r.respawn_phase != 2:
			continue
		var slot: BeamSlot = _slots[used]
		used += 1
		slot.root.visible = true
		var t: float = clampf(r.respawn_transit_t, 0.0, 1.0)
		var start_fade: float = clampf(1.0 - t * 1.9, 0.0, 1.0)
		var end_fade: float = clampf((t - 0.32) * 1.8, 0.0, 1.0)
		slot.mat_shell.set_shader_parameter("visual_time", _elapsed)
		slot.mat_shell.set_shader_parameter("intensity", maxf(start_fade, end_fade) * 1.15)
		slot.mat_ribbon.set_shader_parameter("visual_time", _elapsed)
		slot.mat_ribbon.set_shader_parameter("intensity", sin(t * PI) * 1.2)

		slot.start_shell.visible = start_fade > 0.02
		slot.start_shell.position = r.respawn_start_pos + Vector3(0.0, 0.65, 0.0)
		slot.start_shell.scale = Vector3(1.0 + (1.0 - start_fade) * 0.4, 0.6 + start_fade * 0.6, 1.0 + (1.0 - start_fade) * 0.4)

		slot.end_shell.visible = end_fade > 0.02
		slot.end_shell.position = r.respawn_target_pos + Vector3(0.0, 0.65, 0.0)
		slot.end_shell.scale = Vector3(1.2 - end_fade * 0.2, 0.4 + end_fade * 0.9, 1.2 - end_fade * 0.2)

		var delta := r.respawn_target_pos - r.respawn_start_pos
		var len_d: float = delta.length()
		if len_d > 0.5:
			var up_v := Vector3.FORWARD if absf((delta / len_d).dot(Vector3.UP)) > 0.98 else Vector3.UP
			slot.ribbon.visible = true
			slot.ribbon.position = r.respawn_start_pos.lerp(r.respawn_target_pos, 0.5) + Vector3(0.0, 1.35, 0.0)
			slot.ribbon.look_at(r.respawn_target_pos + Vector3(0.0, 1.35, 0.0), up_v)
			slot.ribbon.scale = Vector3(1.0, 1.0, len_d)
		else:
			slot.ribbon.visible = false

	for i in range(used, MAX_SLOTS):
		_slots[i].root.visible = false

class_name RespawnVisualizerController extends Node3D
## Strategy switcher hosting both RescueDroneRenderer and HexRematerializeRenderer.
## Swaps instantaneously based on DevicePrefs / ShowDirector.respawn_style ("drone" | "hex-beam").

var _drone_renderer: RescueDroneRenderer = null
var _hex_renderer: HexRematerializeRenderer = null


func _ready() -> void:
	name = "RespawnVisualizerController"
	_drone_renderer = RescueDroneRenderer.new()
	add_child(_drone_renderer)
	_hex_renderer = HexRematerializeRenderer.new()
	add_child(_hex_renderer)


func update(racers: Array, respawn_style: String, dt: float) -> void:
	if _drone_renderer == null or _hex_renderer == null:
		return
	var use_hex: bool = (respawn_style == "hex-beam")
	for r_any in racers:
		var r := r_any as StartingGrid.GridRacerState
		if r != null and r.respawn_phase == 2:
			r.hidden_for_respawn = use_hex and (r.respawn_transit_t > 0.25 and r.respawn_transit_t < 0.75)
	if use_hex:
		_drone_renderer.hide_all()
		_hex_renderer.update_from_racers(racers, dt)
	else:
		_hex_renderer.hide_all()
		_drone_renderer.update_from_racers(racers, dt)


func clear_all() -> void:
	if _drone_renderer != null:
		_drone_renderer.hide_all()
	if _hex_renderer != null:
		_hex_renderer.hide_all()

class_name SimEventFx extends RefCounted
## Translates simulation step events and continuous telemetry into ParticlePool bursts,
## EnvironmentProvider impacts, and SoundEngine triggers/siren/rolling synthesis.

var _spray_emit_timer: float = 0.0
var _boost_emit_timer: float = 0.0
var _spark_cooldown: float = 0.0
var _has_emergency_cars: bool = false
var _dominant_siren_kind: String = "none"


func get_dominant_siren_kind() -> String:
	return _dominant_siren_kind


func refresh_emergency_siren_cache(racers: Array) -> void:
	_has_emergency_cars = false
	_dominant_siren_kind = "none"
	for item in racers:
		var r := item as SimTypes.RacerStateData
		if r == null or r.customization == null:
			continue
		var sk: String = r.customization.siren_kind
		if sk != "" and sk != "none":
			_has_emergency_cars = true
			_dominant_siren_kind = sk
			return


func process_simulation_events(
	dt: float,
	director: ShowDirector,
	sound_engine: SoundEngine,
	particle_pool: ParticlePool,
	environment: EnvironmentProvider
) -> void:
	var racers: Array[SimTypes.RacerStateData] = director.racers
	var events: PackedFloat32Array = director.get_step_events()
	var n: int = racers.size()
	var ev_count: int = events.size()

	_spray_emit_timer += dt
	_boost_emit_timer += dt
	if _spark_cooldown > 0.0:
		_spark_cooldown = maxf(0.0, _spark_cooldown - dt)

	var emit_spray_tick: bool = _spray_emit_timer >= 0.08
	if emit_spray_tick:
		_spray_emit_timer = 0.0
	var emit_boost_tick: bool = _boost_emit_timer >= 0.06
	if emit_boost_tick:
		_boost_emit_timer = 0.0

	for i in range(n):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		var eo: int = i * SimulationStep.EVENT_STRIDE
		if eo + 6 < ev_count:
			if events[eo] > 0.5:
				if sound_engine != null:
					sound_engine.play_booster_blast()
				if particle_pool != null:
					particle_pool.emit_boost(r.pos, r.forward)
			var land_impact: float = events[eo + 1]
			if land_impact > 0.12:
				if sound_engine != null:
					sound_engine.play_landing_thump(land_impact)
				if particle_pool != null:
					particle_pool.emit_landing_dust(r.pos, r.up, r.right, land_impact)
			if events[eo + 2] > 0.5:
				if sound_engine != null:
					sound_engine.play_water_splash()
				if particle_pool != null:
					particle_pool.emit_splash(r.pos, 1.15)
			if events[eo + 3] > 0.5:
				if sound_engine != null:
					sound_engine.play_water_splash()
				if particle_pool != null:
					particle_pool.emit_splash(r.pos, 1.45)
				if environment != null:
					environment.trigger_surface_impact(r.pos, 1.0)
			if events[eo + 5] > 0.25 and _spark_cooldown <= 0.0:
				_spark_cooldown = 0.06
				if particle_pool != null:
					var side_sign: float = 1.0 if r.lateral >= 0.0 else -1.0
					particle_pool.emit_wall_sparks(r.pos, r.right, side_sign)
			if events[eo + 6] > 0.5 and emit_boost_tick and particle_pool != null:
				particle_pool.emit_boost(r.pos, r.forward)

		if emit_spray_tick and r.in_water and r.speed > 5.0 and particle_pool != null:
			particle_pool.emit_trough_spray(r.pos, r.vel)


func update_audio_continuous(
	dt: float,
	director: ShowDirector,
	sound_engine: SoundEngine
) -> void:
	if sound_engine == null or director == null:
		return

	var focus := director.get_active_show_car() as StartingGrid.GridRacerState
	if focus == null and not director.sorted_racers.is_empty():
		focus = director.sorted_racers[0] as StartingGrid.GridRacerState

	var paused: bool = director.is_paused
	if focus != null and not paused:
		sound_engine.update_rolling(
			focus.speed,
			focus.airborne,
			focus.g_force,
			not focus.hidden_for_respawn and not focus.in_ocean,
			focus.wall_scrub
		)
	else:
		sound_engine.update_rolling(0.0, false, 1.0, false, 0.0)

	var preset := director.active_preset
	var siren_mode: String = preset.siren_mode if preset != null else "off"
	var pulse_active: bool = director.is_siren_pulse_active()
	var siren_active: bool = (
		not paused
		and _has_emergency_cars
		and (siren_mode != "off" or pulse_active)
	)
	var car_spd: float = focus.speed if focus != null else 22.0
	sound_engine.update_siren(dt, siren_active, _dominant_siren_kind, car_spd)


func handle_pack_nudged(
	kind: String,
	director: ShowDirector,
	sound_engine: SoundEngine,
	particle_pool: ParticlePool
) -> void:
	if sound_engine != null:
		sound_engine.unlock()
		if kind == "speed-pulse":
			sound_engine.play_booster_blast()
		elif kind == "drop":
			sound_engine.play_jump_whoosh()
		elif kind == "rail-kick":
			sound_engine.play_landing_thump(0.75)
	if particle_pool != null and director != null and kind == "speed-pulse":
		for item in director.racers:
			var r := item as StartingGrid.GridRacerState
			if r != null and not r.waiting_to_start and not r.hidden_for_respawn and not r.in_ocean:
				particle_pool.emit_boost(r.pos, r.forward)

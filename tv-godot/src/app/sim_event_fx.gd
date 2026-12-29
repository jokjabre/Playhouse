class_name SimEventFx extends RefCounted
## Translates simulation step events and continuous telemetry into ParticlePool bursts,
## EnvironmentProvider impacts, and SoundEngine triggers/siren/rolling synthesis.

const TIRE_SMOKE_SLIP_THRESHOLD: float = 0.45
const TIRE_SMOKE_COOLDOWN_SEC: float = 0.08

var _spray_emit_timer: float = 0.0
var _spark_cooldown: float = 0.0
var _tire_smoke_cooldowns: PackedFloat32Array = PackedFloat32Array()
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
	environment: EnvironmentProvider,
	track_renderer: TrackChunkRenderer = null
) -> void:
	var racers: Array[SimTypes.RacerStateData] = director.racers
	var events: PackedFloat32Array = director.get_step_events()
	var n: int = racers.size()
	var ev_count: int = events.size()

	_spray_emit_timer += dt
	if _spark_cooldown > 0.0:
		_spark_cooldown = maxf(0.0, _spark_cooldown - dt)

	if _tire_smoke_cooldowns.size() < n:
		var prev_sz: int = _tire_smoke_cooldowns.size()
		_tire_smoke_cooldowns.resize(n)
		for k in range(prev_sz, n):
			_tire_smoke_cooldowns[k] = 0.0

	var emit_spray_tick: bool = _spray_emit_timer >= 0.08
	if emit_spray_tick:
		_spray_emit_timer = 0.0

	for i in range(n):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		if _tire_smoke_cooldowns[i] > 0.0:
			_tire_smoke_cooldowns[i] = maxf(0.0, _tire_smoke_cooldowns[i] - dt)
		var eo: int = i * SimulationStep.EVENT_STRIDE
		if eo + 5 < ev_count:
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

		var scrub_val: float = maxf(r.wall_scrub, events[eo + 5] if eo + 5 < ev_count else 0.0)
		if track_renderer != null and not r.in_ocean and not r.in_water and scrub_val > 0.08:
			var scrub_side: float = float(r.wall_scrub_side) if r.wall_scrub_side != 0 else (1.0 if r.lateral >= 0.0 else -1.0)
			var hit_pos: Vector3 = r.pos + r.right * (scrub_side * 0.48) + (Vector3.ZERO if r.airborne else r.up * 0.45)
			track_renderer.notify_barrier_impact(hit_pos, scrub_side, scrub_val)

		if emit_spray_tick and r.in_water and r.speed > 5.0 and particle_pool != null:
			particle_pool.emit_trough_spray(r.pos, r.vel)

		if (
			not r.airborne
			and not r.in_ocean
			and not r.in_water
			and r.slip_intensity > TIRE_SMOKE_SLIP_THRESHOLD
			and _tire_smoke_cooldowns[i] <= 0.0
		):
			_tire_smoke_cooldowns[i] = TIRE_SMOKE_COOLDOWN_SEC
			var _slip_onset: bool = r.prev_slip_intensity <= TIRE_SMOKE_SLIP_THRESHOLD
			# Slice 3 hook: emit rear-tire smoke here (actual particle rendering lands in Slice 3).
			# if particle_pool != null:
			# 	particle_pool.emit_tire_smoke(r.pos, r.forward, r.right, r.up, r.slip_intensity)
		r.prev_slip_intensity = r.slip_intensity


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

	var scene := director.active_scene
	var siren_mode: String = scene.siren_mode if scene != null else "off"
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
	_director: ShowDirector,
	sound_engine: SoundEngine,
	_particle_pool: ParticlePool
) -> void:
	if sound_engine != null:
		sound_engine.unlock()
		if kind == "drop":
			sound_engine.play_jump_whoosh()
		elif kind == "rail-kick":
			sound_engine.play_landing_thump(0.75)

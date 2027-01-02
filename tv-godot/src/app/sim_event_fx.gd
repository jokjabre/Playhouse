class_name SimEventFx extends RefCounted
## Translates simulation step events and continuous telemetry into ParticlePool bursts,
## EnvironmentProvider impacts, and SoundEngine triggers/siren/rolling synthesis.

const TIRE_SMOKE_SLIP_THRESHOLD: float = 0.45
const TIRE_SMOKE_COOLDOWN_SEC: float = 0.08
const SLIPSTREAM_COOLDOWN_SEC: float = 0.07

const BUBBLE_EMIT_INTERVAL_SEC: float = 0.055

var _spray_emit_timer: float = 0.0
var _bubble_emit_timer: float = 0.0
var _booster_sfx_cooldown: float = 0.0
var _oil_sfx_cooldown: float = 0.0
var _sweeper_sfx_cooldown: float = 0.0
var _tire_smoke_cooldowns: PackedFloat32Array = PackedFloat32Array()
var _slipstream_cooldowns: PackedFloat32Array = PackedFloat32Array()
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
	_bubble_emit_timer += dt
	if _booster_sfx_cooldown > 0.0:
		_booster_sfx_cooldown = maxf(0.0, _booster_sfx_cooldown - dt)
	if _oil_sfx_cooldown > 0.0:
		_oil_sfx_cooldown = maxf(0.0, _oil_sfx_cooldown - dt)
	if _sweeper_sfx_cooldown > 0.0:
		_sweeper_sfx_cooldown = maxf(0.0, _sweeper_sfx_cooldown - dt)

	if _tire_smoke_cooldowns.size() < n:
		var prev_sz: int = _tire_smoke_cooldowns.size()
		_tire_smoke_cooldowns.resize(n)
		for k in range(prev_sz, n):
			_tire_smoke_cooldowns[k] = 0.0
	if _slipstream_cooldowns.size() < n:
		var prev_ss: int = _slipstream_cooldowns.size()
		_slipstream_cooldowns.resize(n)
		for k in range(prev_ss, n):
			_slipstream_cooldowns[k] = 0.0

	var emit_spray_tick: bool = _spray_emit_timer >= 0.08
	if emit_spray_tick:
		_spray_emit_timer = 0.0

	var emit_bubble_tick: bool = _bubble_emit_timer >= BUBBLE_EMIT_INTERVAL_SEC
	if emit_bubble_tick:
		_bubble_emit_timer = 0.0

	var is_adaptive_water_tank: bool = (
		director != null
		and director.get_active_finale_binding() == FinaleTypes.BINDING_ADAPTIVE
		and director.get_active_finale_controller() is WaterSplashFinale
	)
	var tank_water_y: float = 0.0
	if is_adaptive_water_tank:
		var active_pad := director.get_active_finale_pad()
		if active_pad != null and active_pad.pad_bounds.has_volume():
			tank_water_y = WaterSplashFinale.compute_adaptive_water_y(active_pad)
		else:
			is_adaptive_water_tank = false

	for i in range(n):
		var r := racers[i] as StartingGrid.GridRacerState
		if r == null:
			continue
		if _tire_smoke_cooldowns[i] > 0.0:
			_tire_smoke_cooldowns[i] = maxf(0.0, _tire_smoke_cooldowns[i] - dt)
		if _slipstream_cooldowns[i] > 0.0:
			_slipstream_cooldowns[i] = maxf(0.0, _slipstream_cooldowns[i] - dt)
		if r.just_self_righted > 0.1:
			var sr_int: float = clampf(r.just_self_righted, 0.5, 1.2)
			r.just_self_righted = 0.0
			if particle_pool != null:
				particle_pool.emit_self_right_pulse(r.pos, r.forward, r.right, r.up, r.vel, sr_int)
		if r.sweeper_hit_fx > 0.1:
			var hit_int: float = r.sweeper_hit_fx
			var hit_dir: float = r.sweeper_hit_dir
			r.sweeper_hit_fx = 0.0
			if particle_pool != null:
				particle_pool.emit_sweeper_hit(r.pos, r.right * hit_dir + r.up * 0.35, r.vel, hit_int)
			if sound_engine != null and _sweeper_sfx_cooldown <= 0.0:
				_sweeper_sfx_cooldown = 0.14
				sound_engine.play_sweeper_bonk(hit_int)
		var eo: int = i * SimulationStep.EVENT_STRIDE
		if eo < ev_count and events[eo + 0] > 0.1:
			var oil_int: float = events[eo + 0]
			if particle_pool != null:
				particle_pool.emit_oil_spray(r.pos, r.forward, r.right, r.up, r.vel, oil_int)
			if sound_engine != null and _oil_sfx_cooldown <= 0.0:
				_oil_sfx_cooldown = 0.18
				sound_engine.play_oil_skid(oil_int)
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
					if is_adaptive_water_tank:
						particle_pool.emit_underwater_bubbles(r.pos, r.vel, tank_water_y, 1.85)
				if environment != null:
					environment.trigger_surface_impact(r.pos, 1.0)
		if eo + 6 < ev_count and events[eo + 6] > 0.1:
			var boost_int: float = events[eo + 6]
			if particle_pool != null:
				particle_pool.emit_booster_burst(r.pos, r.forward, r.right, r.up, r.vel, boost_int)
			if sound_engine != null and _booster_sfx_cooldown <= 0.0:
				_booster_sfx_cooldown = 0.14
				sound_engine.play_booster_whoosh(boost_int)

		var scrub_val: float = maxf(r.wall_scrub, events[eo + 5] if eo + 5 < ev_count else 0.0)
		if track_renderer != null and not r.in_ocean and not r.in_water and scrub_val > 0.08:
			var scrub_side: float = float(r.wall_scrub_side) if r.wall_scrub_side != 0 else (1.0 if r.lateral >= 0.0 else -1.0)
			var hit_pos: Vector3 = r.pos + r.right * (scrub_side * 0.48) + (Vector3.ZERO if r.airborne else r.up * 0.45)
			track_renderer.notify_barrier_impact(hit_pos, scrub_side, scrub_val)

		if r.just_bounced_world > 0.35:
			var b_int: float = clampf(r.just_bounced_world / 10.0, 0.25, 1.0)
			if sound_engine != null:
				sound_engine.play_collision_clack(b_int)
			if particle_pool != null:
				particle_pool.emit_tire_smoke(r.pos, r.forward, r.right, Vector3.UP, r.vel * 0.25, b_int * 0.65)
			r.just_bounced_world = 0.0

		if emit_spray_tick and r.in_water and r.speed > 5.0 and particle_pool != null:
			particle_pool.emit_trough_spray(r.pos, r.vel)

		if emit_bubble_tick and is_adaptive_water_tank and r.in_water and particle_pool != null:
			if r.water_age < 2.6 or r.speed > 0.65:
				var bubble_int: float = clampf(1.35 - r.water_age * 0.36 + r.speed * 0.14, 0.40, 1.55)
				particle_pool.emit_underwater_bubbles(r.pos, r.vel, tank_water_y, bubble_int)
			elif ((i + int(r.water_age * 3.0)) % 5) == 0:
				particle_pool.emit_underwater_bubbles(r.pos, r.vel, tank_water_y, 0.38)

		var is_drifter: bool = r.role_id == Wheel3DRoles.ROLE_DRIFTER
		var smoke_thresh: float = 0.28 if is_drifter else TIRE_SMOKE_SLIP_THRESHOLD
		var want_smoke: bool = (
			r.slip_intensity > smoke_thresh
			or r.spin_out_timer > 0.05
			or r.slick_timer > 0.05
			or (r.brake_intensity > 0.65 and r.speed > 14.0)
		)
		if not r.airborne and not r.in_ocean and not r.in_water and want_smoke and _tire_smoke_cooldowns[i] <= 0.0:
			_tire_smoke_cooldowns[i] = TIRE_SMOKE_COOLDOWN_SEC
			if particle_pool != null:
				var base_smoke: float = maxf(r.slip_intensity, 0.9 if r.spin_out_timer > 0.05 else 0.65)
				var smoke_int: float = clampf(base_smoke * (1.22 if is_drifter else 1.0), 0.45, 1.0)
				particle_pool.emit_tire_smoke(r.pos, r.forward, r.right, r.up, r.vel, smoke_int)
		r.prev_slip_intensity = r.slip_intensity

		if (
			not r.airborne
			and not r.in_ocean
			and not r.in_water
			and r.speed > 16.0
			and (r.drafting or r.draft_slingshot_timer > 0.0 or r.booster_fx_timer > 0.0)
			and _slipstream_cooldowns[i] <= 0.0
		):
			_slipstream_cooldowns[i] = SLIPSTREAM_COOLDOWN_SEC
			if particle_pool != null:
				particle_pool.emit_slipstream_ribbon(
					r.pos, r.forward, r.right, r.up, r.speed, r.draft_slingshot_timer > 0.0 or r.booster_fx_timer > 0.0
				)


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

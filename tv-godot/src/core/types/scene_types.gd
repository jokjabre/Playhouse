class_name SceneTypes extends RefCounted
## Pure RefCounted v6 Scene, Physics, Visuals, Fleet, Track/Camera, and Remote data types.


class CustomTrackData extends RefCounted:
	var slopes: int = 6
	var straights: int = 5
	var hills: int = 4
	var jumps: int = 6
	var loops: int = 3
	var turns: int = 5
	var helixes: int = 2
	var narrowings: int = 4
	var hazards: int = 4
	var disabled_hazards: PackedStringArray = PackedStringArray()
	var length_meters: int = 340
	var width_meters: float = 9.8
	var rail_height_meters: float = 0.36
	var elevation_profile: String = "any"

	func from_dict(d: Dictionary) -> CustomTrackData:
		slopes = int(d.get("slopes", slopes))
		straights = int(d.get("straights", straights))
		hills = int(d.get("hills", hills))
		jumps = int(d.get("jumps", jumps))
		loops = int(d.get("loops", loops))
		turns = int(d.get("turns", turns))
		helixes = int(d.get("helixes", helixes))
		narrowings = int(d.get("narrowings", narrowings))
		hazards = int(d.get("hazards", hazards))
		var raw_dis: Variant = d.get("disabledHazards", d.get("disabled_hazards", null))
		if raw_dis is Array or raw_dis is PackedStringArray:
			var next_dis := PackedStringArray()
			for item in raw_dis:
				var s := str(item).strip_edges()
				if not s.is_empty() and not next_dis.has(s):
					next_dis.append(s)
			disabled_hazards = next_dis
		length_meters = int(d.get("lengthMeters", d.get("length_meters", length_meters)))
		width_meters = float(d.get("widthMeters", d.get("width_meters", width_meters)))
		rail_height_meters = float(d.get("railHeightMeters", d.get("rail_height_meters", rail_height_meters)))
		elevation_profile = str(d.get("elevationProfile", d.get("elevation_profile", elevation_profile)))
		return self

	func to_dict() -> Dictionary:
		var dis_arr: Array[String] = []
		for s in disabled_hazards:
			dis_arr.append(s)
		return {
			"slopes": slopes,
			"straights": straights,
			"hills": hills,
			"jumps": jumps,
			"loops": loops,
			"turns": turns,
			"helixes": helixes,
			"narrowings": narrowings,
			"hazards": hazards,
			"disabledHazards": dis_arr,
			"lengthMeters": length_meters,
			"widthMeters": width_meters,
			"railHeightMeters": rail_height_meters,
			"elevationProfile": elevation_profile,
		}


class CustomCameraRigData extends RefCounted:
	var anchor: String = "pack"
	var motion: String = "follow"
	var side: float = 8.5
	var height: float = 7.5
	var back: float = 6.5
	var fov: float = 46.0
	var orbit_speed: float = 0.45
	var look_ahead: float = 3.0

	func from_dict(d: Dictionary) -> CustomCameraRigData:
		anchor = str(d.get("anchor", anchor))
		motion = str(d.get("motion", motion))
		side = float(d.get("side", side))
		height = float(d.get("height", height))
		back = float(d.get("back", back))
		fov = float(d.get("fov", fov))
		orbit_speed = float(d.get("orbitSpeed", d.get("orbit_speed", orbit_speed)))
		look_ahead = float(d.get("lookAhead", d.get("look_ahead", look_ahead)))
		return self

	func to_dict() -> Dictionary:
		return {
			"anchor": anchor,
			"motion": motion,
			"side": side,
			"height": height,
			"back": back,
			"fov": fov,
			"orbitSpeed": orbit_speed,
			"lookAhead": look_ahead,
		}


class CustomFleetSlotData extends RefCounted:
	const VALID_RANDOM_FIELDS: Array[String] = [
		"chassis",
		"paint",
		"accent",
		"livery",
		"wheels",
		"wheelSize",
		"emergencyGear",
		"preferredRole",
	]

	var chassis: String = "twin-mill"
	var paint_hex: String = "#D91E36"
	var accent_hex: String = "#FFFFFF"
	var livery: String = "clean"
	var wheels: String = "chrome-5spoke"
	var wheel_size: String = "stock"
	var emergency_gear: String = "none"
	var preferred_role: String = "auto"
	var name: String = ""
	var is_driver: bool = false
	var random_fields: PackedStringArray = PackedStringArray()

	func is_field_random(field_name: String) -> bool:
		return random_fields.has(field_name)

	func set_field_random(field_name: String, is_rand: bool) -> void:
		if not (field_name in VALID_RANDOM_FIELDS):
			return
		var idx := random_fields.find(field_name)
		if is_rand and idx < 0:
			random_fields.append(field_name)
		elif not is_rand and idx >= 0:
			random_fields.remove_at(idx)

	func from_dict(d: Dictionary) -> CustomFleetSlotData:
		chassis = str(d.get("chassis", chassis))
		paint_hex = str(d.get("paintHex", d.get("paint_hex", paint_hex)))
		accent_hex = str(d.get("accentHex", d.get("accent_hex", accent_hex)))
		livery = str(d.get("livery", livery))
		wheels = str(d.get("wheels", wheels))
		var raw_ws := str(d.get("wheelSize", d.get("wheel_size", wheel_size))).strip_edges().to_lower()
		wheel_size = raw_ws if not raw_ws.is_empty() else "stock"
		emergency_gear = str(d.get("emergencyGear", d.get("emergency_gear", emergency_gear)))
		var raw_role := str(d.get("preferredRole", d.get("preferred_role", preferred_role))).strip_edges()
		preferred_role = raw_role if not raw_role.is_empty() else "auto"
		name = str(d.get("name", name))
		is_driver = bool(d.get("isDriver", d.get("is_driver", is_driver)))
		var raw_rf: Variant = d.get("randomFields", d.get("random_fields", null))
		var next_rf := PackedStringArray()
		if raw_rf is Array or raw_rf is PackedStringArray:
			for item in raw_rf:
				var s := str(item).strip_edges()
				if s in VALID_RANDOM_FIELDS and not next_rf.has(s):
					next_rf.append(s)
		random_fields = next_rf
		return self

	func to_dict() -> Dictionary:
		var res := {
			"chassis": chassis,
			"paintHex": paint_hex,
			"accentHex": accent_hex,
			"livery": livery,
			"wheels": wheels,
			"emergencyGear": emergency_gear,
		}
		if not wheel_size.is_empty() and wheel_size != "stock":
			res["wheelSize"] = wheel_size
		if not preferred_role.is_empty() and preferred_role != "auto":
			res["preferredRole"] = preferred_role
		if not name.is_empty():
			res["name"] = name
		if is_driver:
			res["isDriver"] = true
		if not random_fields.is_empty():
			var rf_arr: Array[String] = []
			for rf in random_fields:
				rf_arr.append(rf)
			res["randomFields"] = rf_arr
		return res


class VisualsConfigData extends RefCounted:
	var exposure: float = 1.0
	var sun_intensity: float = 1.55
	var ambient_intensity: float = 1.5
	var reflection: float = 0.4
	var car_metalness: float = 0.14
	var car_roughness: float = 0.38
	var car_clearcoat: float = 0.18
	var bloom: float = 0.0
	var surface_color: String = "#35AEE0"
	var sky_color: String = "#9CD0F5"

	func from_dict(d: Dictionary) -> VisualsConfigData:
		exposure = float(d.get("exposure", exposure))
		sun_intensity = float(d.get("sunIntensity", d.get("sun_intensity", sun_intensity)))
		ambient_intensity = float(d.get("ambientIntensity", d.get("ambient_intensity", ambient_intensity)))
		reflection = float(d.get("reflection", reflection))
		car_metalness = float(d.get("carMetalness", d.get("car_metalness", car_metalness)))
		car_roughness = float(d.get("carRoughness", d.get("car_roughness", car_roughness)))
		car_clearcoat = float(d.get("carClearcoat", d.get("car_clearcoat", car_clearcoat)))
		bloom = float(d.get("bloom", bloom))
		surface_color = str(d.get("surfaceColor", d.get("surface_color", surface_color)))
		sky_color = str(d.get("skyColor", d.get("sky_color", sky_color)))
		return self

	func to_dict() -> Dictionary:
		return {
			"exposure": exposure,
			"sunIntensity": sun_intensity,
			"ambientIntensity": ambient_intensity,
			"reflection": reflection,
			"carMetalness": car_metalness,
			"carRoughness": car_roughness,
			"carClearcoat": car_clearcoat,
			"bloom": bloom,
			"surfaceColor": surface_color,
			"skyColor": sky_color,
		}


class PhysicsConfigData extends RefCounted:
	var gravity: float = 19.0
	var car_weight: float = 1.35
	var rolling_resistance: float = 0.8
	var air_drag: float = 0.85
	var downforce: float = 0.5
	var crest_grip: float = 24.0
	var lateral_damping: float = 2.0
	var side_slide_scale: float = 0.36
	var edge_avoidance: float = 0.75
	var bounce_restitution: float = 0.09
	var angular_damping: float = 1.6
	var flip_prevention: float = 0.5
	var rail_vault_threshold: float = 12.5
	var prevent_fall_off_track: bool = true
	var rubber_banding: float = 0.55
	var min_car_speed: float = 12.5

	func from_dict(d: Dictionary) -> PhysicsConfigData:
		gravity = float(d.get("gravity", gravity))
		car_weight = float(d.get("carWeight", d.get("car_weight", car_weight)))
		rolling_resistance = float(d.get("rollingResistance", d.get("rolling_resistance", rolling_resistance)))
		air_drag = float(d.get("airDrag", d.get("air_drag", air_drag)))
		downforce = float(d.get("downforce", downforce))
		crest_grip = float(d.get("crestGrip", d.get("crest_grip", crest_grip)))
		lateral_damping = float(d.get("lateralDamping", d.get("lateral_damping", lateral_damping)))
		side_slide_scale = float(d.get("sideSlideScale", d.get("side_slide_scale", side_slide_scale)))
		edge_avoidance = float(d.get("edgeAvoidance", d.get("edge_avoidance", edge_avoidance)))
		bounce_restitution = float(d.get("bounceRestitution", d.get("bounce_restitution", bounce_restitution)))
		angular_damping = float(d.get("angularDamping", d.get("angular_damping", angular_damping)))
		flip_prevention = float(d.get("flipPrevention", d.get("flip_prevention", flip_prevention)))
		rail_vault_threshold = float(d.get("railVaultThreshold", d.get("rail_vault_threshold", rail_vault_threshold)))
		prevent_fall_off_track = bool(d.get("preventFallOffTrack", d.get("prevent_fall_off_track", prevent_fall_off_track)))
		rubber_banding = float(d.get("rubberBanding", d.get("rubber_banding", rubber_banding)))
		min_car_speed = float(d.get("minCarSpeed", d.get("min_car_speed", min_car_speed)))
		return self

	func to_dict() -> Dictionary:
		return {
			"gravity": gravity,
			"carWeight": car_weight,
			"rollingResistance": rolling_resistance,
			"airDrag": air_drag,
			"downforce": downforce,
			"crestGrip": crest_grip,
			"lateralDamping": lateral_damping,
			"sideSlideScale": side_slide_scale,
			"edgeAvoidance": edge_avoidance,
			"bounceRestitution": bounce_restitution,
			"angularDamping": angular_damping,
			"flipPrevention": flip_prevention,
			"railVaultThreshold": rail_vault_threshold,
			"preventFallOffTrack": prevent_fall_off_track,
			"rubberBanding": rubber_banding,
			"minCarSpeed": min_car_speed,
		}


class SceneData extends RefCounted:
	## Canonical v6 Scene composition + deterministically resolved runtime properties.
	var schema_version: int = 6
	var id: String = ""
	var name: String = ""
	var description: String = ""
	var built_in: bool = false
	var created_at: float = 0.0

	# 5-Pillar composition
	var stage_id: String = "over-sea"
	var lighting_mode: String = "day"
	var track_type_id: String = "toy-plastic"
	var track_style_id: String = "mixed"
	var length_bucket_id: String = "medium"
	var width_bucket_id: String = "wide"
	var elevation: String = "any"
	var track_config: Dictionary = {}
	var event_id: String = "race"
	var rule_config: Dictionary = {}
	var finale_id: String = "water-splash"
	var finale_config: Dictionary = {}
	var toy_box: Variant = "rainbow-classic" # String kit ID or Dictionary ToyBoxSpec
	var overrides: Dictionary = {}
	var tags: Array[String] = []
	var thumbnail_hint: Dictionary = {}
	var locks: Dictionary = {} # String dimension -> bool (true = locked)

	# Resolved runtime state (populated by SceneLoader.resolve_scene)
	var toy_box_id: String = ""
	var topology: String = "sprint"
	var fleet_id: String = "rainbow"
	var fleet_chassis: String = ""
	var fleet_ai_role: String = "auto"
	var car_count: int = 6
	var car_size_bucket_id: String = "classic"
	var car_width_meters: float = 0.72
	var sound_pack: String = "plastic-toy"
	var physics_profile_id: String = "classic"
	var look_theme_id: String = "bright-toybox"
	var camera_mode: String = "auto"
	var siren_mode: String = "smart"
	var emergency_lights_enabled: bool = true
	var sim_speed: float = 1.0
	var physics: PhysicsConfigData = PhysicsConfigData.new()
	var visuals: VisualsConfigData = VisualsConfigData.new()
	var custom_track: CustomTrackData = CustomTrackData.new()
	var custom_camera: CustomCameraRigData = CustomCameraRigData.new()
	var custom_fleet_slots: Array[CustomFleetSlotData] = []
	var locked_seed: Variant = null # int or null
	var auto_variety: bool = false
	var coercions: PackedStringArray = PackedStringArray()

	func to_dict() -> Dictionary:
		var stage_dict := {
			"id": stage_id if not stage_id.is_empty() else "over-sea",
			"lighting": lighting_mode if not lighting_mode.is_empty() else "day",
		}
		var track_dict := {
			"id": track_type_id if not track_type_id.is_empty() else "toy-plastic",
			"style": track_style_id if not track_style_id.is_empty() else "mixed",
			"length": length_bucket_id if not length_bucket_id.is_empty() else "medium",
			"width": width_bucket_id if not width_bucket_id.is_empty() else "wide",
			"elevation": elevation if not elevation.is_empty() else "any",
			"trackConfig": track_config.duplicate(true),
		}
		var event_dict := {
			"id": event_id if not event_id.is_empty() else "race",
			"ruleConfig": rule_config.duplicate(true),
		}
		var finale_dict := {
			"id": finale_id if not finale_id.is_empty() else "water-splash",
			"finaleConfig": finale_config.duplicate(true),
		}

		var tb_out: Variant
		if toy_box is String and not (toy_box as String).is_empty():
			tb_out = str(toy_box)
		elif toy_box is Dictionary and not (toy_box as Dictionary).is_empty():
			tb_out = (toy_box as Dictionary).duplicate(true)
		else:
			var inline_tb := {
				"fleetId": fleet_id,
				"carCount": car_count,
				"carSize": car_size_bucket_id if not car_size_bucket_id.is_empty() else "classic",
				"soundPackId": sound_pack,
				"physicsProfileId": physics_profile_id,
				"lookThemeId": look_theme_id,
				"cameraMode": camera_mode,
				"sirenMode": siren_mode,
				"emergencyLightsEnabled": emergency_lights_enabled,
				"simSpeed": sim_speed,
			}
			if not fleet_chassis.is_empty():
				inline_tb["fleetChassis"] = fleet_chassis
			if not fleet_ai_role.is_empty() and fleet_ai_role != "auto":
				inline_tb["fleetAiRole"] = fleet_ai_role
			if not custom_fleet_slots.is_empty():
				var slots_arr: Array = []
				for slot in custom_fleet_slots:
					if slot != null:
						slots_arr.append(slot.to_dict())
				inline_tb["customFleetSlots"] = slots_arr
			tb_out = inline_tb

		var res := {
			"schemaVersion": 6,
			"id": id,
			"name": name,
			"description": description,
			"builtIn": built_in,
			"stage": stage_dict,
			"track": track_dict,
			"event": event_dict,
			"finale": finale_dict,
			"toyBox": tb_out,
		}
		if created_at > 0.0:
			res["createdAt"] = created_at
		if not overrides.is_empty():
			res["overrides"] = overrides.duplicate(true)
		if not tags.is_empty():
			res["tags"] = tags.duplicate()
		if not thumbnail_hint.is_empty():
			res["thumbnailHint"] = thumbnail_hint.duplicate(true)
		if not locks.is_empty():
			var clean_locks: Dictionary = {}
			for k in locks.keys():
				if bool(locks[k]):
					clean_locks[str(k)] = true
			if not clean_locks.is_empty():
				res["locks"] = clean_locks
		return res


class RemoteCommandData extends RefCounted:
	var id: String = ""
	var type: String = ""
	var payload: Dictionary = {}

	func from_dict(d: Dictionary) -> RemoteCommandData:
		id = str(d.get("id", id))
		type = str(d.get("type", type))
		var raw_payload: Variant = d.get("payload", null)
		payload = (raw_payload as Dictionary).duplicate(true) if raw_payload is Dictionary else d.duplicate(true)
		return self

	func to_dict() -> Dictionary:
		var res := payload.duplicate(true)
		res["id"] = id
		res["type"] = type
		return res


class RemoteRoomStateData extends RefCounted:
	var room_code: String = ""
	var active_scene_name: String = ""
	var active_scene_id: String = ""
	var stage_id: String = "over-sea"
	var track_id: String = "toy-plastic"
	var event_id: String = "race"
	var finale_id: String = "water-splash"
	var fleet_id: String = "rainbow"
	var camera_mode: String = "auto"
	var siren_mode: String = "smart"
	var emergency_lights_enabled: bool = true
	var lighting_mode: String = "day"
	var sim_speed: float = 1.0
	var auto_variety: bool = false
	var sound_pack: String = "plastic-toy"
	var graphics_quality: String = "auto"
	var is_paused: bool = false
	var can_prev: bool = false
	var replay_pinned: bool = false
	var locked_dims: PackedStringArray = PackedStringArray()
	var focused_racer_id: String = ""
	var racers: Array = []
	var updated_at: float = 0.0

	func from_dict(d: Dictionary) -> RemoteRoomStateData:
		room_code = str(d.get("roomCode", d.get("room_code", room_code)))
		active_scene_name = str(d.get("activeSceneName", d.get("active_scene_name", active_scene_name)))
		active_scene_id = str(d.get("activeSceneId", d.get("active_scene_id", active_scene_id)))
		stage_id = str(d.get("stageId", d.get("stage_id", stage_id)))
		track_id = str(d.get("trackId", d.get("track_id", track_id)))
		event_id = str(d.get("eventId", d.get("event_id", event_id)))
		finale_id = str(d.get("finaleId", d.get("finale_id", finale_id)))
		fleet_id = str(d.get("fleetId", d.get("fleet_id", fleet_id)))
		camera_mode = str(d.get("cameraMode", d.get("camera_mode", camera_mode)))
		siren_mode = str(d.get("sirenMode", d.get("siren_mode", siren_mode)))
		emergency_lights_enabled = bool(d.get("emergencyLightsEnabled", d.get("emergency_lights_enabled", emergency_lights_enabled)))
		lighting_mode = str(d.get("lightingMode", d.get("lighting_mode", lighting_mode)))
		sim_speed = float(d.get("simSpeed", d.get("sim_speed", sim_speed)))
		auto_variety = bool(d.get("autoVariety", d.get("auto_variety", auto_variety)))
		sound_pack = str(d.get("soundPack", d.get("sound_pack", sound_pack)))
		graphics_quality = str(d.get("graphicsQuality", d.get("graphics_quality", graphics_quality)))
		is_paused = bool(d.get("isPaused", d.get("is_paused", is_paused)))
		can_prev = bool(d.get("canPrev", d.get("can_prev", can_prev)))
		replay_pinned = bool(d.get("replayPinned", d.get("replay_pinned", replay_pinned)))
		var raw_ld: Variant = d.get("lockedDims", d.get("locked_dims", null))
		if raw_ld is Array or raw_ld is PackedStringArray:
			var next_ld := PackedStringArray()
			for item in raw_ld:
				var s := str(item).strip_edges()
				if not s.is_empty() and not next_ld.has(s):
					next_ld.append(s)
			locked_dims = next_ld
		focused_racer_id = str(d.get("focusedRacerId", d.get("focused_racer_id", focused_racer_id)))
		var raw_racers: Variant = d.get("racers", null)
		if raw_racers is Array:
			racers = (raw_racers as Array).duplicate(true)
		updated_at = float(d.get("updatedAt", d.get("updated_at", updated_at)))
		return self

	func to_dict() -> Dictionary:
		var ld_arr: Array[String] = []
		for d_id in locked_dims:
			ld_arr.append(d_id)
		return {
			"roomCode": room_code,
			"activeSceneName": active_scene_name,
			"activeSceneId": active_scene_id,
			"stageId": stage_id,
			"trackId": track_id,
			"eventId": event_id,
			"finaleId": finale_id,
			"fleetId": fleet_id,
			"cameraMode": camera_mode,
			"sirenMode": siren_mode,
			"emergencyLightsEnabled": emergency_lights_enabled,
			"lightingMode": lighting_mode,
			"simSpeed": sim_speed,
			"autoVariety": auto_variety,
			"soundPack": sound_pack,
			"graphicsQuality": graphics_quality,
			"isPaused": is_paused,
			"canPrev": can_prev,
			"replayPinned": replay_pinned,
			"lockedDims": ld_arr,
			"focusedRacerId": focused_racer_id,
			"racers": racers.duplicate(true),
			"updatedAt": updated_at,
		}

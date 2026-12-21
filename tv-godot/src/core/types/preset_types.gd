class_name PresetTypes extends RefCounted

class CustomTrackData extends RefCounted:
	var slopes: int = 6
	var straights: int = 5
	var hills: int = 4
	var jumps: int = 6
	var loops: int = 3
	var turns: int = 5
	var helixes: int = 2
	var boosters: int = 4
	var length_meters: int = 340
	var ocean_jump: int = 4
	var elevation_profile: String = "any"

	func from_dict(d: Dictionary) -> CustomTrackData:
		slopes = d.get("slopes", slopes)
		straights = d.get("straights", straights)
		hills = d.get("hills", hills)
		jumps = d.get("jumps", jumps)
		loops = d.get("loops", loops)
		turns = d.get("turns", turns)
		helixes = d.get("helixes", helixes)
		boosters = d.get("boosters", boosters)
		length_meters = d.get("lengthMeters", d.get("length_meters", length_meters))
		ocean_jump = d.get("oceanJump", d.get("ocean_jump", ocean_jump))
		elevation_profile = str(d.get("elevationProfile", d.get("elevation_profile", elevation_profile)))
		return self

	func to_dict() -> Dictionary:
		return {
			"slopes": slopes,
			"straights": straights,
			"hills": hills,
			"jumps": jumps,
			"loops": loops,
			"turns": turns,
			"helixes": helixes,
			"boosters": boosters,
			"lengthMeters": length_meters,
			"oceanJump": ocean_jump,
			"elevationProfile": elevation_profile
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
		anchor = d.get("anchor", anchor)
		motion = d.get("motion", motion)
		side = d.get("side", side)
		height = d.get("height", height)
		back = d.get("back", back)
		fov = d.get("fov", fov)
		orbit_speed = d.get("orbitSpeed", d.get("orbit_speed", orbit_speed))
		look_ahead = d.get("lookAhead", d.get("look_ahead", look_ahead))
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
			"lookAhead": look_ahead
		}


class CustomFleetSlotData extends RefCounted:
	var chassis: String = "twin-mill"
	var paint_hex: String = "#E87A3E"
	var accent_hex: String = "#35AEE0"
	var livery: String = "clean"
	var wheels: String = "chrome-5spoke"
	var window_tint_hex: String = "#0F1B2E"
	var has_sunroof: bool = false
	var weight_bias: float = 0.5
	var grip_bias: float = 0.5
	var downforce_bias: float = 0.5
	var lightbar: String = "none"
	var siren_kind: String = "none"
	var name: String = ""
	var is_driver: bool = false
	var field_modes: Dictionary = {}

	func from_dict(d: Dictionary) -> CustomFleetSlotData:
		chassis = str(d.get("chassis", chassis))
		paint_hex = str(d.get("paintHex", d.get("paint_hex", paint_hex)))
		accent_hex = str(d.get("accentHex", d.get("accent_hex", accent_hex)))
		livery = str(d.get("livery", livery))
		wheels = str(d.get("wheels", wheels))
		window_tint_hex = str(d.get("windowTintHex", d.get("window_tint_hex", window_tint_hex)))
		has_sunroof = bool(d.get("hasSunroof", d.get("has_sunroof", has_sunroof)))
		weight_bias = clampf(float(d.get("weightBias", d.get("weight_bias", weight_bias))), 0.0, 1.0)
		grip_bias = clampf(float(d.get("gripBias", d.get("grip_bias", grip_bias))), 0.0, 1.0)
		downforce_bias = clampf(float(d.get("downforceBias", d.get("downforce_bias", downforce_bias))), 0.0, 1.0)
		lightbar = str(d.get("lightbar", lightbar))
		siren_kind = str(d.get("sirenKind", d.get("siren_kind", siren_kind)))
		name = str(d.get("name", name))
		is_driver = bool(d.get("isDriver", d.get("is_driver", is_driver)))
		var raw_modes: Variant = d.get("fieldModes", d.get("field_modes", field_modes))
		if raw_modes is Dictionary:
			field_modes = (raw_modes as Dictionary).duplicate()
		else:
			field_modes = {}
		return self

	func to_dict() -> Dictionary:
		var res := {
			"chassis": chassis,
			"paintHex": paint_hex,
			"accentHex": accent_hex,
			"livery": livery,
			"wheels": wheels,
			"windowTintHex": window_tint_hex,
			"hasSunroof": has_sunroof,
			"weightBias": weight_bias,
			"gripBias": grip_bias,
			"downforceBias": downforce_bias,
			"lightbar": lightbar,
			"sirenKind": siren_kind
		}
		if name != "":
			res["name"] = name
		if is_driver:
			res["isDriver"] = true
		if not field_modes.is_empty():
			res["fieldModes"] = field_modes.duplicate()
		return res


class PhysicsConfigData extends RefCounted:
	var gravity: float = 19.0
	var car_weight: float = 1.35
	var rolling_resistance: float = 0.8
	var air_drag: float = 0.85
	var downforce: float = 0.5
	var crest_grip: float = 24.0
	var lateral_damping: float = 2.0
	var side_slide_scale: float = 0.0
	var edge_avoidance: float = 0.75
	var bounce_restitution: float = 0.09
	var angular_damping: float = 1.6
	var flip_prevention: float = 0.5
	var rail_height: float = 0.87
	var rail_vault_threshold: float = 12.5
	var prevent_fall_off_track: bool = true
	var booster_strength: float = 1.35
	var rubber_banding: float = 0.9
	var min_car_speed: float = 12.5
	var track_lanes: int = 7
	var transparent_track: bool = true
	var transparent_loops: bool = true
	var transparent_rails: bool = true
	var sim_speed: float = 0.78
	var lighting_mode: String = "day"
	var camera_side: float = 17.5
	var camera_height: float = 15.0
	var camera_back: float = 12.0
	var visual_exposure: float = 1.0
	var visual_sun_intensity: float = 1.55
	var visual_ambient_intensity: float = 1.5
	var visual_reflection: float = 0.4
	var visual_car_metalness: float = 0.14
	var visual_car_roughness: float = 0.38
	var visual_car_clearcoat: float = 0.18
	var visual_track_opacity: float = 0.42
	var visual_bloom: float = 0.0
	var visual_track_color: String = "#E87A3E"
	var visual_ocean_color: String = "#35AEE0"
	var visual_sky_color: String = "#9CD0F5"

	func from_dict(d: Dictionary) -> PhysicsConfigData:
		gravity = d.get("gravity", gravity)
		car_weight = d.get("carWeight", d.get("car_weight", car_weight))
		rolling_resistance = d.get("rollingResistance", d.get("rolling_resistance", rolling_resistance))
		air_drag = d.get("airDrag", d.get("air_drag", air_drag))
		downforce = d.get("downforce", downforce)
		crest_grip = d.get("crestGrip", d.get("crest_grip", crest_grip))
		lateral_damping = d.get("lateralDamping", d.get("lateral_damping", lateral_damping))
		side_slide_scale = d.get("sideSlideScale", d.get("side_slide_scale", side_slide_scale))
		edge_avoidance = d.get("edgeAvoidance", d.get("edge_avoidance", edge_avoidance))
		bounce_restitution = d.get("bounceRestitution", d.get("bounce_restitution", bounce_restitution))
		angular_damping = d.get("angularDamping", d.get("angular_damping", angular_damping))
		flip_prevention = d.get("flipPrevention", d.get("flip_prevention", flip_prevention))
		rail_height = d.get("railHeight", d.get("rail_height", rail_height))
		rail_vault_threshold = d.get("railVaultThreshold", d.get("rail_vault_threshold", rail_vault_threshold))
		prevent_fall_off_track = d.get("preventFallOffTrack", d.get("prevent_fall_off_track", prevent_fall_off_track))
		booster_strength = d.get("boosterStrength", d.get("booster_strength", booster_strength))
		rubber_banding = d.get("rubberBanding", d.get("rubber_banding", rubber_banding))
		min_car_speed = d.get("minCarSpeed", d.get("min_car_speed", min_car_speed))
		track_lanes = d.get("trackLanes", d.get("track_lanes", track_lanes))
		transparent_track = d.get("transparentTrack", d.get("transparent_track", transparent_track))
		transparent_loops = d.get("transparentLoops", d.get("transparent_loops", transparent_loops))
		transparent_rails = d.get("transparentRails", d.get("transparent_rails", transparent_rails))
		sim_speed = d.get("simSpeed", d.get("sim_speed", sim_speed))
		lighting_mode = d.get("lightingMode", d.get("lighting_mode", lighting_mode))
		camera_side = d.get("cameraSide", d.get("camera_side", camera_side))
		camera_height = d.get("cameraHeight", d.get("camera_height", camera_height))
		camera_back = d.get("cameraBack", d.get("camera_back", camera_back))
		visual_exposure = d.get("visualExposure", d.get("visual_exposure", visual_exposure))
		visual_sun_intensity = d.get("visualSunIntensity", d.get("visual_sun_intensity", visual_sun_intensity))
		visual_ambient_intensity = d.get("visualAmbientIntensity", d.get("visual_ambient_intensity", visual_ambient_intensity))
		visual_reflection = d.get("visualReflection", d.get("visual_reflection", visual_reflection))
		visual_car_metalness = d.get("visualCarMetalness", d.get("visual_car_metalness", visual_car_metalness))
		visual_car_roughness = d.get("visualCarRoughness", d.get("visual_car_roughness", visual_car_roughness))
		visual_car_clearcoat = d.get("visualCarClearcoat", d.get("visual_car_clearcoat", visual_car_clearcoat))
		visual_track_opacity = d.get("visualTrackOpacity", d.get("visual_track_opacity", visual_track_opacity))
		visual_bloom = d.get("visualBloom", d.get("visual_bloom", visual_bloom))
		visual_track_color = d.get("visualTrackColor", d.get("visual_track_color", visual_track_color))
		visual_ocean_color = d.get("visualOceanColor", d.get("visual_ocean_color", visual_ocean_color))
		visual_sky_color = d.get("visualSkyColor", d.get("visual_sky_color", visual_sky_color))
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
			"railHeight": rail_height,
			"railVaultThreshold": rail_vault_threshold,
			"preventFallOffTrack": prevent_fall_off_track,
			"boosterStrength": booster_strength,
			"rubberBanding": rubber_banding,
			"minCarSpeed": min_car_speed,
			"trackLanes": track_lanes,
			"transparentTrack": transparent_track,
			"transparentLoops": transparent_loops,
			"transparentRails": transparent_rails,
			"simSpeed": sim_speed,
			"lightingMode": lighting_mode,
			"cameraSide": camera_side,
			"cameraHeight": camera_height,
			"cameraBack": camera_back,
			"visualExposure": visual_exposure,
			"visualSunIntensity": visual_sun_intensity,
			"visualAmbientIntensity": visual_ambient_intensity,
			"visualReflection": visual_reflection,
			"visualCarMetalness": visual_car_metalness,
			"visualCarRoughness": visual_car_roughness,
			"visualCarClearcoat": visual_car_clearcoat,
			"visualTrackOpacity": visual_track_opacity,
			"visualBloom": visual_bloom,
			"visualTrackColor": visual_track_color,
			"visualOceanColor": visual_ocean_color,
			"visualSkyColor": visual_sky_color
		}


class ShowPresetData extends RefCounted:
	var schema_version: int = 4
	var id: String = ""
	var name: String = ""
	var description: String = ""
	var built_in: bool = false
	var created_at: float = 0.0
	var track_style_id: String = "mixed"
	var custom_track: CustomTrackData = CustomTrackData.new()
	var car_count: int = 6
	var start_mode: String = "race"
	var fleet_id: String = "rainbow"
	var custom_fleet_slots: Array[CustomFleetSlotData] = []
	var sim_speed: float = 0.78
	var siren_mode: String = "smart"
	var emergency_lights_enabled: bool = true
	var camera_mode: String = "tv"
	var custom_camera: CustomCameraRigData = CustomCameraRigData.new()
	var lighting_mode: String = "day"
	var physics: PhysicsConfigData = PhysicsConfigData.new()
	var locked_seed = null # Variant (int or null)
	var auto_variety: bool = false
	var sound_pack: String = "plastic-toy"
	var tags: Array[String] = []
	var location_id: String = "over-sea"
	var race_type_id: String = "race"
	var finish_type_id: String = "water-splash"
	var rule_config: Dictionary = {}
	var finish_config: Dictionary = {}
	var extra_fields: Dictionary = {}

	func from_dict(d: Dictionary) -> ShowPresetData:
		schema_version = d.get("schemaVersion", d.get("schema_version", schema_version))
		id = d.get("id", id)
		name = d.get("name", name)
		description = d.get("description", description)
		built_in = d.get("builtIn", d.get("built_in", built_in))
		created_at = d.get("createdAt", d.get("created_at", created_at))
		track_style_id = d.get("trackStyleId", d.get("track_style_id", track_style_id))
		
		if d.has("customTrack"):
			custom_track = CustomTrackData.new().from_dict(d["customTrack"])
		elif d.has("custom_track"):
			custom_track = CustomTrackData.new().from_dict(d["custom_track"])
			
		car_count = d.get("carCount", d.get("car_count", car_count))
		start_mode = d.get("startMode", d.get("start_mode", start_mode))
		fleet_id = d.get("fleetId", d.get("fleet_id", fleet_id))
		
		custom_fleet_slots.clear()
		var slots_arr = d.get("customFleetSlots", d.get("custom_fleet_slots", []))
		for slot in slots_arr:
			if slot is Dictionary:
				custom_fleet_slots.append(CustomFleetSlotData.new().from_dict(slot))
				
		sim_speed = d.get("simSpeed", d.get("sim_speed", sim_speed))
		siren_mode = d.get("sirenMode", d.get("siren_mode", siren_mode))
		emergency_lights_enabled = d.get("emergencyLightsEnabled", d.get("emergency_lights_enabled", emergency_lights_enabled))
		camera_mode = d.get("cameraMode", d.get("camera_mode", camera_mode))
		
		if d.has("customCamera"):
			custom_camera = CustomCameraRigData.new().from_dict(d["customCamera"])
		elif d.has("custom_camera"):
			custom_camera = CustomCameraRigData.new().from_dict(d["custom_camera"])
			
		lighting_mode = d.get("lightingMode", d.get("lighting_mode", lighting_mode))
		
		if d.has("physics"):
			physics = PhysicsConfigData.new().from_dict(d["physics"])
			
		locked_seed = d.get("lockedSeed", d.get("locked_seed", locked_seed))
		auto_variety = d.get("autoVariety", d.get("auto_variety", auto_variety))
		sound_pack = str(d.get("soundPack", d.get("sound_pack", sound_pack)))
		
		tags.clear()
		for t in d.get("tags", []):
			tags.append(str(t))

		var raw_loc: Variant = d.get("locationId", d.get("location_id", location_id))
		if raw_loc is String and not (raw_loc as String).strip_edges().is_empty():
			location_id = (raw_loc as String).strip_edges()
		elif location_id.is_empty():
			location_id = "over-sea"

		var raw_race: Variant = d.get("raceTypeId", d.get("race_type_id", ""))
		var raw_run: Variant = d.get("runMode", d.get("run_mode", ""))
		if raw_race is String and not (raw_race as String).strip_edges().is_empty():
			race_type_id = (raw_race as String).strip_edges()
		elif raw_run is String and not (raw_run as String).strip_edges().is_empty():
			race_type_id = (raw_run as String).strip_edges()
		elif not start_mode.is_empty():
			race_type_id = start_mode
		elif race_type_id.is_empty():
			race_type_id = "race"
		start_mode = "show" if race_type_id == "show" else "race"

		var raw_finish: Variant = d.get("finishTypeId", d.get("finish_type_id", ""))
		var raw_finish_legacy: Variant = d.get("finishMode", d.get("finish_mode", ""))
		var was_endless_style := (track_style_id == "endless-no-finish")
		if track_style_id == "anything":
			track_style_id = "mixed"
		elif track_style_id == "show-jumping" or track_style_id == "jumps-slopes" or track_style_id == "base-jump":
			track_style_id = "hill-jumps"
		elif track_style_id == "grand-flow":
			track_style_id = "flow"
		elif track_style_id == "stunt-park":
			track_style_id = "stunts"
		elif was_endless_style:
			track_style_id = "mixed"
			if race_type_id == "race" or race_type_id.is_empty():
				race_type_id = "endless"
		if raw_finish is String and not (raw_finish as String).strip_edges().is_empty():
			finish_type_id = (raw_finish as String).strip_edges()
		elif raw_finish_legacy is String and not (raw_finish_legacy as String).strip_edges().is_empty():
			finish_type_id = (raw_finish_legacy as String).strip_edges()
		elif was_endless_style:
			finish_type_id = "none"
		elif finish_type_id.is_empty():
			finish_type_id = "water-splash"
		if finish_type_id == "ocean-splash":
			finish_type_id = "water-splash"
		elif finish_type_id == "endless":
			finish_type_id = "none"

		var raw_rule_cfg: Variant = d.get("ruleConfig", d.get("rule_config", null))
		if raw_rule_cfg is Dictionary:
			rule_config = (raw_rule_cfg as Dictionary).duplicate(true)

		var raw_finish_cfg: Variant = d.get("finishConfig", d.get("finish_config", null))
		if raw_finish_cfg is Dictionary:
			finish_config = (raw_finish_cfg as Dictionary).duplicate(true)

		# Preserve unknown / extra fields
		var known_keys = [
			"schemaVersion", "schema_version", "id", "name", "description", "builtIn", "built_in",
			"createdAt", "created_at", "trackStyleId", "track_style_id", "customTrack", "custom_track",
			"carCount", "car_count", "startMode", "start_mode", "fleetId", "fleet_id",
			"customFleetSlots", "custom_fleet_slots", "simSpeed", "sim_speed", "sirenMode", "siren_mode",
			"emergencyLightsEnabled", "emergency_lights_enabled", "cameraMode", "camera_mode",
			"customCamera", "custom_camera", "lightingMode", "lighting_mode", "physics",
			"lockedSeed", "locked_seed", "autoVariety", "auto_variety", "soundPack", "sound_pack", "tags",
			"locationId", "location_id", "raceTypeId", "race_type_id", "finishTypeId", "finish_type_id",
			"runMode", "run_mode", "finishMode", "finish_mode",
			"ruleConfig", "rule_config", "finishConfig", "finish_config"
		]
		extra_fields.clear()
		for k in d.keys():
			if not (k in known_keys):
				extra_fields[k] = d[k]

		return self

	func to_dict() -> Dictionary:
		var resolved_loc := location_id if not location_id.is_empty() else "over-sea"
		var resolved_race := race_type_id if not race_type_id.is_empty() else (start_mode if not start_mode.is_empty() else "race")
		var resolved_finish := finish_type_id if not finish_type_id.is_empty() else ("none" if resolved_race == "endless" else "water-splash")
		var synced_start := "show" if resolved_race == "show" else "race"
		var res := {
			"schemaVersion": schema_version,
			"id": id,
			"name": name,
			"description": description,
			"builtIn": built_in,
			"createdAt": created_at,
			"trackStyleId": track_style_id,
			"customTrack": custom_track.to_dict(),
			"carCount": car_count,
			"startMode": synced_start,
			"fleetId": fleet_id,
			"customFleetSlots": [],
			"simSpeed": sim_speed,
			"sirenMode": siren_mode,
			"emergencyLightsEnabled": emergency_lights_enabled,
			"cameraMode": camera_mode,
			"customCamera": custom_camera.to_dict(),
			"lightingMode": lighting_mode,
			"physics": physics.to_dict(),
			"lockedSeed": locked_seed,
			"autoVariety": auto_variety,
			"soundPack": sound_pack,
			"tags": tags,
			"locationId": resolved_loc,
			"raceTypeId": resolved_race,
			"finishTypeId": resolved_finish,
			"ruleConfig": rule_config.duplicate(true),
			"finishConfig": finish_config.duplicate(true),
			"runMode": resolved_race,
			"finishMode": resolved_finish
		}
		for slot in custom_fleet_slots:
			res["customFleetSlots"].append(slot.to_dict())
		for k in extra_fields.keys():
			if not res.has(k):
				res[k] = extra_fields[k]
		return res


class RemoteCommandData extends RefCounted:
	var id: String = ""
	var type: String = ""
	var payload: Dictionary = {}

	func from_dict(d: Dictionary) -> RemoteCommandData:
		id = d.get("id", id)
		type = d.get("type", type)
		payload = d.get("payload", d)
		return self

	func to_dict() -> Dictionary:
		var res := payload.duplicate()
		res["id"] = id
		res["type"] = type
		return res


class RemoteRoomStateData extends RefCounted:
	var room_code: String = ""
	var active_preset_name: String = ""
	var active_preset_id: String = ""
	var location_id: String = "over-sea"
	var race_type_id: String = "race"
	var finish_type_id: String = "water-splash"
	var fleet_id: String = "rainbow"
	var camera_mode: String = "tv"
	var siren_mode: String = "smart"
	var emergency_lights_enabled: bool = true
	var lighting_mode: String = "day"
	var sim_speed: float = 0.78
	var auto_variety: bool = false
	var sound_pack: String = "plastic-toy"
	var graphics_quality: String = "auto"
	var is_paused: bool = false
	var updated_at: float = 0.0

	func from_dict(d: Dictionary) -> RemoteRoomStateData:
		room_code = d.get("roomCode", d.get("room_code", room_code))
		active_preset_name = d.get("activePresetName", d.get("active_preset_name", active_preset_name))
		active_preset_id = d.get("activePresetId", d.get("active_preset_id", active_preset_id))
		location_id = str(d.get("locationId", d.get("location_id", location_id)))
		race_type_id = str(d.get("raceTypeId", d.get("race_type_id", race_type_id)))
		finish_type_id = str(d.get("finishTypeId", d.get("finish_type_id", finish_type_id)))
		fleet_id = d.get("fleetId", d.get("fleet_id", fleet_id))
		camera_mode = d.get("cameraMode", d.get("camera_mode", camera_mode))
		siren_mode = d.get("sirenMode", d.get("siren_mode", siren_mode))
		emergency_lights_enabled = d.get("emergencyLightsEnabled", d.get("emergency_lights_enabled", emergency_lights_enabled))
		lighting_mode = d.get("lightingMode", d.get("lighting_mode", lighting_mode))
		sim_speed = d.get("simSpeed", d.get("sim_speed", sim_speed))
		auto_variety = d.get("autoVariety", d.get("auto_variety", auto_variety))
		sound_pack = str(d.get("soundPack", d.get("sound_pack", sound_pack)))
		graphics_quality = str(d.get("graphicsQuality", d.get("graphics_quality", graphics_quality)))
		is_paused = d.get("isPaused", d.get("is_paused", is_paused))
		updated_at = d.get("updatedAt", d.get("updated_at", updated_at))
		return self

	func to_dict() -> Dictionary:
		return {
			"roomCode": room_code,
			"activePresetName": active_preset_name,
			"activePresetId": active_preset_id,
			"locationId": location_id,
			"raceTypeId": race_type_id,
			"finishTypeId": finish_type_id,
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
			"updatedAt": updated_at
		}

class_name SimTypes extends RefCounted

class CarCustomizationData extends RefCounted:
	var name: String = "Twin Mill"
	var chassis: String = "twin-mill"
	var paint_hex: String = "#E87A3E"
	var accent_hex: String = "#35AEE0"
	var livery: String = "clean"
	var wheels: String = "chrome-5spoke"
	var wheel_size: String = "stock"
	var emergency_gear: String = "none"
	var lightbar: String = "none"
	var siren_kind: String = "none"

	func apply_emergency_gear(gear_id: String) -> void:
		var cat := SceneCatalogLoader.load_catalog()
		var meta := cat.get_emergency_gear(gear_id) if cat != null else null
		if meta != null:
			emergency_gear = meta.id
			lightbar = meta.lightbar
			siren_kind = meta.siren_kind
		else:
			emergency_gear = "none"
			lightbar = "none"
			siren_kind = "none"

	func from_dict(d: Dictionary) -> CarCustomizationData:
		name = str(d.get("name", name))
		chassis = str(d.get("chassis", chassis))
		paint_hex = str(d.get("paintHex", d.get("paint_hex", paint_hex)))
		accent_hex = str(d.get("accentHex", d.get("accent_hex", accent_hex)))
		livery = str(d.get("livery", livery))
		wheels = str(d.get("wheels", wheels))
		var raw_ws := str(d.get("wheelSize", d.get("wheel_size", wheel_size))).strip_edges().to_lower()
		wheel_size = raw_ws if not raw_ws.is_empty() else "stock"
		if d.has("emergencyGear") or d.has("emergency_gear"):
			apply_emergency_gear(str(d.get("emergencyGear", d.get("emergency_gear", "none"))))
		elif d.has("lightbar") or d.has("sirenKind") or d.has("siren_kind"):
			var lb := str(d.get("lightbar", "none"))
			var sr := str(d.get("sirenKind", d.get("siren_kind", "none")))
			if lb == "police-rb" or sr == "police":
				apply_emergency_gear("police")
			elif lb == "fire-red" or sr == "fire":
				apply_emergency_gear("fire")
			elif lb == "ambulance-rbw" or sr == "ambulance":
				apply_emergency_gear("ambulance")
			elif lb == "amber-hazard":
				apply_emergency_gear("hazard")
			else:
				apply_emergency_gear("none")
		else:
			apply_emergency_gear(emergency_gear)
		return self

	func to_dict() -> Dictionary:
		var res := {
			"name": name,
			"chassis": chassis,
			"paintHex": paint_hex,
			"accentHex": accent_hex,
			"livery": livery,
			"wheels": wheels,
			"emergencyGear": emergency_gear,
			"lightbar": lightbar,
			"sirenKind": siren_kind,
		}
		if not wheel_size.is_empty() and wheel_size != "stock":
			res["wheelSize"] = wheel_size
		return res


class CarPhysicsSpecData extends RefCounted:
	var mass: float = 1200.0
	var rolling_coeff: float = 0.02
	var drag_coeff: float = 0.3
	var downforce_coeff: float = 1.0
	var lateral_grip: float = 1.0

	func from_dict(d: Dictionary) -> CarPhysicsSpecData:
		mass = d.get("mass", mass)
		rolling_coeff = d.get("rollingCoeff", d.get("rolling_coeff", rolling_coeff))
		drag_coeff = d.get("dragCoeff", d.get("drag_coeff", drag_coeff))
		downforce_coeff = d.get("downforceCoeff", d.get("downforce_coeff", downforce_coeff))
		lateral_grip = d.get("lateralGrip", d.get("lateral_grip", lateral_grip))
		return self

	func to_dict() -> Dictionary:
		return {
			"mass": mass,
			"rollingCoeff": rolling_coeff,
			"dragCoeff": drag_coeff,
			"downforceCoeff": downforce_coeff,
			"lateralGrip": lateral_grip
		}


class TrackSampleData extends RefCounted:
	var s: float = 0.0
	var pos: Vector3 = Vector3.ZERO
	var tangent: Vector3 = Vector3.FORWARD
	var normal: Vector3 = Vector3.UP
	var right: Vector3 = Vector3.RIGHT
	var curvature_normal: float = 0.0
	var curvature_lateral: float = 0.0
	var bank_angle: float = 0.0
	var half_width: float = 3.5
	var width_offset: float = 0.0
	var is_gap: bool = false
	var is_loop: bool = false
	## Physics-only invisible momentum floor speed (m/s) before loops, jumps, and finale approaches (0 = disabled).
	var stunt_floor_speed: float = 0.0
	## Smoothed 0..1 danger-zone force-wall visibility intensity per side rail.
	var left_guard_intensity: float = 0.0
	var right_guard_intensity: float = 0.0
	var segment_index: int = 0

	func from_dict(d: Dictionary) -> TrackSampleData:
		s = d.get("s", s)
		if d.has("pos") and d["pos"] is Vector3: pos = d["pos"]
		elif d.has("pos") and d["pos"] is Dictionary: pos = Vector3(d["pos"].get("x",0), d["pos"].get("y",0), d["pos"].get("z",0))
		if d.has("tangent") and d["tangent"] is Vector3: tangent = d["tangent"]
		elif d.has("tangent") and d["tangent"] is Dictionary: tangent = Vector3(d["tangent"].get("x",0), d["tangent"].get("y",0), d["tangent"].get("z",0))
		if d.has("normal") and d["normal"] is Vector3: normal = d["normal"]
		elif d.has("normal") and d["normal"] is Dictionary: normal = Vector3(d["normal"].get("x",0), d["normal"].get("y",0), d["normal"].get("z",0))
		if d.has("right") and d["right"] is Vector3: right = d["right"]
		elif d.has("right") and d["right"] is Dictionary: right = Vector3(d["right"].get("x",0), d["right"].get("y",0), d["right"].get("z",0))
		curvature_normal = d.get("curvatureNormal", d.get("curvature_normal", curvature_normal))
		curvature_lateral = d.get("curvatureLateral", d.get("curvature_lateral", curvature_lateral))
		bank_angle = d.get("bankAngle", d.get("bank_angle", bank_angle))
		half_width = d.get("halfWidth", d.get("half_width", half_width))
		width_offset = float(d.get("widthOffset", d.get("width_offset", width_offset)))
		is_gap = d.get("isGap", d.get("is_gap", is_gap))
		is_loop = d.get("isLoop", d.get("is_loop", is_loop))
		stunt_floor_speed = float(d.get("stuntFloorSpeed", d.get("stunt_floor_speed", stunt_floor_speed)))
		segment_index = d.get("segmentIndex", d.get("segment_index", segment_index))
		return self

	func to_dict() -> Dictionary:
		return {
			"s": s,
			"pos": {"x": pos.x, "y": pos.y, "z": pos.z},
			"tangent": {"x": tangent.x, "y": tangent.y, "z": tangent.z},
			"normal": {"x": normal.x, "y": normal.y, "z": normal.z},
			"right": {"x": right.x, "y": right.y, "z": right.z},
			"curvatureNormal": curvature_normal,
			"curvatureLateral": curvature_lateral,
			"bankAngle": bank_angle,
			"halfWidth": half_width,
			"widthOffset": width_offset,
			"isGap": is_gap,
			"isLoop": is_loop,
			"stuntFloorSpeed": stunt_floor_speed,
			"segmentIndex": segment_index
		}


class TrackHazardData extends RefCounted:
	## Hazard kind ID (e.g. "open_edge").
	var kind: String = "open_edge"
	var s_start: float = 0.0
	var s_end: float = 0.0
	## Flat deck coordinates (same space as width_offset +/- half_width).
	var lat_left: float = -0.5
	var lat_right: float = 0.5
	## Side sign for edge hazards (-1 = left, +1 = right, 0 = center/symmetric).
	var side: int = 0
	var severity: float = 0.7
	var edge_seed: int = 0
	## Deterministic phase offset for animated/kinetic hazards.
	var phase: float = 0.0

	func is_cutout() -> bool:
		return kind == "open_edge"

	func get_broken_side_bit() -> int:
		if kind != "open_edge":
			return 0
		if side < 0:
			return 1
		if side > 0:
			return 2
		return 0

	func from_dict(d: Dictionary) -> TrackHazardData:
		kind = str(d.get("kind", kind))
		s_start = float(d.get("sStart", d.get("s_start", s_start)))
		s_end = float(d.get("sEnd", d.get("s_end", s_end)))
		lat_left = float(d.get("latLeft", d.get("lat_left", lat_left)))
		lat_right = float(d.get("latRight", d.get("lat_right", lat_right)))
		side = int(d.get("side", side))
		severity = float(d.get("severity", severity))
		edge_seed = int(d.get("edgeSeed", d.get("edge_seed", edge_seed)))
		phase = float(d.get("phase", phase))
		return self

	func to_dict() -> Dictionary:
		return {
			"kind": kind,
			"sStart": s_start,
			"sEnd": s_end,
			"latLeft": lat_left,
			"latRight": lat_right,
			"side": side,
			"severity": severity,
			"edgeSeed": edge_seed,
			"phase": phase,
		}


class LoopPlacementData extends RefCounted:
	var s_start: float = 0.0
	var s_end: float = 0.0
	var center: Vector3 = Vector3.ZERO
	var radius: float = 5.0
	var normal_axis: Vector3 = Vector3.UP
	var tangent_entry: Vector3 = Vector3.FORWARD
	var lateral_shift: float = 0.0

	func from_dict(d: Dictionary) -> LoopPlacementData:
		s_start = d.get("sStart", d.get("s_start", s_start))
		s_end = d.get("sEnd", d.get("s_end", s_end))
		if d.has("center") and d["center"] is Vector3: center = d["center"]
		elif d.has("center") and d["center"] is Dictionary: center = Vector3(d["center"].get("x",0), d["center"].get("y",0), d["center"].get("z",0))
		radius = d.get("radius", radius)
		if d.has("normalAxis") and d["normalAxis"] is Vector3: normal_axis = d["normalAxis"]
		elif d.has("normalAxis") and d["normalAxis"] is Dictionary: normal_axis = Vector3(d["normalAxis"].get("x",0), d["normalAxis"].get("y",0), d["normalAxis"].get("z",0))
		if d.has("tangentEntry") and d["tangentEntry"] is Vector3: tangent_entry = d["tangentEntry"]
		elif d.has("tangentEntry") and d["tangentEntry"] is Dictionary: tangent_entry = Vector3(d["tangentEntry"].get("x",0), d["tangentEntry"].get("y",0), d["tangentEntry"].get("z",0))
		lateral_shift = d.get("lateralShift", d.get("lateral_shift", lateral_shift))
		return self

	func to_dict() -> Dictionary:
		return {
			"sStart": s_start,
			"sEnd": s_end,
			"center": {"x": center.x, "y": center.y, "z": center.z},
			"radius": radius,
			"normalAxis": {"x": normal_axis.x, "y": normal_axis.y, "z": normal_axis.z},
			"tangentEntry": {"x": tangent_entry.x, "y": tangent_entry.y, "z": tangent_entry.z},
			"lateralShift": lateral_shift
		}


class OceanSplashZoneData extends RefCounted:
	var center: Vector3 = Vector3.ZERO
	var radius: float = 50.0
	var water_level: float = 0.0
	var entry_forward: Vector3 = Vector3.FORWARD

	func from_dict(d: Dictionary) -> OceanSplashZoneData:
		if d.has("center") and d["center"] is Vector3: center = d["center"]
		elif d.has("center") and d["center"] is Dictionary: center = Vector3(d["center"].get("x",0), d["center"].get("y",0), d["center"].get("z",0))
		radius = d.get("radius", radius)
		water_level = d.get("waterLevel", d.get("water_level", water_level))
		if d.has("entryForward") and d["entryForward"] is Vector3: entry_forward = d["entryForward"]
		elif d.has("entryForward") and d["entryForward"] is Dictionary: entry_forward = Vector3(d["entryForward"].get("x",0), d["entryForward"].get("y",0), d["entryForward"].get("z",0))
		return self

	func to_dict() -> Dictionary:
		return {
			"center": {"x": center.x, "y": center.y, "z": center.z},
			"radius": radius,
			"waterLevel": water_level,
			"entryForward": {"x": entry_forward.x, "y": entry_forward.y, "z": entry_forward.z}
		}


class TrackChunkSliceData extends RefCounted:
	var id: int = 0
	var s_start: float = 0.0
	var s_end: float = 0.0
	var sample_start_index: int = 0
	var sample_end_index: int = 0
	var loop_start_index: int = 0
	var loop_end_index: int = 0

	func from_dict(d: Dictionary) -> TrackChunkSliceData:
		id = d.get("id", id)
		s_start = d.get("sStart", d.get("s_start", s_start))
		s_end = d.get("sEnd", d.get("s_end", s_end))
		sample_start_index = d.get("sampleStartIndex", d.get("sample_start_index", sample_start_index))
		sample_end_index = d.get("sampleEndIndex", d.get("sample_end_index", sample_end_index))
		loop_start_index = d.get("loopStartIndex", d.get("loop_start_index", loop_start_index))
		loop_end_index = d.get("loopEndIndex", d.get("loop_end_index", loop_end_index))
		return self

	func to_dict() -> Dictionary:
		return {
			"id": id,
			"sStart": s_start,
			"sEnd": s_end,
			"sampleStartIndex": sample_start_index,
			"sampleEndIndex": sample_end_index,
			"loopStartIndex": loop_start_index,
			"loopEndIndex": loop_end_index
		}


class TrackCourseData extends RefCounted:
	var id: String = ""
	var name: String = ""
	var subtitle: String = ""
	var difficulty: String = "Beginner"
	var par_time_sec: float = 60.0
	var total_length: float = 340.0
	var track_type_id: String = "toy-plastic"
	var track_width_meters: float = 9.8
	var track_half_width: float = 4.9
	var rail_height_meters: float = 0.36
	var ceiling_height_meters: float = 0.0
	var car_width_meters: float = 0.72
	var start_gate_s: float = 10.0
	var samples: Array[TrackSampleData] = []
	var loops: Array[LoopPlacementData] = []
	var hazards: Array[TrackHazardData] = []
	var checkpoints: Array[float] = []
	var start_elevation: float = 0.0
	var loop_count: int = 0
	var jump_count: int = 0
	var splash_zone: OceanSplashZoneData = OceanSplashZoneData.new()
	var seed: int = 12345
	var is_procedural: bool = true
	var topology: String = "sprint" # "sprint" | "circuit" | "endless"
	var is_closed_loop: bool = false
	var lap_length: float = 0.0
	var finale_spur: TrackCourseData = null
	var spur_branch_s: float = -1.0
	var spur_exit_side: float = 0.0
	var finale_pad: Variant = null # LocationBlueprint.FinalePadSlot
	var floor_y: float = 0.0
	var out_of_bounds_y: float = -2.0
	var location_id: String = "over-sea"
	var finale_arch_inset: float = 3.6

	func is_endless() -> bool:
		return topology == "endless"

	func from_dict(d: Dictionary) -> TrackCourseData:
		id = d.get("id", id)
		name = d.get("name", name)
		subtitle = d.get("subtitle", subtitle)
		difficulty = d.get("difficulty", difficulty)
		par_time_sec = d.get("parTimeSec", d.get("par_time_sec", par_time_sec))
		total_length = d.get("totalLength", d.get("total_length", total_length))
		track_type_id = str(d.get("trackTypeId", d.get("track_type_id", track_type_id)))
		track_width_meters = float(d.get("trackWidthMeters", d.get("track_width_meters", track_width_meters)))
		track_half_width = float(d.get("trackHalfWidth", d.get("track_half_width", track_width_meters * 0.5)))
		rail_height_meters = float(d.get("railHeightMeters", d.get("rail_height_meters", rail_height_meters)))
		ceiling_height_meters = float(d.get("ceilingHeightMeters", d.get("ceiling_height_meters", ceiling_height_meters)))
		car_width_meters = float(d.get("carWidthMeters", d.get("car_width_meters", car_width_meters)))
		start_gate_s = d.get("startGateS", d.get("start_gate_s", start_gate_s))
		
		samples.clear()
		for smp in d.get("samples", []):
			if smp is Dictionary: samples.append(TrackSampleData.new().from_dict(smp))
		loops.clear()
		for l in d.get("loops", []):
			if l is Dictionary: loops.append(LoopPlacementData.new().from_dict(l))
		hazards.clear()
		for h in d.get("hazards", []):
			if h is Dictionary: hazards.append(TrackHazardData.new().from_dict(h))
			
		checkpoints.clear()
		for cp in d.get("checkpoints", []):
			checkpoints.append(float(cp))
			
		start_elevation = d.get("startElevation", d.get("start_elevation", start_elevation))
		loop_count = d.get("loopCount", d.get("loop_count", loop_count))
		jump_count = d.get("jumpCount", d.get("jump_count", jump_count))
		
		if d.has("splashZone"): splash_zone = OceanSplashZoneData.new().from_dict(d["splashZone"])
		elif d.has("splash_zone"): splash_zone = OceanSplashZoneData.new().from_dict(d["splash_zone"])
		
		seed = d.get("seed", seed)
		is_procedural = d.get("isProcedural", d.get("is_procedural", is_procedural))
		topology = str(d.get("topology", topology))
		is_closed_loop = bool(d.get("isClosedLoop", d.get("is_closed_loop", is_closed_loop)))
		lap_length = float(d.get("lapLength", d.get("lap_length", lap_length)))
		spur_branch_s = float(d.get("spurBranchS", d.get("spur_branch_s", spur_branch_s)))
		spur_exit_side = float(d.get("spurExitSide", d.get("spur_exit_side", spur_exit_side)))
		floor_y = float(d.get("floorY", d.get("floor_y", floor_y)))
		out_of_bounds_y = float(d.get("outOfBoundsY", d.get("out_of_bounds_y", out_of_bounds_y)))
		location_id = str(d.get("locationId", d.get("location_id", location_id)))
		return self

	func to_dict() -> Dictionary:
		var s_arr = []
		for smp in samples: s_arr.append(smp.to_dict())
		var l_arr = []
		for l in loops: l_arr.append(l.to_dict())
		var h_arr = []
		for h in hazards: h_arr.append(h.to_dict())
		return {
			"id": id,
			"name": name,
			"subtitle": subtitle,
			"difficulty": difficulty,
			"parTimeSec": par_time_sec,
			"totalLength": total_length,
			"trackTypeId": track_type_id,
			"trackWidthMeters": track_width_meters,
			"trackHalfWidth": track_half_width,
			"railHeightMeters": rail_height_meters,
			"ceilingHeightMeters": ceiling_height_meters,
			"carWidthMeters": car_width_meters,
			"startGateS": start_gate_s,
			"samples": s_arr,
			"loops": l_arr,
			"hazards": h_arr,
			"checkpoints": checkpoints,
			"startElevation": start_elevation,
			"loopCount": loop_count,
			"jumpCount": jump_count,
			"splashZone": splash_zone.to_dict(),
			"seed": seed,
			"isProcedural": is_procedural,
			"topology": topology,
			"isClosedLoop": is_closed_loop,
			"lapLength": lap_length,
			"spurBranchS": spur_branch_s,
			"spurExitSide": spur_exit_side,
			"floorY": floor_y,
			"outOfBoundsY": out_of_bounds_y,
			"locationId": location_id
		}


class ControlInputData extends RefCounted:
	var steer: float = 0.0
	var tuck: bool = false
	var brake: bool = false
	var throttle: float = 0.0
	var air_pitch: float = 0.0
	var drive_mode: String = "auto"

	func reset_inputs() -> void:
		steer = 0.0
		tuck = false
		brake = false
		throttle = 0.0
		air_pitch = 0.0

	func from_dict(d: Dictionary) -> ControlInputData:
		steer = d.get("steer", steer)
		tuck = d.get("tuck", tuck)
		brake = d.get("brake", brake)
		throttle = d.get("throttle", throttle)
		air_pitch = d.get("airPitch", d.get("air_pitch", air_pitch))
		drive_mode = str(d.get("driveMode", d.get("drive_mode", drive_mode)))
		return self

	func to_dict() -> Dictionary:
		return {
			"steer": steer,
			"tuck": tuck,
			"brake": brake,
			"throttle": throttle,
			"airPitch": air_pitch,
			"driveMode": drive_mode,
		}



class RacerStateData extends RefCounted:
	var id: String = ""
	var name: String = ""
	var is_player: bool = false
	var customization: CarCustomizationData = CarCustomizationData.new()
	var spec: CarPhysicsSpecData = CarPhysicsSpecData.new()
	var s: float = 0.0
	var lateral: float = 0.0
	var speed: float = 0.0
	var finished: bool = false
	var finish_time: float = 0.0

	func from_dict(d: Dictionary) -> RacerStateData:
		id = d.get("id", id)
		name = d.get("name", name)
		is_player = d.get("isPlayer", d.get("is_player", is_player))
		if d.has("customization"): customization.from_dict(d["customization"])
		if d.has("spec"): spec.from_dict(d["spec"])
		s = d.get("s", s)
		lateral = d.get("lateral", lateral)
		speed = d.get("speed", speed)
		finished = d.get("finished", finished)
		finish_time = d.get("finishTime", d.get("finish_time", finish_time))
		return self

	func to_dict() -> Dictionary:
		return {
			"id": id,
			"name": name,
			"isPlayer": is_player,
			"customization": customization.to_dict(),
			"spec": spec.to_dict(),
			"s": s,
			"lateral": lateral,
			"speed": speed,
			"finished": finished,
			"finishTime": finish_time
		}


class RaceSnapshotData extends RefCounted:
	var course_id: String = ""
	var course_name: String = ""
	var player_rank: int = 1
	var total_racers: int = 6
	var player_finish_time: float = 0.0
	var personal_best_time = null
	var is_new_best: bool = false
	var top_speed_kmh: float = 0.0
	var peak_g_force: float = 0.0
	var scoring_mode: String = "race-order"
	var standings: Array[Dictionary] = []

	func from_dict(d: Dictionary) -> RaceSnapshotData:
		course_id = d.get("courseId", d.get("course_id", course_id))
		course_name = d.get("courseName", d.get("course_name", course_name))
		player_rank = d.get("playerRank", d.get("player_rank", player_rank))
		total_racers = d.get("totalRacers", d.get("total_racers", total_racers))
		player_finish_time = d.get("playerFinishTime", d.get("player_finish_time", player_finish_time))
		personal_best_time = d.get("personalBestTime", d.get("personal_best_time", personal_best_time))
		is_new_best = d.get("isNewBest", d.get("is_new_best", is_new_best))
		top_speed_kmh = d.get("topSpeedKmh", d.get("top_speed_kmh", top_speed_kmh))
		peak_g_force = d.get("peakGForce", d.get("peak_g_force", peak_g_force))
		scoring_mode = str(d.get("scoringMode", d.get("scoring_mode", scoring_mode)))
		standings.clear()
		for st in d.get("standings", []):
			if st is Dictionary: standings.append(st.duplicate())
		return self

	func to_dict() -> Dictionary:
		return {
			"courseId": course_id,
			"courseName": course_name,
			"playerRank": player_rank,
			"totalRacers": total_racers,
			"playerFinishTime": player_finish_time,
			"personalBestTime": personal_best_time,
			"isNewBest": is_new_best,
			"topSpeedKmh": top_speed_kmh,
			"peakGForce": peak_g_force,
			"scoringMode": scoring_mode,
			"standings": standings
		}

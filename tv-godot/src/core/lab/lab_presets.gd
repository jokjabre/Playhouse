class_name LabPresets extends RefCounted
## Pure RefCounted catalog of lightweight Lab fixtures, vehicle rosters,
## World knob descriptors (derived from SceneCatalogLoader), and CLI/Web URL parsers.

const DEFAULT_FIXTURE_ID: String = "scene-default"

const TRACK_SOURCE_OPTIONS: Array[String] = ["scene", "seeded", "straight", "hills", "loops", "twisty"]
const TRACK_SOURCE_LABELS: Array[String] = ["Scene Track", "Seeded", "Straight", "Hills", "Loops", "Twisty"]

const ROSTER_OPTIONS: Array[String] = [
	"scene",
	"mixed-4",
	"mixed-roles-8",
	"pursuit-1v1",
	"heavy-vs-light",
	"supercars-4",
]

const ROSTER_LABELS: Array[String] = [
	"Scene Fleet",
	"Mixed Pack (4 cars)",
	"Mixed Roles (8 cars)",
	"Pursuit 1v1",
	"Heavy vs Light (2)",
	"Supercars (4 cars)",
]

const OOB_OPTIONS: Array[String] = ["inherit", "respawn", "eliminate"]
const OOB_LABELS: Array[String] = ["Scene Default", "Always Respawn", "Eliminate on Drop"]


static func list_fixtures() -> Array[Dictionary]:
	return [
		{
			"id": "scene-default",
			"title": "Full Game Scene",
			"description": "Zero overrides — exact production SceneData, course, fleet, rules, and cameras.",
			"overrides": {},
			"wheel3d": {},
		},
		{
			"id": "pursuit-1v1",
			"title": "1v1 Pursuit",
			"description": "One police interceptor vs one evader on real pursuit rules.",
			"event_id": "pursuit",
			"overrides": {
				"roster_preset": "pursuit-1v1",
				"closed_loop_override": 1,
				"start_speed": 16.0,
				"oob_mode": "respawn",
			},
			"wheel3d": {},
		},
		{
			"id": "loop-torture",
			"title": "Loop Torture",
			"description": "Synthetic loop test track with 4 mixed vehicles.",
			"overrides": {
				"track_source": "loops",
				"roster_preset": "mixed-4",
				"closed_loop_override": 1,
				"start_speed": 18.0,
			},
			"wheel3d": {},
		},
		{
			"id": "twisty-roles",
			"title": "Twisty Personalities",
			"description": "Synthetic twisty track with 8 distinct driving personalities.",
			"overrides": {
				"track_source": "twisty",
				"roster_preset": "mixed-roles-8",
				"closed_loop_override": 1,
				"start_speed": 16.0,
			},
			"wheel3d": {},
		},
		{
			"id": "heavy-vs-light",
			"title": "Heavy vs Light",
			"description": "Monster truck vs lightweight supercar over rolling hills.",
			"overrides": {
				"track_source": "hills",
				"roster_preset": "heavy-vs-light",
				"closed_loop_override": 1,
				"start_speed": 16.0,
			},
			"wheel3d": {},
		},
		{
			"id": "bedroom-bounce",
			"title": "Kids Bedroom Sandbox",
			"description": "Real Kids Bedroom stage with hard-floor bounces and respawn enabled.",
			"stage_id": "kids-bedroom",
			"overrides": {
				"oob_mode": "respawn",
			},
			"wheel3d": {},
		},
		{
			"id": "backyard-bounce",
			"title": "Backyard Sandbox",
			"description": "Real Backyard stage with hard-floor bounces and respawn enabled.",
			"stage_id": "backyard",
			"overrides": {
				"oob_mode": "respawn",
			},
			"wheel3d": {},
		},
	]


static func normalize_fixture_id(raw_id: String) -> String:
	var clean := raw_id.strip_edges().to_lower()
	match clean:
		"", "physics_v2":
			return DEFAULT_FIXTURE_ID
		"pursuit_1v1":
			return "pursuit-1v1"
		_:
			return clean


static func get_fixture(raw_id: String) -> Dictionary:
	var target_id := normalize_fixture_id(raw_id)
	for entry in list_fixtures():
		if str(entry.get("id", "")) == target_id:
			return entry
	return list_fixtures()[0]


static func build_roster(roster_preset: String) -> Array[SimTypes.CarCustomizationData]:
	match roster_preset.strip_edges().to_lower():
		"pursuit-1v1":
			return [
				_make_car("Evader GT", "twin-mill", "#FF5733", "#FFD166", "racing-stripes", "none"),
				_make_car("Interceptor", "police-cruiser", "#141A24", "#FFFFFF", "clean", "police"),
			]
		"heavy-vs-light":
			return [
				_make_car("Apex Proto", "apex-proto", "#00D2FF", "#111827", "racing-stripes", "none"),
				_make_car("Monster", "monster-truck", "#FF2E63", "#FFE066", "clean", "none"),
			]
		"mixed-roles-8":
			return [
				_make_car("Apex GT", "apex-proto", "#00C8FF", "#FFFFFF", "racing-stripes", "none"),
				_make_car("DriftX", "twin-mill", "#EC4899", "#FDE047", "racing-stripes", "none"),
				_make_car("Phoenix", "phoenix-71", "#EF4444", "#111827", "racing-stripes", "none"),
				_make_car("Baja Wall", "baja-gt", "#3B82F6", "#FFFFFF", "clean", "none"),
				_make_car("Crusher", "monster-truck", "#A855F7", "#FDE047", "clean", "none"),
				_make_car("Apollo", "apollo-gt", "#10B981", "#111827", "clean", "none"),
				_make_car("Saba V12", "saba-v12", "#F59E0B", "#1F2937", "clean", "none"),
				_make_car("SRT", "challenger-srt", "#14B8A6", "#FFFFFF", "racing-stripes", "none"),
			]
		"supercars-4":
			return [
				_make_car("Apex", "apex-proto", "#00C8FF", "#FFFFFF", "racing-stripes", "none"),
				_make_car("Twin Mill", "twin-mill", "#FF5733", "#FFD166", "racing-stripes", "none"),
				_make_car("Apollo", "apollo-gt", "#10B981", "#111827", "clean", "none"),
				_make_car("Saba", "saba-v12", "#F59E0B", "#1F2937", "clean", "none"),
			]
		_:
			return [
				_make_car("Apex Proto", "apex-proto", "#00C8FF", "#FFFFFF", "racing-stripes", "none"),
				_make_car("Interceptor", "police-cruiser", "#141A24", "#FFFFFF", "clean", "police"),
				_make_car("Twin Mill", "twin-mill", "#FF5733", "#FFD166", "racing-stripes", "none"),
				_make_car("Monster", "monster-truck", "#A855F7", "#FDE047", "clean", "none"),
			]


static func _make_car(
	car_name: String,
	chassis: String,
	paint: String,
	accent: String,
	livery: String,
	emergency: String
) -> SimTypes.CarCustomizationData:
	var c := SimTypes.CarCustomizationData.new()
	c.name = car_name
	c.chassis = chassis
	c.paint_hex = paint
	c.accent_hex = accent
	c.livery = livery
	if emergency != "none":
		c.apply_emergency_gear(emergency)
	return c


static func describe_world_knobs(
	catalog: SceneCatalogLoader.SceneCatalogData,
	builtin_scenes: Array
) -> Array[Dictionary]:
	var scene_ids: Array[String] = []
	var scene_labels: Array[String] = []
	for sc in builtin_scenes:
		if sc == null or sc.id.is_empty():
			continue
		scene_ids.append(sc.id)
		scene_labels.append(sc.name if not sc.name.is_empty() else sc.id)

	var stage_ids: Array[String] = []
	var stage_labels: Array[String] = []
	var style_ids: Array[String] = []
	var style_labels: Array[String] = []
	var type_ids: Array[String] = []
	var type_labels: Array[String] = []
	var event_ids: Array[String] = []
	var event_labels: Array[String] = []
	var finale_ids: Array[String] = []
	var finale_labels: Array[String] = []

	if catalog != null:
		for st in catalog.stages:
			stage_ids.append(st.id)
			stage_labels.append(st.name if not st.name.is_empty() else st.id)
		for ts in catalog.track_styles:
			style_ids.append(ts.id)
			style_labels.append(ts.name if not ts.name.is_empty() else ts.id)
		for tt in catalog.track_types:
			type_ids.append(tt.id)
			type_labels.append(tt.name if not tt.name.is_empty() else tt.id)
		for ev in catalog.events:
			event_ids.append(ev.id)
			event_labels.append(ev.name if not ev.name.is_empty() else ev.id)
		for fn in catalog.finales:
			finale_ids.append(fn.id)
			finale_labels.append(fn.name if not fn.name.is_empty() else fn.id)

	var knobs: Array[Dictionary] = []
	if not scene_ids.is_empty():
		knobs.append({"key": "base_scene", "label": "Scene", "group": "World", "kind": "enum", "default": scene_ids[0], "options": scene_ids, "option_labels": scene_labels, "mode": "rebuild"})
	if not stage_ids.is_empty():
		knobs.append({"key": "stage_id", "label": "Stage", "group": "World", "kind": "enum", "default": stage_ids[0], "options": stage_ids, "option_labels": stage_labels, "mode": "rebuild"})
	if not event_ids.is_empty():
		knobs.append({"key": "event_id", "label": "Event", "group": "World", "kind": "enum", "default": event_ids[0], "options": event_ids, "option_labels": event_labels, "mode": "rebuild"})
	if not style_ids.is_empty():
		knobs.append({"key": "track_style_id", "label": "Style", "group": "World", "kind": "enum", "default": style_ids[0], "options": style_ids, "option_labels": style_labels, "mode": "rebuild"})
	if not type_ids.is_empty():
		knobs.append({"key": "track_type_id", "label": "Track Type", "group": "World", "kind": "enum", "default": type_ids[0], "options": type_ids, "option_labels": type_labels, "mode": "rebuild"})
	if not finale_ids.is_empty():
		knobs.append({"key": "finale_id", "label": "Finale", "group": "World", "kind": "enum", "default": finale_ids[0], "options": finale_ids, "option_labels": finale_labels, "mode": "rebuild"})

	knobs.append({"key": "lighting_mode", "label": "Lighting", "group": "World", "kind": "enum", "default": "day", "options": ["day", "sunset", "night"], "option_labels": ["Day", "Sunset", "Night"], "mode": "live"})
	knobs.append({"key": "respawn_style", "label": "Respawn FX", "group": "World", "kind": "enum", "default": DomainTypes.DEFAULT_RESPAWN_STYLE, "options": ["drone", "hex-beam"], "option_labels": ["Rescue Drone", "Hex Beam"], "mode": "live"})

	knobs.append({"key": "track_source", "label": "Track Src", "group": "World", "kind": "enum", "default": "scene", "options": TRACK_SOURCE_OPTIONS, "option_labels": TRACK_SOURCE_LABELS, "mode": "rebuild"})
	knobs.append({"key": "closed_loop_override", "label": "Loop Mode", "group": "World", "kind": "enum", "default": "-1", "options": ["-1", "0", "1"], "option_labels": ["Scene Default", "Sprint (Open)", "Endless (Loop)"], "mode": "rebuild"})
	knobs.append({"key": "track_width", "label": "Width (0=auto)", "group": "World", "kind": "float", "default": 0.0, "min": 0.0, "max": 14.0, "step": 0.5, "mode": "rebuild"})
	knobs.append({"key": "length_m", "label": "Length (0=auto)", "group": "World", "kind": "float", "default": 0.0, "min": 0.0, "max": 1200.0, "step": 40.0, "mode": "rebuild"})
	knobs.append({"key": "roster_preset", "label": "Roster", "group": "World", "kind": "enum", "default": "scene", "options": ROSTER_OPTIONS, "option_labels": ROSTER_LABELS, "mode": "rebuild"})
	knobs.append({"key": "start_speed", "label": "Start Spd (-1=auto)", "group": "World", "kind": "float", "default": -1.0, "min": -1.0, "max": 30.0, "step": 1.0, "mode": "rebuild"})
	knobs.append({"key": "oob_mode", "label": "Out of Bounds", "group": "World", "kind": "enum", "default": "inherit", "options": OOB_OPTIONS, "option_labels": OOB_LABELS, "mode": "rebuild"})
	knobs.append({"key": "hazards_override", "label": "Hazards", "group": "World", "kind": "enum", "default": "-1", "options": ["-1", "0", "1"], "option_labels": ["Scene Default", "Off", "On (Synthetic)"], "mode": "rebuild"})
	return knobs


static func should_boot_lab_mode() -> bool:
	var req := parse_launch_request()
	return bool(req.get("enabled", false))


static func parse_launch_request() -> Dictionary:
	var req := {
		"enabled": false,
		"fixture": DEFAULT_FIXTURE_ID,
		"scene": "",
		"stage": "",
		"track": "",
		"seed": 42,
		"cam": "",
		"params": {},
	}
	parse_cmdline_args(OS.get_cmdline_user_args(), req)
	if OS.has_feature("web"):
		var raw_search: Variant = JavaScriptBridge.eval("window.location.search", true)
		var search_str: String = str(raw_search) if raw_search != null else ""
		parse_query_string(search_str, req)
	return req


static func parse_cmdline_args(args: PackedStringArray, req: Dictionary) -> void:
	var params_dict: Dictionary = req.get("params", {}) as Dictionary
	req["params"] = params_dict
	var i: int = 0
	while i < args.size():
		var tok: String = str(args[i])
		if tok == "--lab":
			req["enabled"] = true
		elif (tok == "--fixture" or tok == "--scenario") and i + 1 < args.size():
			req["fixture"] = normalize_fixture_id(str(args[i + 1]))
			i += 1
		elif tok == "--scene" and i + 1 < args.size():
			req["scene"] = str(args[i + 1])
			i += 1
		elif tok == "--stage" and i + 1 < args.size():
			req["stage"] = str(args[i + 1])
			i += 1
		elif tok == "--track" and i + 1 < args.size():
			req["track"] = str(args[i + 1])
			i += 1
		elif tok == "--seed" and i + 1 < args.size():
			req["seed"] = int(str(args[i + 1]))
			i += 1
		elif tok == "--cam" and i + 1 < args.size():
			req["cam"] = str(args[i + 1])
			i += 1
		elif tok == "--param" and i + 1 < args.size():
			parse_param_kv(str(args[i + 1]), params_dict)
			i += 1
		i += 1


static func parse_query_string(raw: String, req: Dictionary) -> void:
	var clean := raw.strip_edges()
	if clean.begins_with("?"):
		clean = clean.substr(1)
	if clean.is_empty():
		return
	var params_dict: Dictionary = req.get("params", {}) as Dictionary
	req["params"] = params_dict
	for pair in clean.split("&", false):
		var eq := pair.find("=")
		var key := pair.substr(0, eq).to_lower() if eq >= 0 else pair.to_lower()
		var val := pair.substr(eq + 1).uri_decode() if eq >= 0 else "1"
		match key:
			"lab":
				req["enabled"] = val in ["1", "true", "yes", "on"]
			"fixture", "scenario":
				req["fixture"] = normalize_fixture_id(val)
			"scene":
				req["scene"] = val
			"stage":
				req["stage"] = val
			"track":
				req["track"] = val
			"seed":
				if val.is_valid_int():
					req["seed"] = int(val)
			"cam":
				req["cam"] = val
			"param":
				parse_param_kv(val, params_dict)


static func parse_param_kv(kv: String, out_params: Dictionary) -> void:
	var eq := kv.find("=")
	if eq <= 0:
		return
	var key := kv.substr(0, eq).strip_edges()
	var val_str := kv.substr(eq + 1).strip_edges()
	if val_str.to_lower() == "true":
		out_params[key] = true
	elif val_str.to_lower() == "false":
		out_params[key] = false
	elif val_str.is_valid_int():
		out_params[key] = int(val_str)
	elif val_str.is_valid_float():
		out_params[key] = float(val_str)
	else:
		out_params[key] = val_str

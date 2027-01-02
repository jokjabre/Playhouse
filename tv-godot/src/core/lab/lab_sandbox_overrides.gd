class_name LabSandboxOverrides extends RefCounted
## Optional per-round sandbox overrides layered onto ShowDirector.reset_round().
## Empty/default values inherit 100% of production SceneData, EnvelopeResolver,
## LocationBlueprint, EventRuleSet, FinaleController, and StartingGrid behavior.

var track_source: String = "scene" # "scene", "seeded", "straight", "hills", "loops", "twisty"
var closed_loop_override: int = -1 # -1 inherit, 0 sprint/open, 1 endless/closed
var track_width: float = 0.0 # 0.0 inherit, else 3.5..14.0
var length_m: float = 0.0 # 0.0 inherit, else 240.0..1200.0
var roster_preset: String = "scene" # "scene", "mixed-4", "mixed-roles-8", "pursuit-1v1", "heavy-vs-light", "supercars-4"
var start_speed: float = -1.0 # < 0.0 inherit, else 0.0..30.0
var oob_mode: String = "inherit" # "inherit", "respawn", "eliminate"
var hazards_override: int = -1 # -1 inherit, 0 off, 1 on (for synthetic tracks)
var disable_auto_round_advance: bool = true


func reset() -> void:
	track_source = "scene"
	closed_loop_override = -1
	track_width = 0.0
	length_m = 0.0
	roster_preset = "scene"
	start_speed = -1.0
	oob_mode = "inherit"
	hazards_override = -1
	disable_auto_round_advance = true


func clone() -> LabSandboxOverrides:
	var c := LabSandboxOverrides.new()
	c.track_source = track_source
	c.closed_loop_override = closed_loop_override
	c.track_width = track_width
	c.length_m = length_m
	c.roster_preset = roster_preset
	c.start_speed = start_speed
	c.oob_mode = oob_mode
	c.hazards_override = hazards_override
	c.disable_auto_round_advance = disable_auto_round_advance
	return c


func to_dict() -> Dictionary:
	return {
		"track_source": track_source,
		"closed_loop_override": closed_loop_override,
		"track_width": track_width,
		"length_m": length_m,
		"roster_preset": roster_preset,
		"start_speed": start_speed,
		"oob_mode": oob_mode,
		"hazards_override": hazards_override,
		"disable_auto_round_advance": disable_auto_round_advance,
	}


func from_dict(d: Dictionary) -> void:
	if d == null or d.is_empty():
		return
	if d.has("track_source"):
		track_source = str(d["track_source"]).strip_edges().to_lower()
	elif d.has("track"):
		track_source = str(d["track"]).strip_edges().to_lower()
	if track_source.is_empty():
		track_source = "scene"
	if d.has("closed_loop_override"):
		closed_loop_override = clampi(int(d["closed_loop_override"]), -1, 1)
	elif d.has("closed_loop"):
		closed_loop_override = 1 if bool(d["closed_loop"]) else 0
	if d.has("track_width"):
		var tw: float = float(d["track_width"])
		track_width = 0.0 if tw <= 0.0 else clampf(tw, 3.5, 14.0)
	if d.has("length_m"):
		var lm: float = float(d["length_m"])
		length_m = 0.0 if lm <= 0.0 else clampf(lm, 240.0, 1200.0)
	if d.has("roster_preset"):
		roster_preset = str(d["roster_preset"]).strip_edges().to_lower()
	elif d.has("roster"):
		roster_preset = str(d["roster"]).strip_edges().to_lower()
	if roster_preset.is_empty():
		roster_preset = "scene"
	if d.has("start_speed"):
		var ss: float = float(d["start_speed"])
		start_speed = -1.0 if ss < 0.0 else clampf(ss, 0.0, 30.0)
	if d.has("oob_mode"):
		var om: String = str(d["oob_mode"]).strip_edges().to_lower()
		if om in ["inherit", "respawn", "eliminate"]:
			oob_mode = om
	if d.has("hazards_override"):
		hazards_override = clampi(int(d["hazards_override"]), -1, 1)
	elif d.has("hazards"):
		hazards_override = 1 if bool(d["hazards"]) else 0
	if d.has("disable_auto_round_advance"):
		disable_auto_round_advance = bool(d["disable_auto_round_advance"])

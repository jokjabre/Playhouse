class_name FinaleTypes extends RefCounted
## Pure RefCounted types and zero-GC runtime context for the 3-tier Finale System
## (Natural, Assisted, Scripted) and Adaptive Finale Rigs.

const POST_NONE: int = 0
const POST_NATURAL: int = 1
const POST_ASSISTED: int = 2
const POST_SCRIPTED: int = 3

const TIER_NATURAL: String = "natural"
const TIER_ASSISTED: String = "assisted"
const TIER_SCRIPTED: String = "scripted"
const TIER_NONE: String = "none"

const BINDING_NATIVE: String = "native"
const BINDING_ADAPTIVE: String = "adaptive"
const BINDING_NONE: String = "none"

const ENDCAP_CHUTE: String = "chute"
const ENDCAP_RUNWAY: String = "runway"
const ENDCAP_KICKER: String = "kicker"
const ENDCAP_NONE: String = "none"

const PAD_FLOOR_LOCATION: String = "location_floor"
const PAD_FLOOR_TRACK_LIP: String = "track_lip"
const PAD_FLOOR_TRACK_LIP_SHELF: String = "track_lip_shelf"


## Declarative specification describing how the final segment of a track should be shaped
## and where the FinalePadSlot should attach to support a specific FinaleController prop.
class FinaleEndcapSpec extends RefCounted:
	var endcap_kind: String = ENDCAP_CHUTE
	var approach_length: float = 18.0
	var approach_delta_y: float = -3.2
	var approach_boost_speed: float = 18.5
	var kicker_length: float = 7.2
	var kicker_rise: float = 2.2
	var end_width_multiplier: float = 1.0
	var flare_length: float = 12.0
	var finale_lip_y: float = 3.2
	var finale_arch_inset: float = 3.6
	var show_water_markers: bool = true
	var pad_floor_mode: String = PAD_FLOOR_LOCATION
	var pad_entry_gap: float = 2.0
	var pad_width: float = 20.0
	var pad_depth: float = 20.0
	var pad_height: float = 14.0


class FinaleSlotTransform extends RefCounted:
	var slot_index: int = 0
	var landing_pos: Vector3 = Vector3.ZERO
	var forward: Vector3 = Vector3.FORWARD
	var up: Vector3 = Vector3.UP
	var right: Vector3 = Vector3.RIGHT
	var occupied: bool = false

	func to_basis() -> Basis:
		var f: Vector3 = Vec3Math.safe_normalize(forward, Vector3.FORWARD)
		var u: Vector3 = Vec3Math.safe_normalize(up - f * up.dot(f), Vector3.UP)
		var r: Vector3 = Vec3Math.safe_normalize(f.cross(u), Vector3.RIGHT)
		return Basis(r, u, -f)


class FinaleRuntimeContext extends RefCounted:
	var course: SimTypes.TrackCourseData = null
	var blueprint: LocationBlueprint.LocationSpatialBlueprint = null
	var finale_pad: LocationBlueprint.FinalePadSlot = null
	var binding: String = BINDING_NATIVE
	var finale_config: Dictionary = {}
	var physics_config: SceneTypes.PhysicsConfigData = null
	var racers: Array[SimTypes.RacerStateData] = []
	var active_show_car: SimTypes.RacerStateData = null
	var is_show_mode: bool = false
	var show_active_index: int = 0
	var race_time: float = 0.0
	var dt: float = 0.0
	var endless_stage: int = 1
	var scratch: RigidBody.PhysicsScratch = null

	## Round-level completion timers.
	var show_next_car_timer: float = 0.0
	var finale_hold_timer: float = 0.0
	var all_finished_hold_timer: float = 0.0
	var finale_reported: bool = false
	var stage_transition_banner: String = ""

	## Per-step output signals read by ShowDirector & CameraModes.
	var should_advance_show_car: bool = false
	var should_complete_round: bool = false
	var just_triggered_fanfare: bool = false
	var just_triggered_confetti: bool = false
	var celebration_world_pos: Vector3 = Vector3.ZERO

	## Optional finale camera framing cue & pack handoff state forwarded to CameraFrameContext.
	var camera_cue_active: bool = false
	var camera_cue_pos: Vector3 = Vector3.ZERO
	var camera_cue_look: Vector3 = Vector3.ZERO
	var camera_cue_fov: float = 44.0
	var camera_in_finale_mode: bool = false
	var camera_finale_linger_timer: float = 0.0
	var camera_exclude_finished_racers: bool = false

	func clear_step_outputs() -> void:
		should_advance_show_car = false
		should_complete_round = false
		just_triggered_fanfare = false
		just_triggered_confetti = false
		camera_cue_active = false
		camera_exclude_finished_racers = false

	func reset_round_state() -> void:
		show_next_car_timer = 0.0
		finale_hold_timer = 0.0
		all_finished_hold_timer = 0.0
		finale_reported = false
		stage_transition_banner = ""
		celebration_world_pos = Vector3.ZERO
		camera_cue_pos = Vector3.ZERO
		camera_cue_look = Vector3.ZERO
		camera_cue_fov = 44.0
		camera_in_finale_mode = false
		camera_finale_linger_timer = 0.0
		clear_step_outputs()

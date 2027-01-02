class_name BackyardBlueprint extends RefCounted
## Spatial blueprint definition for the reusable outdoor "backyard" stage.
## Exposes shared geometry constants so BackyardMeshBuilder matches every
## ObstacleVolume, deck terrace, paver patio, and FinalePadSlot 1:1 with zero drift.

const LOCATION_ID: String = "backyard"
const PAD_PATIO_ID: String = "patio-pad"

# Yard bounds: 160m x 64m x 140m (x: -80..+80, y: 0..64, z: -70..+70), open sky (no ceiling)
const YARD_MIN: Vector3 = Vector3(-80.0, 0.0, -70.0)
const YARD_SIZE: Vector3 = Vector3(160.0, 64.0, 140.0)
const FLOOR_Y: float = 0.0
const MIN_TRACK_Y: float = 0.6
const MAX_TRACK_Y: float = 18.0
const MAX_SCENIC_TRACK_Y: float = 15.5
const OUT_OF_BOUNDS_Y: float = -2.0

# Visual perimeter wooden slat fence inset along yard boundary
const FENCE_INSET_M: float = 2.0
const FENCE_HEIGHT_M: float = 11.5

# Raised weathered wooden deck terrace on the -X / -Z launch side (top y = 12.0m)
# Spans x: -74..-34 (40m), z: -46..+2 (48m), y: 0..12.0m
const DECK_CENTER: Vector3 = Vector3(-54.0, 6.0, -22.0)
const DECK_HALF: Vector3 = Vector3(20.0, 6.0, 24.0)
const DECK_TOP_Y: float = 12.0

# Launch framing stacks tucked beside the deck edges (clear of track & side-lineup)
const CINDER_STACK_A_CENTER: Vector3 = Vector3(-37.0, 2.6, 8.0)
const CINDER_STACK_A_HALF: Vector3 = Vector3(4.0, 2.6, 4.0)

const BRICK_STACK_B_CENTER: Vector3 = Vector3(-38.0, 2.0, -52.0)
const BRICK_STACK_B_HALF: Vector3 = Vector3(4.0, 2.0, 4.0)

# Garden hedges flanking the descent corridor while keeping center & tank lateral sightlines open
const HEDGE_WEST_CENTER: Vector3 = Vector3(0.0, 3.5, -56.0)
const HEDGE_WEST_HALF: Vector3 = Vector3(22.0, 3.5, 6.0)

const HEDGE_EAST_CENTER: Vector3 = Vector3(-2.0, 3.5, 54.0)
const HEDGE_EAST_HALF: Vector3 = Vector3(20.0, 3.5, 6.0)

# Lower patio terracotta planters (routable on multi-lane tracks, strictly outside lateral tank views)
const PLANTER_A_CENTER: Vector3 = Vector3(64.0, 2.8, -42.0)
const PLANTER_A_RADIUS: float = 4.2
const PLANTER_A_HALF_HEIGHT: float = 2.8

const PLANTER_B_CENTER: Vector3 = Vector3(64.0, 2.8, 40.0)
const PLANTER_B_RADIUS: float = 4.2
const PLANTER_B_HALF_HEIGHT: float = 2.8

# Stone paver lower patio visual footprint (flush on y = 0.0)
const PATIO_MIN_X: float = 10.0
const PATIO_MAX_X: float = 77.0
const PATIO_MIN_Z: float = -66.0
const PATIO_MAX_Z: float = 66.0

# Start anchors:
# - elevated-start sits near the East deck lip (y = 13.5m > deck top 12.0m) with >= 18m clear deck
#   laterally on both sides for side-lineup parking.
# - ground-start sits level on the lower yard for flat / rolling Toy Plastic and Circuit runs.
const ELEVATED_START_POS: Vector3 = Vector3(-40.0, 13.5, -18.0)
const ELEVATED_START_YAW: float = 0.0

const GROUND_START_POS: Vector3 = Vector3(-22.0, 1.2, 26.0)
const GROUND_START_YAW: float = 0.0

# Adaptive patio finale pad (16m x 10m x 16m, flush on pavers y = 0.0, aligned downhill from deck)
const PATIO_PAD_ENTRY_POS: Vector3 = Vector3(35.0, 1.2, 0.0)
const PATIO_PAD_ENTRY_YAW: float = 0.0
const PATIO_PAD_BOUNDS: AABB = AABB(Vector3(36.0, 0.0, -8.0), Vector3(16.0, 10.0, 16.0))


static func create_patio_pad() -> LocationBlueprint.FinalePadSlot:
	return LocationBlueprint.FinalePadSlot.make(
		PAD_PATIO_ID,
		PATIO_PAD_ENTRY_POS,
		PATIO_PAD_ENTRY_YAW,
		PATIO_PAD_BOUNDS,
		FLOOR_Y,
		true,
		16.0,
		16.0,
		1.0,
		PackedStringArray(["water-splash", "photoshoot-stop", "none"])
	)


static func create() -> LocationBlueprint.LocationSpatialBlueprint:
	var bp := LocationBlueprint.LocationSpatialBlueprint.new()
	bp.location_id = LOCATION_ID
	bp.support_style = "cinder-blocks"
	bp.is_enclosed = false
	bp.capabilities = PackedStringArray(["sky-open", "outdoor"])
	bp.world_bounds = AABB(YARD_MIN, YARD_SIZE)
	bp.floor_y = FLOOR_Y
	bp.min_track_y = MIN_TRACK_Y
	bp.max_track_y = MAX_TRACK_Y
	bp.max_scenic_track_y = MAX_SCENIC_TRACK_Y
	bp.out_of_bounds_y = OUT_OF_BOUNDS_Y
	bp.oob_surface_kind = "hard-floor"
	bp.floor_surface_kind = "grass"

	bp.obstacles = [
		LocationBlueprint.ObstacleVolume.make_aabb("wooden-deck", DECK_CENTER, DECK_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_aabb("cinder-block-stack-a", CINDER_STACK_A_CENTER, CINDER_STACK_A_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_aabb("cinder-block-stack-b", BRICK_STACK_B_CENTER, BRICK_STACK_B_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_aabb("garden-hedge-west", HEDGE_WEST_CENTER, HEDGE_WEST_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_aabb("garden-hedge-east", HEDGE_EAST_CENTER, HEDGE_EAST_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_cylinder("patio-planter-a", PLANTER_A_CENTER, PLANTER_A_RADIUS, PLANTER_A_HALF_HEIGHT, true, true),
		LocationBlueprint.ObstacleVolume.make_cylinder("patio-planter-b", PLANTER_B_CENTER, PLANTER_B_RADIUS, PLANTER_B_HALF_HEIGHT, true, true),
	]
	for obs in bp.obstacles:
		match obs.id:
			"wooden-deck":
				obs.surface_kind = "wood"
				obs.occluder_tier = LocationBlueprint.ObstacleVolume.OCCLUDER_AVOID
			"garden-hedge-west", "garden-hedge-east":
				obs.surface_kind = "hedge"
				obs.occluder_tier = LocationBlueprint.ObstacleVolume.OCCLUDER_AVOID
			_:
				obs.surface_kind = "paver"
				obs.occluder_tier = LocationBlueprint.ObstacleVolume.OCCLUDER_ALLOW_DITHER

	bp.camera_zones = [
		LocationBlueprint.CameraZoneDef.make("deck-overlook", "establishing", Vector3(-18.0, 17.5, 28.0), Vector3(-6.0, 4.0, -6.0), 44.0, 1.8, "", 1.5),
		LocationBlueprint.CameraZoneDef.make("patio-low-hero", "landmark", Vector3(56.0, 5.5, 32.0), Vector3(-8.0, 5.0, -4.0), 38.0, 1.4, "", 1.4),
		LocationBlueprint.CameraZoneDef.make("yard-wide-north", "establishing", Vector3(12.0, 24.0, -48.0), Vector3(0.0, 3.0, 4.0), 44.0, 1.8, "", 1.3),
	]

	bp.start_anchors = [
		LocationBlueprint.PoseAnchor.make("elevated-start", ELEVATED_START_POS, ELEVATED_START_YAW, PackedStringArray(["elevated"])),
		LocationBlueprint.PoseAnchor.make("ground-start", GROUND_START_POS, GROUND_START_YAW, PackedStringArray(["grounded"])),
	]

	bp.finale_pads = [
		create_patio_pad(),
	]

	var hints := LocationBlueprint.LocationCameraHints.new()
	hints.distance_scale = 0.90
	hints.height_scale = 0.85
	hints.min_cam_y = 0.55
	hints.max_cam_y = 58.0
	hints.allow_outside_bounds = true
	hints.sightline_cutout_enabled = false
	hints.sightline_cutout_radius = 2.6
	bp.camera_hints = hints
	return bp

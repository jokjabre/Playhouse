class_name KidsBedroomBlueprint extends RefCounted
## Spatial blueprint definition for the enclosed "kids-bedroom" stage.
## Exposes shared geometry constants so KidsBedroomMeshBuilder matches every
## ObstacleVolume, window aperture, and FinalePadSlot 1:1 with zero drift.

const LOCATION_ID: String = "kids-bedroom"
const PAD_NATIVE_SHELF_ID: String = "bedroom-native-shelf-pad"
const PAD_FLOOR_ID: String = "bedroom-floor-pad"

# Room shell bounds (x: -48..+48, y: 0..42, z: -40..+40)
const ROOM_MIN: Vector3 = Vector3(-48.0, 0.0, -40.0)
const ROOM_SIZE: Vector3 = Vector3(96.0, 42.0, 80.0)
const FLOOR_Y: float = 0.0
const CEILING_Y: float = 42.0
const MIN_TRACK_Y: float = 0.8
const MAX_TRACK_Y: float = 30.0
const MAX_SCENIC_TRACK_Y: float = 18.0
const OUT_OF_BOUNDS_Y: float = -2.0

# Window aperture on -Z wall (z = -40.0)
const WINDOW_MIN_X: float = -22.0
const WINDOW_MAX_X: float = 22.0
const WINDOW_MIN_Y: float = 12.0
const WINDOW_MAX_Y: float = 34.0

# Shared obstacle centers and half-extents / cylinder dimensions
const BED_MATTRESS_CENTER: Vector3 = Vector3(-30.0, 9.5, 4.0)
const BED_MATTRESS_HALF: Vector3 = Vector3(14.0, 3.0, 20.0)

const BED_LEG_HALF: Vector3 = Vector3(1.0, 3.25, 1.0)
const BED_LEG_NW_CENTER: Vector3 = Vector3(-43.0, 3.25, -15.0)
const BED_LEG_NE_CENTER: Vector3 = Vector3(-17.0, 3.25, -15.0)
const BED_LEG_SW_CENTER: Vector3 = Vector3(-43.0, 3.25, 23.0)
const BED_LEG_SE_CENTER: Vector3 = Vector3(-17.0, 3.25, 23.0)

const BED_HEADBOARD_CENTER: Vector3 = Vector3(-42.5, 9.0, 4.0)
const BED_HEADBOARD_HALF: Vector3 = Vector3(1.5, 9.0, 20.0)

const STUDY_DESK_TOP_CENTER: Vector3 = Vector3(28.0, 12.0, -28.0)
const STUDY_DESK_TOP_HALF: Vector3 = Vector3(16.0, 1.0, 8.0)

const STUDY_DESK_LEG_CENTER: Vector3 = Vector3(13.0, 5.5, -28.0)
const STUDY_DESK_LEG_HALF: Vector3 = Vector3(1.0, 5.5, 8.0)

const STUDY_DESK_PEDESTAL_CENTER: Vector3 = Vector3(39.5, 5.5, -28.0)
const STUDY_DESK_PEDESTAL_HALF: Vector3 = Vector3(4.5, 5.5, 8.0)

const STUDY_CHAIR_CENTER: Vector3 = Vector3(34.0, 6.75, -14.5)
const STUDY_CHAIR_HALF: Vector3 = Vector3(3.2, 6.75, 3.2)

const BOOKSHELF_UNIT_CENTER: Vector3 = Vector3(42.5, 14.0, -10.0)
const BOOKSHELF_UNIT_HALF: Vector3 = Vector3(4.5, 14.0, 8.0)

const NIGHTSTAND_CENTER: Vector3 = Vector3(-38.0, 4.75, -30.0)
const NIGHTSTAND_HALF: Vector3 = Vector3(6.0, 4.75, 6.0)

const TOY_CHEST_CENTER: Vector3 = Vector3(-26.0, 4.25, 33.0)
const TOY_CHEST_HALF: Vector3 = Vector3(10.0, 4.25, 5.0)

const COLLECTOR_SHELF_WALL_CENTER: Vector3 = Vector3(44.15, 10.95, 14.0)
const COLLECTOR_SHELF_WALL_HALF: Vector3 = Vector3(3.65, 6.55, 9.5)

const FLOOR_BLOCKS_A_CENTER: Vector3 = Vector3(-41.0, 2.8, 33.5)
const FLOOR_BLOCKS_A_HALF: Vector3 = Vector3(2.5, 2.8, 2.5)

const FLOOR_BLOCKS_B_CENTER: Vector3 = Vector3(-24.5, 3.0, -33.5)
const FLOOR_BLOCKS_B_RADIUS: float = 2.4
const FLOOR_BLOCKS_B_HALF_HEIGHT: float = 3.0


static func create_native_shelf_pad() -> LocationBlueprint.FinalePadSlot:
	return LocationBlueprint.FinalePadSlot.make(
		PAD_NATIVE_SHELF_ID,
		Vector3(23.0, 5.8, 14.0),
		0.0,
		AABB(Vector3(32.5, 4.45, 4.5), Vector3(15.0, 14.5, 19.0)),
		4.45,
		false,
		19.0,
		15.0,
		9.5,
		PackedStringArray(["shelf-slot"])
	)


static func create_floor_pad() -> LocationBlueprint.FinalePadSlot:
	return LocationBlueprint.FinalePadSlot.make(
		PAD_FLOOR_ID,
		Vector3(20.0, 1.0, 27.0),
		PI,
		AABB(Vector3(2.0, 0.0, 18.0), Vector3(18.0, 8.0, 18.0)),
		1.0,
		false,
		18.0,
		18.0,
		0.0,
		PackedStringArray(["photoshoot-stop", "water-splash", "none"])
	)


static func create() -> LocationBlueprint.LocationSpatialBlueprint:
	var bp := LocationBlueprint.LocationSpatialBlueprint.new()
	bp.location_id = LOCATION_ID
	bp.support_style = "indoor-blocks"
	bp.is_enclosed = true
	bp.capabilities = PackedStringArray(["indoor", "ceiling", "aperture-lit", "under-obstacle", "collector-shelf"])
	bp.world_bounds = AABB(ROOM_MIN, ROOM_SIZE)
	bp.floor_y = FLOOR_Y
	bp.min_track_y = MIN_TRACK_Y
	bp.max_track_y = MAX_TRACK_Y
	bp.max_scenic_track_y = MAX_SCENIC_TRACK_Y
	bp.out_of_bounds_y = OUT_OF_BOUNDS_Y
	bp.oob_surface_kind = "hard-floor"
	bp.floor_surface_kind = "rug"

	bp.obstacles = [
		LocationBlueprint.ObstacleVolume.make_aabb("bed-mattress", BED_MATTRESS_CENTER, BED_MATTRESS_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_aabb("bed-leg-nw", BED_LEG_NW_CENTER, BED_LEG_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_aabb("bed-leg-ne", BED_LEG_NE_CENTER, BED_LEG_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_aabb("bed-leg-sw", BED_LEG_SW_CENTER, BED_LEG_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_aabb("bed-leg-se", BED_LEG_SE_CENTER, BED_LEG_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_aabb("bed-headboard", BED_HEADBOARD_CENTER, BED_HEADBOARD_HALF, true, false),
		LocationBlueprint.ObstacleVolume.make_aabb("study-desk-top", STUDY_DESK_TOP_CENTER, STUDY_DESK_TOP_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_aabb("study-desk-leg", STUDY_DESK_LEG_CENTER, STUDY_DESK_LEG_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_aabb("study-desk-pedestal", STUDY_DESK_PEDESTAL_CENTER, STUDY_DESK_PEDESTAL_HALF, true, false),
		LocationBlueprint.ObstacleVolume.make_aabb("study-chair", STUDY_CHAIR_CENTER, STUDY_CHAIR_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_aabb("bookshelf-unit", BOOKSHELF_UNIT_CENTER, BOOKSHELF_UNIT_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_aabb("nightstand", NIGHTSTAND_CENTER, NIGHTSTAND_HALF, true, false),
		LocationBlueprint.ObstacleVolume.make_aabb("toy-chest", TOY_CHEST_CENTER, TOY_CHEST_HALF, true, false),
		LocationBlueprint.ObstacleVolume.make_aabb("collector-shelf-wall", COLLECTOR_SHELF_WALL_CENTER, COLLECTOR_SHELF_WALL_HALF, true, false),
		LocationBlueprint.ObstacleVolume.make_aabb("floor-blocks-a", FLOOR_BLOCKS_A_CENTER, FLOOR_BLOCKS_A_HALF, true, true),
		LocationBlueprint.ObstacleVolume.make_cylinder("floor-blocks-b", FLOOR_BLOCKS_B_CENTER, FLOOR_BLOCKS_B_RADIUS, FLOOR_BLOCKS_B_HALF_HEIGHT, true, true),
	]
	for obs in bp.obstacles:
		match obs.id:
			"bed-mattress":
				obs.surface_kind = "mattress"
				obs.occluder_tier = LocationBlueprint.ObstacleVolume.OCCLUDER_AVOID
			"bed-leg-nw", "bed-leg-ne", "bed-leg-sw", "bed-leg-se", "study-desk-leg", "study-chair", "floor-blocks-a", "floor-blocks-b":
				obs.surface_kind = "wood"
				obs.occluder_tier = LocationBlueprint.ObstacleVolume.OCCLUDER_ALLOW_DITHER
			_:
				obs.surface_kind = "wood"
				obs.occluder_tier = LocationBlueprint.ObstacleVolume.OCCLUDER_AVOID

	bp.camera_zones = [
		LocationBlueprint.CameraZoneDef.make("under-bed-low-peek", "landmark", Vector3(-4.0, 2.7, 4.0), Vector3(-28.0, 2.0, 4.0), 38.0, 0.8, "under-bed-tunnel", 2.0),
		LocationBlueprint.CameraZoneDef.make("under-desk-window", "landmark", Vector3(12.0, 4.2, -10.0), Vector3(24.5, 2.0, -26.0), 40.0, 1.0, "under-desk-pass", 1.7),
		LocationBlueprint.CameraZoneDef.make("rug-low-jib", "landmark", Vector3(14.0, 5.2, 16.0), Vector3(-2.0, 1.5, 0.0), 38.0, 1.6, "rug-chicane", 1.3),
		LocationBlueprint.CameraZoneDef.make("room-wide-se", "establishing", Vector3(34.0, 23.0, 31.0), Vector3(-4.0, 3.0, 0.0), 44.0, 1.4, "", 1.5),
		LocationBlueprint.CameraZoneDef.make("room-wide-ne", "establishing", Vector3(34.0, 22.0, -30.0), Vector3(-4.0, 3.0, 4.0), 44.0, 1.4, "", 1.2),
	]

	bp.anchors = [
		LocationBlueprint.LandmarkAnchor.make(
			"under-bed-tunnel",
			Vector3(-29.5, 1.4, -18.0),
			PI * 0.5,
			Vector3(-29.5, 1.4, 26.0),
			PI * 0.5,
			1.8,
			5.0
		),
		LocationBlueprint.LandmarkAnchor.make(
			"under-desk-pass",
			Vector3(24.5, 1.6, -34.0),
			PI * 0.5,
			Vector3(24.5, 1.6, -16.0),
			PI * 0.5,
			1.6,
			9.0
		),
		LocationBlueprint.LandmarkAnchor.make(
			"rug-chicane",
			Vector3(-2.0, 1.4, -14.0),
			PI * 0.5,
			Vector3(2.0, 1.4, 14.0),
			PI * 0.5,
			1.1,
			8.0
		),
	]

	bp.start_anchors = [
		LocationBlueprint.PoseAnchor.make("desk-top-start", Vector3(26.0, 14.2, -28.0), PI, PackedStringArray(["elevated"])),
		LocationBlueprint.PoseAnchor.make("bookshelf-ledge-start", Vector3(28.0, 17.5, -10.0), PI, PackedStringArray(["elevated"])),
		LocationBlueprint.PoseAnchor.make("rug-west-start", Vector3(-6.0, 1.6, -24.0), PI * 0.5, PackedStringArray(["grounded"])),
		LocationBlueprint.PoseAnchor.make("south-floor-start", Vector3(-6.0, 1.6, 26.0), -PI * 0.5, PackedStringArray(["grounded"])),
	]

	bp.finale_pads = [
		create_native_shelf_pad(),
		create_floor_pad(),
	]

	var hints := LocationBlueprint.LocationCameraHints.new()
	hints.distance_scale = 0.78
	hints.height_scale = 0.75
	hints.min_cam_y = 1.8
	hints.max_cam_y = 37.0
	hints.allow_outside_bounds = false
	hints.camera_bounds_aabb = AABB(Vector3(-45.5, 1.8, -37.5), Vector3(91.0, 38.0, 75.0))
	hints.sightline_cutout_enabled = true
	hints.sightline_cutout_radius = 3.0
	bp.camera_hints = hints
	return bp

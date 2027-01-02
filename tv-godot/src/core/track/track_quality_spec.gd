class_name TrackQualitySpec extends RefCounted
## Shared geometric quality thresholds for all generated, routed, and circuit tracks.
## Pure RefCounted; enforced by TrackValidator and softened by TrackRelaxer.

const MAX_UP_GRADE_RAD: float = 0.279253 # 16 deg
const MAX_DOWN_GRADE_RAD: float = 0.418879 # 24 deg
const MAX_CORKSCREW_PRODUCT: float = 0.0115 # abs(curvature_lateral) * max(0, tangent.y)
const MIN_SELF_CLEARANCE_Y: float = 4.2
const MIN_SELF_ARC_GAP_M: float = 22.0
const SELF_OVERLAP_PAD_M: float = 1.2
const DEFAULT_MAX_SCENIC_Y: float = 26.0
const GUARD_RAMP_SAMPLES: int = 12


static func min_turn_radius_for_width(half_width: float, style: String = "mixed") -> float:
	var base_min: float = 10.5 if style == "twisty" else 13.0
	return maxf(base_min, maxf(0.5, half_width) * 2.6)


static func effective_max_track_y(blueprint: LocationBlueprint.LocationSpatialBlueprint) -> float:
	if blueprint == null:
		return 32.0
	return blueprint.max_track_y


static func effective_max_scenic_y(blueprint: LocationBlueprint.LocationSpatialBlueprint) -> float:
	if blueprint == null:
		return 24.0
	if blueprint.max_scenic_track_y > 0.0:
		return minf(blueprint.max_track_y, blueprint.max_scenic_track_y)
	return minf(blueprint.max_track_y, DEFAULT_MAX_SCENIC_Y)


static func effective_min_track_y(blueprint: LocationBlueprint.LocationSpatialBlueprint) -> float:
	if blueprint == null:
		return TrackGeometry.TRACK_MIN_ELEVATION
	return blueprint.min_track_y

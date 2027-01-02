class_name DomainTypes extends RefCounted
## Engine/UI-scoped enum constants. All catalog-backed domain IDs (chassis,
## liveries, wheels, emergencyGear, aiRoles, fleets, soundPacks, stages,
## events, finales, trackStyles, elevations) live solely in scene-catalog.json
## via SceneCatalogLoader.

const SIREN_MODES: Array[String] = [
	"off",
	"smart",
	"continuous",
]

const LIGHTING_MODES: Array[String] = [
	"day",
	"sunset",
	"night",
]

const CAMERA_MODES: Array[String] = [
	"auto",
	"tv",
	"chase",
	"front",
	"flyby",
	"diorama",
	"top_down",
	"onboard",
	"custom",
]

const HOST_CYCLE_CAMERA_MODES: Array[String] = [
	"auto",
	"diorama",
	"chase",
	"onboard",
]

const DEFAULT_RESPAWN_STYLE: String = "drone"

const RESPAWN_STYLES: Array[String] = [
	"drone",
	"hex-beam",
]

const DEFAULT_SOUND_PACK_ID: String = "plastic-toy"

const DEFAULT_QUALITY_MODE: String = "auto"

const QUALITY_MODES: Array[String] = [
	"auto",
	"ultra",
	"high",
	"medium",
	"low",
]

const DEFAULT_DRIVE_MODE: String = "simple"

const DRIVE_MODES: Array[String] = [
	"auto",
	"simple",
	"expert",
]

const DEFAULT_DRIVE_CAMERA_MODE: String = "chase-close"

const DRIVE_CAMERA_MODES: Array[String] = [
	"chase-close",
	"chase-far",
]

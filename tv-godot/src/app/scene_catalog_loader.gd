class_name SceneCatalogLoader extends RefCounted
## Cached loader and O(1) indexed lookup helper for canonical v6
## res://assets/contracts/scene-catalog.json.
## Pure RefCounted — safe in headless tests, Android TV, and Web WASM.

const DEFAULT_CATALOG_PATH: String = "res://assets/contracts/scene-catalog.json"
const DEFAULT_STAGE_ID: String = "over-sea"
const DEFAULT_TRACK_TYPE_ID: String = "toy-plastic"
const DEFAULT_EVENT_ID: String = "race"
const DEFAULT_FINALE_ID: String = "water-splash"
const NONE_FINALE_ID: String = "none"
const DEFAULT_WINDOW_TINT_HEX: String = "#0F1B2E"

const BINDING_NATIVE: String = "native"
const BINDING_ADAPTIVE: String = "adaptive"
const BINDING_NONE: String = "none"

const SIM_SPEED_MIN: float = 0.25
const SIM_SPEED_MAX: float = 1.5
const DEFAULT_SIM_SPEED: float = 1.0

const BASE_CAR_WIDTH_M: float = 0.72
const MIN_CAR_WIDTH_M: float = 0.45
const MAX_CAR_WIDTH_M: float = 1.8
const MIN_TRACK_WIDTH_M: float = 1.4
const MAX_TRACK_WIDTH_M: float = 16.0
const MIN_RAIL_HEIGHT_M: float = 0.20
const MAX_RAIL_HEIGHT_M: float = 1.5
const MIN_CAR_CLEARANCE_FACTOR: float = 1.35


class TopologyMeta extends RefCounted:
	var id: String = "sprint"
	var name: String = "Sprint"
	var traits: PackedStringArray = PackedStringArray()
	var default_elevation: String = "downhill"
	var description: String = ""


class TrackTypeMeta extends RefCounted:
	var id: String = DEFAULT_TRACK_TYPE_ID
	var name: String = "Toy Plastic Track"
	var subtitle: String = ""
	var badge: String = ""
	var traits: PackedStringArray = PackedStringArray()
	var supported_hazards: PackedStringArray = PackedStringArray()
	var allowed_topologies: Variant = "any"
	var allowed_track_styles: Variant = "any"
	var allowed_widths: Variant = "any"
	var allowed_elevations: Variant = "any"
	var max_bank_deg: float = 65.0
	var cross_section: String = "flat"
	var default_rail_height_meters: float = 0.36
	var ceiling_height_meters: float = 0.0
	var auto_camera_bias: Dictionary = {}
	var default_track_config: Dictionary = {}
	var tunables: Array = []

	func has_trait(trait_id: String) -> bool:
		if trait_id.is_empty():
			return false
		return trait_id in traits

	func supports_hazard(hazard_id: String) -> bool:
		if hazard_id.is_empty():
			return false
		return hazard_id in supported_hazards


class TrackStyleMeta extends RefCounted:
	var id: String = "mixed"
	var name: String = "Mixed"
	var subtitle: String = ""
	var badge: String = ""
	var traits: PackedStringArray = PackedStringArray()
	var auto_camera_bias: Dictionary = {}


class LengthBucketMeta extends RefCounted:
	var id: String = "medium"
	var name: String = "Medium"
	var min_meters: int = 240
	var max_meters: int = 440
	var default_meters: int = 340


class WidthBucketMeta extends RefCounted:
	var id: String = "wide"
	var name: String = "Wide"
	var min_meters: float = 8.4
	var max_meters: float = 12.6
	var default_meters: float = 9.8


class CarSizeBucketMeta extends RefCounted:
	var id: String = "classic"
	var name: String = "Classic"
	var width_meters: float = BASE_CAR_WIDTH_M
	var min_meters: float = 0.6
	var max_meters: float = 0.88


class ElevationMeta extends RefCounted:
	var id: String = "downhill"
	var name: String = "Downhill"
	var description: String = ""


class StageMeta extends RefCounted:
	var id: String = DEFAULT_STAGE_ID
	var name: String = "Over Sea"
	var category: String = "open"
	var capabilities: PackedStringArray = PackedStringArray()
	var default_lighting: String = "day"
	var allowed_topologies: Variant = "any"
	var allowed_elevations: Variant = "any"
	var max_width: String = "wide"
	var recommended_finales: PackedStringArray = PackedStringArray()
	var auto_camera_bias: Dictionary = {}
	var tags: PackedStringArray = PackedStringArray()

	func has_capability(cap: String) -> bool:
		if cap.is_empty():
			return false
		return cap in capabilities


class EventMeta extends RefCounted:
	var id: String = DEFAULT_EVENT_ID
	var name: String = "Pack Race"
	var topology: String = "sprint"
	var tags: PackedStringArray = PackedStringArray()
	var supports_manual_drive: bool = true
	var envelope: Dictionary = {}
	var cast_groups: Array = []
	var placement: String = "centered-grid"
	var start_state: String = "standing"
	var takeoff: String = "simultaneous"
	var boundaries: String = "inherit"
	var oob: String = "respawn"
	var collisions: String = "standard-bounce"
	var hazards: String = "none"
	var finish_trigger: String = "cross-line"
	var periodic_elimination: String = "none"
	var round_end: String = "all-done"
	var scoring: String = "race-order"
	var camera_focus: String = "pack-or-player"
	var auto_camera_bias: Dictionary = {}
	var hud: PackedStringArray = PackedStringArray()
	var default_rule_config: Dictionary = {}
	var tunables: Array = []


class FinaleMeta extends RefCounted:
	var id: String = DEFAULT_FINALE_ID
	var name: String = "Water Splash"
	var tier: String = "natural"
	var traits: PackedStringArray = PackedStringArray()
	var native_capability: String = ""
	var adaptive_rig_id: String = ""
	var default_finale_config: Dictionary = {}


class ChassisPhysicsMeta extends RefCounted:
	var mass: float = 1.0
	var drag: float = 0.0064
	var downforce: float = 0.012
	var grip: float = 1.0


class ChassisMeta extends RefCounted:
	var id: String = "twin-mill"
	var name: String = "Twin-Mill"
	var short_label: String = "Twin-Mill"
	var note: String = ""
	var category: String = "racer"
	var tags: PackedStringArray = PackedStringArray()
	var physics: ChassisPhysicsMeta = ChassisPhysicsMeta.new()
	var default_slot: Dictionary = {}


class LiveryMeta extends RefCounted:
	var id: String = "clean"
	var label: String = "Clean"
	var styled: bool = false


class WheelMeta extends RefCounted:
	var id: String = "chrome-5spoke"
	var label: String = "5-Spoke"


class WheelSizeMeta extends RefCounted:
	var id: String = "stock"
	var label: String = "Stock"


class EmergencyGearMeta extends RefCounted:
	var id: String = "none"
	var label: String = "Off"
	var lightbar: String = "none"
	var siren_kind: String = "none"


class AiRoleMeta extends RefCounted:
	var id: String = "auto"
	var label: String = "Auto"
	var description: String = ""
	var aliases: PackedStringArray = PackedStringArray()


class CarOptionsCatalog extends RefCounted:
	var liveries: Array[LiveryMeta] = []
	var wheels: Array[WheelMeta] = []
	var wheel_sizes: Array[WheelSizeMeta] = []
	var emergency_gear: Array[EmergencyGearMeta] = []
	var paint_palette: Array[Dictionary] = []
	var accent_palette: Array[Dictionary] = []
	var default_player_car: Dictionary = {}
	var rival_cars: Array[Dictionary] = []
	var preset_pools: Dictionary = {}


class FleetMeta extends RefCounted:
	var id: String = "rainbow"
	var name: String = "Rainbow HotWheels"
	var subtitle: String = ""
	var tags: PackedStringArray = PackedStringArray()
	var has_sirens: bool = false
	var recipe: Dictionary = {}


class SoundPackMeta extends RefCounted:
	var id: String = "plastic-toy"
	var name: String = "Plastic Toy Track"
	var short_label: String = "Toy"
	var description: String = ""
	var tags: PackedStringArray = PackedStringArray()


class PhysicsProfileMeta extends RefCounted:
	var id: String = "classic"
	var name: String = "Classic Toy"
	var description: String = ""
	var tags: PackedStringArray = PackedStringArray()
	var values: Dictionary = {}


class LookThemeMeta extends RefCounted:
	var id: String = "bright-toybox"
	var name: String = "Bright Toy-Box"
	var lighting_mode: String = "day"
	var tags: PackedStringArray = PackedStringArray()
	var values: Dictionary = {}
	var track_visual_hints: Dictionary = {}


class ToyBoxMeta extends RefCounted:
	var id: String = "rainbow-classic"
	var name: String = "Rainbow Toy Box"
	var description: String = ""
	var tags: PackedStringArray = PackedStringArray()
	var fleet_id: String = "rainbow"
	var car_count: int = 6
	var car_size: String = "classic"
	var sound_pack_id: String = "plastic-toy"
	var physics_profile_id: String = "classic"
	var look_theme_id: String = "bright-toybox"
	var camera_mode: String = "auto"
	var siren_mode: String = "smart"
	var emergency_lights_enabled: bool = true
	var sim_speed: float = DEFAULT_SIM_SPEED
	var custom_fleet_slots: Array[Dictionary] = []


class DefaultsCatalog extends RefCounted:
	var window_tint_hex: String = DEFAULT_WINDOW_TINT_HEX
	var car_width_meters: float = BASE_CAR_WIDTH_M
	var default_look_theme_by_lighting: Dictionary = {
		"day": "bright-toybox",
		"sunset": "golden-sunset",
		"night": "night-glow",
	}
	var physics: Dictionary = {}
	var visuals: Dictionary = {}
	var track: Dictionary = {}
	var custom_camera: Dictionary = {}
	var scene: Dictionary = {}


class SceneCatalogData extends RefCounted:
	var schema_version: int = 6
	var defaults: DefaultsCatalog = DefaultsCatalog.new()
	var stages: Array[StageMeta] = []
	var track_types: Array[TrackTypeMeta] = []
	var topologies: Array[TopologyMeta] = []
	var track_styles: Array[TrackStyleMeta] = []
	var length_buckets: Array[LengthBucketMeta] = []
	var width_buckets: Array[WidthBucketMeta] = []
	var car_size_buckets: Array[CarSizeBucketMeta] = []
	var elevations: Array[ElevationMeta] = []
	var events: Array[EventMeta] = []
	var finales: Array[FinaleMeta] = []
	var chassis: Array[ChassisMeta] = []
	var ai_roles: Array[AiRoleMeta] = []
	var car_options: CarOptionsCatalog = CarOptionsCatalog.new()
	var fleets: Array[FleetMeta] = []
	var sound_packs: Array[SoundPackMeta] = []
	var physics_profiles: Array[PhysicsProfileMeta] = []
	var look_themes: Array[LookThemeMeta] = []
	var toy_boxes: Array[ToyBoxMeta] = []

	var _stages_by_id: Dictionary[String, StageMeta] = {}
	var _track_types_by_id: Dictionary[String, TrackTypeMeta] = {}
	var _topologies_by_id: Dictionary[String, TopologyMeta] = {}
	var _styles_by_id: Dictionary[String, TrackStyleMeta] = {}
	var _length_buckets_by_id: Dictionary[String, LengthBucketMeta] = {}
	var _width_buckets_by_id: Dictionary[String, WidthBucketMeta] = {}
	var _car_size_buckets_by_id: Dictionary[String, CarSizeBucketMeta] = {}
	var _elevations_by_id: Dictionary[String, ElevationMeta] = {}
	var _events_by_id: Dictionary[String, EventMeta] = {}
	var _finales_by_id: Dictionary[String, FinaleMeta] = {}
	var _chassis_by_id: Dictionary[String, ChassisMeta] = {}
	var _chassis_ids_by_tag: Dictionary[String, PackedStringArray] = {}
	var _liveries_by_id: Dictionary[String, LiveryMeta] = {}
	var _wheels_by_id: Dictionary[String, WheelMeta] = {}
	var _wheel_sizes_by_id: Dictionary[String, WheelSizeMeta] = {}
	var _emergency_gear_by_id: Dictionary[String, EmergencyGearMeta] = {}
	var _ai_roles_by_id: Dictionary[String, AiRoleMeta] = {}
	var _ai_role_aliases_by_lower: Dictionary[String, String] = {}
	var _fleets_by_id: Dictionary[String, FleetMeta] = {}
	var _sound_packs_by_id: Dictionary[String, SoundPackMeta] = {}
	var _physics_profiles_by_id: Dictionary[String, PhysicsProfileMeta] = {}
	var _look_themes_by_id: Dictionary[String, LookThemeMeta] = {}
	var _toy_boxes_by_id: Dictionary[String, ToyBoxMeta] = {}
	var _length_order_ids: PackedStringArray = PackedStringArray()
	var _width_order_ids: PackedStringArray = PackedStringArray()
	var _chassis_ids: PackedStringArray = PackedStringArray()
	var _livery_ids: PackedStringArray = PackedStringArray()
	var _styled_livery_ids: PackedStringArray = PackedStringArray()
	var _wheel_ids: PackedStringArray = PackedStringArray()
	var _wheel_size_ids: PackedStringArray = PackedStringArray()
	var _emergency_gear_ids: PackedStringArray = PackedStringArray()
	var _ai_role_ids: PackedStringArray = PackedStringArray()
	var _fleet_ids: PackedStringArray = PackedStringArray()
	var _sound_pack_ids: PackedStringArray = PackedStringArray()

	func rebuild_indexes() -> void:
		_stages_by_id.clear()
		for st in stages:
			if st != null and not st.id.is_empty():
				_stages_by_id[st.id] = st

		_track_types_by_id.clear()
		for tt in track_types:
			if tt != null and not tt.id.is_empty():
				_track_types_by_id[tt.id] = tt

		_topologies_by_id.clear()
		for t in topologies:
			if t != null and not t.id.is_empty():
				_topologies_by_id[t.id] = t

		_styles_by_id.clear()
		for s in track_styles:
			if s != null and not s.id.is_empty():
				_styles_by_id[s.id] = s

		_length_buckets_by_id.clear()
		_length_order_ids.clear()
		for lb in length_buckets:
			if lb != null and not lb.id.is_empty():
				_length_buckets_by_id[lb.id] = lb
				_length_order_ids.append(lb.id)

		_width_buckets_by_id.clear()
		_width_order_ids.clear()
		for wb in width_buckets:
			if wb != null and not wb.id.is_empty():
				_width_buckets_by_id[wb.id] = wb
				_width_order_ids.append(wb.id)

		_car_size_buckets_by_id.clear()
		for cb in car_size_buckets:
			if cb != null and not cb.id.is_empty():
				_car_size_buckets_by_id[cb.id] = cb

		_elevations_by_id.clear()
		for em in elevations:
			if em != null and not em.id.is_empty():
				_elevations_by_id[em.id] = em

		_events_by_id.clear()
		for ev in events:
			if ev != null and not ev.id.is_empty():
				_events_by_id[ev.id] = ev

		_finales_by_id.clear()
		for fn in finales:
			if fn != null and not fn.id.is_empty():
				_finales_by_id[fn.id] = fn

		_chassis_by_id.clear()
		_chassis_ids.clear()
		_chassis_ids_by_tag.clear()
		for ch in chassis:
			if ch != null and not ch.id.is_empty():
				_chassis_by_id[ch.id] = ch
				_chassis_ids.append(ch.id)
				for tag in ch.tags:
					var bucket: PackedStringArray = _chassis_ids_by_tag.get(tag, PackedStringArray())
					if not bucket.has(ch.id):
						bucket.append(ch.id)
					_chassis_ids_by_tag[tag] = bucket

		_liveries_by_id.clear()
		_livery_ids.clear()
		_styled_livery_ids.clear()
		for lv in car_options.liveries:
			if lv != null and not lv.id.is_empty():
				_liveries_by_id[lv.id] = lv
				_livery_ids.append(lv.id)
				if lv.styled:
					_styled_livery_ids.append(lv.id)

		_wheels_by_id.clear()
		_wheel_ids.clear()
		for wh in car_options.wheels:
			if wh != null and not wh.id.is_empty():
				_wheels_by_id[wh.id] = wh
				_wheel_ids.append(wh.id)

		_wheel_sizes_by_id.clear()
		_wheel_size_ids.clear()
		for ws in car_options.wheel_sizes:
			if ws != null and not ws.id.is_empty():
				_wheel_sizes_by_id[ws.id] = ws
				_wheel_size_ids.append(ws.id)

		_emergency_gear_by_id.clear()
		_emergency_gear_ids.clear()
		for eg in car_options.emergency_gear:
			if eg != null and not eg.id.is_empty():
				_emergency_gear_by_id[eg.id] = eg
				_emergency_gear_ids.append(eg.id)

		_ai_roles_by_id.clear()
		_ai_role_aliases_by_lower.clear()
		_ai_role_ids.clear()
		for role in ai_roles:
			if role != null and not role.id.is_empty():
				_ai_roles_by_id[role.id] = role
				_ai_role_aliases_by_lower[role.id.to_lower()] = role.id
				_ai_role_ids.append(role.id)
				for alias in role.aliases:
					var clean_alias := alias.strip_edges().to_lower()
					if not clean_alias.is_empty() and not _ai_role_aliases_by_lower.has(clean_alias):
						_ai_role_aliases_by_lower[clean_alias] = role.id

		_fleets_by_id.clear()
		_fleet_ids.clear()
		for fl in fleets:
			if fl != null and not fl.id.is_empty():
				_fleets_by_id[fl.id] = fl
				_fleet_ids.append(fl.id)

		_sound_packs_by_id.clear()
		_sound_pack_ids.clear()
		for sp in sound_packs:
			if sp != null and not sp.id.is_empty():
				_sound_packs_by_id[sp.id] = sp
				_sound_pack_ids.append(sp.id)

		_physics_profiles_by_id.clear()
		for pp in physics_profiles:
			if pp != null and not pp.id.is_empty():
				_physics_profiles_by_id[pp.id] = pp

		_look_themes_by_id.clear()
		for lt in look_themes:
			if lt != null and not lt.id.is_empty():
				_look_themes_by_id[lt.id] = lt

		_toy_boxes_by_id.clear()
		for tb in toy_boxes:
			if tb != null and not tb.id.is_empty():
				_toy_boxes_by_id[tb.id] = tb

	func get_stage(stage_id: String) -> StageMeta:
		if _stages_by_id.has(stage_id):
			return _stages_by_id[stage_id]
		return _stages_by_id.get(DEFAULT_STAGE_ID, stages[0] if not stages.is_empty() else null)

	func has_stage(stage_id: String) -> bool:
		return _stages_by_id.has(stage_id)

	func get_track_type(track_type_id: String) -> TrackTypeMeta:
		if _track_types_by_id.has(track_type_id):
			return _track_types_by_id[track_type_id]
		return _track_types_by_id.get(DEFAULT_TRACK_TYPE_ID, track_types[0] if not track_types.is_empty() else null)

	func has_track_type(track_type_id: String) -> bool:
		return _track_types_by_id.has(track_type_id)

	func get_topology(topo_id: String) -> TopologyMeta:
		if _topologies_by_id.has(topo_id):
			return _topologies_by_id[topo_id]
		return _topologies_by_id.get("sprint", topologies[0] if not topologies.is_empty() else null)

	func get_track_style(style_id: String) -> TrackStyleMeta:
		if _styles_by_id.has(style_id):
			return _styles_by_id[style_id]
		return _styles_by_id.get("mixed", track_styles[0] if not track_styles.is_empty() else null)

	func has_track_style(style_id: String) -> bool:
		return _styles_by_id.has(style_id)

	func get_length_bucket(bucket_id: String) -> LengthBucketMeta:
		if _length_buckets_by_id.has(bucket_id):
			return _length_buckets_by_id[bucket_id]
		return _length_buckets_by_id.get("medium", length_buckets[0] if not length_buckets.is_empty() else null)

	func has_length_bucket(bucket_id: String) -> bool:
		return _length_buckets_by_id.has(bucket_id)

	func get_width_bucket(bucket_id: String) -> WidthBucketMeta:
		if _width_buckets_by_id.has(bucket_id):
			return _width_buckets_by_id[bucket_id]
		return _width_buckets_by_id.get("wide", width_buckets[0] if not width_buckets.is_empty() else null)

	func has_width_bucket(bucket_id: String) -> bool:
		return _width_buckets_by_id.has(bucket_id)

	func get_car_size_bucket(bucket_id: String) -> CarSizeBucketMeta:
		if _car_size_buckets_by_id.has(bucket_id):
			return _car_size_buckets_by_id[bucket_id]
		return _car_size_buckets_by_id.get("classic", car_size_buckets[0] if not car_size_buckets.is_empty() else null)

	func has_car_size_bucket(bucket_id: String) -> bool:
		return _car_size_buckets_by_id.has(bucket_id)

	func get_length_order_ids() -> PackedStringArray:
		return _length_order_ids

	func get_width_order_ids() -> PackedStringArray:
		return _width_order_ids

	func get_length_bucket_for_meters(meters: float) -> LengthBucketMeta:
		for lb in length_buckets:
			if lb != null and meters >= float(lb.min_meters) and meters <= float(lb.max_meters):
				return lb
		if length_buckets.is_empty():
			return null
		if meters < float(length_buckets[0].min_meters):
			return length_buckets[0]
		return length_buckets[length_buckets.size() - 1]

	func get_width_bucket_for_meters(width_m: float) -> WidthBucketMeta:
		for wb in width_buckets:
			if wb != null and width_m >= wb.min_meters and width_m <= wb.max_meters:
				return wb
		if width_buckets.is_empty():
			return null
		if width_m < width_buckets[0].min_meters:
			return width_buckets[0]
		return width_buckets[width_buckets.size() - 1]

	func get_car_size_bucket_for_width(car_width_m: float) -> CarSizeBucketMeta:
		for cb in car_size_buckets:
			if cb != null and car_width_m >= cb.min_meters and car_width_m <= cb.max_meters:
				return cb
		if car_size_buckets.is_empty():
			return null
		if car_width_m < car_size_buckets[0].min_meters:
			return car_size_buckets[0]
		return car_size_buckets[car_size_buckets.size() - 1]

	func has_elevation(elev_id: String) -> bool:
		return _elevations_by_id.has(elev_id)

	func get_event(event_id: String) -> EventMeta:
		if _events_by_id.has(event_id):
			return _events_by_id[event_id]
		return _events_by_id.get(DEFAULT_EVENT_ID, events[0] if not events.is_empty() else null)

	func has_event(event_id: String) -> bool:
		return _events_by_id.has(event_id)

	func get_finale(finale_id: String) -> FinaleMeta:
		if _finales_by_id.has(finale_id):
			return _finales_by_id[finale_id]
		return _finales_by_id.get(DEFAULT_FINALE_ID, finales[0] if not finales.is_empty() else null)

	func has_finale(finale_id: String) -> bool:
		return _finales_by_id.has(finale_id)

	func resolve_finale_binding(stage_id: String, finale_id: String) -> String:
		var fin := get_finale(finale_id)
		if fin == null or fin.id == NONE_FINALE_ID:
			return BINDING_NONE
		var st := get_stage(stage_id)
		if not fin.native_capability.is_empty() and st != null and st.has_capability(fin.native_capability):
			return BINDING_NATIVE
		if not fin.adaptive_rig_id.is_empty():
			return BINDING_ADAPTIVE
		return BINDING_NONE

	func get_chassis(chassis_id: String) -> ChassisMeta:
		if _chassis_by_id.has(chassis_id):
			return _chassis_by_id[chassis_id]
		return _chassis_by_id.get("twin-mill", chassis[0] if not chassis.is_empty() else null)

	func has_chassis(chassis_id: String) -> bool:
		return _chassis_by_id.has(chassis_id)

	func get_chassis_ids() -> PackedStringArray:
		return _chassis_ids

	func get_chassis_ids_for_tag(tag_id: String) -> PackedStringArray:
		if _chassis_ids_by_tag.has(tag_id):
			return _chassis_ids_by_tag[tag_id]
		return PackedStringArray()

	func get_chassis_tags_for_chassis(chassis_id: String) -> PackedStringArray:
		if _chassis_by_id.has(chassis_id):
			return _chassis_by_id[chassis_id].tags
		return PackedStringArray()

	func get_livery(livery_id: String) -> LiveryMeta:
		if _liveries_by_id.has(livery_id):
			return _liveries_by_id[livery_id]
		return _liveries_by_id.get("clean", car_options.liveries[0] if not car_options.liveries.is_empty() else null)

	func has_livery(livery_id: String) -> bool:
		return _liveries_by_id.has(livery_id)

	func get_livery_ids() -> PackedStringArray:
		return _livery_ids

	func get_styled_livery_ids() -> PackedStringArray:
		return _styled_livery_ids

	func get_wheel(wheel_id: String) -> WheelMeta:
		if _wheels_by_id.has(wheel_id):
			return _wheels_by_id[wheel_id]
		return _wheels_by_id.get("chrome-5spoke", car_options.wheels[0] if not car_options.wheels.is_empty() else null)

	func has_wheel(wheel_id: String) -> bool:
		return _wheels_by_id.has(wheel_id)

	func get_wheel_ids() -> PackedStringArray:
		return _wheel_ids

	func get_wheel_size(size_id: String) -> WheelSizeMeta:
		var clean := size_id.strip_edges().to_lower()
		if _wheel_sizes_by_id.has(clean):
			return _wheel_sizes_by_id[clean]
		return _wheel_sizes_by_id.get("stock", car_options.wheel_sizes[0] if not car_options.wheel_sizes.is_empty() else null)

	func has_wheel_size(size_id: String) -> bool:
		return _wheel_sizes_by_id.has(size_id.strip_edges().to_lower())

	func resolve_wheel_size_id(size_id: String) -> String:
		var clean := size_id.strip_edges().to_lower()
		if not clean.is_empty() and _wheel_sizes_by_id.has(clean):
			return clean
		return "stock"

	func get_wheel_size_ids() -> PackedStringArray:
		return _wheel_size_ids

	func get_emergency_gear(gear_id: String) -> EmergencyGearMeta:
		if _emergency_gear_by_id.has(gear_id):
			return _emergency_gear_by_id[gear_id]
		return _emergency_gear_by_id.get("none", car_options.emergency_gear[0] if not car_options.emergency_gear.is_empty() else null)

	func has_emergency_gear(gear_id: String) -> bool:
		return _emergency_gear_by_id.has(gear_id)

	func get_emergency_gear_ids() -> PackedStringArray:
		return _emergency_gear_ids

	func has_ai_role(role_id: String) -> bool:
		return _ai_roles_by_id.has(role_id)

	func resolve_ai_role_id(role_id: String) -> String:
		var clean := role_id.strip_edges().to_lower()
		if clean.is_empty():
			return "auto"
		if _ai_role_aliases_by_lower.has(clean):
			return _ai_role_aliases_by_lower[clean]
		return "auto"

	func get_ai_role(role_id: String) -> AiRoleMeta:
		var resolved := resolve_ai_role_id(role_id)
		if _ai_roles_by_id.has(resolved):
			return _ai_roles_by_id[resolved]
		return _ai_roles_by_id.get("auto", ai_roles[0] if not ai_roles.is_empty() else null)

	func get_ai_role_ids() -> PackedStringArray:
		return _ai_role_ids

	func get_fleet(fleet_id: String) -> FleetMeta:
		if _fleets_by_id.has(fleet_id):
			return _fleets_by_id[fleet_id]
		return _fleets_by_id.get("rainbow", fleets[0] if not fleets.is_empty() else null)

	func has_fleet(fleet_id: String) -> bool:
		return _fleets_by_id.has(fleet_id)

	func get_fleet_ids() -> PackedStringArray:
		return _fleet_ids

	func get_sound_pack(pack_id: String) -> SoundPackMeta:
		if _sound_packs_by_id.has(pack_id):
			return _sound_packs_by_id[pack_id]
		return _sound_packs_by_id.get("plastic-toy", sound_packs[0] if not sound_packs.is_empty() else null)

	func has_sound_pack(pack_id: String) -> bool:
		return _sound_packs_by_id.has(pack_id)

	func get_sound_pack_ids() -> PackedStringArray:
		return _sound_pack_ids

	func get_physics_profile(profile_id: String) -> PhysicsProfileMeta:
		if _physics_profiles_by_id.has(profile_id):
			return _physics_profiles_by_id[profile_id]
		return _physics_profiles_by_id.get("classic", physics_profiles[0] if not physics_profiles.is_empty() else null)

	func has_physics_profile(profile_id: String) -> bool:
		return _physics_profiles_by_id.has(profile_id)

	func get_look_theme(theme_id: String) -> LookThemeMeta:
		if _look_themes_by_id.has(theme_id):
			return _look_themes_by_id[theme_id]
		return _look_themes_by_id.get("bright-toybox", look_themes[0] if not look_themes.is_empty() else null)

	func has_look_theme(theme_id: String) -> bool:
		return _look_themes_by_id.has(theme_id)

	func get_default_look_theme_for_lighting(lighting: String) -> LookThemeMeta:
		var mapped_id := str(defaults.default_look_theme_by_lighting.get(lighting, ""))
		if not mapped_id.is_empty() and _look_themes_by_id.has(mapped_id):
			return _look_themes_by_id[mapped_id]
		for lt in look_themes:
			if lt != null and lt.lighting_mode == lighting:
				return lt
		return look_themes[0] if not look_themes.is_empty() else null

	func get_toy_box(toy_box_id: String) -> ToyBoxMeta:
		if _toy_boxes_by_id.has(toy_box_id):
			return _toy_boxes_by_id[toy_box_id]
		return null

	func has_toy_box(toy_box_id: String) -> bool:
		return _toy_boxes_by_id.has(toy_box_id)


static var _cached_catalog: SceneCatalogData = null
static var _cached_path: String = ""


static func clamp_sim_speed(val: Variant, fallback: float = DEFAULT_SIM_SPEED) -> float:
	if val is float:
		var f := val as float
		return clampf(f, SIM_SPEED_MIN, SIM_SPEED_MAX) if is_finite(f) else clampf(fallback, SIM_SPEED_MIN, SIM_SPEED_MAX)
	if val is int:
		return clampf(float(val as int), SIM_SPEED_MIN, SIM_SPEED_MAX)
	return clampf(fallback, SIM_SPEED_MIN, SIM_SPEED_MAX)


static func clamp_track_width_meters(width_m: float, catalog: SceneCatalogData = null) -> float:
	var min_w := MIN_TRACK_WIDTH_M
	var max_w := MAX_TRACK_WIDTH_M
	var fallback := 9.8
	if catalog != null:
		if not catalog.width_buckets.is_empty():
			min_w = catalog.width_buckets[0].min_meters
			max_w = catalog.width_buckets[catalog.width_buckets.size() - 1].max_meters
		fallback = float(catalog.defaults.track.get("widthMeters", 9.8))
	if not is_finite(width_m):
		return fallback
	return roundf(clampf(width_m, min_w, max_w) * 100.0) * 0.01


static func clamp_car_width_meters(car_width_m: float, catalog: SceneCatalogData = null) -> float:
	var min_w := MIN_CAR_WIDTH_M
	var max_w := MAX_CAR_WIDTH_M
	var fallback := BASE_CAR_WIDTH_M
	if catalog != null:
		if not catalog.car_size_buckets.is_empty():
			min_w = catalog.car_size_buckets[0].min_meters
			max_w = catalog.car_size_buckets[catalog.car_size_buckets.size() - 1].max_meters
		fallback = catalog.defaults.car_width_meters
	if not is_finite(car_width_m):
		return fallback
	return roundf(clampf(car_width_m, min_w, max_w) * 100.0) * 0.01


static func load_catalog(path: String = DEFAULT_CATALOG_PATH, use_cache: bool = true) -> SceneCatalogData:
	if use_cache and _cached_catalog != null and _cached_path == path:
		return _cached_catalog

	var parsed := _read_json_dict(path)
	var catalog: SceneCatalogData
	if parsed.is_empty():
		catalog = create_default_catalog()
	else:
		catalog = parse_catalog_dict(parsed)

	if use_cache:
		_cached_catalog = catalog
		_cached_path = path
	return catalog


static func clear_cache() -> void:
	_cached_catalog = null
	_cached_path = ""


static func resolve_finale_binding(
	stage_id: String,
	finale_id: String,
	catalog: SceneCatalogData = null
) -> String:
	var active_catalog := catalog if catalog != null else load_catalog()
	return active_catalog.resolve_finale_binding(stage_id, finale_id)


static func parse_catalog_dict(raw: Dictionary) -> SceneCatalogData:
	var catalog := SceneCatalogData.new()
	var sv: Variant = raw.get("schemaVersion", 6)
	if sv is int:
		catalog.schema_version = maxi(1, sv as int)
	elif sv is float and is_finite(sv as float):
		catalog.schema_version = maxi(1, roundi(sv as float))

	var raw_defaults: Variant = raw.get("defaults", null)
	if raw_defaults is Dictionary:
		catalog.defaults = _parse_defaults(raw_defaults as Dictionary)

	for item in _to_dict_array(raw.get("stages", [])):
		var st := _parse_stage(item)
		if st != null:
			catalog.stages.append(st)

	for item in _to_dict_array(raw.get("trackTypes", [])):
		var tt := _parse_track_type(item)
		if tt != null:
			catalog.track_types.append(tt)

	for item in _to_dict_array(raw.get("topologies", [])):
		var t := _parse_topology(item)
		if t != null:
			catalog.topologies.append(t)

	for item in _to_dict_array(raw.get("trackStyles", [])):
		var s := _parse_track_style(item)
		if s != null:
			catalog.track_styles.append(s)

	for item in _to_dict_array(raw.get("lengthBuckets", [])):
		var lb := _parse_length_bucket(item)
		if lb != null:
			catalog.length_buckets.append(lb)

	for item in _to_dict_array(raw.get("widthBuckets", [])):
		var wb := _parse_width_bucket(item)
		if wb != null:
			catalog.width_buckets.append(wb)

	for item in _to_dict_array(raw.get("carSizeBuckets", [])):
		var cb := _parse_car_size_bucket(item)
		if cb != null:
			catalog.car_size_buckets.append(cb)

	for item in _to_dict_array(raw.get("elevations", [])):
		var em := _parse_elevation(item)
		if em != null:
			catalog.elevations.append(em)

	for item in _to_dict_array(raw.get("events", [])):
		var ev := _parse_event(item)
		if ev != null:
			catalog.events.append(ev)

	for item in _to_dict_array(raw.get("finales", [])):
		var fn := _parse_finale(item)
		if fn != null:
			catalog.finales.append(fn)

	for item in _to_dict_array(raw.get("chassis", [])):
		var ch := _parse_chassis(item)
		if ch != null:
			catalog.chassis.append(ch)

	for item in _to_dict_array(raw.get("aiRoles", [])):
		var role := _parse_ai_role(item)
		if role != null:
			catalog.ai_roles.append(role)

	var raw_car_opts: Variant = raw.get("carOptions", null)
	if raw_car_opts is Dictionary:
		catalog.car_options = _parse_car_options(raw_car_opts as Dictionary)

	for item in _to_dict_array(raw.get("fleets", [])):
		var fl := _parse_fleet(item)
		if fl != null:
			catalog.fleets.append(fl)

	for item in _to_dict_array(raw.get("soundPacks", [])):
		var sp := _parse_sound_pack(item)
		if sp != null:
			catalog.sound_packs.append(sp)

	for item in _to_dict_array(raw.get("physicsProfiles", [])):
		var pp := _parse_physics_profile(item)
		if pp != null:
			catalog.physics_profiles.append(pp)

	for item in _to_dict_array(raw.get("lookThemes", [])):
		var lt := _parse_look_theme(item)
		if lt != null:
			catalog.look_themes.append(lt)

	for item in _to_dict_array(raw.get("toyBoxes", [])):
		var tb := _parse_toy_box(item)
		if tb != null:
			catalog.toy_boxes.append(tb)

	if catalog.stages.is_empty() or catalog.events.is_empty() or catalog.finales.is_empty() or catalog.track_types.is_empty():
		var fallback := create_default_catalog()
		if catalog.stages.is_empty():
			catalog.stages = fallback.stages
		if catalog.track_types.is_empty():
			catalog.track_types = fallback.track_types
		if catalog.topologies.is_empty():
			catalog.topologies = fallback.topologies
		if catalog.track_styles.is_empty():
			catalog.track_styles = fallback.track_styles
		if catalog.length_buckets.is_empty():
			catalog.length_buckets = fallback.length_buckets
		if catalog.width_buckets.is_empty():
			catalog.width_buckets = fallback.width_buckets
		if catalog.car_size_buckets.is_empty():
			catalog.car_size_buckets = fallback.car_size_buckets
		if catalog.elevations.is_empty():
			catalog.elevations = fallback.elevations
		if catalog.events.is_empty():
			catalog.events = fallback.events
		if catalog.finales.is_empty():
			catalog.finales = fallback.finales
		if catalog.chassis.is_empty():
			catalog.chassis = fallback.chassis
		if catalog.ai_roles.is_empty():
			catalog.ai_roles = fallback.ai_roles
		if catalog.car_options.liveries.is_empty():
			catalog.car_options = fallback.car_options
		if catalog.fleets.is_empty():
			catalog.fleets = fallback.fleets
		if catalog.sound_packs.is_empty():
			catalog.sound_packs = fallback.sound_packs
		if catalog.physics_profiles.is_empty():
			catalog.physics_profiles = fallback.physics_profiles
		if catalog.look_themes.is_empty():
			catalog.look_themes = fallback.look_themes
		if catalog.toy_boxes.is_empty():
			catalog.toy_boxes = fallback.toy_boxes

	catalog.rebuild_indexes()
	return catalog


## Minimal emergency fallback used ONLY if res://assets/contracts/scene-catalog.json
## cannot be opened from disk. Real runtime always loads the JSON contract directly.
static func create_default_catalog() -> SceneCatalogData:
	var catalog := SceneCatalogData.new()
	catalog.schema_version = 6

	var over_sea := StageMeta.new()
	over_sea.id = DEFAULT_STAGE_ID
	over_sea.name = "Over Sea"
	over_sea.category = "open"
	over_sea.capabilities = PackedStringArray(["open-water", "sky-open", "outdoor", "unbounded"])
	over_sea.default_lighting = "day"
	over_sea.max_width = "mega"
	over_sea.recommended_finales = PackedStringArray(["water-splash", "photoshoot-stop", "shelf-slot", "none"])
	catalog.stages.append(over_sea)

	var plastic := TrackTypeMeta.new()
	plastic.id = DEFAULT_TRACK_TYPE_ID
	plastic.name = "Toy Plastic Track"
	plastic.subtitle = "Translucent snap-fit die-cast race track with raised side rails"
	plastic.badge = "Classic Toy"
	plastic.traits = PackedStringArray(["supports-hazards", "supports-loops", "supports-jumps", "supports-gaps", "supports-tinting", "supports-clear"])
	plastic.supported_hazards = PackedStringArray(["open_edge", "booster_gate", "oil_slick", "sweeper_gate"])
	plastic.default_rail_height_meters = 0.36
	plastic.default_track_config = {"clearTrack": false, "trackOpacity": 0.42, "trackColor": "#E87A3E"}
	catalog.track_types.append(plastic)

	for tspec in [
		["sprint", "Sprint", PackedStringArray(["ribbon", "has-finale", "single-run"]), "downhill"],
		["circuit", "Circuit", PackedStringArray(["ribbon", "has-finale", "looping"]), "rolling"],
		["endless", "Endless", PackedStringArray(["ribbon", "infinite"]), "rolling"],
	]:
		var t := TopologyMeta.new()
		t.id = tspec[0]
		t.name = tspec[1]
		t.traits = tspec[2]
		t.default_elevation = tspec[3]
		catalog.topologies.append(t)

	var mixed := TrackStyleMeta.new()
	mixed.id = "mixed"
	mixed.name = "Mixed"
	mixed.traits = PackedStringArray(["has-jumps", "has-loops", "has-turns", "has-gaps"])
	catalog.track_styles.append(mixed)

	for spec in [
		["short", "Short", 120, 240, 190],
		["medium", "Medium", 240, 440, 340],
		["long", "Long", 440, 650, 540],
		["marathon", "Marathon", 650, 1000, 800],
	]:
		var lb := LengthBucketMeta.new()
		lb.id = spec[0]
		lb.name = spec[1]
		lb.min_meters = spec[2]
		lb.max_meters = spec[3]
		lb.default_meters = spec[4]
		catalog.length_buckets.append(lb)

	for spec in [
		["single", "Single", 1.4, 2.8, 1.4],
		["narrow", "Narrow", 2.8, 5.0, 4.2],
		["medium", "Medium", 5.0, 8.4, 7.0],
		["wide", "Wide", 8.4, 12.6, 9.8],
		["mega", "Mega", 12.6, 16.0, 14.0],
	]:
		var wb := WidthBucketMeta.new()
		wb.id = spec[0]
		wb.name = spec[1]
		wb.min_meters = spec[2]
		wb.max_meters = spec[3]
		wb.default_meters = spec[4]
		catalog.width_buckets.append(wb)

	for spec in [
		["micro", "Micro", 0.5, 0.45, 0.6],
		["classic", "Classic", 0.72, 0.6, 0.88],
		["big", "Big", 1.05, 0.88, 1.22],
		["giant", "Giant", 1.4, 1.22, 1.8],
	]:
		var cb := CarSizeBucketMeta.new()
		cb.id = spec[0]
		cb.name = spec[1]
		cb.width_meters = spec[2]
		cb.min_meters = spec[3]
		cb.max_meters = spec[4]
		catalog.car_size_buckets.append(cb)

	for id_name in [["downhill", "Downhill"], ["rolling", "Rolling"], ["flat", "Flat"]]:
		var em := ElevationMeta.new()
		em.id = id_name[0]
		em.name = id_name[1]
		catalog.elevations.append(em)

	var race := EventMeta.new()
	race.id = DEFAULT_EVENT_ID
	race.name = "Pack Race"
	race.topology = "sprint"
	race.envelope = {"finale": "not [none]", "defaultFinale": DEFAULT_FINALE_ID, "carCount": "1..16"}
	race.hud = PackedStringArray(["standard"])
	catalog.events.append(race)

	var splash := FinaleMeta.new()
	splash.id = DEFAULT_FINALE_ID
	splash.name = "Water Splash"
	splash.tier = "natural"
	splash.traits = PackedStringArray(["chaotic", "launch-endcap"])
	splash.native_capability = "open-water"
	splash.adaptive_rig_id = "water-canister"
	catalog.finales.append(splash)

	var none_fin := FinaleMeta.new()
	none_fin.id = NONE_FINALE_ID
	none_fin.name = "No Finale"
	none_fin.tier = "natural"
	catalog.finales.append(none_fin)

	var ch := ChassisMeta.new()
	ch.id = "twin-mill"
	ch.name = "Twin-Mill"
	ch.short_label = "Twin-Mill"
	ch.tags = PackedStringArray(["racer", "muscle", "street"])
	ch.default_slot = {
		"name": "Blaze Twin",
		"chassis": "twin-mill",
		"paintHex": "#D91E36",
		"accentHex": "#FFFFFF",
		"livery": "flames",
		"wheels": "redline",
		"emergencyGear": "none",
	}
	catalog.chassis.append(ch)

	var liv := LiveryMeta.new()
	liv.id = "clean"
	liv.label = "Clean"
	catalog.car_options.liveries.append(liv)

	var wh := WheelMeta.new()
	wh.id = "chrome-5spoke"
	wh.label = "5-Spoke"
	catalog.car_options.wheels.append(wh)

	for ws_spec in [["stock", "Stock"], ["equal", "Equal"], ["staggered", "Big Rear"], ["oversized", "Big All"]]:
		var ws := WheelSizeMeta.new()
		ws.id = ws_spec[0]
		ws.label = ws_spec[1]
		catalog.car_options.wheel_sizes.append(ws)

	var eg := EmergencyGearMeta.new()
	eg.id = "none"
	eg.label = "Off"
	catalog.car_options.emergency_gear.append(eg)

	for role_spec in [
		["auto", "Auto", PackedStringArray()],
		["racer", "Racer", PackedStringArray(["neutral"])],
		["pursuer", "Pursuer", PackedStringArray(["cop"])],
		["evader", "Evader", PackedStringArray()],
		["drifter", "Drifter", PackedStringArray()],
		["overtaker", "Overtaker", PackedStringArray()],
		["aggressive", "Aggressive", PackedStringArray()],
	]:
		var role := AiRoleMeta.new()
		role.id = role_spec[0]
		role.label = role_spec[1]
		role.aliases = role_spec[2]
		catalog.ai_roles.append(role)

	var fl := FleetMeta.new()
	fl.id = "rainbow"
	fl.name = "Rainbow HotWheels"
	fl.recipe = {"mode": "rival-cars"}
	catalog.fleets.append(fl)

	var sp := SoundPackMeta.new()
	sp.id = "plastic-toy"
	sp.name = "Plastic Toy Track"
	sp.short_label = "Toy"
	catalog.sound_packs.append(sp)

	var pp := PhysicsProfileMeta.new()
	pp.id = "classic"
	pp.name = "Classic Toy"
	catalog.physics_profiles.append(pp)

	var lt := LookThemeMeta.new()
	lt.id = "bright-toybox"
	lt.name = "Bright Toy-Box"
	lt.lighting_mode = "day"
	lt.track_visual_hints = {"clearTrack": false}
	catalog.look_themes.append(lt)

	var tb := ToyBoxMeta.new()
	tb.id = "rainbow-classic"
	tb.name = "Rainbow Toy Box"
	catalog.toy_boxes.append(tb)

	catalog.rebuild_indexes()
	return catalog


static func _parse_defaults(d: Dictionary) -> DefaultsCatalog:
	var out := DefaultsCatalog.new()
	var wt := _clean_str(d.get("windowTintHex", DEFAULT_WINDOW_TINT_HEX))
	if not wt.is_empty():
		out.window_tint_hex = wt
	var cw_v: Variant = d.get("carWidthMeters", BASE_CAR_WIDTH_M)
	if cw_v is float or cw_v is int:
		out.car_width_meters = clampf(float(cw_v), MIN_CAR_WIDTH_M, MAX_CAR_WIDTH_M)
	var theme_map: Variant = d.get("defaultLookThemeByLighting", null)
	if theme_map is Dictionary:
		out.default_look_theme_by_lighting = (theme_map as Dictionary).duplicate(true)
	var phys: Variant = d.get("physics", null)
	if phys is Dictionary:
		out.physics = (phys as Dictionary).duplicate(true)
	var vis: Variant = d.get("visuals", null)
	if vis is Dictionary:
		out.visuals = (vis as Dictionary).duplicate(true)
	var tr: Variant = d.get("track", null)
	if tr is Dictionary:
		out.track = (tr as Dictionary).duplicate(true)
	var cc: Variant = d.get("customCamera", null)
	if cc is Dictionary:
		out.custom_camera = (cc as Dictionary).duplicate(true)
	var sc: Variant = d.get("scene", null)
	if sc is Dictionary:
		out.scene = (sc as Dictionary).duplicate(true)
	return out


static func _parse_track_type(d: Dictionary) -> TrackTypeMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var tt := TrackTypeMeta.new()
	tt.id = id_str
	tt.name = _clean_str(d.get("name", id_str))
	tt.subtitle = _clean_str(d.get("subtitle", ""))
	tt.badge = _clean_str(d.get("badge", ""))
	tt.traits = _to_string_array(d.get("traits", []))
	tt.supported_hazards = _to_string_array(d.get("supportedHazards", []))
	tt.allowed_topologies = d.get("allowedTopologies", "any")
	tt.allowed_track_styles = d.get("allowedTrackStyles", "any")
	tt.allowed_widths = d.get("allowedWidths", "any")
	tt.allowed_elevations = d.get("allowedElevations", "any")
	tt.max_bank_deg = float(d.get("maxBankDeg", 65.0))
	tt.cross_section = _clean_str(d.get("crossSection", "flat"))
	if tt.cross_section.is_empty():
		tt.cross_section = "flat"
	tt.default_rail_height_meters = clampf(float(d.get("defaultRailHeightMeters", 0.36)), MIN_RAIL_HEIGHT_M, MAX_RAIL_HEIGHT_M)
	tt.ceiling_height_meters = maxf(0.0, float(d.get("ceilingHeightMeters", 0.0)))
	var bias_v: Variant = d.get("autoCameraBias", {})
	tt.auto_camera_bias = (bias_v as Dictionary).duplicate(true) if bias_v is Dictionary else {}
	var cfg_v: Variant = d.get("defaultTrackConfig", {})
	tt.default_track_config = (cfg_v as Dictionary).duplicate(true) if cfg_v is Dictionary else {}
	var tun_v: Variant = d.get("tunables", [])
	tt.tunables = (tun_v as Array).duplicate(true) if tun_v is Array else []
	return tt


static func _parse_topology(d: Dictionary) -> TopologyMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var t := TopologyMeta.new()
	t.id = id_str
	t.name = _clean_str(d.get("name", id_str))
	t.traits = _to_string_array(d.get("traits", []))
	t.default_elevation = _clean_str(d.get("defaultElevation", "downhill"))
	t.description = _clean_str(d.get("description", ""))
	return t


static func _parse_track_style(d: Dictionary) -> TrackStyleMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var s := TrackStyleMeta.new()
	s.id = id_str
	s.name = _clean_str(d.get("name", id_str))
	s.subtitle = _clean_str(d.get("subtitle", ""))
	s.badge = _clean_str(d.get("badge", ""))
	s.traits = _to_string_array(d.get("traits", []))
	var bias_v: Variant = d.get("autoCameraBias", {})
	s.auto_camera_bias = (bias_v as Dictionary).duplicate(true) if bias_v is Dictionary else {}
	return s


static func _parse_length_bucket(d: Dictionary) -> LengthBucketMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var lb := LengthBucketMeta.new()
	lb.id = id_str
	lb.name = _clean_str(d.get("name", id_str))
	lb.min_meters = int(round(float(d.get("minMeters", 240))))
	lb.max_meters = int(round(float(d.get("maxMeters", 440))))
	lb.default_meters = int(round(float(d.get("defaultMeters", 340))))
	return lb


static func _parse_width_bucket(d: Dictionary) -> WidthBucketMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var wb := WidthBucketMeta.new()
	wb.id = id_str
	wb.name = _clean_str(d.get("name", id_str))
	wb.min_meters = float(d.get("minMeters", MIN_TRACK_WIDTH_M))
	wb.max_meters = float(d.get("maxMeters", MAX_TRACK_WIDTH_M))
	wb.default_meters = float(d.get("defaultMeters", 9.8))
	return wb


static func _parse_car_size_bucket(d: Dictionary) -> CarSizeBucketMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var cb := CarSizeBucketMeta.new()
	cb.id = id_str
	cb.name = _clean_str(d.get("name", id_str))
	cb.width_meters = float(d.get("widthMeters", BASE_CAR_WIDTH_M))
	cb.min_meters = float(d.get("minMeters", MIN_CAR_WIDTH_M))
	cb.max_meters = float(d.get("maxMeters", MAX_CAR_WIDTH_M))
	return cb


static func _parse_elevation(d: Dictionary) -> ElevationMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var em := ElevationMeta.new()
	em.id = id_str
	em.name = _clean_str(d.get("name", id_str))
	em.description = _clean_str(d.get("description", ""))
	return em


static func _parse_stage(d: Dictionary) -> StageMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var st := StageMeta.new()
	st.id = id_str
	st.name = _clean_str(d.get("name", id_str))
	st.category = _clean_str(d.get("category", "open"))
	st.capabilities = _to_string_array(d.get("capabilities", []))
	st.default_lighting = _clean_str(d.get("defaultLighting", "day"))
	st.allowed_topologies = d.get("allowedTopologies", "any")
	st.allowed_elevations = d.get("allowedElevations", "any")
	st.max_width = _clean_str(d.get("maxWidth", "wide"))
	st.recommended_finales = _to_string_array(d.get("recommendedFinales", []))
	var bias_v: Variant = d.get("autoCameraBias", {})
	st.auto_camera_bias = (bias_v as Dictionary).duplicate(true) if bias_v is Dictionary else {}
	st.tags = _to_string_array(d.get("tags", []))
	return st


static func _parse_event(d: Dictionary) -> EventMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var ev := EventMeta.new()
	ev.id = id_str
	ev.name = _clean_str(d.get("name", id_str))
	ev.topology = _clean_str(d.get("topology", "sprint"))
	ev.tags = _to_string_array(d.get("tags", []))
	var manual_v: Variant = d.get("supportsManualDrive", true)
	ev.supports_manual_drive = bool(manual_v) if manual_v is bool else true
	var env_v: Variant = d.get("envelope", {})
	ev.envelope = (env_v as Dictionary).duplicate(true) if env_v is Dictionary else {}
	var cg_v: Variant = d.get("castGroups", [])
	ev.cast_groups = (cg_v as Array).duplicate(true) if cg_v is Array else []
	ev.placement = _clean_str(d.get("placement", "centered-grid"))
	ev.start_state = _clean_str(d.get("startState", "standing"))
	ev.takeoff = _clean_str(d.get("takeoff", "simultaneous"))
	ev.boundaries = _clean_str(d.get("boundaries", "inherit"))
	ev.oob = _clean_str(d.get("oob", "respawn"))
	ev.collisions = _clean_str(d.get("collisions", "standard-bounce"))
	ev.hazards = _clean_str(d.get("hazards", "none"))
	ev.finish_trigger = _clean_str(d.get("finishTrigger", "cross-line"))
	ev.periodic_elimination = _clean_str(d.get("periodicElimination", "none"))
	ev.round_end = _clean_str(d.get("roundEnd", "all-done"))
	ev.scoring = _clean_str(d.get("scoring", "race-order"))
	ev.camera_focus = _clean_str(d.get("cameraFocus", "pack-or-player"))
	var bias_v: Variant = d.get("autoCameraBias", {})
	ev.auto_camera_bias = (bias_v as Dictionary).duplicate(true) if bias_v is Dictionary else {}
	ev.hud = _to_string_array(d.get("hud", ["standard"]))
	var cfg_v: Variant = d.get("defaultRuleConfig", {})
	ev.default_rule_config = (cfg_v as Dictionary).duplicate(true) if cfg_v is Dictionary else {}
	var tun_v: Variant = d.get("tunables", [])
	ev.tunables = (tun_v as Array).duplicate(true) if tun_v is Array else []
	return ev


static func _parse_finale(d: Dictionary) -> FinaleMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var fn := FinaleMeta.new()
	fn.id = id_str
	fn.name = _clean_str(d.get("name", id_str))
	fn.tier = _clean_str(d.get("tier", "natural"))
	fn.traits = _to_string_array(d.get("traits", []))
	fn.native_capability = _clean_str(d.get("nativeCapability", ""))
	fn.adaptive_rig_id = _clean_str(d.get("adaptiveRigId", ""))
	var cfg_v: Variant = d.get("defaultFinaleConfig", {})
	fn.default_finale_config = (cfg_v as Dictionary).duplicate(true) if cfg_v is Dictionary else {}
	return fn


static func _parse_chassis(d: Dictionary) -> ChassisMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var ch := ChassisMeta.new()
	ch.id = id_str
	ch.name = _clean_str(d.get("name", id_str))
	ch.short_label = _clean_str(d.get("shortLabel", ch.name))
	ch.note = _clean_str(d.get("note", ""))
	ch.category = _clean_str(d.get("category", "racer"))
	ch.tags = _to_string_array(d.get("tags", []))
	var phys_v: Variant = d.get("physics", null)
	if phys_v is Dictionary:
		var pd := phys_v as Dictionary
		ch.physics.mass = float(pd.get("mass", 1.0))
		ch.physics.drag = float(pd.get("drag", 0.0064))
		ch.physics.downforce = float(pd.get("downforce", 0.012))
		ch.physics.grip = float(pd.get("grip", 1.0))
	var ds_v: Variant = d.get("defaultSlot", null)
	if ds_v is Dictionary:
		ch.default_slot = (ds_v as Dictionary).duplicate(true)
	return ch


static func _parse_ai_role(d: Dictionary) -> AiRoleMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var role := AiRoleMeta.new()
	role.id = id_str
	role.label = _clean_str(d.get("label", id_str))
	role.description = _clean_str(d.get("description", ""))
	role.aliases = _to_string_array(d.get("aliases", []))
	return role


static func _parse_car_options(d: Dictionary) -> CarOptionsCatalog:
	var out := CarOptionsCatalog.new()
	for item in _to_dict_array(d.get("liveries", [])):
		var id_str := _clean_str(item.get("id", ""))
		if id_str.is_empty():
			continue
		var lv := LiveryMeta.new()
		lv.id = id_str
		lv.label = _clean_str(item.get("label", id_str))
		lv.styled = bool(item.get("styled", false))
		out.liveries.append(lv)

	for item in _to_dict_array(d.get("wheels", [])):
		var id_str := _clean_str(item.get("id", ""))
		if id_str.is_empty():
			continue
		var wh := WheelMeta.new()
		wh.id = id_str
		wh.label = _clean_str(item.get("label", id_str))
		out.wheels.append(wh)

	for item in _to_dict_array(d.get("wheelSizes", [])):
		var id_str := _clean_str(item.get("id", "")).to_lower()
		if id_str.is_empty():
			continue
		var ws := WheelSizeMeta.new()
		ws.id = id_str
		ws.label = _clean_str(item.get("label", id_str))
		out.wheel_sizes.append(ws)
	if out.wheel_sizes.is_empty():
		for ws_spec in [["stock", "Stock"], ["equal", "Equal"], ["staggered", "Big Rear"], ["oversized", "Big All"]]:
			var ws := WheelSizeMeta.new()
			ws.id = ws_spec[0]
			ws.label = ws_spec[1]
			out.wheel_sizes.append(ws)

	for item in _to_dict_array(d.get("emergencyGear", [])):
		var id_str := _clean_str(item.get("id", ""))
		if id_str.is_empty():
			continue
		var eg := EmergencyGearMeta.new()
		eg.id = id_str
		eg.label = _clean_str(item.get("label", id_str))
		eg.lightbar = _clean_str(item.get("lightbar", "none"))
		eg.siren_kind = _clean_str(item.get("sirenKind", "none"))
		out.emergency_gear.append(eg)

	var palettes_v: Variant = d.get("palettes", null)
	if palettes_v is Dictionary:
		var pd := palettes_v as Dictionary
		out.paint_palette = _to_dict_array(pd.get("paint", []))
		out.accent_palette = _to_dict_array(pd.get("accent", []))

	var player_v: Variant = d.get("defaultPlayerCar", null)
	if player_v is Dictionary:
		out.default_player_car = (player_v as Dictionary).duplicate(true)

	out.rival_cars = _to_dict_array(d.get("rivalCars", []))

	var pools_v: Variant = d.get("presetPools", null)
	if pools_v is Dictionary:
		var pools_dict := pools_v as Dictionary
		for key in pools_dict.keys():
			out.preset_pools[str(key)] = _to_dict_array(pools_dict[key])

	return out


static func _parse_fleet(d: Dictionary) -> FleetMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var fl := FleetMeta.new()
	fl.id = id_str
	fl.name = _clean_str(d.get("name", id_str))
	fl.subtitle = _clean_str(d.get("subtitle", ""))
	fl.tags = _to_string_array(d.get("tags", []))
	fl.has_sirens = bool(d.get("hasSirens", false))
	var rec_v: Variant = d.get("recipe", {})
	fl.recipe = (rec_v as Dictionary).duplicate(true) if rec_v is Dictionary else {}
	return fl


static func _parse_sound_pack(d: Dictionary) -> SoundPackMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var sp := SoundPackMeta.new()
	sp.id = id_str
	sp.name = _clean_str(d.get("name", id_str))
	sp.short_label = _clean_str(d.get("shortLabel", sp.name))
	sp.description = _clean_str(d.get("description", ""))
	sp.tags = _to_string_array(d.get("tags", []))
	return sp


static func _parse_physics_profile(d: Dictionary) -> PhysicsProfileMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var pp := PhysicsProfileMeta.new()
	pp.id = id_str
	pp.name = _clean_str(d.get("name", id_str))
	pp.description = _clean_str(d.get("description", ""))
	pp.tags = _to_string_array(d.get("tags", []))
	var val_v: Variant = d.get("values", {})
	pp.values = (val_v as Dictionary).duplicate(true) if val_v is Dictionary else {}
	return pp


static func _parse_look_theme(d: Dictionary) -> LookThemeMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var lt := LookThemeMeta.new()
	lt.id = id_str
	lt.name = _clean_str(d.get("name", id_str))
	lt.lighting_mode = _clean_str(d.get("lightingMode", "day"))
	lt.tags = _to_string_array(d.get("tags", []))
	var val_v: Variant = d.get("values", {})
	lt.values = (val_v as Dictionary).duplicate(true) if val_v is Dictionary else {}
	var hints_v: Variant = d.get("trackVisualHints", {})
	lt.track_visual_hints = (hints_v as Dictionary).duplicate(true) if hints_v is Dictionary else {}
	return lt


static func _parse_toy_box(d: Dictionary) -> ToyBoxMeta:
	var id_str := _clean_str(d.get("id", ""))
	if id_str.is_empty():
		return null
	var tb := ToyBoxMeta.new()
	tb.id = id_str
	tb.name = _clean_str(d.get("name", id_str))
	tb.description = _clean_str(d.get("description", ""))
	tb.tags = _to_string_array(d.get("tags", []))
	tb.fleet_id = _clean_str(d.get("fleetId", "rainbow"))
	tb.car_count = clampi(int(round(float(d.get("carCount", 6)))), 1, 16)
	tb.car_size = _clean_str(d.get("carSize", "classic"))
	if tb.car_size.is_empty():
		tb.car_size = "classic"
	tb.sound_pack_id = _clean_str(d.get("soundPackId", "plastic-toy"))
	tb.physics_profile_id = _clean_str(d.get("physicsProfileId", "classic"))
	tb.look_theme_id = _clean_str(d.get("lookThemeId", "bright-toybox"))
	tb.camera_mode = _clean_str(d.get("cameraMode", "auto"))
	tb.siren_mode = _clean_str(d.get("sirenMode", "smart"))
	tb.emergency_lights_enabled = bool(d.get("emergencyLightsEnabled", true))
	tb.sim_speed = clamp_sim_speed(d.get("simSpeed", DEFAULT_SIM_SPEED))
	tb.custom_fleet_slots = _to_dict_array(d.get("customFleetSlots", []))
	return tb


static func _clean_str(val: Variant) -> String:
	if val is String:
		return (val as String).strip_edges()
	return ""


static func _to_string_array(val: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if val is Array:
		for item in val as Array:
			if item is String:
				var s := (item as String).strip_edges()
				if not s.is_empty():
					out.append(s)
	return out


static func _to_dict_array(val: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if val is Array:
		for item in val as Array:
			if item is Dictionary:
				out.append((item as Dictionary).duplicate(true))
	return out


static func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	return parsed as Dictionary if parsed is Dictionary else {}

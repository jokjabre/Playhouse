class_name HazardRegistry extends RefCounted
## Plug-and-play registry mapping hazard kind IDs to HazardDef instances.
## Built-in hazards: "hole" (big multi-lane fall-through), "broken_left", "broken_right".

static var _defs: Dictionary[String, HazardDef] = {}
static var _ordered_defs: Array[HazardDef] = []
static var _initialized: bool = false


static func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	register(BrokenSideHazard.new(true))
	register(BrokenSideHazard.new(false))
	register(BigHoleHazard.new())


static func register(def: HazardDef) -> void:
	_ensure_initialized()
	if def == null or def.id.is_empty():
		return
	var existed: bool = _defs.has(def.id)
	_defs[def.id] = def
	if not existed:
		_ordered_defs.append(def)
	else:
		for i in range(_ordered_defs.size()):
			if _ordered_defs[i].id == def.id:
				_ordered_defs[i] = def
				break


static func get_def(kind: String) -> HazardDef:
	_ensure_initialized()
	return _defs.get(kind, null)


static func get_all_defs() -> Array[HazardDef]:
	_ensure_initialized()
	return _ordered_defs


static func has_kind(kind: String) -> bool:
	_ensure_initialized()
	return _defs.has(kind)


static func is_cutout_kind(kind: String) -> bool:
	var def := get_def(kind)
	return def != null and def.is_cutout()

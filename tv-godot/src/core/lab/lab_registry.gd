class_name LabRegistry extends RefCounted
## Static registry mapping Scenario Lab fixture IDs to factory callables.
## Uses static method Callables (no anonymous lambdas in static vars per Godot 4.4 rule).

const DEFAULT_SCENARIO_ID: String = Pursuit1v1Scenario.ID

static var _factories: Dictionary[String, Callable] = {}
static var _initialized: bool = false


static func _ensure_initialized() -> void:
	if _initialized:
		return
	_initialized = true
	_factories = {
		Pursuit1v1Scenario.ID: Callable(LabRegistry, &"_make_pursuit_1v1"),
		PhysicsV2Scenario.ID: Callable(LabRegistry, &"_make_physics_v2"),
	}


static func register(scenario_id: String, factory: Callable) -> void:
	_ensure_initialized()
	var key := scenario_id.strip_edges().to_lower()
	if key.is_empty() or not factory.is_valid():
		return
	_factories[key] = factory


static func list_ids() -> PackedStringArray:
	_ensure_initialized()
	var out := PackedStringArray()
	for k in _factories.keys():
		out.append(k)
	return out


static func list_entries() -> Array[Dictionary]:
	_ensure_initialized()
	var out: Array[Dictionary] = []
	for k in _factories.keys():
		var inst := create(k)
		out.append({
			"id": k,
			"title": inst.get_title() if inst != null and not inst.get_title().is_empty() else k,
			"description": inst.get_description() if inst != null else "",
		})
	return out


static func has_scenario(scenario_id: String) -> bool:
	_ensure_initialized()
	return _factories.has(scenario_id.strip_edges().to_lower())


static func create(scenario_id: String) -> LabScenario:
	_ensure_initialized()
	var key := scenario_id.strip_edges().to_lower()
	var fn: Callable = _factories.get(key, Callable())
	if not fn.is_valid():
		fn = _factories.get(DEFAULT_SCENARIO_ID, Callable())
	if not fn.is_valid():
		return null
	return fn.call() as LabScenario


static func _make_pursuit_1v1() -> LabScenario:
	return Pursuit1v1Scenario.new()


static func _make_physics_v2() -> LabScenario:
	return PhysicsV2Scenario.new()

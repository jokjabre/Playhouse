class_name EventRuleRegistry extends RefCounted
## Pure RefCounted typed registry mapping eventId -> EventRuleSet factory.
## Supports registered specialized rule sets ("race", "show", "circuit", "endless")
## plus generic data-driven EventRuleSet instances for any catalog-defined Event.

const DEFAULT_RULE_ID: String = "race"

var _factories: Dictionary[String, Callable] = {}
var _instances: Dictionary[String, EventRuleSet] = {}


func _init() -> void:
	_factories["race"] = Callable(self, &"_create_race_rule")
	_factories["show"] = Callable(self, &"_create_show_rule")
	_factories["circuit"] = Callable(self, &"_create_circuit_rule")
	_factories["endless"] = Callable(self, &"_create_endless_rule")
	_factories["pursuit"] = Callable(self, &"_create_pursuit_rule")


func register_rule_set(rule_id: String, factory: Callable) -> void:
	var clean_id := rule_id.strip_edges().to_lower()
	if clean_id.is_empty() or not factory.is_valid():
		return
	_factories[clean_id] = factory
	_instances.erase(clean_id)


func unregister_rule_set(rule_id: String) -> void:
	var clean_id := rule_id.strip_edges().to_lower()
	if clean_id == DEFAULT_RULE_ID:
		return
	_factories.erase(clean_id)
	_instances.erase(clean_id)


func has_rule_set(rule_id: String) -> bool:
	return _factories.has(rule_id.strip_edges().to_lower())


func get_registered_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for k in _factories.keys():
		out.append(str(k))
	out.sort()
	return out


func resolve_rule_id(
	event_id: String,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> String:
	var clean_id := event_id.strip_edges().to_lower()
	if not clean_id.is_empty():
		if _factories.has(clean_id):
			return clean_id
		var active_cat := catalog if catalog != null else SceneCatalogLoader.load_catalog()
		if active_cat != null and active_cat.has_event(clean_id):
			return clean_id
	return DEFAULT_RULE_ID


static func extract_event_id(scene: SceneTypes.SceneData) -> String:
	if scene == null:
		return DEFAULT_RULE_ID
	var clean := scene.event_id.strip_edges().to_lower()
	return clean if not clean.is_empty() else DEFAULT_RULE_ID


func get_rule_set(
	event_id: String,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> EventRuleSet:
	var resolved := resolve_rule_id(event_id, catalog)
	if _instances.has(resolved):
		return _instances[resolved]

	if _factories.has(resolved):
		var factory: Callable = _factories[resolved]
		if factory.is_valid():
			var created: Variant = factory.call()
			if created is EventRuleSet:
				var rs := created as EventRuleSet
				_instances[resolved] = rs
				return rs

	var active_cat := catalog if catalog != null else SceneCatalogLoader.load_catalog()
	if active_cat != null and active_cat.has_event(resolved):
		var meta := active_cat.get_event(resolved)
		var generic_rs := EventRuleSet.new()
		generic_rs.configure_from_event_meta(meta)
		_instances[resolved] = generic_rs
		return generic_rs

	var fallback := BuiltinRuleSets.RaceRuleSet.new()
	_instances[DEFAULT_RULE_ID] = fallback
	return fallback


func get_rule_set_for_scene(
	scene: SceneTypes.SceneData,
	catalog: SceneCatalogLoader.SceneCatalogData = null
) -> EventRuleSet:
	return get_rule_set(extract_event_id(scene), catalog)


func _create_race_rule() -> EventRuleSet:
	return BuiltinRuleSets.RaceRuleSet.new()


func _create_show_rule() -> EventRuleSet:
	return BuiltinRuleSets.ShowRuleSet.new()


func _create_circuit_rule() -> EventRuleSet:
	return BuiltinRuleSets.CircuitRuleSet.new()


func _create_endless_rule() -> EventRuleSet:
	return BuiltinRuleSets.EndlessRuleSet.new()


func _create_pursuit_rule() -> EventRuleSet:
	return BuiltinRuleSets.PursuitRuleSet.new()


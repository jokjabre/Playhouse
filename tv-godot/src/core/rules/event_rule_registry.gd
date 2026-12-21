class_name EventRuleRegistry extends RefCounted
## Pure RefCounted typed registry mapping raceTypeId -> EventRuleSet factory.
## Single authority for event rules and round pacing. Falls back cleanly to start_mode then "race".

const DEFAULT_RULE_ID: String = "race"

var _factories: Dictionary[String, Callable] = {}
var _instances: Dictionary[String, EventRuleSet] = {}


func _init() -> void:
	_factories["race"] = Callable(self, &"_create_race_rule")
	_factories["show"] = Callable(self, &"_create_show_rule")
	_factories["circuit"] = Callable(self, &"_create_circuit_rule")
	_factories["endless"] = Callable(self, &"_create_endless_rule")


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


func resolve_rule_id(race_type_id: String, start_mode: String = DEFAULT_RULE_ID) -> String:
	var clean_race := race_type_id.strip_edges().to_lower()
	if not clean_race.is_empty() and _factories.has(clean_race):
		return clean_race
	var clean_start := start_mode.strip_edges().to_lower()
	if not clean_start.is_empty() and _factories.has(clean_start):
		return clean_start
	return DEFAULT_RULE_ID


static func extract_race_type_id(preset: PresetTypes.ShowPresetData) -> String:
	if preset == null:
		return DEFAULT_RULE_ID
	var promoted := preset.race_type_id.strip_edges()
	if not promoted.is_empty():
		return promoted
	var ext: Variant = preset.extra_fields.get("runMode", preset.extra_fields.get("run_mode", ""))
	if ext is String and not (ext as String).strip_edges().is_empty():
		return (ext as String).strip_edges()
	return preset.start_mode


func get_rule_set(race_type_id: String, start_mode: String = DEFAULT_RULE_ID) -> EventRuleSet:
	var resolved := resolve_rule_id(race_type_id, start_mode)
	if _instances.has(resolved):
		return _instances[resolved]
	var factory: Callable = _factories.get(resolved, _factories[DEFAULT_RULE_ID])
	if factory.is_valid():
		var created: Variant = factory.call()
		if created is EventRuleSet:
			var rs := created as EventRuleSet
			_instances[resolved] = rs
			return rs
	var fallback := BuiltinRuleSets.RaceRuleSet.new()
	_instances[DEFAULT_RULE_ID] = fallback
	return fallback


func get_rule_set_for_preset(preset: PresetTypes.ShowPresetData) -> EventRuleSet:
	var race_id := extract_race_type_id(preset)
	var start_mode := preset.start_mode if preset != null else DEFAULT_RULE_ID
	return get_rule_set(race_id, start_mode)


func _create_race_rule() -> EventRuleSet:
	return BuiltinRuleSets.RaceRuleSet.new()


func _create_show_rule() -> EventRuleSet:
	return BuiltinRuleSets.ShowRuleSet.new()


func _create_circuit_rule() -> EventRuleSet:
	return BuiltinRuleSets.CircuitRuleSet.new()


func _create_endless_rule() -> EventRuleSet:
	return BuiltinRuleSets.EndlessRuleSet.new()

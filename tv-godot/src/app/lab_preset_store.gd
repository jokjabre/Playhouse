class_name LabPresetStore extends RefCounted
## Persistent local store for named Scenario Lab presets (user://lab-presets.json).
## Works on both Linux desktop filesystem and Web IndexedDB user:// storage.

const STORE_PATH: String = "user://lab-presets.json"


static func load_all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not FileAccess.file_exists(STORE_PATH):
		return out
	var fa := FileAccess.open(STORE_PATH, FileAccess.READ)
	if fa == null:
		return out
	var raw := fa.get_as_text()
	fa.close()
	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Array):
		return out
	for item in parsed as Array:
		if item is Dictionary:
			out.append(item as Dictionary)
	return out


static func save_all(items: Array[Dictionary]) -> bool:
	var fa := FileAccess.open(STORE_PATH, FileAccess.WRITE)
	if fa == null:
		return false
	fa.store_string(JSON.stringify(items, "\t"))
	fa.close()
	return true


static func list_for_scenario(scenario_id: String) -> Array[Dictionary]:
	var clean_sid := scenario_id.strip_edges().to_lower()
	var out: Array[Dictionary] = []
	for item in load_all():
		if str(item.get("scenario", "")).strip_edges().to_lower() == clean_sid:
			out.append(item)
	return out


static func upsert(preset_name: String, scenario_id: String, seed_val: int, params: Dictionary) -> bool:
	var clean_name := preset_name.strip_edges()
	var clean_sid := scenario_id.strip_edges().to_lower()
	if clean_name.is_empty() or clean_sid.is_empty():
		return false
	var items := load_all()
	var entry := {
		"name": clean_name,
		"scenario": clean_sid,
		"seed": seed_val,
		"params": params.duplicate(true),
		"timestamp": Time.get_datetime_string_from_system(true),
	}
	var replaced := false
	for i in range(items.size()):
		var cur := items[i]
		if (
			str(cur.get("scenario", "")).strip_edges().to_lower() == clean_sid
			and str(cur.get("name", "")).strip_edges().to_lower() == clean_name.to_lower()
		):
			items[i] = entry
			replaced = true
			break
	if not replaced:
		items.append(entry)
	return save_all(items)


static func delete_preset(preset_name: String, scenario_id: String) -> bool:
	var clean_name := preset_name.strip_edges().to_lower()
	var clean_sid := scenario_id.strip_edges().to_lower()
	var items := load_all()
	var kept: Array[Dictionary] = []
	var removed := false
	for item in items:
		if (
			str(item.get("scenario", "")).strip_edges().to_lower() == clean_sid
			and str(item.get("name", "")).strip_edges().to_lower() == clean_name
		):
			removed = true
			continue
		kept.append(item)
	if not removed:
		return false
	return save_all(kept)


static func list_all_unified() -> Array[Dictionary]:
	return load_all()


static func upsert_snapshot(preset_name: String, snapshot: Dictionary) -> bool:
	var clean_name := preset_name.strip_edges()
	if clean_name.is_empty():
		return false
	var items := load_all()
	var entry := snapshot.duplicate(true)
	entry["name"] = clean_name
	entry["timestamp"] = Time.get_datetime_string_from_system(true)
	var replaced := false
	for i in range(items.size()):
		if str(items[i].get("name", "")).strip_edges().to_lower() == clean_name.to_lower():
			items[i] = entry
			replaced = true
			break
	if not replaced:
		items.append(entry)
	return save_all(items)


static func delete_by_name(preset_name: String) -> bool:
	var clean_name := preset_name.strip_edges().to_lower()
	var items := load_all()
	var kept: Array[Dictionary] = []
	var removed := false
	for item in items:
		if str(item.get("name", "")).strip_edges().to_lower() == clean_name:
			removed = true
			continue
		kept.append(item)
	if not removed:
		return false
	return save_all(kept)

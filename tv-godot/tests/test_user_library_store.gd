class_name TestUserLibraryStore extends RefCounted
## Headless unit tests for UserLibraryStore (user://) and expanded DevicePrefs.

const TMP_DIR: String = "user://test_user_lib_tmp/"
const TMP_PREFS_PATH: String = "user://test_user_lib_tmp/device_prefs_test.json"


func run_tests(assert_fn: Callable) -> void:
	_cleanup_tmp_dir()
	_test_store_init_and_runtime(assert_fn)
	_test_user_scenes_crud_and_unknown_fields(assert_fn)
	_test_car_packs_crud_and_slot_clamping(assert_fn)
	_test_favorites_toggle_and_persistence(assert_fn)
	_test_json_import_export(assert_fn)
	_test_reset_all(assert_fn)
	_test_expanded_device_prefs(assert_fn)
	_cleanup_tmp_dir()


func _test_store_init_and_runtime(assert_fn: Callable) -> void:
	var headless_store := UserLibraryStore.for_runtime()
	assert_fn.call(not headless_store.persistence_enabled, "UserLibraryStore.for_runtime() disables persistence in headless mode")

	var store := UserLibraryStore.new("user://test_user_lib_tmp", true)
	assert_fn.call(store.root_dir == TMP_DIR, "UserLibraryStore normalizes root_dir to end with '/'")
	assert_fn.call(store.persistence_enabled, "UserLibraryStore enables persistence when requested")


func _test_user_scenes_crud_and_unknown_fields(assert_fn: Callable) -> void:
	var store := UserLibraryStore.new(TMP_DIR, true)
	store.reset_all()

	var saved := store.save_user_scene({
		"id": "custom-neon-01",
		"name": "  Neon Jump  ",
		"builtIn": true,
		"stage": {"id": "over-sea", "lighting": "night"},
		"event": {"id": "race"},
		"finale": {"id": "water-splash"},
		"toyBox": "rainbow-classic",
		"locks": {"stage": true, "fleet": true},
		"futureSchemaTag": "v6-alpha",
		"futureMeta": {"tier": 7, "flags": ["x"]},
	})
	assert_fn.call(saved != null, "save_user_scene returns SceneData")
	assert_fn.call(saved.id == "custom-neon-01", "save_user_scene preserves explicit id")
	assert_fn.call(saved.name == "Neon Jump", "save_user_scene trims name")
	assert_fn.call(not saved.built_in, "save_user_scene forces built_in = false")
	assert_fn.call(saved.lighting_mode == "night", "save_user_scene preserves lighting")
	assert_fn.call(bool(saved.locks.get("stage", false)) and bool(saved.locks.get("fleet", false)), "save_user_scene preserves locks")

	var auto_id_scene := store.save_user_scene({
		"name": "Auto ID Scene",
		"stage": {"id": "over-sea", "lighting": "day"},
		"event": {"id": "race"},
		"finale": {"id": "water-splash"},
		"toyBox": "rainbow-classic",
	})
	assert_fn.call(auto_id_scene != null and not auto_id_scene.id.is_empty(), "save_user_scene generates id when missing")
	assert_fn.call(store.list_user_scenes().size() == 2, "list_user_scenes returns 2 saved scenes")
	assert_fn.call(store.get_user_scene("does-not-exist") == null, "get_user_scene returns null for missing id")

	# Reload from disk and confirm persistence + unknown fields
	var reloaded := UserLibraryStore.new(TMP_DIR, true)
	var loaded_scene := reloaded.get_user_scene("custom-neon-01")
	assert_fn.call(loaded_scene != null, "Reloaded store retrieves persisted user scene")
	assert_fn.call(loaded_scene != null and loaded_scene.name == "Neon Jump", "Reloaded user scene keeps name")
	assert_fn.call(loaded_scene != null and not loaded_scene.built_in, "Reloaded user scene stays built_in = false")
	assert_fn.call(loaded_scene != null and bool(loaded_scene.locks.get("fleet", false)), "Reloaded user scene keeps locks")

	# Rename and re-save via SceneData, ensuring unknown fields still survive on disk
	assert_fn.call(not reloaded.rename_user_scene("missing", "Nope"), "rename_user_scene returns false for missing id")
	assert_fn.call(not reloaded.rename_user_scene("custom-neon-01", "   "), "rename_user_scene rejects blank name")
	assert_fn.call(reloaded.rename_user_scene("custom-neon-01", "Renamed Neon"), "rename_user_scene updates name")

	var edited := reloaded.get_user_scene("custom-neon-01")
	edited.description = "Edited description"
	reloaded.save_user_scene(edited)

	var raw_arr: Variant = _read_json_file(TMP_DIR + UserLibraryStore.SCENES_FILENAME)
	assert_fn.call(raw_arr is Array and (raw_arr as Array).size() == 2, "user_scenes.json stores array of 2 scenes")
	var raw_first: Dictionary = (raw_arr as Array)[0] as Dictionary
	assert_fn.call(str(raw_first.get("name", "")) == "Renamed Neon", "Renamed scene persisted to disk")
	assert_fn.call(str(raw_first.get("futureSchemaTag", "")) == "v6-alpha", "Unknown scalar top-level field survived save/load/rename roundtrip")
	var raw_meta: Variant = raw_first.get("futureMeta", null)
	assert_fn.call(raw_meta is Dictionary and int((raw_meta as Dictionary).get("tier", 0)) == 7, "Unknown nested top-level field survived roundtrip")

	# Duplicate and delete
	var dup := reloaded.duplicate_user_scene("custom-neon-01")
	assert_fn.call(dup != null and dup.id != "custom-neon-01", "duplicate_user_scene assigns fresh unique id")
	assert_fn.call(dup != null and dup.name == "Renamed Neon Copy", "duplicate_user_scene generates Copy name")
	var dup_custom := reloaded.duplicate_user_scene("custom-neon-01", "Custom Dup")
	assert_fn.call(dup_custom != null and dup_custom.name == "Custom Dup", "duplicate_user_scene accepts custom name")
	assert_fn.call(reloaded.duplicate_user_scene("missing") == null, "duplicate_user_scene returns null for missing id")

	assert_fn.call(reloaded.delete_user_scene(dup.id), "delete_user_scene removes existing scene")
	assert_fn.call(not reloaded.delete_user_scene(dup.id), "delete_user_scene returns false once deleted")


func _test_car_packs_crud_and_slot_clamping(assert_fn: Callable) -> void:
	var store := UserLibraryStore.new(TMP_DIR, true)
	store.reset_all()

	# Empty slots rejected
	var empty_pack := store.save_car_pack({"name": "Empty", "slots": []})
	assert_fn.call(empty_pack.is_empty(), "save_car_pack rejects pack with 0 valid slots")

	# 20 slots -> clamped to 16, invalid chassis -> twin-mill, multiple drivers -> only first kept
	var raw_slots: Array = []
	for i in range(20):
		raw_slots.append({
			"chassis": "unknown-bogus-car" if i == 0 else "twin-mill",
			"paintHex": "#112233",
			"isDriver": i < 3,
			"name": "Car %d" % i,
		})
	var clamped := UserLibraryStore.sanitize_car_pack_slots(raw_slots)
	assert_fn.call(clamped.size() == 16, "sanitize_car_pack_slots clamps 20 slots to 16 (got %d)" % clamped.size())
	assert_fn.call(str(clamped[0].get("chassis", "")) == "twin-mill", "Invalid chassis falls back to catalog chassis 'twin-mill'")
	var driver_count: int = 0
	for sl in clamped:
		if bool(sl.get("isDriver", false)):
			driver_count += 1
	assert_fn.call(driver_count == 1, "sanitize_car_pack_slots allows at most one isDriver slot")

	var saved := store.save_car_pack({
		"name": "  My   16 Pack  ",
		"description": "  Fast racers  ",
		"tags": ["Race", "RACE", "neon"],
		"slots": raw_slots,
		"authorNote": "forward-compat",
		"customPackMeta": {"version": 9},
	})
	assert_fn.call(not saved.is_empty(), "save_car_pack succeeds with valid slots")
	var pack_id: String = str(saved.get("id", ""))
	assert_fn.call(not pack_id.is_empty(), "save_car_pack assigns id when missing")
	assert_fn.call(int(saved.get("createdAt", 0)) > 0, "save_car_pack assigns createdAt")
	assert_fn.call(int(saved.get("updatedAt", 0)) > 0, "save_car_pack assigns updatedAt")
	assert_fn.call(str(saved.get("name", "")) == "My 16 Pack", "save_car_pack normalizes name whitespace")
	assert_fn.call(str(saved.get("authorNote", "")) == "forward-compat", "save_car_pack preserves unknown scalar field")
	assert_fn.call((saved.get("slots", []) as Array).size() == 16, "save_car_pack clamps persisted slots to 16")

	# Reload and test rename/delete
	var reloaded := UserLibraryStore.new(TMP_DIR, true)
	assert_fn.call(reloaded.list_car_packs().size() == 1, "Reloaded store loads saved car pack")
	var fetched := reloaded.get_car_pack(pack_id)
	assert_fn.call(str(fetched.get("description", "")) == "Fast racers", "Reloaded pack preserves description")
	assert_fn.call(str(fetched.get("authorNote", "")) == "forward-compat", "Reloaded pack preserves unknown field")
	assert_fn.call(reloaded.get_car_pack("missing-pack").is_empty(), "get_car_pack returns empty dict when missing")

	assert_fn.call(not reloaded.rename_car_pack("missing", "New"), "rename_car_pack returns false for missing id")
	assert_fn.call(not reloaded.rename_car_pack(pack_id, "   "), "rename_car_pack rejects blank name")
	assert_fn.call(reloaded.rename_car_pack(pack_id, "Turbo Pack"), "rename_car_pack succeeds")
	assert_fn.call(str(reloaded.get_car_pack(pack_id).get("name", "")) == "Turbo Pack", "Renamed pack name reflected")

	assert_fn.call(reloaded.delete_car_pack(pack_id), "delete_car_pack removes pack")
	assert_fn.call(not reloaded.delete_car_pack(pack_id), "delete_car_pack returns false once deleted")


func _test_favorites_toggle_and_persistence(assert_fn: Callable) -> void:
	var store := UserLibraryStore.new(TMP_DIR, true)
	store.reset_all()

	assert_fn.call(store.list_favorites().is_empty(), "Favorites start empty")
	assert_fn.call(not store.is_favorite("scene-a"), "is_favorite is false initially")
	assert_fn.call(not store.toggle_favorite("  "), "toggle_favorite ignores blank scene_id")

	assert_fn.call(store.toggle_favorite("scene-a"), "toggle_favorite turns on scene-a")
	assert_fn.call(store.is_favorite("scene-a"), "is_favorite is true after toggle")
	store.set_favorite("scene-b", true)
	store.set_favorite("scene-b", true) # idempotent
	assert_fn.call(store.list_favorites().size() == 2, "list_favorites deduplicates entries")

	var reloaded := UserLibraryStore.new(TMP_DIR, true)
	assert_fn.call(reloaded.is_favorite("scene-a") and reloaded.is_favorite("scene-b"), "Favorites persist across reload")
	assert_fn.call(not reloaded.toggle_favorite("scene-a"), "toggle_favorite turns off scene-a")
	reloaded.set_favorite("scene-b", false)
	assert_fn.call(reloaded.list_favorites().is_empty(), "Favorites empty after removing all")

	# Car Pack favorites CRUD + persistence
	assert_fn.call(store.list_pack_favorites().is_empty(), "Pack favorites start empty")
	assert_fn.call(store.toggle_pack_favorite("police-chase"), "toggle_pack_favorite turns on police-chase")
	store.set_pack_favorite("fire-rescue", true)
	store.set_pack_favorite("fire-rescue", true)
	assert_fn.call(store.list_pack_favorites().size() == 2, "list_pack_favorites deduplicates entries")
	var reloaded_packs := UserLibraryStore.new(TMP_DIR, true)
	assert_fn.call(reloaded_packs.is_pack_favorite("police-chase") and reloaded_packs.is_pack_favorite("fire-rescue"), "Pack favorites persist across reload")
	assert_fn.call(not reloaded_packs.toggle_pack_favorite("police-chase"), "toggle_pack_favorite turns off police-chase")
	reloaded_packs.set_pack_favorite("fire-rescue", false)
	assert_fn.call(reloaded_packs.list_pack_favorites().is_empty(), "Pack favorites empty after removing all")


func _test_json_import_export(assert_fn: Callable) -> void:
	var scene_dict := {
		"id": "export-scene-1",
		"name": "Exported Race",
		"stage": {"id": "over-sea", "lighting": "sunset"},
		"event": {"id": "race"},
		"finale": {"id": "water-splash"},
		"toyBox": "rainbow-classic",
	}
	var scene_json := UserLibraryStore.export_scene_json(scene_dict)
	assert_fn.call(not scene_json.is_empty(), "export_scene_json returns non-empty JSON")
	var imp_scene := UserLibraryStore.import_scene_json(scene_json)
	assert_fn.call(bool(imp_scene.get("ok", false)), "import_scene_json succeeds on exported scene")
	var parsed_scene: SceneTypes.SceneData = imp_scene.get("scene", null) as SceneTypes.SceneData
	assert_fn.call(parsed_scene != null and parsed_scene.name == "Exported Race", "Imported scene keeps name")
	assert_fn.call(parsed_scene != null and not parsed_scene.built_in, "Imported scene sets built_in = false")

	# Invalid scene JSON cases
	assert_fn.call(not bool(UserLibraryStore.import_scene_json("").get("ok", true)), "import_scene_json rejects empty string")
	assert_fn.call(not bool(UserLibraryStore.import_scene_json("{broken").get("ok", true)), "import_scene_json rejects malformed JSON")
	assert_fn.call(not bool(UserLibraryStore.import_scene_json("[1,2,3]").get("ok", true)), "import_scene_json rejects JSON array")
	assert_fn.call(not bool(UserLibraryStore.import_scene_json("{\"foo\": 1}").get("ok", true)), "import_scene_json rejects non-scene JSON object")

	var pack_json := UserLibraryStore.export_pack_json({
		"id": "pack-export-1",
		"name": "Exported Pack",
		"slots": [{"chassis": "twin-mill", "paintHex": "#FF0000"}],
		"extraPackField": "preserved",
	})
	assert_fn.call(not pack_json.is_empty(), "export_pack_json returns non-empty JSON")
	var imp_pack := UserLibraryStore.import_pack_json(pack_json)
	assert_fn.call(bool(imp_pack.get("ok", false)), "import_pack_json succeeds on exported pack")
	var parsed_pack: Dictionary = imp_pack.get("pack", {}) as Dictionary
	assert_fn.call(str(parsed_pack.get("name", "")) == "Exported Pack", "Imported pack keeps name")
	assert_fn.call(str(parsed_pack.get("extraPackField", "")) == "preserved", "Imported pack preserves unknown field")

	# Invalid pack JSON cases
	assert_fn.call(not bool(UserLibraryStore.import_pack_json("").get("ok", true)), "import_pack_json rejects empty string")
	assert_fn.call(not bool(UserLibraryStore.import_pack_json("{not-json").get("ok", true)), "import_pack_json rejects malformed JSON")
	assert_fn.call(not bool(UserLibraryStore.import_pack_json("[]").get("ok", true)), "import_pack_json rejects JSON array")
	assert_fn.call(not bool(UserLibraryStore.import_pack_json("{\"name\": \"No Slots\"}").get("ok", true)), "import_pack_json rejects pack without valid slots")


func _test_reset_all(assert_fn: Callable) -> void:
	var store := UserLibraryStore.new(TMP_DIR, true)
	store.save_user_scene({
		"id": "temp-reset",
		"name": "Temp",
		"stage": {"id": "over-sea"},
		"event": {"id": "race"},
		"finale": {"id": "water-splash"},
	})
	store.save_car_pack({"name": "Temp Pack", "slots": [{"chassis": "twin-mill"}]})
	store.set_favorite("temp-reset", true)
	store.set_pack_favorite("rainbow", true)

	store.reset_all()
	assert_fn.call(store.list_user_scenes().is_empty(), "reset_all clears user scenes")
	assert_fn.call(store.list_car_packs().is_empty(), "reset_all clears car packs")
	assert_fn.call(store.list_favorites().is_empty(), "reset_all clears favorites")
	assert_fn.call(store.list_pack_favorites().is_empty(), "reset_all clears pack favorites")
	assert_fn.call(not FileAccess.file_exists(TMP_DIR + UserLibraryStore.SCENES_FILENAME), "reset_all deletes user_scenes.json")
	assert_fn.call(not FileAccess.file_exists(TMP_DIR + UserLibraryStore.CAR_PACKS_FILENAME), "reset_all deletes car_packs.json")
	assert_fn.call(not FileAccess.file_exists(TMP_DIR + UserLibraryStore.FAVORITES_FILENAME), "reset_all deletes favorites.json")
	assert_fn.call(not FileAccess.file_exists(TMP_DIR + UserLibraryStore.PACK_FAVORITES_FILENAME), "reset_all deletes pack_favorites.json")


func _test_expanded_device_prefs(assert_fn: Callable) -> void:
	var headless_prefs := DevicePrefs.for_runtime()
	assert_fn.call(not headless_prefs.persistence_enabled, "DevicePrefs.for_runtime() disables persistence in headless mode")

	var prefs := DevicePrefs.new(TMP_PREFS_PATH, true)
	prefs.clear()

	# Defaults
	assert_fn.call(prefs.get_fps_cap() == 60, "Default fpsCap is 60")
	assert_fn.call(prefs.get_fps_cap(30) == 30, "get_fps_cap honors custom fallback 30")
	assert_fn.call(not prefs.get_pin_fps(), "Default pinFps is false")
	assert_fn.call(prefs.get_auto_hide_hud(), "Default autoHideHud is true")
	assert_fn.call(not prefs.get_auto_variety(), "Default autoVariety is false")
	assert_fn.call(prefs.get_touch_drive_mode() == "auto", "Default touchDriveMode is 'auto'")
	assert_fn.call(not prefs.get_design_studio_enabled(), "Default designStudioEnabled is false")
	assert_fn.call(prefs.get_last_scene_id() == "", "Default lastSceneId is ''")
	assert_fn.call(prefs.get_stream_preset() == "1080p60", "Default streamPreset is '1080p60'")

	# Setters + validation
	assert_fn.call(prefs.set_fps_cap(30) and prefs.get_fps_cap() == 30, "set_fps_cap(30) persists 30")
	assert_fn.call(prefs.set_fps_cap(0) and prefs.get_fps_cap() == 0, "set_fps_cap(0) persists 0")
	assert_fn.call(prefs.set_fps_cap(144) and prefs.get_fps_cap() == 60, "set_fps_cap(144) normalizes to 60")
	assert_fn.call(prefs.set_pin_fps(true) and prefs.get_pin_fps(), "set_pin_fps(true) sets true")
	assert_fn.call(prefs.set_auto_hide_hud(false) and not prefs.get_auto_hide_hud(), "set_auto_hide_hud(false) sets false")
	assert_fn.call(prefs.set_auto_variety(true) and prefs.get_auto_variety(), "set_auto_variety(true) sets true")
	assert_fn.call(not prefs.set_touch_drive_mode("invalid"), "set_touch_drive_mode rejects invalid value")
	assert_fn.call(prefs.set_touch_drive_mode("  ON  ") and prefs.get_touch_drive_mode() == "on", "set_touch_drive_mode normalizes 'ON' -> 'on'")
	assert_fn.call(prefs.set_design_studio_enabled(true) and prefs.get_design_studio_enabled(), "set_design_studio_enabled(true) sets true")
	assert_fn.call(prefs.set_last_scene_id("  scene-99  ") and prefs.get_last_scene_id() == "scene-99", "set_last_scene_id trims and saves")
	assert_fn.call(not prefs.set_stream_preset("4k120"), "set_stream_preset rejects invalid preset")
	assert_fn.call(prefs.set_stream_preset("720p60") and prefs.get_stream_preset() == "720p60", "set_stream_preset saves '720p60'")
	assert_fn.call(prefs.save_mix_recipe({"id": "mix-live", "locks": {"fleet": true}}) and bool((prefs.get_mix_recipe().get("locks", {}) as Dictionary).get("fleet", false)), "save_mix_recipe saves mix recipe")
	assert_fn.call(prefs.set_replay_pinned(true) and prefs.get_replay_pinned(), "set_replay_pinned saves true")

	# Persistence roundtrip
	var reloaded := DevicePrefs.new(TMP_PREFS_PATH, true)
	assert_fn.call(reloaded.get_fps_cap() == 60, "Reloaded fpsCap == 60")
	assert_fn.call(reloaded.get_pin_fps(), "Reloaded pinFps == true")
	assert_fn.call(not reloaded.get_auto_hide_hud(), "Reloaded autoHideHud == false")
	assert_fn.call(reloaded.get_auto_variety(), "Reloaded autoVariety == true")
	assert_fn.call(reloaded.get_touch_drive_mode() == "on", "Reloaded touchDriveMode == 'on'")
	assert_fn.call(reloaded.get_design_studio_enabled(), "Reloaded designStudioEnabled == true")
	assert_fn.call(reloaded.get_last_scene_id() == "scene-99", "Reloaded lastSceneId == 'scene-99'")
	assert_fn.call(reloaded.get_stream_preset() == "720p60", "Reloaded streamPreset == '720p60'")
	assert_fn.call(bool((reloaded.get_mix_recipe().get("locks", {}) as Dictionary).get("fleet", false)), "Reloaded mixRecipe preserves locks")
	assert_fn.call(reloaded.get_replay_pinned(), "Reloaded replayPinned == true")

	# Corrupted file sanitization
	var f := FileAccess.open(TMP_PREFS_PATH, FileAccess.WRITE)
	f.store_string(JSON.stringify({
		"fpsCap": "bad",
		"pinFps": "yes",
		"autoHideHud": 123,
		"touchDriveMode": "bogus",
		"streamPreset": "invalid",
		"lastSceneId": 42,
	}))
	f.close()
	var corrupt_reloaded := DevicePrefs.new(TMP_PREFS_PATH, true)
	assert_fn.call(corrupt_reloaded.get_fps_cap() == 60, "Corrupted fpsCap falls back to 60")
	assert_fn.call(not corrupt_reloaded.get_pin_fps(), "Corrupted pinFps falls back to false")
	assert_fn.call(corrupt_reloaded.get_auto_hide_hud(), "Corrupted autoHideHud falls back to true")
	assert_fn.call(corrupt_reloaded.get_touch_drive_mode() == "auto", "Corrupted touchDriveMode falls back to 'auto'")
	assert_fn.call(corrupt_reloaded.get_stream_preset() == "1080p60", "Corrupted streamPreset falls back to '1080p60'")
	assert_fn.call(corrupt_reloaded.get_last_scene_id() == "", "Corrupted lastSceneId falls back to ''")

	prefs.clear()
	assert_fn.call(not FileAccess.file_exists(TMP_PREFS_PATH), "DevicePrefs.clear() deletes file")


func _read_json_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed


func _cleanup_tmp_dir() -> void:
	var store := UserLibraryStore.new(TMP_DIR, true)
	store.reset_all()
	if FileAccess.file_exists(TMP_PREFS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP_PREFS_PATH))
	var abs_dir: String = ProjectSettings.globalize_path(TMP_DIR)
	if DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.remove_absolute(abs_dir)

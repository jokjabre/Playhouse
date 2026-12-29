class_name TestHostUiSmoke extends RefCounted
## Headless integration smoke test for the unified HostUiShell and all 4 surfaces:
## ToyboxDeck, DesignStudioDrawer, GarageUiOverlay, SettingsModalOverlay,
## navigation back-stack unwinding, Design Studio enable/disable gating,
## and UserLibraryStore scene/pack save + reload persistence.

const TMP_DIR: String = "user://test_host_ui_smoke_tmp/"
const TMP_PREFS_PATH: String = "user://test_host_ui_smoke_tmp/device_prefs.json"


class MockHttpTransport extends FirebaseRestClient.HttpTransport:
	func is_available() -> bool:
		return false

	func request(
		_method: int,
		_url: String,
		_headers: PackedStringArray,
		_body: String,
		on_complete: Callable
	) -> void:
		if on_complete.is_valid():
			on_complete.call(FirebaseRestClient.HttpResponse.make_error("offline", 0))


func run_tests(assert_fn: Callable) -> void:
	_cleanup_tmp_dir()

	var tree := Engine.get_main_loop() as SceneTree
	assert_fn.call(tree != null, "SceneTree available for HostUiShell smoke test")
	if tree == null:
		return

	var director := ShowDirector.new()
	director.initialize(null, null)

	var library_store := UserLibraryStore.new(TMP_DIR, true)
	library_store.reset_all()

	var device_prefs := DevicePrefs.new(TMP_PREFS_PATH, true)
	device_prefs.set_design_studio_enabled(false)

	var mock_cfg := FirebaseRestClient.FirebaseConfig.new()
	var mock_client := FirebaseRestClient.new(
		mock_cfg,
		MockHttpTransport.new()
	)
	var community_scenes := CommunityScenesClient.new(mock_client, TMP_DIR, true)
	var community_packs := CommunityPacksClient.new(mock_client, TMP_DIR, true)

	var shell := HostUiShell.new()
	var deck := ToyboxDeck.new()
	var studio := DesignStudioDrawer.new()
	var garage := GarageUiOverlay.new()
	var settings := SettingsModalOverlay.new()

	tree.root.add_child(shell)
	shell.mount_surface_panel(HostUiShell.SURFACE_TOYBOX_DECK, deck)
	shell.mount_surface_panel(HostUiShell.SURFACE_DESIGN_STUDIO, studio)
	shell.mount_surface_panel(HostUiShell.SURFACE_GARAGE, garage)
	shell.mount_surface_panel(HostUiShell.SURFACE_SETTINGS, settings)

	shell.bind_runtime({
		"director": director,
		"library_store": library_store,
		"device_prefs": device_prefs,
		"community_scenes": community_scenes,
		"community_packs": community_packs,
		"build_features": BuildFeatures.from_runtime(),
	})

	assert_fn.call(shell.get_active_surface() == HostUiShell.SURFACE_PLAY, "HostUiShell starts on SURFACE_PLAY")
	assert_fn.call(not shell.is_modal_open(), "No modal open initially")

	# 1. SURFACE_PLAY -> 4-button PlayHud + More popover + Remote pill gating + ToyboxDeck
	var play_hud := shell.get_play_hud()
	for primary_id in ["deck", "play_pause", "next", "mute", "more"]:
		assert_fn.call(play_hud.get_action_button(primary_id) != null, "PlayHud exposes '%s' primary button" % primary_id)
	assert_fn.call(play_hud.get_action_button("prev") != null, "PlayHud exposes Prev button in More popover")
	assert_fn.call(play_hud.get_action_button("replay") != null, "PlayHud exposes Replay button in More popover")
	assert_fn.call(play_hud._remote_btn != null and not play_hud._remote_btn.visible, "PlayHud hides Remote pill when unconfigured/offline")
	play_hud.set_remote_status(true, "ABC123")
	assert_fn.call(play_hud._remote_btn.visible, "PlayHud shows Remote pill when remote signaling is active")
	play_hud.set_remote_status(false, "ABC123")
	assert_fn.call(not play_hud._remote_btn.visible, "PlayHud hides Remote pill again when offline")
	play_hud.open_more_menu()
	assert_fn.call(play_hud.is_more_menu_open(), "PlayHud opens More popover")
	assert_fn.call(shell.handle_back(), "handle_back closes PlayHud More popover")
	assert_fn.call(not play_hud.is_more_menu_open(), "PlayHud More popover closed after handle_back")

	shell.open_surface(HostUiShell.SURFACE_TOYBOX_DECK)
	assert_fn.call(shell.get_active_surface() == HostUiShell.SURFACE_TOYBOX_DECK, "Transitions to SURFACE_TOYBOX_DECK")
	assert_fn.call(deck.visible, "ToyboxDeck is visible")
	var live_mix := deck.find_child("LiveMixStrip", true, false) as Control
	assert_fn.call(live_mix != null, "ToyboxDeck mounts LiveMixStrip")
	for tab_id in ["scenes", "events", "worlds", "packs", "tracks", "look"]:
		deck.open_tab(tab_id)
		assert_fn.call(deck.get_active_tab() == tab_id, "ToyboxDeck switches to '%s' tab" % tab_id)
		if live_mix != null:
			if tab_id == "scenes":
				assert_fn.call(not live_mix.visible, "LiveMixStrip hidden on Scenes tab")
			else:
				assert_fn.call(live_mix.visible, "LiveMixStrip visible on '%s' builder tab" % tab_id)
	var tracks_tab := deck.find_child("DeckTracksTab", true, false) as DeckTracksTab
	assert_fn.call(tracks_tab != null and not tracks_tab._type_cards.is_empty(), "DeckTracksTab populates Track Type cards")
	assert_fn.call(tracks_tab != null and tracks_tab._hazard_chips.size() == 5, "DeckTracksTab populates dynamic Hazard toggle chips (Narrowings + Open Edges + Boosters + Oil Slicks + Sweepers)")
	if tracks_tab != null:
		var edge_chip := tracks_tab._hazard_chips.get(OpenEdgeHazard.KIND, null) as ToyboxWidgets.ToyChip
		var boost_chip := tracks_tab._hazard_chips.get(BoosterGateHazard.KIND, null) as ToyboxWidgets.ToyChip
		var oil_chip := tracks_tab._hazard_chips.get(OilSlickHazard.KIND, null) as ToyboxWidgets.ToyChip
		var swp_chip := tracks_tab._hazard_chips.get(SweeperGateHazard.KIND, null) as ToyboxWidgets.ToyChip
		assert_fn.call(edge_chip != null and not edge_chip.disabled and edge_chip.button_pressed, "Open Edges hazard chip enabled and active by default for toy-plastic")
		assert_fn.call(boost_chip != null and not boost_chip.disabled and boost_chip.button_pressed, "Boosters hazard chip enabled and active by default for toy-plastic")
		assert_fn.call(oil_chip != null and not oil_chip.disabled and oil_chip.button_pressed, "Oil Slicks hazard chip enabled and active by default for toy-plastic")
		assert_fn.call(swp_chip != null and not swp_chip.disabled and swp_chip.button_pressed, "Sweepers hazard chip enabled and active by default for toy-plastic")
		tracks_tab._on_toggle_hazard({"key": OpenEdgeHazard.KIND, "label": "Open Edges", "color": "grape"})
		assert_fn.call(director.active_scene.custom_track.disabled_hazards.has(OpenEdgeHazard.KIND), "Toggling Open Edges off adds it to disabled_hazards")
		tracks_tab._on_toggle_hazard({"key": OpenEdgeHazard.KIND, "label": "Open Edges", "color": "grape"})
		assert_fn.call(not director.active_scene.custom_track.disabled_hazards.has(OpenEdgeHazard.KIND), "Toggling Open Edges back on removes it from disabled_hazards")
		var no_haz_tt := SceneCatalogLoader.TrackTypeMeta.new()
		no_haz_tt.id = "future-smooth"
		no_haz_tt.traits = PackedStringArray(["supports-loops"])
		assert_fn.call(not DeckTracksTab.is_hazard_allowed_for_track_type(OpenEdgeHazard.KIND, no_haz_tt), "Hazard gating blocks hazards when track type omits supports-hazards")
	var packs_tab := deck.find_child("DeckPacksTab", true, false) as DeckPacksTab
	assert_fn.call(packs_tab != null and packs_tab._car_size_chips.size() >= 4, "DeckPacksTab populates Car Size chips")

	# 2. Verify Design Studio gating while designStudioEnabled == false
	library_store.save_user_scene({
		"id": "smoke-seed-scene",
		"name": "Seeded Mix",
		"stage": {"id": "over-sea", "lighting": "day"},
		"event": {"id": "race"},
		"finale": {"id": "water-splash"},
		"toyBox": "rainbow-classic",
		"locks": {"stage": true, "fleet": true},
	})
	var studio_hud_btn := shell.get_play_hud().get_action_button("studio")
	assert_fn.call(studio_hud_btn != null and not studio_hud_btn.visible, "PlayHud studio button hidden when designStudioEnabled == false")
	deck.open_tab("scenes")
	assert_fn.call(not _has_button_with_text(deck, "Customize in Studio"), "DeckScenesTab omits 'Customize in Studio' when disabled")
	shell.open_surface(HostUiShell.SURFACE_DESIGN_STUDIO)
	assert_fn.call(shell.get_active_surface() == HostUiShell.SURFACE_TOYBOX_DECK, "open_surface(SURFACE_DESIGN_STUDIO) blocked while disabled")
	assert_fn.call(not studio.visible, "DesignStudioDrawer stays hidden while disabled")
	assert_fn.call(shell.toggle_design_studio_shortcut(), "F9 desktop shortcut opens Design Studio quietly while designStudioEnabled == false")
	assert_fn.call(shell.get_active_surface() == HostUiShell.SURFACE_DESIGN_STUDIO and studio.visible, "Design Studio opens via shortcut")
	assert_fn.call(not studio_hud_btn.visible, "Shortcut does not expose Studio button on PlayHud")
	assert_fn.call(shell.toggle_design_studio_shortcut(), "F9 desktop shortcut closes Design Studio")
	assert_fn.call(shell.get_active_surface() == HostUiShell.SURFACE_TOYBOX_DECK, "Closing shortcut returns to prior surface")

	# Enable Design Studio and verify HUD, scene cards, and unified drawer structure
	device_prefs.set_design_studio_enabled(true)
	shell.notify_design_studio_enabled_changed(true)
	assert_fn.call(studio_hud_btn != null and studio_hud_btn.visible, "PlayHud studio button visible when designStudioEnabled == true")
	deck.open_tab("scenes")
	assert_fn.call(_has_button_with_text(deck, "Customize in Studio"), "DeckScenesTab shows 'Customize in Studio' when enabled")

	shell.open_surface(HostUiShell.SURFACE_DESIGN_STUDIO)
	assert_fn.call(shell.get_active_surface() == HostUiShell.SURFACE_DESIGN_STUDIO, "Transitions to SURFACE_DESIGN_STUDIO when enabled")
	assert_fn.call(studio.visible and not deck.visible, "DesignStudioDrawer visible while ToyboxDeck hidden underneath")
	assert_fn.call(studio.find_child("StudioTuningLabPanel", true, false) != null, "DesignStudioDrawer mounts StudioTuningLabPanel")
	assert_fn.call(studio.find_child("StudioTrackEventSection", true, false) != null, "DesignStudioDrawer mounts StudioTrackEventSection")
	var cam_extras := studio.find_child("StudioCameraExtrasSection", true, false) as StudioCameraExtrasSection
	assert_fn.call(cam_extras != null, "DesignStudioDrawer mounts StudioCameraExtrasSection")
	assert_fn.call(studio.find_child("SeedBar", true, false) != null, "DesignStudioDrawer keeps SeedBar")
	assert_fn.call(studio.find_child("SceneSaveBar", true, false) != null, "DesignStudioDrawer keeps SceneSaveBar")
	assert_fn.call(_count_scroll_containers(studio) == 1, "DesignStudioDrawer has exactly 1 ScrollContainer (zero nested)")

	# 3. Push SURFACE_GARAGE onto stack, edit slot, exit cleanly
	shell.open_surface(HostUiShell.SURFACE_GARAGE)
	assert_fn.call(shell.get_active_surface() == HostUiShell.SURFACE_GARAGE, "Transitions to SURFACE_GARAGE")
	assert_fn.call(garage.visible and director.in_garage, "GarageUiOverlay enters ShowDirector garage mode")
	var slots_before := garage.get_draft_slots()
	assert_fn.call(not slots_before.is_empty(), "Garage draft slots populated")
	var edited_slot: Dictionary = slots_before[0].duplicate(true)
	edited_slot["name"] = "Smoke Racer X"
	edited_slot["paintHex"] = "#FF4D3B"
	garage._on_editor_slot_edited(edited_slot)
	assert_fn.call(garage.is_dirty(), "Editing slot marks Garage dirty")
	assert_fn.call(garage.get_draft_slots()[0].get("name", "") == "Smoke Racer X", "Garage draft slot name updated")
	var garage_racer := director.get_garage_racer()
	assert_fn.call(garage_racer != null and garage_racer.name == "Smoke Racer X", "ShowDirector garage racer updated")

	# Unwind Garage -> Design Studio
	assert_fn.call(shell.handle_back(), "handle_back pops SURFACE_GARAGE")
	assert_fn.call(shell.get_active_surface() == HostUiShell.SURFACE_DESIGN_STUDIO, "Back from Garage returns to SURFACE_DESIGN_STUDIO")
	assert_fn.call(not director.in_garage and not garage.visible, "Garage exited cleanly on back")

	# 4. Push SURFACE_SETTINGS (all 4 tabs)
	shell.open_surface(HostUiShell.SURFACE_SETTINGS)
	assert_fn.call(shell.get_active_surface() == HostUiShell.SURFACE_SETTINGS, "Transitions to SURFACE_SETTINGS")
	assert_fn.call(settings.visible, "SettingsModalOverlay visible")
	for s_tab in [
		SettingsModalOverlay.TAB_DISPLAY,
		SettingsModalOverlay.TAB_STREAMING,
		SettingsModalOverlay.TAB_INTERFACE,
		SettingsModalOverlay.TAB_LIBRARY,
	]:
		settings.open_tab(s_tab)
		assert_fn.call(settings.get_active_tab_id() == s_tab, "SettingsModalOverlay switches to '%s' tab" % s_tab)

	# 5. Disable Design Studio while Settings sits above it and verify nav-stack cleanup
	device_prefs.set_design_studio_enabled(false)
	shell.notify_design_studio_enabled_changed(false)
	assert_fn.call(not studio.visible, "DesignStudioDrawer hidden after disabling beneath Settings")
	assert_fn.call(not studio_hud_btn.visible, "PlayHud studio button hidden after disabling")
	assert_fn.call(shell.handle_back(), "handle_back pops SURFACE_SETTINGS")
	assert_fn.call(shell.get_active_surface() == HostUiShell.SURFACE_TOYBOX_DECK, "Back skips stripped SURFACE_DESIGN_STUDIO straight to SURFACE_TOYBOX_DECK")
	assert_fn.call(shell.handle_back(), "handle_back pops SURFACE_TOYBOX_DECK")
	assert_fn.call(shell.get_active_surface() == HostUiShell.SURFACE_PLAY, "Back unwinds cleanly to SURFACE_PLAY")
	assert_fn.call(not shell.is_modal_open(), "No modal open on SURFACE_PLAY")
	assert_fn.call(not shell.handle_back(), "handle_back returns false on SURFACE_PLAY with no banner")

	# 6. Verify saving/reloading custom scene and custom pack through UserLibraryStore
	var saved_scene := library_store.save_user_scene({
		"name": "Smoke Custom Stunt",
		"stage": {"id": "over-sea", "lighting": "sunset"},
		"event": {"id": "race"},
		"finale": {"id": "water-splash"},
		"toyBox": "rainbow-classic",
	})
	assert_fn.call(saved_scene != null and not saved_scene.id.is_empty(), "Saved custom scene via UserLibraryStore")

	var saved_pack := library_store.save_car_pack({
		"name": "Smoke Squad",
		"slots": [edited_slot],
	})
	assert_fn.call(not saved_pack.is_empty() and not str(saved_pack.get("id", "")).is_empty(), "Saved custom car pack via UserLibraryStore")

	var reloaded_store := UserLibraryStore.new(TMP_DIR, true)
	var reloaded_scene := reloaded_store.get_user_scene(saved_scene.id)
	assert_fn.call(reloaded_scene != null and reloaded_scene.name == "Smoke Custom Stunt", "Reloaded custom scene from disk")
	var reloaded_pack := reloaded_store.get_car_pack(str(saved_pack.get("id", "")))
	assert_fn.call(not reloaded_pack.is_empty() and str(reloaded_pack.get("name", "")) == "Smoke Squad", "Reloaded custom pack from disk")

	tree.root.remove_child(shell)
	shell.free()
	_cleanup_tmp_dir()


func _cleanup_tmp_dir() -> void:
	var abs_dir := ProjectSettings.globalize_path(TMP_DIR)
	var dir := DirAccess.open(abs_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir():
			dir.remove(entry)
		entry = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(abs_dir)


static func _has_button_with_text(root: Node, target: String) -> bool:
	if root == null:
		return false
	if root is Button and (root as Button).text == target:
		return true
	for child in root.get_children():
		if _has_button_with_text(child, target):
			return true
	return false


static func _count_scroll_containers(root: Node) -> int:
	if root == null:
		return 0
	var count: int = 1 if root is ScrollContainer else 0
	for child in root.get_children():
		count += _count_scroll_containers(child)
	return count

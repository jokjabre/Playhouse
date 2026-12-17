extends RefCounted
## Headless unit tests for UpdateChecker semver/-dev comparison, stable & dev
## GitHub release JSON parsing, and mock HTTP transport update checks.


class MockUpdateTransport extends FirebaseRestClient.HttpTransport:
	var next_response: FirebaseRestClient.HttpResponse = null
	var requested_urls: Array[String] = []

	func is_available() -> bool:
		return true

	func request(
		_method: int,
		url: String,
		_headers: PackedStringArray,
		_body: String,
		on_complete: Callable
	) -> void:
		requested_urls.append(url)
		if on_complete.is_valid():
			on_complete.call(next_response)


func run_tests(assert_fn: Callable) -> void:
	_test_version_comparison(assert_fn)
	_test_stable_release_parsing(assert_fn)
	_test_dev_channel_parsing(assert_fn)
	_test_abi_aware_asset_selection(assert_fn)
	_test_async_check_with_mock_transport(assert_fn)
	_test_qr_overlay_rechecks_updates_on_open(assert_fn)


func _test_version_comparison(assert_fn: Callable) -> void:
	assert_fn.call(UpdateChecker.compare_versions("1.0.2", "1.0.3") == -1, "1.0.2 < 1.0.3")
	assert_fn.call(UpdateChecker.compare_versions("tv-v1.0.2", "tv-v1.0.10") == -1, "1.0.2 < 1.0.10 numerically")
	assert_fn.call(UpdateChecker.compare_versions("v1.0.3", "1.0.3") == 0, "v1.0.3 == 1.0.3")
	assert_fn.call(UpdateChecker.compare_versions("1.1.0", "1.0.9") == 1, "1.1.0 > 1.0.9")
	assert_fn.call(UpdateChecker.compare_versions("1.0", "1.0.1") == -1, "1.0 < 1.0.1")
	assert_fn.call(UpdateChecker.compare_versions("2.0.0-dev.41", "2.0.0-dev.42") == -1, "2.0.0-dev.41 < 2.0.0-dev.42")
	assert_fn.call(UpdateChecker.compare_versions("2.0.0-dev.42", "2.0.0") == -1, "2.0.0-dev.42 < 2.0.0 stable")
	assert_fn.call(UpdateChecker.compare_versions("2.0.0", "2.0.0-dev.99") == 1, "2.0.0 stable > 2.0.0-dev.99")
	assert_fn.call(UpdateChecker.compare_versions("dev", "1.0.3") == 0, "Non-semver strings return 0 safely")


func _test_stable_release_parsing(assert_fn: Callable) -> void:
	var newer_json := JSON.stringify({
		"tag_name": "v2.0.0",
		"draft": false,
		"prerelease": false,
		"html_url": "https://github.com/JokJaBre/Playhouse/releases/tag/v2.0.0",
		"assets": [
			{
				"name": "checksums.txt",
				"browser_download_url": "https://github.com/JokJaBre/Playhouse/releases/download/v2.0.0/checksums.txt",
			},
			{
				"name": "playhouse-tv.apk",
				"browser_download_url": "https://github.com/JokJaBre/Playhouse/releases/download/v2.0.0/playhouse-tv.apk",
			},
		],
	})
	var info := UpdateChecker.parse_release_payload(newer_json, "1.0.2", UpdateChecker.CHANNEL_STABLE)
	assert_fn.call(info.available, "Newer v2.0.0 release flags update available over 1.0.2")
	assert_fn.call(info.latest_version == "v2.0.0", "Parsed latest_version normalizes to v2.0.0")
	assert_fn.call(
		info.download_url == "https://github.com/JokJaBre/Playhouse/releases/download/v2.0.0/playhouse-tv.apk",
		"Prefers playhouse-tv.apk asset URL on stable"
	)

	var same_info := UpdateChecker.parse_release_payload(newer_json, "2.0.0", UpdateChecker.CHANNEL_STABLE)
	assert_fn.call(not same_info.available, "Equal version does not flag update available")

	var older_info := UpdateChecker.parse_release_payload(newer_json, "2.0.1", UpdateChecker.CHANNEL_STABLE)
	assert_fn.call(not older_info.available, "Newer installed version does not flag update available")

	var draft_json := JSON.stringify({
		"tag_name": "v9.9.9",
		"draft": true,
		"prerelease": false,
		"assets": [],
	})
	var draft_info := UpdateChecker.parse_release_payload(draft_json, "1.0.0", UpdateChecker.CHANNEL_STABLE)
	assert_fn.call(not draft_info.available, "Draft releases are ignored")

	var pre_json := JSON.stringify({
		"tag_name": "dev-latest",
		"name": "Playhouse Android TV Dev (v9.9.9-dev.50)",
		"draft": false,
		"prerelease": true,
		"assets": [],
	})
	var pre_info := UpdateChecker.parse_release_payload(pre_json, "1.0.0", UpdateChecker.CHANNEL_STABLE)
	assert_fn.call(not pre_info.available, "Stable channel ignores dev prereleases")

	var no_assets_json := JSON.stringify({
		"tag_name": "tv-v1.0.4",
		"draft": false,
		"prerelease": false,
		"assets": [],
	})
	var fallback_info := UpdateChecker.parse_release_payload(no_assets_json, "1.0.2", UpdateChecker.CHANNEL_STABLE)
	assert_fn.call(fallback_info.available, "Missing assets still reports update available")
	assert_fn.call(
		fallback_info.download_url == UpdateChecker.DEFAULT_APK_DOWNLOAD_URL,
		"Missing assets falls back to /releases/latest/download/playhouse-tv.apk"
	)


func _test_dev_channel_parsing(assert_fn: Callable) -> void:
	var dev_json := JSON.stringify({
		"tag_name": "dev-latest",
		"name": "Playhouse Android TV Dev (v2.0.0-dev.45)",
		"body": "- **Version:** `2.0.0-dev.45` (`versionCode 45`)",
		"draft": false,
		"prerelease": true,
		"assets": [
			{
				"name": "playhouse-tv-dev.apk",
				"browser_download_url": "https://github.com/JokJaBre/Playhouse/releases/download/dev-latest/playhouse-tv-dev.apk",
			},
		],
	})

	var dev_update := UpdateChecker.parse_release_payload(dev_json, "2.0.0-dev.42", UpdateChecker.CHANNEL_DEV, 42)
	assert_fn.call(dev_update.available, "Dev channel accepts prerelease dev-latest when versionCode is higher")
	assert_fn.call(dev_update.latest_version == "v2.0.0-dev.45", "Dev channel extracts v2.0.0-dev.45 from release title")
	assert_fn.call(dev_update.latest_version_code == 45, "Dev channel extracts versionCode 45 from release body")
	assert_fn.call(
		dev_update.download_url == "https://github.com/JokJaBre/Playhouse/releases/download/dev-latest/playhouse-tv-dev.apk",
		"Dev channel selects playhouse-tv-dev.apk asset"
	)

	var dev_same := UpdateChecker.parse_release_payload(dev_json, "2.0.0-dev.45", UpdateChecker.CHANNEL_DEV, 45)
	assert_fn.call(not dev_same.available, "Dev channel does not prompt when already on versionCode 45")

	var dev_semver_fallback := UpdateChecker.parse_release_payload(dev_json, "2.0.0-dev.44", UpdateChecker.CHANNEL_DEV, 0)
	assert_fn.call(dev_semver_fallback.available, "Dev channel falls back to -dev.N comparison when versionCode is 0")


func _test_abi_aware_asset_selection(assert_fn: Callable) -> void:
	assert_fn.call(
		UpdateChecker.detect_device_abi("arm64") == UpdateChecker.ABI_ARM64,
		"detect_device_abi maps arm64 runtime arch to arm64"
	)
	assert_fn.call(
		UpdateChecker.detect_device_abi("arm32") == UpdateChecker.ABI_ARMV7,
		"detect_device_abi maps 32-bit ARM process arch (arm32) to armv7"
	)
	assert_fn.call(
		UpdateChecker.detect_device_abi("x86_64") == UpdateChecker.ABI_UNIVERSAL,
		"detect_device_abi maps desktop x86_64 to universal"
	)

	var multi_abi_stable := JSON.stringify({
		"tag_name": "v2.1.0",
		"draft": false,
		"prerelease": false,
		"assets": [
			{
				"name": "playhouse-tv.apk",
				"browser_download_url": "https://github.com/JokJaBre/Playhouse/releases/download/v2.1.0/playhouse-tv.apk",
			},
			{
				"name": "playhouse-tv-arm64.apk",
				"browser_download_url": "https://github.com/JokJaBre/Playhouse/releases/download/v2.1.0/playhouse-tv-arm64.apk",
			},
			{
				"name": "playhouse-tv-armv7.apk",
				"browser_download_url": "https://github.com/JokJaBre/Playhouse/releases/download/v2.1.0/playhouse-tv-armv7.apk",
			},
		],
	})

	var arm32_info := UpdateChecker.parse_release_payload(multi_abi_stable, "1.0.0", UpdateChecker.CHANNEL_STABLE, 0, "arm32")
	assert_fn.call(arm32_info.target_abi == UpdateChecker.ABI_ARMV7, "32-bit Android targets armv7")
	assert_fn.call(
		arm32_info.download_url.ends_with("/playhouse-tv-armv7.apk"),
		"32-bit Android picks playhouse-tv-armv7.apk even when universal is listed first"
	)

	var arm64_info := UpdateChecker.parse_release_payload(multi_abi_stable, "1.0.0", UpdateChecker.CHANNEL_STABLE, 0, "arm64")
	assert_fn.call(arm64_info.target_abi == UpdateChecker.ABI_ARM64, "64-bit Android targets arm64")
	assert_fn.call(
		arm64_info.download_url.ends_with("/playhouse-tv-arm64.apk"),
		"64-bit Android picks playhouse-tv-arm64.apk"
	)

	var multi_abi_dev := JSON.stringify({
		"tag_name": "dev-latest",
		"name": "Playhouse Android TV Dev (v2.1.0-dev.80)",
		"body": "- **Version:** `2.1.0-dev.80` (`versionCode 80`)",
		"draft": false,
		"prerelease": true,
		"assets": [
			{
				"name": "playhouse-tv-dev.apk",
				"browser_download_url": "https://github.com/JokJaBre/Playhouse/releases/download/dev-latest/playhouse-tv-dev.apk",
			},
			{
				"name": "playhouse-tv-dev-arm64.apk",
				"browser_download_url": "https://github.com/JokJaBre/Playhouse/releases/download/dev-latest/playhouse-tv-dev-arm64.apk",
			},
			{
				"name": "playhouse-tv-dev-armv7.apk",
				"browser_download_url": "https://github.com/JokJaBre/Playhouse/releases/download/dev-latest/playhouse-tv-dev-armv7.apk",
			},
		],
	})

	var dev_arm32 := UpdateChecker.parse_release_payload(multi_abi_dev, "2.1.0-dev.79", UpdateChecker.CHANNEL_DEV, 79, "arm32")
	assert_fn.call(
		dev_arm32.download_url.ends_with("/playhouse-tv-dev-armv7.apk"),
		"Dev channel on 32-bit Android selects playhouse-tv-dev-armv7.apk"
	)
	var dev_arm64 := UpdateChecker.parse_release_payload(multi_abi_dev, "2.1.0-dev.79", UpdateChecker.CHANNEL_DEV, 79, "arm64")
	assert_fn.call(
		dev_arm64.download_url.ends_with("/playhouse-tv-dev-arm64.apk"),
		"Dev channel on 64-bit Android selects playhouse-tv-dev-arm64.apk"
	)

	# Legacy release with only universal APK falls back safely on both 32-bit and 64-bit
	var legacy_release := JSON.stringify({
		"tag_name": "v1.5.0",
		"draft": false,
		"prerelease": false,
		"assets": [
			{
				"name": "playhouse-tv.apk",
				"browser_download_url": "https://github.com/JokJaBre/Playhouse/releases/download/v1.5.0/playhouse-tv.apk",
			},
		],
	})
	var legacy_arm32 := UpdateChecker.parse_release_payload(legacy_release, "1.0.0", UpdateChecker.CHANNEL_STABLE, 0, "arm32")
	assert_fn.call(
		legacy_arm32.download_url.ends_with("/playhouse-tv.apk"),
		"32-bit Android falls back cleanly to universal playhouse-tv.apk when split asset is absent"
	)

	# Missing assets fallback still carries the right ABI filename
	var empty_assets := JSON.stringify({
		"tag_name": "v2.2.0",
		"draft": false,
		"prerelease": false,
		"assets": [],
	})
	var empty_arm32 := UpdateChecker.parse_release_payload(empty_assets, "1.0.0", UpdateChecker.CHANNEL_STABLE, 0, "arm32")
	assert_fn.call(
		empty_arm32.download_url.ends_with("/playhouse-tv-armv7.apk"),
		"Empty assets fallback on 32-bit Android targets playhouse-tv-armv7.apk"
	)
	var empty_arm64 := UpdateChecker.parse_release_payload(empty_assets, "1.0.0", UpdateChecker.CHANNEL_DEV, 10, "arm64")
	assert_fn.call(
		empty_arm64.download_url.ends_with("/playhouse-tv-dev-arm64.apk"),
		"Empty assets fallback on Dev 64-bit targets playhouse-tv-dev-arm64.apk"
	)

	assert_fn.call(
		UpdateChecker.detect_device_abi("arm") == UpdateChecker.ABI_ARMV7
		and UpdateChecker.detect_device_abi("armv7l") == UpdateChecker.ABI_ARMV7
		and UpdateChecker.detect_device_abi("aarch64") == UpdateChecker.ABI_ARM64,
		"detect_device_abi handles arm, armv7l, and aarch64 aliases"
	)

	var qr := QrOverlay.new()
	qr.set_update_info(arm32_info)
	assert_fn.call(
		qr._update_banner_label != null
		and qr._update_banner_label.text.contains("32-bit")
		and qr._update_banner_label.text.contains("playhouse-tv-armv7.apk"),
		"QrOverlay update banner labels 32-bit target ABI and exact APK filename"
	)
	qr.free()


func _test_async_check_with_mock_transport(assert_fn: Callable) -> void:
	var mock := MockUpdateTransport.new()
	mock.next_response = FirebaseRestClient.HttpResponse.make_ok(
		200,
		JSON.stringify({
			"tag_name": "v2.0.0",
			"draft": false,
			"prerelease": false,
			"assets": [
				{
					"name": "playhouse-tv.apk",
					"browser_download_url": "https://github.com/JokJaBre/Playhouse/releases/download/v2.0.0/playhouse-tv.apk",
				},
			],
		})
	)

	var checker := UpdateChecker.new(
		mock,
		"1.0.2",
		"https://api.github.com/repos/JokJaBre/Playhouse/releases/latest",
		UpdateChecker.CHANNEL_STABLE
	)
	var emitted: Array[UpdateChecker.UpdateInfo] = []
	checker.update_available.connect(func(info: UpdateChecker.UpdateInfo) -> void:
		emitted.append(info)
	)

	checker.check_for_updates()
	assert_fn.call(mock.requested_urls.size() == 1, "UpdateChecker sends one GET request to releases API")
	assert_fn.call(emitted.size() == 1, "UpdateChecker emits update_available when newer release is returned")
	assert_fn.call(emitted[0].latest_version == "v2.0.0", "Emitted UpdateInfo carries v2.0.0")

	# Offline / HTTP error should fail silently without emitting update_available
	mock.next_response = FirebaseRestClient.HttpResponse.make_error("Network offline", 0)
	checker.check_for_updates()
	assert_fn.call(emitted.size() == 1, "Network error does not emit update_available")
	assert_fn.call(checker.last_info != null and not checker.last_info.available, "Failed check leaves available=false")


func _test_qr_overlay_rechecks_updates_on_open(assert_fn: Callable) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var main_scene := load("res://src/main.tscn") as PackedScene
	if main_scene == null:
		assert_fn.call(false, "res://src/main.tscn failed to load")
		return
	var main := main_scene.instantiate()
	tree.root.add_child(main)
	if not main.is_node_ready():
		main._ready()

	var checker := main.call(&"get_update_checker") as UpdateChecker
	var qr := main.call(&"get_qr_overlay") as QrOverlay
	var hud := main.call(&"get_presentation_hud") as PresentationHud
	assert_fn.call(checker != null, "Main exposes UpdateChecker")

	var mock := MockUpdateTransport.new()
	checker.transport = mock
	checker._in_flight = false
	checker.channel = UpdateChecker.CHANNEL_STABLE
	checker.current_version = "v1.0.2"
	checker.current_version_code = 0

	# Simulate startup check returning current version (no update yet)
	mock.next_response = FirebaseRestClient.HttpResponse.make_ok(
		200,
		JSON.stringify({
			"tag_name": "v1.0.2",
			"draft": false,
			"prerelease": false,
			"assets": [],
		})
	)
	checker.check_for_updates()
	assert_fn.call(mock.requested_urls.size() == 1, "Initial update check sends 1 request")
	assert_fn.call(checker.last_info != null and checker.last_info.checked and not checker.last_info.available, "Initial check marks app up-to-date")
	assert_fn.call(not qr.is_update_available(), "QrOverlay shows no update before newer release")

	# Simulate a new release published while the APK stays running, then open QR overlay
	mock.next_response = FirebaseRestClient.HttpResponse.make_ok(
		200,
		JSON.stringify({
			"tag_name": "v2.0.0",
			"draft": false,
			"prerelease": false,
			"assets": [
				{
					"name": "playhouse-tv.apk",
					"browser_download_url": "https://github.com/JokJaBre/Playhouse/releases/download/v2.0.0/playhouse-tv.apk",
				},
			],
		})
	)
	main.call(&"open_qr_overlay", null)
	assert_fn.call(
		mock.requested_urls.size() == 2,
		"Opening QR overlay triggers a fresh update check even after an up-to-date check (urls=%d, open=%s, in_tree=%s, web=%s, args=%s)" % [
			mock.requested_urls.size(),
			str(qr.is_open()),
			str(main.is_inside_tree()),
			str(OS.has_feature("web")),
			str(OS.get_cmdline_user_args()),
		]
	)
	assert_fn.call(qr.is_update_available(), "QrOverlay updates live with newly available release")
	assert_fn.call(hud._qr_update_tag != null and hud._qr_update_tag.visible, "HUD shows UPDATE tag after live QR re-check finds update")

	tree.root.remove_child(main)
	main.free()

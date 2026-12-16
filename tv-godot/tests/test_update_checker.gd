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
	_test_async_check_with_mock_transport(assert_fn)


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

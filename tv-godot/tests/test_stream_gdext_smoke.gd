extends RefCounted
## Smoke test verifying the optional playhouse_stream GDExtension manifest does
## not break headless/Web/Android test runs when the native desktop .so is absent.


func run_tests(assert_fn: Callable) -> void:
	var manifest_path := "res://gdext/playhouse_stream/playhouse_stream.gdextension"
	assert_fn.call(FileAccess.file_exists(manifest_path), "playhouse_stream.gdextension manifest exists")

	var text := FileAccess.get_file_as_string(manifest_path)
	assert_fn.call(text.contains("playhouse_stream_library_init"), "Manifest defines entry symbol")
	assert_fn.call(text.contains("linux.release.x86_64"), "Manifest includes Linux desktop library entry")
	assert_fn.call(not text.contains("web."), "Manifest excludes Web WASM entries")
	assert_fn.call(not text.contains("android."), "Manifest excludes Android entries")

	# On cloud/headless runs without the compiled .so, ClassDB lookup must be safe.
	var available := ClassDB.class_exists(&"PlayhouseStreamServer")
	assert_fn.call(typeof(available) == TYPE_BOOL, "Optional ClassDB check for PlayhouseStreamServer is safe")

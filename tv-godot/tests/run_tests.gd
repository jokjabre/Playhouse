extends SceneTree

var _total_assertions: int = 0
var _failures: int = 0
var _current_file: String = ""


func _initialize() -> void:
	var test_files := _discover_test_files("res://tests")
	if test_files.is_empty():
		printerr("ERROR: No test_*.gd files discovered in res://tests")
		quit(1)
		return

	var assert_fn := Callable(self, "_assert")
	for file_name in test_files:
		_run_test_file(file_name, assert_fn)

	print("==> Summary: %d file(s), %d assertion(s), %d failure(s)" % [
		test_files.size(),
		_total_assertions,
		_failures,
	])
	quit(0 if _failures == 0 else 1)


func _discover_test_files(dir_path: String) -> PackedStringArray:
	var files := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		printerr("ERROR: Failed to open test directory: %s" % dir_path)
		return files

	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.begins_with("test_") and entry.ends_with(".gd"):
			files.append(entry)
		entry = dir.get_next()
	dir.list_dir_end()

	files.sort()
	return files


func _run_test_file(file_name: String, assert_fn: Callable) -> void:
	_current_file = file_name
	var script_path := "res://tests/%s" % file_name
	var resource := load(script_path)
	if resource == null or not (resource is GDScript):
		_failures += 1
		printerr("FAIL [%s]: Could not load GDScript at %s" % [file_name, script_path])
		return

	var gd_script := resource as GDScript
	var suite: Variant = gd_script.new()
	if suite == null or not suite.has_method("run_tests"):
		_failures += 1
		printerr("FAIL [%s]: Missing run_tests(assert_fn) method" % file_name)
		return

	var assertions_before := _total_assertions
	var failures_before := _failures
	suite.run_tests(assert_fn)
	var suite_assertions := _total_assertions - assertions_before
	var suite_failures := _failures - failures_before

	if suite_failures == 0:
		print("PASS: %s (%d assertion(s))" % [file_name, suite_assertions])
	else:
		printerr("FAIL: %s (%d failure(s) in %d assertion(s))" % [
			file_name,
			suite_failures,
			suite_assertions,
		])


func _assert(condition: bool, message: String = "") -> void:
	_total_assertions += 1
	if condition:
		return
	_failures += 1
	var detail := message if not message.is_empty() else "Assertion failed"
	printerr("  ASSERTION FAILED [%s]: %s" % [_current_file, detail])

extends RefCounted


func run_tests(assert_fn: Callable) -> void:
	assert_fn.call(1 + 1 == 2, "Basic arithmetic smoke check")

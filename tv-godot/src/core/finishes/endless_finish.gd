class_name EndlessFinish extends FinishController
## No-finish controller for endless streaming courses ("endless").


func get_id() -> String:
	return "endless"


func get_tier() -> String:
	return FinishTypes.TIER_NONE


func get_native_capability() -> String:
	return ""


func step_round_completion(ctx: FinishTypes.FinishRuntimeContext) -> void:
	if ctx != null:
		ctx.clear_step_outputs()

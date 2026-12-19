class_name EndlessFinish extends FinishController
## No-finish controller for endless streaming courses ("endless").


func get_id() -> String:
	return "endless"


func get_tier() -> String:
	return FinishTypes.TIER_NONE


func get_native_capability() -> String:
	return ""


func get_endcap_spec(_binding: String = FinishTypes.BINDING_NONE) -> FinishTypes.FinishEndcapSpec:
	var spec := FinishTypes.FinishEndcapSpec.new()
	spec.endcap_kind = FinishTypes.ENDCAP_NONE
	spec.show_ocean_buoys = false
	return spec


func step_round_completion(ctx: FinishTypes.FinishRuntimeContext) -> void:
	if ctx != null:
		ctx.clear_step_outputs()

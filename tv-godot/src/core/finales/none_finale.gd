class_name NoneFinale extends FinaleController
## No-finale controller for endless streaming courses ("none").


func get_id() -> String:
	return "none"


func get_tier() -> String:
	return FinaleTypes.TIER_NONE


func get_native_capability() -> String:
	return ""


func get_endcap_spec(_binding: String = FinaleTypes.BINDING_NONE) -> FinaleTypes.FinaleEndcapSpec:
	var spec := FinaleTypes.FinaleEndcapSpec.new()
	spec.endcap_kind = FinaleTypes.ENDCAP_NONE
	spec.show_water_markers = false
	return spec


func step_round_completion(ctx: FinaleTypes.FinaleRuntimeContext) -> void:
	if ctx != null:
		ctx.clear_step_outputs()

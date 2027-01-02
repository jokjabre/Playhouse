class_name CameraTypes extends RefCounted
## Pure headless data structures shared across CameraModes, CameraBroadcastShots, and CameraCustomRig.


class CameraPose extends RefCounted:
	var position: Vector3 = Vector3.ZERO
	var look_at: Vector3 = Vector3(0.0, 0.0, -1.0)
	var up: Vector3 = Vector3.UP
	var fov: float = 46.0

	func is_valid() -> bool:
		if not position.is_finite() or not look_at.is_finite() or not up.is_finite():
			return false
		if is_nan(fov) or is_inf(fov) or fov < 28.0 or fov > 78.0:
			return false
		if (look_at - position).length_squared() <= 1e-8:
			return false
		if up.length_squared() <= 1e-8:
			return false
		return true


class CustomRigOffset extends RefCounted:
	var local_side: float = 0.0
	var local_height: float = 0.0
	var local_back: float = 0.0


class AutoCameraBias extends RefCounted:
	var tv: float = 1.0
	var chase: float = 1.0
	var front: float = 1.0
	var flyby: float = 1.0
	var orbit: float = 1.0
	var loop_crane: float = 1.0

	func reset() -> void:
		tv = 1.0
		chase = 1.0
		front = 1.0
		flyby = 1.0
		orbit = 1.0
		loop_crane = 1.0

	func multiply_from_dict(d: Dictionary) -> void:
		if d.is_empty():
			return
		tv *= maxf(0.0, float(d.get("tv", 1.0)))
		chase *= maxf(0.0, float(d.get("chase", 1.0)))
		front *= maxf(0.0, float(d.get("front", 1.0)))
		flyby *= maxf(0.0, float(d.get("flyby", 1.0)))
		orbit *= maxf(0.0, float(d.get("orbit", 1.0)))
		var lc_val: Variant = d.get("loop-crane", d.get("loop_crane", 1.0))
		loop_crane *= maxf(0.0, float(lc_val))


class CameraFrameContext extends RefCounted:
	var director: CameraDirector = null
	var phase: String = "playing"
	var camera_mode: String = "tv"
	var chase_variant: String = ""
	var focus_mode: String = "pack-or-player"
	var auto_camera_bias: AutoCameraBias = null
	var custom_camera: SceneTypes.CustomCameraRigData = null
	var course: SimTypes.TrackCourseData = null
	var racers: Array = []
	var sorted_now: Array = []
	var focus_car: Variant = null
	var active_show_car: Variant = null
	var physics_config: SceneTypes.PhysicsConfigData = null
	var title_center: Vector3 = Vector3.ZERO
	var title_orbit_time: float = 0.0
	var garage_position: Vector3 = Vector3.ZERO
	var garage_yaw: float = 0.62
	var garage_pitch: float = 0.30
	var garage_distance: float = 3.55
	var garage_viewport_bias_x: float = 0.0
	var garage_viewport_bias_y: float = 0.0
	var pointer_orbit_angle: float = 0.0
	var pointer_zoom_offset: float = 0.0
	var tv_director_clock: float = 0.0
	var trauma: float = 0.0
	var show_panning_to_next: bool = false
	var aspect: float = 16.0 / 9.0
	var dt: float = 1.0 / 60.0
	var interp: CameraDirector.PoseInterpContext = null
	var location_hints: LocationBlueprint.LocationCameraHints = null
	var finale_camera_cue_active: bool = false
	var finale_camera_pos: Vector3 = Vector3.ZERO
	var finale_camera_look: Vector3 = Vector3.ZERO
	var finale_camera_fov: float = 46.0
	var exclude_finished_racers: bool = false
	var camera_pacing_lane: String = "action"
	var has_clear_end_section: bool = false
	var clear_end_ratio: float = 0.30
	var finale_pad: LocationBlueprint.FinalePadSlot = null
	var finale_binding: String = ""
	var finale_id: String = ""
	var showcase_seed: int = 0
	var show_active_index: int = 0
	var show_launch_phase: int = 0
	var show_drop_elapsed: float = 0.0
	var course_camera_network: CourseCameraNetwork = null
	var blueprint: LocationBlueprint.LocationSpatialBlueprint = null
	var locked_racer_id: String = ""
	var race_time: float = 0.0



class CameraTargetPose extends RefCounted:
	var cam: Vector3 = Vector3.ZERO
	var look: Vector3 = Vector3.ZERO
	var up: Vector3 = Vector3.UP
	var fov: float = 46.0
	var pos_damp: float = 5.5
	var look_damp: float = 6.5
	var use_c1_director_rig: bool = false
	var snap_cut: bool = false
	var allow_low_cam_y: bool = false


class GameplaySharedFrame extends RefCounted:
	var cam_focus: Variant = null
	var cam_focus_pos: Vector3 = Vector3.ZERO
	var cam_focus_fwd: Vector3 = Vector3(1.0, 0.0, 0.0)
	var cam_focus_up: Vector3 = Vector3.UP
	var cam_focus_vel: Vector3 = Vector3.ZERO
	var cam_focus_s: float = 0.0
	var cam_focus_speed: float = 0.0
	var mobile_portrait: float = 0.0
	var water_blend: float = 0.0
	var width_lift: float = 0.0
	var spread_pull: float = 0.0
	var fwd_x: float = 1.0
	var fwd_z: float = 0.0
	var side_x: float = 0.0
	var side_z: float = 1.0
	var pack_centroid_pos: Vector3 = Vector3.ZERO
	var pack_front_pos: Vector3 = Vector3.ZERO
	var pack_tail_pos: Vector3 = Vector3.ZERO
	var pack_span: float = 0.0
	var pack_count: int = 1
	var pack_has_rivals_ahead: bool = false


class ResolvedCustomAnchor extends RefCounted:
	var pos: Vector3 = Vector3.ZERO
	var fwd_x: float = 1.0
	var fwd_z: float = 0.0
	var side_x: float = 0.0
	var side_z: float = 1.0
	var look_target: Vector3 = Vector3.ZERO
	var s: float = 0.0
	var stationary: bool = false
	var snap_cut: bool = false


class AutoShotTarget extends RefCounted:
	var yaw: float = 0.85
	var dist: float = 11.4
	var height: float = 7.6
	var fov: float = 44.0

@icon("res://addons/nightmare_toolkit/icons/personagem.svg")
class_name CharacterSystem
extends CharacterBody3D
## Character System: a complete, configurable playable character.
## Walk, run, crouch (silent), jump with coyote time, grab ledges and climb,
## hide from enemies, make noise and play sounds/animations. When added to a
## scene it builds its own collision, visual, animations, camera and Behavior.
## Double-click the node (Scene dock) to open the Character Configurator.

signal state_changed(old_state: int, new_state: int)
signal footstep(running: bool)
signal jumped
signal landed(fall_speed: float)
signal hidden_changed(is_hidden: bool)
signal died
signal respawned
signal anim_state_changed(old_state_name: String, new_state_name: String)
signal ledge_grabbed(point: Vector3, normal: Vector3, climbable: Node)
signal ledge_released
signal climbed_up

enum State { IDLE, WALK, RUN, CROUCH, AIR, HANG, CLIMB, DEAD }

@export_group("Abilities")
@export var can_run := true
@export var can_jump := true
@export var can_crouch := true
## Footsteps and landings make noise that enemies can hear.
@export var makes_noise := true

@export_group("Movement")
@export var walk_speed := 2.2
@export var run_speed := 4.2
@export var crouch_speed := 1.1
@export var acceleration := 14.0
@export var deceleration := 18.0
@export_range(0.0, 1.0) var air_control := 0.45
@export var turn_speed := 12.0
## Allows walking in depth (into/out of the screen).
@export var allow_depth_movement := true
@export_range(0.0, 1.0) var depth_speed_scale := 0.85

@export_group("Input Direction")
## If true, input follows the current camera. If false, uses the axes below
## (recommended for side-view cameras).
@export var camera_relative := false
@export var world_right := Vector3.RIGHT
@export var world_forward := Vector3.FORWARD

@export_group("Jump")
@export var jump_velocity := 4.6
@export var gravity_multiplier := 1.0
@export var fall_gravity_multiplier := 1.6
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.12
## Fall speed from which the player dies on landing (0 = off).
@export var lethal_fall_speed := 0.0

@export_group("Crouch")
@export_range(0.2, 1.0) var crouch_height_scale := 0.6
@export var crouch_is_toggle := false

@export_group("Ledge Grab & Climb")
@export var ledge_grab_enabled := true
## Where ledges can be grabbed: CSClimbable zones and/or any wall edge (raycast).
@export_enum("Climbable zones + any wall", "Only Climbable zones", "Any wall (raycast)") var ledge_detection := 0
@export var body_radius := 0.3
@export var ledge_max_height := 1.5
@export var ledge_min_height := 0.6
@export var ledge_reach := 0.45
## Places the body so the HANDS of the hanging animation are exactly on the
## ledge (measured from the skeleton, works with any model size). Off = the
## feet are put `hang_offset` below the ledge.
@export var align_hands_to_ledge := true
## Fallback distance from the feet to the ledge while hanging (used when the
## hands can't be measured: no skeleton, no hand bones or no hanging animation).
@export var hang_offset := 1.05
## Gap between the body and the wall while hanging.
@export var hang_wall_gap := 0.02
## Climb duration when there is no climbing animation (or match_climb_animation is off).
@export var climb_time := 0.45
## Animations WITHOUT root motion: part of the climb (0-1) used to rise; the
## body then moves forward onto the top. Animations WITH root motion follow
## their own movement (motion warping) and ignore this.
@export_range(0.2, 0.95) var climb_rise_portion := 0.6
## Climb automatically right after grabbing (no input needed).
@export var auto_climb_up := false
## How long (s) W must be held to climb up (0 = as soon as it is pressed).
@export var climb_hold_time := 0.0
## After dropping/climbing, ledges can't be grabbed again for this long (s).
@export var regrab_cooldown := 0.35
## Uses the length of the climbing animation as the climb duration.
@export var match_climb_animation := true
## Move sideways along the ledge while hanging.
@export var can_shimmy := true
@export var shimmy_speed := 1.0
## How far above the hand sockets a ledge can still be reached (m).
@export var hand_reach_above := 0.25
@export_flags_3d_physics var ledge_mask := 1

@export_group("Hand IK (Climbing)")
## Places both hands exactly on the ledge with IK (needs the hand sockets).
@export var hand_ik_enabled := true
## Sockets (Animation Editor → Sockets) on the hand bones.
@export var left_hand_socket := "LeftHand"
@export var right_hand_socket := "RightHand"
## Distance between the hands on the ledge.
@export var hand_spacing := 0.45
## Hand target offset up (+) from the ledge top.
@export var hand_offset_up := 0.02
## Hand target offset away from the wall (+).
@export var hand_offset_out := 0.05
## Bones from the hand up to the IK root (2 = forearm + upper arm).
@export_range(1, 4) var arm_chain_length := 2
@export var hand_ik_blend_time := 0.15

@export_group("Noise")
@export var walk_noise_radius := 3.0
@export var run_noise_radius := 8.0
@export var crouch_noise_radius := 0.0
@export var land_noise_radius := 6.0
@export var walk_step_interval := 0.45
@export var run_step_interval := 0.3
@export var crouch_step_interval := 0.6

@export_group("References")
## Visual node that turns toward the movement direction. If empty, turns the body itself.
@export var visual_root: Node3D
@export var collision_shape: CollisionShape3D
@export var animation_player: AnimationPlayer
## Simple mapping state -> animation name. E.g. {"IDLE": "idle", "RUN": "run"}
@export var state_animations: Dictionary = {}
## Makes continuous-state animations (idle, walk, run...) loop even if the
## imported model's animation isn't set to loop.
@export var force_loop_animations := true
@export var input_enabled := true
## On: keyboard/gamepad move the character automatically (nt_* actions).
## Off: only the Behavior Graph moves it (Add Movement Input, Jump, Set Running...).
@export var use_builtin_input := true

@export_group("Push & Pull")
## Walking against a wall/object counts as pushing (animation condition "Pushing").
@export var can_push := true
## Pushed RigidBody3D objects receive a force.
@export var push_rigid_bodies := true
@export var push_force := 60.0
## Holding the grab action with an object in front and walking backwards pulls it.
@export var can_pull := true
## Input action held to grab/pull (when built-in input is on).
@export var grab_action := "nt_interact"
## How far in front of the character an object can be grabbed.
@export var grab_reach := 0.7
## Speed multiplier while pushing or pulling.
@export_range(0.05, 1.0) var push_pull_speed_scale := 0.55
@export_flags_3d_physics var grab_mask := 0xFFFFFFFF

@export_group("Animation States")
## List of animation states. The first one (top to bottom) whose condition is
## true is the one that plays. Edit it in the Animation Editor.
## If empty, the simple "state_animations" mapping is used.
@export var animation_states: Array[CSAnimState] = []
## Angle (degrees) between current and desired direction to count as "Turning".
@export_range(5.0, 180.0) var turn_angle_threshold := 35.0
## How long (s) the "Landing" condition stays active after touching the ground.
@export var landing_time := 0.25

@export_group("Sounds")
@export var footstep_sound: AudioStream
@export var jump_sound: AudioStream
@export var land_sound: AudioStream
@export var death_sound: AudioStream
@export_range(-40.0, 12.0) var sound_volume_db := 0.0
@export_range(0.0, 0.5) var sound_pitch_variation := 0.08

var state: int = State.IDLE
var is_hidden := false
var facing := Vector3.RIGHT

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _coyote := 0.0
var _jump_buffer := 0.0
var _step_timer := 0.0
var _crouching := false
var _hide_sources := {}
var _stand_height := 0.0
var _stand_shape_y := 0.0
var _ledge_top := Vector3.ZERO
var _ledge_normal := Vector3.ZERO
var _was_on_floor := true
var _ext_move := Vector3.ZERO       # movement input from the graph, used this frame
var _ext_move_next := Vector3.ZERO  # accumulated for the next frame
var _graph_run := false
var _graph_crouch := false
var _graph_grab := false
## True while walking against a wall/object.
var is_pushing := false
## True while pulling a grabbed object (walking backwards).
var is_pulling := false
## Object currently grabbed (holding the grab action).
var grabbed_object: Node3D
var _grab_facing := Vector3.ZERO
var _climbables: Array = []
var _ledge: Dictionary = {}
var _ledge_climbable: Node
var _shimmy_dir := 0.0
var _ik_nodes: Array = []
var _ik_targets: Array = []
var _ik_weight := 0.0
var _ik_tween: Tween
var _anim_override := false
var _hang_time := 0.0
var _hang_hold := 0.0
var _hang_input_armed := false
var _regrab_block := 0.0
var _warned_no_hang_anim := false
var _last_fall_speed := 0.0
var _sound_players := {}
var current_anim_state: CSAnimState
var _manual_anim_states := {}
var _land_timer := 0.0
var _turning := false
var _moving_depth := false
var _visual_base_pos := Vector3.ZERO
var _visual_offset := Vector3.ZERO  # body-local offset of visual_root (climb warping)
var _settle_tween: Tween
var _climb: Dictionary = {}         # data of the climb in progress
var _track_cache := {}              # animation id -> {normalized bone: {p, r, s}}
static var _bone_re := RegEx.create_from_string("^mixamorig\\d*[:_\\s]?")


func _ready() -> void:
	add_to_group(NTUtil.GROUP_PLAYER)
	facing = NTUtil.flat(world_right).normalized()
	if collision_shape == null:
		for c in get_children():
			if c is CollisionShape3D:
				collision_shape = c
				break
	if collision_shape and collision_shape.shape:
		var shape = collision_shape.shape.duplicate()
		collision_shape.shape = shape
		_stand_shape_y = collision_shape.position.y
		if shape is CapsuleShape3D or shape is CylinderShape3D:
			_stand_height = shape.height
	var g = NTUtil.game(self)
	if g:
		g.register_player(self)
	_play_state_animation.call_deferred()
	footstep.connect(_on_footstep_sound)
	jumped.connect(_play_sound.bind(&"jump"))
	landed.connect(_on_landed_sound)
	died.connect(_play_sound.bind(&"death"))
	if animation_player and not animation_player.animation_finished.is_connected(_on_anim_finished):
		animation_player.animation_finished.connect(_on_anim_finished)
	if visual_root and visual_root != self:
		_visual_base_pos = visual_root.position
	_fix_sockets()
	_setup_hand_ik.call_deferred()


func _physics_process(delta: float) -> void:
	_ext_move = _ext_move_next
	_ext_move_next = Vector3.ZERO
	_update_anim_states(delta)
	match state:
		State.DEAD:
			_apply_gravity(delta)
			velocity.x = move_toward(velocity.x, 0.0, deceleration * delta)
			velocity.z = move_toward(velocity.z, 0.0, deceleration * delta)
			move_and_slide()
			return
		State.CLIMB:
			_process_climb(delta)
			return
		State.HANG:
			_process_hang(delta)
			return

	var input_dir := _get_input_direction()
	_update_crouch()
	_update_timers(delta)

	var on_floor := is_on_floor()
	if not on_floor:
		_last_fall_speed = max(_last_fall_speed, -velocity.y)

	# Jump
	if can_jump and _jump_buffer > 0.0 and _coyote > 0.0 and not _crouching:
		velocity.y = jump_velocity
		_jump_buffer = 0.0
		_coyote = 0.0
		jumped.emit()

	_apply_gravity(delta)

	# Horizontal velocity
	var target_speed := _current_speed()
	var target_vel := input_dir * target_speed
	var accel := acceleration if input_dir != Vector3.ZERO else deceleration
	if not on_floor:
		accel *= air_control
	var hv := Vector3(velocity.x, 0.0, velocity.z).move_toward(target_vel, accel * delta)
	velocity.x = hv.x
	velocity.z = hv.z

	move_and_slide()
	_process_landing()
	_update_push_pull(input_dir)
	_update_facing(input_dir, delta)
	_process_footsteps(delta, input_dir)

	if not is_on_floor():
		_try_ledge_grab(input_dir)
		if state == State.HANG or state == State.CLIMB:
			return  # just grabbed a ledge: keep the HANG state (don't switch to AIR)

	_update_state(input_dir)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or not use_builtin_input or state == State.DEAD:
		return
	if state == State.HANG or state == State.CLIMB:
		return  # while hanging only W (climb) and S (drop) are used, see _process_hang
	if event.is_action_pressed("nt_jump"):
		_jump_buffer = jump_buffer_time
	if can_crouch and crouch_is_toggle and event.is_action_pressed("nt_crouch"):
		_crouching = not _crouching


# --- Input / movement --------------------------------------------------------

func _get_input_direction() -> Vector3:
	if not input_enabled:
		return Vector3.ZERO
	var dir := Vector3.ZERO
	if use_builtin_input:
		dir = axis_to_world(get_move_axis())
	dir += _ext_move
	return dir.limit_length(1.0)


## Raw movement axes from keyboard/gamepad: x = right(+)/left(-), y = forward(+)/back(-).
func get_move_axis() -> Vector2:
	var v := Input.get_vector("nt_move_left", "nt_move_right", "nt_move_back", "nt_move_forward")
	if not allow_depth_movement:
		v.y = 0.0
	return v


## Converts axes (x = right, y = forward) to a world direction (side view or camera relative).
func axis_to_world(axis: Vector2) -> Vector3:
	var right := NTUtil.flat(world_right).normalized()
	var fwd := NTUtil.flat(world_forward).normalized()
	if camera_relative and is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam:
			right = NTUtil.flat(cam.global_basis.x).normalized()
			fwd = NTUtil.flat(-cam.global_basis.z).normalized()
	return (right * axis.x + fwd * (axis.y * depth_speed_scale)).limit_length(1.0)


func _wants_run() -> bool:
	if not can_run or not input_enabled:
		return false
	return _graph_run or (use_builtin_input and Input.is_action_pressed("nt_run"))


func _wants_crouch() -> bool:
	if not can_crouch or not input_enabled:
		return false
	return _graph_crouch or (use_builtin_input and Input.is_action_pressed("nt_crouch"))


func _current_speed() -> float:
	var s := walk_speed
	if _crouching:
		s = crouch_speed
	elif _wants_run():
		s = run_speed
	if is_pushing or is_pulling:
		s *= push_pull_speed_scale
	return s


func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		return
	var mult := fall_gravity_multiplier if velocity.y < 0.0 else gravity_multiplier
	velocity.y -= _gravity * mult * delta


func _update_timers(delta: float) -> void:
	_regrab_block = maxf(_regrab_block - delta, 0.0)
	_jump_buffer = max(_jump_buffer - delta, 0.0)
	if is_on_floor():
		_coyote = coyote_time
	else:
		_coyote = max(_coyote - delta, 0.0)


func _update_facing(input_dir: Vector3, delta: float) -> void:
	# Rotate only around the vertical axis, by angle (stable even when turning 180°).
	var flat_input := NTUtil.flat(input_dir)
	_turning = false
	_moving_depth = false
	if grabbed_object and _grab_facing != Vector3.ZERO:
		facing = _grab_facing  # holding an object: keep facing it
		flat_input = Vector3.ZERO
	if flat_input.length() > 0.1:
		var fwd_axis := NTUtil.flat(world_forward).normalized()
		var right_axis := NTUtil.flat(world_right).normalized()
		_moving_depth = absf(flat_input.dot(fwd_axis)) > absf(flat_input.dot(right_axis))
		_turning = rad_to_deg(NTUtil.flat(facing).angle_to(flat_input)) > turn_angle_threshold
		var cur_yaw := atan2(facing.x, facing.z)
		var target_yaw := atan2(flat_input.x, flat_input.z)
		var yaw := lerp_angle(cur_yaw, target_yaw, clamp(turn_speed * delta, 0.0, 1.0))
		facing = Vector3(sin(yaw), 0.0, cos(yaw))
	var node: Node3D = visual_root if visual_root else self
	var flat_facing := NTUtil.flat(facing)
	if flat_facing.length() > 0.01:
		# The model front is -Z: rotate so -Z points to "facing".
		var look_yaw := atan2(-flat_facing.x, -flat_facing.z)
		var keep_scale := node.global_basis.get_scale()
		node.global_basis = Basis(Vector3.UP, look_yaw) * Basis.from_scale(keep_scale)


func _process_landing() -> void:
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		landed.emit(_last_fall_speed)
		_land_timer = landing_time
		if _last_fall_speed > 4.0:
			if makes_noise:
				NTUtil.emit_noise(self, global_position, land_noise_radius * clamp(_last_fall_speed / 8.0, 0.5, 1.5))
		if lethal_fall_speed > 0.0 and _last_fall_speed >= lethal_fall_speed:
			_kill(&"fall")
		_last_fall_speed = 0.0
	_was_on_floor = on_floor


func _process_footsteps(delta: float, input_dir: Vector3) -> void:
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if not is_on_floor() or hspeed < 0.3 or input_dir == Vector3.ZERO:
		_step_timer = 0.0
		return
	var running := state == State.RUN
	var interval := run_step_interval if running else (crouch_step_interval if _crouching else walk_step_interval)
	_step_timer -= delta
	if _step_timer <= 0.0:
		_step_timer = interval
		footstep.emit(running)
		var r := run_noise_radius if running else (crouch_noise_radius if _crouching else walk_noise_radius)
		if makes_noise:
			NTUtil.emit_noise(self, global_position, r)


func _update_state(input_dir: Vector3) -> void:
	var s: int
	if not is_on_floor():
		s = State.AIR
	elif _crouching:
		s = State.CROUCH
	elif input_dir.length() > 0.1:
		s = State.RUN if _wants_run() else State.WALK
	else:
		s = State.IDLE
	_set_state(s)


func _set_state(s: int) -> void:
	if s == state:
		return
	var old := state
	state = s
	state_changed.emit(old, s)
	_play_state_animation()


func _play_state_animation() -> void:
	if animation_player == null or not animation_states.is_empty():
		return
	var key: String = State.keys()[state]
	if state_animations.has(key) and animation_player.has_animation(state_animations[key]):
		var anim_name: StringName = state_animations[key]
		if force_loop_animations and state in [State.IDLE, State.WALK, State.RUN, State.CROUCH, State.AIR, State.HANG]:
			var anim := animation_player.get_animation(anim_name)
			if anim and anim.loop_mode == Animation.LOOP_NONE:
				anim.loop_mode = Animation.LOOP_LINEAR
		animation_player.play(anim_name, 0.15)


# --- Crouch ------------------------------------------------------------------

func _update_crouch() -> void:
	if not crouch_is_toggle:
		var want: bool = _wants_crouch()
		if want:
			_crouching = true
		elif _crouching and _has_headroom():
			_crouching = false
	_apply_crouch_shape()


func is_crouching() -> bool:
	return _crouching


func _apply_crouch_shape() -> void:
	if collision_shape == null or _stand_height <= 0.0:
		return
	var shape = collision_shape.shape
	var target_h := _stand_height * (crouch_height_scale if _crouching else 1.0)
	if is_equal_approx(shape.height, target_h):
		return
	shape.height = target_h
	collision_shape.position.y = _stand_shape_y - (_stand_height - target_h) * 0.5


func _has_headroom() -> bool:
	if _stand_height <= 0.0:
		return true
	var from := global_position + Vector3.UP * (_stand_shape_y - _stand_height * 0.5 + _stand_height * crouch_height_scale)
	var to := global_position + Vector3.UP * (_stand_shape_y + _stand_height * 0.5 + 0.05)
	return _ray(from, to).is_empty()


# --- Hide --------------------------------------------------------------------

## Marks the character as hidden (enemies can't see it) while any "source" is
## active. Use it from scripts or with the graph node "Set Hidden".
func set_hide_source(source: Object, active: bool) -> void:
	if active:
		_hide_sources[source] = true
	else:
		_hide_sources.erase(source)
	var h := not _hide_sources.is_empty()
	if h != is_hidden:
		is_hidden = h
		hidden_changed.emit(h)


# --- Ledges ------------------------------------------------------------------

## Called by CSClimbable zones.
func _enter_climbable(c: Node) -> void:
	if not _climbables.has(c):
		_climbables.append(c)


func _exit_climbable(c: Node) -> void:
	_climbables.erase(c)


func _try_ledge_grab(input_dir: Vector3) -> void:
	if not ledge_grab_enabled or velocity.y > 1.5 or _regrab_block > 0.0:
		return
	# 1) Interactive climb zones (CSClimbable), checked with the hands' reach.
	if ledge_detection != 2:
		for c in _climbables:
			if not is_instance_valid(c) or not bool(c.get("enabled")) or not bool(c.get("allow_hang")):
				continue
			var ledge: Dictionary = c.call("get_ledge", global_position)
			if not ledge.is_empty() and _can_reach_ledge(ledge, input_dir):
				_grab_ledge(ledge, c)
				return
	if ledge_detection == 1:
		return
	# 2) Any wall edge (raycast), while moving toward it.
	if input_dir.dot(facing) <= 0.3:
		return
	var fwd := facing.normalized()
	var low := global_position + Vector3.UP * ledge_min_height
	var wall := _ray(low, low + fwd * (body_radius + ledge_reach))
	if wall.is_empty():
		wall = _ray(global_position + Vector3.UP * ledge_max_height * 0.8,
			global_position + Vector3.UP * ledge_max_height * 0.8 + fwd * (body_radius + ledge_reach))
		if wall.is_empty():
			return
	var wall_normal: Vector3 = wall.normal
	if abs(wall_normal.y) > 0.3:
		return
	var head := global_position + Vector3.UP * (ledge_max_height + 0.1)
	if not _ray(head, head + fwd * (body_radius + ledge_reach)).is_empty():
		return  # wall continues above: not a ledge
	var probe: Vector3 = wall.position - wall_normal * 0.15
	probe.y = head.y
	var top := _ray(probe, Vector3(probe.x, global_position.y + ledge_min_height * 0.5, probe.z))
	if top.is_empty() or (top.normal as Vector3).dot(Vector3.UP) < 0.7:
		return
	# Low edges (boxes, steps) are not grabbed: the player just jumps on top.
	var floor_y := global_position.y - 5.0
	var ground := _ray(global_position + Vector3.UP * 0.1, global_position + Vector3.DOWN * 5.0)
	if not ground.is_empty():
		floor_y = ground.position.y
	var top_y: float = top.position.y
	if top_y - floor_y < hang_offset + 0.1:
		return
	var n := NTUtil.flat(wall_normal).normalized()
	var point: Vector3 = wall.position
	point.y = top_y
	_grab_ledge({
		"point": point, "normal": n, "tangent": Vector3.UP.cross(n).normalized(),
		"top_y": top_y, "climb_point": point - n * (body_radius + 0.1), "min_y": floor_y + 0.02,
	}, null)


## Hands-based reach test: the ledge must be within the reach of the hand sockets
## (or ledge_max_height without sockets) and the character must face the wall.
func _can_reach_ledge(ledge: Dictionary, input_dir: Vector3) -> bool:
	var top_y: float = ledge.point.y
	var feet := global_position.y
	if top_y - feet < ledge_min_height:
		return false  # low edge: just jump on top
	var reach_y := feet + ledge_max_height
	var hands := _hand_sockets()
	if hands.size() == 2:
		var hand_y := maxf((hands[0] as Node3D).global_position.y, (hands[1] as Node3D).global_position.y)
		reach_y = maxf(reach_y, hand_y + hand_reach_above)
	if top_y > reach_y:
		return false
	var n: Vector3 = ledge.normal
	var dist := NTUtil.flat(global_position - (ledge.point as Vector3)).dot(n)
	if dist < -0.05 or dist > body_radius + ledge_reach + 0.25:
		return false
	var toward := maxf(NTUtil.flat(facing).normalized().dot(-n), NTUtil.flat(input_dir).dot(-n))
	return toward > 0.3


func _grab_ledge(ledge: Dictionary, climbable: Node) -> void:
	_ledge = ledge
	_ledge_climbable = climbable
	_ledge_top = ledge.point
	_ledge_normal = ledge.normal
	_climb = {}
	_kill_settle()
	_set_visual_offset(Vector3.ZERO)
	# Provisional position (fixed offset), then the real one measured from the
	# skeleton: the hands of the hanging pose go exactly onto the ledge.
	var hang_pos: Vector3 = (ledge.point as Vector3) + (ledge.normal as Vector3) * (body_radius + hang_wall_gap)
	hang_pos.y = (ledge.point as Vector3).y - hang_offset
	global_position = hang_pos
	velocity = Vector3.ZERO
	facing = -(ledge.normal as Vector3)
	_update_facing(Vector3.ZERO, 1.0)
	if align_hands_to_ledge:
		hang_pos = _aligned_hang_position(hang_pos)
	if ledge.has("min_y"):
		hang_pos.y = maxf(hang_pos.y, float(ledge.min_y))
	global_position = hang_pos
	_shimmy_dir = 0.0
	_hang_time = 0.0
	_hang_hold = 0.0
	_hang_input_armed = absf(Input.get_axis("nt_move_back", "nt_move_forward")) < 0.3
	_jump_buffer = 0.0
	_set_state(State.HANG)
	_update_anim_states(0.0)  # switch to the Hanging animation right away
	_start_hand_ik()
	_check_ledge_animations()
	_play_ledge_override("hang_animation")
	ledge_grabbed.emit(ledge.point, ledge.normal, climbable)


func _process_hang(delta: float) -> void:
	_shimmy_dir = 0.0
	_hang_time += delta
	var auto := auto_climb_up or (_ledge_climbable != null and bool(_ledge_climbable.get("auto_climb_up")))
	if auto and _hang_time >= 0.2:
		_climb_ledge()
		return
	if not input_enabled or not use_builtin_input:
		return  # graph-controlled: use Climb Up / Drop From Ledge nodes
	var n: Vector3 = _ledge_normal
	# The character stays hanging with no input. W (nt_move_forward) climbs,
	# S (nt_move_back) drops. The key must be pressed AFTER grabbing (if it was
	# already held during the jump, release it first).
	var up_down := Input.get_axis("nt_move_back", "nt_move_forward")
	if absf(up_down) < 0.3:
		_hang_input_armed = true
		_hang_hold = 0.0
	elif _hang_input_armed:
		if up_down > 0.0:
			_hang_hold += delta
			if _hang_hold >= climb_hold_time:
				_climb_ledge()
				return
		else:
			_drop_from_ledge()
			return
	var allow := can_shimmy and (_ledge_climbable == null or bool(_ledge_climbable.get("allow_shimmy")))
	if not allow:
		return
	# Shimmy with A/D only (W/S are reserved for climb/drop).
	var side_axis := Input.get_axis("nt_move_left", "nt_move_right")
	var side_dir := axis_to_world(Vector2(side_axis, 0.0))
	var t: Vector3 = _ledge.get("tangent", Vector3.UP.cross(n).normalized())
	var side := side_dir.dot(t)
	if absf(side) < 0.3:
		return
	var step := t * signf(side) * shimmy_speed * delta
	var new_point := _ledge_top + step
	if _ledge_climbable and _ledge.has("a"):
		var a: Vector3 = _ledge.a
		var b: Vector3 = _ledge.b
		var ab := b - a
		var length := ab.length()
		var along := (new_point - a).dot(ab / maxf(length, 0.001))
		var margin := minf(hand_spacing * 0.5 + 0.05, length * 0.5)
		if along < margin or along > length - margin:
			return
	else:
		var y := _probe_ledge_height(new_point, n)
		if is_inf(y):
			return
		new_point.y = y
	global_position += new_point - _ledge_top  # keeps the hands-on-ledge alignment
	_ledge_top = new_point
	_ledge["point"] = new_point
	var right := NTUtil.flat(facing).normalized().cross(Vector3.UP)
	_shimmy_dir = signf(step.dot(right))
	_update_ik_targets()


## Height of a generic ledge at `point` (INF if there is no ledge there).
func _probe_ledge_height(point: Vector3, normal: Vector3) -> float:
	var from := point - normal * 0.12 + Vector3.UP * 0.3
	var hit := _ray(from, from + Vector3.DOWN * 0.6)
	if hit.is_empty() or (hit.normal as Vector3).dot(Vector3.UP) < 0.7:
		return INF
	return float(hit.position.y)


func _climb_ledge() -> void:
	if state != State.HANG:
		return
	if _ledge_climbable and not bool(_ledge_climbable.get("allow_climb_up")):
		return
	_set_state(State.CLIMB)
	_update_anim_states(0.0)  # switch to the Climbing animation right away
	_play_ledge_override("climb_animation")
	_jump_buffer = 0.0
	velocity = Vector3.ZERO
	_climb = _plan_climb()


## Motion warping plan of the climb. Everything is measured from the skeleton:
## - start: the hands of the climbing pose stay where the hanging hands were;
## - end: the hips end exactly at standing height (idle pose) on the top.
## The difference between what the animation does and what this ledge needs is
## spread over the climb, following the animation's own movement when it has
## root motion, or a rise-then-forward curve when it doesn't.
func _plan_climb() -> Dictionary:
	var n := _ledge_normal
	var info := _ledge_anim("climb")
	var anim: Animation = info.anim
	var dur := climb_time
	var override_time := float(_ledge_climbable.get("climb_time_override")) if _ledge_climbable else 0.0
	if override_time > 0.0:
		dur = override_time
	elif match_climb_animation and anim:
		dur = anim.length / maxf(float(info.speed), 0.05)
	var o_start := global_position
	var o_end: Vector3 = _ledge.get("climb_point", _ledge_top - n * (body_radius + 0.1))
	o_end.y = _ledge_top.y + 0.01
	var c := {
		"t": 0.0, "dur": maxf(dur, 0.05), "o_start": o_start, "o_end": o_end,
		"anim": anim, "anim_name": info.name, "blend": float(info.blend),
		"skel": null, "hips": -1, "h0": Vector3.ZERO, "disp": Vector3.ZERO,
		"w0": Vector3.ZERO, "w1": o_end - o_start, "released": false,
	}
	var skel := find_skeleton()
	if skel == null:
		return c
	var hips := _hips_bone(skel)
	if hips < 0:
		return c
	var hang: Animation = _ledge_anim("hang").anim
	var pose: Animation = anim if anim else hang  # pose shown while climbing
	var h0 := _anim_point(skel, pose, hips, 0.0, o_start)
	var h1 := _anim_point(skel, pose, hips, pose.length if pose else 0.0, o_start)
	# Hips of the idle pose standing on the top = where the climb must end.
	var idle_hips := _anim_point(skel, _ledge_anim("idle").anim, hips, 0.0, o_end)
	c.skel = skel
	c.hips = hips
	c.h0 = h0
	c.disp = h1 - h0
	c.w1 = idle_hips - h1
	# Start: keep the hands where they were while hanging.
	var hb := _hand_bones(skel)
	if anim and hb.size() == 2:
		var climb_mid := (_anim_point(skel, anim, hb[0], 0.0, o_start) + _anim_point(skel, anim, hb[1], 0.0, o_start)) * 0.5
		var hang_mid := _hand_target_point()
		if hang:
			hang_mid = (_anim_point(skel, hang, hb[0], 0.0, o_start) + _anim_point(skel, hang, hb[1], 0.0, o_start)) * 0.5
		var d := hang_mid - climb_mid
		var w0 := Vector3.UP * d.y + n * d.dot(n)
		if w0.length() < 1.0:
			c.w0 = w0
	return c


func _process_climb(delta: float) -> void:
	if _climb.is_empty():
		_climb = _plan_climb()
	var c := _climb
	c.t = float(c.t) + delta
	var u := clampf(float(c.t) / float(c.dur), 0.0, 1.0)
	var o_start: Vector3 = c.o_start
	var o_end: Vector3 = c.o_end
	var fwd := -_ledge_normal
	# Default progress curves (animation without root motion): rise, then forward.
	var rise := clampf(climb_rise_portion, 0.2, 0.95)
	var py := smoothstep(0.0, rise, u)
	var pf := smoothstep(rise * 0.5, 1.0, u)
	var anim: Animation = c.anim
	var skel := c.skel as Skeleton3D
	if anim and skel and int(c.hips) >= 0 and u < 1.0:
		# Where the animation really is (falls back to the normalized time).
		var at := u * anim.length
		if animation_player and animation_player.current_animation == String(c.anim_name):
			at = animation_player.current_animation_position
		var h := _anim_point(skel, anim, int(c.hips), at, o_start) - (c.h0 as Vector3)
		var disp: Vector3 = c.disp
		# With root motion, follow the animation's own rise / forward movement.
		if disp.y > 0.25:
			py = clampf(h.y / disp.y, -0.25, 1.25)
		var df := disp.dot(fwd)
		if df > 0.15:
			pf = clampf(h.dot(fwd) / df, -0.25, 1.25)
	if u >= 1.0:
		py = 1.0
		pf = 1.0
	# Visual correction (motion warping) on top of the animation.
	var w0: Vector3 = c.w0
	var dw: Vector3 = (c.w1 as Vector3) - w0
	var blend_in := 1.0 if float(c.blend) <= 0.001 else clampf(float(c.t) / float(c.blend), 0.0, 1.0)
	var w := w0 * blend_in + Vector3(dw.x * pf, dw.y * py, dw.z * pf)
	# The body (and the camera) follow the same path; the visual is compensated.
	var o := Vector3(
		lerpf(o_start.x, o_end.x, clampf(pf, 0.0, 1.0)),
		lerpf(o_start.y, o_end.y, clampf(py, 0.0, 1.0)),
		lerpf(o_start.z, o_end.z, clampf(pf, 0.0, 1.0)))
	global_position = o
	_set_visual_offset(global_basis.inverse() * (o_start + w - o))
	if not bool(c.released) and u >= 0.6:
		c.released = true
		_stop_hand_ik()  # hands let go once the body is up
	if u >= 1.0:
		_finish_climb()


## Length of the climbing animation (climbable override or "Climbing" state).
func _climb_animation_length() -> float:
	var info := _ledge_anim("climb")
	if info.anim == null:
		return 0.0
	return (info.anim as Animation).length / maxf(float(info.speed), 0.05)


func _finish_climb() -> void:
	if state != State.CLIMB:
		return
	var c := _climb
	var end_offset := Vector3.ZERO
	if not c.is_empty():
		global_position = c.o_end
		# Visual offset that keeps the hips exactly where they are now; it fades
		# to zero while the idle animation blends in (no pop at the end).
		end_offset = global_basis.inverse() * ((c.o_start as Vector3) + (c.w1 as Vector3) - (c.o_end as Vector3))
	velocity = Vector3.ZERO
	_was_on_floor = true
	_stop_hand_ik()
	_end_ledge()
	current_anim_state = null
	_set_state(State.IDLE)
	_update_anim_states(0.0)
	var settle := 0.15
	if current_anim_state:
		settle = current_anim_state.blend_time
	_set_visual_offset(end_offset)
	if settle > 0.001 and end_offset.length() > 0.001:
		_settle_tween = create_tween()
		_settle_tween.tween_method(_set_visual_offset, end_offset, Vector3.ZERO, settle)
	else:
		_set_visual_offset(Vector3.ZERO)
	climbed_up.emit()


func _drop_from_ledge() -> void:
	global_position += _ledge_normal * 0.1
	velocity = Vector3.ZERO
	_set_state(State.AIR)
	_stop_hand_ik()
	_end_ledge()
	ledge_released.emit()


func _end_ledge() -> void:
	_regrab_block = regrab_cooldown
	_climb = {}
	_kill_settle()
	_set_visual_offset(Vector3.ZERO)
	_ledge = {}
	_ledge_climbable = null
	_shimmy_dir = 0.0
	if _anim_override:
		_anim_override = false
		current_anim_state = null  # let the animation states take over again


## Warns once if there is no animation for hanging/climbing (helps setup).
func _check_ledge_animations() -> void:
	if _warned_no_hang_anim or animation_player == null:
		return
	var has_override := _ledge_climbable != null and StringName(str(_ledge_climbable.get("hang_animation"))) != &""
	if has_override:
		return
	var found := false
	if animation_states.is_empty():
		found = state_animations.has("HANG")
	else:
		for st in animation_states:
			if st and st.enabled and st.animation != &"" and st.condition in ["hang", "shimmy_left", "shimmy_right"]:
				found = true
	if not found:
		_warned_no_hang_anim = true
		push_warning("CharacterSystem '%s': no animation for hanging. Add a \"Hanging\" state with an animation in the Animation Editor (Create Default States), or set hang_animation on the CSClimbable." % name)


## Plays the climbable's own animation (hang_animation / climb_animation) if set.
func _play_ledge_override(key: String) -> void:
	if _ledge_climbable == null or animation_player == null:
		return
	var anim_name := StringName(str(_ledge_climbable.get(key)))
	if anim_name != &"" and animation_player.has_animation(anim_name):
		_anim_override = true
		animation_player.play(anim_name, 0.15)


# --- Skeleton measuring (ledge alignment / climb warping) ---------------------
# Poses are computed straight from the animation data (forward kinematics), so
# the result doesn't depend on what the AnimationPlayer is showing right now.

## Animation used for a ledge situation: "hang", "climb" or "idle".
## Returns {name, anim (Animation or null), speed, blend}.
func _ledge_anim(cond: String) -> Dictionary:
	var out := {"name": &"", "anim": null, "speed": 1.0, "blend": 0.15}
	if animation_player == null:
		return out
	var key := {"hang": "hang_animation", "climb": "climb_animation"}.get(cond, "") as String
	var anim_name: StringName = &""
	if key != "" and _ledge_climbable:
		anim_name = StringName(str(_ledge_climbable.get(key)))
	if anim_name == &"" or not animation_player.has_animation(anim_name):
		anim_name = &""
		for st in animation_states:
			if st and st.enabled and st.condition == cond and st.animation != &"" and animation_player.has_animation(st.animation):
				anim_name = st.animation
				out.speed = st.speed
				out.blend = st.blend_time
				break
	if anim_name == &"":
		var sk := cond.to_upper()
		if state_animations.has(sk) and animation_player.has_animation(state_animations[sk]):
			anim_name = StringName(str(state_animations[sk]))
	if anim_name == &"":
		anim_name = CSAnimState.guess_animation(cond, animation_player.get_animation_list())
	if anim_name != &"" and animation_player.has_animation(anim_name):
		out.name = anim_name
		out.anim = animation_player.get_animation(anim_name)
	return out


## Where the hands go on the ledge (middle point between both hands).
func _hand_target_point() -> Vector3:
	return _ledge_top + _ledge_normal * hand_offset_out + Vector3.UP * hand_offset_up


## Hanging position where the hands of the hanging pose are on the ledge.
func _aligned_hang_position(provisional: Vector3) -> Vector3:
	var skel := find_skeleton()
	if skel == null:
		return provisional
	var hb := _hand_bones(skel)
	var hang: Animation = _ledge_anim("hang").anim
	if hb.size() != 2 or hang == null:
		return provisional
	var mid := (_anim_point(skel, hang, hb[0], 0.0, provisional) + _anim_point(skel, hang, hb[1], 0.0, provisional)) * 0.5
	var d := _hand_target_point() - mid
	var n := _ledge_normal
	var corr := Vector3.UP * d.y + n * d.dot(n)  # only up/down and toward/away from the wall
	if corr.length() > 2.5:
		push_warning("CharacterSystem '%s': the hands of the hanging animation are too far from the ledge (%.2f m); using hang_offset. Check the hand sockets/bones." % [name, corr.length()])
		return provisional
	return provisional + corr


static func _norm_bone_name(bone: String) -> String:
	var s := _bone_re.sub(bone.to_lower(), "")
	var out := ""
	for ch in s:
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
	return out


func _find_bone_norm(skel: Skeleton3D, key: String) -> int:
	for i in skel.get_bone_count():
		if _norm_bone_name(skel.get_bone_name(i)) == key:
			return i
	return -1


## Hips / pelvis bone (the root of the body).
func _hips_bone(skel: Skeleton3D) -> int:
	for key in ["hips", "pelvis"]:
		var b := _find_bone_norm(skel, key)
		if b >= 0:
			return b
	for i in skel.get_bone_count():
		if skel.get_bone_parent(i) == -1:
			return i
	return -1


## [left, right] hand bones: from the hand sockets, or by name. [] if not found.
func _hand_bones(skel: Skeleton3D) -> Array:
	var out: Array = []
	for h in _hand_sockets():
		var b := skel.find_bone(str(h.get("bone_name")))
		if b >= 0:
			out.append(b)
	if out.size() == 2:
		return out
	out.clear()
	for key in ["lefthand", "righthand"]:
		var b := _find_bone_norm(skel, key)
		if b < 0:
			return []
		out.append(b)
	return out


## {normalized bone name: {"p": track, "r": track, "s": track}} of an animation.
func _anim_tracks(anim: Animation) -> Dictionary:
	var id := anim.get_instance_id()
	if _track_cache.has(id):
		return _track_cache[id]
	var map := {}
	for i in anim.get_track_count():
		var key := ""
		match anim.track_get_type(i):
			Animation.TYPE_POSITION_3D:
				key = "p"
			Animation.TYPE_ROTATION_3D:
				key = "r"
			Animation.TYPE_SCALE_3D:
				key = "s"
		if key == "" or anim.track_get_key_count(i) == 0:
			continue
		var bone := anim.track_get_path(i).get_concatenated_subnames()
		if bone == "":
			continue
		var nb := _norm_bone_name(bone)
		if not map.has(nb):
			map[nb] = {}
		(map[nb] as Dictionary)[key] = i
	_track_cache[id] = map
	return map


## Skeleton-space transform of `bone` in `anim` at `time` (rest pose where the
## animation has no track; the rest pose if anim is null).
func _anim_bone_global(skel: Skeleton3D, anim: Animation, bone: int, time: float) -> Transform3D:
	var chain: Array[int] = []
	var b := bone
	while b >= 0:
		chain.push_front(b)
		b = skel.get_bone_parent(b)
	var tracks: Dictionary = _anim_tracks(anim) if anim else {}
	# A bone used as the AnimationPlayer's root motion track doesn't move on screen.
	var rm_bone := ""
	if animation_player and not animation_player.root_motion_track.is_empty():
		rm_bone = _norm_bone_name(animation_player.root_motion_track.get_concatenated_subnames())
	var xf := Transform3D.IDENTITY
	for i in chain:
		var rest := skel.get_bone_rest(i)
		var pos := rest.origin
		var rot := rest.basis.get_rotation_quaternion()
		var scl := rest.basis.get_scale()
		var nb := _norm_bone_name(skel.get_bone_name(i))
		var t: Dictionary = tracks.get(nb, {})
		if t.has("p") and nb != rm_bone:
			pos = anim.position_track_interpolate(int(t.p), time)
		if t.has("r"):
			rot = anim.rotation_track_interpolate(int(t.r), time)
		if t.has("s"):
			scl = anim.scale_track_interpolate(int(t.s), time)
		xf = xf * Transform3D(Basis(rot) * Basis.from_scale(scl), pos)
	return xf


## World position of `bone` in `anim` at `time`, with the character at `origin`
## (current facing, no climb offset on the visual).
func _anim_point(skel: Skeleton3D, anim: Animation, bone: int, time: float, origin: Vector3) -> Vector3:
	var model := _anim_bone_global(skel, anim, bone, time).origin
	var rel := global_transform.affine_inverse() * skel.global_transform
	rel.origin -= _visual_offset
	return Transform3D(global_basis, origin) * (rel * model)


## Moves the visual (model) relative to the body: used for the climb warping.
func _set_visual_offset(off: Vector3) -> void:
	_visual_offset = off
	if visual_root and visual_root != self:
		visual_root.position = _visual_base_pos + off


func _kill_settle() -> void:
	if _settle_tween and _settle_tween.is_valid():
		_settle_tween.kill()
	_settle_tween = null


# --- Hand IK -------------------------------------------------------------------

func _hand_sockets() -> Array:
	var out: Array = []
	for socket_name in [left_hand_socket, right_hand_socket]:
		var sock := get_socket(str(socket_name))
		if sock == null:
			return []
		out.append(sock)
	return out


## Creates one SkeletonIK3D per arm (tip = hand socket bone).
func _setup_hand_ik() -> void:
	if not hand_ik_enabled or not ClassDB.class_exists("SkeletonIK3D"):
		return
	var skel := find_skeleton()
	var hands := _hand_sockets()
	if skel == null or hands.size() != 2:
		return
	for h in hands:
		var bone := str(h.get("bone_name"))
		var tip := skel.find_bone(bone)
		if tip < 0:
			continue
		var root := tip
		for i in arm_chain_length:
			var parent := skel.get_bone_parent(root)
			if parent < 0:
				break
			root = parent
		var ik: Node = ClassDB.instantiate("SkeletonIK3D")
		ik.name = "HandIK_" + String(h.name)
		ik.set("root_bone", skel.get_bone_name(root))
		ik.set("tip_bone", bone)
		skel.add_child(ik)
		var target := Node3D.new()
		target.name = "HandTarget_" + String(h.name)
		target.top_level = true
		add_child(target)
		ik.set("target_node", ik.get_path_to(target))
		_set_ik_influence(ik, 0.0)
		_ik_nodes.append(ik)
		_ik_targets.append(target)


func _set_ik_influence(ik: Node, w: float) -> void:
	if "influence" in ik:
		ik.set("influence", w)
	if "interpolation" in ik:
		ik.set("interpolation", w)


func _update_ik_targets() -> void:
	if _ik_targets.size() != 2:
		return
	var n := _ledge_normal
	var right := NTUtil.flat(facing).normalized().cross(Vector3.UP).normalized()
	var base := _hand_target_point()
	(_ik_targets[0] as Node3D).global_position = base - right * hand_spacing * 0.5
	(_ik_targets[1] as Node3D).global_position = base + right * hand_spacing * 0.5
	if n.length() > 0.01:
		for t in _ik_targets:
			(t as Node3D).global_basis = Basis.looking_at(-n, Vector3.UP)


func _start_hand_ik() -> void:
	if _ik_nodes.is_empty():
		return
	_update_ik_targets()
	for ik in _ik_nodes:
		if ik.has_method("start"):
			ik.call("start")
	_tween_ik(1.0)


func _stop_hand_ik() -> void:
	if _ik_nodes.is_empty() or _ik_weight <= 0.0:
		return
	_tween_ik(0.0)


func _tween_ik(to: float) -> void:
	if _ik_tween and _ik_tween.is_valid():
		_ik_tween.kill()
	_ik_tween = create_tween()
	_ik_tween.tween_method(_apply_ik_weight, _ik_weight, to, maxf(hand_ik_blend_time, 0.01))
	if to <= 0.0:
		_ik_tween.tween_callback(_ik_stop_all)


func _apply_ik_weight(w: float) -> void:
	_ik_weight = w
	for ik in _ik_nodes:
		_set_ik_influence(ik, w)


func _ik_stop_all() -> void:
	for ik in _ik_nodes:
		if ik.has_method("stop"):
			ik.call("stop")


# --- Ledge API (Behavior Graph / code) ----------------------------------------

func is_hanging() -> bool:
	return state == State.HANG


func climb_up() -> void:
	_climb_ledge()


func drop_ledge() -> void:
	if state == State.HANG:
		_drop_from_ledge()


## Tries to grab a ledge right now (e.g. from the graph while in the air).
func try_grab_ledge() -> void:
	if not is_on_floor() and state != State.HANG and state != State.CLIMB:
		_try_ledge_grab(facing)


func get_ledge_point() -> Vector3:
	return _ledge_top if state == State.HANG or state == State.CLIMB else Vector3.ZERO


# --- Movement API (used by the Behavior Graph) -------------------------------

## Adds movement in a world direction for the next frame (like holding a stick).
## Call it every frame to keep moving. Length is clamped to 1 together with other input.
func add_movement_input(direction: Vector3, scale: float = 1.0) -> void:
	_ext_move_next += NTUtil.flat(direction) * scale


## Adds movement from axes: x = right(+)/left(-), y = forward(+)/back(-).
func add_movement_axis(axis_x: float, axis_y: float) -> void:
	_ext_move_next += axis_to_world(Vector2(axis_x, axis_y))


## Jumps following the character rules (on floor/coyote time, not crouching).
## While hanging on a ledge, climbs up.
func request_jump() -> void:
	if state == State.HANG:
		_climb_ledge()
	elif can_jump:
		_jump_buffer = jump_buffer_time


## Graph-controlled run (stays on until set to false).
func set_running(on: bool) -> void:
	_graph_run = on


## Graph-controlled crouch (stays on until set to false).
func set_crouching(on: bool) -> void:
	_graph_crouch = on
	if crouch_is_toggle:
		_crouching = on and can_crouch
	if state == State.HANG and on:
		_drop_from_ledge()


## Launches the character (knockback, trampoline, dash...).
func launch(launch_velocity: Vector3, override_xy: bool = false, override_z: bool = true) -> void:
	if override_xy:
		velocity.x = launch_velocity.x
		velocity.z = launch_velocity.z
	else:
		velocity.x += launch_velocity.x
		velocity.z += launch_velocity.z
	velocity.y = launch_velocity.y if override_z else velocity.y + launch_velocity.y


func stop_movement() -> void:
	velocity = Vector3.ZERO
	_ext_move_next = Vector3.ZERO


## Turns the character to a direction (instant or smoothly with turn_speed).
func face_direction(direction: Vector3, instant: bool = false) -> void:
	var d := NTUtil.flat(direction)
	if d.length() < 0.01:
		return
	facing = d.normalized()
	if instant:
		_update_facing(Vector3.ZERO, 1.0)


func is_moving() -> bool:
	return Vector2(velocity.x, velocity.z).length() > 0.1


func is_running() -> bool:
	return state == State.RUN


# --- Push & pull -------------------------------------------------------------

func _wants_grab() -> bool:
	if not can_pull or not input_enabled:
		return false
	if _graph_grab:
		return true
	return use_builtin_input and InputMap.has_action(grab_action) and Input.is_action_pressed(grab_action)


func _update_push_pull(input_dir: Vector3) -> void:
	is_pushing = false
	is_pulling = false
	var moving := NTUtil.flat(input_dir).length() > 0.1
	# Grab: hold the grab action with an object right in front.
	if _wants_grab() and is_on_floor() and state != State.HANG and state != State.CLIMB:
		if grabbed_object == null or not is_instance_valid(grabbed_object):
			grabbed_object = _find_grab_target()
			_grab_facing = NTUtil.flat(facing).normalized() if grabbed_object else Vector3.ZERO
	else:
		grabbed_object = null
		_grab_facing = Vector3.ZERO
	if not is_on_floor() or not moving:
		return
	var dir := NTUtil.flat(input_dir).normalized()
	if grabbed_object:
		var toward := dir.dot(_grab_facing)
		if toward < -0.3:
			is_pulling = true
		elif toward > 0.3:
			is_pushing = true
		if grabbed_object is RigidBody3D:
			var rb := grabbed_object as RigidBody3D
			rb.sleeping = false
			rb.linear_velocity = Vector3(velocity.x, rb.linear_velocity.y, velocity.z)
		return
	if not can_push:
		return
	for i in get_slide_collision_count():
		var col := get_slide_collision(i)
		var n := col.get_normal()
		if absf(n.y) > 0.3:
			continue
		var into := -NTUtil.flat(n).normalized()
		if dir.dot(into) > 0.5:
			is_pushing = true
			var body = col.get_collider()
			if push_rigid_bodies and body is RigidBody3D:
				(body as RigidBody3D).apply_central_force(into * push_force)
			break


func _find_grab_target() -> Node3D:
	var from := global_position + Vector3.UP * 0.5
	var to := from + NTUtil.flat(facing).normalized() * (body_radius + grab_reach)
	var excl: Array[RID] = [get_rid()]
	var q := PhysicsRayQueryParameters3D.create(from, to, grab_mask, excl)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return null
	return hit.collider as Node3D


## Graph-controlled grab (like holding the grab button).
func set_grabbing(on: bool) -> void:
	_graph_grab = on


func release_grab() -> void:
	_graph_grab = false
	grabbed_object = null
	_grab_facing = Vector3.ZERO


# --- Material slots ----------------------------------------------------------

## Every material slot of the character's meshes (inside visual_root), in a
## stable order: [[MeshInstance3D, surface], ...]. Slot numbers match the
## "#" shown in the Configurator → Materials.
func get_material_slots() -> Array:
	var out: Array = []
	_collect_material_slots(visual_root if visual_root else self, out)
	return out


func _collect_material_slots(n: Node, out: Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		for i in (n as MeshInstance3D).mesh.get_surface_count():
			out.append([n, i])
	for c in n.get_children():
		_collect_material_slots(c, out)


func get_material_slot_count() -> int:
	return get_material_slots().size()


## Current material of a slot (override or original).
func get_material_slot(index: int) -> Material:
	var slots := get_material_slots()
	if index < 0 or index >= slots.size():
		return null
	var mi: MeshInstance3D = slots[index][0]
	var m := mi.get_surface_override_material(slots[index][1])
	return m if m else mi.mesh.surface_get_material(slots[index][1])


## Replaces the material of a slot (null = back to the original).
func set_material_slot(index: int, material: Material) -> void:
	var slots := get_material_slots()
	if index < 0 or index >= slots.size():
		push_warning("CharacterSystem: material slot %d does not exist." % index)
		return
	(slots[index][0] as MeshInstance3D).set_surface_override_material(slots[index][1], material)


## Tints a slot (makes the material unique to this character first).
func set_material_slot_color(index: int, color: Color) -> void:
	var slots := get_material_slots()
	if index < 0 or index >= slots.size():
		return
	var mi: MeshInstance3D = slots[index][0]
	var surf: int = slots[index][1]
	var m := mi.get_surface_override_material(surf)
	if m == null:
		var orig := mi.mesh.surface_get_material(surf)
		m = (orig.duplicate() if orig else StandardMaterial3D.new()) as Material
		mi.set_surface_override_material(surf, m)
	if m is BaseMaterial3D:
		(m as BaseMaterial3D).albedo_color = color


# --- Life / death ------------------------------------------------------------

func _kill(reason: StringName) -> void:
	var g = NTUtil.game(self)
	if g:
		g.kill_player(reason)
	else:
		die()


## Call this (or NTGame.kill_player) to kill the player.
func die() -> void:
	if state == State.DEAD:
		return
	release_grab()
	_stop_hand_ik()
	_end_ledge()
	_set_state(State.DEAD)
	died.emit()


func respawn_at(t: Transform3D) -> void:
	release_grab()
	_stop_hand_ik()
	_end_ledge()
	global_transform = t
	velocity = Vector3.ZERO
	_hide_sources.clear()
	is_hidden = false
	_crouching = false
	_last_fall_speed = 0.0
	_apply_crouch_shape()
	_set_state(State.IDLE)
	respawned.emit()


# --- Animation states --------------------------------------------------------

## Turns on a state with the "Manual" condition (e.g. "Pull Object", "Wave").
func play_anim_state(state_name: String) -> void:
	_manual_anim_states[state_name] = true


## Turns off a "Manual" state.
func stop_anim_state(state_name: String) -> void:
	_manual_anim_states.erase(state_name)


func get_anim_state_name() -> String:
	return current_anim_state.state_name if current_anim_state else ""


func _update_anim_states(delta: float) -> void:
	_land_timer = max(_land_timer - delta, 0.0)
	if _anim_override and (state == State.HANG or state == State.CLIMB):
		return
	if animation_states.is_empty() or animation_player == null:
		return
	var best: CSAnimState = null
	for st in animation_states:
		if st and st.enabled and st.animation != &"" and _anim_condition(st):
			best = st
			break
	var on_ledge := state == State.HANG or state == State.CLIMB
	if best == null and on_ledge:
		_play_ledge_fallback()
		return
	if best == null or best == current_anim_state:
		return
	# Hanging/Climbing always interrupt "play to end" animations (jump, landing...).
	if not on_ledge and current_anim_state and current_anim_state.play_to_end and animation_player.is_playing() \
			and animation_player.current_animation == current_anim_state.animation \
			and animation_states.find(best) > animation_states.find(current_anim_state):
		return  # wait until it ends (unless the new one is higher in the list)
	_enter_anim_state(best)


## No Hanging/Climbing state configured: play an animation whose name looks right.
var _fallback_anim: StringName = &""


func _play_ledge_fallback() -> void:
	var cond := "hang" if state == State.HANG else "climb"
	var anim := CSAnimState.guess_animation(cond, animation_player.get_animation_list())
	if anim == &"" or (anim == _fallback_anim and animation_player.current_animation == String(anim)):
		return
	_fallback_anim = anim
	current_anim_state = null
	var a := animation_player.get_animation(anim)
	if a:
		a.loop_mode = Animation.LOOP_LINEAR if cond == "hang" else Animation.LOOP_NONE
	animation_player.play(anim, 0.15)


func _enter_anim_state(st: CSAnimState) -> void:
	var old := current_anim_state.state_name if current_anim_state else ""
	current_anim_state = st
	if animation_player.has_animation(st.animation):
		var anim := animation_player.get_animation(st.animation)
		if anim:
			anim.loop_mode = Animation.LOOP_LINEAR if st.loop else Animation.LOOP_NONE
		animation_player.play(st.animation, st.blend_time, st.speed)
	anim_state_changed.emit(old, st.state_name)


func _anim_condition(st: CSAnimState) -> bool:
	var hspeed := Vector2(velocity.x, velocity.z).length()
	match st.condition:
		"always":
			return true
		"idle":
			return state == State.IDLE
		"walk":
			return state == State.WALK
		"run":
			return state == State.RUN
		"depth":
			return (state == State.WALK or state == State.RUN) and _moving_depth
		"turn":
			return _turning and is_on_floor() and state != State.CROUCH
		"crouch_idle":
			return state == State.CROUCH and hspeed < 0.15
		"crouch_walk":
			return state == State.CROUCH and hspeed >= 0.15
		"jump_up":
			return state == State.AIR and velocity.y > 0.0
		"fall":
			return state == State.AIR and velocity.y <= 0.0
		"land":
			return _land_timer > 0.0 and is_on_floor()
		"hang":
			return state == State.HANG
		"shimmy_left":
			return state == State.HANG and _shimmy_dir < 0.0
		"shimmy_right":
			return state == State.HANG and _shimmy_dir > 0.0
		"climb":
			return state == State.CLIMB
		"hidden":
			return is_hidden
		"push":
			return is_pushing
		"pull":
			return is_pulling
		"grab":
			return grabbed_object != null and not is_pushing and not is_pulling
		"dead":
			return state == State.DEAD
		"manual":
			return _manual_anim_states.has(st.state_name)
		"variable":
			var r := _get_behavior_runner()
			var on := r != null and bool(r.call("get_var", st.variable_name, false))
			return on != st.invert_variable
	return false


var _behavior_runner_cache: Node


## The Behavior node (NTBehaviorRunner) of this character, used by animation logic.
func _get_behavior_runner() -> Node:
	if _behavior_runner_cache and is_instance_valid(_behavior_runner_cache):
		return _behavior_runner_cache
	for c in get_children():
		if c.has_method("get_var") and c.has_method("send_event"):
			_behavior_runner_cache = c
			return c
	return null


func _on_anim_finished(anim_name: StringName) -> void:
	# Manual "play to end" states turn themselves off when finished.
	if current_anim_state and current_anim_state.condition == "manual" and current_anim_state.play_to_end \
			and anim_name == current_anim_state.animation:
		_manual_anim_states.erase(current_anim_state.state_name)


# --- Sockets (objects attached to bones) -------------------------------------

## Node that holds the sockets (BoneAttachment3D).
const SOCKETS_NODE := "Sockets"


func get_socket(socket_name: String) -> Node3D:
	return get_node_or_null(NodePath(SOCKETS_NODE + "/" + socket_name)) as Node3D


func get_socket_names() -> PackedStringArray:
	var out := PackedStringArray()
	var c := get_node_or_null(NodePath(SOCKETS_NODE))
	if c:
		for s in c.get_children():
			out.append(s.name)
	return out


## Attaches an object (Node3D or PackedScene) to the socket. Returns the attached node.
func attach_to_socket(socket_name: String, what: Variant, replace := true) -> Node3D:
	var sock := get_socket(socket_name)
	if sock == null:
		push_warning("CharacterSystem: socket '%s' does not exist." % socket_name)
		return null
	if replace:
		for c in sock.get_children():
			c.queue_free()
	var node: Node3D = null
	if what is PackedScene:
		node = (what as PackedScene).instantiate() as Node3D
	elif what is Node3D:
		node = what
	if node == null:
		return null
	if node.get_parent():
		node.reparent(sock, false)
	else:
		sock.add_child(node)
	return node


## Removes (and frees) whatever is in the socket.
func detach_from_socket(socket_name: String) -> void:
	var sock := get_socket(socket_name)
	if sock:
		for c in sock.get_children():
			c.queue_free()


func find_skeleton() -> Skeleton3D:
	var root: Node = visual_root if visual_root else self
	return _find_skeleton_in(root)


func _find_skeleton_in(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var r := _find_skeleton_in(c)
		if r:
			return r
	return null


## Reconnects the sockets to the skeleton (e.g. after swapping the model).
func _fix_sockets() -> void:
	var c := get_node_or_null(NodePath(SOCKETS_NODE))
	if c == null:
		return
	var skel := find_skeleton()
	if skel == null:
		return
	for s in c.get_children():
		if s is BoneAttachment3D:
			var ba := s as BoneAttachment3D
			ba.use_external_skeleton = true
			if ba.get_node_or_null(ba.external_skeleton) != skel:
				ba.external_skeleton = ba.get_path_to(skel)
				var bone := ba.bone_name
				ba.bone_name = bone


# --- Sounds ------------------------------------------------------------------

func _on_footstep_sound(_running: bool) -> void:
	_play_sound(&"footstep")


func _on_landed_sound(fall_speed: float) -> void:
	if fall_speed > 3.0:
		_play_sound(&"land")


func _play_sound(kind: StringName) -> void:
	var stream: AudioStream = get(String(kind) + "_sound")
	if stream == null:
		return
	if not _sound_players.has(kind):
		var p := AudioStreamPlayer3D.new()
		p.name = "Som_" + String(kind)
		add_child(p)
		_sound_players[kind] = p
	var player: AudioStreamPlayer3D = _sound_players[kind]
	player.stream = stream
	player.volume_db = sound_volume_db
	player.pitch_scale = 1.0 + randf_range(-sound_pitch_variation, sound_pitch_variation)
	player.play()


# --- Util --------------------------------------------------------------------

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var exclude: Array[RID] = [get_rid()]
	var q := PhysicsRayQueryParameters3D.create(from, to, ledge_mask, exclude)
	return get_world_3d().direct_space_state.intersect_ray(q)

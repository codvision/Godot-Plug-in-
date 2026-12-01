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

@export_group("Ledges")
@export var ledge_grab_enabled := true
@export var body_radius := 0.3
@export var ledge_max_height := 1.5
@export var ledge_min_height := 0.6
@export var ledge_reach := 0.45
@export var hang_offset := 1.05
@export var climb_time := 0.45
@export_flags_3d_physics var ledge_mask := 1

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
var _last_fall_speed := 0.0
var _sound_players := {}
var current_anim_state: CSAnimState
var _manual_anim_states := {}
var _land_timer := 0.0
var _turning := false
var _moving_depth := false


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
	_fix_sockets()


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
			return
		State.HANG:
			_process_hang()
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

	if not is_on_floor() and input_dir.dot(facing) > 0.3:
		_try_ledge_grab()

	_update_state(input_dir)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or not use_builtin_input or state == State.DEAD:
		return
	if event.is_action_pressed("nt_jump"):
		_jump_buffer = jump_buffer_time
		if state == State.HANG:
			_climb_ledge()
	if can_crouch and crouch_is_toggle and event.is_action_pressed("nt_crouch"):
		_crouching = not _crouching
	if state == State.HANG and event.is_action_pressed("nt_crouch"):
		_drop_from_ledge()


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

func _try_ledge_grab() -> void:
	if not ledge_grab_enabled or velocity.y > 1.5:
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
	_ledge_top = top.position
	_ledge_normal = wall_normal
	var hang_pos: Vector3 = wall.position + wall_normal * (body_radius + 0.02)
	hang_pos.y = max(_ledge_top.y - hang_offset, floor_y + 0.02)
	global_position = hang_pos
	velocity = Vector3.ZERO
	facing = -NTUtil.flat(wall_normal).normalized()
	_set_state(State.HANG)


func _process_hang() -> void:
	if not input_enabled:
		return
	var input_dir := _get_input_direction()
	if input_dir.dot(facing) > 0.6 and _wants_run():
		_climb_ledge()


func _climb_ledge() -> void:
	if state != State.HANG:
		return
	_set_state(State.CLIMB)
	var up_pos := global_position
	up_pos.y = _ledge_top.y + 0.05
	var final_pos := _ledge_top + facing * (body_radius + 0.1) + Vector3.UP * 0.05
	var tw := create_tween()
	tw.tween_property(self, "global_position", up_pos, climb_time * 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(self, "global_position", final_pos, climb_time * 0.4).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_finish_climb)


func _finish_climb() -> void:
	if state == State.CLIMB:
		_set_state(State.IDLE)


func _drop_from_ledge() -> void:
	global_position += _ledge_normal * 0.1
	velocity = Vector3.ZERO
	_set_state(State.AIR)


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
	_set_state(State.DEAD)
	died.emit()


func respawn_at(t: Transform3D) -> void:
	release_grab()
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
	if animation_states.is_empty() or animation_player == null:
		return
	var best: CSAnimState = null
	for st in animation_states:
		if st and st.enabled and st.animation != &"" and _anim_condition(st):
			best = st
			break
	if best == null or best == current_anim_state:
		return
	if current_anim_state and current_anim_state.play_to_end and animation_player.is_playing() \
			and animation_player.current_animation == current_anim_state.animation \
			and animation_states.find(best) > animation_states.find(current_anim_state):
		return  # wait until it ends (unless the new one is higher in the list)
	_enter_anim_state(best)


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

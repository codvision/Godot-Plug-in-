class_name CSCamera
extends Camera3D
## Character System camera. Follows the character with smooth lag, looks ahead
## of the movement, ignores jumps (no bobbing on every jump), has a dead zone,
## avoids walls, reacts to the character (crouching, hidden, running), can focus
## on points of interest and has a camera shake that can be disabled.
## Framing can be changed during the game with set_framing()
## (or the "Set Camera Framing" node of the Behavior Graph).

## Turns camera shake on/off for ALL cameras (e.g. an accessibility option).
## Initial value: Project Settings → nightmare_toolkit/camera/shake_enabled.
static var shake_globally_enabled := true
static var _settings_loaded := false

@export var target: Node3D
@export var auto_find_player := true
## Updates with physics (recommended for CharacterBody3D characters).
@export var update_in_physics := true

@export_group("Default Framing")
@export var offset := Vector3(0.0, 2.2, 7.0)
@export var look_offset := Vector3(0.0, 0.8, 0.0)
@export var default_fov := 45.0

@export_group("Smoothing")
@export var follow_smoothing := 3.5
@export var vertical_smoothing := 2.0
@export var rotation_smoothing := 4.0
@export var settings_blend_speed := 1.5
@export var look_ahead := 1.2
@export var look_ahead_smoothing := 1.5

@export_group("Jumps and Dead Zone")
## Off: the camera doesn't go up/down on every jump, only when the ground height changes.
@export var follow_jumps := false
## If the character rises more than this above the last ground (climbing), the camera follows.
@export var jump_follow_threshold := 1.8
## Area in the middle of the screen where the character moves without moving the camera.
@export var dead_zone_enabled := false
@export var dead_zone_size := Vector2(1.0, 0.6)

@export_group("React to Character")
@export var react_to_character := true
## Distance multiplier while crouching (smaller = closer, more tense).
@export_range(0.3, 2.0) var crouch_distance := 0.85
## Distance multiplier while hidden.
@export_range(0.3, 2.0) var hidden_distance := 0.75
## Extra field of view degrees while running (sense of speed).
@export_range(0.0, 30.0) var run_fov_boost := 4.0
@export var reaction_speed := 2.0

@export_group("Avoid Walls")
## Off by default: invisible walls in front of the screen (common in side-view
## games) would make the camera stick to them. Enable in freer camera levels.
@export var avoid_obstacles := false
@export_flags_3d_physics var obstacle_mask := 1
@export var obstacle_margin := 0.25

@export_group("Bounds")
@export var use_bounds := false
@export var bounds_min := Vector3(-1000, -1000, -1000)
@export var bounds_max := Vector3(1000, 1000, 1000)

@export_group("Handheld Sway")
@export var sway_amount := 0.25
@export var sway_speed := 0.35

@export_group("Camera Shake")
## Turn off so this camera never shakes.
@export var shake_enabled := true
## Multiplies the strength of every shake received.
@export_range(0.0, 3.0) var shake_intensity := 1.0
@export var shake_max_offset := 0.25
@export var shake_max_roll := 4.0
@export var shake_decay := 1.6

@export_group("Focus")
@export var focus_blend_speed := 2.0

var _framing: Dictionary = {}  # temporary framing (set_framing)
var _cur_offset := Vector3.ZERO
var _cur_look := Vector3.ZERO
var _cur_fov := 45.0
var _ahead := Vector3.ZERO
var _trauma := 0.0
var _time := 0.0
var _noise := FastNoiseLite.new()
var _base_transform := Transform3D.IDENTITY
var _ground_y := 0.0
var _has_ground := false
var _dz_center := Vector3.ZERO
var _dz_init := false
var _dist_mult := 1.0
var _fov_extra := 0.0
var _arm_len := -1.0
var _focus_target: Variant = null
var _focus_weight := 0.0
var _focus_goal := 0.0
var _focus_time_left := -1.0


func _ready() -> void:
	add_to_group(NTUtil.GROUP_CAMERA)
	if not _settings_loaded:
		shake_globally_enabled = NTUtil.setting("camera/shake_enabled", true)
		_settings_loaded = true
	_noise.frequency = 1.0
	_cur_offset = offset
	_cur_look = look_offset
	_cur_fov = default_fov
	fov = default_fov
	make_current()
	if target == null and auto_find_player:
		await get_tree().process_frame
		target = NTUtil.player(self)
	snap_to_target()


# --- API ---------------------------------------------------------------------

## Puts the camera at its final position right away (no smoothing). Use after teleports.
func snap_to_target() -> void:
	if target == null:
		return
	_has_ground = false
	_dz_init = false
	_arm_len = -1.0
	var anchor := _anchor_position()
	var pos := _desired_position(anchor)
	var look := _look_point(anchor)
	_base_transform = _look_transform(pos, look, Basis.IDENTITY)
	global_transform = _base_transform


## Adds shake trauma (0..1). Ignored if camera shake is disabled.
func shake(amount: float = 0.5) -> void:
	if not is_shake_active() or amount <= 0.0:
		return
	_trauma = clamp(_trauma + amount * shake_intensity, 0.0, 1.0)


func stop_shake() -> void:
	_trauma = 0.0


func is_shake_active() -> bool:
	return shake_enabled and shake_globally_enabled and shake_intensity > 0.0


## Turns camera shake on/off for all cameras at once.
static func set_shake_globally(on: bool) -> void:
	shake_globally_enabled = on
	_settings_loaded = true


## Makes the camera look at a node or point (e.g. revealing an enemy).
## duration <= 0: stays focused until release_focus() is called.
func focus_on(what: Variant, duration: float = 0.0, strength: float = 1.0) -> void:
	if not (what is Node3D or what is Vector3):
		return
	_focus_target = what
	_focus_goal = clamp(strength, 0.0, 1.0)
	_focus_time_left = duration if duration > 0.0 else -1.0


func release_focus() -> void:
	_focus_goal = 0.0
	_focus_time_left = -1.0


## Changes the framing with a smooth blend (e.g. tight corridor, big room).
## new_fov <= 0 keeps the default field of view.
func set_framing(new_offset: Vector3, new_look_offset: Vector3, new_fov: float = 0.0, blend_speed: float = 1.5) -> void:
	_framing = {
		"offset": new_offset,
		"look": new_look_offset,
		"fov": new_fov if new_fov > 0.0 else default_fov,
		"speed": blend_speed,
	}


## Returns to the default framing (offset / look_offset / default_fov).
func reset_framing(blend_speed: float = 1.5) -> void:
	_framing = {}
	settings_blend_speed = blend_speed


# --- Update ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if update_in_physics:
		_update(delta)


func _process(delta: float) -> void:
	if not update_in_physics:
		_update(delta)


func _update(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	_time += delta
	_blend_settings(delta)
	_update_reactions(delta)
	_update_focus(delta)

	var vel := _target_velocity()
	_ahead = _ahead.lerp(vel.limit_length(1.0) * look_ahead, _damp(look_ahead_smoothing, delta))

	var anchor := _anchor_position()
	var desired := _desired_position(anchor)
	var pos := _base_transform.origin
	var kh := _damp(follow_smoothing, delta)
	var kv := _damp(vertical_smoothing, delta)
	pos = Vector3(lerpf(pos.x, desired.x, kh), lerpf(pos.y, desired.y, kv), lerpf(pos.z, desired.z, kh))

	var look := _look_point(anchor)
	var final_pos := _avoid(look, pos, delta)
	var goal := _look_transform(final_pos, look, _base_transform.basis)
	var b := _base_transform.basis.orthonormalized().slerp(goal.basis, _damp(rotation_smoothing, delta))
	_base_transform = Transform3D(b, pos)

	var t := Transform3D(b, final_pos)
	if sway_amount > 0.0:
		var sx := _noise.get_noise_2d(_time * sway_speed * 10.0, 0.0)
		var sy := _noise.get_noise_2d(0.0, _time * sway_speed * 10.0)
		t.basis = t.basis * Basis.from_euler(Vector3(deg_to_rad(sy * sway_amount * 2.0), deg_to_rad(sx * sway_amount * 2.0), 0.0))
	if _trauma > 0.0:
		if not is_shake_active():
			_trauma = 0.0
		else:
			var s := _trauma * _trauma
			var n := _time * 25.0
			t.origin += t.basis * Vector3(_noise.get_noise_2d(n, 10.0), _noise.get_noise_2d(n, 20.0), 0.0) * shake_max_offset * s
			t.basis = t.basis * Basis(Vector3.FORWARD, deg_to_rad(_noise.get_noise_2d(n, 30.0) * shake_max_roll * s))
			_trauma = max(_trauma - shake_decay * delta, 0.0)
	global_transform = t
	fov = _cur_fov + _fov_extra


## Frame-rate independent smoothing.
func _damp(speed: float, delta: float) -> float:
	return 1.0 - exp(-max(speed, 0.0) * delta)


func _target_velocity() -> Vector3:
	if target is CharacterBody3D:
		return NTUtil.flat((target as CharacterBody3D).velocity)
	if target is RigidBody3D:
		return NTUtil.flat((target as RigidBody3D).linear_velocity)
	return Vector3.ZERO


## Point the camera follows: ignores jumps and respects the dead zone.
func _anchor_position() -> Vector3:
	var p := target.global_position
	if not follow_jumps and target is CharacterBody3D:
		var cb := target as CharacterBody3D
		if cb.is_on_floor() or not _has_ground:
			_ground_y = p.y
			_has_ground = true
		elif p.y < _ground_y:
			_ground_y = p.y
		elif p.y > _ground_y + jump_follow_threshold:
			_ground_y = p.y - jump_follow_threshold
		p.y = _ground_y
	if dead_zone_enabled:
		if not _dz_init:
			_dz_center = p
			_dz_init = true
		var half := Vector3(dead_zone_size.x, dead_zone_size.y, dead_zone_size.x) * 0.5
		for i in 3:
			var d: float = p[i] - _dz_center[i]
			if absf(d) > half[i]:
				_dz_center[i] = p[i] - signf(d) * half[i]
		p = _dz_center
	return p


func _desired_position(anchor: Vector3) -> Vector3:
	var p := anchor + _cur_offset * _dist_mult + _ahead
	if use_bounds:
		p = p.clamp(bounds_min, bounds_max)
	return p


func _look_point(anchor: Vector3) -> Vector3:
	var look := anchor + _cur_look + _ahead * 0.5
	if _focus_weight > 0.001:
		var fp = _focus_point()
		if fp != null:
			look = look.lerp(fp, _focus_weight)
	return look


func _focus_point() -> Variant:
	if _focus_target is Node3D:
		var n := _focus_target as Node3D
		return n.global_position if is_instance_valid(n) and n.is_inside_tree() else null
	if _focus_target is Vector3:
		return _focus_target
	return null


func _update_focus(delta: float) -> void:
	if _focus_time_left > 0.0:
		_focus_time_left -= delta
		if _focus_time_left <= 0.0:
			release_focus()
	_focus_weight = move_toward(_focus_weight, _focus_goal, focus_blend_speed * delta)
	if _focus_weight <= 0.0 and _focus_goal <= 0.0:
		_focus_target = null


func _update_reactions(delta: float) -> void:
	var want_dist := 1.0
	var want_fov := 0.0
	if react_to_character and target:
		if bool(target.get("is_hidden")):
			want_dist = hidden_distance
		elif target.has_method("is_crouching") and bool(target.call("is_crouching")):
			want_dist = crouch_distance
		var st = target.get("state")
		if st != null and int(st) == CharacterSystem.State.RUN:
			want_fov = run_fov_boost
	var k := _damp(reaction_speed, delta)
	_dist_mult = lerpf(_dist_mult, want_dist, k)
	_fov_extra = lerpf(_fov_extra, want_fov, k)


## If there's a wall between the character and the camera, moves the camera closer.
func _avoid(look: Vector3, pos: Vector3, delta: float) -> Vector3:
	var to_cam := pos - look
	var full := to_cam.length()
	if not avoid_obstacles or full < 0.01:
		_arm_len = full
		return pos
	var dir := to_cam / full
	var allowed := full
	var exclude: Array[RID] = []
	if target is CollisionObject3D:
		exclude.append((target as CollisionObject3D).get_rid())
	var q := PhysicsRayQueryParameters3D.create(look, pos + dir * obstacle_margin, obstacle_mask, exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		allowed = max(look.distance_to(hit.position) - obstacle_margin, 0.3)
	if _arm_len < 0.0 or allowed < _arm_len:
		_arm_len = allowed
	else:
		_arm_len = lerpf(_arm_len, allowed, _damp(4.0, delta))
	return look + dir * _arm_len


func _look_transform(pos: Vector3, look: Vector3, fallback: Basis) -> Transform3D:
	if pos.distance_to(look) < 0.01:
		return Transform3D(fallback, pos)
	var up := Vector3.UP
	if absf((look - pos).normalized().dot(up)) > 0.99:
		up = Vector3.FORWARD
	return Transform3D(Basis.IDENTITY, pos).looking_at(look, up)


func _blend_settings(delta: float) -> void:
	var want_offset := offset
	var want_look := look_offset
	var want_fov := default_fov
	var speed := settings_blend_speed
	if not _framing.is_empty():
		want_offset = _framing.offset
		want_look = _framing.look
		want_fov = _framing.fov
		speed = _framing.speed
	var k := _damp(speed, delta)
	_cur_offset = _cur_offset.lerp(want_offset, k)
	_cur_look = _cur_look.lerp(want_look, k)
	_cur_fov = lerpf(_cur_fov, want_fov, k)

class_name NTPlayer
extends CharacterBody3D
## Controlador de personagem pequeno para plataforma/terror 3D com câmera lateral.
## Andar, correr, agachar (silencioso), pular com coyote time e jump buffer,
## agarrar bordas e subir, empurrar/carregar objetos (NTGrabbable),
## interagir (NTInteractable), se esconder (NTHidingSpot) e emitir ruído.

signal state_changed(old_state: int, new_state: int)
signal footstep(running: bool)
signal jumped
signal landed(fall_speed: float)
signal hidden_changed(is_hidden: bool)
signal interaction_target_changed(target: Node)
signal died
signal respawned

enum State { IDLE, WALK, RUN, CROUCH, AIR, HANG, CLIMB, GRAB, DEAD }

@export_group("Habilidades")
@export var can_run := true
@export var can_jump := true
@export var can_crouch := true
## Pegar/empurrar objetos (NTGrabbable).
@export var can_grab_objects := true
## Usar alavancas, portas etc. (NTInteractable).
@export var can_use_objects := true
## Passos e quedas fazem barulho que os inimigos ouvem.
@export var makes_noise := true

@export_group("Movimento")
@export var walk_speed := 2.2
@export var run_speed := 4.2
@export var crouch_speed := 1.1
@export var acceleration := 14.0
@export var deceleration := 18.0
@export_range(0.0, 1.0) var air_control := 0.45
@export var turn_speed := 12.0
## Permite andar em profundidade (para dentro/fora da tela).
@export var allow_depth_movement := true
@export_range(0.0, 1.0) var depth_speed_scale := 0.85

@export_group("Direção do input")
## Se true, o input segue a câmera atual. Se false, usa os eixos abaixo
## (recomendado para câmera lateral com zonas de câmera que mudam de ângulo).
@export var camera_relative := false
@export var world_right := Vector3.RIGHT
@export var world_forward := Vector3.FORWARD

@export_group("Pulo")
@export var jump_velocity := 4.6
@export var gravity_multiplier := 1.0
@export var fall_gravity_multiplier := 1.6
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.12
## Velocidade de queda a partir da qual o jogador morre ao aterrissar (0 = desliga).
@export var lethal_fall_speed := 0.0

@export_group("Agachar")
@export_range(0.2, 1.0) var crouch_height_scale := 0.6
@export var crouch_is_toggle := false

@export_group("Bordas")
@export var ledge_grab_enabled := true
@export var body_radius := 0.3
@export var ledge_max_height := 1.5
@export var ledge_min_height := 0.6
@export var ledge_reach := 0.45
@export var hang_offset := 1.05
@export var climb_time := 0.45
@export_flags_3d_physics var ledge_mask := 1

@export_group("Interação")
@export var interact_radius := 0.9
@export_flags_3d_physics var interact_mask := 0xFFFFFFFF
## Ponto onde objetos carregados ficam. Se vazio, usa um ponto à frente.
@export var hold_point: Node3D

@export_group("Ruído")
@export var walk_noise_radius := 3.0
@export var run_noise_radius := 8.0
@export var crouch_noise_radius := 0.0
@export var land_noise_radius := 6.0
@export var walk_step_interval := 0.45
@export var run_step_interval := 0.3
@export var crouch_step_interval := 0.6

@export_group("Referências")
## Nó visual que gira para a direção do movimento. Se vazio, gira o próprio corpo.
@export var visual_root: Node3D
@export var collision_shape: CollisionShape3D
@export var animation_player: AnimationPlayer
## Estado -> nome da animação. Ex.: {"IDLE": "idle", "RUN": "run"}
@export var state_animations: Dictionary = {}
## Faz as animações de estados contínuos (parado, andando, correndo...) repetirem
## em loop, mesmo que o modelo importado não esteja marcado com loop.
@export var force_loop_animations := true
@export var input_enabled := true

var state: int = State.IDLE
var is_hidden := false
var facing := Vector3.RIGHT
var interaction_target: Node
var held_object: NTGrabbable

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
var _grab_offset := Vector3.ZERO
var _interact_scan := 0.0
var _was_on_floor := true
var _last_fall_speed := 0.0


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


func _physics_process(delta: float) -> void:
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

	# Pulo
	if can_jump and _jump_buffer > 0.0 and _coyote > 0.0 and not _crouching and _can_jump():
		velocity.y = jump_velocity
		_jump_buffer = 0.0
		_coyote = 0.0
		jumped.emit()

	_apply_gravity(delta)

	# Velocidade horizontal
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
	_process_grab(delta)
	_update_facing(input_dir, delta)
	_process_footsteps(delta, input_dir)
	_scan_interactables(delta)

	if not is_on_floor() and input_dir.dot(facing) > 0.3:
		_try_ledge_grab()

	_update_state(input_dir)


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or state == State.DEAD:
		return
	if event.is_action_pressed("nt_jump"):
		_jump_buffer = jump_buffer_time
		if state == State.HANG:
			_climb_ledge()
	if event.is_action_pressed("nt_interact"):
		_on_interact_pressed()
	if event.is_action_released("nt_interact"):
		release_object()
	if can_crouch and crouch_is_toggle and event.is_action_pressed("nt_crouch"):
		_crouching = not _crouching
	if state == State.HANG and event.is_action_pressed("nt_crouch"):
		_drop_from_ledge()


# --- Input / movimento -------------------------------------------------------

func _get_input_direction() -> Vector3:
	if not input_enabled:
		return Vector3.ZERO
	var v := Input.get_vector("nt_move_left", "nt_move_right", "nt_move_forward", "nt_move_back")
	if not allow_depth_movement:
		v.y = 0.0
	var right := NTUtil.flat(world_right).normalized()
	var fwd := NTUtil.flat(world_forward).normalized()
	if camera_relative:
		var cam := get_viewport().get_camera_3d()
		if cam:
			right = NTUtil.flat(cam.global_basis.x).normalized()
			fwd = NTUtil.flat(-cam.global_basis.z).normalized()
	var dir := right * v.x + fwd * (-v.y * depth_speed_scale)
	return dir.limit_length(1.0)


func _current_speed() -> float:
	var s := walk_speed
	if _crouching:
		s = crouch_speed
	elif can_run and Input.is_action_pressed("nt_run") and input_enabled:
		s = run_speed
	if held_object:
		s *= held_object.speed_scale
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


func _can_jump() -> bool:
	return held_object == null or held_object.mode == NTGrabbable.Mode.CARRY


func _update_facing(input_dir: Vector3, delta: float) -> void:
	if held_object and held_object.mode == NTGrabbable.Mode.DRAG:
		return  # empurrando/puxando: mantém a frente no objeto
	if input_dir.length() > 0.1:
		facing = facing.slerp(input_dir.normalized(), clamp(turn_speed * delta, 0.0, 1.0)).normalized()
	var node: Node3D = visual_root if visual_root else self
	if facing.length() > 0.01:
		var target_basis := Basis.looking_at(facing, Vector3.UP)
		var keep_scale := node.global_basis.get_scale()
		var rot := node.global_basis.orthonormalized().slerp(target_basis, clamp(turn_speed * delta, 0.0, 1.0))
		node.global_basis = rot * Basis.from_scale(keep_scale)


func _process_landing() -> void:
	var on_floor := is_on_floor()
	if on_floor and not _was_on_floor:
		landed.emit(_last_fall_speed)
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
	if held_object:
		s = State.GRAB
	elif not is_on_floor():
		s = State.AIR
	elif _crouching:
		s = State.CROUCH
	elif input_dir.length() > 0.1:
		s = State.RUN if can_run and Input.is_action_pressed("nt_run") else State.WALK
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
	if animation_player == null:
		return
	var key: String = State.keys()[state]
	if state_animations.has(key) and animation_player.has_animation(state_animations[key]):
		var anim_name: StringName = state_animations[key]
		if force_loop_animations and state in [State.IDLE, State.WALK, State.RUN, State.CROUCH, State.AIR, State.HANG, State.GRAB]:
			var anim := animation_player.get_animation(anim_name)
			if anim and anim.loop_mode == Animation.LOOP_NONE:
				anim.loop_mode = Animation.LOOP_LINEAR
		animation_player.play(anim_name, 0.15)


# --- Agachar -----------------------------------------------------------------

func _update_crouch() -> void:
	if not crouch_is_toggle:
		var want: bool = can_crouch and input_enabled and Input.is_action_pressed("nt_crouch")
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


# --- Esconder ----------------------------------------------------------------

## Chamado pelos NTHidingSpot.
func set_hide_source(source: Object, active: bool) -> void:
	if active:
		_hide_sources[source] = true
	else:
		_hide_sources.erase(source)
	var h := not _hide_sources.is_empty()
	if h != is_hidden:
		is_hidden = h
		hidden_changed.emit(h)


# --- Bordas ------------------------------------------------------------------

func _try_ledge_grab() -> void:
	if not ledge_grab_enabled or held_object or velocity.y > 1.5:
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
		return  # parede continua acima: não é borda
	var probe: Vector3 = wall.position - wall_normal * 0.15
	probe.y = head.y
	var top := _ray(probe, Vector3(probe.x, global_position.y + ledge_min_height * 0.5, probe.z))
	if top.is_empty() or (top.normal as Vector3).dot(Vector3.UP) < 0.7:
		return
	# Bordas baixas (caixas, degraus) não são agarradas: o jogador simplesmente pula em cima.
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
	if input_dir.dot(facing) > 0.6 and Input.is_action_pressed("nt_run"):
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


# --- Interação / agarrar -----------------------------------------------------

func _scan_interactables(delta: float) -> void:
	_interact_scan -= delta
	if _interact_scan > 0.0:
		return
	_interact_scan = 0.1
	var best := _find_interaction_target()
	if best != interaction_target:
		interaction_target = best
		interaction_target_changed.emit(best)


func _find_interaction_target() -> Node:
	var shape := SphereShape3D.new()
	shape.radius = interact_radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * 0.5 + facing * interact_radius * 0.5)
	q.collide_with_areas = true
	q.collision_mask = interact_mask
	var excl: Array[RID] = [get_rid()]
	q.exclude = excl
	var best: Node = null
	var best_d := INF
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 16):
		var c: Node = hit.collider
		var ok := false
		if c is NTInteractable:
			ok = can_use_objects and (c as NTInteractable).can_interact(self)
		elif c is NTGrabbable:
			ok = can_grab_objects and (c as NTGrabbable).enabled
		if not ok:
			continue
		var d := global_position.distance_squared_to((c as Node3D).global_position)
		if d < best_d:
			best_d = d
			best = c
	return best


func _on_interact_pressed() -> void:
	if state in [State.HANG, State.CLIMB]:
		return
	var t := _find_interaction_target()
	if t is NTInteractable:
		(t as NTInteractable).interact(self)
	elif t is NTGrabbable:
		grab_object(t as NTGrabbable)


func grab_object(obj: NTGrabbable) -> void:
	if held_object:
		release_object()
	held_object = obj
	_grab_offset = obj.global_position - global_position
	if obj.mode == NTGrabbable.Mode.DRAG:
		facing = NTUtil.flat(_grab_offset).normalized()
	obj.on_grabbed(self)


func release_object() -> void:
	if held_object == null:
		return
	var obj := held_object
	held_object = null
	obj.on_released(self)


func get_hold_position() -> Vector3:
	if held_object and held_object.mode == NTGrabbable.Mode.DRAG:
		var p := global_position + NTUtil.flat(_grab_offset)
		p.y = held_object.global_position.y
		return p
	if hold_point:
		return hold_point.global_position
	return global_position + Vector3.UP * 0.9 + facing * 0.45


func _process_grab(_delta: float) -> void:
	if held_object == null:
		return
	if not is_instance_valid(held_object) or not Input.is_action_pressed("nt_interact"):
		release_object()
		return
	if global_position.distance_to(held_object.global_position) > held_object.break_distance:
		release_object()


# --- Vida / morte ------------------------------------------------------------

func _kill(reason: StringName) -> void:
	var g = NTUtil.game(self)
	if g:
		g.kill_player(reason)
	else:
		die()


## Chame isto (ou NTGame.kill_player) para matar o jogador.
func die() -> void:
	if state == State.DEAD:
		return
	release_object()
	_set_state(State.DEAD)
	died.emit()


func respawn_at(t: Transform3D) -> void:
	global_transform = t
	velocity = Vector3.ZERO
	_hide_sources.clear()
	is_hidden = false
	_crouching = false
	_last_fall_speed = 0.0
	_apply_crouch_shape()
	_set_state(State.IDLE)
	respawned.emit()


# --- Util --------------------------------------------------------------------

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var exclude: Array[RID] = [get_rid()]
	if held_object:
		exclude.append(held_object.get_rid())
	var q := PhysicsRayQueryParameters3D.create(from, to, ledge_mask, exclude)
	return get_world_3d().direct_space_state.intersect_ray(q)

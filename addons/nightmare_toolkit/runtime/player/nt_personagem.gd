@icon("res://addons/nightmare_toolkit/icons/personagem.svg")
class_name CharacterSystem
extends CharacterBody3D
## Character System: personagem jogável completo e configurável.
## Andar, correr, agachar (silencioso), pular com tolerância na beirada,
## agarrar bordas e subir, ficar escondido dos inimigos, fazer barulho e
## tocar sons/animações. Ao ser adicionado na cena, monta sozinho colisão,
## visual, animações, câmera e Comportamento. Clique 2 vezes no nó (painel
## Cena) para abrir o Configurador de Personagem.

signal state_changed(old_state: int, new_state: int)
signal footstep(running: bool)
signal jumped
signal landed(fall_speed: float)
signal hidden_changed(is_hidden: bool)
signal died
signal respawned
signal anim_state_changed(old_state_name: String, new_state_name: String)

enum State { IDLE, WALK, RUN, CROUCH, AIR, HANG, CLIMB, DEAD }

@export_group("Habilidades")
@export var can_run := true
@export var can_jump := true
@export var can_crouch := true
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
## (recomendado para câmera lateral).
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

@export_group("Estados de Animação")
## Lista de estados de animação. O primeiro (de cima para baixo) cuja condição
## for verdadeira é o que toca. Edite pelo Editor de Animações.
## Se estiver vazia, usa o mapeamento simples "state_animations".
@export var animation_states: Array[CSAnimState] = []
## Ângulo (graus) entre a direção atual e a desejada para contar como "Virando".
@export_range(5.0, 180.0) var turn_angle_threshold := 35.0
## Quanto tempo (s) a condição "Aterrissando" fica ativa após tocar o chão.
@export var landing_time := 0.25

@export_group("Sons")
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

	# Pulo
	if can_jump and _jump_buffer > 0.0 and _coyote > 0.0 and not _crouching:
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
	_update_facing(input_dir, delta)
	_process_footsteps(delta, input_dir)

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
	# Gira só no eixo vertical, por ângulo (estável mesmo virando 180°).
	var flat_input := NTUtil.flat(input_dir)
	_turning = false
	_moving_depth = false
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
		# A frente do modelo é -Z: gira para que -Z aponte para "facing".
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

## Marca o personagem como escondido (inimigos não o veem) enquanto houver
## alguma "fonte" ativa. Use de scripts ou pelo bloco "Chamar Função" do grafo.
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


# --- Estados de animação -----------------------------------------------------

## Ativa um estado de condição "Manual" (ex.: "Puxar objeto", "Acenar").
func play_anim_state(state_name: String) -> void:
	_manual_anim_states[state_name] = true


## Desativa um estado "Manual".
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
		return  # espera terminar (a não ser que o novo esteja mais acima na lista)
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
	# Estados manuais "tocar até o fim" se desligam sozinhos ao terminar.
	if current_anim_state and current_anim_state.condition == "manual" and current_anim_state.play_to_end \
			and anim_name == current_anim_state.animation:
		_manual_anim_states.erase(current_anim_state.state_name)


# --- Sockets (objetos presos em ossos) ---------------------------------------

## Nó que guarda os sockets (BoneAttachment3D).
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


## Coloca um objeto (Node3D ou PackedScene) no socket. Retorna o nó colocado.
func attach_to_socket(socket_name: String, what: Variant, replace := true) -> Node3D:
	var sock := get_socket(socket_name)
	if sock == null:
		push_warning("CharacterSystem: socket '%s' não existe." % socket_name)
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


## Remove (e apaga) o que estiver no socket.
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


## Reconecta os sockets ao esqueleto (ex.: depois de trocar o modelo).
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


# --- Sons --------------------------------------------------------------------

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

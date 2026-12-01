@tool
class_name NTEnemy
extends CharacterBody3D
## Inimigo com visão (cone + linha de visão), audição (NTNoise), medidor de
## suspeita, patrulha por Path3D, investigação, perseguição, busca e captura.
## No editor desenha o cone de visão e o raio de audição (gizmo).

signal state_changed(old_state: int, new_state: int)
signal player_spotted
signal player_lost
signal noise_heard(position: Vector3)
signal player_caught

enum State { IDLE, PATROL, INVESTIGATE, CHASE, SEARCH, RETURN, CATCH }

@export var start_state: State = State.PATROL
@export var active := true

@export_group("Visão")
@export var sight_range := 9.0:
	set(v):
		sight_range = v
		update_gizmos()
@export_range(5.0, 180.0) var sight_angle := 70.0:
	set(v):
		sight_angle = v
		update_gizmos()
@export var eye_height := 1.6:
	set(v):
		eye_height = v
		update_gizmos()
## Camadas que bloqueiam a visão (paredes, móveis).
@export_flags_3d_physics var sight_mask := 1
## Segundos de visão contínua (de perto) até começar a perseguir.
@export var detection_time := 0.7
@export var suspicion_decay := 0.35
## Visão periférica: a esta distância percebe o jogador mesmo fora do cone.
@export var proximity_radius := 1.2:
	set(v):
		proximity_radius = v
		update_gizmos()
## Se o jogador se esconder enquanto está sendo perseguido e visto, é encontrado.
@export var sees_hiding_when_chasing := true

@export_group("Audição")
@export var hearing_multiplier := 1.0:
	set(v):
		hearing_multiplier = v
		update_gizmos()
## Apenas para o gizmo: mostra até onde um passo de corrida (8 m) é ouvido.
@export var gizmo_reference_noise := 8.0:
	set(v):
		gizmo_reference_noise = v
		update_gizmos()

@export_group("Movimento")
@export var patrol_speed := 1.4
@export var investigate_speed := 2.0
@export var chase_speed := 3.6
@export var turn_speed := 5.0
@export var patrol_path: Path3D
@export var patrol_wait := 1.5
@export var patrol_ping_pong := false
@export var use_navigation := true
@export var arrive_distance := 0.4

@export_group("Comportamento")
@export var investigate_wait := 2.5
@export var search_duration := 5.0
@export var lose_sight_time := 2.5
@export var catch_distance := 0.9
@export var kill_on_catch := true
@export var shake_camera_on_spot := 0.35

@export_group("Referências")
@export var animation_player: AnimationPlayer
## Estado -> animação. Ex.: {"PATROL": "walk", "CHASE": "run"}
@export var state_animations: Dictionary = {}
@export var debug_label := false

var state: int = State.IDLE
var suspicion := 0.0
var last_known_position := Vector3.ZERO

var _player: Node3D
var _agent: NavigationAgent3D
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _spawn := Transform3D.IDENTITY
var _patrol_index := 0
var _patrol_dir := 1
var _wait := 0.0
var _state_time := 0.0
var _unseen_time := 0.0
var _can_see := false
var _sight_tick := 0.0
var _label: Label3D


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group(NTUtil.GROUP_ENEMY)
	add_to_group(NTUtil.GROUP_RESETTABLE)
	_spawn = global_transform
	for c in get_children():
		if c is NavigationAgent3D:
			_agent = c
	if use_navigation and _agent == null:
		_agent = NavigationAgent3D.new()
		_agent.path_desired_distance = 0.4
		_agent.target_desired_distance = arrive_distance
		add_child(_agent)
	var n = NTUtil.noise(self)
	if n:
		n.noise_emitted.connect(_on_noise)
	if debug_label or NTUtil.setting("debug/show_enemy_state", false):
		_label = Label3D.new()
		_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_label.position.y = eye_height + 0.5
		_label.font_size = 48
		_label.no_depth_test = true
		add_child(_label)
	_set_state(start_state)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or not active:
		return
	_state_time += delta
	if _player == null or not is_instance_valid(_player):
		_player = NTUtil.player(self)

	_sight_tick -= delta
	if _sight_tick <= 0.0:
		_sight_tick = 0.05
		_can_see = _check_sight()
	_update_suspicion(delta)

	match state:
		State.IDLE:
			_stop(delta)
		State.PATROL:
			_do_patrol(delta)
		State.INVESTIGATE:
			_do_investigate(delta)
		State.CHASE:
			_do_chase(delta)
		State.SEARCH:
			_do_search(delta)
		State.RETURN:
			_do_return(delta)
		State.CATCH:
			_stop(delta)

	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = min(velocity.y, 0.0)
	move_and_slide()

	if _label:
		_label.text = "%s\n%d%%" % [State.keys()[state], int(suspicion * 100.0)]
		_label.modulate = Color.WHITE.lerp(Color.RED, suspicion)


# --- Percepção ---------------------------------------------------------------

func _check_sight() -> bool:
	if _player == null:
		return false
	var game = NTUtil.game(self)
	if game and game.is_player_dying():
		return false
	if _player.get("state") == CharacterSystem.State.DEAD:
		return false
	if bool(_player.get("is_hidden")):
		if not (sees_hiding_when_chasing and state == State.CHASE and _unseen_time < 0.3):
			return false
	var eye := global_position + Vector3.UP * eye_height
	var target := _player.global_position + Vector3.UP * 0.5
	var to := target - eye
	var dist := to.length()
	if dist > sight_range:
		return false
	if dist > proximity_radius:
		var fwd := NTUtil.flat(-global_basis.z).normalized()
		var ang := rad_to_deg(fwd.angle_to(NTUtil.flat(to).normalized()))
		if ang > sight_angle * 0.5:
			return false
	var exclude: Array[RID] = [get_rid()]
	var q := PhysicsRayQueryParameters3D.create(eye, target, sight_mask, exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.collider == _player


func _update_suspicion(delta: float) -> void:
	if _can_see:
		_unseen_time = 0.0
		last_known_position = _player.global_position
		var dist := global_position.distance_to(_player.global_position)
		var closeness: float = clamp(1.0 - dist / max(sight_range, 0.01), 0.2, 1.0)
		var running: bool = _player.get("state") == CharacterSystem.State.RUN
		suspicion += delta / max(detection_time, 0.01) * closeness * (1.5 if running else 1.0)
	else:
		_unseen_time += delta
		if state != State.CHASE:
			suspicion -= suspicion_decay * delta
	suspicion = clamp(suspicion, 0.0, 1.0)

	if suspicion >= 1.0 and state not in [State.CHASE, State.CATCH]:
		_set_state(State.CHASE)
	elif _can_see and suspicion > 0.35 and state in [State.IDLE, State.PATROL, State.RETURN, State.SEARCH]:
		_set_state(State.INVESTIGATE)


func _on_noise(pos: Vector3, radius: float, _source: Node) -> void:
	if not active or state in [State.CHASE, State.CATCH]:
		return
	if global_position.distance_to(pos) > radius * hearing_multiplier:
		return
	last_known_position = pos
	suspicion = max(suspicion, 0.4)
	noise_heard.emit(pos)
	_set_state(State.INVESTIGATE)


# --- Estados -----------------------------------------------------------------

func _do_patrol(delta: float) -> void:
	if patrol_path == null or patrol_path.curve == null or patrol_path.curve.point_count == 0:
		_stop(delta)
		return
	if _wait > 0.0:
		_wait -= delta
		_stop(delta)
		return
	var p := _patrol_point(_patrol_index)
	if _move_to(p, patrol_speed, delta):
		_wait = patrol_wait
		_advance_patrol()


func _do_investigate(delta: float) -> void:
	if _move_to(last_known_position, investigate_speed, delta):
		_stop(delta)
		_look_around(delta)
		if _wait <= 0.0:
			_wait = investigate_wait
		_wait -= delta
		if _wait <= 0.0:
			_set_state(State.SEARCH)


func _do_chase(delta: float) -> void:
	if _player == null:
		_set_state(State.RETURN)
		return
	var target := _player.global_position if _can_see else last_known_position
	_move_to(target, chase_speed, delta)
	if _can_see and global_position.distance_to(_player.global_position) <= catch_distance:
		_catch()
		return
	if _unseen_time > lose_sight_time:
		suspicion = 0.6
		player_lost.emit()
		_set_state(State.SEARCH)


func _do_search(delta: float) -> void:
	_stop(delta)
	_look_around(delta)
	if _state_time > search_duration:
		suspicion = 0.0
		_set_state(State.RETURN)


func _do_return(delta: float) -> void:
	if patrol_path:
		_set_state(State.PATROL)
		return
	if _move_to(_spawn.origin, patrol_speed, delta):
		_face(-_spawn.basis.z, delta)
		_set_state(State.IDLE)


func _catch() -> void:
	_set_state(State.CATCH)
	player_caught.emit()
	if kill_on_catch:
		var g = NTUtil.game(self)
		if g:
			g.kill_player(&"caught")
		elif _player.has_method("die"):
			_player.call("die")


func _set_state(s: int) -> void:
	if s == state:
		return
	var old := state
	state = s
	_state_time = 0.0
	_wait = 0.0
	if s == State.CHASE:
		player_spotted.emit()
		if shake_camera_on_spot > 0.0:
			get_tree().call_group(NTUtil.GROUP_CAMERA, "shake", shake_camera_on_spot)
	if s == State.PATROL and patrol_path:
		_patrol_index = _closest_patrol_index()
	state_changed.emit(old, s)
	if animation_player:
		var key: String = State.keys()[s]
		if state_animations.has(key) and animation_player.has_animation(state_animations[key]):
			animation_player.play(state_animations[key], 0.2)


## Chamado pelo NTGame no respawn do jogador.
func nt_reset() -> void:
	global_transform = _spawn
	velocity = Vector3.ZERO
	suspicion = 0.0
	_unseen_time = 0.0
	_can_see = false
	state = -1
	_set_state(start_state)


# --- Locomoção ---------------------------------------------------------------

## Move em direção ao ponto. Retorna true ao chegar.
func _move_to(point: Vector3, speed: float, delta: float) -> bool:
	if NTUtil.flat(point - global_position).length() <= arrive_distance:
		_stop(delta)
		return true
	var next := point
	if use_navigation and _agent:
		if _agent.target_position.distance_to(point) > 0.25:
			_agent.target_position = point
		if not _agent.is_navigation_finished():
			next = _agent.get_next_path_position()
	var dir := NTUtil.flat(next - global_position).normalized()
	var hv := Vector3(velocity.x, 0.0, velocity.z).move_toward(dir * speed, 20.0 * delta)
	velocity.x = hv.x
	velocity.z = hv.z
	_face(dir, delta)
	return false


func _stop(delta: float) -> void:
	var hv := Vector3(velocity.x, 0.0, velocity.z).move_toward(Vector3.ZERO, 20.0 * delta)
	velocity.x = hv.x
	velocity.z = hv.z


func _face(dir: Vector3, delta: float) -> void:
	dir = NTUtil.flat(dir)
	if dir.length() < 0.01:
		return
	# Gira só no eixo vertical, por ângulo (estável mesmo virando 180°). Frente = -Z.
	var fwd := -global_basis.z
	var cur_yaw := atan2(-fwd.x, -fwd.z)
	var target_yaw := atan2(-dir.x, -dir.z)
	var yaw := lerp_angle(cur_yaw, target_yaw, clamp(turn_speed * delta, 0.0, 1.0))
	var keep_scale := global_basis.get_scale()
	global_basis = Basis(Vector3.UP, yaw) * Basis.from_scale(keep_scale)


func _look_around(delta: float) -> void:
	rotate_y(sin(_state_time * 1.3) * 1.2 * delta)


func _patrol_point(i: int) -> Vector3:
	return patrol_path.global_transform * patrol_path.curve.get_point_position(i)


func _advance_patrol() -> void:
	var count := patrol_path.curve.point_count
	if count <= 1:
		return
	if patrol_ping_pong:
		if _patrol_index + _patrol_dir >= count or _patrol_index + _patrol_dir < 0:
			_patrol_dir = -_patrol_dir
		_patrol_index += _patrol_dir
	else:
		_patrol_index = (_patrol_index + 1) % count


func _closest_patrol_index() -> int:
	var best := 0
	var best_d := INF
	for i in patrol_path.curve.point_count:
		var d := global_position.distance_squared_to(_patrol_point(i))
		if d < best_d:
			best_d = d
			best = i
	return best

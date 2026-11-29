class_name NTGrabbable
extends RigidBody3D
## Objeto que o jogador pode segurar com o botão de interagir.
## DRAG: empurrar/puxar objetos pesados (caixas, cadeiras) pelo chão.
## CARRY: levantar e carregar objetos leves (chaves, garrafas, sapatos).

signal grabbed(by: Node3D)
signal released(by: Node3D)

enum Mode { DRAG, CARRY }

@export var mode: Mode = Mode.DRAG
@export var enabled := true
## Multiplicador da velocidade do jogador enquanto segura.
@export_range(0.05, 1.0) var speed_scale := 0.55
@export var follow_strength := 18.0
@export var max_follow_speed := 6.0
@export var break_distance := 1.8
## Raio de ruído enquanto é arrastado (0 = silencioso).
@export var drag_noise_radius := 4.0
@export var drag_noise_interval := 0.5
@export var reset_on_respawn := true

var holder: Node3D

var _start_transform: Transform3D
var _noise_timer := 0.0
var _saved_gravity := 1.0
var _saved_lock_rot := false


func _ready() -> void:
	_start_transform = global_transform
	if reset_on_respawn:
		add_to_group(NTUtil.GROUP_RESETTABLE)


func _physics_process(delta: float) -> void:
	if holder == null:
		return
	var target: Vector3 = holder.call("get_hold_position")
	var diff := target - global_position
	if mode == Mode.DRAG:
		diff.y = 0.0
	var v := (diff * follow_strength).limit_length(max_follow_speed)
	if mode == Mode.DRAG:
		linear_velocity = Vector3(v.x, linear_velocity.y, v.z)
		if drag_noise_radius > 0.0 and Vector2(v.x, v.z).length() > 0.4:
			_noise_timer -= delta
			if _noise_timer <= 0.0:
				_noise_timer = drag_noise_interval
				NTUtil.emit_noise(self, global_position, drag_noise_radius)
	else:
		linear_velocity = v
		angular_velocity = angular_velocity.lerp(Vector3.ZERO, 0.3)


func on_grabbed(by: Node3D) -> void:
	holder = by
	sleeping = false
	_saved_lock_rot = lock_rotation
	if mode == Mode.CARRY:
		_saved_gravity = gravity_scale
		gravity_scale = 0.0
	else:
		lock_rotation = true
	grabbed.emit(by)


func on_released(by: Node3D) -> void:
	holder = null
	gravity_scale = _saved_gravity if mode == Mode.CARRY else gravity_scale
	lock_rotation = _saved_lock_rot
	released.emit(by)


func nt_reset() -> void:
	if holder and holder.has_method("release_object"):
		holder.call("release_object")
	global_transform = _start_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO

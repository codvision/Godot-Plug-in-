class_name NTNoiseOnImpact
extends Node
## Filho de um RigidBody3D: faz barulho quando ele bate em algo forte o bastante
## (garrafa caindo, panela derrubada). Os inimigos vão investigar.

signal impact(speed: float)

@export var min_speed := 2.0
@export var radius_per_speed := 1.5
@export var max_radius := 12.0
@export var cooldown := 0.3
@export var audio_player: Node

var _body: RigidBody3D
var _last_speed := 0.0
var _cd := 0.0


func _ready() -> void:
	_body = get_parent() as RigidBody3D
	if _body == null:
		push_warning("NTNoiseOnImpact precisa ser filho de um RigidBody3D.")
		set_physics_process(false)
		return
	_body.contact_monitor = true
	_body.max_contacts_reported = max(_body.max_contacts_reported, 4)
	_body.body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	_cd = max(_cd - delta, 0.0)
	_last_speed = _body.linear_velocity.length()


func _on_body_entered(_other: Node) -> void:
	if _cd > 0.0 or _last_speed < min_speed:
		return
	_cd = cooldown
	var r: float = min(_last_speed * radius_per_speed, max_radius)
	NTUtil.emit_noise(_body, _body.global_position, r)
	if audio_player and audio_player.has_method("play"):
		audio_player.call("play")
	impact.emit(_last_speed)

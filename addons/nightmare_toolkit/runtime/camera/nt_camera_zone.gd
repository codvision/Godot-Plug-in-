@tool
class_name NTCameraZone
extends Area3D
## Volume que muda o enquadramento da CSCamera enquanto o jogador está dentro.
## Use para corredores (câmera mais perto), salões (mais longe/alta),
## planos fixos dramáticos (fixed_position) ou para travar a câmera (limites).

@export var zone_priority := 0
@export var offset := Vector3(0.0, 2.2, 7.0):
	set(v):
		offset = v
		update_gizmos()
@export var look_offset := Vector3(0.0, 0.8, 0.0)
@export_range(10.0, 120.0) var fov := 45.0
@export var blend_speed := 1.5
@export var follow_multiplier := 1.0
@export_group("Plano fixo")
## Se definido, a câmera fica parada neste ponto e só gira para o jogador.
@export var fixed_position: Node3D:
	set(v):
		fixed_position = v
		update_gizmos()
## Se definido, a câmera olha para este nó em vez do jogador.
@export var look_at_node: Node3D
@export_group("Limites")
@export var use_bounds := false
@export var bounds_min := Vector3(-1000, -1000, -1000)
@export var bounds_max := Vector3(1000, 1000, 1000)


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group(NTUtil.GROUP_PLAYER):
		get_tree().call_group(NTUtil.GROUP_CAMERA, "push_zone", self)


func _on_body_exited(body: Node3D) -> void:
	if body.is_in_group(NTUtil.GROUP_PLAYER):
		get_tree().call_group(NTUtil.GROUP_CAMERA, "pop_zone", self)

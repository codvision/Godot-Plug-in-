class_name NTTrigger
extends Area3D
## Gatilho genérico para sustos e eventos roteirizados, sem escrever código:
## toca animação, chama método, liga flag, emite ruído ou chacoalha a câmera.

signal triggered(body: Node3D)

@export var one_shot := true
@export var player_only := true
@export var delay := 0.0
## Só dispara se esta flag estiver ligada (vazio = sempre).
@export var required_flag: StringName = &""
@export_group("Ações")
@export var animation_player: AnimationPlayer
@export var animation_name: StringName = &""
@export var target_node: Node
@export var target_method: StringName = &""
@export var set_flag: StringName = &""
@export var noise_radius := 0.0
@export var camera_shake := 0.0
@export var audio_player: Node
## Envia este evento para todos os Grafos de Comportamento (bloco "Ao Receber Evento").
@export var behavior_event: StringName = &""

var _fired := false


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if _fired and one_shot:
		return
	if player_only and not body.is_in_group(NTUtil.GROUP_PLAYER):
		return
	var g = NTUtil.game(self)
	if required_flag != &"" and (g == null or not g.get_flag(required_flag)):
		return
	_fired = true
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	fire(body)


func fire(body: Node3D = null) -> void:
	var g = NTUtil.game(self)
	if animation_player and animation_name != &"":
		animation_player.play(animation_name)
	if target_node and target_method != &"" and target_node.has_method(target_method):
		target_node.call(target_method)
	if set_flag != &"" and g:
		g.set_flag(set_flag, true)
	if noise_radius > 0.0:
		NTUtil.emit_noise(self, global_position, noise_radius)
	if camera_shake > 0.0:
		get_tree().call_group(NTUtil.GROUP_CAMERA, "shake", camera_shake)
	if audio_player and audio_player.has_method("play"):
		audio_player.call("play")
	if behavior_event != &"":
		get_tree().call_group(&"nt_behavior", "send_event", behavior_event)
	triggered.emit(body)


func reset_trigger() -> void:
	_fired = false

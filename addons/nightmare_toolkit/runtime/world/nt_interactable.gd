class_name NTInteractable
extends Area3D
## Área com a qual o jogador interage (alavancas, portas, interruptores...).
## Conecte o sinal `interacted` ou estenda o script e sobrescreva `_on_interact`.

signal interacted(by: Node3D)

@export var enabled := true
@export var prompt_text := "Interagir"
@export var one_shot := false
## Flag de NTGame necessária para interagir (vazio = nenhuma). Ex.: "has_key".
@export var required_flag: StringName = &""
## Flag que é ligada ao interagir (vazio = nenhuma).
@export var set_flag_on_interact: StringName = &""
@export_group("Ação rápida")
@export var animation_player: AnimationPlayer
@export var animation_name: StringName = &""
@export var target_node: Node
@export var target_method: StringName = &""
## Envia este evento para todos os Grafos de Comportamento (bloco "Ao Receber Evento").
@export var behavior_event: StringName = &""

var _used := false


func _ready() -> void:
	monitorable = true


func can_interact(_by: Node3D) -> bool:
	if not enabled or (one_shot and _used):
		return false
	if required_flag != &"":
		var g = NTUtil.game(self)
		return g != null and bool(g.get_flag(required_flag))
	return true


func interact(by: Node3D) -> void:
	if not can_interact(by):
		return
	_used = true
	if set_flag_on_interact != &"":
		var g = NTUtil.game(self)
		if g:
			g.set_flag(set_flag_on_interact, true)
	if animation_player and animation_name != &"":
		animation_player.play(animation_name)
	if target_node and target_method != &"" and target_node.has_method(target_method):
		target_node.call(target_method)
	if behavior_event != &"":
		get_tree().call_group(&"nt_behavior", "send_event", behavior_event)
	_on_interact(by)
	interacted.emit(by)


## Sobrescreva em scripts filhos.
func _on_interact(_by: Node3D) -> void:
	pass

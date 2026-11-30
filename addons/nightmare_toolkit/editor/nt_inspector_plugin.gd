@tool
extends EditorInspectorPlugin
## Mostra o botão "Abrir Configurador" no topo do Inspetor de um CharacterSystem.

var open_callback: Callable


func _can_handle(object: Object) -> bool:
	return object is CharacterSystem


func _parse_begin(object: Object) -> void:
	var b := Button.new()
	b.text = "⚙  Abrir Configurador do Personagem"
	b.tooltip_text = "Dica: clique 2 vezes no nó no painel Cena."
	b.custom_minimum_size.y = 36
	b.pressed.connect(open_callback.bind(object))
	add_custom_control(b)

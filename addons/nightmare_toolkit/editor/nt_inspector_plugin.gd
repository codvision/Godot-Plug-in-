@tool
extends EditorInspectorPlugin
## Shows the "Open Configurator" button at the top of a CharacterSystem Inspector.

var open_callback: Callable


func _can_handle(object: Object) -> bool:
	return object is CharacterSystem


func _parse_begin(object: Object) -> void:
	var b := Button.new()
	b.text = "⚙  Open Character Configurator"
	b.tooltip_text = "Tip: double-click the node in the Scene dock."
	b.custom_minimum_size.y = 36
	b.pressed.connect(open_callback.bind(object))
	add_custom_control(b)

extends CanvasLayer
## Demo debug HUD: player state, hidden status and controls.

var _label: Label


func _ready() -> void:
	_label = Label.new()
	_label.position = Vector2(16, 12)
	_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	add_child(_label)


func _process(_delta: float) -> void:
	var p = NTUtil.player(self)
	var st := "—"
	var hidden := false
	if p:
		st = CharacterSystem.State.keys()[p.state]
		hidden = p.is_hidden
	_label.text = "State: %s   Hidden: %s\n" % [st, "YES" if hidden else "no"] \
		+ "A/D move · W/S depth · Shift run · Ctrl crouch · Space jump/climb ledge"

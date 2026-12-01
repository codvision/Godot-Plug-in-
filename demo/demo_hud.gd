extends CanvasLayer
## HUD de depuração da demo: estado do jogador, se está escondido e controles.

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
	_label.text = "Estado: %s   Escondido: %s\n" % [st, "SIM" if hidden else "não"] \
		+ "A/D andar · W/S profundidade · Shift correr · Ctrl agachar · Espaço pular/subir borda"

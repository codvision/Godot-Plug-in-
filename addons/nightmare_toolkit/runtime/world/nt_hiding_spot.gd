class_name NTHidingSpot
extends Area3D
## Esconderijo: embaixo de mesas, dentro de armários, atrás de caixas.
## Enquanto o jogador está dentro (e agachado, se exigido) inimigos não o veem.

@export var require_crouch := true
@export var enabled := true

var _player: NTPlayer


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _physics_process(_delta: float) -> void:
	if _player == null:
		return
	var should_hide := enabled and (not require_crouch or _player.is_crouching())
	_player.set_hide_source(self, should_hide)


func _on_body_entered(body: Node3D) -> void:
	if body is NTPlayer:
		_player = body as NTPlayer


func _on_body_exited(body: Node3D) -> void:
	if body == _player:
		_player.set_hide_source(self, false)
		_player = null

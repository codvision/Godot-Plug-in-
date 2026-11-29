class_name NTKillZone
extends Area3D
## Mata o jogador ao entrar: buracos, armadilhas, água, fogo...

@export var reason: StringName = &"kill_zone"
@export var enabled := true


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if not enabled or not body.is_in_group(NTUtil.GROUP_PLAYER):
		return
	var g = NTUtil.game(self)
	if g:
		g.kill_player(reason)
	elif body.has_method("die"):
		body.call("die")

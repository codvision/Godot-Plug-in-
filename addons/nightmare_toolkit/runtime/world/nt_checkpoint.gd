class_name NTCheckpoint
extends Area3D
## Ao entrar, salva este ponto como local de respawn.

signal activated

@export var checkpoint_id: StringName = &""
## Onde o jogador renasce. Se vazio, usa a posição deste nó.
@export var spawn_point: Node3D
@export var auto_save_slot := -1


func _ready() -> void:
	add_to_group(NTUtil.GROUP_CHECKPOINT)
	if checkpoint_id == &"":
		checkpoint_id = StringName(str(get_path()))
	body_entered.connect(_on_body_entered)


func get_spawn_transform() -> Transform3D:
	return spawn_point.global_transform if spawn_point else global_transform


func _on_body_entered(body: Node3D) -> void:
	if not body.is_in_group(NTUtil.GROUP_PLAYER):
		return
	var g = NTUtil.game(self)
	if g == null or g.current_checkpoint_id == checkpoint_id:
		return
	g.reach_checkpoint(self)
	if auto_save_slot >= 0:
		g.save_game(auto_save_slot)
	activated.emit()

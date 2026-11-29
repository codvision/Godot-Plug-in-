class_name NTUtil
extends RefCounted
## Utilidades compartilhadas. Acessa os autoloads por caminho para que os
## scripts compilem mesmo com o plugin desativado.

const GROUP_PLAYER := &"nt_player"
const GROUP_CAMERA := &"nt_camera"
const GROUP_CHECKPOINT := &"nt_checkpoint"
const GROUP_ENEMY := &"nt_enemy"
const GROUP_RESETTABLE := &"nt_resettable"


static func game(from: Node) -> Node:
	if from == null or not from.is_inside_tree():
		return null
	return from.get_tree().root.get_node_or_null(^"NTGame")


static func noise(from: Node) -> Node:
	if from == null or not from.is_inside_tree():
		return null
	return from.get_tree().root.get_node_or_null(^"NTNoise")


static func player(from: Node) -> Node3D:
	if from == null or not from.is_inside_tree():
		return null
	return from.get_tree().get_first_node_in_group(GROUP_PLAYER) as Node3D


static func emit_noise(from: Node, position: Vector3, radius: float) -> void:
	var n = noise(from)
	if n:
		n.emit_noise(position, radius, from)


static func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)


static func setting(name: String, default: Variant) -> Variant:
	return ProjectSettings.get_setting("nightmare_toolkit/" + name, default)

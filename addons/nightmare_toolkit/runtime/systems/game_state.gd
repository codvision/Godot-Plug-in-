extends Node
## Autoload "NTGame": morte, ponto de renascimento, flags de progresso,
## fade de tela e save/load simples em JSON.

signal checkpoint_reached(id: StringName)
signal player_died(reason: StringName)
signal player_respawned
signal flag_changed(flag: StringName, value: Variant)

## Se true, recarrega a cena inteira ao morrer (reseta tudo, estilo clássico).
## Se false, só teleporta o jogador e manda os objetos/inimigos se resetarem.
var reload_scene_on_death := false
var death_delay := 1.2
var fade_time := 0.6

var player: Node3D
var current_checkpoint_id: StringName = &""
var flags: Dictionary = {}

var _checkpoint_transform := Transform3D.IDENTITY
var _has_checkpoint := false
var _dying := false
var _pending_respawn := false
var _fade_rect: ColorRect


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	reload_scene_on_death = NTUtil.setting("gameplay/reload_scene_on_death", false)
	death_delay = NTUtil.setting("gameplay/death_delay", 1.2)
	fade_time = NTUtil.setting("gameplay/fade_time", 0.6)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_fade_rect = ColorRect.new()
	_fade_rect.color = Color.BLACK
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.modulate.a = 0.0
	layer.add_child(_fade_rect)


# --- Jogador -----------------------------------------------------------------

func register_player(p: Node3D) -> void:
	player = p
	if _pending_respawn:
		_pending_respawn = false
		var cp := find_checkpoint(current_checkpoint_id)
		if cp and cp.has_method("get_spawn_transform"):
			_checkpoint_transform = cp.call("get_spawn_transform")
			_teleport(_checkpoint_transform)
		else:
			_checkpoint_transform = p.global_transform
		_dying = false
		fade(0.0, fade_time)
	elif not _has_checkpoint:
		_checkpoint_transform = p.global_transform


func is_player_dying() -> bool:
	return _dying


func kill_player(reason: StringName = &"") -> void:
	if _dying or player == null:
		return
	_dying = true
	if player.has_method("die"):
		player.call("die")
	player_died.emit(reason)
	await get_tree().create_timer(death_delay).timeout
	await fade(1.0, fade_time)
	if reload_scene_on_death:
		_pending_respawn = true
		get_tree().reload_current_scene()
		return
	respawn()
	await fade(0.0, fade_time)
	_dying = false


func respawn() -> void:
	_teleport(_checkpoint_transform)
	get_tree().call_group(NTUtil.GROUP_RESETTABLE, "nt_reset")
	player_respawned.emit()


func _teleport(t: Transform3D) -> void:
	if player == null:
		return
	if player.has_method("respawn_at"):
		player.call("respawn_at", t)
	else:
		player.global_transform = t


# --- Checkpoints -------------------------------------------------------------

## Define onde o personagem renasce ao morrer.
func set_respawn_point(t: Transform3D, id: StringName = &"") -> void:
	current_checkpoint_id = id
	_has_checkpoint = true
	_checkpoint_transform = t
	checkpoint_reached.emit(id)


## Usa a posição de um nó como ponto de renascimento.
func reach_checkpoint(checkpoint: Node3D) -> void:
	var raw = checkpoint.get("checkpoint_id")
	var id := StringName(str(raw)) if raw != null else StringName(str(checkpoint.name))
	if id == current_checkpoint_id and _has_checkpoint:
		return
	var t: Transform3D = checkpoint.call("get_spawn_transform") if checkpoint.has_method("get_spawn_transform") else checkpoint.global_transform
	set_respawn_point(t, id)


func find_checkpoint(id: StringName) -> Node3D:
	for cp in get_tree().get_nodes_in_group(NTUtil.GROUP_CHECKPOINT):
		if cp.get("checkpoint_id") == id:
			return cp
	return null


# --- Flags -------------------------------------------------------------------

func set_flag(flag: StringName, value: Variant = true) -> void:
	flags[flag] = value
	flag_changed.emit(flag, value)


func get_flag(flag: StringName, default: Variant = false) -> Variant:
	return flags.get(flag, default)


# --- Fade --------------------------------------------------------------------

func fade(to_alpha: float, duration: float) -> void:
	var tw := create_tween()
	tw.tween_property(_fade_rect, "modulate:a", to_alpha, duration)
	await tw.finished


# --- Save / Load -------------------------------------------------------------

func save_game(slot: int = 0) -> bool:
	var data := {
		"scene": get_tree().current_scene.scene_file_path if get_tree().current_scene else "",
		"checkpoint": String(current_checkpoint_id),
		"flags": flags,
	}
	var f := FileAccess.open(_slot_path(slot), FileAccess.WRITE)
	if f == null:
		push_error("NTGame: não foi possível salvar no slot %d" % slot)
		return false
	f.store_string(JSON.stringify(data, "\t"))
	return true


func load_game(slot: int = 0) -> bool:
	if not has_save(slot):
		return false
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(_slot_path(slot)))
	if typeof(data) != TYPE_DICTIONARY:
		push_error("NTGame: save corrompido no slot %d" % slot)
		return false
	flags = data.get("flags", {})
	current_checkpoint_id = StringName(data.get("checkpoint", ""))
	_has_checkpoint = current_checkpoint_id != &""
	_pending_respawn = _has_checkpoint
	var scene_path: String = data.get("scene", "")
	if scene_path != "":
		get_tree().change_scene_to_file(scene_path)
	return true


func has_save(slot: int = 0) -> bool:
	return FileAccess.file_exists(_slot_path(slot))


func _slot_path(slot: int) -> String:
	return "user://nt_save_%d.json" % slot

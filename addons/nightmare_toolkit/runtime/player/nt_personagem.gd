@icon("res://addons/nightmare_toolkit/icons/personagem.svg")
class_name CharacterSystem
extends NTPlayer
## Character System: personagem jogável completo e configurável.
## Ao ser adicionado na cena, monta sozinho colisão, visual, animações,
## câmera e Comportamento. Clique 2 vezes no nó (painel Cena) para abrir o
## Configurador de Personagem.

@export_group("Sons")
@export var footstep_sound: AudioStream
@export var jump_sound: AudioStream
@export var land_sound: AudioStream
@export var death_sound: AudioStream
@export_range(-40.0, 12.0) var sound_volume_db := 0.0
@export_range(0.0, 0.5) var sound_pitch_variation := 0.08

var _sound_players := {}


func _ready() -> void:
	super()
	footstep.connect(_on_footstep_sound)
	jumped.connect(_play_sound.bind(&"jump"))
	landed.connect(_on_landed_sound)
	died.connect(_play_sound.bind(&"death"))


func _on_footstep_sound(_running: bool) -> void:
	_play_sound(&"footstep")


func _on_landed_sound(fall_speed: float) -> void:
	if fall_speed > 3.0:
		_play_sound(&"land")


func _play_sound(kind: StringName) -> void:
	var stream: AudioStream = get(String(kind) + "_sound")
	if stream == null:
		return
	if not _sound_players.has(kind):
		var p := AudioStreamPlayer3D.new()
		p.name = "Som_" + String(kind)
		add_child(p)
		_sound_players[kind] = p
	var player: AudioStreamPlayer3D = _sound_players[kind]
	player.stream = stream
	player.volume_db = sound_volume_db
	player.pitch_scale = 1.0 + randf_range(-sound_pitch_variation, sound_pitch_variation)
	player.play()

class_name NTCamera
extends Camera3D
## Câmera lateral estilo "diorama": segue o alvo com atraso suave, antecipa
## a direção do movimento, balança levemente (câmera na mão) e obedece a
## NTCameraZone para enquadramentos especiais. Tem shake por "trauma".

@export var target: Node3D
@export var auto_find_player := true

@export_group("Enquadramento padrão")
@export var offset := Vector3(0.0, 2.2, 7.0)
@export var look_offset := Vector3(0.0, 0.8, 0.0)
@export var default_fov := 45.0

@export_group("Suavização")
@export var follow_smoothing := 3.5
@export var rotation_smoothing := 4.0
@export var settings_blend_speed := 1.5
@export var look_ahead := 1.2
@export var look_ahead_smoothing := 1.5

@export_group("Limites")
@export var use_bounds := false
@export var bounds_min := Vector3(-1000, -1000, -1000)
@export var bounds_max := Vector3(1000, 1000, 1000)

@export_group("Balanço (handheld)")
@export var sway_amount := 0.25
@export var sway_speed := 0.35

@export_group("Shake")
@export var shake_max_offset := 0.25
@export var shake_max_roll := 4.0
@export var shake_decay := 1.6

var _zones: Array[NTCameraZone] = []
var _cur_offset := Vector3.ZERO
var _cur_look := Vector3.ZERO
var _cur_fov := 45.0
var _ahead := Vector3.ZERO
var _trauma := 0.0
var _time := 0.0
var _noise := FastNoiseLite.new()
var _base_transform := Transform3D.IDENTITY


func _ready() -> void:
	add_to_group(NTUtil.GROUP_CAMERA)
	_noise.frequency = 1.0
	_cur_offset = offset
	_cur_look = look_offset
	_cur_fov = default_fov
	fov = default_fov
	make_current()
	if target == null and auto_find_player:
		await get_tree().process_frame
		target = NTUtil.player(self)
	snap_to_target()


func snap_to_target() -> void:
	if target == null:
		return
	_base_transform = Transform3D(Basis.IDENTITY, _desired_position())
	_base_transform = _base_transform.looking_at(_look_point(), Vector3.UP)
	global_transform = _base_transform


func _physics_process(delta: float) -> void:
	if target == null:
		return
	_time += delta
	_blend_settings(delta)

	# Antecipação: olha um pouco à frente da direção do movimento
	var vel := Vector3.ZERO
	if target is CharacterBody3D:
		vel = NTUtil.flat((target as CharacterBody3D).velocity)
	elif target is RigidBody3D:
		vel = NTUtil.flat((target as RigidBody3D).linear_velocity)
	var ahead_target := vel.limit_length(1.0) * look_ahead
	_ahead = _ahead.lerp(ahead_target, clamp(look_ahead_smoothing * delta, 0.0, 1.0))

	var zone := _active_zone()
	var follow_k := follow_smoothing * (zone.follow_multiplier if zone else 1.0)
	var pos := _base_transform.origin.lerp(_desired_position(), clamp(follow_k * delta, 0.0, 1.0))
	var desired_basis := Transform3D(Basis.IDENTITY, pos).looking_at(_look_point(), Vector3.UP).basis
	var b := _base_transform.basis.orthonormalized().slerp(desired_basis, clamp(rotation_smoothing * delta, 0.0, 1.0))
	_base_transform = Transform3D(b, pos)

	# Balanço + shake aplicados por cima da base
	var t := _base_transform
	if sway_amount > 0.0:
		var sx := _noise.get_noise_2d(_time * sway_speed * 10.0, 0.0)
		var sy := _noise.get_noise_2d(0.0, _time * sway_speed * 10.0)
		t.basis = t.basis * Basis.from_euler(Vector3(deg_to_rad(sy * sway_amount * 2.0), deg_to_rad(sx * sway_amount * 2.0), 0.0))
	if _trauma > 0.0:
		var s := _trauma * _trauma
		var n := _time * 25.0
		t.origin += t.basis * Vector3(_noise.get_noise_2d(n, 10.0), _noise.get_noise_2d(n, 20.0), 0.0) * shake_max_offset * s
		t.basis = t.basis * Basis(Vector3.FORWARD, deg_to_rad(_noise.get_noise_2d(n, 30.0) * shake_max_roll * s))
		_trauma = max(_trauma - shake_decay * delta, 0.0)
	global_transform = t
	fov = _cur_fov


func _desired_position() -> Vector3:
	var zone := _active_zone()
	if zone and zone.fixed_position:
		return zone.fixed_position.global_position
	var p := target.global_position + _cur_offset + _ahead
	if zone and zone.use_bounds:
		p = p.clamp(zone.bounds_min, zone.bounds_max)
	elif use_bounds:
		p = p.clamp(bounds_min, bounds_max)
	return p


func _look_point() -> Vector3:
	var zone := _active_zone()
	if zone and zone.look_at_node:
		return zone.look_at_node.global_position
	return target.global_position + _cur_look + _ahead * 0.5


func _blend_settings(delta: float) -> void:
	var zone := _active_zone()
	var want_offset := offset
	var want_look := look_offset
	var want_fov := default_fov
	var speed := settings_blend_speed
	if zone:
		want_offset = zone.offset
		want_look = zone.look_offset
		want_fov = zone.fov
		speed = zone.blend_speed
	var k: float = clamp(speed * delta, 0.0, 1.0)
	_cur_offset = _cur_offset.lerp(want_offset, k)
	_cur_look = _cur_look.lerp(want_look, k)
	_cur_fov = lerp(_cur_fov, want_fov, k)


func _active_zone() -> NTCameraZone:
	var best: NTCameraZone = null
	for z in _zones:
		if is_instance_valid(z) and (best == null or z.zone_priority >= best.zone_priority):
			best = z
	return best


## Adiciona trauma (0..1). Chame em sustos, pancadas, perseguições.
func shake(amount: float = 0.5) -> void:
	_trauma = clamp(_trauma + amount, 0.0, 1.0)


func push_zone(zone: Node) -> void:
	var z := zone as NTCameraZone
	if z and not _zones.has(z):
		_zones.append(z)


func pop_zone(zone: Node) -> void:
	var z := zone as NTCameraZone
	if z:
		_zones.erase(z)

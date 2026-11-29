extends Node
## Autoload "NTNoise": barramento global de ruído.
## Qualquer coisa pode chamar NTNoise.emit_noise(pos, raio) e os inimigos
## (NTEnemy) que estiverem dentro do raio vão investigar.

signal noise_emitted(position: Vector3, radius: float, source: Node)

var debug_draw := false


func _ready() -> void:
	debug_draw = NTUtil.setting("debug/draw_noise", false)


func emit_noise(position: Vector3, radius: float, source: Node = null) -> void:
	if radius <= 0.0:
		return
	noise_emitted.emit(position, radius, source)
	if debug_draw:
		_draw_debug(position, radius)


func _draw_debug(position: Vector3, radius: float) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.85, 0.2, 0.18)
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(mi)
	mi.global_position = position
	var tw := mi.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.6)
	tw.tween_callback(mi.queue_free)

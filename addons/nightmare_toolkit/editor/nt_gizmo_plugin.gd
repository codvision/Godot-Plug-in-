@tool
extends EditorNode3DGizmoPlugin
## Desenha no viewport: cone de visão + raio de audição dos NTEnemy e
## a posição prevista da câmera para cada NTCameraZone.


func _init() -> void:
	create_material("sight", Color(1.0, 0.25, 0.2), false, true)
	create_material("hearing", Color(1.0, 0.8, 0.2, 0.6), false, true)
	create_material("proximity", Color(1.0, 0.5, 0.5, 0.8), false, true)
	create_material("camera", Color(0.3, 0.75, 1.0), false, true)


func _get_gizmo_name() -> String:
	return "NightmareToolkit"


func _has_gizmo(node: Node3D) -> bool:
	return node is NTEnemy or node is NTCameraZone


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var node := gizmo.get_node_3d()
	if node is NTEnemy:
		_draw_enemy(gizmo, node as NTEnemy)
	elif node is NTCameraZone:
		_draw_camera_zone(gizmo, node as NTCameraZone)


func _draw_enemy(gizmo: EditorNode3DGizmo, e: NTEnemy) -> void:
	var eye := Vector3.UP * e.eye_height
	var half := deg_to_rad(e.sight_angle * 0.5)
	var lines := PackedVector3Array()
	var segments := 24
	var prev := Vector3.ZERO
	for i in segments + 1:
		var a := -half + (2.0 * half) * float(i) / float(segments)
		var p := eye + Vector3(sin(a), 0.0, -cos(a)) * e.sight_range
		if i == 0 or i == segments:
			lines.append(eye)
			lines.append(p)
		if i > 0:
			lines.append(prev)
			lines.append(p)
		prev = p
	gizmo.add_lines(lines, get_material("sight", gizmo))
	gizmo.add_lines(_circle(eye, e.proximity_radius), get_material("proximity", gizmo))
	gizmo.add_lines(_circle(Vector3.UP * 0.05, e.gizmo_reference_noise * e.hearing_multiplier), get_material("hearing", gizmo))


func _draw_camera_zone(gizmo: EditorNode3DGizmo, z: NTCameraZone) -> void:
	var lines := PackedVector3Array()
	var cam_local: Vector3
	if z.fixed_position and z.fixed_position.is_inside_tree():
		cam_local = z.global_transform.affine_inverse() * z.fixed_position.global_position
	else:
		cam_local = z.global_basis.inverse() * z.offset
	lines.append(Vector3.ZERO)
	lines.append(cam_local)
	# pequena "câmera" (pirâmide) apontando para o centro da zona
	var dir := (Vector3.ZERO - cam_local).normalized()
	var side := dir.cross(Vector3.UP).normalized() * 0.3
	if side.length() < 0.01:
		side = Vector3.RIGHT * 0.3
	var up := side.cross(dir).normalized() * 0.2
	var tip := cam_local + dir * 0.6
	var corners := [tip + side + up, tip - side + up, tip - side - up, tip + side - up]
	for i in 4:
		lines.append(cam_local)
		lines.append(corners[i])
		lines.append(corners[i])
		lines.append(corners[(i + 1) % 4])
	gizmo.add_lines(lines, get_material("camera", gizmo))


func _circle(center: Vector3, radius: float, segments: int = 32) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in segments:
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		out.append(center + Vector3(cos(a0), 0.0, sin(a0)) * radius)
		out.append(center + Vector3(cos(a1), 0.0, sin(a1)) * radius)
	return out

@tool
extends EditorNode3DGizmoPlugin
## Draws the sight cone and hearing radius of NTEnemy nodes and the ledge
## edges (top of the box) of CSClimbable zones in the viewport.


func _init() -> void:
	create_material("sight", Color(1.0, 0.25, 0.2), false, true)
	create_material("hearing", Color(1.0, 0.8, 0.2, 0.6), false, true)
	create_material("proximity", Color(1.0, 0.5, 0.5, 0.8), false, true)
	create_material("ledge", Color(1.0, 0.9, 0.1), false, true)


func _get_gizmo_name() -> String:
	return "NightmareToolkit"


func _has_gizmo(node: Node3D) -> bool:
	return node is NTEnemy or node is CSClimbable


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var node := gizmo.get_node_3d()
	if node is NTEnemy:
		_draw_enemy(gizmo, node as NTEnemy)
	elif node is CSClimbable:
		_draw_climbable(gizmo, node)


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


func _draw_climbable(gizmo: EditorNode3DGizmo, node: Node3D) -> void:
	for c in node.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			var cs := c as CollisionShape3D
			var h := ((cs.shape as BoxShape3D).size) * 0.5
			var xf := cs.transform
			var corners := [Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z)]
			var lines := PackedVector3Array()
			for i in 4:
				lines.append(xf * (corners[i] as Vector3))
				lines.append(xf * (corners[(i + 1) % 4] as Vector3))
			gizmo.add_lines(lines, get_material("ledge", gizmo))


func _circle(center: Vector3, radius: float, segments: int = 32) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in segments:
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		out.append(center + Vector3(cos(a0), 0.0, sin(a0)) * radius)
		out.append(center + Vector3(cos(a1), 0.0, sin(a1)) * radius)
	return out

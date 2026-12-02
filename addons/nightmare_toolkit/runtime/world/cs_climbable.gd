class_name CSClimbable
extends Area3D
## Interactive climb collision. Add it to level objects (with a BoxShape3D child
## covering the ledge / top of the object). When a CharacterSystem jumps into it
## and its hands can reach the top edge, it grabs the ledge, places both hands on
## it (hand IK via the hand sockets) and can shimmy sideways and climb up.
##
## The ledge is the TOP edge of the box on the side facing the character.

@export var enabled := true
## The character can hang on this ledge.
@export var allow_hang := true
## The character can climb up onto the top.
@export var allow_climb_up := true
## The character can move sideways along the ledge while hanging.
@export var allow_shimmy := true
## Climbs up automatically right after grabbing (no input needed).
@export var auto_climb_up := false

@export_group("Animations (optional overrides)")
## Animation played while hanging here (empty = the character's "Hanging" state).
@export var hang_animation: StringName = &""
## Animation played while climbing up here (empty = the character's "Climbing" state).
@export var climb_animation: StringName = &""
## Climb duration for this ledge in seconds (0 = character setting / animation length).
@export var climb_time_override := 0.0

@export_group("Ledge")
## Moves the grab point down from the top of the box (e.g. for a lip).
@export var ledge_drop := 0.0
## Moves the climb-up end point further onto the top surface.
@export var top_inset := 0.35


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func _on_body_entered(body: Node3D) -> void:
	if body.has_method("_enter_climbable"):
		body.call("_enter_climbable", self)


func _on_body_exited(body: Node3D) -> void:
	if body.has_method("_exit_climbable"):
		body.call("_exit_climbable", self)


## The box that defines the ledge: {"xf": global Transform3D, "size": Vector3} or {}.
func get_box() -> Dictionary:
	for c in get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			var cs := c as CollisionShape3D
			return {"xf": cs.global_transform, "size": (cs.shape as BoxShape3D).size}
	return {}


## Ledge closest to `from_pos`:
## {point, normal, tangent, a, b, top_y, climb_point} (all global) or {} if no box.
## point = grab point on the top edge, normal = points away from the wall toward
## the character, a/b = ends of the edge, climb_point = where the climb ends.
func get_ledge(from_pos: Vector3) -> Dictionary:
	var box := get_box()
	if box.is_empty():
		return {}
	var xf: Transform3D = box.xf
	var half: Vector3 = (box.size as Vector3) * 0.5
	var p := xf.affine_inverse() * from_pos
	var use_x := absf(p.x) / maxf(half.x, 0.001) > absf(p.z) / maxf(half.z, 0.001)
	var n_local: Vector3
	var t_local: Vector3
	var local_point: Vector3
	var along_half: float
	if use_x:
		var sx := signf(p.x) if p.x != 0.0 else 1.0
		n_local = Vector3(sx, 0, 0)
		t_local = Vector3(0, 0, 1)
		along_half = half.z
		local_point = Vector3(sx * half.x, half.y, clampf(p.z, -half.z, half.z))
	else:
		var sz := signf(p.z) if p.z != 0.0 else 1.0
		n_local = Vector3(0, 0, sz)
		t_local = Vector3(1, 0, 0)
		along_half = half.x
		local_point = Vector3(clampf(p.x, -half.x, half.x), half.y, sz * half.z)
	var point := xf * local_point
	point.y -= ledge_drop
	var normal := Vector3(xf.basis * n_local)
	normal.y = 0.0
	normal = normal.normalized()
	var tangent := Vector3(xf.basis * t_local)
	tangent.y = 0.0
	tangent = tangent.normalized()
	var along := local_point.dot(t_local)
	var a := xf * (local_point - t_local * (along + along_half))
	var b := xf * (local_point + t_local * (along_half - along))
	a.y = point.y
	b.y = point.y
	return {
		"point": point, "normal": normal, "tangent": tangent, "a": a, "b": b,
		"top_y": point.y, "climb_point": point - normal * top_inset,
	}

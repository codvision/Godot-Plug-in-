@tool
extends RefCounted
## Monta as peças (componentes) de um CharacterSystem no editor.

const RT := "res://addons/nightmare_toolkit/runtime/"
const SCRIPT_PERSONAGEM := RT + "player/nt_personagem.gd"
const SCRIPT_CAMERA := RT + "camera/nt_camera.gd"
const SCRIPT_BEHAVIOR := RT + "behavior/nt_behavior_runner.gd"
const META_BUILT := &"nt_built"


static func scripted(base: Node, script_path: String, node_name: String) -> Node:
	base.set_script(load(script_path))
	base.name = node_name
	return base


static func make_collision() -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	cs.name = "Colisao"
	var s := CapsuleShape3D.new()
	s.radius = 0.3
	s.height = 1.2
	cs.shape = s
	cs.position.y = 0.6
	return cs


static func make_visual() -> Node3D:
	var visual := Node3D.new()
	visual.name = "Visual"
	var cap := CapsuleMesh.new()
	cap.radius = 0.3
	cap.height = 1.2
	visual.add_child(_mesh(cap, Color(0.95, 0.75, 0.1), Vector3(0, 0.6, 0), "Mesh"))
	var nose := BoxMesh.new()
	nose.size = Vector3(0.15, 0.15, 0.25)
	visual.add_child(_mesh(nose, Color(0.2, 0.2, 0.2), Vector3(0, 0.95, -0.3), "FacingMarker"))
	return visual


static func make_hold_point() -> Marker3D:
	var m := Marker3D.new()
	m.name = "PontoDeSegurar"
	m.position = Vector3(0, 0.9, -0.45)
	return m


static func make_animation_player() -> AnimationPlayer:
	var ap := AnimationPlayer.new()
	ap.name = "Animacoes"
	return ap


static func make_camera(target: Node) -> Camera3D:
	var cam := scripted(Camera3D.new(), SCRIPT_CAMERA, "Camera") as Camera3D
	cam.top_level = true
	cam.position = Vector3(0, 2.2, 7)
	cam.set("target", target)
	return cam


static func make_behavior() -> Node:
	var r := scripted(Node.new(), SCRIPT_BEHAVIOR, "Comportamento")
	r.set("graph", NTBehaviorGraph.create_starter())
	return r


## Monta o personagem completo. `ch` precisa estar na árvore.
static func build_default(ch: Node, scene_root: Node, with_camera: bool) -> void:
	var cs := make_collision()
	ch.add_child(cs, true)
	var visual := make_visual()
	ch.add_child(visual, true)
	var hold := make_hold_point()
	visual.add_child(hold, true)
	var ap := make_animation_player()
	ch.add_child(ap, true)
	if with_camera:
		ch.add_child(make_camera(ch), true)
	ch.add_child(make_behavior(), true)
	ch.set("collision_shape", cs)
	ch.set("visual_root", visual)
	ch.set("hold_point", hold)
	ch.set("animation_player", ap)
	for c in ch.get_children():
		own(c, scene_root)
	ch.set_meta(META_BUILT, true)


## Define o dono (para salvar na cena) sem quebrar cenas instanciadas (modelos .glb).
static func own(n: Node, scene_root: Node) -> void:
	if n == scene_root:
		pass
	else:
		n.owner = scene_root
	if n.scene_file_path != "" and n != scene_root:
		return
	for c in n.get_children():
		own(c, scene_root)


static func _mesh(mesh: PrimitiveMesh, color: Color, pos: Vector3, node_name: String) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = pos
	return mi

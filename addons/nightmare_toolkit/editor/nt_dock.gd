@tool
extends ScrollContainer
## Dock "Nightmare": cria blocos prontos do jogo com um clique (com desfazer),
## valida a cena procurando erros comuns e oferece ferramentas de level design.

const RT := "res://addons/nightmare_toolkit/runtime/"
const SCRIPTS := {
	"player": RT + "player/nt_player.gd",
	"camera": RT + "camera/nt_camera.gd",
	"camera_zone": RT + "camera/nt_camera_zone.gd",
	"enemy": RT + "enemy/nt_enemy.gd",
	"hiding": RT + "world/nt_hiding_spot.gd",
	"checkpoint": RT + "world/nt_checkpoint.gd",
	"kill": RT + "world/nt_kill_zone.gd",
	"trigger": RT + "world/nt_trigger.gd",
	"interact": RT + "world/nt_interactable.gd",
	"grab": RT + "world/nt_grabbable.gd",
	"noise": RT + "world/nt_noise_on_impact.gd",
	"behavior": RT + "behavior/nt_behavior_runner.gd",
}

var plugin  # EditorPlugin (plugin.gd)
var _report: ItemList
var _status: Label
var _mold_dialog: EditorFileDialog


func _init() -> void:
	name = "Nightmare"
	custom_minimum_size = Vector2(220, 0)
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(box)

	_header(box, "Criar na cena")
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	_btn(grid, "Jogador + Câmera", _create_player)
	_btn(grid, "Inimigo + Patrulha", _create_enemy)
	_btn(grid, "Zona de Câmera", _create_area.bind("camera_zone", "CameraZone", Vector3(6, 4, 4), Color(0.3, 0.7, 1, 0.15)))
	_btn(grid, "Esconderijo", _create_area.bind("hiding", "HidingSpot", Vector3(1.5, 0.8, 1.2), Color(0.3, 1, 0.4, 0.2)))
	_btn(grid, "Checkpoint", _create_checkpoint)
	_btn(grid, "Zona Mortal", _create_area.bind("kill", "KillZone", Vector3(4, 1, 4), Color(1, 0.1, 0.1, 0.2)))
	_btn(grid, "Gatilho (susto)", _create_area.bind("trigger", "Trigger", Vector3(2, 2, 2), Color(1, 0.6, 0.1, 0.2)))
	_btn(grid, "Interagível", _create_area.bind("interact", "Interactable", Vector3(0.6, 0.6, 0.6), Color(0.8, 0.4, 1, 0.25)))
	_btn(grid, "Caixa (arrastar)", _create_grabbable.bind(false))
	_btn(grid, "Objeto (carregar)", _create_grabbable.bind(true))
	_btn(grid, "Objeto barulhento", _create_noisy)

	_header(box, "Molde de Personagem")
	_btn(box, "Novo Molde de Personagem...", _ask_mold_path)
	_btn(box, "Adicionar Comportamento ao selecionado", _add_behavior_to_selected)

	_header(box, "Level design")
	_btn(box, "Encostar selecionados no chão", _snap_to_floor)
	_btn(box, "Alinhar profundidade (Z) ao jogador", _align_depth)

	_header(box, "Validação")
	_btn(box, "Validar cena atual", validate_scene)
	_report = ItemList.new()
	_report.custom_minimum_size = Vector2(0, 220)
	_report.auto_height = false
	_report.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_report.item_activated.connect(_on_report_activated)
	_report.tooltip_text = "Clique duplo para selecionar o nó"
	box.add_child(_report)

	_header(box, "Projeto")
	_btn(box, "Reinstalar ações de input", _reinstall_inputs)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.modulate = Color(1, 1, 1, 0.7)
	box.add_child(_status)


# --- UI helpers --------------------------------------------------------------

func _header(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.modulate = Color(0.85, 0.75, 1.0)
	parent.add_child(l)
	parent.add_child(HSeparator.new())


func _btn(parent: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	parent.add_child(b)


func _reinstall_inputs() -> void:
	plugin.install_input_actions(true)
	_set_status("Ações de input reinstaladas (reinicie o editor para vê-las no Mapa de Entrada).")


func _set_status(t: String) -> void:
	if _status:
		_status.text = t


# --- Construção de nós -------------------------------------------------------

func _scripted(base: Node, key: String, node_name: String) -> Node:
	base.set_script(load(SCRIPTS[key]))
	base.name = node_name
	return base


func _box_shape(size: Vector3, y_center := true) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	if y_center:
		cs.position.y = size.y * 0.5
	return cs


func _capsule(radius: float, height: float) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var s := CapsuleShape3D.new()
	s.radius = radius
	s.height = height
	cs.shape = s
	cs.position.y = height * 0.5
	return cs


func _mesh(mesh: Mesh, color: Color, y := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.mesh = mesh
	mi.material_override = mat
	mi.position.y = y
	return mi


## Monta o corpo padrão do jogador (colisão + visual provisório) dentro de `p`.
func _build_player_body(p: CharacterBody3D) -> Node3D:
	var cs := _capsule(0.3, 1.2)
	p.add_child(cs)
	var visual := Node3D.new()
	visual.name = "Visual"
	p.add_child(visual)
	var cap := CapsuleMesh.new()
	cap.radius = 0.3
	cap.height = 1.2
	visual.add_child(_mesh(cap, Color(0.95, 0.75, 0.1), 0.6))
	var nose := BoxMesh.new()
	nose.size = Vector3(0.15, 0.15, 0.25)
	var nm := _mesh(nose, Color(0.2, 0.2, 0.2), 0.95)
	nm.name = "FacingMarker"
	nm.position.z = -0.3
	visual.add_child(nm)
	p.set("visual_root", visual)
	p.set("collision_shape", cs)
	return visual


func _create_player() -> void:
	var p := _scripted(CharacterBody3D.new(), "player", "Player") as CharacterBody3D
	_build_player_body(p)

	var cam := _scripted(Camera3D.new(), "camera", "NTCamera") as Camera3D
	cam.position = Vector3(0, 2.2, 7)
	_commit([p, cam], "Criar jogador + câmera", func(): cam.set("target", p))


func _create_enemy() -> void:
	var e := _scripted(CharacterBody3D.new(), "enemy", "Enemy") as CharacterBody3D
	e.add_child(_capsule(0.45, 2.2))
	var cap := CapsuleMesh.new()
	cap.radius = 0.45
	cap.height = 2.2
	e.add_child(_mesh(cap, Color(0.35, 0.3, 0.28), 1.1))
	var agent := NavigationAgent3D.new()
	agent.name = "NavigationAgent3D"
	e.add_child(agent)
	var path := Path3D.new()
	path.name = "EnemyPatrol"
	var curve := Curve3D.new()
	curve.add_point(Vector3(-3, 0, 0))
	curve.add_point(Vector3(3, 0, 0))
	path.curve = curve
	_commit([e, path], "Criar inimigo", func(): e.set("patrol_path", path))


func _create_area(key: String, node_name: String, size: Vector3, color: Color) -> void:
	var a := _scripted(Area3D.new(), key, node_name) as Area3D
	a.add_child(_box_shape(size))
	if key == "hiding" or key == "interact":
		var m := BoxMesh.new()
		m.size = size
		a.add_child(_mesh(m, color, size.y * 0.5))
	_commit([a], "Criar " + node_name)


func _create_checkpoint() -> void:
	var a := _scripted(Area3D.new(), "checkpoint", "Checkpoint") as Area3D
	a.add_child(_box_shape(Vector3(1, 2.5, 4)))
	var spawn := Marker3D.new()
	spawn.name = "SpawnPoint"
	a.add_child(spawn)
	a.set("spawn_point", spawn)
	_commit([a], "Criar checkpoint")


func _create_grabbable(carry: bool) -> void:
	var size := Vector3(0.25, 0.25, 0.25) if carry else Vector3(0.9, 0.9, 0.9)
	var b := _scripted(RigidBody3D.new(), "grab", "Carryable" if carry else "Crate") as RigidBody3D
	b.mass = 1.0 if carry else 15.0
	b.add_child(_box_shape(size))
	var m := BoxMesh.new()
	m.size = size
	b.add_child(_mesh(m, Color(0.55, 0.4, 0.25), size.y * 0.5))
	b.set("mode", 1 if carry else 0)
	b.set("speed_scale", 0.85 if carry else 0.5)
	_commit([b], "Criar objeto agarrável")


func _create_noisy() -> void:
	var b := RigidBody3D.new()
	b.name = "NoisyBottle"
	b.mass = 0.5
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var s := CylinderShape3D.new()
	s.radius = 0.08
	s.height = 0.35
	cs.shape = s
	cs.position.y = 0.175
	b.add_child(cs)
	var m := CylinderMesh.new()
	m.top_radius = 0.05
	m.bottom_radius = 0.08
	m.height = 0.35
	b.add_child(_mesh(m, Color(0.2, 0.5, 0.3), 0.175))
	var n := _scripted(Node.new(), "noise", "NoiseOnImpact")
	b.add_child(n)
	_commit([b], "Criar objeto barulhento")


func _commit(nodes: Array, label: String, after_add: Callable = Callable()) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		_set_status("Abra uma cena 3D primeiro.")
		for n in nodes:
			n.free()
		return
	var parent := _target_parent(root)
	var pos := _spawn_position(root)
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	ur.create_action("Nightmare: " + label)
	for i in nodes.size():
		var n: Node = nodes[i]
		if n is Node3D:
			var p := pos
			if n is Camera3D:
				p += Vector3(0, 2.2, 7)
			if parent is Node3D:
				n.transform.origin = (parent as Node3D).global_transform.affine_inverse() * p
			else:
				n.transform.origin = p
		ur.add_do_method(parent, "add_child", n, true)
		ur.add_do_method(self, "_own", n, root)
		ur.add_do_reference(n)
		ur.add_undo_method(parent, "remove_child", n)
	if after_add.is_valid():
		ur.add_do_method(self, "_call", after_add)
	ur.commit_action()
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(nodes[0])
	_set_status("Criado: " + label)


func _call(c: Callable) -> void:
	c.call()


func _own(n: Node, owner_node: Node) -> void:
	n.owner = owner_node
	for c in n.get_children():
		_own(c, owner_node)


func _target_parent(root: Node) -> Node:
	var sel := EditorInterface.get_selection().get_selected_nodes()
	if sel.size() == 1:
		var s: Node = sel[0]
		# só usa como pai se for um "organizador" (Node3D puro, sem script)
		if s.get_class() == "Node3D" and s.get_script() == null and (s == root or root.is_ancestor_of(s)):
			return s
	return root


func _spawn_position(root: Node) -> Vector3:
	var vp := EditorInterface.get_editor_viewport_3d(0)
	var cam: Camera3D = vp.get_camera_3d() if vp else null
	if cam == null:
		return Vector3.ZERO
	var from := cam.global_position
	var to := from - cam.global_basis.z * 50.0
	if root is Node3D:
		var hit := _ray(root as Node3D, from, to)
		if not hit.is_empty():
			return hit.position
	var p := from - cam.global_basis.z * 6.0
	p.y = 0.0
	return p


func _ray(world_node: Node3D, from: Vector3, to: Vector3, exclude: Array[RID] = []) -> Dictionary:
	var w := world_node.get_world_3d()
	if w == null or w.direct_space_state == null:
		return {}
	var q := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, exclude)
	return w.direct_space_state.intersect_ray(q)


# --- Molde de Personagem -----------------------------------------------------

func _ask_mold_path() -> void:
	if _mold_dialog == null:
		_mold_dialog = EditorFileDialog.new()
		_mold_dialog.access = EditorFileDialog.ACCESS_RESOURCES
		_mold_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
		_mold_dialog.title = "Onde salvar o novo personagem?"
		_mold_dialog.add_filter("*.tscn", "Cena de personagem")
		_mold_dialog.current_file = "meu_personagem.tscn"
		_mold_dialog.file_selected.connect(_create_mold)
		EditorInterface.get_base_control().add_child(_mold_dialog)
	_mold_dialog.popup_centered_ratio(0.6)


## Cria uma cena .tscn reutilizável com o personagem completo: corpo, visual,
## animações, ponto de segurar, câmera própria e Grafo de Comportamento.
func _create_mold(path: String) -> void:
	var root := _scripted(CharacterBody3D.new(), "player", path.get_file().get_basename().to_pascal_case()) as CharacterBody3D
	var visual := _build_player_body(root)
	var hold := Marker3D.new()
	hold.name = "HoldPoint"
	hold.position = Vector3(0, 0.9, -0.45)
	visual.add_child(hold)
	var anim := AnimationPlayer.new()
	anim.name = "AnimationPlayer"
	root.add_child(anim)
	var cam := _scripted(Camera3D.new(), "camera", "Camera") as Camera3D
	cam.top_level = true
	cam.position = Vector3(0, 2.2, 7)
	root.add_child(cam)
	var runner := _scripted(Node.new(), "behavior", "Comportamento")
	root.add_child(runner)

	# Entra na árvore temporariamente para as referências entre nós serem salvas certinho.
	var holder := Node.new()
	EditorInterface.get_base_control().add_child(holder)
	holder.add_child(root)
	root.set("animation_player", anim)
	root.set("hold_point", hold)
	cam.set("target", root)
	runner.set("graph", NTBehaviorGraph.create_starter())
	for c in root.get_children():
		_own(c, root)
	var ps := PackedScene.new()
	var err := ps.pack(root)
	holder.remove_child(root)
	holder.queue_free()
	root.free()
	if err != OK or ResourceSaver.save(ps, path) != OK:
		_set_status("Erro ao salvar o molde em " + path)
		return
	EditorInterface.get_resource_filesystem().update_file(path)
	EditorInterface.open_scene_from_path(path)
	_set_status("Molde criado: %s. Arraste-o do Sistema de Arquivos para a sua fase." % path)


func _add_behavior_to_selected() -> void:
	var root := EditorInterface.get_edited_scene_root()
	var sel := EditorInterface.get_selection().get_selected_nodes()
	if root == null or sel.size() != 1:
		_set_status("Selecione um nó (ex.: o personagem).")
		return
	var target: Node = sel[0]
	var runner := _scripted(Node.new(), "behavior", "Comportamento")
	runner.set("graph", NTBehaviorGraph.create_starter())
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	ur.create_action("Nightmare: adicionar Comportamento")
	ur.add_do_method(target, "add_child", runner, true)
	ur.add_do_method(self, "_own", runner, root)
	ur.add_do_reference(runner)
	ur.add_undo_method(target, "remove_child", runner)
	ur.commit_action()
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(runner)
	_set_status("Comportamento adicionado. Veja o painel \"Comportamento\" embaixo.")


# --- Level design ------------------------------------------------------------

func _snap_to_floor() -> void:
	var sel := EditorInterface.get_selection().get_transformable_selected_nodes()
	if sel.is_empty():
		_set_status("Selecione nós 3D.")
		return
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	ur.create_action("Nightmare: encostar no chão")
	var moved := 0
	for n in sel:
		if not n is Node3D:
			continue
		var n3 := n as Node3D
		var exclude: Array[RID] = []
		_collect_rids(n3, exclude)
		var from := n3.global_position + Vector3.UP * 0.5
		var hit := _ray(n3, from, from + Vector3.DOWN * 100.0, exclude)
		if hit.is_empty():
			continue
		var gp := n3.global_position
		gp.y = hit.position.y
		ur.add_do_property(n3, "global_position", gp)
		ur.add_undo_property(n3, "global_position", n3.global_position)
		moved += 1
	ur.commit_action()
	_set_status("%d nó(s) encostados no chão." % moved)


func _collect_rids(n: Node, out: Array[RID]) -> void:
	if n is CollisionObject3D:
		out.append((n as CollisionObject3D).get_rid())
	for c in n.get_children():
		_collect_rids(c, out)


func _align_depth() -> void:
	var root := EditorInterface.get_edited_scene_root()
	var player := _find_first(root, func(n): return n is NTPlayer) as Node3D
	if player == null:
		_set_status("Nenhum NTPlayer na cena.")
		return
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	ur.create_action("Nightmare: alinhar profundidade")
	for n in EditorInterface.get_selection().get_transformable_selected_nodes():
		if n is Node3D and n != player:
			var gp: Vector3 = n.global_position
			gp.z = player.global_position.z
			ur.add_do_property(n, "global_position", gp)
			ur.add_undo_property(n, "global_position", n.global_position)
	ur.commit_action()
	_set_status("Selecionados alinhados em Z = %.2f" % player.global_position.z)


# --- Validação ---------------------------------------------------------------

enum Level { OK, INFO, WARN, ERROR }


func validate_scene() -> void:
	_report.clear()
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		_add(Level.ERROR, "Nenhuma cena aberta.", null)
		return
	var all: Array[Node] = []
	_collect(root, all)

	if not ProjectSettings.has_setting("autoload/NTGame") or not ProjectSettings.has_setting("autoload/NTNoise"):
		_add(Level.ERROR, "Autoloads NTGame/NTNoise ausentes. Desative e reative o plugin.", null)
	if not InputMap.has_action("nt_jump") and not ProjectSettings.has_setting("input/nt_jump"):
		_add(Level.ERROR, "Ações de input nt_* ausentes. Use 'Reinstalar ações de input'.", null)

	var players := all.filter(func(n): return n is NTPlayer)
	var cams := all.filter(func(n): return n is NTCamera)
	var enemies := all.filter(func(n): return n is NTEnemy)
	var has_nav := all.any(func(n): return n is NavigationRegion3D)

	if players.is_empty():
		_add(Level.WARN, "Cena sem NTPlayer (ok se for uma sala instanciada).", null)
	elif players.size() > 1:
		for p in players:
			_add(Level.ERROR, "Mais de um NTPlayer na cena.", p)
	if cams.size() > 1:
		for c in cams:
			_add(Level.WARN, "Mais de uma NTCamera na cena (o molde já traz câmera própria?).", c)
	for n in all:
		if n is NTBehaviorRunner and n.get("graph") == null:
			_add(Level.WARN, "Comportamento sem grafo: selecione-o e crie um no painel inferior.", n)
	if not players.is_empty() and cams.is_empty():
		_add(Level.WARN, "Sem NTCamera: o jogador não terá câmera de acompanhamento.", null)
	if not players.is_empty() and not all.any(func(n): return n is NTCheckpoint):
		_add(Level.INFO, "Nenhum checkpoint: o respawn será no ponto inicial.", null)
	if not all.any(func(n): return n is WorldEnvironment):
		_add(Level.INFO, "Sem WorldEnvironment: considere névoa volumétrica para o clima.", null)

	for p in players:
		if p.get("collision_shape") == null and not p.get_children().any(func(c): return c is CollisionShape3D):
			_add(Level.ERROR, "NTPlayer sem CollisionShape3D.", p)

	for e in enemies:
		if e.get("use_navigation") and not has_nav:
			_add(Level.WARN, "Inimigo usa navegação mas não há NavigationRegion3D (vai andar em linha reta).", e)
		if e.get("start_state") == NTEnemy.State.PATROL and e.get("patrol_path") == null:
			_add(Level.WARN, "Inimigo em PATROL sem patrol_path: ficará parado.", e)

	for n in all:
		if n is Area3D and (n is NTCameraZone or n is NTHidingSpot or n is NTCheckpoint or n is NTKillZone or n is NTTrigger or n is NTInteractable):
			if not _has_shape(n):
				_add(Level.ERROR, "%s sem CollisionShape3D com shape." % n.get_script().get_global_name(), n)
			elif not (n is NTInteractable):
				for p in players:
					if (n as Area3D).collision_mask & (p as CollisionObject3D).collision_layer == 0:
						_add(Level.ERROR, "Collision mask não inclui a layer do jogador: não vai detectá-lo.", n)
		if n is NTInteractable and n.get("animation_name") != &"" and n.get("animation_player") == null:
			_add(Level.WARN, "animation_name definido mas sem animation_player.", n)
		if n is NTTrigger and n.get("target_method") != &"" and n.get("target_node") == null:
			_add(Level.WARN, "target_method definido mas sem target_node.", n)
		if n is NTGrabbable and not _has_shape(n):
			_add(Level.ERROR, "NTGrabbable sem CollisionShape3D.", n)

	var ids := {}
	for n in all:
		if n is NTCheckpoint:
			var id: StringName = n.get("checkpoint_id")
			if id != &"" and ids.has(id):
				_add(Level.ERROR, "checkpoint_id duplicado: %s" % id, n)
			ids[id] = true

	if _report.item_count == 0:
		_add(Level.OK, "Tudo certo! Nenhum problema encontrado.", null)
	_set_status("Validação: %d item(ns)." % _report.item_count)


func _add(level: int, msg: String, node: Node) -> void:
	var icons := ["StatusSuccess", "NodeInfo", "StatusWarning", "StatusError"]
	var icon: Texture2D = null
	if EditorInterface.get_editor_theme().has_icon(icons[level], "EditorIcons"):
		icon = EditorInterface.get_editor_theme().get_icon(icons[level], "EditorIcons")
	var text := msg if node == null else "[%s] %s" % [node.name, msg]
	var idx := _report.add_item(text, icon)
	var root := EditorInterface.get_edited_scene_root()
	if node and root:
		_report.set_item_metadata(idx, root.get_path_to(node))
		_report.set_item_tooltip(idx, str(root.get_path_to(node)))


func _on_report_activated(idx: int) -> void:
	var path: Variant = _report.get_item_metadata(idx)
	var root := EditorInterface.get_edited_scene_root()
	if path == null or root == null:
		return
	var n := root.get_node_or_null(path)
	if n:
		EditorInterface.get_selection().clear()
		EditorInterface.get_selection().add_node(n)
		EditorInterface.edit_node(n)


func _has_shape(n: Node) -> bool:
	for c in n.get_children():
		if (c is CollisionShape3D and c.shape != null) or c is CollisionPolygon3D:
			return true
	return false


func _collect(n: Node, out: Array[Node]) -> void:
	out.append(n)
	for c in n.get_children():
		_collect(c, out)


func _find_first(n: Node, pred: Callable) -> Node:
	if n == null:
		return null
	if pred.call(n):
		return n
	for c in n.get_children():
		var r := _find_first(c, pred)
		if r:
			return r
	return null

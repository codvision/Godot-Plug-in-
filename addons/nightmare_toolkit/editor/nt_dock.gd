@tool
extends ScrollContainer
## "Nightmare" dock: creates ready-made game pieces with one click (undoable),
## validates the scene for common mistakes and offers level design tools.

const RT := "res://addons/nightmare_toolkit/runtime/"
const SCRIPTS := {
	"camera": RT + "camera/nt_camera.gd",
	"enemy": RT + "enemy/nt_enemy.gd",
	"behavior": RT + "behavior/nt_behavior_runner.gd",
	"personagem": RT + "player/nt_personagem.gd",
	"climbable": RT + "world/cs_climbable.gd",
}

const Builder := preload("res://addons/nightmare_toolkit/editor/nt_character_builder.gd")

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

	_header(box, "Create in Scene")
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	_btn(grid, "Character System", _create_personagem)
	_btn(grid, "Enemy + Patrol", _create_enemy)
	_btn(grid, "Camera (CSCamera)", _create_camera)
	_btn(grid, "Climbable Ledge", _create_climbable)

	_header(box, "Character Template")
	_btn(box, "New Character Template...", _ask_mold_path)
	_btn(box, "Add Behavior to Selected", _add_behavior_to_selected)

	_header(box, "Level design")
	_btn(box, "Snap Selected to Floor", _snap_to_floor)
	_btn(box, "Align Depth (Z) to Player", _align_depth)

	_header(box, "Validation")
	_btn(box, "Validate Current Scene", validate_scene)
	_report = ItemList.new()
	_report.custom_minimum_size = Vector2(0, 220)
	_report.auto_height = false
	_report.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_report.item_activated.connect(_on_report_activated)
	_report.tooltip_text = "Double click to select the node"
	box.add_child(_report)

	_header(box, "Project")
	_btn(box, "Reinstall Input Actions", _reinstall_inputs)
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
	_set_status("Input actions reinstalled (restart the editor to see them in the Input Map).")


func _set_status(t: String) -> void:
	if _status:
		_status.text = t


# --- Node building -----------------------------------------------------------

func _scripted(base: Node, key: String, node_name: String) -> Node:
	base.set_script(load(SCRIPTS[key]))
	base.name = node_name
	return base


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


## Creates a CharacterSystem: it builds itself (via the plugin) when it enters the scene.
func _create_personagem() -> void:
	var p := _scripted(CharacterBody3D.new(), "personagem", "CharacterSystem")
	_commit([p], "Create configurable character")
	_set_status("Character created! Double-click it in the Scene dock to open the Configurator.")


## Interactive climb collision: place it on the ledge (box top = ledge height).
func _create_climbable() -> void:
	var a := _scripted(Area3D.new(), "climbable", "ClimbableLedge") as Area3D
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 0.6, 1.0)
	cs.shape = box
	cs.position.y = -0.3  # the top of the box is at the node position
	a.add_child(cs)
	_commit([a], "Create climbable ledge")
	_set_status("Climbable ledge created. Move it so the TOP of the box sits on the ledge edge (the yellow line).")


func _create_camera() -> void:
	var cam := _scripted(Camera3D.new(), "camera", "CSCamera") as Camera3D
	_commit([cam], "Create camera")
	_set_status("Camera created. It finds the CharacterSystem by itself when the game runs.")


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
	_commit([e, path], "Create enemy", func(): e.set("patrol_path", path))


func _commit(nodes: Array, label: String, after_add: Callable = Callable()) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		_set_status("Open a 3D scene first.")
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
	_set_status("Created: " + label)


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
		# only use it as parent if it is an "organizer" (plain Node3D without script)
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


# --- Character Template ------------------------------------------------------

func _ask_mold_path() -> void:
	if _mold_dialog == null:
		_mold_dialog = EditorFileDialog.new()
		_mold_dialog.access = EditorFileDialog.ACCESS_RESOURCES
		_mold_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
		_mold_dialog.title = "Where to save the new character?"
		_mold_dialog.add_filter("*.tscn", "Character scene")
		_mold_dialog.current_file = "my_character.tscn"
		_mold_dialog.file_selected.connect(_create_mold)
		EditorInterface.get_base_control().add_child(_mold_dialog)
	_mold_dialog.popup_centered_ratio(0.6)


## Creates a reusable .tscn scene with a complete CharacterSystem
## (body, visual, animations, camera and Behavior).
func _create_mold(path: String) -> void:
	var root := _scripted(CharacterBody3D.new(), "personagem", path.get_file().get_basename().to_pascal_case()) as CharacterBody3D
	# Temporarily enters the tree so node references are saved correctly.
	var holder := Node.new()
	EditorInterface.get_base_control().add_child(holder)
	holder.add_child(root)
	if root.get_child_count() == 0:
		Builder.build_default(root, root, true)
	var ps := PackedScene.new()
	var err := ps.pack(root)
	holder.remove_child(root)
	holder.queue_free()
	root.free()
	if err != OK or ResourceSaver.save(ps, path) != OK:
		_set_status("Error saving the template to " + path)
		return
	EditorInterface.get_resource_filesystem().update_file(path)
	EditorInterface.open_scene_from_path(path)
	_set_status("Template created: %s. Double-click the character to configure it, then drag the file into your level." % path)


func _add_behavior_to_selected() -> void:
	var root := EditorInterface.get_edited_scene_root()
	var sel := EditorInterface.get_selection().get_selected_nodes()
	if root == null or sel.size() != 1:
		_set_status("Select a node (e.g. the character).")
		return
	var target: Node = sel[0]
	var runner := _scripted(Node.new(), "behavior", "Comportamento")
	runner.set("graph", NTBehaviorGraph.create_starter())
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	ur.create_action("Nightmare: add Behavior")
	ur.add_do_method(target, "add_child", runner, true)
	ur.add_do_method(self, "_own", runner, root)
	ur.add_do_reference(runner)
	ur.add_undo_method(target, "remove_child", runner)
	ur.commit_action()
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(runner)
	_set_status("Behavior added. See the \"Behavior\" bottom panel.")


# --- Level design ------------------------------------------------------------

func _snap_to_floor() -> void:
	var sel := EditorInterface.get_selection().get_transformable_selected_nodes()
	if sel.is_empty():
		_set_status("Select 3D nodes.")
		return
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	ur.create_action("Nightmare: snap to floor")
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
	_set_status("%d node(s) snapped to the floor." % moved)


func _collect_rids(n: Node, out: Array[RID]) -> void:
	if n is CollisionObject3D:
		out.append((n as CollisionObject3D).get_rid())
	for c in n.get_children():
		_collect_rids(c, out)


func _align_depth() -> void:
	var root := EditorInterface.get_edited_scene_root()
	var player := _find_first(root, func(n): return n is CharacterSystem) as Node3D
	if player == null:
		_set_status("No CharacterSystem in the scene.")
		return
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	ur.create_action("Nightmare: align depth")
	for n in EditorInterface.get_selection().get_transformable_selected_nodes():
		if n is Node3D and n != player:
			var gp: Vector3 = n.global_position
			gp.z = player.global_position.z
			ur.add_do_property(n, "global_position", gp)
			ur.add_undo_property(n, "global_position", n.global_position)
	ur.commit_action()
	_set_status("Selected nodes aligned at Z = %.2f" % player.global_position.z)


# --- Validation --------------------------------------------------------------

enum Level { OK, INFO, WARN, ERROR }


func validate_scene() -> void:
	_report.clear()
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		_add(Level.ERROR, "No scene open.", null)
		return
	var all: Array[Node] = []
	_collect(root, all)

	if not ProjectSettings.has_setting("autoload/NTGame") or not ProjectSettings.has_setting("autoload/NTNoise"):
		_add(Level.ERROR, "NTGame/NTNoise autoloads missing. Disable and re-enable the plugin.", null)
	if not InputMap.has_action("nt_jump") and not ProjectSettings.has_setting("input/nt_jump"):
		_add(Level.ERROR, "nt_* input actions missing. Use 'Reinstall Input Actions'.", null)

	var players := all.filter(func(n): return n is CharacterSystem)
	var cams := all.filter(func(n): return n is CSCamera)
	var enemies := all.filter(func(n): return n is NTEnemy)
	var has_nav := all.any(func(n): return n is NavigationRegion3D)

	if players.is_empty():
		_add(Level.WARN, "Scene without a CharacterSystem (fine if it is an instanced room).", null)
	elif players.size() > 1:
		for p in players:
			_add(Level.ERROR, "More than one CharacterSystem in the scene.", p)
	if cams.size() > 1:
		for c in cams:
			_add(Level.WARN, "More than one CSCamera in the scene (the template already has its own camera?).", c)
	for n in all:
		if n is NTBehaviorRunner and n.get("graph") == null:
			_add(Level.WARN, "Behavior without a graph: select it and create one in the bottom panel.", n)
	if not players.is_empty() and cams.is_empty():
		_add(Level.WARN, "No CSCamera: the player will have no follow camera.", null)
	if not all.any(func(n): return n is WorldEnvironment):
		_add(Level.INFO, "No WorldEnvironment: consider volumetric fog for atmosphere.", null)

	for p in players:
		if p.get("collision_shape") == null and not p.get_children().any(func(c): return c is CollisionShape3D):
			_add(Level.ERROR, "Character without CollisionShape3D.", p)

	for e in enemies:
		if e.get("use_navigation") and not has_nav:
			_add(Level.WARN, "Enemy uses navigation but there is no NavigationRegion3D (it will walk in straight lines).", e)
		if e.get("start_state") == NTEnemy.State.PATROL and e.get("patrol_path") == null:
			_add(Level.WARN, "Enemy in PATROL without patrol_path: it will stand still.", e)

	for n in all:
		if n is CSClimbable:
			var has_box := false
			for c in n.get_children():
				if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
					has_box = true
			if not has_box:
				_add(Level.ERROR, "CSClimbable needs a CollisionShape3D with a BoxShape3D (its top edge is the ledge).", n)
			for p in players:
				if (n as Area3D).collision_mask & (p as CollisionObject3D).collision_layer == 0:
					_add(Level.ERROR, "CSClimbable collision mask doesn't include the character layer: it won't detect it.", n)

	if _report.item_count == 0:
		_add(Level.OK, "All good! No problems found.", null)
	_set_status("Validation: %d item(s)." % _report.item_count)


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

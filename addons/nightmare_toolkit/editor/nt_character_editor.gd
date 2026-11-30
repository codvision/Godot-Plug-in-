@tool
extends Window
## Janela "Configurador de Personagem": abre com 2 cliques num NTPersonagem.
## Esquerda: componentes. Centro: visualização 3D e Comportamento (blocos).
## Direita: detalhes (velocidades, pulo, sons, animações, câmera...).

const Builder := preload("res://addons/nightmare_toolkit/editor/nt_character_builder.gd")
const GraphEditorScript := preload("res://addons/nightmare_toolkit/editor/nt_graph_editor.gd")

const STATES := ["IDLE", "WALK", "RUN", "CROUCH", "AIR", "HANG", "CLIMB", "GRAB", "DEAD"]
const STATE_LABELS := {
	"IDLE": "Parado", "WALK": "Andando", "RUN": "Correndo", "CROUCH": "Agachado",
	"AIR": "No ar", "HANG": "Pendurado", "CLIMB": "Subindo", "GRAB": "Segurando", "DEAD": "Morto",
}

## [título, [[propriedade, rótulo, min, max, passo] ou [propriedade, rótulo] para sim/não]]
const FIELDS := [
	["Movimento", [
		["walk_speed", "Velocidade andando", 0.0, 20.0, 0.1],
		["run_speed", "Velocidade correndo", 0.0, 20.0, 0.1],
		["crouch_speed", "Velocidade agachado", 0.0, 10.0, 0.1],
		["acceleration", "Aceleração", 0.0, 100.0, 0.5],
		["turn_speed", "Rapidez para virar", 0.0, 50.0, 0.5],
		["allow_depth_movement", "Andar em profundidade (W/S)"],
	]],
	["Pulo", [
		["jump_velocity", "Força do pulo", 0.0, 20.0, 0.1],
		["fall_gravity_multiplier", "Peso na queda", 0.5, 5.0, 0.05],
		["coyote_time", "Tolerância na beirada (s)", 0.0, 0.5, 0.01],
		["jump_buffer_time", "Pulo antecipado (s)", 0.0, 0.5, 0.01],
		["lethal_fall_speed", "Queda mortal (0 = desligado)", 0.0, 40.0, 0.5],
	]],
	["Agachar", [
		["crouch_height_scale", "Altura agachado (%)", 0.2, 1.0, 0.05],
		["crouch_is_toggle", "Apertar uma vez para agachar"],
	]],
	["Bordas", [
		["ledge_grab_enabled", "Agarrar bordas"],
		["hang_offset", "Altura das mãos", 0.3, 3.0, 0.05],
		["climb_time", "Tempo para subir (s)", 0.1, 3.0, 0.05],
	]],
	["Interação", [
		["interact_radius", "Alcance para pegar/usar", 0.2, 3.0, 0.05],
	]],
	["Barulho (inimigos ouvem)", [
		["walk_noise_radius", "Andando (m)", 0.0, 30.0, 0.5],
		["run_noise_radius", "Correndo (m)", 0.0, 30.0, 0.5],
		["crouch_noise_radius", "Agachado (m)", 0.0, 30.0, 0.5],
		["land_noise_radius", "Aterrissando (m)", 0.0, 30.0, 0.5],
	]],
]

const SOUND_FIELDS := [
	["footstep_sound", "Passo"],
	["jump_sound", "Pulo"],
	["land_sound", "Aterrissar"],
	["death_sound", "Morte"],
]

const CAMERA_FIELDS := [
	["default_fov", "Campo de visão", 10.0, 120.0, 0.5],
	["follow_smoothing", "Suavidade ao seguir", 0.1, 20.0, 0.1],
	["look_ahead", "Olhar à frente", 0.0, 5.0, 0.1],
	["sway_amount", "Balanço (câmera na mão)", 0.0, 2.0, 0.05],
]

## [chave, texto do botão]
const COMPONENTS := [
	["colisao", "Colisão"],
	["visual", "Visual"],
	["animacao", "Animações"],
	["segurar", "Ponto de Segurar"],
	["camera", "Câmera"],
	["comportamento", "Comportamento"],
]

var plugin  # EditorPlugin

var _ch: Node
var _comp_tree: Tree
var _add_box: HFlowContainer
var _details: VBoxContainer
var _tabs: TabContainer
var _graph_editor: Control
var _preview_vp: SubViewport
var _preview_pivot: Node3D
var _preview_cam: Camera3D
var _preview_target := Vector3(0, 0.6, 0)
var _orbit := Vector2(0.6, 0.25)
var _zoom := 3.5
var _dragging := false
var _model_dialog: EditorFileDialog
var _status: Label


func _init() -> void:
	title = "Configurador de Personagem"
	size = Vector2i(1300, 780)
	min_size = Vector2i(900, 540)
	transient = true
	exclusive = false
	visible = false
	close_requested.connect(hide)

	var bg := Panel.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 8)
	add_child(margin)
	var outer := VBoxContainer.new()
	margin.add_child(outer)

	# Barra superior
	var bar := HBoxContainer.new()
	outer.add_child(bar)
	var refresh := Button.new()
	refresh.text = "↻ Atualizar"
	refresh.pressed.connect(refresh_all)
	bar.add_child(refresh)
	var insp := Button.new()
	insp.text = "Ver tudo no Inspetor"
	insp.pressed.connect(_show_in_inspector)
	bar.add_child(insp)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.modulate = Color(1, 1, 1, 0.6)
	bar.add_child(_status)
	var close := Button.new()
	close.text = "Fechar"
	close.pressed.connect(hide)
	bar.add_child(close)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(split)

	# Esquerda: componentes
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 250
	split.add_child(left)
	_section(left, "Componentes")
	_comp_tree = Tree.new()
	_comp_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_comp_tree.item_activated.connect(_on_comp_activated)
	_comp_tree.tooltip_text = "Clique 2 vezes para selecionar o nó no editor"
	left.add_child(_comp_tree)
	_section(left, "Adicionar componente")
	_add_box = HFlowContainer.new()
	left.add_child(_add_box)
	_section(left, "Modelo 3D")
	var model_btn := Button.new()
	model_btn.text = "Trocar Modelo 3D (.glb, .fbx...)"
	model_btn.pressed.connect(_ask_model)
	left.add_child(model_btn)

	var split2 := HSplitContainer.new()
	split2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(split2)

	# Centro: abas
	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split2.add_child(_tabs)
	_tabs.add_child(_make_preview())
	_graph_editor = GraphEditorScript.new()
	_graph_editor.name = "Comportamento"
	_tabs.add_child(_graph_editor)

	# Direita: detalhes
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 360
	split2.add_child(right)
	_section(right, "Detalhes")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_details = VBoxContainer.new()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_details)


# --- Abrir -------------------------------------------------------------------

func open(ch: Node) -> void:
	_ch = ch
	_graph_editor.set("plugin", plugin)
	title = "Configurador de Personagem — %s" % ch.name
	refresh_all()
	if visible:
		grab_focus()
	else:
		popup_centered()


func refresh_all() -> void:
	if not _valid():
		_status.text = "O personagem não existe mais na cena."
		return
	_refresh_components()
	_refresh_details()
	_refresh_preview()
	_refresh_graph()
	_status.text = "Editando: %s" % _ch.name


func _show_in_inspector() -> void:
	if _valid():
		EditorInterface.edit_node(_ch)


func _valid() -> bool:
	return _ch != null and is_instance_valid(_ch) and _ch.is_inside_tree()


# --- Componentes -------------------------------------------------------------

func _refresh_components() -> void:
	_comp_tree.clear()
	var root_item := _comp_tree.create_item()
	root_item.set_text(0, "%s (Personagem)" % _ch.name)
	root_item.set_icon(0, _icon_for(_ch))
	root_item.set_metadata(0, _ch.get_path())
	_add_tree_items(_ch, root_item)

	for c in _add_box.get_children():
		_add_box.remove_child(c)
		c.queue_free()
	var missing := 0
	for comp in COMPONENTS:
		if _has_component(comp[0]):
			continue
		var b := Button.new()
		b.text = "+ " + comp[1]
		b.pressed.connect(_add_component.bind(comp[0]))
		_add_box.add_child(b)
		missing += 1
	if missing == 0:
		var l := Label.new()
		l.text = "Todos os componentes já estão no personagem."
		l.modulate = Color(1, 1, 1, 0.5)
		_add_box.add_child(l)


func _add_tree_items(n: Node, parent_item: TreeItem) -> void:
	for c in n.get_children():
		var item := _comp_tree.create_item(parent_item)
		var desc := _describe(c)
		item.set_text(0, String(c.name) + ("  — " + desc if desc != "" else ""))
		item.set_icon(0, _icon_for(c))
		item.set_metadata(0, c.get_path())
		if c.scene_file_path == "":
			_add_tree_items(c, item)


func _describe(n: Node) -> String:
	if n == _ch.get("visual_root"):
		return "aparência"
	if n == _ch.get("collision_shape"):
		return "colisão"
	if n == _ch.get("animation_player"):
		return "animações"
	if n == _ch.get("hold_point"):
		return "onde segura objetos"
	if n is NTCamera:
		return "câmera"
	if n is NTBehaviorRunner:
		return "lógica em blocos"
	if n.scene_file_path != "":
		return "modelo 3D"
	return ""


func _icon_for(n: Node) -> Texture2D:
	var editor_theme := EditorInterface.get_editor_theme()
	var script: Script = n.get_script()
	if script and script.resource_path.ends_with("nt_personagem.gd"):
		return load("res://addons/nightmare_toolkit/icons/personagem.svg")
	var cls := n.get_class()
	if editor_theme.has_icon(cls, "EditorIcons"):
		return editor_theme.get_icon(cls, "EditorIcons")
	return null


func _on_comp_activated() -> void:
	var item := _comp_tree.get_selected()
	if item == null:
		return
	var n := get_tree().root.get_node_or_null(item.get_metadata(0))
	if n:
		EditorInterface.edit_node(n)


func _has_component(key: String) -> bool:
	match key:
		"colisao":
			return _ch.get("collision_shape") != null or _ch.get_children().any(func(c): return c is CollisionShape3D)
		"visual":
			return _ch.get("visual_root") != null
		"animacao":
			return _ch.get("animation_player") != null
		"segurar":
			return _ch.get("hold_point") != null
		"camera":
			return _ch.get_children().any(func(c): return c is NTCamera)
		"comportamento":
			return _find_runner() != null
	return false


func _add_component(key: String) -> void:
	if not _valid():
		return
	var root := EditorInterface.get_edited_scene_root()
	var parent: Node = _ch
	var node: Node
	var prop := ""
	match key:
		"colisao":
			node = Builder.make_collision()
			prop = "collision_shape"
		"visual":
			node = Builder.make_visual()
			prop = "visual_root"
		"animacao":
			node = Builder.make_animation_player()
			prop = "animation_player"
		"segurar":
			node = Builder.make_hold_point()
			prop = "hold_point"
			var vis = _ch.get("visual_root")
			if vis is Node:
				parent = vis
		"camera":
			node = Builder.make_camera(_ch)
		"comportamento":
			node = Builder.make_behavior()
	if node == null:
		return
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	ur.create_action("Personagem: adicionar " + key)
	ur.add_do_method(parent, "add_child", node, true)
	ur.add_do_method(self, "_own", node, root)
	ur.add_do_reference(node)
	if prop != "":
		ur.add_do_property(_ch, prop, node)
		ur.add_undo_property(_ch, prop, _ch.get(prop))
	ur.add_undo_method(parent, "remove_child", node)
	ur.commit_action()
	refresh_all()


func _own(n: Node, root: Node) -> void:
	Builder.own(n, root)


func _find_runner() -> Node:
	for c in _ch.get_children():
		if c is NTBehaviorRunner:
			return c
	return null


# --- Modelo 3D ---------------------------------------------------------------

func _ask_model() -> void:
	if _model_dialog == null:
		_model_dialog = EditorFileDialog.new()
		_model_dialog.access = EditorFileDialog.ACCESS_RESOURCES
		_model_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_model_dialog.title = "Escolha o modelo 3D do personagem"
		_model_dialog.add_filter("*.glb, *.gltf, *.fbx, *.blend, *.obj, *.tscn, *.scn", "Modelos 3D e cenas")
		_model_dialog.file_selected.connect(_set_model)
		add_child(_model_dialog)
	_model_dialog.popup_centered_ratio(0.6)


func _set_model(path: String) -> void:
	if not _valid():
		return
	var visual = _ch.get("visual_root")
	if not visual is Node3D:
		_status.text = "Adicione o componente Visual primeiro."
		return
	var res := load(path)
	var model: Node3D
	if res is PackedScene:
		var inst := (res as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		model = inst as Node3D
		if model == null:
			inst.free()
			_status.text = "Esse arquivo não é um modelo 3D."
			return
	elif res is Mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = res as Mesh
		model = mi
	else:
		_status.text = "Não consegui abrir esse arquivo como modelo 3D."
		return
	model.name = "Modelo"

	var root := EditorInterface.get_edited_scene_root()
	var old: Array[Node] = []
	for c in (visual as Node3D).get_children():
		if String(c.name) in ["Mesh", "FacingMarker", "Modelo"]:
			old.append(c)
	var ap := _find_animation_player(model)

	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	ur.create_action("Personagem: trocar modelo 3D")
	for o in old:
		ur.add_do_method(visual, "remove_child", o)
		ur.add_undo_method(visual, "add_child", o)
		ur.add_undo_method(self, "_own", o, root)
		ur.add_undo_reference(o)
	ur.add_do_method(visual, "add_child", model, true)
	ur.add_do_method(self, "_own", model, root)
	ur.add_do_reference(model)
	ur.add_undo_method(visual, "remove_child", model)
	if ap:
		ur.add_do_property(_ch, "animation_player", ap)
		ur.add_undo_property(_ch, "animation_player", _ch.get("animation_player"))
	ur.commit_action()
	refresh_all()
	_status.text = "Modelo trocado%s. Ajuste escala/rotação no nó Visual se precisar." % (" (animações do modelo conectadas)" if ap else "")


func _find_animation_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var r := _find_animation_player(c)
		if r:
			return r
	return null


# --- Detalhes ----------------------------------------------------------------

func _refresh_details() -> void:
	for c in _details.get_children():
		_details.remove_child(c)
		c.queue_free()

	for group in FIELDS:
		_section(_details, group[0])
		for f in group[1]:
			if f.size() == 2:
				_add_bool(_ch, f[0], f[1])
			else:
				_add_number(_ch, f[0], f[1], f[2], f[3], f[4])

	_section(_details, "Sons")
	for f in SOUND_FIELDS:
		_add_resource(_ch, f[0], f[1], "AudioStream")
	if "sound_volume_db" in _ch:
		_add_number(_ch, "sound_volume_db", "Volume (dB)", -40.0, 12.0, 0.5)

	_section(_details, "Animações por estado")
	_add_animation_fields()

	var cam: Node = null
	for c in _ch.get_children():
		if c is NTCamera:
			cam = c
	if cam:
		_section(_details, "Câmera")
		_add_vector3(cam, "offset", "Distância (x, y, z)")
		for f in CAMERA_FIELDS:
			_add_number(cam, f[0], f[1], f[2], f[3], f[4])


func _add_animation_fields() -> void:
	var ap = _ch.get("animation_player")
	if not ap is AnimationPlayer:
		_hint("Adicione o componente Animações ou troque o modelo 3D por um com animações.")
		return
	var anims: PackedStringArray = (ap as AnimationPlayer).get_animation_list()
	if anims.is_empty():
		_hint("O AnimationPlayer ainda não tem animações.")
		return
	var mapping: Dictionary = _ch.get("state_animations")
	for st in STATES:
		var row := _row(STATE_LABELS[st])
		var ob := OptionButton.new()
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ob.add_item("(nenhuma)")
		var selected := 0
		for i in anims.size():
			ob.add_item(anims[i])
			if str(mapping.get(st, "")) == anims[i]:
				selected = i + 1
		ob.select(selected)
		ob.item_selected.connect(_on_anim_selected.bind(st, ob))
		row.add_child(ob)


func _on_anim_selected(idx: int, st: String, ob: OptionButton) -> void:
	var mapping: Dictionary = (_ch.get("state_animations") as Dictionary).duplicate()
	if idx == 0:
		mapping.erase(st)
	else:
		mapping[st] = ob.get_item_text(idx)
	_set_prop(_ch, "state_animations", mapping)


func _add_number(obj: Object, prop: String, label: String, min_v: float, max_v: float, step: float) -> void:
	if not (prop in obj):
		return
	var row := _row(label)
	var s := EditorSpinSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.allow_greater = true
	s.allow_lesser = min_v < 0.0
	s.value = float(obj.get(prop))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(func(v: float): _set_prop(obj, prop, v))
	row.add_child(s)


func _add_bool(obj: Object, prop: String, label: String) -> void:
	if not (prop in obj):
		return
	var row := _row(label)
	var cb := CheckBox.new()
	cb.text = "Sim"
	cb.button_pressed = bool(obj.get(prop))
	cb.toggled.connect(func(on: bool): _set_prop(obj, prop, on))
	row.add_child(cb)


func _add_resource(obj: Object, prop: String, label: String, base_type: String) -> void:
	if not (prop in obj):
		return
	var row := _row(label)
	var picker := EditorResourcePicker.new()
	picker.base_type = base_type
	picker.edited_resource = obj.get(prop)
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.resource_changed.connect(func(r: Resource): _set_prop(obj, prop, r))
	row.add_child(picker)


func _add_vector3(obj: Object, prop: String, label: String) -> void:
	if not (prop in obj):
		return
	var row := _row(label)
	var v: Vector3 = obj.get(prop)
	for axis in 3:
		var s := EditorSpinSlider.new()
		s.label = ["x", "y", "z"][axis]
		s.min_value = -100
		s.max_value = 100
		s.step = 0.05
		s.allow_greater = true
		s.allow_lesser = true
		s.value = v[axis]
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.value_changed.connect(_on_vec_axis_changed.bind(obj, prop, axis))
		row.add_child(s)


func _on_vec_axis_changed(value: float, obj: Object, prop: String, axis: int) -> void:
	var v: Vector3 = obj.get(prop)
	v[axis] = value
	_set_prop(obj, prop, v)


func _set_prop(obj: Object, prop: String, value: Variant) -> void:
	if obj == null or not is_instance_valid(obj):
		return
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	ur.create_action("Personagem: " + prop, UndoRedo.MERGE_ENDS, obj)
	ur.add_do_property(obj, prop, value)
	ur.add_undo_property(obj, prop, obj.get(prop))
	ur.commit_action()


# --- Visualização 3D ---------------------------------------------------------

func _make_preview() -> Control:
	var box := VBoxContainer.new()
	box.name = "Visualização"
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	svc.gui_input.connect(_on_preview_input)
	box.add_child(svc)
	_preview_vp = SubViewport.new()
	_preview_vp.own_world_3d = true
	_preview_vp.msaa_3d = Viewport.MSAA_2X
	svc.add_child(_preview_vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.12, 0.13, 0.16)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.8)
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	_preview_vp.add_child(we)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, 35, 0)
	light.shadow_enabled = true
	_preview_vp.add_child(light)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(4, 4)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.22, 0.22, 0.25)
	floor_mesh.material = floor_mat
	var floor_mi := MeshInstance3D.new()
	floor_mi.mesh = floor_mesh
	_preview_vp.add_child(floor_mi)
	_preview_pivot = Node3D.new()
	_preview_vp.add_child(_preview_pivot)
	_preview_cam = Camera3D.new()
	_preview_cam.current = true
	_preview_cam.fov = 40
	_preview_vp.add_child(_preview_cam)

	var hint := Label.new()
	hint.text = "Arraste para girar  ·  Roda do mouse: zoom  ·  A setinha mostra a frente do personagem"
	hint.modulate = Color(1, 1, 1, 0.55)
	box.add_child(hint)
	return box


func _refresh_preview() -> void:
	for c in _preview_pivot.get_children():
		_preview_pivot.remove_child(c)
		c.queue_free()
	var visual = _ch.get("visual_root")
	if visual is Node3D:
		var dup := (visual as Node3D).duplicate() as Node3D
		_preview_pivot.add_child(dup)
		dup.transform = (visual as Node3D).transform
		dup.visible = true
	var height := 1.2
	var cs = _ch.get("collision_shape")
	if cs is CollisionShape3D and (cs as CollisionShape3D).shape is CapsuleShape3D:
		height = ((cs as CollisionShape3D).shape as CapsuleShape3D).height
	_preview_target = Vector3(0, height * 0.5, 0)
	_zoom = max(2.0, height * 2.8)
	_update_preview_camera()


func _update_preview_camera() -> void:
	var dir := Vector3(sin(_orbit.x) * cos(_orbit.y), sin(_orbit.y), cos(_orbit.x) * cos(_orbit.y))
	var pos := _preview_target + dir * _zoom
	_preview_cam.transform = Transform3D(Basis.IDENTITY, pos).looking_at(_preview_target, Vector3.UP)


func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom = max(0.5, _zoom * 0.9)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom = min(30.0, _zoom * 1.1)
		_update_preview_camera()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_orbit.x -= mm.relative.x * 0.01
		_orbit.y = clamp(_orbit.y + mm.relative.y * 0.01, -1.3, 1.3)
		_update_preview_camera()


# --- Comportamento -----------------------------------------------------------

func _refresh_graph() -> void:
	var runner := _find_runner()
	if runner:
		_graph_editor.call("edit_runner", runner)
	else:
		_graph_editor.call("edit_graph", null)
		_graph_editor.call("set_empty_text", "Este personagem ainda não tem Comportamento.\nClique em \"+ Comportamento\" em Adicionar componente (à esquerda).")


# --- UI util -----------------------------------------------------------------

func _section(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.modulate = Color(0.85, 0.75, 1.0)
	parent.add_child(l)
	parent.add_child(HSeparator.new())


func _row(label: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 170
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(l)
	_details.add_child(row)
	return row


func _hint(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(1, 1, 1, 0.55)
	_details.add_child(l)

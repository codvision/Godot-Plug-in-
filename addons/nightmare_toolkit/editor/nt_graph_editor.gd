@tool
extends VBoxContainer
## Painel inferior "Comportamento": editor visual de NTBehaviorGraph.
## Blocos ligados por fios: Eventos (vermelho) -> Fluxo (cinza) -> Ações (azul).

const HELP := "Clique direito: adicionar bloco  ·  Arraste de uma bolinha à outra: ligar  ·  Delete: apagar  ·  Ctrl+D: duplicar  ·  Clique direito num fio de entrada: desligar"

var plugin  # EditorPlugin

var _graph: NTBehaviorGraph
var _runner: Node
var _model := {}  # id -> Dictionary (cópia editável)
var _menu_types: Array[String] = []
var _pending_pos := Vector2.ZERO
var _loading := false

var _title: Label
var _ge: GraphEdit
var _empty: CenterContainer
var _empty_label: Label
var _create_btn: Button
var _open_btn: Button
var _add_btn: MenuButton
var _save_as_btn: Button
var _ctx_menu: PopupMenu
var _save_timer: Timer
var _file_dialog: EditorFileDialog
var _file_mode := ""


func _init() -> void:
	name = "Comportamento"
	custom_minimum_size = Vector2(0, 320)

	var bar := HBoxContainer.new()
	add_child(bar)
	_title = Label.new()
	_title.text = "Nenhum grafo aberto"
	bar.add_child(_title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	_add_btn = MenuButton.new()
	_add_btn.text = "+ Adicionar Bloco"
	_add_btn.flat = false
	bar.add_child(_add_btn)
	_fill_menu(_add_btn.get_popup())
	_add_btn.get_popup().id_pressed.connect(_on_menu_id.bind(true))
	_save_as_btn = Button.new()
	_save_as_btn.text = "Salvar como arquivo..."
	_save_as_btn.tooltip_text = "Salva o grafo num arquivo .tres para reutilizar em outros personagens."
	_save_as_btn.pressed.connect(_ask_file.bind("save"))
	bar.add_child(_save_as_btn)

	var help := Label.new()
	help.text = HELP
	help.modulate = Color(1, 1, 1, 0.55)
	help.add_theme_font_size_override("font_size", 12)
	add_child(help)

	_empty = CenterContainer.new()
	_empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_empty)
	var ebox := VBoxContainer.new()
	_empty.add_child(ebox)
	_empty_label = Label.new()
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.text = "Selecione um nó \"Comportamento\" (NTBehaviorRunner) na cena\nou use o dock Nightmare → \"Novo Molde de Personagem\"."
	ebox.add_child(_empty_label)
	_create_btn = Button.new()
	_create_btn.text = "Criar grafo novo (com exemplos)"
	_create_btn.pressed.connect(_create_graph_for_runner)
	ebox.add_child(_create_btn)
	_open_btn = Button.new()
	_open_btn.text = "Usar um grafo salvo (.tres)..."
	_open_btn.pressed.connect(_ask_file.bind("open"))
	ebox.add_child(_open_btn)

	_ge = GraphEdit.new()
	_ge.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ge.right_disconnects = true
	_ge.connection_request.connect(_on_connect)
	_ge.disconnection_request.connect(_on_disconnect)
	_ge.delete_nodes_request.connect(_on_delete)
	_ge.duplicate_nodes_request.connect(_on_duplicate)
	_ge.popup_request.connect(_on_popup)
	_ge.end_node_move.connect(_queue_save)
	add_child(_ge)

	_ctx_menu = PopupMenu.new()
	_fill_menu(_ctx_menu)
	_ctx_menu.id_pressed.connect(_on_menu_id.bind(false))
	add_child(_ctx_menu)

	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.4
	_save_timer.timeout.connect(_save_now)
	add_child(_save_timer)

	_refresh_visibility()


# --- Abrir -------------------------------------------------------------------

func edit_runner(runner: Node) -> void:
	_flush()
	_runner = runner
	var g = runner.get("graph")
	_open(g as NTBehaviorGraph)


func set_empty_text(text: String) -> void:
	_empty_label.text = text


func edit_graph(graph: NTBehaviorGraph) -> void:
	_flush()
	_runner = null
	_open(graph)


func _open(graph: NTBehaviorGraph) -> void:
	_graph = graph
	_loading = true
	_clear_graph_edit()
	_model.clear()
	if _graph:
		for d in _graph.nodes:
			var copy: Dictionary = d.duplicate(true)
			var id: String = str(copy.get("id", ""))
			if id == "" or NTBehaviorLibrary.get_def(str(copy.get("type", ""))).is_empty():
				continue
			if not copy.has("params"):
				copy["params"] = {}
			_model[id] = copy
			_ge.add_child(_make_graph_node(copy))
		for c in _graph.connections:
			var from := str(c.get("from", ""))
			var to := str(c.get("to", ""))
			if _model.has(from) and _model.has(to):
				_ge.connect_node(StringName(from), int(c.get("from_port", 0)), StringName(to), int(c.get("to_port", 0)))
	_loading = false
	_refresh_visibility()


func _refresh_visibility() -> void:
	var has := _graph != null
	_ge.visible = has
	_empty.visible = not has
	_add_btn.disabled = not has
	_save_as_btn.disabled = not has
	var runner_ok := _runner != null and is_instance_valid(_runner)
	_create_btn.visible = runner_ok
	_open_btn.visible = runner_ok
	if has:
		var owner_name := String(_runner.name) if runner_ok else "recurso"
		var file := _graph.resource_path if _graph.resource_path != "" and not _graph.resource_path.contains("::") else "embutido na cena"
		_title.text = "Grafo de Comportamento — %s (%s)" % [owner_name, file]
	elif runner_ok:
		_title.text = "%s não tem grafo ainda" % _runner.name
		_empty_label.text = "Este nó Comportamento ainda não tem um grafo."
	else:
		_title.text = "Nenhum grafo aberto"


func _clear_graph_edit() -> void:
	_ge.clear_connections()
	for c in _ge.get_children():
		if c is GraphNode:
			_ge.remove_child(c)
			c.queue_free()


# --- Construção dos blocos ---------------------------------------------------

func _fill_menu(menu: PopupMenu) -> void:
	menu.clear()
	_menu_types.clear()
	for cat in NTBehaviorLibrary.CATEGORY_ORDER:
		menu.add_separator(cat)
		for type in NTBehaviorLibrary.NODES:
			var def: Dictionary = NTBehaviorLibrary.NODES[type]
			if def.cat != cat:
				continue
			menu.add_item(def.title, _menu_types.size())
			_menu_types.append(type)


func _make_graph_node(d: Dictionary) -> GraphNode:
	var type: String = d.type
	var def := NTBehaviorLibrary.get_def(type)
	var gn := GraphNode.new()
	gn.name = str(d.id)
	gn.title = def.get("title", type)
	gn.position_offset = d.get("pos", Vector2.ZERO)
	gn.custom_minimum_size = Vector2(260, 0)
	gn.tooltip_text = type

	var outs: Array = def.get("outs", [""])
	var has_in := NTBehaviorLibrary.has_input(type)
	var exec_color := Color(0.95, 0.95, 0.95)
	for i in maxi(outs.size(), 1):
		var l := Label.new()
		l.text = str(outs[i]) if i < outs.size() else ""
		if l.text == "" and i == 0:
			l.text = "→" if def.kind == NTBehaviorLibrary.KIND_EVENT else ""
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		gn.add_child(l)
		gn.set_slot(i, i == 0 and has_in, 0, exec_color, i < outs.size(), 0, exec_color)

	for spec in def.get("params", []):
		gn.add_child(_make_param_row(d, spec))

	var col: Color = NTBehaviorLibrary.KIND_COLORS.get(def.get("kind", ""), Color.DIM_GRAY)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	gn.add_theme_stylebox_override("titlebar", sb)
	var sb_sel := sb.duplicate() as StyleBoxFlat
	sb_sel.bg_color = col.lightened(0.25)
	gn.add_theme_stylebox_override("titlebar_selected", sb_sel)
	return gn


func _make_param_row(d: Dictionary, spec: Array) -> Control:
	var key: String = spec[0]
	var type: String = spec[2]
	var value: Variant = d.params.get(key, spec[3])
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = spec[1]
	l.custom_minimum_size.x = 120
	l.modulate = Color(1, 1, 1, 0.8)
	row.add_child(l)

	var w: Control
	if type == "float" or type == "int":
		var sb := SpinBox.new()
		sb.min_value = -100000
		sb.max_value = 100000
		sb.allow_greater = true
		sb.allow_lesser = true
		sb.step = 1.0 if type == "int" else 0.01
		sb.value = float(value) if value != null else 0.0
		sb.value_changed.connect(func(v: float): _set_param(d, key, int(v) if type == "int" else v))
		w = sb
	elif type == "bool":
		var cb := CheckBox.new()
		cb.button_pressed = bool(value)
		cb.toggled.connect(func(on: bool): _set_param(d, key, on))
		w = cb
	elif type == "enum" or type == "action":
		var opts: Array = spec[4].duplicate() if type == "enum" else _project_actions()
		if not opts.has(str(value)):
			opts.append(str(value))
		var ob := OptionButton.new()
		for o in opts:
			ob.add_item(str(o))
		ob.select(opts.find(str(value)))
		ob.item_selected.connect(func(i: int): _set_param(d, key, str(opts[i])))
		w = ob
	elif type.begins_with("resource:"):
		var picker := EditorResourcePicker.new()
		picker.base_type = type.substr(9)
		if value is Resource:
			picker.edited_resource = value
		picker.resource_changed.connect(func(r: Resource): _set_param(d, key, r))
		w = picker
	else:
		var le := LineEdit.new()
		le.text = str(value) if value != null else ""
		le.text_changed.connect(func(t: String): _set_param(d, key, t))
		w = le
	w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w.custom_minimum_size.x = 120
	row.add_child(w)
	return row


func _project_actions() -> Array:
	var out: Array = []
	for prop in ProjectSettings.get_property_list():
		var n: String = prop.name
		if n.begins_with("input/"):
			out.append(n.substr(6))
	out.sort()
	return out


func _set_param(d: Dictionary, key: String, value: Variant) -> void:
	d.params[key] = value
	_queue_save()


# --- Edição ------------------------------------------------------------------

func _on_menu_id(id: int, from_toolbar: bool) -> void:
	if _graph == null or id < 0 or id >= _menu_types.size():
		return
	var pos := _pending_pos
	if from_toolbar:
		pos = (_ge.scroll_offset + _ge.size * 0.5) / _ge.zoom - Vector2(130, 40)
	_add_block(_menu_types[id], pos)


func _add_block(type: String, pos: Vector2, params: Dictionary = {}) -> void:
	var id := _new_id()
	var p := NTBehaviorLibrary.default_params(type)
	p.merge(params.duplicate(true), true)
	var d := {"id": id, "type": type, "pos": pos.snapped(Vector2(10, 10)), "params": p}
	_model[id] = d
	_ge.add_child(_make_graph_node(d))
	_queue_save()


func _new_id() -> String:
	var n := 1
	for id in _model:
		var s: String = id
		if s.begins_with("n") and s.substr(1).is_valid_int():
			n = maxi(n, s.substr(1).to_int() + 1)
	return "n%d" % n


func _on_popup(at_position: Vector2) -> void:
	if _graph == null:
		return
	_pending_pos = (at_position + _ge.scroll_offset) / _ge.zoom
	_ctx_menu.reset_size()
	_ctx_menu.position = Vector2i(_ge.get_screen_position() + at_position)
	_ctx_menu.popup()


func _on_connect(from: StringName, from_port: int, to: StringName, to_port: int) -> void:
	if from == to or _ge.is_node_connected(from, from_port, to, to_port):
		return
	_ge.connect_node(from, from_port, to, to_port)
	_queue_save()


func _on_disconnect(from: StringName, from_port: int, to: StringName, to_port: int) -> void:
	_ge.disconnect_node(from, from_port, to, to_port)
	_queue_save()


func _on_delete(names: Array) -> void:
	for nm in names:
		var id := str(nm)
		for c in _ge.get_connection_list():
			if str(c.from_node) == id or str(c.to_node) == id:
				_ge.disconnect_node(c.from_node, c.from_port, c.to_node, c.to_port)
		var gn := _ge.get_node_or_null(NodePath(id))
		if gn:
			_ge.remove_child(gn)
			gn.queue_free()
		_model.erase(id)
	_queue_save()


func _on_duplicate() -> void:
	for c in _ge.get_children():
		if c is GraphNode and (c as GraphNode).selected and _model.has(str(c.name)):
			var src: Dictionary = _model[str(c.name)]
			_add_block(src.type, (c as GraphNode).position_offset + Vector2(40, 40), src.params)


# --- Salvar ------------------------------------------------------------------

func _queue_save() -> void:
	if _loading or _graph == null:
		return
	_save_timer.start()


func _flush() -> void:
	if _save_timer and not _save_timer.is_stopped():
		_save_timer.stop()
		_save_now()


func _save_now() -> void:
	if _graph == null:
		return
	for c in _ge.get_children():
		if c is GraphNode and _model.has(str(c.name)):
			_model[str(c.name)]["pos"] = (c as GraphNode).position_offset
	var nodes: Array[Dictionary] = []
	for id in _model:
		nodes.append((_model[id] as Dictionary).duplicate(true))
	var conns: Array[Dictionary] = []
	for c in _ge.get_connection_list():
		conns.append({"from": str(c.from_node), "from_port": int(c.from_port), "to": str(c.to_node), "to_port": int(c.to_port)})
	_graph.nodes = nodes
	_graph.connections = conns
	_graph.emit_changed()
	var path := _graph.resource_path
	if path != "" and not path.contains("::"):
		ResourceSaver.save(_graph)
	elif EditorInterface.has_method("mark_scene_as_unsaved"):
		EditorInterface.call("mark_scene_as_unsaved")


# --- Criar / abrir / salvar arquivo ------------------------------------------

func _create_graph_for_runner() -> void:
	if _runner == null or not is_instance_valid(_runner):
		return
	var g := NTBehaviorGraph.create_starter()
	_assign_to_runner(g, "Criar Grafo de Comportamento")


func _assign_to_runner(g: NTBehaviorGraph, label: String) -> void:
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	ur.create_action(label)
	ur.add_do_property(_runner, "graph", g)
	ur.add_undo_property(_runner, "graph", _runner.get("graph"))
	ur.commit_action()
	_open(g)


func _ask_file(mode: String) -> void:
	_file_mode = mode
	if _file_dialog == null:
		_file_dialog = EditorFileDialog.new()
		_file_dialog.access = EditorFileDialog.ACCESS_RESOURCES
		_file_dialog.add_filter("*.tres", "Grafo de Comportamento")
		_file_dialog.file_selected.connect(_on_file_selected)
		EditorInterface.get_base_control().add_child(_file_dialog)
	_file_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE if mode == "save" else EditorFileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.title = "Salvar grafo" if mode == "save" else "Escolher grafo"
	_file_dialog.popup_centered_ratio(0.6)


func _on_file_selected(path: String) -> void:
	if _file_mode == "save" and _graph:
		_save_now()
		var err := ResourceSaver.save(_graph, path)
		if err != OK:
			push_error("Não foi possível salvar o grafo em " + path)
			return
		_graph.take_over_path(path)
		EditorInterface.get_resource_filesystem().update_file(path)
		if EditorInterface.has_method("mark_scene_as_unsaved"):
			EditorInterface.call("mark_scene_as_unsaved")
		_refresh_visibility()
	elif _file_mode == "open":
		var g := load(path) as NTBehaviorGraph
		if g == null:
			push_error("O arquivo escolhido não é um Grafo de Comportamento.")
			return
		_assign_to_runner(g, "Usar grafo salvo")

@tool
extends VBoxContainer
## Editor visual de NTBehaviorGraph (painel "Comportamento" e aba do Configurador).
## Blocos ligados por fios: Eventos (vermelho) -> Fluxo (cinza) -> Ações (azul).
## Recursos: busca de blocos, arrastar fio para o vazio cria bloco já ligado,
## copiar/colar/duplicar, desfazer (Ctrl+Z), avisos de blocos soltos,
## variáveis, notas e blocos acendendo ao vivo enquanto o jogo roda.

const HELP := "Clique direito ou arraste um fio para o vazio: novo bloco  ·  Delete: apagar  ·  Ctrl+C/V: copiar/colar  ·  Ctrl+D: duplicar  ·  Ctrl+Z: desfazer"

static var _instances: Array = []
static var _clipboard: Dictionary = {}

var plugin  # EditorPlugin

var _graph: NTBehaviorGraph
var _runner: Node
var _model := {}  # id -> Dictionary (cópia editável)
var _loading := false
var _pending_pos := Vector2.ZERO
var _pending_from := ""
var _pending_from_port := -1
var _param_dirty := false
var _live_until := 0

var _title: Label
var _live_label: Label
var _ge: GraphEdit
var _empty: CenterContainer
var _empty_label: Label
var _create_btn: Button
var _open_btn: Button
var _add_btn: Button
var _vars_btn: Button
var _fit_btn: Button
var _save_as_btn: Button
var _search_popup: PopupPanel
var _search_edit: LineEdit
var _search_tree: Tree
var _save_timer: Timer
var _file_dialog: EditorFileDialog
var _file_mode := ""
var _vars_dialog: AcceptDialog
var _vars_box: VBoxContainer


func _init() -> void:
	name = "Comportamento"
	custom_minimum_size = Vector2(0, 320)

	var bar := HBoxContainer.new()
	add_child(bar)
	_title = Label.new()
	_title.text = "Nenhum grafo aberto"
	_title.clip_text = true
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_title)
	_live_label = Label.new()
	_live_label.text = "● AO VIVO"
	_live_label.modulate = Color(1, 0.35, 0.3)
	_live_label.visible = false
	_live_label.tooltip_text = "O jogo está rodando: os blocos acendem quando executam."
	bar.add_child(_live_label)
	_add_btn = _bar_button(bar, "+ Adicionar Bloco", _open_search_from_toolbar, "Abre a lista de blocos (também: clique direito no fundo)")
	_vars_btn = _bar_button(bar, "Variáveis", _open_vars, "Variáveis deste grafo (ex.: vida, contador)")
	_fit_btn = _bar_button(bar, "Ver tudo", _fit_view, "Enquadra todos os blocos na tela")
	_save_as_btn = _bar_button(bar, "Salvar como arquivo...", _ask_file.bind("save"), "Salva o grafo num .tres para reutilizar em outros personagens")

	var help := Label.new()
	help.text = HELP
	help.modulate = Color(1, 1, 1, 0.5)
	help.add_theme_font_size_override("font_size", 12)
	help.clip_text = true
	add_child(help)

	_empty = CenterContainer.new()
	_empty.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_empty)
	var ebox := VBoxContainer.new()
	_empty.add_child(ebox)
	_empty_label = Label.new()
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.text = "Selecione um nó \"Comportamento\" (NTBehaviorRunner) na cena\nou abra o Configurador de um CharacterSystem."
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
	_ge.minimap_enabled = true
	_ge.connection_request.connect(_on_connect)
	_ge.disconnection_request.connect(_on_disconnect)
	_ge.connection_to_empty.connect(_on_connection_to_empty)
	_ge.delete_nodes_request.connect(_on_delete)
	_ge.duplicate_nodes_request.connect(_on_duplicate)
	_ge.copy_nodes_request.connect(_on_copy)
	_ge.paste_nodes_request.connect(_on_paste)
	_ge.popup_request.connect(_on_popup)
	_ge.end_node_move.connect(_on_nodes_moved)
	add_child(_ge)

	_build_search_popup()

	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.5
	_save_timer.timeout.connect(_commit_params)
	add_child(_save_timer)

	_refresh_visibility()


func _enter_tree() -> void:
	if not _instances.has(self):
		_instances.append(self)


func _exit_tree() -> void:
	_instances.erase(self)


func _process(_delta: float) -> void:
	if _live_label.visible and Time.get_ticks_msec() > _live_until:
		_live_label.visible = false


func _bar_button(bar: Control, text: String, cb: Callable, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	bar.add_child(b)
	return b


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
	var same := graph != null and graph == _graph
	var keep_scroll := _ge.scroll_offset
	var keep_zoom := _ge.zoom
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
	_update_warnings()
	if same:
		_ge.zoom = keep_zoom
		_ge.scroll_offset = keep_scroll
	elif _graph:
		_fit_view.call_deferred()


func _reload_if(g: NTBehaviorGraph) -> void:
	if g != null and g == _graph:
		_open(g)


func _refresh_visibility() -> void:
	var has := _graph != null
	_ge.visible = has
	_empty.visible = not has
	for b in [_add_btn, _vars_btn, _fit_btn, _save_as_btn]:
		b.disabled = not has
	var runner_ok := _runner != null and is_instance_valid(_runner)
	_create_btn.visible = runner_ok and not has
	_open_btn.visible = runner_ok and not has
	if has:
		var owner_name := String(_runner.name) if runner_ok else "recurso"
		var file := _graph.resource_path if _graph.resource_path != "" and not _graph.resource_path.contains("::") else "embutido na cena"
		_title.text = "Grafo de Comportamento — %s (%s)" % [owner_name, file]
		_vars_btn.text = "Variáveis (%d)" % _graph.variables.size()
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


# --- Blocos ------------------------------------------------------------------

func _make_graph_node(d: Dictionary) -> GraphNode:
	var type: String = d.type
	var def := NTBehaviorLibrary.get_def(type)
	var kind: String = def.get("kind", "")
	var gn := GraphNode.new()
	gn.name = str(d.id)
	gn.title = def.get("title", type)
	gn.position_offset = d.get("pos", Vector2.ZERO)
	gn.custom_minimum_size = Vector2(300 if kind == NTBehaviorLibrary.KIND_NOTE else 260, 0)
	gn.tooltip_text = NTBehaviorLibrary.describe(type)
	gn.set_meta(&"base_title", gn.title)

	var outs: Array = def.get("outs", [""])
	var has_in := NTBehaviorLibrary.has_input(type)
	var exec_color := Color(0.95, 0.95, 0.95)
	if kind != NTBehaviorLibrary.KIND_NOTE:
		for i in maxi(outs.size(), 1):
			var l := Label.new()
			l.text = str(outs[i]) if i < outs.size() else ""
			if l.text == "" and i == 0:
				l.text = "▶" if kind == NTBehaviorLibrary.KIND_EVENT else ""
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			gn.add_child(l)
			gn.set_slot(i, i == 0 and has_in, 0, exec_color, i < outs.size(), 0, exec_color)

	for spec in def.get("params", []):
		gn.add_child(_make_param_row(d, spec))

	var col: Color = NTBehaviorLibrary.KIND_COLORS.get(kind, Color.DIM_GRAY)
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

	if type == "text":
		var te := TextEdit.new()
		te.text = str(value) if value != null else ""
		te.custom_minimum_size = Vector2(280, 90)
		te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		te.text_changed.connect(_on_text_edit_changed.bind(d, key, te))
		return te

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
		sb.value_changed.connect(_on_spin_changed.bind(d, key, type == "int"))
		w = sb
	elif type == "bool":
		var cb := CheckBox.new()
		cb.button_pressed = bool(value)
		cb.toggled.connect(_on_param_changed.bind(d, key))
		w = cb
	elif type == "enum" or type == "action" or (type in ["anim", "animstate", "socket"] and not _list_for(type).is_empty()):
		var opts: Array
		if type == "enum":
			opts = (spec[4] as Array).duplicate()
		elif type == "action":
			opts = _project_actions()
		else:
			opts = _list_for(type)
		if not opts.has(str(value)):
			opts.append(str(value))
		var ob := OptionButton.new()
		for o in opts:
			ob.add_item(str(o) if str(o) != "" else "(nenhuma)")
		ob.select(opts.find(str(value)))
		ob.item_selected.connect(_on_option_selected.bind(d, key, opts))
		w = ob
	elif type.begins_with("resource:"):
		var picker := EditorResourcePicker.new()
		picker.base_type = type.substr(9)
		if value is Resource:
			picker.edited_resource = value
		picker.resource_changed.connect(_on_param_changed.bind(d, key))
		w = picker
	else:
		var le := LineEdit.new()
		le.text = str(value) if value != null else ""
		le.text_changed.connect(_on_param_changed.bind(d, key))
		w = le
	w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w.custom_minimum_size.x = 120
	row.add_child(w)
	return row


func _on_param_changed(value: Variant, d: Dictionary, key: String) -> void:
	_set_param(d, key, value)


func _on_spin_changed(value: float, d: Dictionary, key: String, as_int: bool) -> void:
	_set_param(d, key, int(value) if as_int else value)


func _on_option_selected(idx: int, d: Dictionary, key: String, opts: Array) -> void:
	_set_param(d, key, str(opts[idx]))


func _on_text_edit_changed(d: Dictionary, key: String, te: TextEdit) -> void:
	_set_param(d, key, te.text)


func _project_actions() -> Array:
	var out: Array = []
	for prop in ProjectSettings.get_property_list():
		var n: String = prop.name
		if n.begins_with("input/"):
			out.append(n.substr(6))
	out.sort()
	return out


func _list_for(type: String) -> Array:
	match type:
		"anim":
			return _animation_list()
		"animstate":
			return _anim_state_list()
		"socket":
			return _socket_list()
	return []


func _owner_character() -> Node:
	if _runner == null or not is_instance_valid(_runner):
		return null
	var ch = _runner.get("character")
	if not ch is Node:
		ch = _runner.get_parent()
	return ch as Node


## Nomes dos estados de animação do personagem (Editor de Animações).
func _anim_state_list() -> Array:
	var ch := _owner_character()
	if ch == null:
		return []
	var states = ch.get("animation_states")
	if not states is Array or (states as Array).is_empty():
		return []
	var out: Array = [""]
	for st in states:
		if st is CSAnimState:
			out.append((st as CSAnimState).state_name)
	return out


## Nomes dos sockets do personagem.
func _socket_list() -> Array:
	var ch := _owner_character()
	if ch == null:
		return []
	var c := ch.get_node_or_null(^"Sockets")
	if c == null or c.get_child_count() == 0:
		return []
	var out: Array = [""]
	for s in c.get_children():
		out.append(String(s.name))
	return out


## Animações do personagem dono deste grafo (para o bloco Tocar Animação).
func _animation_list() -> Array:
	var ch := _owner_character()
	if ch == null:
		return []
	var ap = ch.get("animation_player")
	if not ap is AnimationPlayer:
		return []
	var out: Array = [""]
	for a in (ap as AnimationPlayer).get_animation_list():
		out.append(a)
	return out


func _set_param(d: Dictionary, key: String, value: Variant) -> void:
	d.params[key] = value
	_param_dirty = true
	_save_timer.start()


func _update_warnings() -> void:
	var has_in := {}
	var has_out := {}
	for c in _ge.get_connection_list():
		has_out[str(c.from_node)] = true
		has_in[str(c.to_node)] = true
	for c in _ge.get_children():
		if not c is GraphNode or not _model.has(str(c.name)):
			continue
		var gn := c as GraphNode
		var id := str(gn.name)
		var type: String = _model[id].type
		var kind: String = NTBehaviorLibrary.get_def(type).get("kind", "")
		var warn := ""
		if kind == NTBehaviorLibrary.KIND_EVENT and not has_out.has(id):
			warn = "Este evento não está ligado a nada."
		elif kind in [NTBehaviorLibrary.KIND_ACTION, NTBehaviorLibrary.KIND_FLOW] and not has_in.has(id):
			warn = "Nada está ligado na entrada: este bloco nunca vai rodar."
		var base: String = gn.get_meta(&"base_title", gn.title)
		gn.title = base + ("  ⚠" if warn != "" else "")
		var desc := NTBehaviorLibrary.describe(type)
		gn.tooltip_text = desc + ("\n⚠ " + warn if warn != "" else "")


# --- Busca de blocos ---------------------------------------------------------

func _build_search_popup() -> void:
	_search_popup = PopupPanel.new()
	_search_popup.size = Vector2i(340, 440)
	var vb := VBoxContainer.new()
	_search_popup.add_child(vb)
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Buscar bloco... (ex.: som, pular, esperar)"
	_search_edit.clear_button_enabled = true
	_search_edit.text_changed.connect(_fill_search)
	_search_edit.text_submitted.connect(_on_search_submitted)
	_search_edit.gui_input.connect(_on_search_key)
	vb.add_child(_search_edit)
	_search_tree = Tree.new()
	_search_tree.hide_root = true
	_search_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_search_tree.item_activated.connect(_on_search_activated)
	vb.add_child(_search_tree)
	var hint := Label.new()
	hint.text = "Enter ou clique duplo para adicionar"
	hint.modulate = Color(1, 1, 1, 0.5)
	vb.add_child(hint)
	add_child(_search_popup)


func _fill_search(query: String = "") -> void:
	_search_tree.clear()
	var root := _search_tree.create_item()
	var q := query.strip_edges().to_lower()
	var needs_input := _pending_from != ""
	var first: TreeItem = null
	for cat in NTBehaviorLibrary.CATEGORY_ORDER:
		var cat_item: TreeItem = null
		for type in NTBehaviorLibrary.NODES:
			var def: Dictionary = NTBehaviorLibrary.NODES[type]
			if def.cat != cat:
				continue
			if needs_input and not NTBehaviorLibrary.has_input(type):
				continue
			var title: String = def.title
			var desc := NTBehaviorLibrary.describe(type)
			if q != "" and not (title.to_lower().contains(q) or desc.to_lower().contains(q)):
				continue
			if cat_item == null:
				cat_item = _search_tree.create_item(root)
				cat_item.set_text(0, cat)
				cat_item.set_selectable(0, false)
				cat_item.set_custom_color(0, NTBehaviorLibrary.KIND_COLORS.get(def.kind, Color.GRAY).lightened(0.4))
			var item := _search_tree.create_item(cat_item)
			item.set_text(0, title)
			item.set_tooltip_text(0, desc)
			item.set_metadata(0, type)
			if first == null:
				first = item
	if first:
		first.select(0)
		_search_tree.scroll_to_item(first)


func _open_search(screen_pos: Vector2) -> void:
	if _graph == null:
		return
	_search_edit.text = ""
	_fill_search("")
	_search_popup.popup(Rect2i(Vector2i(screen_pos), _search_popup.size))
	_search_edit.grab_focus.call_deferred()


func _open_search_from_toolbar() -> void:
	_pending_from = ""
	_pending_from_port = -1
	_pending_pos = (_ge.scroll_offset + _ge.size * 0.5) / _ge.zoom - Vector2(130, 40)
	_open_search(_add_btn.get_screen_position() + Vector2(0, _add_btn.size.y))


func _on_popup(at_position: Vector2) -> void:
	_pending_from = ""
	_pending_from_port = -1
	_pending_pos = (at_position + _ge.scroll_offset) / _ge.zoom
	_open_search(_ge.get_screen_position() + at_position)


func _on_connection_to_empty(from_node: StringName, from_port: int, release_position: Vector2) -> void:
	_pending_from = str(from_node)
	_pending_from_port = from_port
	_pending_pos = (release_position + _ge.scroll_offset) / _ge.zoom
	_open_search(_ge.get_screen_position() + release_position)


func _on_search_key(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed:
		return
	if k.keycode != KEY_DOWN and k.keycode != KEY_UP:
		return
	var cur := _search_tree.get_selected()
	if cur == null:
		return
	var nxt: TreeItem = cur.get_next_visible() if k.keycode == KEY_DOWN else cur.get_prev_visible()
	while nxt and not nxt.is_selectable(0):
		nxt = nxt.get_next_visible() if k.keycode == KEY_DOWN else nxt.get_prev_visible()
	if nxt:
		nxt.select(0)
		_search_tree.scroll_to_item(nxt)
	_search_edit.accept_event()


func _on_search_submitted(_text: String) -> void:
	_on_search_activated()


func _on_search_activated() -> void:
	var item := _search_tree.get_selected()
	if item == null or item.get_metadata(0) == null:
		return
	_search_popup.hide()
	var type := str(item.get_metadata(0))
	var id := _add_block(type, _pending_pos)
	if _pending_from != "" and _model.has(_pending_from) and NTBehaviorLibrary.has_input(type):
		_ge.connect_node(StringName(_pending_from), _pending_from_port, StringName(id), 0)
	_pending_from = ""
	_commit("Adicionar bloco")


# --- Edição ------------------------------------------------------------------

func _add_block(type: String, pos: Vector2, params: Dictionary = {}) -> String:
	var id := _new_id()
	var p := NTBehaviorLibrary.default_params(type)
	p.merge(params.duplicate(true), true)
	var d := {"id": id, "type": type, "pos": pos.snapped(Vector2(10, 10)), "params": p}
	_model[id] = d
	_ge.add_child(_make_graph_node(d))
	return id


func _new_id() -> String:
	var n := 1
	for id in _model:
		var s: String = id
		if s.begins_with("n") and s.substr(1).is_valid_int():
			n = maxi(n, s.substr(1).to_int() + 1)
	return "n%d" % n


func _on_connect(from: StringName, from_port: int, to: StringName, to_port: int) -> void:
	if from == to or _ge.is_node_connected(from, from_port, to, to_port):
		return
	_ge.connect_node(from, from_port, to, to_port)
	_commit("Ligar blocos")


func _on_disconnect(from: StringName, from_port: int, to: StringName, to_port: int) -> void:
	_ge.disconnect_node(from, from_port, to, to_port)
	_commit("Desligar blocos")


func _on_delete(names: Array) -> void:
	for nm in names:
		_remove_block(str(nm))
	_commit("Apagar blocos")


func _remove_block(id: String) -> void:
	for c in _ge.get_connection_list():
		if str(c.from_node) == id or str(c.to_node) == id:
			_ge.disconnect_node(c.from_node, c.from_port, c.to_node, c.to_port)
	var gn := _ge.get_node_or_null(NodePath(id))
	if gn:
		_ge.remove_child(gn)
		gn.queue_free()
	_model.erase(id)


func _on_nodes_moved() -> void:
	_commit("Mover blocos", true)


func _selected_ids() -> Array:
	var out: Array = []
	for c in _ge.get_children():
		if c is GraphNode and (c as GraphNode).selected and _model.has(str(c.name)):
			out.append(str(c.name))
	return out


func _on_copy() -> void:
	_clipboard = _snapshot_selection()


func _snapshot_selection() -> Dictionary:
	var ids := _selected_ids()
	var nodes: Array = []
	for id in ids:
		var d: Dictionary = (_model[id] as Dictionary).duplicate(true)
		var gn := _ge.get_node_or_null(NodePath(id)) as GraphNode
		if gn:
			d["pos"] = gn.position_offset
		nodes.append(d)
	var conns: Array = []
	for c in _ge.get_connection_list():
		if str(c.from_node) in ids and str(c.to_node) in ids:
			conns.append({"from": str(c.from_node), "from_port": c.from_port, "to": str(c.to_node), "to_port": c.to_port})
	return {"nodes": nodes, "connections": conns}


func _on_paste() -> void:
	var mouse := (_ge.get_local_mouse_position() + _ge.scroll_offset) / _ge.zoom
	_paste(_clipboard, mouse, true)


func _on_duplicate() -> void:
	_paste(_snapshot_selection(), Vector2.INF, false)


func _paste(data: Dictionary, at: Vector2, use_at: bool) -> void:
	var nodes: Array = data.get("nodes", [])
	if _graph == null or nodes.is_empty():
		return
	var min_pos := Vector2(INF, INF)
	for d in nodes:
		var dp: Vector2 = d.pos
		min_pos = Vector2(minf(min_pos.x, dp.x), minf(min_pos.y, dp.y))
	var offset := (at - min_pos) if use_at and at != Vector2.INF else Vector2(40, 40)
	var map := {}
	for c in _ge.get_children():
		if c is GraphNode:
			(c as GraphNode).selected = false
	for d in nodes:
		var new_id := _add_block(d.type, d.pos + offset, d.params)
		map[d.id] = new_id
		var gn := _ge.get_node_or_null(NodePath(new_id)) as GraphNode
		if gn:
			gn.selected = true
	for c in data.get("connections", []):
		if map.has(c.from) and map.has(c.to):
			_ge.connect_node(StringName(map[c.from]), int(c.from_port), StringName(map[c.to]), int(c.to_port))
	_commit("Colar blocos")


func _fit_view() -> void:
	var rect := Rect2()
	var first := true
	for c in _ge.get_children():
		if c is GraphNode:
			var gn := c as GraphNode
			var r := Rect2(gn.position_offset, gn.size)
			rect = r if first else rect.merge(r)
			first = false
	if first or _ge.size.x <= 0:
		return
	rect = rect.grow(60)
	var z: float = clamp(min(_ge.size.x / rect.size.x, _ge.size.y / rect.size.y), 0.35, 1.0)
	_ge.zoom = z
	_ge.scroll_offset = rect.position * z - (_ge.size - rect.size * z) * 0.5


# --- Salvar / desfazer -------------------------------------------------------

## Edições de valores são agrupadas (debounce) num único passo de desfazer.
func _commit_params() -> void:
	if _param_dirty:
		_commit("Editar valores", true)


func _flush() -> void:
	if _save_timer and not _save_timer.is_stopped():
		_save_timer.stop()
		_commit_params()


func _snapshot_nodes() -> Array[Dictionary]:
	for c in _ge.get_children():
		if c is GraphNode and _model.has(str(c.name)):
			_model[str(c.name)]["pos"] = (c as GraphNode).position_offset
	var nodes: Array[Dictionary] = []
	for id in _model:
		nodes.append((_model[id] as Dictionary).duplicate(true))
	return nodes


func _snapshot_connections() -> Array[Dictionary]:
	var conns: Array[Dictionary] = []
	for c in _ge.get_connection_list():
		conns.append({"from": str(c.from_node), "from_port": int(c.from_port), "to": str(c.to_node), "to_port": int(c.to_port)})
	return conns


## Grava o estado atual no recurso como um passo de desfazer (Ctrl+Z).
func _commit(label: String, merge := false) -> void:
	if _loading or _graph == null:
		return
	if label != "Editar valores" and _param_dirty:
		_save_timer.stop()
	_param_dirty = false
	var new_nodes := _snapshot_nodes()
	var new_conns := _snapshot_connections()
	var old_nodes: Array[Dictionary] = _graph.nodes.duplicate(true)
	var old_conns: Array[Dictionary] = _graph.connections.duplicate(true)
	_graph.nodes = new_nodes
	_graph.connections = new_conns
	if plugin:
		var ur: EditorUndoRedoManager = plugin.get_undo_redo()
		ur.create_action("Grafo: " + label, UndoRedo.MERGE_ENDS if merge else UndoRedo.MERGE_DISABLE, _graph)
		ur.add_do_property(_graph, "nodes", new_nodes)
		ur.add_do_property(_graph, "connections", new_conns)
		ur.add_undo_property(_graph, "nodes", old_nodes)
		ur.add_undo_property(_graph, "connections", old_conns)
		ur.add_do_method(self, "_after_history", _graph)
		ur.add_undo_method(self, "_after_history", _graph)
		ur.commit_action(false)
	_persist()
	_update_warnings()
	for inst in _instances:
		if inst != self and is_instance_valid(inst):
			inst.call("_reload_if", _graph)


func _after_history(g: NTBehaviorGraph) -> void:
	_persist_graph(g)
	for inst in _instances:
		if is_instance_valid(inst):
			inst.call("_reload_if", g)


func _persist() -> void:
	_persist_graph(_graph)


static func _persist_graph(g: NTBehaviorGraph) -> void:
	if g == null:
		return
	g.emit_changed()
	var path := g.resource_path
	if path != "" and not path.contains("::"):
		ResourceSaver.save(g)
	elif EditorInterface.has_method("mark_scene_as_unsaved"):
		EditorInterface.call("mark_scene_as_unsaved")


# --- Ao vivo (jogo rodando) --------------------------------------------------

static func broadcast_flash(runner_path: String, id: String) -> void:
	for inst in _instances:
		if is_instance_valid(inst):
			inst.call("debug_flash", runner_path, id)


## Chamado pelo depurador quando um bloco executa no jogo.
func debug_flash(runner_path: String, id: String) -> void:
	if _graph == null or _runner == null or not is_instance_valid(_runner) or not is_visible_in_tree():
		return
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		return
	var my_path := str(root.get_path_to(_runner))
	if my_path != runner_path and not runner_path.ends_with("/" + my_path):
		return
	_live_label.visible = true
	_live_until = Time.get_ticks_msec() + 1500
	var gn := _ge.get_node_or_null(NodePath(id)) as GraphNode
	if gn:
		gn.modulate = Color(1.7, 1.6, 0.7)
		var tw := gn.create_tween()
		tw.tween_property(gn, "modulate", Color.WHITE, 0.6)
	for c in _ge.get_connection_list():
		if str(c.to_node) == id:
			var tw2 := create_tween()
			tw2.tween_method(_set_activity.bind(c.from_node, c.from_port, c.to_node, c.to_port), 1.0, 0.0, 0.6)


func _set_activity(amount: float, from: StringName, from_port: int, to: StringName, to_port: int) -> void:
	if _ge.is_node_connected(from, from_port, to, to_port):
		_ge.set_connection_activity(from, from_port, to, to_port, amount)


# --- Variáveis ---------------------------------------------------------------

func _open_vars() -> void:
	if _graph == null:
		return
	if _vars_dialog == null:
		_vars_dialog = AcceptDialog.new()
		_vars_dialog.title = "Variáveis do grafo"
		_vars_dialog.ok_button_text = "Salvar"
		_vars_dialog.min_size = Vector2i(460, 320)
		var vb := VBoxContainer.new()
		_vars_dialog.add_child(vb)
		var info := Label.new()
		info.text = "Valores iniciais. Use nos blocos Definir/Somar Variável, na condição \"variável\" e em textos com {nome}."
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.custom_minimum_size.x = 420
		vb.add_child(info)
		_vars_box = VBoxContainer.new()
		vb.add_child(_vars_box)
		var add := Button.new()
		add.text = "+ Nova variável"
		add.pressed.connect(_add_var_row.bind("", ""))
		vb.add_child(add)
		_vars_dialog.confirmed.connect(_save_vars)
		add_child(_vars_dialog)
	for c in _vars_box.get_children():
		_vars_box.remove_child(c)
		c.queue_free()
	for k in _graph.variables:
		_add_var_row(str(k), str(_graph.variables[k]))
	_vars_dialog.popup_centered()


func _add_var_row(var_name: String, value: String) -> void:
	var row := HBoxContainer.new()
	var n := LineEdit.new()
	n.placeholder_text = "nome"
	n.text = var_name
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(n)
	var v := LineEdit.new()
	v.placeholder_text = "valor inicial"
	v.text = value
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(v)
	var del := Button.new()
	del.text = "✕"
	del.tooltip_text = "Remover"
	del.pressed.connect(row.queue_free)
	row.add_child(del)
	_vars_box.add_child(row)


func _save_vars() -> void:
	if _graph == null:
		return
	var vars := {}
	for row in _vars_box.get_children():
		if row.is_queued_for_deletion():
			continue
		var n := (row.get_child(0) as LineEdit).text.strip_edges()
		if n != "":
			vars[n] = NTBehaviorLibrary.parse_value((row.get_child(1) as LineEdit).text)
	var old := _graph.variables.duplicate(true)
	if plugin:
		var ur: EditorUndoRedoManager = plugin.get_undo_redo()
		ur.create_action("Grafo: variáveis", UndoRedo.MERGE_DISABLE, _graph)
		ur.add_do_property(_graph, "variables", vars)
		ur.add_undo_property(_graph, "variables", old)
		ur.add_do_method(self, "_after_history", _graph)
		ur.add_undo_method(self, "_after_history", _graph)
		ur.commit_action()
	else:
		_graph.variables = vars
		_persist()
	_refresh_visibility()


# --- Criar / abrir / salvar arquivo ------------------------------------------

func _create_graph_for_runner() -> void:
	if _runner == null or not is_instance_valid(_runner):
		return
	_assign_to_runner(NTBehaviorGraph.create_starter(), "Criar Grafo de Comportamento")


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
		add_child(_file_dialog)
	_file_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE if mode == "save" else EditorFileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.title = "Salvar grafo" if mode == "save" else "Escolher grafo"
	_file_dialog.popup_centered_ratio(0.6)


func _on_file_selected(path: String) -> void:
	if _file_mode == "save" and _graph:
		_flush()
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

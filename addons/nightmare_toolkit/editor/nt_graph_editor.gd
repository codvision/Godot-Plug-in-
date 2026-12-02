@tool
extends VBoxContainer
## Visual editor for NTBehaviorGraph ("Behavior" bottom panel and Configurator tab).
## White wires = execution. Colored wires = data, colored by type:
## Boolean red, Byte dark green, Integer cyan, Float light green, Name lilac,
## String magenta, Text pink, Vector yellow, Rotator purple, Transform orange,
## Object light blue. Unconnected data inputs show an editable default value.

const HELP := "Drag empty space: pan  ·  Shift+drag: box select  ·  Right click or drag a wire into empty space: add node  ·  Delete: remove  ·  Ctrl+C/V/D  ·  Ctrl+Z: undo"
## Empty space added under the last row of every node so it doesn't look cut off.
const NODE_BOTTOM_PADDING := 8.0

## Pins whose text value gets a dropdown (node_type:pin -> list kind).
const PIN_HINTS := {
	"anim_play_state:nome": "animstate", "anim_stop_state:nome": "animstate",
	"socket_attach:socket": "socket", "socket_detach:socket": "socket", "play_anim:animacao": "anim",
}
const VAR_NODE_TYPES := ["get_var", "set_var", "add_var", "array_add", "array_remove", "array_clear"]

static var _instances: Array = []
static var _clipboard: Dictionary = {}

var plugin  # EditorPlugin

var _graph: NTBehaviorGraph
var _runner: Node
var _model := {}        # id -> Dictionary (editable copy)
var _vars := {}         # name -> default value
var _var_types := {}    # name -> type
var _loading := false
var _pending_pos := Vector2.ZERO
var _pending_node := ""
var _pending_port := -1
var _pending_dir := ""  # "" | "from_output" | "from_input"
var _pending_type := ""
var _param_dirty := false
var _live_until := 0
var _panning := false
var _pan_moved := false

var _title: Label
var _live_label: Label
var _status: Label
var _ge: GraphEdit
var _split: HSplitContainer
var _empty: CenterContainer
var _empty_label: Label
var _create_btn: Button
var _open_btn: Button
var _add_btn: Button
var _fit_btn: Button
var _save_as_btn: Button
var _vars_list: ItemList
var _events_list: ItemList
var _search_popup: PopupPanel
var _search_edit: LineEdit
var _search_tree: Tree
var _save_timer: Timer
var _file_dialog: EditorFileDialog
var _file_mode := ""
var _var_dialog: ConfirmationDialog
var _var_name_edit: LineEdit
var _var_type_opt: OptionButton
var _var_default_edit: LineEdit
var _var_editing := ""


func _init() -> void:
	name = "Behavior"
	custom_minimum_size = Vector2(0, 340)

	var bar := HBoxContainer.new()
	add_child(bar)
	_title = Label.new()
	_title.text = "No graph open"
	_title.clip_text = true
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(_title)
	_live_label = Label.new()
	_live_label.text = "● LIVE"
	_live_label.modulate = Color(1, 0.35, 0.3)
	_live_label.visible = false
	_live_label.tooltip_text = "The game is running: nodes light up when they execute."
	bar.add_child(_live_label)
	_add_btn = _bar_button(bar, "+ Add Node", _open_search_from_toolbar, "Opens the node list (also: right click on the background)")
	_fit_btn = _bar_button(bar, "Frame All", _fit_view, "Fits all nodes on screen")
	_save_as_btn = _bar_button(bar, "Save As File...", _ask_file.bind("save"), "Saves the graph as a .tres to reuse in other characters")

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
	_empty_label.text = "Select a \"Behavior\" node (NTBehaviorRunner) in the scene\nor open the Configurator of a CharacterSystem."
	ebox.add_child(_empty_label)
	_create_btn = Button.new()
	_create_btn.text = "Create new graph (with examples)"
	_create_btn.pressed.connect(_create_graph_for_runner)
	ebox.add_child(_create_btn)
	_open_btn = Button.new()
	_open_btn.text = "Use a saved graph (.tres)..."
	_open_btn.pressed.connect(_ask_file.bind("open"))
	ebox.add_child(_open_btn)

	_split = HSplitContainer.new()
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_split)
	_split.add_child(_build_vars_panel())

	_ge = GraphEdit.new()
	_ge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ge.right_disconnects = true
	_ge.minimap_enabled = true
	_ge.connection_request.connect(_on_connect)
	_ge.disconnection_request.connect(_on_disconnect)
	_ge.connection_to_empty.connect(_on_connection_to_empty)
	_ge.connection_from_empty.connect(_on_connection_from_empty)
	_ge.delete_nodes_request.connect(_on_delete)
	_ge.duplicate_nodes_request.connect(_on_duplicate)
	_ge.copy_nodes_request.connect(_on_copy)
	_ge.paste_nodes_request.connect(_on_paste)
	_ge.popup_request.connect(_on_popup)
	_ge.gui_input.connect(_on_graph_input)
	_ge.end_node_move.connect(_on_nodes_moved)
	_split.add_child(_ge)
	_register_connection_types()

	_status = Label.new()
	_status.modulate = Color(1, 1, 1, 0.65)
	_status.clip_text = true
	add_child(_status)

	_build_search_popup()
	_build_var_dialog()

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


## Left mouse on empty space pans the graph (click on a node still selects it).
## Shift/Ctrl + drag keeps Godot's box selection.
func _on_graph_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if mb.shift_pressed or mb.ctrl_pressed or mb.double_click or _is_mouse_over_node():
				return
			_panning = true
			_pan_moved = false
			_ge.mouse_default_cursor_shape = Control.CURSOR_DRAG
			_ge.accept_event()
		elif _panning:
			_panning = false
			_ge.mouse_default_cursor_shape = Control.CURSOR_ARROW
			if not _pan_moved:
				for c in _ge.get_children():
					if c is GraphNode:
						(c as GraphNode).selected = false
			_ge.accept_event()
	elif event is InputEventMouseMotion and _panning:
		var mm := event as InputEventMouseMotion
		if mm.relative.length() > 0.0:
			_pan_moved = true
			_ge.scroll_offset -= mm.relative
		_ge.accept_event()


func _is_mouse_over_node() -> bool:
	var mouse := _ge.get_global_mouse_position()
	for c in _ge.get_children():
		if c is GraphNode and (c as GraphNode).get_global_rect().has_point(mouse):
			return true
	return false


func _bar_button(bar: Control, text: String, cb: Callable, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	bar.add_child(b)
	return b


## Tells GraphEdit which different pin types may connect (numbers, to-text...).
func _register_connection_types() -> void:
	var types: Array = NTBehaviorLibrary.TYPE_IDS.keys()
	for a in types:
		for b in types:
			if a != b and NTBehaviorLibrary.can_connect(a, b):
				_ge.add_valid_connection_type(NTBehaviorLibrary.type_id(a), NTBehaviorLibrary.type_id(b))


# --- Open --------------------------------------------------------------------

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
	_vars = {}
	_var_types = {}
	if _graph:
		_vars = _graph.variables.duplicate(true)
		_var_types = _graph.variable_types.duplicate(true)
		for k in _vars:
			if not _var_types.has(k):
				_var_types[k] = _guess_type(_vars[k])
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
	_refresh_vars_list()
	_refresh_events_list()
	_after_structure_change()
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
	_split.visible = has
	_empty.visible = not has
	for b in [_add_btn, _fit_btn, _save_as_btn]:
		b.disabled = not has
	var runner_ok := _runner != null and is_instance_valid(_runner)
	_create_btn.visible = runner_ok and not has
	_open_btn.visible = runner_ok and not has
	if has:
		var owner_name := String(_runner.name) if runner_ok else "resource"
		var file := _graph.resource_path if _graph.resource_path != "" and not _graph.resource_path.contains("::") else "embedded in scene"
		_title.text = "Behavior Graph — %s (%s)" % [owner_name, file]
	elif runner_ok:
		_title.text = "%s has no graph yet" % _runner.name
		_empty_label.text = "This Behavior node has no graph yet."
	else:
		_title.text = "No graph open"


func _clear_graph_edit() -> void:
	_ge.clear_connections()
	for c in _ge.get_children():
		if c is GraphNode:
			_ge.remove_child(c)
			c.queue_free()


func _guess_type(v: Variant) -> String:
	match typeof(v):
		TYPE_BOOL:
			return "bool"
		TYPE_INT:
			return "int"
		TYPE_FLOAT:
			return "float"
		TYPE_VECTOR3:
			return "vector3"
		TYPE_TRANSFORM3D:
			return "transform"
		TYPE_ARRAY:
			return "array"
		TYPE_OBJECT:
			return "object"
	return "string"


# --- Pins --------------------------------------------------------------------

## Pin type, resolving "any" pins of Get/Set to the variable type.
func _pin_type(d: Dictionary, left: bool, idx: int) -> String:
	var type: String = d.type
	var pins := NTBehaviorLibrary.left_pins(type, d.params) if left else NTBehaviorLibrary.right_pins(type, d.params)
	if idx < 0 or idx >= pins.size():
		return "any"
	var t: String = pins[idx][2]
	if t == "any" and type in ["get_var", "set_var"] and pins[idx][0] == "valor":
		var vt: String = _var_types.get(str(d.params.get("nome", "")), "")
		if vt != "":
			return vt
	return t


func _title_for(d: Dictionary) -> String:
	var def := NTBehaviorLibrary.get_def(d.type)
	var t: String = def.get("title", d.type)
	if d.type in ["get_var", "set_var"]:
		var v := str(d.params.get("nome", ""))
		return "%s %s" % [t, v if v != "" else "(choose)"]
	if d.type == "custom_event":
		return "Custom Event: %s" % str(d.params.get("nome", ""))
	if d.type == "call_event":
		var ev := str(d.params.get("evento", ""))
		return "Call %s" % (ev if ev != "" else "(choose event)")
	return t


# --- Nodes -------------------------------------------------------------------

func _make_graph_node(d: Dictionary) -> GraphNode:
	var type: String = d.type
	var def := NTBehaviorLibrary.get_def(type)
	var kind: String = def.get("kind", "")
	var gn := GraphNode.new()
	gn.name = str(d.id)
	gn.title = _title_for(d)
	gn.position_offset = d.get("pos", Vector2.ZERO)
	gn.custom_minimum_size = Vector2(300 if kind == NTBehaviorLibrary.KIND_NOTE else (170 if kind == NTBehaviorLibrary.KIND_PURE else 220), 0)
	gn.tooltip_text = NTBehaviorLibrary.describe(type)
	gn.set_meta(&"base_title", gn.title)

	for f in def.get("fields", []):
		var field_row := _make_field_row(d, f)
		if field_row:
			gn.add_child(field_row)
	var first_row := gn.get_child_count()

	var left := NTBehaviorLibrary.left_pins(type, d.params)
	var right := NTBehaviorLibrary.right_pins(type, d.params)
	var widgets := {}
	for i in maxi(left.size(), right.size()):
		var row := HBoxContainer.new()
		var lbox := HBoxContainer.new()
		lbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbox)
		var lt := "exec"
		var rt := "exec"
		if i < left.size():
			lt = _pin_type(d, true, i)
			var ll := Label.new()
			ll.text = str(left[i][1])
			lbox.add_child(ll)
			if lt != "exec":
				var w := _make_pin_widget(d, left[i], lt)
				if w:
					lbox.add_child(w)
					widgets[i] = w
		if i < right.size():
			rt = _pin_type(d, false, i)
			var rl := Label.new()
			rl.text = str(right[i][1])
			rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(rl)
		gn.add_child(row)
		gn.set_slot(first_row + i,
			i < left.size(), NTBehaviorLibrary.type_id(lt), NTBehaviorLibrary.type_color(lt),
			i < right.size(), NTBehaviorLibrary.type_id(rt), NTBehaviorLibrary.type_color(rt))
	gn.set_meta(&"pin_widgets", widgets)
	var bottom_pad := Control.new()
	bottom_pad.custom_minimum_size.y = NODE_BOTTOM_PADDING
	bottom_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gn.add_child(bottom_pad)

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


## Editable default value shown on an unconnected data input.
func _make_pin_widget(d: Dictionary, pin: Array, t: String) -> Control:
	var key: String = pin[0]
	var value: Variant = d.params.get(key, pin[3])
	var hint: String = PIN_HINTS.get("%s:%s" % [d.type, key], "")
	if hint != "":
		var opts := _list_for(hint)
		if not opts.is_empty():
			return _make_option(opts, str(value), _on_option_selected.bind(d, key, opts))
	match t:
		"bool":
			var cb := CheckBox.new()
			cb.button_pressed = NTBehaviorLibrary.convert_to(value, "bool")
			cb.toggled.connect(_on_param_changed.bind(d, key))
			return cb
		"float", "int", "byte":
			var sb := SpinBox.new()
			sb.min_value = 0 if t == "byte" else -1000000
			sb.max_value = 255 if t == "byte" else 1000000
			sb.step = 0.01 if t == "float" else 1.0
			sb.allow_greater = t != "byte"
			sb.allow_lesser = t != "byte"
			sb.custom_minimum_size.x = 80
			sb.value = float(NTBehaviorLibrary.convert_to(value, "float"))
			sb.value_changed.connect(_on_spin_changed.bind(d, key, t != "float"))
			return sb
		"vector3", "rotator":
			var v := NTBehaviorLibrary.parse_vector3(value)
			var box := HBoxContainer.new()
			for axis in 3:
				var s := SpinBox.new()
				s.min_value = -100000
				s.max_value = 100000
				s.step = 0.01
				s.allow_greater = true
				s.allow_lesser = true
				s.custom_minimum_size.x = 62
				s.value = v[axis]
				s.tooltip_text = (["Pitch", "Yaw", "Roll"] if t == "rotator" else ["X", "Y", "Z"])[axis]
				s.value_changed.connect(_on_vec_axis_changed.bind(d, key, axis))
				box.add_child(s)
			return box
		"string", "name", "text", "any":
			var le := LineEdit.new()
			le.text = str(value) if value != null else ""
			le.custom_minimum_size.x = 100
			le.text_changed.connect(_on_param_changed.bind(d, key))
			return le
		"object":
			return _dim_label("None" if key != "alvo" else "Self")
		"transform":
			return _dim_label("Identity")
		"array":
			return _dim_label("[ ]")
	return null


func _dim_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.modulate = Color(1, 1, 1, 0.45)
	return l


func _make_option(opts: Array, current: String, cb: Callable) -> OptionButton:
	if not opts.has(current):
		opts.append(current)
	var ob := OptionButton.new()
	for o in opts:
		ob.add_item(str(o) if str(o) != "" else "(none)")
	ob.select(opts.find(current))
	ob.item_selected.connect(cb)
	return ob


## Fixed settings of a node (take no wires).
func _make_field_row(d: Dictionary, spec: Array) -> Control:
	var key: String = spec[0]
	var type: String = spec[2]
	var value: Variant = d.params.get(key, spec[3])
	if type == "hidden":
		return null
	if type == "args":
		return _make_args_editor(d)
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
	l.modulate = Color(1, 1, 1, 0.7)
	row.add_child(l)
	var w: Control
	match type:
		"bool":
			var cb := CheckBox.new()
			cb.button_pressed = bool(value)
			cb.toggled.connect(_on_param_changed.bind(d, key))
			w = cb
		"float", "int":
			var sb := SpinBox.new()
			sb.min_value = -100000
			sb.max_value = 100000
			sb.allow_greater = true
			sb.allow_lesser = true
			sb.step = 1.0 if type == "int" else 0.01
			sb.value = float(value) if value != null else 0.0
			sb.value_changed.connect(_on_spin_changed.bind(d, key, type == "int"))
			w = sb
		"enum":
			var opts: Array = (spec[4] as Array).duplicate()
			w = _make_option(opts, str(value), _on_option_selected.bind(d, key, opts))
		"action":
			var opts := _project_actions()
			w = _make_option(opts, str(value), _on_option_selected.bind(d, key, opts))
		"var":
			var opts: Array = _vars.keys()
			opts.sort()
			opts.push_front("")
			w = _make_option(opts, str(value), _on_var_field_selected.bind(d, key, opts))
		"customevent":
			var opts: Array = _custom_event_names()
			opts.push_front("")
			w = _make_option(opts, str(value), _on_call_event_selected.bind(d, opts))
			if str(value) != "":
				var box := HBoxContainer.new()
				box.add_child(w)
				var go := Button.new()
				go.text = "→"
				go.tooltip_text = "Go to the Custom Event"
				go.pressed.connect(_focus_custom_event.bind(str(value)))
				box.add_child(go)
				w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				w = box
		"anim", "animstate", "socket":
			var opts := _list_for(type)
			if opts.is_empty():
				var le := LineEdit.new()
				le.text = str(value) if value != null else ""
				le.text_changed.connect(_on_param_changed.bind(d, key))
				w = le
			else:
				w = _make_option(opts, str(value), _on_option_selected.bind(d, key, opts))
		_:
			if type.begins_with("resource:"):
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
	w.custom_minimum_size.x = maxf(w.custom_minimum_size.x, 110)
	row.add_child(w)
	return row


func _on_param_changed(value: Variant, d: Dictionary, key: String) -> void:
	_set_param(d, key, value)


func _on_spin_changed(value: float, d: Dictionary, key: String, as_int: bool) -> void:
	_set_param(d, key, int(value) if as_int else value)


func _on_option_selected(idx: int, d: Dictionary, key: String, opts: Array) -> void:
	_set_param(d, key, str(opts[idx]))


func _on_var_field_selected(idx: int, d: Dictionary, key: String, opts: Array) -> void:
	d.params[key] = str(opts[idx])
	# the pin type depends on the variable: rebuild the node
	_commit("Change variable")
	_open(_graph)


func _on_text_edit_changed(d: Dictionary, key: String, te: TextEdit) -> void:
	_set_param(d, key, te.text)


func _on_vec_axis_changed(value: float, d: Dictionary, key: String, axis: int) -> void:
	var v := NTBehaviorLibrary.parse_vector3(d.params.get(key, Vector3.ZERO))
	v[axis] = value
	_set_param(d, key, v)


func _project_actions() -> Array:
	var out: Array = []
	for prop in ProjectSettings.get_property_list():
		var n: String = prop.name
		if n.begins_with("input/"):
			out.append(n.substr(6))
	out.sort()
	return out


func _list_for(kind: String) -> Array:
	match kind:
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
	var old_name := str(d.params.get("nome", "")) if d.type == "custom_event" and key == "nome" else ""
	d.params[key] = value
	if old_name != "":
		# renaming a Custom Event renames its Call nodes too
		for id in _model:
			var m: Dictionary = _model[id]
			if m.type == "call_event" and str(m.params.get("evento", "")) == old_name:
				m.params["evento"] = str(value)
		_update_titles()
	_param_dirty = true
	_save_timer.start()


func _update_titles() -> void:
	for c in _ge.get_children():
		if c is GraphNode and _model.has(str(c.name)):
			var t := _title_for(_model[str(c.name)])
			c.set_meta(&"base_title", t)
			(c as GraphNode).title = t


# --- Custom Events with parameters ---------------------------------------------

func _custom_event_names() -> Array:
	var out: Array = []
	for id in _model:
		var d: Dictionary = _model[id]
		if d.type == "custom_event":
			var n := str(d.params.get("nome", ""))
			if n != "" and not out.has(n):
				out.append(n)
	out.sort()
	return out


func _custom_event_node(event_name: String) -> Dictionary:
	for id in _model:
		var d: Dictionary = _model[id]
		if d.type == "custom_event" and str(d.params.get("nome", "")) == event_name:
			return d
	return {}


## Parameter list editor shown inside a Custom Event node.
func _make_args_editor(d: Dictionary) -> Control:
	var box := VBoxContainer.new()
	var title := Label.new()
	title.text = "Parameters"
	title.modulate = Color(1, 1, 1, 0.7)
	box.add_child(title)
	var args: Array = d.params.get("_args", [])
	for i in args.size():
		var row := HBoxContainer.new()
		var le := LineEdit.new()
		le.text = str(args[i][0])
		le.custom_minimum_size.x = 90
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.text_submitted.connect(_on_arg_renamed.bind(d, i))
		le.focus_exited.connect(_on_arg_rename_focus.bind(le, d, i))
		row.add_child(le)
		var ob := OptionButton.new()
		for t in NTBehaviorLibrary.VAR_TYPES:
			ob.add_item(str(t).capitalize())
			ob.set_item_icon(ob.item_count - 1, _color_icon(NTBehaviorLibrary.type_color(t)))
		ob.select(maxi(NTBehaviorLibrary.VAR_TYPES.find(str(args[i][1])), 0))
		ob.item_selected.connect(_on_arg_type_selected.bind(d, i))
		row.add_child(ob)
		var del := Button.new()
		del.text = "✕"
		del.tooltip_text = "Remove parameter"
		del.pressed.connect(_on_arg_removed.bind(d, i))
		row.add_child(del)
		box.add_child(row)
	var add := Button.new()
	add.text = "+ Add Parameter"
	add.pressed.connect(_on_arg_added.bind(d))
	box.add_child(add)
	return box


func _on_arg_added(d: Dictionary) -> void:
	var args: Array = d.params.get("_args", [])
	var n := args.size() + 1
	var name_try := "param%d" % n
	while args.any(func(a): return str(a[0]) == name_try):
		n += 1
		name_try = "param%d" % n
	args.append([name_try, "float"])
	d.params["_args"] = args
	_sync_event_args(d, "Add parameter")


func _on_arg_removed(d: Dictionary, i: int) -> void:
	var args: Array = d.params.get("_args", [])
	if i < args.size():
		args.remove_at(i)
	_sync_event_args(d, "Remove parameter")


func _on_arg_type_selected(idx: int, d: Dictionary, i: int) -> void:
	var args: Array = d.params.get("_args", [])
	if i < args.size():
		args[i] = [args[i][0], NTBehaviorLibrary.VAR_TYPES[idx]]
	_sync_event_args(d, "Parameter type")


func _on_arg_renamed(text: String, d: Dictionary, i: int) -> void:
	var args: Array = d.params.get("_args", [])
	var new_name := text.strip_edges().replace(" ", "_")
	if i >= args.size() or new_name == "" or new_name == str(args[i][0]):
		return
	if args.any(func(a): return str(a[0]) == new_name):
		_status.text = "A parameter named \"%s\" already exists." % new_name
		return
	args[i] = [new_name, args[i][1]]
	_sync_event_args(d, "Rename parameter")


func _on_arg_rename_focus(le: LineEdit, d: Dictionary, i: int) -> void:
	_on_arg_renamed(le.text, d, i)


## Copies the Custom Event parameters to every Call node of that event,
## drops wires that no longer fit and rebuilds the graph.
func _sync_event_args(d: Dictionary, label: String) -> void:
	var ev := str(d.params.get("nome", ""))
	var args: Array = d.params.get("_args", [])
	for id in _model:
		var m: Dictionary = _model[id]
		if m.type == "call_event" and str(m.params.get("evento", "")) == ev:
			m.params["_args"] = args.duplicate(true)
	_drop_invalid_connections()
	_commit(label)
	_open(_graph)


func _on_call_event_selected(idx: int, d: Dictionary, opts: Array) -> void:
	var ev := str(opts[idx])
	d.params["evento"] = ev
	var src := _custom_event_node(ev)
	d.params["_args"] = (src.params.get("_args", []) as Array).duplicate(true) if not src.is_empty() else []
	_drop_invalid_connections()
	_commit("Choose event")
	_open(_graph)


## Removes wires whose pins no longer exist (after parameters change).
func _drop_invalid_connections() -> void:
	for c in _ge.get_connection_list():
		var f := str(c.from_node)
		var t := str(c.to_node)
		if not _model.has(f) or not _model.has(t):
			continue
		var fd: Dictionary = _model[f]
		var td: Dictionary = _model[t]
		if int(c.from_port) >= NTBehaviorLibrary.right_pins(fd.type, fd.params).size() \
				or int(c.to_port) >= NTBehaviorLibrary.left_pins(td.type, td.params).size():
			_ge.disconnect_node(c.from_node, c.from_port, c.to_node, c.to_port)


func _focus_node(id: String) -> void:
	var gn := _ge.get_node_or_null(NodePath(id)) as GraphNode
	if gn == null:
		return
	for c in _ge.get_children():
		if c is GraphNode:
			(c as GraphNode).selected = false
	gn.selected = true
	_ge.scroll_offset = (gn.position_offset + gn.size * 0.5) * _ge.zoom - _ge.size * 0.5


func _focus_custom_event(event_name: String) -> void:
	var d := _custom_event_node(event_name)
	if not d.is_empty():
		_focus_node(str(d.id))


## Hides default-value widgets of connected inputs and updates warnings.
func _after_structure_change() -> void:
	var connected_in := {}
	var has_in := {}
	var has_out := {}
	for c in _ge.get_connection_list():
		connected_in["%s:%d" % [c.to_node, c.to_port]] = true
		has_out[str(c.from_node)] = true
		has_in[str(c.to_node)] = true
	for c in _ge.get_children():
		if not c is GraphNode or not _model.has(str(c.name)):
			continue
		var gn := c as GraphNode
		var id := str(gn.name)
		var widgets: Dictionary = gn.get_meta(&"pin_widgets", {})
		for port in widgets:
			(widgets[port] as Control).visible = not connected_in.has("%s:%d" % [id, port])
		var d: Dictionary = _model[id]
		var type: String = d.type
		var kind := NTBehaviorLibrary.kind_of(type)
		var warn := ""
		if kind == NTBehaviorLibrary.KIND_EVENT and not has_out.has(id):
			warn = "This event is not connected to anything."
		elif kind == NTBehaviorLibrary.KIND_EXEC and not has_in.has(id):
			warn = "Nothing is connected to the white input: this node never runs."
		elif kind == NTBehaviorLibrary.KIND_PURE and not has_out.has(id):
			warn = "Result not used."
		if type == "call_event":
			var ev := str(d.params.get("evento", ""))
			if ev == "" or _custom_event_node(ev).is_empty():
				warn = "Choose an existing Custom Event."
		if type in VAR_NODE_TYPES:
			var v := str(d.params.get("nome", ""))
			if v == "" or not _vars.has(v):
				warn = "Choose an existing variable (My Variables panel)."
		gn.title = str(gn.get_meta(&"base_title", gn.title)) + ("  ⚠" if warn != "" else "")
		gn.tooltip_text = NTBehaviorLibrary.describe(type) + ("\n⚠ " + warn if warn != "" else "")


# --- My Variables panel ------------------------------------------------------

func _build_vars_panel() -> Control:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 210
	var title := Label.new()
	title.text = "My Variables"
	title.add_theme_font_size_override("font_size", 15)
	box.add_child(title)
	_vars_list = ItemList.new()
	_vars_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vars_list.item_activated.connect(func(_i: int): _edit_selected_var())
	_vars_list.tooltip_text = "Double click: edit"
	box.add_child(_vars_list)
	var r1 := HBoxContainer.new()
	box.add_child(r1)
	_small(r1, "+ Add", _add_var, "New variable")
	_small(r1, "Edit", _edit_selected_var, "")
	_small(r1, "✕", _delete_selected_var, "Delete variable")
	var r2 := HBoxContainer.new()
	box.add_child(r2)
	_small(r2, "Get ▸", _add_var_node.bind("get_var"), "Adds a Get node for the selected variable")
	_small(r2, "Set ▸", _add_var_node.bind("set_var"), "Adds a Set node for the selected variable")
	var ev_title := Label.new()
	ev_title.text = "Custom Events"
	ev_title.add_theme_font_size_override("font_size", 15)
	box.add_child(ev_title)
	_events_list = ItemList.new()
	_events_list.custom_minimum_size.y = 110
	_events_list.tooltip_text = "Click: go to the event"
	_events_list.item_selected.connect(_on_event_list_selected)
	box.add_child(_events_list)
	var r3 := HBoxContainer.new()
	box.add_child(r3)
	_small(r3, "+ Event", _add_custom_event, "New Custom Event")
	_small(r3, "Call ▸", _add_call_for_selected_event, "Adds a Call node for the selected event")
	return box


func _refresh_events_list() -> void:
	if _events_list == null:
		return
	_events_list.clear()
	for ev in _custom_event_names():
		var src := _custom_event_node(ev)
		var args: Array = src.params.get("_args", [])
		var parts := PackedStringArray()
		for a in args:
			parts.append("%s: %s" % [a[0], str(a[1]).capitalize()])
		var sig := ", ".join(parts)
		var idx := _events_list.add_item("⚡ %s(%s)" % [ev, sig])
		_events_list.set_item_metadata(idx, ev)


func _on_event_list_selected(idx: int) -> void:
	_focus_custom_event(str(_events_list.get_item_metadata(idx)))


func _add_custom_event() -> void:
	if _graph == null:
		return
	var n := 1
	while _custom_event_names().has("event_%d" % n):
		n += 1
	var pos := (_ge.scroll_offset + _ge.size * 0.5) / _ge.zoom - Vector2(130, 40)
	var id := _add_block("custom_event", pos, {"nome": "event_%d" % n})
	_commit("Add Custom Event")
	_open(_graph)
	_focus_node(id)


func _add_call_for_selected_event() -> void:
	var sel := _events_list.get_selected_items()
	if sel.is_empty() or _graph == null:
		_status.text = "Select a Custom Event in the list first."
		return
	var ev := str(_events_list.get_item_metadata(sel[0]))
	var src := _custom_event_node(ev)
	var pos := (_ge.scroll_offset + _ge.size * 0.5) / _ge.zoom - Vector2(100, 30)
	_add_block("call_event", pos, {"evento": ev, "_args": (src.params.get("_args", []) as Array).duplicate(true)})
	_commit("Add Call")
	_open(_graph)


func _small(parent: Control, text: String, cb: Callable, tip: String) -> void:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	parent.add_child(b)


func _refresh_vars_list() -> void:
	_vars_list.clear()
	var names: Array = _vars.keys()
	names.sort()
	for n in names:
		var t: String = _var_types.get(n, "string")
		var idx := _vars_list.add_item("● %s : %s = %s" % [n, t.capitalize(), _short(_vars[n])])
		_vars_list.set_item_metadata(idx, n)
		_vars_list.set_item_custom_fg_color(idx, NTBehaviorLibrary.type_color(t).lightened(0.2))
		_vars_list.set_item_tooltip(idx, NTBehaviorLibrary.TYPE_LABELS.get(t, t))


func _short(v: Variant) -> String:
	var s := str(v)
	return s if s.length() < 18 else s.substr(0, 16) + "…"


func _selected_var() -> String:
	var sel := _vars_list.get_selected_items()
	return str(_vars_list.get_item_metadata(sel[0])) if sel.size() > 0 else ""


func _build_var_dialog() -> void:
	_var_dialog = ConfirmationDialog.new()
	_var_dialog.title = "Variable"
	_var_dialog.min_size = Vector2i(420, 200)
	var grid := GridContainer.new()
	grid.columns = 2
	_var_dialog.add_child(grid)
	var l1 := Label.new()
	l1.text = "Name"
	grid.add_child(l1)
	_var_name_edit = LineEdit.new()
	_var_name_edit.custom_minimum_size.x = 260
	grid.add_child(_var_name_edit)
	var l2 := Label.new()
	l2.text = "Type"
	grid.add_child(l2)
	_var_type_opt = OptionButton.new()
	for t in NTBehaviorLibrary.VAR_TYPES:
		_var_type_opt.add_item(NTBehaviorLibrary.TYPE_LABELS.get(t, t))
		_var_type_opt.set_item_icon(_var_type_opt.item_count - 1, _color_icon(NTBehaviorLibrary.type_color(t)))
	grid.add_child(_var_type_opt)
	var l3 := Label.new()
	l3.text = "Default value"
	grid.add_child(l3)
	_var_default_edit = LineEdit.new()
	_var_default_edit.placeholder_text = "e.g. 100, true, hello, 0,1,0"
	grid.add_child(_var_default_edit)
	_var_dialog.confirmed.connect(_save_var)
	add_child(_var_dialog)


func _color_icon(c: Color) -> Texture2D:
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return ImageTexture.create_from_image(img)


func _add_var() -> void:
	if _graph == null:
		return
	_var_editing = ""
	var n := 1
	while _vars.has("new_var_%d" % n):
		n += 1
	_var_name_edit.text = "new_var_%d" % n
	_var_type_opt.select(0)
	_var_default_edit.text = "false"
	_var_dialog.title = "New Variable"
	_var_dialog.popup_centered()
	_var_name_edit.grab_focus.call_deferred()


func _edit_selected_var() -> void:
	var v := _selected_var()
	if v == "":
		return
	_var_editing = v
	_var_name_edit.text = v
	_var_type_opt.select(maxi(NTBehaviorLibrary.VAR_TYPES.find(_var_types.get(v, "string")), 0))
	var dv = _vars[v]
	_var_default_edit.text = "%s,%s,%s" % [dv.x, dv.y, dv.z] if dv is Vector3 else str(dv)
	_var_dialog.title = "Edit Variable"
	_var_dialog.popup_centered()


func _save_var() -> void:
	var new_name := _var_name_edit.text.strip_edges().replace(" ", "_")
	if new_name == "":
		_status.text = "Variable name can't be empty."
		return
	if new_name != _var_editing and _vars.has(new_name):
		_status.text = "A variable named \"%s\" already exists." % new_name
		return
	var t: String = NTBehaviorLibrary.VAR_TYPES[_var_type_opt.selected]
	var raw := _var_default_edit.text
	var value: Variant = NTBehaviorLibrary.default_for_type(t) if raw.strip_edges() == "" or t in ["object", "array", "transform"] else NTBehaviorLibrary.convert_to(raw, t)
	if _var_editing != "" and _var_editing != new_name:
		_vars.erase(_var_editing)
		_var_types.erase(_var_editing)
		for id in _model:
			var d: Dictionary = _model[id]
			if d.type in VAR_NODE_TYPES and str(d.params.get("nome", "")) == _var_editing:
				d.params["nome"] = new_name
	_vars[new_name] = value
	_var_types[new_name] = t
	_commit("Variable " + new_name)
	_open(_graph)
	_status.text = "Variable \"%s\" (%s) saved." % [new_name, t]


func _delete_selected_var() -> void:
	var v := _selected_var()
	if v == "":
		return
	_vars.erase(v)
	_var_types.erase(v)
	_commit("Delete variable " + v)
	_open(_graph)


func _add_var_node(type: String) -> void:
	var v := _selected_var()
	if v == "" or _graph == null:
		_status.text = "Select a variable first."
		return
	var pos := (_ge.scroll_offset + _ge.size * 0.5) / _ge.zoom - Vector2(100, 30)
	_add_block(type, pos, {"nome": v})
	_commit(type.capitalize())
	_open(_graph)


# --- Node search -------------------------------------------------------------

func _build_search_popup() -> void:
	_search_popup = PopupPanel.new()
	_search_popup.size = Vector2i(360, 460)
	var vb := VBoxContainer.new()
	_search_popup.add_child(vb)
	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Search node... (e.g. branch, add, print, get)"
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
	hint.text = "Enter or double click to add"
	hint.modulate = Color(1, 1, 1, 0.5)
	vb.add_child(hint)
	add_child(_search_popup)


## First pin index of `type` compatible with the dragged wire (or -1).
func _compatible_pin(type: String, params: Dictionary) -> int:
	if _pending_dir == "":
		return 0
	var d := {"type": type, "params": params}
	if _pending_dir == "from_output":
		var pins := NTBehaviorLibrary.left_pins(type, params)
		for i in pins.size():
			if NTBehaviorLibrary.can_connect(_pending_type, _pin_type(d, true, i)):
				return i
	else:
		var pins := NTBehaviorLibrary.right_pins(type, params)
		for i in pins.size():
			if NTBehaviorLibrary.can_connect(_pin_type(d, false, i), _pending_type):
				return i
	return -1


func _fill_search(query: String = "") -> void:
	_search_tree.clear()
	var root := _search_tree.create_item()
	var q := query.strip_edges().to_lower()
	var first: TreeItem = null
	var entries := {}  # category -> [[title, desc, type, params, kind]]
	for type in NTBehaviorLibrary.NODES:
		var def: Dictionary = NTBehaviorLibrary.NODES[type]
		if type in ["get_var", "set_var"]:
			continue
		var cat: String = def.cat
		if not entries.has(cat):
			entries[cat] = []
		entries[cat].append([def.title, NTBehaviorLibrary.describe(type), type, {}, def.kind])
	# custom events: "Call X"
	for ev in _custom_event_names():
		var src := _custom_event_node(ev)
		var ev_args: Array = (src.params.get("_args", []) as Array).duplicate(true)
		if not entries.has("Events"):
			entries["Events"] = []
		entries["Events"].push_front(["Call %s" % ev, "Calls the Custom Event %s" % ev, "call_event", {"evento": ev, "_args": ev_args}, "exec"])
	# variables: "Get X" / "Set X"
	var var_names: Array = _vars.keys()
	var_names.sort()
	for v in var_names:
		if not entries.has("Variables"):
			entries["Variables"] = []
		entries["Variables"].push_front(["Set %s" % v, "Sets variable %s" % v, "set_var", {"nome": v}, "exec"])
		entries["Variables"].push_front(["Get %s" % v, "Reads variable %s" % v, "get_var", {"nome": v}, "pure"])
	for cat in NTBehaviorLibrary.CATEGORY_ORDER:
		if not entries.has(cat):
			continue
		var cat_item: TreeItem = null
		for e in entries[cat]:
			var title: String = e[0]
			if q != "" and not (title.to_lower().contains(q) or str(e[1]).to_lower().contains(q)):
				continue
			if _compatible_pin(e[2], e[3]) < 0:
				continue
			if cat_item == null:
				cat_item = _search_tree.create_item(root)
				cat_item.set_text(0, cat)
				cat_item.set_selectable(0, false)
			var item := _search_tree.create_item(cat_item)
			item.set_text(0, title)
			item.set_tooltip_text(0, str(e[1]))
			item.set_custom_color(0, NTBehaviorLibrary.KIND_COLORS.get(e[4], Color.GRAY).lightened(0.55))
			item.set_metadata(0, {"type": e[2], "params": e[3]})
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


func _clear_pending() -> void:
	_pending_node = ""
	_pending_port = -1
	_pending_dir = ""
	_pending_type = ""


func _open_search_from_toolbar() -> void:
	_clear_pending()
	_pending_pos = (_ge.scroll_offset + _ge.size * 0.5) / _ge.zoom - Vector2(130, 40)
	_open_search(_add_btn.get_screen_position() + Vector2(0, _add_btn.size.y))


func _on_popup(at_position: Vector2) -> void:
	_clear_pending()
	_pending_pos = (at_position + _ge.scroll_offset) / _ge.zoom
	_open_search(_ge.get_screen_position() + at_position)


func _on_connection_to_empty(from_node: StringName, from_port: int, release_position: Vector2) -> void:
	_pending_node = str(from_node)
	_pending_port = from_port
	_pending_dir = "from_output"
	_pending_type = _pin_type(_model[_pending_node], false, from_port) if _model.has(_pending_node) else "any"
	_pending_pos = (release_position + _ge.scroll_offset) / _ge.zoom
	_open_search(_ge.get_screen_position() + release_position)


func _on_connection_from_empty(to_node: StringName, to_port: int, release_position: Vector2) -> void:
	_pending_node = str(to_node)
	_pending_port = to_port
	_pending_dir = "from_input"
	_pending_type = _pin_type(_model[_pending_node], true, to_port) if _model.has(_pending_node) else "any"
	_pending_pos = (release_position + _ge.scroll_offset) / _ge.zoom - Vector2(220, 0)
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
	var meta: Dictionary = item.get_metadata(0)
	var type: String = meta.type
	var params: Dictionary = meta.params
	var pin := _compatible_pin(type, params)
	var id := _add_block(type, _pending_pos, params)
	if _pending_node != "" and _model.has(_pending_node) and pin >= 0:
		if _pending_dir == "from_output":
			_connect_checked(StringName(_pending_node), _pending_port, StringName(id), pin)
		else:
			_connect_checked(StringName(id), pin, StringName(_pending_node), _pending_port)
	_clear_pending()
	_commit("Add node")


# --- Editing -----------------------------------------------------------------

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


## Connects respecting the rules: an exec output has one wire, a data input has one wire.
func _connect_checked(from: StringName, from_port: int, to: StringName, to_port: int) -> bool:
	if from == to or not _model.has(str(from)) or not _model.has(str(to)):
		return false
	var ft := _pin_type(_model[str(from)], false, from_port)
	var tt := _pin_type(_model[str(to)], true, to_port)
	if not NTBehaviorLibrary.can_connect(ft, tt):
		_status.text = "Can't connect %s to %s." % [ft.capitalize(), tt.capitalize()]
		return false
	for c in _ge.get_connection_list():
		var same_exec_out: bool = ft == "exec" and c.from_node == from and c.from_port == from_port
		var same_data_in: bool = tt != "exec" and c.to_node == to and c.to_port == to_port
		if same_exec_out or same_data_in:
			_ge.disconnect_node(c.from_node, c.from_port, c.to_node, c.to_port)
	_ge.connect_node(from, from_port, to, to_port)
	_status.text = ""
	return true


func _on_connect(from: StringName, from_port: int, to: StringName, to_port: int) -> void:
	if _ge.is_node_connected(from, from_port, to, to_port):
		return
	if _connect_checked(from, from_port, to, to_port):
		_commit("Connect")


func _on_disconnect(from: StringName, from_port: int, to: StringName, to_port: int) -> void:
	_ge.disconnect_node(from, from_port, to, to_port)
	_commit("Disconnect")


func _on_delete(names: Array) -> void:
	for nm in names:
		_remove_block(str(nm))
	_commit("Delete nodes")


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
	_commit("Move nodes", true)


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
	_paste(_snapshot_selection(), Vector2.ZERO, false)


func _paste(data: Dictionary, at: Vector2, use_at: bool) -> void:
	var nodes: Array = data.get("nodes", [])
	if _graph == null or nodes.is_empty():
		return
	var min_pos := Vector2(INF, INF)
	for d in nodes:
		var dp: Vector2 = d.pos
		min_pos = Vector2(minf(min_pos.x, dp.x), minf(min_pos.y, dp.y))
	var offset := (at - min_pos) if use_at else Vector2(40, 40)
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
	_commit("Paste nodes")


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


# --- Save / undo -------------------------------------------------------------

func _commit_params() -> void:
	if _param_dirty:
		_commit("Edit values", true)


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


## Writes the current state to the resource as an undo step (Ctrl+Z).
func _commit(label: String, merge := false) -> void:
	if _loading or _graph == null:
		return
	if label != "Edit values" and _param_dirty:
		_save_timer.stop()
	_param_dirty = false
	var new_nodes := _snapshot_nodes()
	var new_conns := _snapshot_connections()
	var new_vars := _vars.duplicate(true)
	var new_types := _var_types.duplicate(true)
	var old_nodes: Array[Dictionary] = _graph.nodes.duplicate(true)
	var old_conns: Array[Dictionary] = _graph.connections.duplicate(true)
	var old_vars := _graph.variables.duplicate(true)
	var old_types := _graph.variable_types.duplicate(true)
	_graph.nodes = new_nodes
	_graph.connections = new_conns
	_graph.variables = new_vars
	_graph.variable_types = new_types
	if plugin:
		var ur: EditorUndoRedoManager = plugin.get_undo_redo()
		ur.create_action("Graph: " + label, UndoRedo.MERGE_ENDS if merge else UndoRedo.MERGE_DISABLE, _graph)
		ur.add_do_property(_graph, "nodes", new_nodes)
		ur.add_do_property(_graph, "connections", new_conns)
		ur.add_do_property(_graph, "variables", new_vars)
		ur.add_do_property(_graph, "variable_types", new_types)
		ur.add_undo_property(_graph, "nodes", old_nodes)
		ur.add_undo_property(_graph, "connections", old_conns)
		ur.add_undo_property(_graph, "variables", old_vars)
		ur.add_undo_property(_graph, "variable_types", old_types)
		ur.add_do_method(self, "_after_history", _graph)
		ur.add_undo_method(self, "_after_history", _graph)
		ur.commit_action(false)
	_persist()
	_after_structure_change()
	_refresh_vars_list()
	_refresh_events_list()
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


# --- Live debugging (game running) -------------------------------------------

static func broadcast_flash(runner_path: String, id: String) -> void:
	for inst in _instances:
		if is_instance_valid(inst):
			inst.call("debug_flash", runner_path, id)


## Called by the debugger when a node runs in the game.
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


# --- Create / open / save file -----------------------------------------------

func _create_graph_for_runner() -> void:
	if _runner == null or not is_instance_valid(_runner):
		return
	_assign_to_runner(NTBehaviorGraph.create_starter(), "Create Behavior Graph")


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
		_file_dialog.add_filter("*.tres", "Behavior Graph")
		_file_dialog.file_selected.connect(_on_file_selected)
		add_child(_file_dialog)
	_file_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE if mode == "save" else EditorFileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.title = "Save graph" if mode == "save" else "Choose graph"
	_file_dialog.popup_centered_ratio(0.6)


func _on_file_selected(path: String) -> void:
	if _file_mode == "save" and _graph:
		_flush()
		var err := ResourceSaver.save(_graph, path)
		if err != OK:
			push_error("Could not save the graph to " + path)
			return
		_graph.take_over_path(path)
		EditorInterface.get_resource_filesystem().update_file(path)
		if EditorInterface.has_method("mark_scene_as_unsaved"):
			EditorInterface.call("mark_scene_as_unsaved")
		_refresh_visibility()
	elif _file_mode == "open":
		var g := load(path) as NTBehaviorGraph
		if g == null:
			push_error("The chosen file is not a Behavior Graph.")
			return
		_assign_to_runner(g, "Use saved graph")

@tool
extends Window
## CharacterSystem "Animation Editor".
## States tab: list of states (name + animation + when to play), as many as you want.
## Sockets tab: points attached to skeleton bones to hold objects.
## Center: 3D viewport playing the selected animation.

const Builder := preload("res://addons/nightmare_toolkit/editor/nt_character_builder.gd")
const AnimTools := preload("res://addons/nightmare_toolkit/editor/cs_anim_tools.gd")
const SOCKETS := "Sockets"

var plugin  # EditorPlugin

var _ch: Node
var _tabs: TabContainer
var _state_list: ItemList
var _socket_list: ItemList
var _details: VBoxContainer
var _status: Label
var _sel_state := -1
var _sel_socket := ""

var _vp: SubViewport
var _pivot: Node3D
var _cam: Camera3D
var _prev_ap: AnimationPlayer
var _prev_anim: StringName = &""
var _orbit := Vector2(0.6, 0.2)
var _zoom := 3.5
var _target := Vector3(0, 0.6, 0)
var _dragging := false
var _play_btn: Button
var _timeline: HSlider
var _time_label: Label
var _anim_label: Label
var _setting_slider := false

var _object_dialog: EditorFileDialog
var _import_dialog: Window
var _refresh_timer: Timer
var _self_change := false
var _last_self_change := 0
var _history_connected := false


func _init() -> void:
	title = "Animation Editor"
	size = Vector2i(1320, 800)
	min_size = Vector2i(950, 560)
	transient = true
	exclusive = false
	visible = false
	close_requested.connect(hide)

	_refresh_timer = Timer.new()
	_refresh_timer.one_shot = true
	_refresh_timer.wait_time = 0.15
	_refresh_timer.timeout.connect(refresh_all)
	add_child(_refresh_timer)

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

	var bar := HBoxContainer.new()
	outer.add_child(bar)
	_bar_btn(bar, "↶ Undo", _history_step.bind(true))
	_bar_btn(bar, "↷ Redo", _history_step.bind(false))
	bar.add_child(VSeparator.new())
	_bar_btn(bar, "💾 Save Scene", _save_scene)
	_bar_btn(bar, "▶ Play Scene", _play_scene)
	_bar_btn(bar, "↻ Refresh", refresh_all)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.modulate = Color(1, 1, 1, 0.6)
	_status.clip_text = true
	bar.add_child(_status)
	_bar_btn(bar, "Close", hide)

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(split)

	# Left: States / Sockets tabs
	_tabs = TabContainer.new()
	_tabs.custom_minimum_size.x = 300
	_tabs.tab_changed.connect(_on_tab_changed)
	split.add_child(_tabs)
	_tabs.add_child(_build_states_tab())
	_tabs.add_child(_build_sockets_tab())

	var split2 := HSplitContainer.new()
	split2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(split2)
	split2.add_child(_build_preview())

	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 360
	split2.add_child(right)
	_section(right, "Details")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_details = VBoxContainer.new()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_details)


func _build_states_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "States"
	var imp := Button.new()
	imp.text = "📥 Import Animations (Mixamo / other files)..."
	imp.tooltip_text = "Binds animations from other files (e.g. Mixamo without skin) to this character skeleton."
	imp.custom_minimum_size.y = 34
	imp.pressed.connect(_open_import)
	box.add_child(imp)
	var fix_tracks := Button.new()
	fix_tracks.text = "🔧 Fix Animation Tracks"
	fix_tracks.tooltip_text = "Rebinds every animation to the current skeleton and removes tracks of missing bones.\nUse it when you see \"couldn't resolve track\" warnings or after swapping the model."
	fix_tracks.pressed.connect(_fix_tracks)
	box.add_child(fix_tracks)
	var info := Label.new()
	info.text = "The first state (top to bottom) whose condition is true is the one that plays."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.modulate = Color(1, 1, 1, 0.6)
	box.add_child(info)
	_state_list = ItemList.new()
	_state_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_state_list.item_selected.connect(_on_state_selected)
	box.add_child(_state_list)
	var row1 := HBoxContainer.new()
	box.add_child(row1)
	_small_btn(row1, "+ New", _add_state, "Adds a new state at the top (Manual condition)")
	_small_btn(row1, "Duplicate", _duplicate_state, "")
	_small_btn(row1, "↑", _move_state.bind(-1), "Move up (higher priority)")
	_small_btn(row1, "↓", _move_state.bind(1), "Move down (lower priority)")
	_small_btn(row1, "✕", _remove_state, "Removes the selected state")
	var auto := Button.new()
	auto.text = "Create Default States (automatic)"
	auto.tooltip_text = "Creates idle, walk, run, jump, fall... and tries to find the right animation by name."
	auto.pressed.connect(_create_default_states)
	box.add_child(auto)
	return box


func _build_sockets_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "Sockets"
	var info := Label.new()
	info.text = "Sockets attach objects (flashlight, hat, knife...) to a bone. The object follows the animation."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.modulate = Color(1, 1, 1, 0.6)
	box.add_child(info)
	_socket_list = ItemList.new()
	_socket_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_socket_list.item_selected.connect(_on_socket_selected)
	box.add_child(_socket_list)
	var row := HBoxContainer.new()
	box.add_child(row)
	_small_btn(row, "+ New Socket", _add_socket, "Creates a socket attached to a bone")
	_small_btn(row, "✕ Remove", _remove_socket, "")
	var fix := Button.new()
	fix.text = "Reconnect to Skeleton"
	fix.tooltip_text = "Use after swapping the 3D model."
	fix.pressed.connect(_relink_all_sockets)
	box.add_child(fix)
	return box


# --- Open / refresh ----------------------------------------------------------

func open(ch: Node) -> void:
	if ch != _ch:
		_sel_state = -1
		_sel_socket = ""
	_ch = ch
	if not _history_connected and plugin:
		var ur: EditorUndoRedoManager = plugin.get_undo_redo()
		ur.version_changed.connect(_on_history_changed)
		_history_connected = true
	refresh_all()
	if visible:
		grab_focus()
	else:
		popup_centered()


func open_sockets(ch: Node) -> void:
	open(ch)
	_tabs.current_tab = 1


func refresh_all() -> void:
	if not _valid():
		_status.text = "The character no longer exists in the scene."
		return
	title = "Animation Editor — %s" % _ch.name
	_refresh_state_list()
	_refresh_socket_list()
	_refresh_preview()
	_refresh_details()
	var ap := _anim_player()
	_status.text = "AnimationPlayer: %s  ·  %d animations" % [ap.name if ap else "nenhum", _anim_names().size()]


func _valid() -> bool:
	return _ch != null and is_instance_valid(_ch) and _ch.is_inside_tree()


func _on_history_changed() -> void:
	if not visible or not _valid():
		return
	if _self_change or Time.get_ticks_msec() - _last_self_change < 400:
		return
	_refresh_timer.start()


func _on_tab_changed(_tab: int) -> void:
	_refresh_details()
	_play_selected()


# --- Data --------------------------------------------------------------------

func _states() -> Array[CSAnimState]:
	var arr: Array[CSAnimState] = []
	var raw = _ch.get("animation_states")
	if raw is Array:
		for s in raw:
			if s is CSAnimState:
				arr.append(s)
	return arr


func _anim_player() -> AnimationPlayer:
	var ap = _ch.get("animation_player")
	return ap as AnimationPlayer if ap is AnimationPlayer else null


func _anim_names() -> PackedStringArray:
	var ap := _anim_player()
	return ap.get_animation_list() if ap else PackedStringArray()


func _skeleton() -> Skeleton3D:
	var vis = _ch.get("visual_root")
	return _find_skeleton(vis if vis is Node else _ch)


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r:
			return r
	return null


func _sockets_node() -> Node:
	return _ch.get_node_or_null(NodePath(SOCKETS))


func _commit_states(arr: Array[CSAnimState], label: String) -> void:
	var old := _states()
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	_self_change = true
	ur.create_action("Animations: " + label, UndoRedo.MERGE_DISABLE, _ch)
	ur.add_do_property(_ch, "animation_states", arr)
	ur.add_undo_property(_ch, "animation_states", old)
	ur.add_do_method(self, "_queue_refresh")
	ur.add_undo_method(self, "_queue_refresh")
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()


func _queue_refresh() -> void:
	if _refresh_timer:
		_refresh_timer.start()


func _set_res(obj: Object, prop: String, value: Variant, refresh_list := true) -> void:
	if obj == null or not is_instance_valid(obj):
		return
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	_self_change = true
	ur.create_action("Animations: " + prop, UndoRedo.MERGE_ENDS, _ch)
	ur.add_do_property(obj, prop, value)
	ur.add_undo_property(obj, prop, obj.get(prop))
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	if refresh_list:
		_refresh_state_list()
		_refresh_socket_list()


# --- States ------------------------------------------------------------------

func _refresh_state_list() -> void:
	_state_list.clear()
	var states := _states()
	for i in states.size():
		var st := states[i]
		var anim_txt := String(st.animation) if st.animation != &"" else "no animation"
		var text := "%d. %s  —  %s" % [i + 1, st.state_name, anim_txt]
		var idx := _state_list.add_item(text)
		_state_list.set_item_tooltip(idx, "When: " + CSAnimState.condition_label(st.condition))
		if not st.enabled or st.animation == &"":
			_state_list.set_item_custom_fg_color(idx, Color(1, 1, 1, 0.4))
		if st.condition == "manual":
			_state_list.set_item_custom_fg_color(idx, Color(0.75, 0.65, 1.0))
	if _sel_state >= 0 and _sel_state < states.size():
		_state_list.select(_sel_state)
	elif states.is_empty():
		_sel_state = -1


func _on_state_selected(idx: int) -> void:
	_sel_state = idx
	_refresh_details()
	_play_selected()


func _add_state() -> void:
	var arr := _states()
	var st := CSAnimState.create("New State %d" % (arr.size() + 1), "manual", &"", true)
	arr.insert(0, st)
	_sel_state = 0
	_commit_states(arr, "novo estado")
	refresh_all()


func _duplicate_state() -> void:
	var arr := _states()
	if _sel_state < 0 or _sel_state >= arr.size():
		return
	var copy := arr[_sel_state].duplicate() as CSAnimState
	copy.state_name += " (copy)"
	arr.insert(_sel_state + 1, copy)
	_sel_state += 1
	_commit_states(arr, "duplicar estado")
	refresh_all()


func _move_state(dir: int) -> void:
	var arr := _states()
	var j := _sel_state + dir
	if _sel_state < 0 or j < 0 or j >= arr.size():
		return
	var tmp := arr[_sel_state]
	arr[_sel_state] = arr[j]
	arr[j] = tmp
	_sel_state = j
	_commit_states(arr, "mover estado")
	refresh_all()


func _remove_state() -> void:
	var arr := _states()
	if _sel_state < 0 or _sel_state >= arr.size():
		return
	arr.remove_at(_sel_state)
	_sel_state = mini(_sel_state, arr.size() - 1)
	_commit_states(arr, "remover estado")
	refresh_all()


func _fix_tracks() -> void:
	if not _valid():
		return
	var ap := _anim_player()
	var skel := _skeleton()
	if ap == null or skel == null:
		_status.text = "Needs an AnimationPlayer and a model with a skeleton."
		return
	var r: Dictionary = AnimTools.rebind(ap, skel)
	if EditorInterface.has_method("mark_scene_as_unsaved"):
		EditorInterface.call("mark_scene_as_unsaved")
	refresh_all()
	_status.text = AnimTools.summary(r)


func _open_import() -> void:
	if not _valid():
		return
	if _import_dialog == null:
		_import_dialog = preload("res://addons/nightmare_toolkit/editor/cs_anim_import_dialog.gd").new()
		_import_dialog.set("plugin", plugin)
		add_child(_import_dialog)
		_import_dialog.connect("imported", _on_animations_imported)
	_import_dialog.call("open", _ch)


func _on_animations_imported(names: PackedStringArray, auto_states: bool) -> void:
	refresh_all()
	var filled := 0
	if auto_states:
		var anims := _anim_names()
		for st in _states():
			if st.animation == &"" or not anims.has(String(st.animation)):
				var g := CSAnimState.guess_animation(st.condition, anims)
				if g != &"":
					_set_res(st, "animation", g, false)
					filled += 1
		_create_default_states()
	refresh_all()
	_status.text = "%d animations bound to the skeleton%s." % [names.size(), (" · %d states filled" % filled) if filled > 0 else ""]


func _create_default_states() -> void:
	var arr := _states()
	var existing := {}
	for st in arr:
		existing[st.condition] = true
	var anims := _anim_names()
	var defaults := [
		["Dead", "dead", false], ["Shimmy Left", "shimmy_left", true], ["Shimmy Right", "shimmy_right", true], ["Hanging", "hang", true], ["Climbing Ledge", "climb", false],
		["Landing", "land", false], ["Jumping", "jump_up", false], ["Falling", "fall", true],
		["Pulling", "pull", true], ["Pushing", "push", true], ["Grabbing", "grab", true],
		["Crouch Walk", "crouch_walk", true], ["Crouch Idle", "crouch_idle", true],
		["Turning", "turn", false], ["Running", "run", true], ["Walking", "walk", true], ["Idle", "idle", true],
	]
	# Priority order of the default conditions (states missing from the list are
	# inserted in the right place, e.g. Pushing above Walking).
	var order := {}
	for i in defaults.size():
		order[defaults[i][1]] = i
	var added := 0
	for d in defaults:
		if existing.has(d[1]):
			continue
		var st := CSAnimState.create(d[0], d[1], CSAnimState.guess_animation(d[1], anims), d[2])
		if d[1] == "land" or d[1] == "climb":
			st.play_to_end = true
		var my_order: int = order[d[1]]
		var at := arr.size()
		for j in arr.size():
			var other: int = order.get(arr[j].condition, -1)
			if other > my_order or arr[j].condition == "always":
				at = j
				break
		arr.insert(at, st)
		added += 1
	if added == 0:
		_status.text = "The default states already exist."
		return
	_commit_states(arr, "default states")
	refresh_all()
	_status.text = "%d states created. Check the suggested animations (gray = no animation)." % added


func _state_details(st: CSAnimState) -> void:
	_section(_details, "State")
	_add_check(st, "enabled", "Enabled")
	_add_line(st, "state_name", "Name")

	var anims := _anim_names()
	var row := _row("Animation")
	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.add_item("(none)")
	var sel := 0
	for i in anims.size():
		ob.add_item(anims[i])
		if StringName(anims[i]) == st.animation:
			sel = i + 1
	ob.select(sel)
	ob.item_selected.connect(_on_state_anim_selected.bind(st, ob))
	row.add_child(ob)
	if anims.is_empty():
		_hint("The character has no animations. Use \"📥 Import Animations\" (on the left) to bind animations from Mixamo or other files.")

	var crow := _row("Play when")
	var cob := OptionButton.new()
	cob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var keys: Array = CSAnimState.CONDITIONS.keys()
	for i in keys.size():
		cob.add_item(CSAnimState.condition_label(keys[i]))
		if keys[i] == st.condition:
			cob.select(i)
	cob.item_selected.connect(_on_state_condition_selected.bind(st, keys))
	crow.add_child(cob)
	if st.condition == "variable":
		var vrow := _row("Graph variable")
		var vars := _graph_bool_vars()
		if vars.is_empty():
			var l := Label.new()
			l.text = "(no Boolean variables)"
			l.modulate = Color(1, 1, 1, 0.5)
			vrow.add_child(l)
		else:
			var vob := OptionButton.new()
			vob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			vob.add_item("(choose)")
			for i in vars.size():
				vob.add_item(vars[i])
				if vars[i] == st.variable_name:
					vob.select(i + 1)
			vob.item_selected.connect(_on_state_variable_selected.bind(st, vob))
			vrow.add_child(vob)
		_add_check(st, "invert_variable", "Play while FALSE (invert)")
		_hint("Animation logic: create a Boolean variable in the Behavior Graph (My Variables) and set it, e.g. Event Update Animation → Set is_running. This state plays while the variable is true.")

	_section(_details, "Playback")
	_add_check(st, "loop", "Loop")
	_add_slider(st, "speed", "Speed", 0.05, 5.0, 0.05)
	_add_slider(st, "blend_time", "Blend time (s)", 0.0, 2.0, 0.01)
	_add_check(st, "play_to_end", "Play to the end before switching")

	if st.animation != &"":
		_section(_details, "Root Motion")
		_hint("If the character floats or slides during this animation (e.g. Mixamo climbs without \"In Place\"), remove the hips motion: the CharacterSystem already moves the body.")
		var rrow := HBoxContainer.new()
		_details.add_child(rrow)
		var xz := Button.new()
		xz.text = "Remove Horizontal (XZ)"
		xz.tooltip_text = "Locks the hips forward/sideways motion (walk, run, push...)."
		xz.pressed.connect(_remove_root_motion.bind(st, 0))
		rrow.add_child(xz)
		var xyz := Button.new()
		xyz.text = "Remove All (XYZ)"
		xyz.tooltip_text = "Locks the hips motion on every axis (climb, vault, hang)."
		xyz.pressed.connect(_remove_root_motion.bind(st, 1))
		rrow.add_child(xyz)

	if st.condition == "manual":
		_hint("Manual state: plays when you ask.\n• In the Behavior Graph: node \"Play Animation State\" → \"%s\" (and \"Stop Animation State\").\n• In code: character.play_anim_state(\"%s\")." % [st.state_name, st.state_name])
	elif st.condition == "always":
		_hint("\"Always\" works as a fallback: keep it last in the list.")


func _remove_root_motion(st: CSAnimState, mode: int) -> void:
	var ap := _anim_player()
	if ap == null or not ap.has_animation(st.animation):
		_status.text = "Animation not found."
		return
	var anim := ap.get_animation(st.animation)
	var n: int = AnimTools.remove_root_motion(anim, _skeleton(), mode)
	if n == 0:
		_status.text = "No hips/root position track found in \"%s\"." % st.animation
		return
	var err: String = AnimTools.save_animation_library(ap, st.animation)
	if EditorInterface.has_method("mark_scene_as_unsaved"):
		EditorInterface.call("mark_scene_as_unsaved")
	_refresh_preview()
	if err != "":
		_status.text = "Root motion removed in memory, but %s." % err
	else:
		_status.text = "Root motion removed from \"%s\" (%s). Save the scene (Ctrl+S)." % [st.animation, "X, Z" if mode == 0 else "X, Y, Z"]


func _on_state_anim_selected(idx: int, st: CSAnimState, ob: OptionButton) -> void:
	_set_res(st, "animation", StringName(ob.get_item_text(idx)) if idx > 0 else &"")
	_play_selected()


func _on_state_variable_selected(idx: int, st: CSAnimState, ob: OptionButton) -> void:
	_set_res(st, "variable_name", ob.get_item_text(idx) if idx > 0 else "")


## Boolean variables of the character's Behavior Graph (for animation logic).
func _graph_bool_vars() -> PackedStringArray:
	var out := PackedStringArray()
	for c in _ch.get_children():
		if c is NTBehaviorRunner:
			var g = c.get("graph")
			if g is NTBehaviorGraph:
				var gr := g as NTBehaviorGraph
				for k in gr.variables:
					var t: String = gr.variable_types.get(k, "")
					if t == "bool" or (t == "" and typeof(gr.variables[k]) == TYPE_BOOL):
						out.append(str(k))
	out.sort()
	return out


func _on_state_condition_selected(idx: int, st: CSAnimState, keys: Array) -> void:
	_set_res(st, "condition", str(keys[idx]))
	_refresh_details()


func _general_details() -> void:
	_section(_details, "General")
	_hint("Select a state in the list to edit it. States on top have priority: put special states (Manual, Dead, Hanging) on top and \"Idle\" at the end.")
	_add_slider(_ch, "turn_angle_threshold", "Angle for \"Turning\" (degrees)", 5.0, 180.0, 1.0)
	_add_slider(_ch, "landing_time", "Duration of \"Landing\" (s)", 0.0, 2.0, 0.05)
	var ap := _anim_player()
	if ap:
		var b := Button.new()
		b.text = "Open/create animations in the Godot editor"
		b.pressed.connect(EditorInterface.edit_node.bind(ap))
		_details.add_child(b)
	else:
		_hint("No AnimationPlayer. In the Configurator, add the Animations component or swap the model.")


# --- Sockets -----------------------------------------------------------------

func _refresh_socket_list() -> void:
	_socket_list.clear()
	var c := _sockets_node()
	if c == null:
		return
	for s in c.get_children():
		var bone := str(s.get("bone_name")) if s is BoneAttachment3D else "?"
		var obj := String(s.get_child(0).name) if s.get_child_count() > 0 else "vazio"
		var idx := _socket_list.add_item("%s  —  bone: %s  —  %s" % [s.name, bone, obj])
		_socket_list.set_item_metadata(idx, String(s.name))
		if String(s.name) == _sel_socket:
			_socket_list.select(idx)


func _on_socket_selected(idx: int) -> void:
	_sel_socket = str(_socket_list.get_item_metadata(idx))
	_refresh_details()


func _selected_socket() -> BoneAttachment3D:
	var c := _sockets_node()
	if c == null or _sel_socket == "":
		return null
	return c.get_node_or_null(NodePath(_sel_socket)) as BoneAttachment3D


func _add_socket() -> void:
	var skel := _skeleton()
	if skel == null:
		_status.text = "The model has no skeleton (Skeleton3D). Use a model with bones."
		return
	var root := EditorInterface.get_edited_scene_root()
	var container := _sockets_node()
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	_self_change = true
	ur.create_action("Animations: new socket", UndoRedo.MERGE_DISABLE, _ch)
	if container == null:
		container = Node3D.new()
		container.name = SOCKETS
		ur.add_do_method(_ch, "add_child", container, true)
		ur.add_do_method(self, "_own", container, root)
		ur.add_do_reference(container)
		ur.add_undo_method(_ch, "remove_child", container)
	var ba := BoneAttachment3D.new()
	var n := 1
	while container.has_node(NodePath("Socket%d" % n)):
		n += 1
	ba.name = "Socket%d" % n
	ur.add_do_method(container, "add_child", ba, true)
	ur.add_do_method(self, "_own", ba, root)
	ur.add_do_method(self, "_link_socket", ba, _guess_bone(skel))
	ur.add_do_reference(ba)
	ur.add_undo_method(container, "remove_child", ba)
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	_sel_socket = String(ba.name)
	refresh_all()


func _link_socket(ba: BoneAttachment3D, bone: String) -> void:
	var skel := _skeleton()
	if skel == null or not ba.is_inside_tree():
		return
	ba.use_external_skeleton = true
	ba.external_skeleton = ba.get_path_to(skel)
	if bone != "":
		ba.bone_name = bone


func _guess_bone(skel: Skeleton3D) -> String:
	var prefs := ["hand_r", "righthand", "hand.r", "r_hand", "hand_right", "mao_d", "mão", "hand"]
	for p in prefs:
		for i in skel.get_bone_count():
			if skel.get_bone_name(i).to_lower().contains(p):
				return skel.get_bone_name(i)
	return skel.get_bone_name(0) if skel.get_bone_count() > 0 else ""


func _relink_all_sockets() -> void:
	var c := _sockets_node()
	var skel := _skeleton()
	if c == null or skel == null:
		_status.text = "Nothing to reconnect (no sockets or no skeleton)."
		return
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	_self_change = true
	ur.create_action("Animations: reconnect sockets", UndoRedo.MERGE_DISABLE, _ch)
	for s in c.get_children():
		if s is BoneAttachment3D:
			var ba := s as BoneAttachment3D
			ur.add_do_property(ba, "use_external_skeleton", true)
			ur.add_do_property(ba, "external_skeleton", ba.get_path_to(skel))
			ur.add_undo_property(ba, "use_external_skeleton", ba.use_external_skeleton)
			ur.add_undo_property(ba, "external_skeleton", ba.external_skeleton)
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	refresh_all()
	var ap := _anim_player()
	var r: Dictionary = AnimTools.rebind(ap, skel) if ap else {"fixed": 0, "removed": 0, "animations": 0, "skipped_libs": 0}
	_status.text = "Sockets reconnected to skeleton %s. %s" % [skel.name, AnimTools.summary(r)]


func _remove_socket() -> void:
	var ba := _selected_socket()
	if ba == null:
		return
	var parent := ba.get_parent()
	var root := EditorInterface.get_edited_scene_root()
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	_self_change = true
	ur.create_action("Animations: remove socket", UndoRedo.MERGE_DISABLE, _ch)
	ur.add_do_method(parent, "remove_child", ba)
	ur.add_undo_method(parent, "add_child", ba)
	ur.add_undo_method(self, "_own", ba, root)
	ur.add_undo_reference(ba)
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	_sel_socket = ""
	refresh_all()


func _socket_details(ba: BoneAttachment3D) -> void:
	_section(_details, "Socket")
	var name_row := _row("Name")
	var le := LineEdit.new()
	le.text = ba.name
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.text_submitted.connect(_rename_socket.bind(ba))
	name_row.add_child(le)
	_hint("Use this name in the \"Attach to Socket\" / \"Detach from Socket\" nodes.")

	var skel := _skeleton()
	var brow := _row("Bone")
	if skel:
		var ob := OptionButton.new()
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for i in skel.get_bone_count():
			ob.add_item(skel.get_bone_name(i))
			if skel.get_bone_name(i) == ba.bone_name:
				ob.select(i)
		ob.item_selected.connect(_on_bone_selected.bind(ba, ob))
		brow.add_child(ob)
	else:
		var l := Label.new()
		l.text = "(model without skeleton)"
		brow.add_child(l)

	_section(_details, "Object in Socket")
	var obj: Node3D = null
	if ba.get_child_count() > 0:
		obj = ba.get_child(0) as Node3D
	var orow := HBoxContainer.new()
	_details.add_child(orow)
	var pick := Button.new()
	pick.text = "Choose Object..." if obj == null else "Swap Object..."
	pick.pressed.connect(_ask_object)
	orow.add_child(pick)
	if obj:
		var rem := Button.new()
		rem.text = "Remove Object"
		rem.pressed.connect(_set_socket_object.bind(ba, null))
		orow.add_child(rem)
		_hint("Object: %s" % obj.name)
		_section(_details, "Object Adjustment")
		_add_vec3(obj, "position", "Position")
		_add_vec3(obj, "rotation_degrees", "Rotation (degrees)")
		_add_slider_cb("Size", obj.scale.x, 0.01, 10.0, 0.01, _on_obj_scale.bind(obj))
	else:
		_hint("No object. Choose a scene (.tscn) or model (.glb/.fbx/.obj).")


func _on_bone_selected(idx: int, ba: BoneAttachment3D, ob: OptionButton) -> void:
	_set_res(ba, "bone_name", ob.get_item_text(idx))


func _rename_socket(new_name: String, ba: BoneAttachment3D) -> void:
	new_name = new_name.strip_edges().validate_node_name()
	if new_name == "" or new_name == String(ba.name):
		return
	_set_res(ba, "name", new_name)
	_sel_socket = new_name
	refresh_all()


func _on_obj_scale(v: float, obj: Node3D) -> void:
	_set_res(obj, "scale", Vector3.ONE * v, false)


func _ask_object() -> void:
	if _object_dialog == null:
		_object_dialog = EditorFileDialog.new()
		_object_dialog.access = EditorFileDialog.ACCESS_RESOURCES
		_object_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_object_dialog.title = "Object for the socket"
		_object_dialog.add_filter("*.tscn, *.scn, *.glb, *.gltf, *.fbx, *.blend, *.obj", "Scenes and models")
		_object_dialog.file_selected.connect(_on_object_file)
		add_child(_object_dialog)
	_object_dialog.popup_centered_ratio(0.6)


func _on_object_file(path: String) -> void:
	var ba := _selected_socket()
	if ba == null:
		return
	var res := load(path)
	var node: Node3D = null
	if res is PackedScene:
		var inst := (res as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		node = inst as Node3D
		if node == null:
			inst.free()
	elif res is Mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = res as Mesh
		mi.name = path.get_file().get_basename()
		node = mi
	if node == null:
		_status.text = "That file is not a 3D object."
		return
	_set_socket_object(ba, node)


func _set_socket_object(ba: BoneAttachment3D, node: Node3D) -> void:
	var root := EditorInterface.get_edited_scene_root()
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	_self_change = true
	ur.create_action("Animations: socket object", UndoRedo.MERGE_DISABLE, _ch)
	for c in ba.get_children():
		ur.add_do_method(ba, "remove_child", c)
		ur.add_undo_method(ba, "add_child", c)
		ur.add_undo_method(self, "_own", c, root)
		ur.add_undo_reference(c)
	if node:
		ur.add_do_method(ba, "add_child", node, true)
		ur.add_do_method(self, "_own", node, root)
		ur.add_do_reference(node)
		ur.add_undo_method(ba, "remove_child", node)
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	refresh_all()


func _own(n: Node, root: Node) -> void:
	Builder.own(n, root)


# --- Details -----------------------------------------------------------------

func _refresh_details() -> void:
	for c in _details.get_children():
		_details.remove_child(c)
		c.queue_free()
	if not _valid():
		return
	if _tabs.current_tab == 0:
		var states := _states()
		if _sel_state >= 0 and _sel_state < states.size():
			_state_details(states[_sel_state])
		else:
			_general_details()
	else:
		var ba := _selected_socket()
		if ba:
			_socket_details(ba)
		else:
			_section(_details, "Sockets")
			if _skeleton() == null:
				_hint("The current model has no skeleton (Skeleton3D). Sockets need a model with bones: swap the model in the Configurator.")
			else:
				_hint("Click \"+ New Socket\", choose the bone (e.g. hand) and then the object.\nIn game: \"Attach to/Detach from Socket\" nodes or character.attach_to_socket(\"name\", scene).")


# --- Viewport ----------------------------------------------------------------

func _build_preview() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_anim_label = Label.new()
	_anim_label.text = "Select a state to preview its animation"
	box.add_child(_anim_label)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	svc.gui_input.connect(_on_preview_input)
	box.add_child(svc)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X
	svc.add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.12, 0.13, 0.16)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.8)
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, 35, 0)
	light.shadow_enabled = true
	_vp.add_child(light)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(4, 4)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.22, 0.22, 0.25)
	floor_mesh.material = floor_mat
	var floor_mi := MeshInstance3D.new()
	floor_mi.mesh = floor_mesh
	_vp.add_child(floor_mi)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_cam = Camera3D.new()
	_cam.current = true
	_cam.fov = 40
	_vp.add_child(_cam)

	var controls := HBoxContainer.new()
	box.add_child(controls)
	_play_btn = Button.new()
	_play_btn.text = "⏸"
	_play_btn.tooltip_text = "Play / pause"
	_play_btn.pressed.connect(_toggle_play)
	controls.add_child(_play_btn)
	_timeline = HSlider.new()
	_timeline.min_value = 0.0
	_timeline.max_value = 1.0
	_timeline.step = 0.001
	_timeline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_timeline.value_changed.connect(_on_timeline_changed)
	controls.add_child(_timeline)
	_time_label = Label.new()
	_time_label.custom_minimum_size.x = 90
	controls.add_child(_time_label)
	var hint := Label.new()
	hint.text = "Drag to orbit  ·  Mouse wheel: zoom"
	hint.modulate = Color(1, 1, 1, 0.5)
	box.add_child(hint)
	return box


## Builds a copy of the visual (+ AnimationPlayer and sockets) in the viewport.
func _refresh_preview() -> void:
	for c in _pivot.get_children():
		_pivot.remove_child(c)
		c.queue_free()
	_prev_ap = null
	var visual = _ch.get("visual_root")
	if not visual is Node3D:
		return
	var holder := Node3D.new()
	holder.name = "Preview"
	_pivot.add_child(holder)
	var vis_dup := (visual as Node3D).duplicate() as Node3D
	holder.add_child(vis_dup)
	vis_dup.name = (visual as Node3D).name
	vis_dup.transform = (visual as Node3D).transform
	var ap := _anim_player()
	if ap:
		if (visual as Node).is_ancestor_of(ap):
			_prev_ap = holder.get_node_or_null(_ch.get_path_to(ap)) as AnimationPlayer
		elif ap.get_parent() == _ch:
			var ap_dup := ap.duplicate() as AnimationPlayer
			holder.add_child(ap_dup)
			ap_dup.name = ap.name
			_prev_ap = ap_dup
	var sockets := _sockets_node()
	if sockets:
		var s_dup := sockets.duplicate()
		holder.add_child(s_dup)
		s_dup.name = sockets.name
	var height := 1.2
	var cs = _ch.get("collision_shape")
	if cs is CollisionShape3D and (cs as CollisionShape3D).shape is CapsuleShape3D:
		height = ((cs as CollisionShape3D).shape as CapsuleShape3D).height
	_target = Vector3(0, height * 0.5, 0)
	_zoom = clamp(_zoom, height * 1.5, height * 6.0)
	_update_cam()
	_play_selected()


func _play_selected() -> void:
	if _prev_ap == null:
		_anim_label.text = "No animations to show"
		return
	var states := _states()
	var anim := &""
	var spd := 1.0
	var loop := true
	if _tabs.current_tab == 0 and _sel_state >= 0 and _sel_state < states.size():
		anim = states[_sel_state].animation
		spd = states[_sel_state].speed
		loop = states[_sel_state].loop
	elif _prev_ap.get_animation_list().size() > 0:
		anim = StringName(_prev_ap.get_animation_list()[0])
	if anim == &"" or not _prev_ap.has_animation(anim):
		_prev_ap.stop()
		_anim_label.text = "This state has no animation yet"
		return
	var a := _prev_ap.get_animation(anim)
	if a:
		a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	_prev_ap.play(anim, 0.0, spd)
	_prev_anim = anim
	_play_btn.text = "⏸"
	_anim_label.text = "Animation: %s%s" % [anim, "  (loop)" if loop else ""]


func _toggle_play() -> void:
	if _prev_ap == null or _prev_anim == &"":
		return
	if _prev_ap.is_playing():
		_prev_ap.pause()
		_play_btn.text = "▶"
	else:
		_prev_ap.play(_prev_anim)
		_play_btn.text = "⏸"


func _process(_delta: float) -> void:
	if not visible or _prev_ap == null or _prev_anim == &"" or not _prev_ap.has_animation(_prev_anim):
		return
	var length := _prev_ap.get_animation(_prev_anim).length
	if length <= 0.0:
		return
	var pos := _prev_ap.current_animation_position if _prev_ap.current_animation == String(_prev_anim) else 0.0
	_setting_slider = true
	_timeline.value = pos / length
	_setting_slider = false
	_time_label.text = "%.2f / %.2f s" % [pos, length]


func _on_timeline_changed(v: float) -> void:
	if _setting_slider or _prev_ap == null or _prev_anim == &"":
		return
	var length := _prev_ap.get_animation(_prev_anim).length
	if _prev_ap.current_animation != String(_prev_anim):
		_prev_ap.play(_prev_anim)
	_prev_ap.pause()
	_play_btn.text = "▶"
	_prev_ap.seek(v * length, true)


func _update_cam() -> void:
	var dir := Vector3(sin(_orbit.x) * cos(_orbit.y), sin(_orbit.y), cos(_orbit.x) * cos(_orbit.y))
	_cam.transform = Transform3D(Basis.IDENTITY, _target + dir * _zoom).looking_at(_target, Vector3.UP)


func _on_preview_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom = max(0.5, _zoom * 0.9)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom = min(30.0, _zoom * 1.1)
		_update_cam()
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_orbit.x -= mm.relative.x * 0.01
		_orbit.y = clamp(_orbit.y + mm.relative.y * 0.01, -1.3, 1.3)
		_update_cam()


# --- Toolbar -----------------------------------------------------------------

func _history_step(undo: bool) -> void:
	if not _valid():
		return
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	var history := ur.get_history_undo_redo(ur.get_object_history_id(_ch))
	var ok := history.undo() if undo else history.redo()
	_status.text = ("Undone." if undo else "Redone.") if ok else "Nothing to %s." % ("undo" if undo else "redo")
	_refresh_timer.start()


func _save_scene() -> void:
	var err := EditorInterface.save_scene()
	_status.text = "Scene saved!" if err == OK else "Could not save. Use Ctrl+S in the editor."


func _play_scene() -> void:
	EditorInterface.save_scene()
	EditorInterface.play_current_scene()


# --- UI util -----------------------------------------------------------------

func _bar_btn(bar: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	bar.add_child(b)


func _small_btn(parent: Control, text: String, cb: Callable, tip: String) -> void:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	parent.add_child(b)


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
	l.custom_minimum_size.x = 150
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(l)
	_details.add_child(row)
	return row


func _hint(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(1, 1, 1, 0.6)
	_details.add_child(l)


func _add_check(obj: Object, prop: String, label: String) -> void:
	var row := _row(label)
	var cb := CheckButton.new()
	cb.button_pressed = bool(obj.get(prop))
	cb.toggled.connect(_on_check_toggled.bind(obj, prop))
	row.add_child(cb)


func _on_check_toggled(on: bool, obj: Object, prop: String) -> void:
	_set_res(obj, prop, on)


func _add_line(obj: Object, prop: String, label: String) -> void:
	var row := _row(label)
	var le := LineEdit.new()
	le.text = str(obj.get(prop))
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.text_submitted.connect(_on_line_submitted.bind(obj, prop))
	le.focus_exited.connect(_on_line_focus_exited.bind(le, obj, prop))
	row.add_child(le)


func _on_line_submitted(text: String, obj: Object, prop: String) -> void:
	if str(obj.get(prop)) != text:
		_set_res(obj, prop, text)


func _on_line_focus_exited(le: LineEdit, obj: Object, prop: String) -> void:
	_on_line_submitted(le.text, obj, prop)


func _add_slider(obj: Object, prop: String, label: String, min_v: float, max_v: float, step: float) -> void:
	if not (prop in obj):
		return
	_add_slider_cb(label, float(obj.get(prop)), min_v, max_v, step, _on_slider_changed.bind(obj, prop))


func _on_slider_changed(v: float, obj: Object, prop: String) -> void:
	_set_res(obj, prop, v, false)


func _add_slider_cb(label: String, value: float, min_v: float, max_v: float, step: float, cb: Callable) -> void:
	var row := _row(label)
	var s := EditorSpinSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.allow_greater = true
	s.allow_lesser = min_v < 0.0
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(cb)
	row.add_child(s)


func _add_vec3(obj: Object, prop: String, label: String) -> void:
	var row := _row(label)
	var v: Vector3 = obj.get(prop)
	for axis in 3:
		var s := EditorSpinSlider.new()
		s.label = ["x", "y", "z"][axis]
		s.min_value = -360
		s.max_value = 360
		s.step = 0.01
		s.allow_greater = true
		s.allow_lesser = true
		s.value = v[axis]
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.value_changed.connect(_on_vec_axis.bind(obj, prop, axis))
		row.add_child(s)


func _on_vec_axis(value: float, obj: Object, prop: String, axis: int) -> void:
	var v: Vector3 = obj.get(prop)
	v[axis] = value
	_set_res(obj, prop, v, false)

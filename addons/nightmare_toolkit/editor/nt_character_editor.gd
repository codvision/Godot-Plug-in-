@tool
extends Window
## "Character Configurator" window: opens by double-clicking a CharacterSystem.
## Left: components. Center: 3D viewport and Behavior (visual scripting).
## Right: details. Every change goes straight to the node (undoable).

const Builder := preload("res://addons/nightmare_toolkit/editor/nt_character_builder.gd")
const AnimTools := preload("res://addons/nightmare_toolkit/editor/cs_anim_tools.gd")
const GraphEditorScript := preload("res://addons/nightmare_toolkit/editor/nt_graph_editor.gd")

const STATES := ["IDLE", "WALK", "RUN", "CROUCH", "AIR", "HANG", "CLIMB", "DEAD"]
const STATE_LABELS := {
	"IDLE": "Idle", "WALK": "Walking", "RUN": "Running", "CROUCH": "Crouching",
	"AIR": "In air (jump/fall)", "HANG": "Hanging", "CLIMB": "Climbing", "DEAD": "Dead",
}

## [title, [[property, label, min, max, step] or [property, label] for on/off]]
const FIELDS := [
	["Abilities", [
		["can_run", "Can run"],
		["can_jump", "Can jump"],
		["can_crouch", "Can crouch"],
		["ledge_grab_enabled", "Can grab ledges"],
		["allow_depth_movement", "Can move in depth (W/S)"],
		["makes_noise", "Makes noise (enemies hear)"],
	]],
	["Movement", [
		["walk_speed", "Walk speed", 0.0, 20.0, 0.1],
		["run_speed", "Run speed", 0.0, 20.0, 0.1],
		["crouch_speed", "Crouch speed", 0.0, 10.0, 0.1],
		["acceleration", "Acceleration", 0.0, 100.0, 0.5],
		["deceleration", "Deceleration", 0.0, 100.0, 0.5],
		["air_control", "Air control", 0.0, 1.0, 0.05],
		["turn_speed", "Turn speed", 0.0, 50.0, 0.5],
		["depth_speed_scale", "Depth speed scale", 0.0, 1.0, 0.05],
	]],
	["Jump and Fall", [
		["jump_velocity", "Jump force", 0.0, 20.0, 0.1],
		["gravity_multiplier", "Gravity going up", 0.1, 5.0, 0.05],
		["fall_gravity_multiplier", "Gravity falling", 0.1, 5.0, 0.05],
		["coyote_time", "Coyote time (s)", 0.0, 0.5, 0.01],
		["jump_buffer_time", "Jump buffer (s)", 0.0, 0.5, 0.01],
		["lethal_fall_speed", "Lethal fall speed (0 = never)", 0.0, 40.0, 0.5],
	]],
	["Crouch", [
		["crouch_height_scale", "Crouch height", 0.2, 1.0, 0.05],
		["crouch_is_toggle", "Press once to crouch (toggle)"],
	]],
	["Ledge Grab & Climb", [
		["ledge_detection", "Detect ledges on", ["Climbable zones + any wall", "Only Climbable zones", "Any wall (raycast)"]],
		["ledge_max_height", "Max reach height", 0.5, 4.0, 0.05],
		["hand_reach_above", "Reach above the hands", 0.0, 1.5, 0.05],
		["ledge_reach", "Reach toward the wall", 0.1, 2.0, 0.05],
		["align_hands_to_ledge", "Align the hands to the ledge (measured)"],
		["hang_offset", "Feet-to-ledge (fallback)", 0.3, 3.0, 0.05],
		["hang_wall_gap", "Gap to the wall (hang)", 0.0, 0.5, 0.01],
		["auto_climb_up", "Climb up automatically after grabbing"],
		["climb_hold_time", "Hold toward wall to climb (s)", 0.0, 1.0, 0.01],
		["regrab_cooldown", "Re-grab cooldown (s)", 0.0, 2.0, 0.05],
		["match_climb_animation", "Climb duration = climb animation"],
		["climb_time", "Climb time (s)", 0.1, 3.0, 0.05],
		["climb_rise_portion", "Rise part of the climb (no root motion)", 0.2, 0.95, 0.05],
		["can_shimmy", "Can shimmy along ledges"],
		["shimmy_speed", "Shimmy speed", 0.1, 5.0, 0.05],
	]],
	["Noise (radius in meters)", [
		["walk_noise_radius", "Walking", 0.0, 30.0, 0.5],
		["run_noise_radius", "Running", 0.0, 30.0, 0.5],
		["crouch_noise_radius", "Crouching", 0.0, 30.0, 0.5],
		["land_noise_radius", "Landing", 0.0, 30.0, 0.5],
		["walk_step_interval", "Walk step interval (s)", 0.1, 2.0, 0.05],
		["run_step_interval", "Run step interval (s)", 0.1, 2.0, 0.05],
	]],
	["Push & Pull", [
		["can_push", "Can push"],
		["push_rigid_bodies", "Push physics objects"],
		["push_force", "Push force", 0.0, 500.0, 1.0],
		["can_pull", "Can grab & pull"],
		["grab_reach", "Grab reach", 0.1, 3.0, 0.05],
		["push_pull_speed_scale", "Speed while pushing/pulling", 0.05, 1.0, 0.05],
	]],
	["Controls", [
		["input_enabled", "Input enabled at start"],
		["use_builtin_input", "Built-in keyboard/gamepad movement"],
		["camera_relative", "Direction follows camera"],
	]],
]

const SOUND_FIELDS := [
	["footstep_sound", "Footstep"],
	["jump_sound", "Jump"],
	["land_sound", "Land"],
	["death_sound", "Death"],
]

const TIPS := {
	"can_run": "Off: the run button does nothing.",
	"ledge_grab_enabled": "When jumping against a low wall, the character hangs on the ledge.",
	"allow_depth_movement": "Allows moving into/out of the screen with W/S.",
	"makes_noise": "Footsteps and landings attract nearby enemies.",
	"acceleration": "Higher = reaches top speed faster.",
	"deceleration": "Higher = stops faster when the button is released.",
	"air_control": "0 = no air control, 1 = full control.",
	"turn_speed": "How fast the body turns toward the movement direction.",
	"gravity_multiplier": "Gravity while going up. Higher = shorter jump.",
	"fall_gravity_multiplier": "Gravity while falling. Higher = heavier fall.",
	"coyote_time": "Time you can still jump after leaving a ledge.",
	"jump_buffer_time": "Pressing jump shortly before landing still jumps.",
	"lethal_fall_speed": "Fall speed that kills. 0 disables fall death.",
	"crouch_height_scale": "Fraction of normal height while crouching (0.6 = 60%).",
	"ledge_max_height": "How high above the feet the character can grab.",
	"can_pull": "Hold the grab button (E) with an object in front and walk backwards to pull it.",
	"push_rigid_bodies": "RigidBody3D objects you walk into get pushed.",
	"ledge_detection": "Climbable zones = CSClimbable collisions you place on level objects. Any wall = automatic raycast on every wall edge.",
	"hand_reach_above": "With hand sockets, the ledge can be grabbed if it is up to this much above the hands.",
	"match_climb_animation": "On: the climb lasts exactly as long as the climbing animation.",
	"hang_offset": "Used only when the hands can't be measured (no skeleton, hand bones or hanging animation): distance between the feet and the ledge.",
	"align_hands_to_ledge": "Measures the hands of the hanging animation on the skeleton and places the body so they are exactly on the ledge (any model size).",
	"climb_rise_portion": "Climbing animations WITHOUT root motion: part of the climb used to go up before moving forward onto the top. Animations with root motion follow their own movement.",
	"use_builtin_input": "On: keyboard/gamepad move the character automatically. Off: only the Behavior Graph moves it (Add Movement Input, Jump, Set Running...).",
	"camera_relative": "On: 'right' is the camera's right. Off: world X axis (better for side-view cameras).",
	"shake_enabled": "Off: this camera never shakes (scares, enemies, triggers).",
	"shake_intensity": "Multiplies every shake strength (0.5 = half).",
	"follow_jumps": "Off: the camera stays steady during jumps and only moves when ground height changes.",
	"jump_follow_threshold": "If the character rises more than this (climbing), the camera follows.",
	"dead_zone_enabled": "The character moves a bit in the middle of the screen before the camera moves.",
	"crouch_distance": "Less than 1 = camera gets closer while crouching.",
	"hidden_distance": "Less than 1 = camera gets closer while hidden (tension).",
	"run_fov_boost": "Widens the view while running for a sense of speed.",
	"avoid_obstacles": "If a wall gets between the camera and the character, the camera moves closer.",
	"update_in_physics": "Recommended on. Turn off if you notice jitter on high refresh rate monitors.",
	"force_loop_animations": "Loops idle/walk/run animations even if the imported model has no loop.",
}

## [key, button text]
const COMPONENTS := [
	["colisao", "Collision"],
	["visual", "Visual"],
	["animacao", "Animations"],
	["camera", "Camera"],
	["comportamento", "Behavior"],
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
var _show_collision := true
var _model_dialog: EditorFileDialog
var _status: Label
var _preview_timer: Timer
var _refresh_timer: Timer
var _self_change := false
var _last_self_change := 0
var _history_connected := false
var _selected: Node
var _sel_item: TreeItem
var _building_tree := false
var _materials_view := false
const MATERIALS_ITEM := "__materials__"


func _init() -> void:
	title = "Character Configurator"
	size = Vector2i(1320, 800)
	min_size = Vector2i(900, 540)
	transient = true
	exclusive = false
	visible = false
	close_requested.connect(hide)

	_preview_timer = _make_timer(0.12, _refresh_preview)
	_refresh_timer = _make_timer(0.2, refresh_all)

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

	# Top bar
	var bar := HBoxContainer.new()
	outer.add_child(bar)
	_bar_btn(bar, "↶ Undo", _undo, "Undoes the last change on this character")
	_bar_btn(bar, "↷ Redo", _redo, "Redoes the undone change")
	bar.add_child(VSeparator.new())
	_bar_btn(bar, "💾 Save Scene", _save_scene, "Saves the scene (Ctrl+S)")
	_bar_btn(bar, "▶ Play Scene", _play_scene, "Runs the current scene to test the character")
	bar.add_child(VSeparator.new())
	_bar_btn(bar, "↻ Refresh", refresh_all, "Reloads the character from the scene")
	_bar_btn(bar, "Show in Inspector", _show_in_inspector, "Shows every property in the Godot Inspector")
	_bar_btn(bar, "🎞 Animations & Sockets", _open_anim_editor, "Opens the Animation Editor: animation states and bone sockets")
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.modulate = Color(1, 1, 1, 0.6)
	_status.clip_text = true
	bar.add_child(_status)
	_bar_btn(bar, "Close", hide, "")

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(split)

	# Left: components
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 260
	split.add_child(left)
	_section(left, "Components")
	_comp_tree = Tree.new()
	_comp_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_comp_tree.item_selected.connect(_on_comp_selected)
	_comp_tree.item_activated.connect(_on_comp_activated)
	_comp_tree.tooltip_text = "Click: show details  ·  Double click: select in editor"
	left.add_child(_comp_tree)
	_section(left, "Add Component")
	_add_box = HFlowContainer.new()
	left.add_child(_add_box)
	_section(left, "3D Model")
	var model_btn := Button.new()
	model_btn.text = "Swap 3D Model (.glb, .fbx...)"
	model_btn.tooltip_text = "Replaces the placeholder with your model. The model animations are connected automatically."
	model_btn.pressed.connect(_ask_model)
	left.add_child(model_btn)

	var split2 := HSplitContainer.new()
	split2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(split2)

	# Center: tabs
	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split2.add_child(_tabs)
	_tabs.add_child(_make_preview())
	_graph_editor = GraphEditorScript.new()
	_graph_editor.name = "Behavior"
	_tabs.add_child(_graph_editor)

	# Right: details
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 380
	split2.add_child(right)
	_section(right, "Details")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_details = VBoxContainer.new()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_details)


func _make_timer(wait: float, cb: Callable) -> Timer:
	var t := Timer.new()
	t.one_shot = true
	t.wait_time = wait
	t.timeout.connect(cb)
	add_child(t)
	return t


func _bar_btn(bar: Control, text: String, cb: Callable, tip: String) -> void:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	bar.add_child(b)


# --- Open / refresh ----------------------------------------------------------

func open(ch: Node) -> void:
	if ch != _ch:
		_selected = ch
	_ch = ch
	_graph_editor.set("plugin", plugin)
	if not _history_connected and plugin:
		var ur: EditorUndoRedoManager = plugin.get_undo_redo()
		ur.version_changed.connect(_on_history_changed)
		_history_connected = true
	title = "Character Configurator — %s" % ch.name
	refresh_all()
	if visible:
		grab_focus()
	else:
		popup_centered()


func refresh_all() -> void:
	if not _valid():
		_status.text = "The character no longer exists in the scene."
		return
	title = "Character Configurator — %s" % _ch.name
	_refresh_components()
	_refresh_details()
	_refresh_preview()
	_refresh_graph()
	_status.text = "Editing: %s" % _ch.name


## When something changes outside the window (Ctrl+Z, Inspector), reload everything.
func _on_history_changed() -> void:
	if not visible or not _valid():
		return
	if _self_change or Time.get_ticks_msec() - _last_self_change < 400:
		_preview_timer.start()
	else:
		_refresh_timer.start()


func _valid() -> bool:
	return _ch != null and is_instance_valid(_ch) and _ch.is_inside_tree()


func _undo() -> void:
	_history_step(true)


func _redo() -> void:
	_history_step(false)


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
	_status.text = "Scene saved!" if err == OK else "Could not save (does the scene have a file yet?). Use Ctrl+S in the editor."


func _play_scene() -> void:
	EditorInterface.save_scene()
	EditorInterface.play_current_scene()


func _open_sockets() -> void:
	_open_anim_editor()
	if plugin and plugin.get("_anim_window"):
		plugin.get("_anim_window").call("open_sockets", _ch)


func _open_anim_editor() -> void:
	if _valid() and plugin and plugin.has_method("open_animation_editor"):
		plugin.call("open_animation_editor", _ch)


func _show_in_inspector() -> void:
	if _valid():
		EditorInterface.edit_node(_ch)


# --- Components --------------------------------------------------------------

func _refresh_components() -> void:
	_building_tree = true
	_comp_tree.clear()
	_sel_item = null
	var root_item := _comp_tree.create_item()
	root_item.set_text(0, "%s (Character)" % _ch.name)
	root_item.set_icon(0, _icon_for(_ch))
	root_item.set_metadata(0, _ch.get_path())
	if _selected_node() == _ch and not _materials_view:
		_sel_item = root_item
	var mat_item := _comp_tree.create_item(root_item)
	mat_item.set_text(0, "🎨 Materials  — %d slot(s)" % _material_slots().size())
	mat_item.set_metadata(0, MATERIALS_ITEM)
	mat_item.set_tooltip_text(0, "Material slots of every mesh of the character")
	if _materials_view:
		_sel_item = mat_item
	_add_tree_items(_ch, root_item)
	if _sel_item:
		_sel_item.select(0)
		_comp_tree.scroll_to_item(_sel_item)
	_building_tree = false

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
		l.text = "The character already has every component."
		l.modulate = Color(1, 1, 1, 0.5)
		_add_box.add_child(l)


func _add_tree_items(n: Node, parent_item: TreeItem) -> void:
	for c in n.get_children():
		var item := _comp_tree.create_item(parent_item)
		var desc := _describe(c)
		item.set_text(0, String(c.name) + ("  — " + desc if desc != "" else ""))
		item.set_icon(0, _icon_for(c))
		item.set_metadata(0, c.get_path())
		if c == _selected:
			_sel_item = item
		if c.scene_file_path == "":
			_add_tree_items(c, item)


func _describe(n: Node) -> String:
	if n == _ch.get("visual_root"):
		return "appearance"
	if n == _ch.get("collision_shape"):
		return "collision"
	if n == _ch.get("animation_player"):
		return "animations"
	if n is CSCamera:
		return "camera"
	if n is NTBehaviorRunner:
		return "visual logic"
	if n.scene_file_path != "":
		return "3D model"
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


func _on_comp_selected() -> void:
	if _building_tree:
		return
	var item := _comp_tree.get_selected()
	if item == null:
		return
	var md = item.get_metadata(0)
	if md is String and md == MATERIALS_ITEM:
		_materials_view = true
		_refresh_details()
		return
	var n := get_tree().root.get_node_or_null(md)
	if n and (n != _selected or _materials_view):
		_materials_view = false
		_selected = n
		_refresh_details()


func _on_comp_activated() -> void:
	var item := _comp_tree.get_selected()
	if item == null or (item.get_metadata(0) is String and item.get_metadata(0) == MATERIALS_ITEM):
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
		"camera":
			return _ch.get_children().any(func(c): return c is CSCamera)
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
		"camera":
			node = Builder.make_camera(_ch)
		"comportamento":
			node = Builder.make_behavior()
	if node == null:
		return
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	_self_change = true
	ur.create_action("Character: add " + key)
	ur.add_do_method(parent, "add_child", node, true)
	ur.add_do_method(self, "_own", node, root)
	ur.add_do_reference(node)
	if prop != "":
		ur.add_do_property(_ch, prop, node)
		ur.add_undo_property(_ch, prop, _ch.get(prop))
	ur.add_undo_method(parent, "remove_child", node)
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	refresh_all()


func _own(n: Node, root: Node) -> void:
	Builder.own(n, root)


func _find_runner() -> Node:
	for c in _ch.get_children():
		if c is NTBehaviorRunner:
			return c
	return null


# --- 3D Model ----------------------------------------------------------------

func _ask_model() -> void:
	if _model_dialog == null:
		_model_dialog = EditorFileDialog.new()
		_model_dialog.access = EditorFileDialog.ACCESS_RESOURCES
		_model_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_model_dialog.title = "Choose the character 3D model"
		_model_dialog.add_filter("*.glb, *.gltf, *.fbx, *.blend, *.obj, *.tscn, *.scn", "3D models and scenes")
		_model_dialog.file_selected.connect(_set_model)
		add_child(_model_dialog)
	_model_dialog.popup_centered_ratio(0.6)


func _set_model(path: String) -> void:
	if not _valid():
		return
	var visual = _ch.get("visual_root")
	if not visual is Node3D:
		_status.text = "Add the Visual component first."
		return
	var res := load(path)
	var model: Node3D
	if res is PackedScene:
		var inst := (res as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		model = inst as Node3D
		if model == null:
			inst.free()
			_status.text = "That file is not a 3D model."
			return
	elif res is Mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = res as Mesh
		model = mi
	else:
		_status.text = "Could not open that file as a 3D model."
		return
	model.name = "Model"

	var root := EditorInterface.get_edited_scene_root()
	var old: Array[Node] = []
	for c in (visual as Node3D).get_children():
		if String(c.name) in ["Mesh", "FacingMarker", "Modelo", "Model"]:
			old.append(c)
	var ap := _find_animation_player(model)

	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	_self_change = true
	ur.create_action("Character: swap 3D model")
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
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	refresh_all()
	_status.text = "Model swapped%s. Adjust size and direction in \"Model Adjustment\"." % (" (animations connected)" if ap else "")
	# Animations imported earlier point to the old model: rebind them to the new skeleton.
	var skel := AnimTools.find_skeleton(model)
	if skel:
		for c in _ch.get_children():
			if c is AnimationPlayer:
				var r: Dictionary = AnimTools.rebind(c as AnimationPlayer, skel)
				if r.fixed > 0 or r.removed > 0:
					_status.text += " " + AnimTools.summary(r)


func _find_animation_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var r := _find_animation_player(c)
		if r:
			return r
	return null


## The model node inside Visual (the character rotates Visual in game,
## so size/direction adjustments are made on the model).
func _model_node() -> Node3D:
	var vis = _ch.get("visual_root")
	if not vis is Node3D:
		return null
	for model_name in ["Model", "Modelo", "Mesh"]:
		var n := (vis as Node3D).get_node_or_null(NodePath(model_name))
		if n is Node3D:
			return n as Node3D
	return null


# --- Details -----------------------------------------------------------------

const HELP_TEXTS := {
	"root": "The character itself: abilities, movement, jump, noise and sounds.\nClick the components on the left to see the details of each one.",
	"collision": "The physical size of the body (what hits walls and the floor).",
	"visual": "Groups the appearance. In game it turns toward where the character moves.",
	"model": "The 3D model. Adjust size, direction and height to fit the collision.",
	"anim": "Holds the animations. Choose which animation plays in each situation.",
	"camera": "The camera that follows the character.",
	"behavior": "The visual logic. Edit it in the Behavior tab, in the center.",
	"sockets": "Points attached to bones to hold objects.",
	"other": "Properties of this node.",
}


func _selected_node() -> Node:
	if _selected and is_instance_valid(_selected) and (_selected == _ch or _ch.is_ancestor_of(_selected)):
		return _selected
	_selected = _ch
	return _ch


func _refresh_details() -> void:
	for c in _details.get_children():
		_details.remove_child(c)
		c.queue_free()
	if _materials_view:
		_details_materials()
		return
	var n := _selected_node()
	var kind := _component_kind(n)
	_details_header(n, kind)
	match kind:
		"root":
			_details_character()
		"collision":
			_details_collision(n as CollisionShape3D)
		"visual":
			_details_visual(n as Node3D)
		"model":
			_details_model(n as Node3D)
		"anim":
			_details_animation(n as AnimationPlayer)
		"camera":
			_details_camera(n)
		"behavior":
			_details_behavior(n)
		"sockets":
			_hint("Sockets attach objects to skeleton bones. Edit them in the Animation Editor, Sockets tab.")
			var b := Button.new()
			b.text = "🎞 Open Sockets"
			b.pressed.connect(_open_sockets)
			_details.add_child(b)
		_:
			_details_generic(n)


func _component_kind(n: Node) -> String:
	if n == _ch:
		return "root"
	if n is CollisionShape3D:
		return "collision"
	if n == _ch.get("visual_root"):
		return "visual"
	if n is AnimationPlayer:
		return "anim"
	if n is CSCamera:
		return "camera"
	if n is NTBehaviorRunner:
		return "behavior"
	if n is BoneAttachment3D or (n.get_parent() == _ch and String(n.name) == "Sockets"):
		return "sockets"
	if n is Node3D and (n.scene_file_path != "" or n is MeshInstance3D):
		return "model"
	return "other"


func _details_header(n: Node, kind: String) -> void:
	var row := HBoxContainer.new()
	_details.add_child(row)
	var icon := TextureRect.new()
	icon.texture = _icon_for(n)
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.custom_minimum_size = Vector2(20, 20)
	row.add_child(icon)
	var name_edit := LineEdit.new()
	name_edit.text = n.name
	name_edit.tooltip_text = "Node name (Enter to rename)"
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.text_submitted.connect(_rename_node.bind(n))
	row.add_child(name_edit)
	var type_l := Label.new()
	type_l.text = n.get_class() if n.get_script() == null else (n.get_script() as Script).resource_path.get_file().get_basename()
	type_l.modulate = Color(1, 1, 1, 0.5)
	row.add_child(type_l)

	var help := Label.new()
	help.text = HELP_TEXTS.get(kind, "")
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.modulate = Color(1, 1, 1, 0.6)
	_details.add_child(help)

	var actions := HFlowContainer.new()
	_details.add_child(actions)
	if n == _ch:
		for comp in _quick_components():
			var b := Button.new()
			b.text = "→ " + comp[0]
			b.tooltip_text = "Show details of this component"
			b.pressed.connect(_select_component.bind(comp[1]))
			actions.add_child(b)
		var mb := Button.new()
		mb.text = "→ Materials"
		mb.tooltip_text = "Material slots of the character meshes"
		mb.pressed.connect(_show_materials)
		actions.add_child(mb)
	else:
		var back := Button.new()
		back.text = "← Character"
		back.pressed.connect(_select_component.bind(_ch))
		actions.add_child(back)
		var sel := Button.new()
		sel.text = "Select in Editor"
		sel.pressed.connect(EditorInterface.edit_node.bind(n))
		actions.add_child(sel)
		if n.get_parent() == _ch or n.owner == EditorInterface.get_edited_scene_root():
			var rem := Button.new()
			rem.text = "Remove"
			rem.tooltip_text = "Removes this component (Ctrl+Z or ↶ undoes it)"
			rem.pressed.connect(_remove_component.bind(n))
			actions.add_child(rem)


func _quick_components() -> Array:
	var out: Array = []
	var cs = _ch.get("collision_shape")
	if cs is Node:
		out.append(["Collision", cs])
	var vis = _ch.get("visual_root")
	if vis is Node:
		out.append(["Visual", vis])
	var model := _model_node()
	if model:
		out.append(["Model", model])
	var ap = _ch.get("animation_player")
	if ap is Node:
		out.append(["Animations", ap])
	for c in _ch.get_children():
		if c is CSCamera:
			out.append(["Camera", c])
		elif c is NTBehaviorRunner:
			out.append(["Behavior", c])
	return out


func _show_materials() -> void:
	_materials_view = true
	_refresh_components()
	_refresh_details()


func _select_component(n: Node) -> void:
	_materials_view = false
	_selected = n
	_refresh_components()
	_refresh_details()


# --- Materials -----------------------------------------------------------------

## Every material slot of the character: [[MeshInstance3D, surface index], ...]
## (same order as CharacterSystem.get_material_slot(), used by the graph).
func _material_slots() -> Array:
	var out: Array = []
	var vis = _ch.get("visual_root") if _valid() else null
	if vis is Node:
		_collect_slots(vis as Node, out)
	return out


func _collect_slots(n: Node, out: Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh:
		for i in (n as MeshInstance3D).mesh.get_surface_count():
			out.append([n, i])
	for c in n.get_children():
		_collect_slots(c, out)


func _material_name(m: Material) -> String:
	if m == null:
		return "none"
	if m.resource_name != "":
		return m.resource_name
	if m.resource_path != "" and not m.resource_path.contains("::"):
		return m.resource_path.get_file()
	return m.get_class()


func _details_materials() -> void:
	var title := Label.new()
	title.text = "🎨 Materials"
	title.add_theme_font_size_override("font_size", 17)
	_details.add_child(title)
	var back := Button.new()
	back.text = "← Character"
	back.pressed.connect(_select_component.bind(_ch))
	_details.add_child(back)
	_hint("Every mesh of the character and its material slots. Swap a slot's material, or change color/texture directly (an editable copy of the original material is created). \"Reset\" returns to the model's original material.")
	var slots := _material_slots()
	if slots.is_empty():
		_hint("No meshes found inside Visual. Swap the 3D model first.")
		return
	var last_mesh: Node = null
	for idx in slots.size():
		var mi: MeshInstance3D = slots[idx][0]
		var surf: int = slots[idx][1]
		if mi != last_mesh:
			_section(_details, "🧊 " + String(mi.name))
			last_mesh = mi
		var orig: Material = mi.mesh.surface_get_material(surf)
		var ov: Material = mi.get_surface_override_material(surf)
		var eff: Material = ov if ov else orig
		var head := Label.new()
		head.text = "Slot %d  (#%d)  —  %s%s" % [surf, idx, _material_name(eff), "  [override]" if ov else ""]
		head.modulate = Color(0.85, 0.85, 1.0)
		head.tooltip_text = "Global slot index #%d is used by the graph node \"Set Material Slot\"." % idx
		_details.add_child(head)

		var mrow := _row("Material", "Drop a material here to replace this slot. Empty = original material.")
		var picker := EditorResourcePicker.new()
		picker.base_type = "Material"
		picker.edited_resource = ov
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picker.resource_changed.connect(_on_slot_material_changed.bind(mi, surf))
		mrow.add_child(picker)

		if eff is BaseMaterial3D:
			var bm := eff as BaseMaterial3D
			var crow := _row("Color", "Albedo color (tints the texture).")
			var cp := ColorPickerButton.new()
			cp.color = bm.albedo_color
			cp.custom_minimum_size = Vector2(60, 24)
			cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cp.color_changed.connect(_on_slot_prop_changed.bind(mi, surf, "albedo_color"))
			crow.add_child(cp)
			_slot_texture_row(mi, surf, "Texture", "albedo_texture", bm.albedo_texture)
			_slot_texture_row(mi, surf, "Normal map", "normal_texture", bm.normal_texture)
			_add_slider("Roughness", bm.roughness, 0.0, 1.0, 0.01, "0 = shiny, 1 = matte.", _on_slot_float_changed.bind(mi, surf, "roughness"))
			_add_slider("Metallic", bm.metallic, 0.0, 1.0, 0.01, "0 = non-metal, 1 = metal.", _on_slot_float_changed.bind(mi, surf, "metallic"))
		elif eff is ShaderMaterial:
			_hint("Shader material: edit its parameters in the Inspector.")
		var brow := HBoxContainer.new()
		_details.add_child(brow)
		if ov:
			var reset := Button.new()
			reset.text = "Reset to original"
			reset.pressed.connect(_on_slot_material_changed.bind(null, mi, surf))
			brow.add_child(reset)
		if eff:
			var insp := Button.new()
			insp.text = "Edit in Inspector"
			insp.pressed.connect(_edit_slot_in_inspector.bind(mi, surf))
			brow.add_child(insp)


func _slot_texture_row(mi: MeshInstance3D, surf: int, label: String, prop: String, current: Texture2D) -> void:
	var row := _row(label, "Drag an image (Texture2D) from the FileSystem here.")
	var tp := EditorResourcePicker.new()
	tp.base_type = "Texture2D"
	tp.edited_resource = current
	tp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tp.resource_changed.connect(_on_slot_prop_changed.bind(mi, surf, prop))
	row.add_child(tp)


func _on_slot_float_changed(v: float, mi: MeshInstance3D, surf: int, prop: String) -> void:
	_on_slot_prop_changed(v, mi, surf, prop)


## Meshes inside an instanced model need "editable children" so overrides are saved.
func _make_editable(mi: Node) -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or mi.owner == root or mi.owner == null:
		return
	var inst := mi.owner
	while inst and inst.owner != root and inst.owner != null:
		inst = inst.owner
	if inst and not root.is_editable_instance(inst):
		root.set_editable_instance(inst, true)


func _on_slot_material_changed(mat: Variant, mi: MeshInstance3D, surf: int) -> void:
	if not is_instance_valid(mi):
		return
	_make_editable(mi)
	var prop := "surface_material_override/%d" % surf
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	_self_change = true
	ur.create_action("Character: material slot", UndoRedo.MERGE_DISABLE, _ch)
	ur.add_do_property(mi, prop, mat as Material)
	ur.add_undo_property(mi, prop, mi.get_surface_override_material(surf))
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	_refresh_components()
	_refresh_details()
	_preview_timer.start()


## Changes a property of the slot material. If the slot still uses the model's
## original material, an editable copy is created as override first.
func _on_slot_prop_changed(value: Variant, mi: MeshInstance3D, surf: int, prop: String) -> void:
	if not is_instance_valid(mi):
		return
	var mat := mi.get_surface_override_material(surf)
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	if mat == null:
		var orig := mi.mesh.surface_get_material(surf)
		mat = (orig.duplicate() if orig else StandardMaterial3D.new()) as Material
		_make_editable(mi)
		_self_change = true
		ur.create_action("Character: make material editable", UndoRedo.MERGE_DISABLE, _ch)
		ur.add_do_property(mi, "surface_material_override/%d" % surf, mat)
		ur.add_undo_property(mi, "surface_material_override/%d" % surf, null)
		ur.commit_action()
	if not mat is BaseMaterial3D:
		_self_change = false
		return
	_self_change = true
	ur.create_action("Character: material " + prop, UndoRedo.MERGE_ENDS, _ch)
	ur.add_do_property(mat, prop, value)
	ur.add_undo_property(mat, prop, mat.get(prop))
	if prop == "normal_texture":
		ur.add_do_property(mat, "normal_enabled", value != null)
		ur.add_undo_property(mat, "normal_enabled", (mat as BaseMaterial3D).normal_enabled)
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	_preview_timer.start()


func _edit_slot_in_inspector(mi: MeshInstance3D, surf: int) -> void:
	var m := mi.get_surface_override_material(surf)
	if m == null:
		m = mi.mesh.surface_get_material(surf)
	if m:
		EditorInterface.edit_resource(m)


func _add_enum(obj: Object, prop: String, label: String, options: Array) -> void:
	if not (prop in obj):
		return
	var row := _row(label, TIPS.get(prop, ""))
	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for o in options:
		ob.add_item(str(o))
	ob.select(clampi(int(obj.get(prop)), 0, options.size() - 1))
	ob.item_selected.connect(_on_enum_selected.bind(obj, prop))
	row.add_child(ob)


func _on_enum_selected(idx: int, obj: Object, prop: String) -> void:
	_set_prop(obj, prop, idx)


## Hand sockets + hand IK settings used to grab ledges.
func _climb_hands_details() -> void:
	var sub_l := Label.new()
	sub_l.text = "Hands (sockets + IK)"
	sub_l.modulate = Color(0.85, 0.85, 1.0)
	_details.add_child(sub_l)
	var sockets: Array = [""]
	var c := _ch.get_node_or_null(^"Sockets")
	if c:
		for sck in c.get_children():
			sockets.append(String(sck.name))
	for pair in [["left_hand_socket", "Left hand socket"], ["right_hand_socket", "Right hand socket"]]:
		var row := _row(pair[1], "Socket on the hand bone used to detect the ledge and to place the hand (IK).")
		var cur := str(_ch.get(pair[0]))
		var opts := sockets.duplicate()
		if not opts.has(cur):
			opts.append(cur)
		var ob := OptionButton.new()
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for o in opts:
			ob.add_item(str(o) if str(o) != "" else "(none)")
		ob.select(opts.find(cur))
		ob.item_selected.connect(_on_hand_socket_selected.bind(pair[0], opts))
		row.add_child(ob)
	var auto := Button.new()
	auto.text = "✋ Create Hand Sockets Automatically"
	auto.tooltip_text = "Finds the left/right hand bones of the skeleton and creates the LeftHand / RightHand sockets."
	auto.pressed.connect(_create_hand_sockets)
	_details.add_child(auto)
	_add_bool(_ch, "hand_ik_enabled", "Place hands with IK")
	_add_number(_ch, "hand_spacing", "Hand spacing", 0.05, 2.0, 0.01)
	_add_number(_ch, "hand_offset_up", "Hand offset up", -0.5, 0.5, 0.01)
	_add_number(_ch, "hand_offset_out", "Hand offset from wall", -0.5, 0.5, 0.01)
	_add_number(_ch, "arm_chain_length", "Arm bones in IK chain", 1.0, 4.0, 1.0)
	_add_number(_ch, "hand_ik_blend_time", "Hand IK blend (s)", 0.0, 1.0, 0.01)


func _on_hand_socket_selected(idx: int, prop: String, opts: Array) -> void:
	_set_prop(_ch, prop, str(opts[idx]))


## Creates LeftHand/RightHand sockets on the hand bones and selects them.
func _create_hand_sockets() -> void:
	var skel := AnimTools.find_skeleton(_ch.get("visual_root") as Node)
	if skel == null:
		_status.text = "The model has no skeleton. Swap the 3D model for one with bones first."
		return
	var bones := {"LeftHand": "", "RightHand": ""}
	for i in skel.get_bone_count():
		var nb := AnimTools.norm_bone(skel.get_bone_name(i))
		if bones.LeftHand == "" and (nb == "lefthand" or nb == "handl" or nb == "lhand" or nb == "handleft"):
			bones.LeftHand = skel.get_bone_name(i)
		if bones.RightHand == "" and (nb == "righthand" or nb == "handr" or nb == "rhand" or nb == "handright"):
			bones.RightHand = skel.get_bone_name(i)
	if bones.LeftHand == "" or bones.RightHand == "":
		_status.text = "Could not find the hand bones automatically. Create the sockets in Animation Editor → Sockets."
		return
	var root := EditorInterface.get_edited_scene_root()
	var container := _ch.get_node_or_null(^"Sockets")
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	_self_change = true
	ur.create_action("Character: create hand sockets", UndoRedo.MERGE_DISABLE, _ch)
	if container == null:
		container = Node3D.new()
		container.name = "Sockets"
		ur.add_do_method(_ch, "add_child", container, true)
		ur.add_do_method(self, "_own", container, root)
		ur.add_do_reference(container)
		ur.add_undo_method(_ch, "remove_child", container)
	for socket_name in bones:
		if container.has_node(NodePath(socket_name)):
			continue
		var ba := BoneAttachment3D.new()
		ba.name = socket_name
		ur.add_do_method(container, "add_child", ba, true)
		ur.add_do_method(self, "_own", ba, root)
		ur.add_do_method(self, "_link_hand_socket", ba, skel, bones[socket_name])
		ur.add_do_reference(ba)
		ur.add_undo_method(container, "remove_child", ba)
	ur.add_do_property(_ch, "left_hand_socket", "LeftHand")
	ur.add_undo_property(_ch, "left_hand_socket", _ch.get("left_hand_socket"))
	ur.add_do_property(_ch, "right_hand_socket", "RightHand")
	ur.add_undo_property(_ch, "right_hand_socket", _ch.get("right_hand_socket"))
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	refresh_all()
	_status.text = "Hand sockets ready: LeftHand → %s, RightHand → %s." % [bones.LeftHand, bones.RightHand]


func _link_hand_socket(ba: BoneAttachment3D, skel: Skeleton3D, bone: String) -> void:
	if not ba.is_inside_tree() or not is_instance_valid(skel):
		return
	ba.use_external_skeleton = true
	ba.external_skeleton = ba.get_path_to(skel)
	ba.bone_name = bone


func _details_character() -> void:
	for group in FIELDS:
		_section(_details, group[0])
		for f in group[1]:
			if f.size() == 2:
				_add_bool(_ch, f[0], f[1])
			elif f.size() == 3:
				_add_enum(_ch, f[0], f[1], f[2])
			else:
				_add_number(_ch, f[0], f[1], f[2], f[3], f[4])
		if group[0] == "Ledge Grab & Climb":
			_climb_hands_details()
	_section(_details, "Sounds")
	for f in SOUND_FIELDS:
		_add_resource(_ch, f[0], f[1], "AudioStream")
	_add_number(_ch, "sound_volume_db", "Volume (dB)", -40.0, 12.0, 0.5)
	_add_number(_ch, "sound_pitch_variation", "Pitch variation", 0.0, 0.5, 0.01)


func _details_collision(cs: CollisionShape3D) -> void:
	_section(_details, "Size")
	if cs.shape is CapsuleShape3D:
		var shape := cs.shape as CapsuleShape3D
		_add_slider("Body height", shape.height, 0.2, 5.0, 0.01,
			"Collision height. The green capsule in the Viewport shows the size.", _on_capsule_changed.bind(cs, "height"))
		_add_slider("Width (radius)", shape.radius, 0.05, 2.0, 0.01,
			"Collision thickness.", _on_capsule_changed.bind(cs, "radius"))
		if cs == _ch.get("collision_shape"):
			_add_number(_ch, "body_radius", "Radius used for ledges", 0.05, 2.0, 0.01)
	elif cs.shape is BoxShape3D:
		_add_vector3(cs.shape, "size", "Size (x, y, z)")
	else:
		_hint("Collision shape without quick settings. Use \"Select in Editor\".")
	_section(_details, "Position")
	_add_vector3(cs, "position", "Position (x, y, z)")
	_add_bool(cs, "disabled", "Disabled")


func _details_visual(vis: Node3D) -> void:
	var model := _model_node()
	if model:
		_section(_details, "Model Adjustment")
		_add_model_fields(model)
	else:
		_hint("No model inside Visual.")
	var b := Button.new()
	b.text = "Swap 3D Model (.glb, .fbx...)"
	b.pressed.connect(_ask_model)
	_details.add_child(b)


func _details_model(model: Node3D) -> void:
	_section(_details, "Model Adjustment")
	_add_model_fields(model)
	_add_bool(model, "visible", "Visible")
	var b := Button.new()
	b.text = "Swap 3D Model (.glb, .fbx...)"
	b.pressed.connect(_ask_model)
	_details.add_child(b)


func _add_model_fields(model: Node3D) -> void:
	_add_slider("Size (scale)", model.scale.x, 0.01, 10.0, 0.01,
		"Scales the model without changing the collision.", _on_model_scale.bind(model))
	_add_slider("Rotate (degrees)", model.rotation_degrees.y, -180.0, 180.0, 1.0,
		"Rotate until the model face points to the blue arrow in the Viewport.", _on_model_rotation.bind(model))
	_add_slider("Height", model.position.y, -5.0, 5.0, 0.01,
		"Move the model up/down until the feet touch the floor.", _on_model_height.bind(model))


func _details_camera(cam: Node) -> void:
	_section(_details, "Camera Shake")
	_add_bool(cam, "shake_enabled", "Shake enabled")
	_add_number(cam, "shake_intensity", "Shake intensity (x)", 0.0, 3.0, 0.05)
	_add_number(cam, "shake_max_offset", "Max offset", 0.0, 2.0, 0.05)
	_add_number(cam, "shake_max_roll", "Max roll (degrees)", 0.0, 20.0, 0.5)
	_add_number(cam, "shake_decay", "Shake decay", 0.1, 10.0, 0.1)

	_section(_details, "Framing")
	_add_vector3(cam, "offset", "Offset (x, y, z)")
	_add_vector3(cam, "look_offset", "Look offset (x, y, z)")
	_add_number(cam, "default_fov", "Field of view", 10.0, 120.0, 0.5)

	_section(_details, "Follow Character")
	_add_number(cam, "follow_smoothing", "Smoothing (sides)", 0.1, 20.0, 0.1)
	_add_number(cam, "vertical_smoothing", "Smoothing (height)", 0.1, 20.0, 0.1)
	_add_number(cam, "rotation_smoothing", "Rotation smoothing", 0.1, 20.0, 0.1)
	_add_number(cam, "look_ahead", "Look ahead", 0.0, 5.0, 0.1)
	_add_bool(cam, "follow_jumps", "Follow jumps up/down")
	_add_number(cam, "jump_follow_threshold", "Height to follow climbs", 0.2, 10.0, 0.1)
	_add_bool(cam, "dead_zone_enabled", "Dead zone (camera still in the middle)")
	_add_vector2(cam, "dead_zone_size", "Dead zone size")

	_section(_details, "React to Character")
	_add_bool(cam, "react_to_character", "Enabled")
	_add_number(cam, "crouch_distance", "Crouch distance (x)", 0.3, 2.0, 0.05)
	_add_number(cam, "hidden_distance", "Hidden distance (x)", 0.3, 2.0, 0.05)
	_add_number(cam, "run_fov_boost", "Run FOV boost (degrees)", 0.0, 30.0, 0.5)
	_add_number(cam, "reaction_speed", "Reaction speed", 0.1, 10.0, 0.1)

	_section(_details, "Walls and Bounds")
	_add_bool(cam, "avoid_obstacles", "Move closer when a wall is in front")
	_add_number(cam, "obstacle_margin", "Wall margin", 0.0, 2.0, 0.05)
	_add_bool(cam, "use_bounds", "Limit camera area")
	_add_vector3(cam, "bounds_min", "Bounds min")
	_add_vector3(cam, "bounds_max", "Bounds max")

	_section(_details, "Handheld Sway")
	_add_number(cam, "sway_amount", "Amount", 0.0, 2.0, 0.05)
	_add_number(cam, "sway_speed", "Speed", 0.0, 5.0, 0.05)
	_add_bool(cam, "update_in_physics", "Update with physics")


func _add_vector2(obj: Object, prop: String, label: String) -> void:
	if not (prop in obj):
		return
	var row := _row(label, TIPS.get(prop, ""))
	var v: Vector2 = obj.get(prop)
	for axis in 2:
		var s := EditorSpinSlider.new()
		s.label = ["width", "height"][axis]
		s.min_value = 0
		s.max_value = 20
		s.step = 0.05
		s.allow_greater = true
		s.value = v[axis]
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.value_changed.connect(_on_vec2_axis_changed.bind(obj, prop, axis))
		row.add_child(s)


func _on_vec2_axis_changed(value: float, obj: Object, prop: String, axis: int) -> void:
	var v: Vector2 = obj.get(prop)
	v[axis] = value
	_set_prop(obj, prop, v)


func _details_behavior(r: Node) -> void:
	_section(_details, "Behavior")
	_add_bool(r, "enabled", "Enabled")
	_add_bool(r, "debug_log", "Print every node to Output")
	var g = r.get("graph")
	if g is NTBehaviorGraph:
		var info := Label.new()
		info.text = "%d nodes · %d wires · %d variables" % [(g as NTBehaviorGraph).nodes.size(), (g as NTBehaviorGraph).connections.size(), (g as NTBehaviorGraph).variables.size()]
		info.modulate = Color(1, 1, 1, 0.6)
		_details.add_child(info)
	var open_b := Button.new()
	open_b.text = "Open the graph (Behavior tab)"
	open_b.pressed.connect(_open_graph_tab)
	_details.add_child(open_b)
	var vars_b := Button.new()
	vars_b.text = "Edit variables"
	vars_b.pressed.connect(_open_graph_vars)
	_details.add_child(vars_b)


func _open_graph_tab() -> void:
	_tabs.current_tab = _graph_editor.get_index()


func _open_graph_vars() -> void:
	_open_graph_tab()
	_graph_editor.call("_open_vars")


func _details_animation(ap: AnimationPlayer) -> void:
	var anims: PackedStringArray = ap.get_animation_list()
	if ap != _ch.get("animation_player"):
		_hint("This is not the AnimationPlayer used by the character.")
		var use := Button.new()
		use.text = "Use this AnimationPlayer on the character"
		use.pressed.connect(_set_prop.bind(_ch, "animation_player", ap))
		_details.add_child(use)
	var open_b := Button.new()
	open_b.text = "🎞 Open Animation Editor (states and sockets)"
	open_b.custom_minimum_size.y = 34
	open_b.pressed.connect(_open_anim_editor)
	_details.add_child(open_b)
	var states = _ch.get("animation_states")
	if states is Array and not (states as Array).is_empty():
		_section(_details, "Animation States")
		for st in states:
			if st is CSAnimState:
				var s := st as CSAnimState
				_hint("• %s → %s  (%s)" % [s.state_name, s.animation if s.animation != &"" else "no animation", CSAnimState.condition_label(s.condition)])
		_section(_details, "Playback")
		_add_number(ap, "speed_scale", "Animation play rate", 0.0, 5.0, 0.05)
		return
	_hint("Simple mapping (below) or, for unlimited states with their own rules, use the Animation Editor.")
	_section(_details, "Animation per situation")
	if anims.is_empty():
		_hint("No animations yet. Click \"Select in Editor\" and create them in the Godot Animation panel.")
		return
	var mapping: Dictionary = _ch.get("state_animations")
	for st in STATES:
		var row := _row(STATE_LABELS[st], "")
		var ob := OptionButton.new()
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ob.add_item("(none)")
		var selected := 0
		for i in anims.size():
			ob.add_item(anims[i])
			if str(mapping.get(st, "")) == anims[i]:
				selected = i + 1
		ob.select(selected)
		ob.item_selected.connect(_on_anim_selected.bind(st, ob))
		row.add_child(ob)
	_add_bool(_ch, "force_loop_animations", "Loop")
	_section(_details, "Playback")
	_add_number(ap, "speed_scale", "Animation play rate", 0.0, 5.0, 0.05)


func _details_generic(n: Node) -> void:
	if n is Node3D:
		_section(_details, "Transform")
		_add_vector3(n, "position", "Position")
		_add_vector3(n, "rotation_degrees", "Rotation (degrees)")
		_add_vector3(n, "scale", "Scale")
		_add_bool(n, "visible", "Visible")
	var any := false
	for p in n.get_property_list():
		var usage: int = p.usage
		if (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0 or (usage & PROPERTY_USAGE_EDITOR) == 0:
			continue
		if not any:
			_section(_details, "Script Properties")
			any = true
		var prop: String = p.name
		var label := prop.capitalize()
		match int(p.type):
			TYPE_BOOL:
				_add_bool(n, prop, label)
			TYPE_INT, TYPE_FLOAT:
				_add_number(n, prop, label, -1000.0, 1000.0, 1.0 if int(p.type) == TYPE_INT else 0.01)
			TYPE_VECTOR3:
				_add_vector3(n, prop, label)
			TYPE_STRING, TYPE_STRING_NAME:
				_add_text(n, prop, label)
			TYPE_OBJECT:
				if int(p.hint) == PROPERTY_HINT_RESOURCE_TYPE:
					_add_resource(n, prop, label, str(p.hint_string))
	if not (n is Node3D) and not any:
		_hint("This node has no quick settings. Use \"Select in Editor\" to see it in the Inspector.")


func _add_text(obj: Object, prop: String, label: String) -> void:
	if not (prop in obj):
		return
	var row := _row(label, TIPS.get(prop, ""))
	var le := LineEdit.new()
	le.text = str(obj.get(prop))
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.text_submitted.connect(_on_text_submitted.bind(obj, prop))
	le.focus_exited.connect(_on_text_focus_exited.bind(le, obj, prop))
	row.add_child(le)


func _on_text_submitted(text: String, obj: Object, prop: String) -> void:
	if str(obj.get(prop)) != text:
		_set_prop(obj, prop, text)


func _on_text_focus_exited(le: LineEdit, obj: Object, prop: String) -> void:
	_on_text_submitted(le.text, obj, prop)


func _rename_node(new_name: String, n: Node) -> void:
	new_name = new_name.strip_edges().validate_node_name()
	if new_name == "" or new_name == String(n.name) or not is_instance_valid(n):
		return
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	_self_change = true
	ur.create_action("Character: rename")
	ur.add_do_property(n, "name", new_name)
	ur.add_undo_property(n, "name", n.name)
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	_refresh_components()


func _remove_component(n: Node) -> void:
	if not is_instance_valid(n) or n == _ch:
		return
	var parent := n.get_parent()
	var root := EditorInterface.get_edited_scene_root()
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	_self_change = true
	ur.create_action("Character: remove " + String(n.name))
	for prop in ["visual_root", "collision_shape", "animation_player"]:
		var v = _ch.get(prop)
		if v is Node and (v == n or n.is_ancestor_of(v)):
			ur.add_do_property(_ch, prop, null)
			ur.add_undo_property(_ch, prop, v)
	ur.add_do_method(parent, "remove_child", n)
	ur.add_undo_method(parent, "add_child", n)
	ur.add_undo_method(parent, "move_child", n, n.get_index())
	ur.add_undo_method(self, "_own", n, root)
	ur.add_undo_reference(n)
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	_selected = _ch
	refresh_all()


func _on_model_scale(v: float, model: Node3D) -> void:
	_set_prop(model, "scale", Vector3.ONE * v)


func _on_model_rotation(v: float, model: Node3D) -> void:
	_set_prop(model, "rotation_degrees", Vector3(model.rotation_degrees.x, v, model.rotation_degrees.z))


func _on_model_height(v: float, model: Node3D) -> void:
	_set_prop(model, "position", Vector3(model.position.x, v, model.position.z))


func _on_capsule_changed(value: float, cs: CollisionShape3D, prop: String) -> void:
	_set_capsule(cs, prop, value)


func _set_capsule(cs: CollisionShape3D, prop: String, value: float) -> void:
	if not is_instance_valid(cs) or not cs.shape is CapsuleShape3D:
		return
	var shape := cs.shape as CapsuleShape3D
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	_self_change = true
	ur.create_action("Character: collision " + prop, UndoRedo.MERGE_ENDS, _ch)
	ur.add_do_property(shape, prop, value)
	ur.add_undo_property(shape, prop, shape.get(prop))
	if prop == "height":
		ur.add_do_property(cs, "position", Vector3(cs.position.x, value * 0.5, cs.position.z))
		ur.add_undo_property(cs, "position", cs.position)
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	_preview_timer.start()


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
	_add_slider(label, float(obj.get(prop)), min_v, max_v, step, TIPS.get(prop, ""), _on_number_changed.bind(obj, prop))


func _on_number_changed(v: float, obj: Object, prop: String) -> void:
	_set_prop(obj, prop, int(v) if typeof(obj.get(prop)) == TYPE_INT else v)


func _add_slider(label: String, value: float, min_v: float, max_v: float, step: float, tip: String, cb: Callable) -> void:
	var row := _row(label, tip)
	var s := EditorSpinSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.allow_greater = true
	s.allow_lesser = min_v < 0.0
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.tooltip_text = tip
	s.value_changed.connect(cb)
	row.add_child(s)


func _add_bool(obj: Object, prop: String, label: String) -> void:
	if not (prop in obj):
		return
	var row := _row(label, TIPS.get(prop, ""))
	var cb := CheckButton.new()
	cb.button_pressed = bool(obj.get(prop))
	cb.tooltip_text = TIPS.get(prop, "")
	cb.toggled.connect(func(on: bool): _set_prop(obj, prop, on))
	row.add_child(cb)


func _add_resource(obj: Object, prop: String, label: String, base_type: String) -> void:
	if not (prop in obj):
		return
	var row := _row(label, "Drag an audio file from the FileSystem here.")
	var picker := EditorResourcePicker.new()
	picker.base_type = base_type
	picker.edited_resource = obj.get(prop)
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.resource_changed.connect(func(r: Resource): _set_prop(obj, prop, r))
	row.add_child(picker)


func _add_vector3(obj: Object, prop: String, label: String) -> void:
	if not (prop in obj):
		return
	var row := _row(label, "")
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
	_self_change = true
	ur.create_action("Character: " + prop, UndoRedo.MERGE_ENDS, _ch if _valid() else obj)
	ur.add_do_property(obj, prop, value)
	ur.add_undo_property(obj, prop, obj.get(prop))
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	_preview_timer.start()


# --- 3D Viewport -------------------------------------------------------------

func _make_preview() -> Control:
	var box := VBoxContainer.new()
	box.name = "Viewport"
	var top := HBoxContainer.new()
	box.add_child(top)
	var col_cb := CheckBox.new()
	col_cb.text = "Show collision"
	col_cb.button_pressed = _show_collision
	col_cb.toggled.connect(_on_show_collision_toggled)
	top.add_child(col_cb)
	var reset := Button.new()
	reset.text = "Recenter"
	reset.pressed.connect(_on_center_preview)
	top.add_child(reset)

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
	# Arrow on the floor showing the character front (-Z)
	var arrow_mesh := BoxMesh.new()
	arrow_mesh.size = Vector3(0.06, 0.01, 0.7)
	var arrow_mat := StandardMaterial3D.new()
	arrow_mat.albedo_color = Color(0.3, 0.6, 1.0)
	arrow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	arrow_mesh.material = arrow_mat
	var arrow := MeshInstance3D.new()
	arrow.mesh = arrow_mesh
	arrow.position = Vector3(0, 0.01, -0.75)
	_preview_vp.add_child(arrow)
	var tip_mesh := PrismMesh.new()
	tip_mesh.size = Vector3(0.25, 0.2, 0.01)
	tip_mesh.material = arrow_mat
	var tip := MeshInstance3D.new()
	tip.mesh = tip_mesh
	tip.position = Vector3(0, 0.01, -1.15)
	tip.rotation_degrees = Vector3(-90, 0, 0)
	_preview_vp.add_child(tip)

	_preview_pivot = Node3D.new()
	_preview_vp.add_child(_preview_pivot)
	_preview_cam = Camera3D.new()
	_preview_cam.current = true
	_preview_cam.fov = 40
	_preview_vp.add_child(_preview_cam)

	var hint := Label.new()
	hint.text = "Drag to orbit  ·  Mouse wheel: zoom  ·  Blue arrow = character front  ·  Green capsule = collision"
	hint.modulate = Color(1, 1, 1, 0.55)
	box.add_child(hint)
	return box


func _on_show_collision_toggled(on: bool) -> void:
	_show_collision = on
	_refresh_preview()


func _on_center_preview() -> void:
	_orbit = Vector2(0.6, 0.25)
	_refresh_preview()


func _refresh_preview() -> void:
	if _preview_pivot == null or not _valid():
		return
	for c in _preview_pivot.get_children():
		_preview_pivot.remove_child(c)
		c.queue_free()
	var visual = _ch.get("visual_root")
	if visual is Node3D:
		var dup := (visual as Node3D).duplicate() as Node3D
		if dup:
			_preview_pivot.add_child(dup)
			dup.transform = (visual as Node3D).transform
			dup.visible = true
	var height := 1.2
	var cs = _ch.get("collision_shape")
	if cs is CollisionShape3D and (cs as CollisionShape3D).shape is CapsuleShape3D:
		var shape := (cs as CollisionShape3D).shape as CapsuleShape3D
		height = shape.height
		if _show_collision:
			var cap := CapsuleMesh.new()
			cap.radius = shape.radius
			cap.height = shape.height
			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.2, 1.0, 0.4, 0.22)
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.no_depth_test = true
			cap.material = mat
			var mi := MeshInstance3D.new()
			mi.mesh = cap
			mi.position = (cs as CollisionShape3D).position
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_preview_pivot.add_child(mi)
	_preview_target = Vector3(0, height * 0.5, 0)
	if not _dragging:
		_zoom = clamp(_zoom, height * 1.5, height * 6.0)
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


# --- Behavior ----------------------------------------------------------------

func _refresh_graph() -> void:
	var runner := _find_runner()
	if runner:
		_graph_editor.call("edit_runner", runner)
	else:
		_graph_editor.call("edit_graph", null)
		_graph_editor.call("set_empty_text", "This character has no Behavior yet.\nClick \"+ Behavior\" in Add Component (on the left).")


# --- UI util -----------------------------------------------------------------

func _section(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.modulate = Color(0.85, 0.75, 1.0)
	parent.add_child(l)
	parent.add_child(HSeparator.new())


func _row(label: String, tip: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size.x = 190
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if tip != "":
		l.tooltip_text = tip
		l.mouse_filter = Control.MOUSE_FILTER_STOP
		l.text += "  ⓘ"
	row.add_child(l)
	_details.add_child(row)
	return row


func _hint(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.modulate = Color(1, 1, 1, 0.55)
	_details.add_child(l)

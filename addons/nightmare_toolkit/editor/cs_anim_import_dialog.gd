@tool
extends Window
## "Import Animations": binds animations from other files (e.g. Mixamo
## "Without Skin", .fbx/.glb with only a skeleton) to the CharacterSystem skeleton.
## Bone track paths are rewritten to the character skeleton
## (matching names, e.g. mixamorig:Hips = mixamorig_Hips = Hips).

signal imported(names: PackedStringArray, auto_states: bool)

const Builder := preload("res://addons/nightmare_toolkit/editor/nt_character_builder.gd")
const EXTENSIONS := ["fbx", "glb", "gltf", "blend", "dae", "res", "tres", "anim"]
const LOOP_HINTS := ["idle", "walk", "run", "parad", "andar", "andando", "corr", "loop", "crouch", "agach", "sneak", "breath", "hang", "fall"]
const AP_NAME := "Animations"
const LEGACY_AP_NAME := "Animacoes"

var plugin  # EditorPlugin

var _ch: Node
var _entries: Array = []  # [{anim, name, file, matched, total, loop, include}]
var _tree: Tree
var _owner_label: Label
var _root_mode: OptionButton
const ALL_AXES_HINTS := ["climb", "vault", "hang", "mantle", "ledge", "braced", "tocrouch", "jumpover", "scale"]
var _rot_only: CheckBox
var _keep_hips_height: CheckBox
var _auto_states: CheckBox
var _status: Label
var _files_dialog: EditorFileDialog
var _dir_dialog: EditorFileDialog
var _norm_re := RegEx.create_from_string("^mixamorig\\d*[:_\\s]?")


func _init() -> void:
	title = "Import Animations"
	size = Vector2i(980, 640)
	min_size = Vector2i(760, 460)
	transient = true
	exclusive = true
	visible = false
	close_requested.connect(hide)

	var bg := Panel.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	add_child(margin)
	var vb := VBoxContainer.new()
	margin.add_child(vb)

	var q := Label.new()
	q.text = "Who do these animations belong to?"
	q.add_theme_font_size_override("font_size", 17)
	vb.add_child(q)
	_owner_label = Label.new()
	_owner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_owner_label)
	vb.add_child(HSeparator.new())

	var bar := HBoxContainer.new()
	vb.add_child(bar)
	_btn(bar, "+ Animation Files...", _ask_files, "Select one or more .fbx/.glb files (e.g. Mixamo without skin)")
	_btn(bar, "+ Whole Folder...", _ask_dir, "Takes every animation file in a folder")
	_btn(bar, "+ Current Model Animations", _scan_current_model, "Includes the animations that came inside the model itself")
	_btn(bar, "Clear List", _clear, "")

	_tree = Tree.new()
	_tree.columns = 5
	_tree.column_titles_visible = true
	_tree.hide_root = true
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.set_column_title(0, "Import")
	_tree.set_column_title(1, "Animation Name")
	_tree.set_column_title(2, "Loop")
	_tree.set_column_title(3, "Compatible Bones")
	_tree.set_column_title(4, "File")
	_tree.set_column_expand(0, false)
	_tree.set_column_custom_minimum_width(0, 70)
	_tree.set_column_expand(2, false)
	_tree.set_column_custom_minimum_width(2, 50)
	_tree.set_column_expand(3, false)
	_tree.set_column_custom_minimum_width(3, 150)
	_tree.item_edited.connect(_on_item_edited)
	vb.add_child(_tree)

	var rrow := HBoxContainer.new()
	vb.add_child(rrow)
	var rl := Label.new()
	rl.text = "Root motion (hips moving the character):"
	rrow.add_child(rl)
	_root_mode = OptionButton.new()
	_root_mode.add_item("Auto: climb/vault/hang = remove all, others = remove horizontal")
	_root_mode.add_item("Remove horizontal only (X, Z) — in place")
	_root_mode.add_item("Remove all axes (X, Y, Z)")
	_root_mode.add_item("Keep root motion")
	_root_mode.select(0)
	_root_mode.tooltip_text = "The CharacterSystem moves the body by code. If the animation also moves the hips, the character slides or floats (e.g. Mixamo climbs have no \"In Place\" option)."
	rrow.add_child(_root_mode)
	_rot_only = _check(vb, "Bone rotations only (recommended if the animation comes from another character/size)", true)
	_keep_hips_height = _check(vb, "Keep hips up/down motion (uncheck if the character sinks into the floor or floats)", true)
	_auto_states = _check(vb, "Create/fill animation states automatically by name", true)

	var bottom := HBoxContainer.new()
	vb.add_child(bottom)
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.modulate = Color(1, 1, 1, 0.7)
	bottom.add_child(_status)
	_btn(bottom, "Cancel", hide, "")
	var imp := Button.new()
	imp.text = "  Import and Bind  "
	imp.pressed.connect(_do_import)
	bottom.add_child(imp)


func open(ch: Node) -> void:
	_ch = ch
	_entries.clear()
	_refresh_owner()
	_refresh_tree()
	_status.text = "Add animation files. Tip: in Mixamo, download animations as FBX \"Without Skin\"."
	popup_centered()


# --- Character skeleton ------------------------------------------------------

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


func _refresh_owner() -> void:
	var skel := _skeleton()
	if skel == null:
		_owner_label.text = "⚠ The character \"%s\" has no skeleton (Skeleton3D). Swap the model for one with bones in the Configurator before importing." % _ch.name
		_owner_label.modulate = Color(1, 0.6, 0.5)
		return
	_owner_label.modulate = Color(1, 1, 1)
	_owner_label.text = "Character: %s   ·   Skeleton: %s (%d bones)\nThe animations will be rebound to this skeleton and saved in the character animation file." % [
		_ch.name, String(_ch.get_path_to(skel)), skel.get_bone_count()]


## "Normalized" bone name to compare skeletons (Mixamo and others).
func _norm(bone: String) -> String:
	var s := _norm_re.sub(bone.to_lower(), "")
	var out := ""
	for ch in s:
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
	return out


func _target_bone_map(skel: Skeleton3D) -> Dictionary:
	var m := {}
	for i in skel.get_bone_count():
		m[_norm(skel.get_bone_name(i))] = skel.get_bone_name(i)
	return m


# --- Reading files -----------------------------------------------------------

func _ask_files() -> void:
	if _files_dialog == null:
		_files_dialog = _make_dialog(EditorFileDialog.FILE_MODE_OPEN_FILES, "Animation files")
		_files_dialog.files_selected.connect(_on_files_selected)
	_files_dialog.popup_centered_ratio(0.6)


func _ask_dir() -> void:
	if _dir_dialog == null:
		_dir_dialog = _make_dialog(EditorFileDialog.FILE_MODE_OPEN_DIR, "Folder with animations")
		_dir_dialog.dir_selected.connect(_on_dir_selected)
	_dir_dialog.popup_centered_ratio(0.6)


func _make_dialog(mode: int, t: String) -> EditorFileDialog:
	var d := EditorFileDialog.new()
	d.access = EditorFileDialog.ACCESS_RESOURCES
	d.file_mode = mode
	d.title = t
	d.add_filter("*.fbx, *.glb, *.gltf, *.blend, *.dae, *.res, *.tres, *.anim", "Animations / models")
	add_child(d)
	return d


func _on_files_selected(paths: PackedStringArray) -> void:
	for p in paths:
		_scan_file(p)
	_refresh_tree()


func _on_dir_selected(dir: String) -> void:
	var da := DirAccess.open(dir)
	if da == null:
		return
	var count := 0
	for f in da.get_files():
		if f.get_extension().to_lower() in EXTENSIONS and not f.ends_with("_animacoes.res") and not f.ends_with("_animations.res"):
			_scan_file(dir.path_join(f))
			count += 1
	_refresh_tree()
	_status.text = "%d files read from the folder." % count


func _scan_current_model() -> void:
	var vis = _ch.get("visual_root")
	if not vis is Node:
		return
	var found := 0
	for ap in (vis as Node).find_children("*", "AnimationPlayer", true, false):
		var root := (ap as AnimationPlayer).get_node_or_null((ap as AnimationPlayer).root_node)
		found += _scan_player(ap as AnimationPlayer, root, "current model")
	_refresh_tree()
	_status.text = "%d animations from the current model added." % found


func _scan_file(path: String) -> void:
	var res := load(path)
	var file_label := path.get_file()
	var base := path.get_file().get_basename()
	if res is Animation:
		_add_entry(res as Animation, null, base, file_label)
	elif res is AnimationLibrary:
		var lib := res as AnimationLibrary
		for an in lib.get_animation_list():
			_add_entry(lib.get_animation(an), null, base if lib.get_animation_list().size() == 1 else "%s_%s" % [base, an], file_label)
	elif res is PackedScene:
		var inst := (res as PackedScene).instantiate()
		var aps := inst.find_children("*", "AnimationPlayer", true, false)
		if inst is AnimationPlayer:
			aps.append(inst)
		var total := 0
		for ap in aps:
			var root := (ap as AnimationPlayer).get_node_or_null((ap as AnimationPlayer).root_node)
			total += _scan_player(ap as AnimationPlayer, root, file_label, base)
		inst.free()
		if total == 0:
			_status.text = "%s has no animations." % file_label
	else:
		_status.text = "Could not read %s." % file_label


func _scan_player(ap: AnimationPlayer, src_root: Node, file_label: String, base := "") -> int:
	var names := ap.get_animation_list()
	var n := 0
	for an in names:
		if String(an) == "RESET":
			continue
		var nice := base if base != "" and names.size() <= 2 else String(an).get_file()
		_add_entry(ap.get_animation(an), src_root, nice, file_label)
		n += 1
	return n


## Copies the animation rewriting bone track paths to the character skeleton.
func _add_entry(src: Animation, src_root: Node, anim_name: String, file_label: String) -> void:
	var skel := _skeleton()
	if skel == null or src == null:
		return
	var tgt_root := _target_root()
	var skel_path := String(tgt_root.get_path_to(skel))
	var bone_map := _target_bone_map(skel)
	var a := src.duplicate(true) as Animation
	var seen := {}
	var matched := {}
	for i in range(a.get_track_count() - 1, -1, -1):
		var tp := a.track_get_path(i)
		var t := a.track_get_type(i)
		var bone := tp.get_concatenated_subnames()
		var is_bone_track := t in [Animation.TYPE_POSITION_3D, Animation.TYPE_ROTATION_3D, Animation.TYPE_SCALE_3D] and bone != ""
		if is_bone_track and src_root:
			var node := src_root.get_node_or_null(NodePath(tp.get_concatenated_names()))
			if node and not (node is Skeleton3D):
				is_bone_track = false
		if not is_bone_track:
			a.remove_track(i)
			continue
		seen[bone] = true
		var key := _norm(bone)
		if bone_map.has(key):
			a.track_set_path(i, NodePath("%s:%s" % [skel_path, bone_map[key]]))
			matched[bone] = true
		else:
			a.remove_track(i)
	var lname := anim_name.to_lower()
	var loop := false
	for h in LOOP_HINTS:
		if lname.contains(h):
			loop = true
			break
	_entries.append({
		"anim": a, "name": anim_name.validate_node_name(), "file": file_label,
		"matched": matched.size(), "total": seen.size(), "loop": loop, "include": matched.size() > 0,
	})


# --- List --------------------------------------------------------------------

func _refresh_tree() -> void:
	_tree.clear()
	var root := _tree.create_item()
	for i in _entries.size():
		var e: Dictionary = _entries[i]
		var it := _tree.create_item(root)
		it.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
		it.set_editable(0, true)
		it.set_checked(0, e.include)
		it.set_metadata(0, i)
		it.set_text(1, e.name)
		it.set_editable(1, true)
		it.set_cell_mode(2, TreeItem.CELL_MODE_CHECK)
		it.set_editable(2, true)
		it.set_checked(2, e.loop)
		var m: int = e.matched
		var t: int = e.total
		if t == 0:
			it.set_text(3, "no bones ✕")
			it.set_custom_color(3, Color(1, 0.45, 0.4))
		elif m == t:
			it.set_text(3, "%d/%d ✔" % [m, t])
			it.set_custom_color(3, Color(0.5, 1, 0.55))
		elif m == 0:
			it.set_text(3, "0/%d ✕ different skeleton" % t)
			it.set_custom_color(3, Color(1, 0.45, 0.4))
		else:
			it.set_text(3, "%d/%d ⚠" % [m, t])
			it.set_custom_color(3, Color(1, 0.85, 0.4))
		it.set_tooltip_text(3, "Animation bones that exist in the character skeleton. Unmatched bones are ignored.")
		it.set_text(4, e.file)


func _on_item_edited() -> void:
	var it := _tree.get_edited()
	if it == null:
		return
	var i := int(it.get_metadata(0))
	if i < 0 or i >= _entries.size():
		return
	_entries[i].include = it.is_checked(0)
	_entries[i].name = it.get_text(1).strip_edges().validate_node_name()
	_entries[i].loop = it.is_checked(2)


func _clear() -> void:
	_entries.clear()
	_refresh_tree()


# --- Import ------------------------------------------------------------------

func _target_ap() -> AnimationPlayer:
	var ap := _ch.get_node_or_null(NodePath(AP_NAME)) as AnimationPlayer
	if ap == null:
		ap = _ch.get_node_or_null(NodePath(LEGACY_AP_NAME)) as AnimationPlayer
	return ap


## Root node of animation paths: the character itself (AnimationPlayer is its child).
func _target_root() -> Node:
	var ap := _target_ap()
	if ap:
		var r := ap.get_node_or_null(ap.root_node)
		if r:
			return r
	return _ch


func _do_import() -> void:
	var skel := _skeleton()
	if skel == null:
		_status.text = "The character has no skeleton."
		return
	var chosen: Array = _entries.filter(func(e): return e.include and e.matched > 0 and e.name != "")
	if chosen.is_empty():
		_status.text = "Nothing to import (check at least one compatible animation)."
		return
	var root := EditorInterface.get_edited_scene_root()
	var ur: EditorUndoRedoManager = plugin.get_undo_redo()

	# 1) The character's own AnimationPlayer
	var ap := _target_ap()
	if ap == null:
		ap = AnimationPlayer.new()
		ap.name = AP_NAME
		ur.create_action("Animations: create AnimationPlayer", UndoRedo.MERGE_DISABLE, _ch)
		ur.add_do_method(_ch, "add_child", ap, true)
		ur.add_do_method(self, "_own", ap, root)
		ur.add_do_reference(ap)
		ur.add_undo_method(_ch, "remove_child", ap)
		ur.commit_action()

	# 2) Library saved to a file (keeps the scene small)
	var scene_path := root.scene_file_path if root.scene_file_path != "" else "res://"
	var base_name := String(_ch.name).to_snake_case()
	var lib_path := scene_path.get_base_dir().path_join("%s_animations.res" % base_name)
	var legacy_path := scene_path.get_base_dir().path_join("%s_animacoes.res" % base_name)
	if ResourceLoader.exists(legacy_path):
		lib_path = legacy_path  # keep using the file created by older versions
	var lib_key := ""
	var lib: AnimationLibrary = null
	for key in ap.get_animation_library_list():
		var l := ap.get_animation_library(key)
		if l and l.resource_path == lib_path:
			lib = l
			lib_key = String(key)
	var is_new_lib := lib == null
	if is_new_lib:
		lib = load(lib_path) as AnimationLibrary if ResourceLoader.exists(lib_path) else AnimationLibrary.new()
		lib_key = "" if not ap.has_animation_library("") else "imported"
		var n := 2
		while ap.has_animation_library(lib_key):
			lib_key = "imported%d" % n
			n += 1

	var names := PackedStringArray()
	var used := {}
	for e in chosen:
		var a := (e.anim as Animation).duplicate(true) as Animation
		_apply_options(a, skel, str(e.name))
		a.loop_mode = Animation.LOOP_LINEAR if e.loop else Animation.LOOP_NONE
		var nm: String = e.name
		var k := 2
		while used.has(nm):  # repeated names in this import get _2, _3...
			nm = "%s_%d" % [e.name, k]
			k += 1
		used[nm] = true
		if lib.has_animation(nm):  # re-importing with the same name replaces it
			lib.remove_animation(nm)
		lib.add_animation(nm, a)
		names.append(nm if lib_key == "" else "%s/%s" % [lib_key, nm])

	var err := ResourceSaver.save(lib, lib_path)
	if err != OK:
		_status.text = "Error saving %s" % lib_path
		return
	lib.take_over_path(lib_path)
	EditorInterface.get_resource_filesystem().update_file(lib_path)

	# 3) Binds the library and AnimationPlayer to the character
	ur.create_action("Animations: bind %d animations" % names.size(), UndoRedo.MERGE_DISABLE, _ch)
	if is_new_lib:
		ur.add_do_method(ap, "add_animation_library", lib_key, lib)
		ur.add_undo_method(ap, "remove_animation_library", lib_key)
	if _ch.get("animation_player") != ap:
		ur.add_do_property(_ch, "animation_player", ap)
		ur.add_undo_property(_ch, "animation_player", _ch.get("animation_player"))
	ur.commit_action()

	hide()
	imported.emit(names, _auto_states.button_pressed)


func _own(n: Node, root: Node) -> void:
	Builder.own(n, root)


## "In place" and "rotations only" options.
func _apply_options(a: Animation, skel: Skeleton3D, anim_name: String = "") -> void:
	# root motion mode: 0 auto, 1 horizontal, 2 all axes, 3 keep
	var mode := _root_mode.selected
	var lock_all := mode == 2
	if mode == 0:
		var simple := anim_name.to_lower().replace(" ", "").replace("_", "")
		for h in ALL_AXES_HINTS:
			if simple.contains(h):
				lock_all = true
				break
	var hips_names := {}
	for i in skel.get_bone_count():
		if skel.get_bone_parent(i) == -1 or _norm(skel.get_bone_name(i)) in ["hips", "pelvis", "root"]:
			hips_names[skel.get_bone_name(i)] = true
	for i in range(a.get_track_count() - 1, -1, -1):
		var t := a.track_get_type(i)
		var bone := a.track_get_path(i).get_concatenated_subnames()
		var is_hips := hips_names.has(bone)
		if _rot_only.button_pressed:
			if t == Animation.TYPE_SCALE_3D or (t == Animation.TYPE_POSITION_3D and not is_hips):
				a.remove_track(i)
				continue
		if is_hips and t == Animation.TYPE_POSITION_3D and not _keep_hips_height.button_pressed:
			a.remove_track(i)
			continue
		if mode != 3 and is_hips and t == Animation.TYPE_POSITION_3D and a.track_get_key_count(i) > 0:
			var first: Vector3 = a.track_get_key_value(i, 0)
			for k in a.track_get_key_count(i):
				var v: Vector3 = a.track_get_key_value(i, k)
				a.track_set_key_value(i, k, Vector3(first.x, first.y if lock_all else v.y, first.z))


# --- UI util -----------------------------------------------------------------

func _btn(parent: Control, text: String, cb: Callable, tip: String) -> void:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	parent.add_child(b)


func _check(parent: Control, text: String, on: bool) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = on
	parent.add_child(c)
	return c

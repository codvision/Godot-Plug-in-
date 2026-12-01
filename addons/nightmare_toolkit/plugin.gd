@tool
extends EditorPlugin
## Nightmare Toolkit: registra autoloads, ações de input, configurações de
## projeto, o dock "Nightmare" e os gizmos de visão/câmera.

const AUTOLOADS := {
	"NTNoise": "res://addons/nightmare_toolkit/runtime/systems/noise_system.gd",
	"NTGame": "res://addons/nightmare_toolkit/runtime/systems/game_state.gd",
}

## ação -> lista de eventos: KEY_* (tecla), ["btn", JOY_BUTTON_*], ["axis", JOY_AXIS_*, valor]
const INPUT_ACTIONS := {
	"nt_move_left": [KEY_A, KEY_LEFT, ["axis", JOY_AXIS_LEFT_X, -1.0], ["btn", JOY_BUTTON_DPAD_LEFT]],
	"nt_move_right": [KEY_D, KEY_RIGHT, ["axis", JOY_AXIS_LEFT_X, 1.0], ["btn", JOY_BUTTON_DPAD_RIGHT]],
	"nt_move_forward": [KEY_W, KEY_UP, ["axis", JOY_AXIS_LEFT_Y, -1.0], ["btn", JOY_BUTTON_DPAD_UP]],
	"nt_move_back": [KEY_S, KEY_DOWN, ["axis", JOY_AXIS_LEFT_Y, 1.0], ["btn", JOY_BUTTON_DPAD_DOWN]],
	"nt_jump": [KEY_SPACE, ["btn", JOY_BUTTON_A]],
	"nt_run": [KEY_SHIFT, ["axis", JOY_AXIS_TRIGGER_RIGHT, 1.0]],
	"nt_crouch": [KEY_CTRL, KEY_C, ["btn", JOY_BUTTON_B]],
	"nt_interact": [KEY_E, ["axis", JOY_AXIS_TRIGGER_LEFT, 1.0], ["btn", JOY_BUTTON_RIGHT_SHOULDER]],
}

## nome -> [valor padrão, tipo, dica]
const SETTINGS := {
	"nightmare_toolkit/gameplay/reload_scene_on_death": [false, TYPE_BOOL, ""],
	"nightmare_toolkit/gameplay/death_delay": [1.2, TYPE_FLOAT, "0,5,0.05"],
	"nightmare_toolkit/gameplay/fade_time": [0.6, TYPE_FLOAT, "0,3,0.05"],
	"nightmare_toolkit/camera/shake_enabled": [true, TYPE_BOOL, ""],
	"nightmare_toolkit/debug/draw_noise": [false, TYPE_BOOL, ""],
	"nightmare_toolkit/debug/show_enemy_state": [false, TYPE_BOOL, ""],
}

var _dock: Control
var _gizmo: EditorNode3DGizmoPlugin
var _graph_panel: Control
var _inspector_plugin: EditorInspectorPlugin
var _char_window: Window
var _anim_window: Window
var _scene_tree: Tree
var _debugger_plugin: EditorDebuggerPlugin

const Builder := preload("res://addons/nightmare_toolkit/editor/nt_character_builder.gd")


func _enter_tree() -> void:
	_gizmo = preload("res://addons/nightmare_toolkit/editor/nt_gizmo_plugin.gd").new()
	add_node_3d_gizmo_plugin(_gizmo)
	_dock = preload("res://addons/nightmare_toolkit/editor/nt_dock.gd").new()
	_dock.set("plugin", self)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, _dock)
	_graph_panel = preload("res://addons/nightmare_toolkit/editor/nt_graph_editor.gd").new()
	_graph_panel.set("plugin", self)
	add_control_to_bottom_panel(_graph_panel, "Comportamento")
	_inspector_plugin = preload("res://addons/nightmare_toolkit/editor/nt_inspector_plugin.gd").new()
	_inspector_plugin.set("open_callback", open_character_editor)
	add_inspector_plugin(_inspector_plugin)
	_debugger_plugin = preload("res://addons/nightmare_toolkit/editor/nt_debugger_plugin.gd").new()
	_debugger_plugin.set("on_exec", _on_behavior_exec)
	add_debugger_plugin(_debugger_plugin)
	get_tree().node_added.connect(_on_node_added)
	set_process_input(true)
	_register_settings()
	install_input_actions(false)
	_repair_autoloads()


func _exit_tree() -> void:
	if _gizmo:
		remove_node_3d_gizmo_plugin(_gizmo)
		_gizmo = null
	if _dock:
		remove_control_from_docks(_dock)
		_dock.queue_free()
		_dock = null
	if _graph_panel:
		remove_control_from_bottom_panel(_graph_panel)
		_graph_panel.queue_free()
		_graph_panel = null
	if _inspector_plugin:
		remove_inspector_plugin(_inspector_plugin)
		_inspector_plugin = null
	if _debugger_plugin:
		remove_debugger_plugin(_debugger_plugin)
		_debugger_plugin = null
	if _char_window:
		_char_window.queue_free()
		_char_window = null
	if _anim_window:
		_anim_window.queue_free()
		_anim_window = null
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


func _on_behavior_exec(runner_path: String, id: String) -> void:
	preload("res://addons/nightmare_toolkit/editor/nt_graph_editor.gd").broadcast_flash(runner_path, id)


# --- Configurador de Personagem ----------------------------------------------

func open_animation_editor(ch: Object) -> void:
	if not ch is Node:
		return
	if _anim_window == null:
		_anim_window = preload("res://addons/nightmare_toolkit/editor/cs_animation_editor.gd").new()
		_anim_window.set("plugin", self)
		EditorInterface.get_base_control().add_child(_anim_window)
	_anim_window.call("open", ch)


func open_character_editor(ch: Object) -> void:
	if not ch is Node:
		return
	if _char_window == null:
		_char_window = preload("res://addons/nightmare_toolkit/editor/nt_character_editor.gd").new()
		_char_window.set("plugin", self)
		EditorInterface.get_base_control().add_child(_char_window)
	_char_window.call("open", ch)


## Clique duplo num CharacterSystem no painel Cena abre o Configurador.
func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.double_click or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var tree := _get_scene_tree()
	if tree == null or not tree.is_visible_in_tree():
		return
	if not tree.get_global_rect().has_point(tree.get_global_mouse_position()):
		return
	var item := tree.get_item_at_position(tree.get_local_mouse_position())
	if item == null:
		return
	var md: Variant = item.get_metadata(0)
	if not md is NodePath:
		return
	var n := get_tree().root.get_node_or_null(md)
	if n is CharacterSystem:
		get_viewport().set_input_as_handled()
		open_character_editor(n)


func _get_scene_tree() -> Tree:
	if _scene_tree and is_instance_valid(_scene_tree):
		return _scene_tree
	for ste in EditorInterface.get_base_control().find_children("*", "SceneTreeEditor", true, false):
		var p := ste.get_parent()
		while p and not p.is_class("SceneTreeDock"):
			p = p.get_parent()
		if p == null:
			continue
		for t in ste.find_children("*", "Tree", true, false):
			_scene_tree = t as Tree
			return _scene_tree
	return null


## Um CharacterSystem novo (sem filhos) se monta sozinho.
func _on_node_added(n: Node) -> void:
	if n is CharacterSystem and n.get_child_count() == 0 and not n.has_meta(Builder.META_BUILT):
		_build_new_character.call_deferred(n)


func _build_new_character(n: Node) -> void:
	if not is_instance_valid(n) or not n.is_inside_tree() or n.get_child_count() > 0:
		return
	var root := EditorInterface.get_edited_scene_root()
	if root == null or (n != root and not root.is_ancestor_of(n)):
		return
	var has_camera := root is CSCamera or not root.find_children("*", "Camera3D", true, false).filter(func(c): return c is CSCamera).is_empty()
	Builder.build_default(n, root, not has_camera)
	if EditorInterface.has_method("mark_scene_as_unsaved"):
		EditorInterface.call("mark_scene_as_unsaved")


# --- Abre o painel "Comportamento" ao selecionar um grafo ou executor --------

func _handles(object: Object) -> bool:
	return object is NTBehaviorRunner or object is NTBehaviorGraph


func _edit(object: Object) -> void:
	if _graph_panel == null or object == null:
		return
	if object is NTBehaviorRunner:
		_graph_panel.call("edit_runner", object)
	elif object is NTBehaviorGraph:
		_graph_panel.call("edit_graph", object)


func _make_visible(visible: bool) -> void:
	if visible and _graph_panel:
		make_bottom_panel_item_visible(_graph_panel)


func _enable_plugin() -> void:
	for n in AUTOLOADS:
		add_autoload_singleton(n, AUTOLOADS[n])
	install_input_actions(false)


func _disable_plugin() -> void:
	for n in AUTOLOADS:
		remove_autoload_singleton(n)


## Conserta autoloads quebrados (ex.: depois de apagar e colar a pasta do plugin,
## o Godot 4.4+ perde o UID antigo e não acha mais os arquivos).
func _repair_autoloads() -> void:
	var changed := false
	for n in AUTOLOADS:
		var key: String = "autoload/" + str(n)
		var wanted: String = "*" + str(AUTOLOADS[n])
		if not ProjectSettings.has_setting(key):
			continue  # plugin desativado de propósito: não mexe
		var current: String = str(ProjectSettings.get_setting(key))
		var path := current.trim_prefix("*")
		var ok := false
		if path.begins_with("uid://"):
			var id := ResourceUID.text_to_id(path)
			ok = id != ResourceUID.INVALID_ID and ResourceUID.has_id(id) and FileAccess.file_exists(ResourceUID.get_id_path(id))
		else:
			ok = FileAccess.file_exists(path)
		if not ok:
			ProjectSettings.set_setting(key, wanted)
			changed = true
			print("Nightmare Toolkit: autoload %s consertado (%s -> %s)." % [n, current, wanted])
	if changed:
		ProjectSettings.save()
		push_warning("Nightmare Toolkit: autoloads consertados. Reinicie o editor (Projeto → Recarregar Projeto Atual) para sumirem os erros.")


func install_input_actions(overwrite: bool) -> void:
	var changed := false
	for action in INPUT_ACTIONS:
		var key: String = "input/" + str(action)
		if ProjectSettings.has_setting(key) and not overwrite:
			continue
		var events: Array = []
		for entry in INPUT_ACTIONS[action]:
			events.append(_make_event(entry))
		ProjectSettings.set_setting(key, {"deadzone": 0.3, "events": events})
		changed = true
	if changed:
		ProjectSettings.save()


func _make_event(entry: Variant) -> InputEvent:
	if entry is Array and entry[0] == "axis":
		var m := InputEventJoypadMotion.new()
		m.axis = entry[1]
		m.axis_value = entry[2]
		return m
	if entry is Array and entry[0] == "btn":
		var b := InputEventJoypadButton.new()
		b.button_index = entry[1]
		return b
	var k := InputEventKey.new()
	k.physical_keycode = entry
	return k


func _register_settings() -> void:
	var changed := false
	for s in SETTINGS:
		var def: Array = SETTINGS[s]
		if not ProjectSettings.has_setting(s):
			ProjectSettings.set_setting(s, def[0])
			changed = true
		ProjectSettings.set_initial_value(s, def[0])
		var info := {"name": s, "type": def[1]}
		if def[2] != "":
			info["hint"] = PROPERTY_HINT_RANGE
			info["hint_string"] = def[2]
		ProjectSettings.add_property_info(info)
	if changed:
		ProjectSettings.save()

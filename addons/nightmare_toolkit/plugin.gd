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
	"nightmare_toolkit/debug/draw_noise": [false, TYPE_BOOL, ""],
	"nightmare_toolkit/debug/show_enemy_state": [false, TYPE_BOOL, ""],
}

var _dock: Control
var _gizmo: EditorNode3DGizmoPlugin
var _graph_panel: Control


func _enter_tree() -> void:
	_gizmo = preload("res://addons/nightmare_toolkit/editor/nt_gizmo_plugin.gd").new()
	add_node_3d_gizmo_plugin(_gizmo)
	_dock = preload("res://addons/nightmare_toolkit/editor/nt_dock.gd").new()
	_dock.set("plugin", self)
	add_control_to_dock(DOCK_SLOT_RIGHT_UL, _dock)
	_graph_panel = preload("res://addons/nightmare_toolkit/editor/nt_graph_editor.gd").new()
	_graph_panel.set("plugin", self)
	add_control_to_bottom_panel(_graph_panel, "Comportamento")
	_register_settings()
	install_input_actions(false)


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

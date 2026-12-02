@tool
class_name NTBehaviorLibrary
extends RefCounted
## Catalog of all Behavior Graph nodes (visual scripting).
##
## Node kinds:
##   event – starts an execution (white output pin) and may provide data.
##   exec  – white input and output pins: does something when executed.
##   pure  – no white pins (green): only computes values when someone asks.
##   note  – comment box.
##
## Each node:
##   "in":      DATA input pins [key, label, type, default, (options)]
##              (exec nodes get an implicit white input pin)
##   "exec_in": extra white input pins (default: a single "exec"), e.g. DoOnce/Reset
##   "out":     output pins [key, label, type] (type "exec" = white wire)
##   "fields":  fixed node settings that take no wires [key, label, type, default, (options)]
##
## Pin types (graph colors):
##   bool (red), byte (dark green), int (cyan), float (light green),
##   name (lilac), string (magenta), text (pink), vector3 (yellow),
##   rotator (purple), transform (orange), object (light blue), array, any (gray), exec (white).
## Extra field types: enum, action, anim, animstate, socket, var, text, resource:<Class>,
## args (parameter list editor of Custom Event), customevent (event picker of Call Custom Event).
## Dynamic pins: "custom_event" outputs and "call_event" inputs come from params["_args"]
## = [[name, type], ...] (see left_pins/right_pins).
##
## NOTE: keys (node types, pin keys) are stored in saved graphs and must not change.

const KIND_EVENT := "event"
const KIND_EXEC := "exec"
const KIND_PURE := "pure"
const KIND_NOTE := "note"
# legacy aliases
const KIND_FLOW := "exec"
const KIND_ACTION := "exec"

const KIND_COLORS := {
	"event": Color(0.62, 0.14, 0.14),
	"exec": Color(0.16, 0.34, 0.6),
	"pure": Color(0.2, 0.48, 0.24),
	"note": Color(0.55, 0.48, 0.15),
}

const TYPE_IDS := {
	"exec": 0, "bool": 1, "float": 2, "int": 3, "string": 4, "vector3": 5, "object": 6, "any": 7,
	"byte": 8, "name": 9, "text": 10, "rotator": 11, "transform": 12, "array": 13,
}
const TYPE_COLORS := {
	"exec": Color(0.95, 0.95, 0.95),
	"bool": Color(0.86, 0.12, 0.12),
	"byte": Color(0.02, 0.42, 0.24),
	"int": Color(0.12, 0.88, 0.75),
	"float": Color(0.6, 0.95, 0.35),
	"name": Color(0.78, 0.62, 1.0),
	"string": Color(0.98, 0.12, 0.82),
	"text": Color(1.0, 0.55, 0.72),
	"vector3": Color(0.99, 0.79, 0.14),
	"rotator": Color(0.58, 0.32, 0.95),
	"transform": Color(1.0, 0.52, 0.1),
	"object": Color(0.3, 0.72, 1.0),
	"array": Color(0.85, 0.85, 0.55),
	"any": Color(0.72, 0.72, 0.72),
}
const TYPE_LABELS := {
	"bool": "Boolean (true/false)",
	"byte": "Byte (integer 0-255)",
	"int": "Integer (whole number)",
	"float": "Float (decimal number)",
	"name": "Name (identifier: bone, tag)",
	"string": "String (plain text)",
	"text": "Text (UI text, translatable)",
	"vector3": "Vector (X, Y, Z)",
	"rotator": "Rotator (Pitch, Yaw, Roll in degrees)",
	"transform": "Transform (location + rotation + scale)",
	"object": "Object Reference (a node)",
	"array": "Array (list of values)",
}
const VAR_TYPES := ["bool", "byte", "int", "float", "name", "string", "text", "vector3", "rotator", "transform", "object", "array"]
const NUMERIC_TYPES := ["byte", "int", "float"]
const TEXT_TYPES := ["name", "string", "text"]

## Conditions of the legacy "Quick Condition" node. Old Portuguese values are
## mapped so graphs saved with older versions keep working.
const CONDITIONS := [
	"is on floor", "is crouching", "is hidden", "is running",
	"state is", "animation state is", "flag is on", "variable", "chance %",
]
const LEGACY_CONDITIONS := {
	"está no chão": "is on floor", "está agachado": "is crouching", "está escondido": "is hidden",
	"está correndo": "is running", "estado é": "state is", "animação atual é": "animation state is",
	"flag ligada": "flag is on", "variável": "variable",
}
const OPERATORS := ["==", "!=", ">", "<", ">=", "<="]
const STATES := ["any", "IDLE", "WALK", "RUN", "CROUCH", "AIR", "HANG", "CLIMB", "DEAD"]

const THEN := ["then", "", "exec"]

const NODES := {
	# ============================== EVENTS ==============================
	"on_start": {"title": "Event BeginPlay", "cat": "Events", "kind": "event", "out": [THEN]},
	"on_update": {"title": "Event Tick", "cat": "Events", "kind": "event",
		"out": [THEN, ["delta", "Delta Seconds", "float"]]},
	"on_timer": {"title": "Event Every X Seconds", "cat": "Events", "kind": "event", "out": [THEN],
		"fields": [["intervalo", "Interval (s)", "float", 1.0]]},
	"on_action_pressed": {"title": "Input Action Pressed", "cat": "Events", "kind": "event", "out": [THEN],
		"fields": [["acao", "Action", "action", "nt_interact"]]},
	"on_action_released": {"title": "Input Action Released", "cat": "Events", "kind": "event", "out": [THEN],
		"fields": [["acao", "Action", "action", "nt_interact"]]},
	"on_jump": {"title": "On Jumped", "cat": "Events", "kind": "event", "out": [THEN]},
	"on_landed": {"title": "On Landed", "cat": "Events", "kind": "event",
		"out": [THEN, ["velocidade_queda", "Fall Speed", "float"]],
		"fields": [["queda_min", "Min Fall Speed", "float", 0.0]]},
	"on_footstep": {"title": "On Footstep", "cat": "Events", "kind": "event",
		"out": [THEN, ["correndo", "Is Running", "bool"]]},
	"on_state": {"title": "On State Changed", "cat": "Events", "kind": "event",
		"out": [THEN, ["novo_estado", "New State", "string"]],
		"fields": [["estado", "Only State", "enum", "any", STATES]]},
	"on_hidden": {"title": "On Hidden", "cat": "Events", "kind": "event", "out": [THEN]},
	"on_unhidden": {"title": "On Unhidden", "cat": "Events", "kind": "event", "out": [THEN]},
	"on_death": {"title": "On Death", "cat": "Events", "kind": "event", "out": [THEN]},
	"on_respawn": {"title": "On Respawn", "cat": "Events", "kind": "event", "out": [THEN]},
	"on_custom": {"title": "Custom Event", "cat": "Events", "kind": "event",
		"out": [THEN, ["valor", "Value", "any"]],
		"fields": [["nome", "Event Name", "string", "my_event"]]},
	"custom_event": {"title": "Custom Event", "cat": "Events", "kind": "event", "out": [THEN],
		"fields": [["nome", "Event Name", "string", "my_event"], ["_args", "Parameters", "args", []]]},
	"call_event": {"title": "Call Custom Event", "cat": "Events", "kind": "exec", "out": [THEN],
		"in": [["alvo", "Target (empty = this graph)", "object", null]],
		"fields": [["evento", "Event", "customevent", ""], ["global", "Call on all graphs", "bool", false], ["_args", "", "hidden", []]]},
	"set_timer": {"title": "Set Timer by Event", "cat": "Events", "kind": "exec",
		"in": [["evento", "Custom Event Name", "string", "my_event"], ["tempo", "Time (s)", "float", 1.0], ["loop", "Looping", "bool", false]],
		"out": [THEN]},
	"clear_timer": {"title": "Clear Timer", "cat": "Events", "kind": "exec",
		"in": [["evento", "Custom Event Name", "string", "my_event"]], "out": [THEN]},
	"on_body_entered": {"title": "On Body Entered (Overlap)", "cat": "Events", "kind": "event",
		"out": [THEN, ["other", "Other Body", "object"]]},
	"on_body_exited": {"title": "On Body Exited (Overlap)", "cat": "Events", "kind": "event",
		"out": [THEN, ["other", "Other Body", "object"]]},
	"emit_event": {"title": "Send Event (by name)", "cat": "Events", "kind": "exec",
		"in": [["nome", "Event Name", "string", "my_event"], ["valor", "Value (optional)", "any", ""],
			["global", "To All Graphs", "bool", false]], "out": [THEN]},

	# ============================== FLOW CONTROL ==============================
	"if": {"title": "Branch", "cat": "Flow Control", "kind": "exec",
		"in": [["condicao", "Condition", "bool", false]],
		"out": [["true", "True", "exec"], ["false", "False", "exec"]]},
	"sequence": {"title": "Sequence", "cat": "Flow Control", "kind": "exec",
		"out": [["s0", "Then 0", "exec"], ["s1", "Then 1", "exec"], ["s2", "Then 2", "exec"], ["s3", "Then 3", "exec"]]},
	"flip_flop": {"title": "FlipFlop", "cat": "Flow Control", "kind": "exec",
		"out": [["a", "A", "exec"], ["b", "B", "exec"], ["e_a", "Is A", "bool"]]},
	"for_loop": {"title": "ForLoop", "cat": "Flow Control", "kind": "exec",
		"in": [["primeiro", "First Index", "int", 0], ["ultimo", "Last Index", "int", 3]],
		"out": [["body", "Loop Body", "exec"], ["indice", "Index", "int"], ["done", "Completed", "exec"]]},
	"for_each": {"title": "ForEachLoop", "cat": "Flow Control", "kind": "exec",
		"in": [["lista", "Array", "array", []]],
		"out": [["body", "Loop Body", "exec"], ["elemento", "Array Element", "any"], ["indice", "Array Index", "int"], ["done", "Completed", "exec"]]},
	"while_loop": {"title": "WhileLoop", "cat": "Flow Control", "kind": "exec",
		"in": [["condicao", "Condition", "bool", false]],
		"out": [["body", "Loop Body", "exec"], ["done", "Completed", "exec"]]},
	"wait": {"title": "Delay", "cat": "Flow Control", "kind": "exec",
		"in": [["segundos", "Duration (s)", "float", 1.0]], "out": [["then", "Completed", "exec"]]},
	"do_once": {"title": "DoOnce", "cat": "Flow Control", "kind": "exec",
		"exec_in": [["exec", "", "exec", null], ["reset", "Reset", "exec", null]],
		"fields": [["comeca_fechado", "Start Closed", "bool", false]],
		"out": [["then", "Completed", "exec"]]},
	"gate": {"title": "Gate", "cat": "Flow Control", "kind": "exec",
		"exec_in": [["enter", "Enter", "exec", null], ["open", "Open", "exec", null], ["close", "Close", "exec", null], ["toggle", "Toggle", "exec", null]],
		"fields": [["comeca_aberto", "Start Open", "bool", false]],
		"out": [["exit", "Exit", "exec"]]},
	"switch_int": {"title": "Switch on Int", "cat": "Flow Control", "kind": "exec",
		"in": [["valor", "Selection", "int", 0]],
		"out": [["c0", "0", "exec"], ["c1", "1", "exec"], ["c2", "2", "exec"], ["c3", "3", "exec"], ["c4", "4", "exec"], ["default", "Default", "exec"]]},
	"switch_string": {"title": "Switch on String", "cat": "Flow Control", "kind": "exec",
		"in": [["valor", "Selection", "string", ""]],
		"fields": [["caso0", "Case 1", "string", "a"], ["caso1", "Case 2", "string", "b"], ["caso2", "Case 3", "string", "c"], ["caso3", "Case 4", "string", "d"]],
		"out": [["c0", "Case 1", "exec"], ["c1", "Case 2", "exec"], ["c2", "Case 3", "exec"], ["c3", "Case 4", "exec"], ["default", "Default", "exec"]]},
	"switch_state": {"title": "Switch on Character State", "cat": "Flow Control", "kind": "exec",
		"out": [["IDLE", "Idle", "exec"], ["WALK", "Walk", "exec"], ["RUN", "Run", "exec"], ["CROUCH", "Crouch", "exec"],
			["AIR", "In Air", "exec"], ["HANG", "Hang", "exec"], ["CLIMB", "Climb", "exec"], ["DEAD", "Dead", "exec"]]},
	"is_valid_branch": {"title": "Is Valid (Branch)", "cat": "Flow Control", "kind": "exec",
		"in": [["alvo", "Object", "object", null]],
		"out": [["valid", "Is Valid", "exec"], ["invalid", "Is Not Valid", "exec"]]},
	"random": {"title": "Random Branch", "cat": "Flow Control", "kind": "exec",
		"in": [["chance_a", "Chance of A (%)", "float", 50.0]],
		"out": [["a", "A", "exec"], ["b", "B", "exec"]]},
	"branch": {"title": "Quick Condition", "cat": "Flow Control", "kind": "exec",
		"fields": [
			["condicao", "Condition", "enum", "is on floor", CONDITIONS],
			["nome", "Flag / Variable", "string", ""],
			["operador", "Operator", "enum", "==", OPERATORS],
			["valor", "Value", "string", ""],
		],
		"out": [["true", "True", "exec"], ["false", "False", "exec"]]},

	# ============================== VARIABLES ==============================
	"get_var": {"title": "Get", "cat": "Variables", "kind": "pure",
		"fields": [["nome", "Variable", "var", ""]], "out": [["valor", "Value", "any"]]},
	"set_var": {"title": "Set", "cat": "Variables", "kind": "exec",
		"fields": [["nome", "Variable", "var", ""]], "in": [["valor", "Value", "any", ""]],
		"out": [THEN, ["valor", "New Value", "any"]]},
	"add_var": {"title": "Increment Variable", "cat": "Variables", "kind": "exec",
		"fields": [["nome", "Variable", "var", ""]], "in": [["quantia", "Amount", "float", 1.0]],
		"out": [THEN, ["valor", "New Value", "float"]]},
	"get_flag": {"title": "Get Global Flag", "cat": "Variables", "kind": "pure",
		"in": [["nome", "Flag", "string", "my_flag"]], "out": [["valor", "Is On", "bool"]]},
	"set_flag": {"title": "Set Global Flag", "cat": "Variables", "kind": "exec",
		"in": [["nome", "Flag", "string", "my_flag"], ["valor", "On", "bool", true]], "out": [THEN]},

	# ============================== MATH ==============================
	"add": {"title": "+ Add", "cat": "Math", "kind": "pure",
		"in": [["a", "A", "float", 0.0], ["b", "B", "float", 0.0]], "out": [["r", "", "float"]]},
	"sub": {"title": "- Subtract", "cat": "Math", "kind": "pure",
		"in": [["a", "A", "float", 0.0], ["b", "B", "float", 0.0]], "out": [["r", "", "float"]]},
	"mul": {"title": "x Multiply", "cat": "Math", "kind": "pure",
		"in": [["a", "A", "float", 1.0], ["b", "B", "float", 1.0]], "out": [["r", "", "float"]]},
	"div": {"title": "/ Divide", "cat": "Math", "kind": "pure",
		"in": [["a", "A", "float", 1.0], ["b", "B", "float", 1.0]], "out": [["r", "", "float"]]},
	"mod": {"title": "% Modulo", "cat": "Math", "kind": "pure",
		"in": [["a", "A", "float", 0.0], ["b", "B", "float", 1.0]], "out": [["r", "", "float"]]},
	"min": {"title": "Min", "cat": "Math", "kind": "pure",
		"in": [["a", "A", "float", 0.0], ["b", "B", "float", 0.0]], "out": [["r", "", "float"]]},
	"max": {"title": "Max", "cat": "Math", "kind": "pure",
		"in": [["a", "A", "float", 0.0], ["b", "B", "float", 0.0]], "out": [["r", "", "float"]]},
	"abs": {"title": "Absolute", "cat": "Math", "kind": "pure",
		"in": [["a", "Value", "float", 0.0]], "out": [["r", "", "float"]]},
	"round": {"title": "Round", "cat": "Math", "kind": "pure",
		"in": [["a", "Value", "float", 0.0]], "out": [["r", "", "int"]]},
	"clamp": {"title": "Clamp", "cat": "Math", "kind": "pure",
		"in": [["valor", "Value", "float", 0.0], ["min", "Min", "float", 0.0], ["max", "Max", "float", 1.0]],
		"out": [["r", "", "float"]]},
	"lerp": {"title": "Lerp", "cat": "Math", "kind": "pure",
		"in": [["a", "A", "float", 0.0], ["b", "B", "float", 1.0], ["t", "Alpha", "float", 0.5]], "out": [["r", "", "float"]]},
	"random_float": {"title": "Random Float in Range", "cat": "Math", "kind": "pure",
		"in": [["min", "Min", "float", 0.0], ["max", "Max", "float", 1.0]], "out": [["r", "", "float"]]},
	"random_int": {"title": "Random Integer in Range", "cat": "Math", "kind": "pure",
		"in": [["min", "Min", "int", 0], ["max", "Max", "int", 10]], "out": [["r", "", "int"]]},
	"sin": {"title": "Sin (degrees)", "cat": "Math", "kind": "pure", "in": [["a", "Degrees", "float", 0.0]], "out": [["r", "", "float"]]},
	"cos": {"title": "Cos (degrees)", "cat": "Math", "kind": "pure", "in": [["a", "Degrees", "float", 0.0]], "out": [["r", "", "float"]]},
	"pow": {"title": "Power", "cat": "Math", "kind": "pure",
		"in": [["a", "Base", "float", 2.0], ["b", "Exponent", "float", 2.0]], "out": [["r", "", "float"]]},
	"sqrt": {"title": "Square Root", "cat": "Math", "kind": "pure", "in": [["a", "Value", "float", 4.0]], "out": [["r", "", "float"]]},
	"floor": {"title": "Floor", "cat": "Math", "kind": "pure", "in": [["a", "Value", "float", 0.0]], "out": [["r", "", "int"]]},
	"ceil": {"title": "Ceil", "cat": "Math", "kind": "pure", "in": [["a", "Value", "float", 0.0]], "out": [["r", "", "int"]]},
	"sign": {"title": "Sign", "cat": "Math", "kind": "pure", "in": [["a", "Value", "float", 0.0]], "out": [["r", "", "float"]]},
	"map_range": {"title": "Map Range Clamped", "cat": "Math", "kind": "pure",
		"in": [["valor", "Value", "float", 0.5], ["in_min", "In Range A", "float", 0.0], ["in_max", "In Range B", "float", 1.0],
			["out_min", "Out Range A", "float", 0.0], ["out_max", "Out Range B", "float", 100.0]], "out": [["r", "", "float"]]},
	"to_float": {"title": "To Float", "cat": "Math", "kind": "pure",
		"in": [["valor", "Value", "any", 0]], "out": [["r", "", "float"]]},
	"to_int": {"title": "To Integer", "cat": "Math", "kind": "pure",
		"in": [["valor", "Value", "any", 0]], "out": [["r", "", "int"]]},

	# ============================== LOGIC ==============================
	"eq": {"title": "== Equal", "cat": "Logic", "kind": "pure",
		"in": [["a", "A", "any", 0], ["b", "B", "any", 0]], "out": [["r", "", "bool"]]},
	"neq": {"title": "!= Not Equal", "cat": "Logic", "kind": "pure",
		"in": [["a", "A", "any", 0], ["b", "B", "any", 0]], "out": [["r", "", "bool"]]},
	"gt": {"title": "> Greater", "cat": "Logic", "kind": "pure",
		"in": [["a", "A", "float", 0.0], ["b", "B", "float", 0.0]], "out": [["r", "", "bool"]]},
	"lt": {"title": "< Less", "cat": "Logic", "kind": "pure",
		"in": [["a", "A", "float", 0.0], ["b", "B", "float", 0.0]], "out": [["r", "", "bool"]]},
	"gte": {"title": ">= Greater or Equal", "cat": "Logic", "kind": "pure",
		"in": [["a", "A", "float", 0.0], ["b", "B", "float", 0.0]], "out": [["r", "", "bool"]]},
	"lte": {"title": "<= Less or Equal", "cat": "Logic", "kind": "pure",
		"in": [["a", "A", "float", 0.0], ["b", "B", "float", 0.0]], "out": [["r", "", "bool"]]},
	"in_range": {"title": "In Range", "cat": "Logic", "kind": "pure",
		"in": [["valor", "Value", "float", 0.0], ["min", "Min", "float", 0.0], ["max", "Max", "float", 1.0]], "out": [["r", "", "bool"]]},
	"nearly_equal": {"title": "Nearly Equal", "cat": "Logic", "kind": "pure",
		"in": [["a", "A", "float", 0.0], ["b", "B", "float", 0.0], ["tol", "Tolerance", "float", 0.0001]], "out": [["r", "", "bool"]]},
	"and": {"title": "AND", "cat": "Logic", "kind": "pure",
		"in": [["a", "A", "bool", false], ["b", "B", "bool", false]], "out": [["r", "", "bool"]]},
	"or": {"title": "OR", "cat": "Logic", "kind": "pure",
		"in": [["a", "A", "bool", false], ["b", "B", "bool", false]], "out": [["r", "", "bool"]]},
	"xor": {"title": "XOR", "cat": "Logic", "kind": "pure",
		"in": [["a", "A", "bool", false], ["b", "B", "bool", false]], "out": [["r", "", "bool"]]},
	"not": {"title": "NOT", "cat": "Logic", "kind": "pure",
		"in": [["a", "", "bool", false]], "out": [["r", "", "bool"]]},
	"select": {"title": "Select", "cat": "Logic", "kind": "pure",
		"in": [["condicao", "Pick A", "bool", true], ["a", "A", "any", 0], ["b", "B", "any", 0]],
		"out": [["r", "", "any"]]},

	# ============================== VECTORS / ROTATORS / TRANSFORMS ==============================
	"make_vec": {"title": "Make Vector", "cat": "Vectors", "kind": "pure",
		"in": [["x", "X", "float", 0.0], ["y", "Y", "float", 0.0], ["z", "Z", "float", 0.0]], "out": [["r", "", "vector3"]]},
	"break_vec": {"title": "Break Vector", "cat": "Vectors", "kind": "pure",
		"in": [["v", "Vector", "vector3", Vector3.ZERO]],
		"out": [["x", "X", "float"], ["y", "Y", "float"], ["z", "Z", "float"]]},
	"vec_add": {"title": "Vector + Vector", "cat": "Vectors", "kind": "pure",
		"in": [["a", "A", "vector3", Vector3.ZERO], ["b", "B", "vector3", Vector3.ZERO]], "out": [["r", "", "vector3"]]},
	"vec_sub": {"title": "Vector - Vector", "cat": "Vectors", "kind": "pure",
		"in": [["a", "A", "vector3", Vector3.ZERO], ["b", "B", "vector3", Vector3.ZERO]], "out": [["r", "", "vector3"]]},
	"vec_scale": {"title": "Vector * Float", "cat": "Vectors", "kind": "pure",
		"in": [["v", "Vector", "vector3", Vector3.ONE], ["s", "Float", "float", 1.0]], "out": [["r", "", "vector3"]]},
	"vec_length": {"title": "Vector Length", "cat": "Vectors", "kind": "pure",
		"in": [["v", "Vector", "vector3", Vector3.ZERO]], "out": [["r", "", "float"]]},
	"vec_distance": {"title": "Distance", "cat": "Vectors", "kind": "pure",
		"in": [["a", "A", "vector3", Vector3.ZERO], ["b", "B", "vector3", Vector3.ZERO]], "out": [["r", "", "float"]]},
	"vec_normalize": {"title": "Normalize", "cat": "Vectors", "kind": "pure",
		"in": [["v", "Vector", "vector3", Vector3.FORWARD]], "out": [["r", "", "vector3"]]},
	"vec_lerp": {"title": "Vector Lerp", "cat": "Vectors", "kind": "pure",
		"in": [["a", "A", "vector3", Vector3.ZERO], ["b", "B", "vector3", Vector3.ONE], ["t", "Alpha", "float", 0.5]], "out": [["r", "", "vector3"]]},
	"vec_dot": {"title": "Dot Product", "cat": "Vectors", "kind": "pure",
		"in": [["a", "A", "vector3", Vector3.FORWARD], ["b", "B", "vector3", Vector3.FORWARD]], "out": [["r", "", "float"]]},
	"make_rot": {"title": "Make Rotator", "cat": "Vectors", "kind": "pure",
		"in": [["pitch", "Pitch (X)", "float", 0.0], ["yaw", "Yaw (Y)", "float", 0.0], ["roll", "Roll (Z)", "float", 0.0]],
		"out": [["r", "", "rotator"]]},
	"break_rot": {"title": "Break Rotator", "cat": "Vectors", "kind": "pure",
		"in": [["r", "Rotator", "rotator", Vector3.ZERO]],
		"out": [["pitch", "Pitch (X)", "float"], ["yaw", "Yaw (Y)", "float"], ["roll", "Roll (Z)", "float"]]},
	"rot_to_dir": {"title": "Get Forward Vector", "cat": "Vectors", "kind": "pure",
		"in": [["r", "Rotator", "rotator", Vector3.ZERO]], "out": [["v", "Forward", "vector3"]]},
	"make_transform": {"title": "Make Transform", "cat": "Vectors", "kind": "pure",
		"in": [["posicao", "Location", "vector3", Vector3.ZERO], ["rotacao", "Rotation", "rotator", Vector3.ZERO],
			["escala", "Scale", "vector3", Vector3.ONE]], "out": [["t", "", "transform"]]},
	"break_transform": {"title": "Break Transform", "cat": "Vectors", "kind": "pure",
		"in": [["t", "Transform", "transform", Transform3D.IDENTITY]],
		"out": [["posicao", "Location", "vector3"], ["rotacao", "Rotation", "rotator"], ["escala", "Scale", "vector3"]]},

	# ============================== ARRAYS ==============================
	"make_array": {"title": "Make Array", "cat": "Arrays", "kind": "pure",
		"in": [["a", "[0]", "any", ""], ["b", "[1]", "any", ""], ["c", "[2]", "any", ""], ["d", "[3]", "any", ""]],
		"fields": [["quantos", "Item Count", "int", 4]],
		"out": [["r", "", "array"]]},
	"array_length": {"title": "Array Length", "cat": "Arrays", "kind": "pure",
		"in": [["lista", "Array", "array", []]], "out": [["r", "", "int"]]},
	"array_get": {"title": "Array Get", "cat": "Arrays", "kind": "pure",
		"in": [["lista", "Array", "array", []], ["indice", "Index", "int", 0]], "out": [["r", "Item", "any"]]},
	"array_contains": {"title": "Array Contains", "cat": "Arrays", "kind": "pure",
		"in": [["lista", "Array", "array", []], ["item", "Item", "any", ""]], "out": [["r", "", "bool"]]},
	"array_add": {"title": "Array Add", "cat": "Arrays", "kind": "exec",
		"fields": [["nome", "Array Variable", "var", ""]], "in": [["item", "Item", "any", ""]],
		"out": [THEN, ["tamanho", "New Length", "int"]]},
	"array_remove": {"title": "Array Remove", "cat": "Arrays", "kind": "exec",
		"fields": [["nome", "Array Variable", "var", ""]], "in": [["item", "Item", "any", ""]], "out": [THEN]},
	"array_clear": {"title": "Array Clear", "cat": "Arrays", "kind": "exec",
		"fields": [["nome", "Array Variable", "var", ""]], "out": [THEN]},

	# ============================== TEXT ==============================
	"append": {"title": "Append", "cat": "Text", "kind": "pure",
		"in": [["a", "A", "string", ""], ["b", "B", "string", ""]], "out": [["r", "", "string"]]},
	"str_contains": {"title": "String Contains", "cat": "Text", "kind": "pure",
		"in": [["a", "Text", "string", ""], ["b", "Substring", "string", ""]], "out": [["r", "", "bool"]]},
	"str_length": {"title": "String Length", "cat": "Text", "kind": "pure",
		"in": [["a", "Text", "string", ""]], "out": [["r", "", "int"]]},
	"to_string": {"title": "To String", "cat": "Text", "kind": "pure",
		"in": [["valor", "Value", "any", ""]], "out": [["r", "", "string"]]},
	"to_name": {"title": "To Name", "cat": "Text", "kind": "pure",
		"in": [["valor", "Value", "string", ""]], "out": [["r", "", "name"]]},
	"to_text": {"title": "To Text (translatable)", "cat": "Text", "kind": "pure",
		"in": [["valor", "Value", "string", ""]], "out": [["r", "", "text"]]},
	"format_text": {"title": "Format Text", "cat": "Text", "kind": "pure",
		"in": [["formato", "Format ({0}, {1})", "text", "Health: {0}"], ["a", "{0}", "any", ""], ["b", "{1}", "any", ""]],
		"out": [["r", "", "text"]]},

	# ============================== CHARACTER (getters) ==============================
	"self": {"title": "Self (Character)", "cat": "Character", "kind": "pure", "out": [["r", "Character", "object"]]},
	"get_velocity": {"title": "Get Velocity", "cat": "Character", "kind": "pure", "out": [["r", "Velocity", "vector3"]]},
	"get_speed": {"title": "Get Speed", "cat": "Character", "kind": "pure", "out": [["r", "Speed (m/s)", "float"]]},
	"get_position": {"title": "Get Location", "cat": "Character", "kind": "pure", "out": [["r", "Location", "vector3"]]},
	"get_rotation": {"title": "Get Rotation", "cat": "Character", "kind": "pure", "out": [["r", "Rotation", "rotator"]]},
	"get_transform": {"title": "Get Transform", "cat": "Character", "kind": "pure", "out": [["r", "Transform", "transform"]]},
	"is_on_floor": {"title": "Is On Floor", "cat": "Character", "kind": "pure", "out": [["r", "", "bool"]]},
	"is_falling": {"title": "Is Falling", "cat": "Character", "kind": "pure", "out": [["r", "", "bool"]]},
	"is_crouching": {"title": "Is Crouching", "cat": "Character", "kind": "pure", "out": [["r", "", "bool"]]},
	"is_hidden": {"title": "Is Hidden", "cat": "Character", "kind": "pure", "out": [["r", "", "bool"]]},
	"get_state": {"title": "Get Character State", "cat": "Character", "kind": "pure", "out": [["r", "State", "string"]]},
	"get_player": {"title": "Get Player Character", "cat": "Character", "kind": "pure", "out": [["r", "Player", "object"]]},
	"get_input_axis": {"title": "Get Input Axis", "cat": "Character", "kind": "pure",
		"fields": [["negativo", "Negative Action", "action", "nt_move_left"], ["positivo", "Positive Action", "action", "nt_move_right"]],
		"out": [["r", "Axis Value (-1..1)", "float"]]},
	"is_action_pressed": {"title": "Is Input Action Pressed", "cat": "Character", "kind": "pure",
		"fields": [["acao", "Action", "action", "nt_run"]], "out": [["r", "", "bool"]]},

	# ============================== CHARACTER (actions) ==============================
	"jump": {"title": "Launch Jump (Force)", "cat": "Movement", "kind": "exec",
		"in": [["forca", "Force", "float", 4.6]], "out": [THEN]},
	"set_speed": {"title": "Set Speeds", "cat": "Movement", "kind": "exec",
		"in": [["andar", "Walk (-1 = keep)", "float", -1.0], ["correr", "Run (-1 = keep)", "float", -1.0],
			["agachado", "Crouch (-1 = keep)", "float", -1.0]], "out": [THEN]},
	"set_position": {"title": "Set Location (Teleport)", "cat": "Character", "kind": "exec",
		"in": [["posicao", "Location", "vector3", Vector3.ZERO]], "out": [THEN]},
	"set_transform": {"title": "Set Transform", "cat": "Character", "kind": "exec",
		"in": [["t", "Transform", "transform", Transform3D.IDENTITY]], "out": [THEN]},
	"set_hidden": {"title": "Set Hidden", "cat": "Character", "kind": "exec",
		"in": [["escondido", "Hidden", "bool", true]], "out": [THEN]},
	"input_enable": {"title": "Set Input Enabled", "cat": "Character", "kind": "exec",
		"in": [["ligado", "Enabled", "bool", true]], "out": [THEN]},
	"set_respawn": {"title": "Set Respawn Point", "cat": "Character", "kind": "exec",
		"in": [["salvar_jogo", "Also Save Game (slot, -1 = no)", "int", -1]], "out": [THEN]},
	"kill": {"title": "Kill Character", "cat": "Character", "kind": "exec",
		"in": [["motivo", "Reason", "string", "graph"]], "out": [THEN]},

	# ============================== MOVEMENT ==============================
	"on_move_input": {"title": "Input Axis Move", "cat": "Movement", "kind": "event",
		"out": [THEN, ["axis_x", "Axis X (right +)", "float"], ["axis_y", "Axis Y (forward +)", "float"],
			["direction", "World Direction", "vector3"]]},
	"add_movement_input": {"title": "Add Movement Input", "cat": "Movement", "kind": "exec",
		"in": [["direction", "World Direction", "vector3", Vector3.RIGHT], ["scale", "Scale Value", "float", 1.0]], "out": [THEN]},
	"add_movement_axis": {"title": "Add Movement Input (Axes)", "cat": "Movement", "kind": "exec",
		"in": [["axis_x", "Axis X (right +)", "float", 0.0], ["axis_y", "Axis Y (forward +)", "float", 0.0]], "out": [THEN]},
	"request_jump": {"title": "Jump", "cat": "Movement", "kind": "exec", "out": [THEN]},
	"set_running": {"title": "Set Running", "cat": "Movement", "kind": "exec",
		"in": [["running", "Running", "bool", true]], "out": [THEN]},
	"set_crouching": {"title": "Set Crouching", "cat": "Movement", "kind": "exec",
		"in": [["crouching", "Crouching", "bool", true]], "out": [THEN]},
	"launch_character": {"title": "Launch Character", "cat": "Movement", "kind": "exec",
		"in": [["velocity", "Launch Velocity", "vector3", Vector3(0, 6, 0)], ["override_xy", "XY Override", "bool", false],
			["override_z", "Z Override (up)", "bool", true]], "out": [THEN]},
	"set_velocity": {"title": "Set Velocity", "cat": "Movement", "kind": "exec",
		"in": [["velocity", "Velocity", "vector3", Vector3.ZERO]], "out": [THEN]},
	"stop_movement": {"title": "Stop Movement Immediately", "cat": "Movement", "kind": "exec", "out": [THEN]},
	"face_direction": {"title": "Face Direction", "cat": "Movement", "kind": "exec",
		"in": [["direction", "Direction", "vector3", Vector3.RIGHT], ["instant", "Instant", "bool", false]], "out": [THEN]},
	"set_builtin_input": {"title": "Set Built-in Input Enabled", "cat": "Movement", "kind": "exec",
		"in": [["enabled", "Enabled", "bool", true]], "out": [THEN]},
	"set_gravity": {"title": "Set Gravity Scale", "cat": "Movement", "kind": "exec",
		"in": [["up", "Going Up", "float", 1.0], ["down", "Falling", "float", 1.6]], "out": [THEN]},
	"get_move_input": {"title": "Get Movement Input", "cat": "Movement", "kind": "pure",
		"out": [["axis_x", "Axis X (right +)", "float"], ["axis_y", "Axis Y (forward +)", "float"], ["direction", "World Direction", "vector3"]]},
	"is_moving": {"title": "Is Moving", "cat": "Movement", "kind": "pure", "out": [["r", "", "bool"]]},
	"is_running": {"title": "Is Running", "cat": "Movement", "kind": "pure", "out": [["r", "", "bool"]]},
	"on_ledge_grab": {"title": "On Ledge Grabbed", "cat": "Movement", "kind": "event",
		"out": [THEN, ["ledge_point", "Ledge Point", "vector3"], ["climbable", "Climbable", "object"]]},
	"on_climbed_up": {"title": "On Climbed Up", "cat": "Movement", "kind": "event", "out": [THEN]},
	"on_ledge_release": {"title": "On Ledge Released", "cat": "Movement", "kind": "event", "out": [THEN]},
	"climb_up": {"title": "Climb Up", "cat": "Movement", "kind": "exec", "out": [THEN]},
	"drop_ledge": {"title": "Drop From Ledge", "cat": "Movement", "kind": "exec", "out": [THEN]},
	"try_grab_ledge": {"title": "Try Grab Ledge", "cat": "Movement", "kind": "exec", "out": [THEN]},
	"is_hanging": {"title": "Is Hanging", "cat": "Movement", "kind": "pure", "out": [["r", "", "bool"]]},
	"get_ledge_point": {"title": "Get Ledge Point", "cat": "Movement", "kind": "pure", "out": [["r", "Ledge Point", "vector3"]]},
	"is_pushing": {"title": "Is Pushing", "cat": "Movement", "kind": "pure", "out": [["r", "", "bool"]]},
	"is_pulling": {"title": "Is Pulling", "cat": "Movement", "kind": "pure", "out": [["r", "", "bool"]]},
	"get_grabbed_object": {"title": "Get Grabbed Object", "cat": "Movement", "kind": "pure", "out": [["r", "Object", "object"]]},
	"set_grabbing": {"title": "Set Grabbing", "cat": "Movement", "kind": "exec",
		"in": [["grabbing", "Grabbing", "bool", true]], "out": [THEN]},
	"get_facing": {"title": "Get Facing Direction", "cat": "Movement", "kind": "pure", "out": [["r", "Facing", "vector3"]]},

	# ============================== ANIMATION ==============================
	"on_anim_update": {"title": "Event Update Animation", "cat": "Animation", "kind": "event",
		"out": [THEN, ["delta", "Delta Seconds", "float"], ["rapidez", "Speed", "float"], ["no_ar", "Is In Air", "bool"]]},
	"on_anim_state": {"title": "On Animation State Changed", "cat": "Animation", "kind": "event",
		"out": [THEN, ["estado", "State", "string"]],
		"fields": [["nome", "Only State (empty = any)", "animstate", ""]]},
	"get_anim_state": {"title": "Get Animation State", "cat": "Animation", "kind": "pure", "out": [["r", "State", "string"]]},
	"anim_play_state": {"title": "Play Animation State", "cat": "Animation", "kind": "exec",
		"in": [["nome", "State (Manual)", "string", ""]], "out": [THEN]},
	"anim_stop_state": {"title": "Stop Animation State", "cat": "Animation", "kind": "exec",
		"in": [["nome", "State (Manual)", "string", ""]], "out": [THEN]},
	"play_anim": {"title": "Play Animation", "cat": "Animation", "kind": "exec",
		"in": [["animacao", "Animation", "string", ""], ["mistura", "Blend Time (s)", "float", 0.15]], "out": [THEN]},
	"set_anim_speed": {"title": "Set Animation Play Rate", "cat": "Animation", "kind": "exec",
		"in": [["velocidade", "Play Rate", "float", 1.0]], "out": [THEN]},
	"socket_attach": {"title": "Attach to Socket", "cat": "Animation", "kind": "exec",
		"in": [["socket", "Socket", "string", ""]],
		"fields": [["cena", "Object Scene", "resource:PackedScene", null]],
		"out": [THEN, ["objeto", "Spawned Object", "object"]]},
	"socket_detach": {"title": "Detach from Socket", "cat": "Animation", "kind": "exec",
		"in": [["socket", "Socket", "string", ""]], "out": [THEN]},

	"set_material_slot": {"title": "Set Material Slot", "cat": "Animation", "kind": "exec",
		"in": [["slot", "Slot #", "int", 0]],
		"fields": [["material", "Material (empty = original)", "resource:Material", null]], "out": [THEN]},
	"set_material_color": {"title": "Set Material Slot Color", "cat": "Animation", "kind": "exec",
		"in": [["slot", "Slot #", "int", 0], ["rgb", "Color (R, G, B 0-1)", "vector3", Vector3.ONE], ["alpha", "Alpha", "float", 1.0]],
		"out": [THEN]},
	"get_material_slot_count": {"title": "Get Material Slot Count", "cat": "Animation", "kind": "pure", "out": [["r", "Count", "int"]]},

	# ============================== CAMERA ==============================
	"shake": {"title": "Camera Shake", "cat": "Camera", "kind": "exec",
		"in": [["forca", "Strength (0-1)", "float", 0.4]], "out": [THEN]},
	"camera_shake_toggle": {"title": "Set Camera Shake Enabled", "cat": "Camera", "kind": "exec",
		"in": [["ligado", "Enabled", "bool", true], ["global", "All Cameras", "bool", true]], "out": [THEN]},
	"stop_shake": {"title": "Stop Camera Shake", "cat": "Camera", "kind": "exec", "out": [THEN]},
	"camera_focus": {"title": "Camera Focus On", "cat": "Camera", "kind": "exec",
		"in": [["alvo", "Target (node or path)", "any", ""], ["duracao", "Duration (0 = until release)", "float", 2.0],
			["forca", "Strength (0-1)", "float", 1.0]], "out": [THEN]},
	"camera_release": {"title": "Camera Release Focus", "cat": "Camera", "kind": "exec", "out": [THEN]},
	"camera_framing": {"title": "Set Camera Framing", "cat": "Camera", "kind": "exec",
		"in": [["distancia", "Offset", "vector3", Vector3(0, 1.5, 5)], ["olhar", "Look Offset", "vector3", Vector3(0, 0.6, 0)],
			["fov", "FOV (0 = default)", "float", 0.0], ["velocidade", "Blend Speed", "float", 1.5]], "out": [THEN]},
	"camera_framing_reset": {"title": "Reset Camera Framing", "cat": "Camera", "kind": "exec",
		"in": [["velocidade", "Blend Speed", "float", 1.5]], "out": [THEN]},

	# ============================== EFFECTS ==============================
	"print": {"title": "Print String", "cat": "Effects", "kind": "exec",
		"in": [["texto", "In String", "string", "Hello!"], ["na_tela", "Print to Screen", "bool", true], ["duracao", "Duration (s)", "float", 2.0]],
		"out": [THEN]},
	"noise": {"title": "Make Noise", "cat": "Effects", "kind": "exec",
		"in": [["raio", "Radius (m)", "float", 5.0]], "out": [THEN]},
	"play_sound": {"title": "Play Sound", "cat": "Effects", "kind": "exec",
		"in": [["volume", "Volume (dB)", "float", 0.0], ["variacao", "Pitch Variation", "float", 0.1]],
		"fields": [["som", "Sound", "resource:AudioStream", null]], "out": [THEN]},
	"spawn_scene": {"title": "Spawn Scene", "cat": "Effects", "kind": "exec",
		"in": [["deslocamento", "Offset", "vector3", Vector3.ZERO], ["preso", "Attach to Character", "bool", false]],
		"fields": [["cena", "Scene", "resource:PackedScene", null]],
		"out": [THEN, ["objeto", "Spawned Object", "object"]]},

	# ============================== ADVANCED ==============================
	"get_node": {"title": "Get Node by Path", "cat": "Advanced", "kind": "pure",
		"in": [["caminho", "Path", "string", ""]], "out": [["r", "Node", "object"]]},
	"is_valid": {"title": "Is Valid", "cat": "Advanced", "kind": "pure",
		"in": [["alvo", "Object", "object", null]], "out": [["r", "", "bool"]]},
	"get_var_on": {"title": "Get Variable (Other Graph)", "cat": "Advanced", "kind": "pure",
		"in": [["alvo", "Target", "object", null], ["nome", "Variable", "string", ""]], "out": [["r", "Value", "any"]]},
	"set_var_on": {"title": "Set Variable (Other Graph)", "cat": "Advanced", "kind": "exec",
		"in": [["alvo", "Target", "object", null], ["nome", "Variable", "string", ""], ["valor", "Value", "any", ""]], "out": [THEN]},
	"destroy_node": {"title": "Destroy Node", "cat": "Advanced", "kind": "exec",
		"in": [["alvo", "Target", "object", null]], "out": [THEN]},
	"get_distance_to": {"title": "Get Distance To", "cat": "Advanced", "kind": "pure",
		"in": [["a", "A (empty = self)", "object", null], ["b", "B", "object", null]], "out": [["r", "Distance", "float"]]},
	"get_property": {"title": "Get Property", "cat": "Advanced", "kind": "pure",
		"in": [["alvo", "Target (empty = character)", "any", ""], ["propriedade", "Property", "string", "position"]],
		"out": [["r", "Value", "any"]]},
	"set_property": {"title": "Set Property", "cat": "Advanced", "kind": "exec",
		"in": [["alvo", "Target (empty = character)", "any", ""], ["propriedade", "Property", "string", "jump_velocity"],
			["valor", "Value", "any", "5.0"]], "out": [THEN]},
	"call_method": {"title": "Call Function", "cat": "Advanced", "kind": "exec",
		"in": [["alvo", "Target (empty = character)", "any", ""], ["funcao", "Function", "string", ""], ["argumento", "Argument", "any", ""]],
		"out": [THEN, ["resultado", "Return Value", "any"]]},
	"set_visible": {"title": "Set Visibility", "cat": "Advanced", "kind": "exec",
		"in": [["alvo", "Target", "any", "Visual"], ["visivel", "Visible", "bool", true]], "out": [THEN]},

	# ============================== ORGANIZATION ==============================
	"reroute": {"title": "Reroute", "cat": "Organization", "kind": "pure",
		"in": [["v", "", "any", null]], "out": [["r", "", "any"]]},
	"note": {"title": "Comment", "cat": "Organization", "kind": "note",
		"fields": [["texto", "", "text", "Write a comment here..."]]},
}

const CATEGORY_ORDER := ["Events", "Flow Control", "Variables", "Math", "Logic", "Vectors", "Arrays", "Text",
	"Character", "Movement", "Animation", "Camera", "Effects", "Advanced", "Organization"]

const DESCRIPTIONS := {
	"on_start": "Runs once when the game/level starts.",
	"on_update": "Runs every frame. Provides Delta Seconds (time since last frame).",
	"on_timer": "Runs repeatedly every X seconds.",
	"on_action_pressed": "When the player presses an input action.",
	"on_action_released": "When the player releases an input action.",
	"on_jump": "When the character jumps.",
	"on_landed": "When the character hits the ground. Provides the fall speed.",
	"on_footstep": "On every footstep. Provides whether the character was running.",
	"on_state": "When the character changes state (idle, run, in air...).",
	"on_hidden": "When the character becomes hidden.",
	"on_unhidden": "When the character stops being hidden.",
	"on_death": "When the character dies.",
	"on_respawn": "When the character respawns.",
	"on_custom": "Runs when a Custom Event with this name is called (may carry a value).",
	"emit_event": "Sends an event by name (with one optional value). Prefer Call Custom Event, which has typed parameters.",
	"custom_event": "An event you name yourself, with typed parameters (+ Add Parameter). Call it with Call Custom Event, Set Timer by Event, or from code: runner.send_event(name, null, {param: value}).",
	"call_event": "Calls a Custom Event of this graph (pick it in the list), of another object (Target) or of all graphs, passing its parameters.",
	"set_timer": "Calls a Custom Event after Time seconds (optionally looping).",
	"clear_timer": "Stops a timer started with Set Timer by Event.",
	"on_body_entered": "When a body enters this object (graph on an Area3D / RigidBody3D / CSClimbable...). Provides the other body.",
	"on_body_exited": "When a body leaves this object. Provides the other body.",
	"is_valid_branch": "Continues through Is Valid if the object exists, otherwise Is Not Valid.",
	"map_range": "Converts a value from one range to another (clamped). E.g. speed 0..4 -> 0..1.",
	"in_range": "True if Min <= Value <= Max.",
	"get_player": "Reference to the player CharacterSystem in the level.",
	"get_input_axis": "Axis value from two input actions: -1 (negative) .. +1 (positive).",
	"get_var_on": "Reads a variable from the Behavior Graph of another object.",
	"set_var_on": "Changes a variable in the Behavior Graph of another object.",
	"destroy_node": "Removes a node from the game (queue_free).",
	"reroute": "Passes a value through: use it to organize long wires.",
	"if": "If/Else: takes a Boolean and continues through True or False.",
	"sequence": "Runs Then 0, Then 1, Then 2, Then 3 in order, in the same frame.",
	"wait": "Pauses the flow for some seconds, then continues through Completed.",
	"do_once": "Lets the flow through only once; blocked until Reset is triggered.",
	"gate": "Enter only passes to Exit while open. Open opens, Close closes, Toggle switches.",
	"flip_flop": "Alternates execution between A and B each time it runs.",
	"for_loop": "Runs Loop Body from First to Last Index (inclusive), then Completed.",
	"for_each": "Runs Loop Body for each item of the Array, then Completed.",
	"while_loop": "Runs Loop Body while Condition is true (safety limit: 10000 iterations).",
	"switch_int": "Continues through the pin matching the number (0-4), otherwise Default.",
	"switch_string": "Continues through the case whose text equals Selection, otherwise Default.",
	"switch_state": "Continues through the pin of the character's current state.",
	"random": "Randomly picks A or B.",
	"branch": "Ready-made conditions (on floor, crouching, flag...). For free logic use Branch.",
	"get_var": "Reads a variable of this graph.",
	"set_var": "Changes a variable of this graph.",
	"add_var": "Adds (or subtracts, with a negative amount) to a numeric variable.",
	"get_flag": "Reads a global flag (stored in the save game).",
	"set_flag": "Turns a global flag on/off.",
	"eq": "True if A equals B.", "neq": "True if A is different from B.",
	"gt": "True if A > B.", "lt": "True if A < B.", "gte": "True if A >= B.", "lte": "True if A <= B.",
	"and": "True if A AND B are true.", "or": "True if A OR B is true.",
	"xor": "True if exactly one of them is true.", "not": "Inverts: true becomes false and vice versa.",
	"select": "Returns A or B depending on the condition.",
	"make_array": "Creates a list from the connected values (use Item Count for the size).",
	"array_add": "Adds an item to an Array variable.",
	"self": "Reference to the character itself (Object).",
	"on_move_input": "Runs every physics frame with the movement axes of keyboard/gamepad (even when built-in input is off).",
	"add_movement_input": "Moves the character in a world direction this frame (call it every frame, e.g. from Input Axis Move).",
	"add_movement_axis": "Moves the character using axes: X = right/left, Y = forward/back (depth).",
	"request_jump": "Jumps following the character rules (floor, coyote time, jump buffer). Climbs when hanging.",
	"jump": "Sets the upward velocity directly (ignores the rules: works in the air too).",
	"set_running": "Makes the character run (stays until set to false).",
	"set_crouching": "Makes the character crouch (stays until set to false).",
	"launch_character": "Adds or replaces velocity (knockback, trampoline, dash).",
	"set_velocity": "Replaces the character velocity.",
	"stop_movement": "Stops the character immediately.",
	"face_direction": "Turns the character to a direction.",
	"set_builtin_input": "Off: keyboard/gamepad stop moving the character automatically, so the graph is in full control.",
	"set_gravity": "Changes the gravity multipliers (going up / falling).",
	"get_move_input": "Movement axes of keyboard/gamepad right now.",
	"on_ledge_grab": "When the character grabs a ledge (provides the ledge point and the CSClimbable, if any).",
	"on_climbed_up": "When the character finishes climbing onto a ledge.",
	"on_ledge_release": "When the character drops from a ledge.",
	"climb_up": "Climbs up the ledge the character is hanging on.",
	"drop_ledge": "Lets go of the ledge.",
	"try_grab_ledge": "Tries to grab a ledge right now (while in the air).",
	"is_pushing": "True while walking against a wall or object.",
	"is_pulling": "True while pulling a grabbed object (walking backwards).",
	"set_grabbing": "Grabs the object in front (like holding the grab button). Walk backwards to pull.",
	"is_action_pressed": "True while the input action is held down.",
	"set_hidden": "Makes the character hidden (enemies can't see it) or visible.",
	"set_position": "Moves the character instantly to a location.",
	"on_anim_update": "Animation logic: runs every frame to compute variables used by Animation States (condition \"Graph Variable\").",
	"on_anim_state": "When the character changes animation state.",
	"anim_play_state": "Turns on an animation state with the Manual condition (e.g. Pull Object).",
	"anim_stop_state": "Turns off a Manual animation state.",
	"play_anim": "Plays an animation directly (until animation states switch again).",
	"socket_attach": "Attaches an object to a socket/bone of the character.",
	"socket_detach": "Removes whatever is in the socket.",
	"set_material_slot": "Replaces the material of a character slot (# shown in Configurator → Materials). Empty = original.",
	"set_material_color": "Tints a character material slot (e.g. wet, burned, highlighted).",
	"shake": "Shakes the camera (does nothing if shake is disabled).",
	"camera_focus": "Makes the camera look at a node for some seconds.",
	"camera_framing": "Changes the camera framing with a smooth blend.",
	"print": "Shows a text on screen and in the Output panel.",
	"noise": "Makes a noise that attracts nearby enemies.",
	"get_property": "Reads any property of a node (advanced).",
	"set_property": "Changes any property of a node (advanced).",
	"call_method": "Calls a function on a node and returns the result (advanced).",
	"note": "Comment to organize the graph. Does nothing in game.",
}


# --- Queries -----------------------------------------------------------------

static func describe(type: String) -> String:
	return DESCRIPTIONS.get(type, "")


static func get_def(type: String) -> Dictionary:
	return NODES.get(type, {})


static func kind_of(type: String) -> String:
	return str(get_def(type).get("kind", ""))


## Has white input pin(s)?
static func has_input(type: String) -> bool:
	return kind_of(type) == KIND_EXEC


## Left side pins in port order: white input(s) + data inputs (+ dynamic args).
static func left_pins(type: String, params: Dictionary = {}) -> Array:
	var out: Array = []
	if has_input(type):
		out.append_array(get_def(type).get("exec_in", [["exec", "", "exec", null]]))
	out.append_array(get_def(type).get("in", []))
	if type == "call_event":
		for a in params.get("_args", []):
			out.append(["arg_" + str(a[0]), str(a[0]), str(a[1]), default_for_type(str(a[1]))])
	return out


## Right side pins in port order (+ dynamic args).
static func right_pins(type: String, params: Dictionary = {}) -> Array:
	var out: Array = get_def(type).get("out", []).duplicate()
	if type == "custom_event":
		for a in params.get("_args", []):
			out.append([str(a[0]), str(a[0]), str(a[1])])
	return out


static func left_index(type: String, pin_name: String, params: Dictionary = {}) -> int:
	var pins := left_pins(type, params)
	for i in pins.size():
		if pins[i][0] == pin_name:
			return i
	return -1


static func right_index(type: String, pin_name: String, params: Dictionary = {}) -> int:
	var pins := right_pins(type, params)
	for i in pins.size():
		if pins[i][0] == pin_name:
			return i
	return -1


static func default_params(type: String) -> Dictionary:
	var out := {}
	var def := get_def(type)
	for f in def.get("fields", []):
		out[f[0]] = _copy_default(f[3])
	for p in def.get("in", []):
		out[p[0]] = _copy_default(p[3])
	return out


## Constant arrays/dictionaries are read-only: give each node its own copy.
static func _copy_default(v: Variant) -> Variant:
	if v is Array or v is Dictionary:
		return v.duplicate(true)
	return v


static func type_id(t: String) -> int:
	return TYPE_IDS.get(t, 7)


static func type_color(t: String) -> Color:
	return TYPE_COLORS.get(t, TYPE_COLORS.any)


static func default_for_type(t: String) -> Variant:
	match t:
		"bool":
			return false
		"float":
			return 0.0
		"int", "byte":
			return 0
		"string", "text":
			return ""
		"name":
			return &""
		"vector3", "rotator":
			return Vector3.ZERO
		"transform":
			return Transform3D.IDENTITY
		"array":
			return []
	return null


## Can an output pin of type `from` connect to an input of type `to`?
static func can_connect(from: String, to: String) -> bool:
	if from == "exec" or to == "exec":
		return from == to
	if from == to or from == "any" or to == "any":
		return true
	if from in NUMERIC_TYPES and to in NUMERIC_TYPES:
		return true
	if to in TEXT_TYPES:
		return true  # anything converts to text
	if from in ["vector3", "rotator"] and to in ["vector3", "rotator"]:
		return true
	return false


## Converts a value to a pin type.
static func convert_to(v: Variant, t: String) -> Variant:
	match t:
		"bool":
			if typeof(v) == TYPE_STRING:
				return str(v).strip_edges().to_lower() in ["true", "yes", "1", "verdadeiro", "sim"]
			return bool(v) if v != null else false
		"float":
			if typeof(v) == TYPE_STRING:
				return str(v).to_float()
			if typeof(v) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]:
				return float(v)
			return 0.0
		"int":
			if typeof(v) == TYPE_STRING:
				return str(v).to_int()
			if typeof(v) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]:
				return int(v)
			return 0
		"byte":
			return clampi(int(convert_to(v, "int")), 0, 255)
		"string":
			return "" if v == null else str(v)
		"text":
			return "" if v == null else TranslationServer.translate(str(v))
		"name":
			return StringName("" if v == null else str(v))
		"vector3", "rotator":
			return parse_vector3(v)
		"array":
			if v is Array:
				return v
			return [] if v == null or str(v) == "" else [v]
		"transform":
			if v is Transform3D:
				return v
			if v is Node3D:
				return (v as Node3D).global_transform
			return Transform3D.IDENTITY
	return v


## Converts typed text into number/bool when possible.
static func parse_value(v: Variant) -> Variant:
	if typeof(v) != TYPE_STRING:
		return v
	var s: String = v.strip_edges()
	if s.is_valid_int():
		return s.to_int()
	if s.is_valid_float():
		return s.to_float()
	var low := s.to_lower()
	if low in ["true", "yes", "verdadeiro", "sim"]:
		return true
	if low in ["false", "no", "falso", "não", "nao"]:
		return false
	return s


static func parse_vector3(v: Variant) -> Vector3:
	if v is Vector3:
		return v
	if v == null:
		return Vector3.ZERO
	var parts := str(v).replace("(", "").replace(")", "").split(",")
	var out := Vector3.ZERO
	for i in mini(parts.size(), 3):
		out[i] = parts[i].strip_edges().to_float()
	return out

@tool
class_name NTBehaviorGraph
extends Resource
## Behavior Graph: the visual logic of a character (or any node).
## Edit it in the "Behavior" bottom panel or in the Character Configurator.
## It can be embedded in the scene or saved as a .tres file to reuse.

## Graph variables: name -> default value.
@export var variables: Dictionary = {}
## Graph variable types: name -> type ("bool", "float", "int", "string", "vector3"...).
@export var variable_types: Dictionary = {}

@export_group("Internal data (edit in the Behavior panel)")
@export var nodes: Array[Dictionary] = []
@export var connections: Array[Dictionary] = []


func next_id() -> String:
	var n := 1
	for d in nodes:
		var id: String = str(d.get("id", ""))
		if id.begins_with("n") and id.substr(1).is_valid_int():
			n = maxi(n, id.substr(1).to_int() + 1)
	return "n%d" % n


func add_node(type: String, pos: Vector2, params: Dictionary = {}) -> String:
	var id := next_id()
	var p := NTBehaviorLibrary.default_params(type)
	p.merge(params, true)
	nodes.append({"id": id, "type": type, "pos": pos, "params": p})
	return id


func get_node_type(id: String) -> String:
	for d in nodes:
		if str(d.get("id", "")) == id:
			return str(d.get("type", ""))
	return ""


func get_node_params(id: String) -> Dictionary:
	for d in nodes:
		if str(d.get("id", "")) == id:
			return d.get("params", {})
	return {}


## Connects by port index (low level).
func connect_nodes(from_id: String, from_port: int, to_id: String, to_port: int = 0) -> void:
	connections.append({"from": from_id, "from_port": from_port, "to": to_id, "to_port": to_port})


## Connects by pin name, e.g. connect_pins(a, "then", b, "exec") or (cmp, "r", br, "condicao").
func connect_pins(from_id: String, from_pin: String, to_id: String, to_pin: String = "exec") -> void:
	var fp := NTBehaviorLibrary.right_index(get_node_type(from_id), from_pin, get_node_params(from_id))
	var tp := NTBehaviorLibrary.left_index(get_node_type(to_id), to_pin, get_node_params(to_id))
	if fp >= 0 and tp >= 0:
		connect_nodes(from_id, fp, to_id, tp)


func add_variable(var_name: String, type: String, default: Variant) -> void:
	variables[var_name] = default
	variable_types[var_name] = type


## Starter graph with examples (used when creating a character).
static func create_starter() -> NTBehaviorGraph:
	var g := NTBehaviorGraph.new()
	g.add_variable("steps", "int", 0)
	g.add_variable("is_running", "bool", false)

	# BeginPlay -> Print String
	var a := g.add_node("on_start", Vector2(0, 0))
	var b := g.add_node("print", Vector2(300, 0), {"texto": "Character ready!", "duracao": 1.5})
	g.connect_pins(a, "then", b)

	# On Landed -> (Fall Speed > 7) -> Branch -> Camera Shake
	var c := g.add_node("on_landed", Vector2(0, 220))
	var cmp := g.add_node("gt", Vector2(300, 300), {"b": 7.0})
	var br := g.add_node("if", Vector2(560, 220))
	var sh := g.add_node("shake", Vector2(820, 200), {"forca": 0.3})
	g.connect_pins(c, "velocidade_queda", cmp, "a")
	g.connect_pins(cmp, "r", br, "condicao")
	g.connect_pins(c, "then", br)
	g.connect_pins(br, "true", sh)

	# Custom Event with a parameter: take_damage(amount: Float) -> Print String
	var td := g.add_node("custom_event", Vector2(0, 1250), {"nome": "take_damage", "_args": [["amount", "float"]]})
	var td_fmt := g.add_node("format_text", Vector2(300, 1330), {"formato": "Ouch! Damage: {0}"})
	var td_print := g.add_node("print", Vector2(560, 1250))
	g.connect_pins(td, "amount", td_fmt, "a")
	g.connect_pins(td_fmt, "r", td_print, "texto")
	g.connect_pins(td, "then", td_print)
	# ...called after the camera shake with the fall speed as amount
	var call_n := g.add_node("call_event", Vector2(1080, 200), {"evento": "take_damage", "_args": [["amount", "float"]]})
	g.connect_pins(sh, "then", call_n)
	g.connect_pins(c, "velocidade_queda", call_n, "arg_amount")

	# On Footstep -> Increment steps -> Branch(steps == 50) -> Print "You took {0} steps."
	var f := g.add_node("on_footstep", Vector2(0, 480))
	var inc := g.add_node("add_var", Vector2(300, 480), {"nome": "steps", "quantia": 1.0})
	var eq := g.add_node("eq", Vector2(560, 600), {"b": 50})
	var br2 := g.add_node("if", Vector2(820, 480))
	var fmt := g.add_node("format_text", Vector2(820, 660), {"formato": "You took {0} steps."})
	var pr := g.add_node("print", Vector2(1100, 480))
	var get_steps := g.add_node("get_var", Vector2(300, 680), {"nome": "steps"})
	g.connect_pins(f, "then", inc)
	g.connect_pins(inc, "then", br2)
	g.connect_pins(get_steps, "valor", eq, "a")
	g.connect_pins(eq, "r", br2, "condicao")
	g.connect_pins(get_steps, "valor", fmt, "a")
	g.connect_pins(fmt, "r", pr, "texto")
	g.connect_pins(br2, "true", pr)

	# Animation logic: Event Update Animation -> Set is_running = Is Input Action Pressed(nt_run)
	var au := g.add_node("on_anim_update", Vector2(0, 880))
	var setv := g.add_node("set_var", Vector2(300, 880), {"nome": "is_running"})
	var pressed := g.add_node("is_action_pressed", Vector2(40, 1020), {"acao": "nt_run"})
	g.connect_pins(au, "then", setv)
	g.connect_pins(pressed, "r", setv, "valor")
	return g

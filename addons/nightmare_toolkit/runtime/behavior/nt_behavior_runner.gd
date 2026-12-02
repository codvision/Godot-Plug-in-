class_name NTBehaviorRunner
extends Node
## Runs an NTBehaviorGraph during the game (visual scripting).
## White wires = execution (events -> actions). Colored wires = data (values),
## computed on demand: "pure" (green) nodes are evaluated when someone needs
## their value.

signal event_received(event_name: StringName, value: Variant)
signal node_executed(node_id: String, type: String)

const GROUP := &"nt_behavior"
const MAX_STEPS_PER_FRAME := 5000
const MAX_LOOP := 10000
const MAX_PURE_DEPTH := 200

@export var graph: NTBehaviorGraph
## Node controlled by the graph. If empty, uses the parent node.
@export var character: Node
@export var enabled := true
## Prints every executed node to the Output panel (debugging).
@export var debug_log := false

var variables: Dictionary = {}

var _nodes := {}         # id -> dict
var _exec_links := {}    # from_id -> {output_port: [[to_id, input_port], ...]}
var _data_links := {}    # to_id -> {input_port: [from_id, output_port]}
var _events := {}        # tipo -> [dict]
var _cache := {}         # id -> {output_port: value} (outputs of executed nodes)
var _state := {}         # id -> internal state (DoOnce, Gate, FlipFlop)
var _timers := {}
var _steps := 0
var _pure_depth := 0
var _custom_timers := {}  # event name -> {"time": float, "left": float, "loop": bool}
var _msg_layer: CanvasLayer
var _msg_box: VBoxContainer


func _ready() -> void:
	add_to_group(GROUP)
	if character == null:
		character = get_parent()
	_build()
	_connect_character_signals()
	_fire.call_deferred("on_start")


func _build() -> void:
	_nodes.clear()
	_exec_links.clear()
	_data_links.clear()
	_events.clear()
	_cache.clear()
	_state.clear()
	if graph == null:
		return
	variables.clear()
	for k in graph.variables:
		var t: String = graph.variable_types.get(k, "")
		var v = graph.variables[k]
		variables[k] = NTBehaviorLibrary.convert_to(v, t) if t != "" else v
		if t == "array" and variables[k] is Array:
			variables[k] = (variables[k] as Array).duplicate()
	for n in graph.nodes:
		var id: String = str(n.get("id", ""))
		_nodes[id] = n
		var type: String = str(n.get("type", ""))
		if NTBehaviorLibrary.kind_of(type) == NTBehaviorLibrary.KIND_EVENT:
			if not _events.has(type):
				_events[type] = []
			_events[type].append(n)
	for c in graph.connections:
		var from: String = str(c.get("from", ""))
		var to: String = str(c.get("to", ""))
		if not _nodes.has(from) or not _nodes.has(to):
			continue
		var fp: int = int(c.get("from_port", 0))
		var tp: int = int(c.get("to_port", 0))
		var outs := NTBehaviorLibrary.right_pins(_nodes[from].type, _nodes[from].params)
		if fp >= outs.size():
			continue
		if outs[fp][2] == "exec":
			if not _exec_links.has(from):
				_exec_links[from] = {}
			if not _exec_links[from].has(fp):
				_exec_links[from][fp] = []
			_exec_links[from][fp].append([to, tp])
		else:
			if not _data_links.has(to):
				_data_links[to] = {}
			_data_links[to][tp] = [from, fp]
	set_process(_events.has("on_update") or _events.has("on_timer") or not _custom_timers.is_empty())
	set_physics_process(_events.has("on_anim_update") or _events.has("on_move_input"))


func _connect_character_signals() -> void:
	if character == null:
		return
	_try_connect("jumped", func(): _fire("on_jump"))
	_try_connect("body_entered", func(b: Node): _fire("on_body_entered", {"other": b}))
	_try_connect("body_exited", func(b: Node): _fire("on_body_exited", {"other": b}))
	_try_connect("landed", func(speed: float): _fire("on_landed", {"velocidade_queda": speed}, {"speed": speed}))
	_try_connect("footstep", func(running: bool): _fire("on_footstep", {"correndo": running}))
	_try_connect("died", func(): _fire("on_death"))
	_try_connect("respawned", func(): _fire("on_respawn"))
	_try_connect("hidden_changed", func(h: bool): _fire("on_hidden" if h else "on_unhidden"))
	_try_connect("state_changed", func(_old: int, new_state: int): _fire("on_state", {"novo_estado": _state_name(new_state)}, {"state": new_state}))
	_try_connect("ledge_grabbed", func(point: Vector3, _n: Vector3, climbable: Node): _fire("on_ledge_grab", {"ledge_point": point, "climbable": climbable}))
	_try_connect("climbed_up", func(): _fire("on_climbed_up"))
	_try_connect("ledge_released", func(): _fire("on_ledge_release"))
	_try_connect("anim_state_changed", func(_old: String, new_name: String): _fire("on_anim_state", {"estado": new_name}, {"anim": new_name}))


func _try_connect(sig: String, cb: Callable) -> void:
	if character.has_signal(sig):
		character.connect(sig, cb)


func _process(delta: float) -> void:
	_steps = 0
	if not enabled:
		return
	_tick_custom_timers(delta)
	_fire("on_update", {"delta": delta})
	for n in _events.get("on_timer", []):
		var id: String = n.id
		_timers[id] = float(_timers.get(id, 0.0)) + delta
		var interval: float = max(float(n.params.get("intervalo", 1.0)), 0.01)
		if _timers[id] >= interval:
			_timers[id] -= interval
			_go(id, "then")


func _physics_process(delta: float) -> void:
	_steps = 0
	if not enabled:
		return
	if _events.has("on_move_input") and character and character.has_method("get_move_axis"):
		var axis: Vector2 = character.call("get_move_axis")
		var dir: Vector3 = character.call("axis_to_world", axis)
		_fire("on_move_input", {"axis_x": axis.x, "axis_y": axis.y, "direction": dir})
	if not _events.has("on_anim_update"):
		return
	var speed := 0.0
	var in_air := false
	if character is CharacterBody3D:
		var cb := character as CharacterBody3D
		speed = Vector2(cb.velocity.x, cb.velocity.z).length()
		in_air = not cb.is_on_floor()
	_fire("on_anim_update", {"delta": delta, "rapidez": speed, "no_ar": in_air})


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or event.is_echo():
		return
	for n in _events.get("on_action_pressed", []):
		var act := StringName(str(n.params.get("acao", "")))
		if InputMap.has_action(act) and event.is_action_pressed(act):
			_go(n.id, "then")
	for n in _events.get("on_action_released", []):
		var act := StringName(str(n.params.get("acao", "")))
		if InputMap.has_action(act) and event.is_action_released(act):
			_go(n.id, "then")


# --- Public API --------------------------------------------------------------

## Triggers the Custom Event nodes with this name.
## `args` = {parameter name: value} for Custom Events with parameters.
func send_event(event_name: StringName, value: Variant = null, args: Dictionary = {}) -> void:
	event_received.emit(event_name, value)
	for n in _events.get("on_custom", []):
		if StringName(str(n.params.get("nome", ""))) == event_name:
			_set_outputs(n.id, {"valor": value})
			_go(n.id, "then")
	for n in _events.get("custom_event", []):
		if StringName(str(n.params.get("nome", ""))) != event_name:
			continue
		var outs := {}
		var defs: Array = n.params.get("_args", [])
		for i in defs.size():
			var pname := str(defs[i][0])
			var ptype := str(defs[i][1])
			var v: Variant = args.get(pname, value if i == 0 and args.is_empty() else null)
			outs[pname] = NTBehaviorLibrary.convert_to(v, ptype) if v != null else NTBehaviorLibrary.default_for_type(ptype)
		_set_outputs(n.id, outs)
		_go(n.id, "then")


## Calls a Custom Event after `seconds` (like Set Timer by Event).
func set_event_timer(event_name: String, seconds: float, looping: bool = false) -> void:
	_custom_timers[event_name] = {"time": maxf(seconds, 0.01), "left": maxf(seconds, 0.01), "loop": looping}
	set_process(true)


func clear_event_timer(event_name: String) -> void:
	_custom_timers.erase(event_name)


func _tick_custom_timers(delta: float) -> void:
	if _custom_timers.is_empty():
		return
	for ev in _custom_timers.keys():
		var t: Dictionary = _custom_timers[ev]
		t.left = float(t.left) - delta
		if float(t.left) <= 0.0:
			if bool(t.loop):
				t.left = float(t.left) + float(t.time)
			else:
				_custom_timers.erase(ev)
			send_event(StringName(str(ev)))


## The Behavior runner of a node (the node itself or a child runner).
func _runner_of(node: Variant) -> Node:
	if not node is Node or not is_instance_valid(node):
		return null
	var n := node as Node
	if n.has_method("send_event") and n.has_method("get_var"):
		return n
	for c in n.get_children():
		if c.has_method("send_event") and c.has_method("get_var"):
			return c
	return null


func get_var(var_name: String, default: Variant = null) -> Variant:
	return variables.get(var_name, default)


func set_var(var_name: String, value: Variant) -> void:
	variables[var_name] = value


func reload() -> void:
	_build()


# --- Execution ---------------------------------------------------------------

func _fire(type: String, outs: Dictionary = {}, info: Dictionary = {}) -> void:
	if not enabled:
		return
	for n in _events.get(type, []):
		var p: Dictionary = n.params
		match type:
			"on_landed":
				if float(info.get("speed", 0.0)) < float(p.get("queda_min", 0.0)):
					continue
			"on_state":
				var want: String = str(p.get("estado", "any"))
				if want != "any" and want != "qualquer" and _state_name(int(info.get("state", -1))) != want:
					continue
			"on_anim_state":
				var want_anim: String = str(p.get("nome", ""))
				if want_anim != "" and want_anim != str(info.get("anim", "")):
					continue
		_set_outputs(n.id, outs)
		_go(n.id, "then")


func _set_outputs(id: String, outs: Dictionary) -> void:
	if outs.is_empty() or not _nodes.has(id):
		return
	var type: String = _nodes[id].type
	if not _cache.has(id):
		_cache[id] = {}
	for k in outs:
		var idx := NTBehaviorLibrary.right_index(type, k, _nodes[id].params)
		if idx >= 0:
			_cache[id][idx] = outs[k]


## Follows the white wire leaving the `out_name` pin.
func _go(id: String, out_name: String) -> void:
	if not _nodes.has(id):
		return
	var port := NTBehaviorLibrary.right_index(_nodes[id].type, out_name, _nodes[id].params)
	if port < 0 or not _exec_links.has(id) or not _exec_links[id].has(port):
		return
	for link in _exec_links[id][port]:
		_exec(link[0], int(link[1]))


## Value of a data input (from the connected wire or the value typed on the node).
func _in(id: String, pin_name: String) -> Variant:
	var n: Dictionary = _nodes[id]
	var type: String = n.type
	var idx := NTBehaviorLibrary.left_index(type, pin_name, n.params)
	if idx < 0:
		return n.params.get(pin_name)
	var pin: Array = NTBehaviorLibrary.left_pins(type, n.params)[idx]
	var ptype: String = pin[2]
	var v: Variant
	var link = _data_links.get(id, {}).get(idx)
	if link != null:
		v = _value_of(link[0], int(link[1]))
	else:
		v = n.params.get(pin_name, pin[3])
		if ptype == "any":
			v = NTBehaviorLibrary.parse_value(v)
	if ptype == "any":
		return v
	return NTBehaviorLibrary.convert_to(v, ptype)


func _value_of(src_id: String, port: int) -> Variant:
	if not _nodes.has(src_id):
		return null
	if NTBehaviorLibrary.kind_of(_nodes[src_id].type) == NTBehaviorLibrary.KIND_PURE:
		return _eval(src_id, port)
	return _cache.get(src_id, {}).get(port)


func _exec(id: String, in_port: int = 0) -> void:
	if not _nodes.has(id) or not is_inside_tree():
		return
	_steps += 1
	if _steps > MAX_STEPS_PER_FRAME:
		if _steps == MAX_STEPS_PER_FRAME + 1:
			push_error("Behavior: too many nodes in a single frame (infinite loop?) in '%s'." % (character.name if character else name))
		return
	var n: Dictionary = _nodes[id]
	var type: String = n.type
	var p: Dictionary = n.params
	var lpins := NTBehaviorLibrary.left_pins(type, p)
	var in_name: String = lpins[in_port][0] if in_port < lpins.size() else "exec"
	if debug_log:
		print("[Behavior] ", NTBehaviorLibrary.get_def(type).get("title", type), " (", id, ")")
	node_executed.emit(id, type)
	_debug_notify(id)
	var c := character

	match type:
		# --- Flow ---
		"if":
			_go(id, "true" if bool(_in(id, "condicao")) else "false")
		"branch":
			_go(id, "true" if _check_condition(p) else "false")
		"sequence":
			for s in ["s0", "s1", "s2", "s3"]:
				_go(id, s)
		"flip_flop":
			var is_a := not bool(_state.get(id, false))
			_state[id] = is_a
			_set_outputs(id, {"e_a": is_a})
			_go(id, "a" if is_a else "b")
		"for_loop":
			var first := int(_in(id, "primeiro"))
			var last := int(_in(id, "ultimo"))
			var count := 0
			for i in range(first, last + 1):
				count += 1
				if count > MAX_LOOP:
					push_error("ForLoop: limit of %d iterations reached." % MAX_LOOP)
					break
				_set_outputs(id, {"indice": i})
				_go(id, "body")
			_go(id, "done")
		"for_each":
			var arr = _in(id, "lista")
			if arr is Array:
				var items := (arr as Array).duplicate()
				for i in items.size():
					_set_outputs(id, {"elemento": items[i], "indice": i})
					_go(id, "body")
			_go(id, "done")
		"while_loop":
			var count := 0
			while bool(_in(id, "condicao")):
				count += 1
				if count > MAX_LOOP:
					push_error("WhileLoop: limit of %d iterations reached (condition never became false)." % MAX_LOOP)
					break
				_go(id, "body")
			_go(id, "done")
		"wait":
			await get_tree().create_timer(max(float(_in(id, "segundos")), 0.0)).timeout
			if is_inside_tree():
				_go(id, "then")
		"do_once":
			var closed: bool = _state.get(id, bool(p.get("comeca_fechado", false)))
			if in_name == "reset":
				_state[id] = false
			elif not closed:
				_state[id] = true
				_go(id, "then")
		"gate":
			var is_open: bool = _state.get(id, bool(p.get("comeca_aberto", false)))
			match in_name:
				"enter":
					if is_open:
						_go(id, "exit")
				"open":
					_state[id] = true
				"close":
					_state[id] = false
				"toggle":
					_state[id] = not is_open
		"switch_int":
			var v := int(_in(id, "valor"))
			_go(id, "c%d" % v if v >= 0 and v <= 4 else "default")
		"switch_string":
			var v := str(_in(id, "valor"))
			var hit := "default"
			for i in 4:
				if str(p.get("caso%d" % i, "")) == v:
					hit = "c%d" % i
					break
			_go(id, hit)
		"switch_state":
			_go(id, _state_name(int(c.get("state")) if c and c.get("state") != null else -1))
		"random":
			_go(id, "a" if randf() * 100.0 < float(_in(id, "chance_a")) else "b")
		"is_valid_branch":
			var o = _in(id, "alvo")
			_go(id, "valid" if o is Object and is_instance_valid(o) else "invalid")
		"call_event":
			var ev := StringName(str(p.get("evento", "")))
			var args := {}
			for a in p.get("_args", []):
				args[str(a[0])] = _in(id, "arg_" + str(a[0]))
			var target = _in(id, "alvo")
			var other := _runner_of(target)
			if other:
				other.call("send_event", ev, null, args)
			elif bool(p.get("global", false)):
				get_tree().call_group(GROUP, "send_event", ev, null, args)
			else:
				send_event(ev, null, args)
			_go(id, "then")
		"set_timer":
			set_event_timer(str(_in(id, "evento")), float(_in(id, "tempo")), bool(_in(id, "loop")))
			_go(id, "then")
		"clear_timer":
			clear_event_timer(str(_in(id, "evento")))
			_go(id, "then")
		# --- Variables ---
		"set_var":
			var var_name := str(p.get("nome", ""))
			var t: String = graph.variable_types.get(var_name, "") if graph else ""
			var value = _in(id, "valor")
			if t != "":
				value = NTBehaviorLibrary.convert_to(value, t)
			variables[var_name] = value
			_set_outputs(id, {"valor": value})
			_go(id, "then")
		"add_var":
			var var_name := str(p.get("nome", ""))
			var cur = variables.get(var_name, 0)
			var amount := float(_in(id, "quantia"))
			var result: Variant
			if typeof(cur) == TYPE_INT and is_equal_approx(amount, roundf(amount)):
				result = int(cur) + int(amount)
			else:
				result = NTBehaviorLibrary.convert_to(cur, "float") + amount
			variables[var_name] = result
			_set_outputs(id, {"valor": float(result)})
			_go(id, "then")
		"array_add":
			var arr = variables.get(str(p.get("nome", "")))
			if not arr is Array:
				arr = []
				variables[str(p.get("nome", ""))] = arr
			(arr as Array).append(_in(id, "item"))
			_set_outputs(id, {"tamanho": (arr as Array).size()})
			_go(id, "then")
		"array_remove":
			var arr = variables.get(str(p.get("nome", "")))
			if arr is Array:
				(arr as Array).erase(_in(id, "item"))
			_go(id, "then")
		"array_clear":
			var arr = variables.get(str(p.get("nome", "")))
			if arr is Array:
				(arr as Array).clear()
			_go(id, "then")
		"set_flag":
			var g = NTUtil.game(self)
			if g:
				g.set_flag(StringName(str(_in(id, "nome"))), bool(_in(id, "valor")))
			_go(id, "then")
		"emit_event":
			var ev := StringName(str(_in(id, "nome")))
			var val = _in(id, "valor")
			if bool(_in(id, "global")):
				get_tree().call_group(GROUP, "send_event", ev, val)
			else:
				send_event(ev, val)
			_go(id, "then")
		"note":
			pass
		_:
			var outs := _do_action(id, type, p)
			_set_outputs(id, outs)
			_go(id, "then")


## Pure nodes: compute the value of one output.
func _eval(id: String, port: int) -> Variant:
	_pure_depth += 1
	if _pure_depth > MAX_PURE_DEPTH:
		_pure_depth -= 1
		push_error("Behavior: data nodes connected in a loop.")
		return null
	var result = _eval_inner(id, port)
	_pure_depth -= 1
	return result


func _eval_inner(id: String, port: int) -> Variant:
	var n: Dictionary = _nodes[id]
	var type: String = n.type
	var p: Dictionary = n.params
	var outs := NTBehaviorLibrary.right_pins(type, p)
	var out_name: String = outs[port][0] if port < outs.size() else "r"
	var c := character
	match type:
		"get_var":
			return variables.get(str(p.get("nome", "")))
		"get_flag":
			var g = NTUtil.game(self)
			return g != null and bool(g.get_flag(StringName(str(_in(id, "nome")))))
		"add":
			return float(_in(id, "a")) + float(_in(id, "b"))
		"sub":
			return float(_in(id, "a")) - float(_in(id, "b"))
		"mul":
			return float(_in(id, "a")) * float(_in(id, "b"))
		"div":
			var b := float(_in(id, "b"))
			return float(_in(id, "a")) / b if not is_zero_approx(b) else 0.0
		"mod":
			var b := float(_in(id, "b"))
			return fmod(float(_in(id, "a")), b) if not is_zero_approx(b) else 0.0
		"min":
			return minf(float(_in(id, "a")), float(_in(id, "b")))
		"max":
			return maxf(float(_in(id, "a")), float(_in(id, "b")))
		"abs":
			return absf(float(_in(id, "a")))
		"round":
			return int(roundf(float(_in(id, "a"))))
		"clamp":
			return clampf(float(_in(id, "valor")), float(_in(id, "min")), float(_in(id, "max")))
		"lerp":
			return lerpf(float(_in(id, "a")), float(_in(id, "b")), float(_in(id, "t")))
		"random_float":
			return randf_range(float(_in(id, "min")), float(_in(id, "max")))
		"random_int":
			return randi_range(int(_in(id, "min")), int(_in(id, "max")))
		"sin":
			return sin(deg_to_rad(float(_in(id, "a"))))
		"cos":
			return cos(deg_to_rad(float(_in(id, "a"))))
		"pow":
			return pow(float(_in(id, "a")), float(_in(id, "b")))
		"sqrt":
			return sqrt(maxf(float(_in(id, "a")), 0.0))
		"floor":
			return int(floorf(float(_in(id, "a"))))
		"ceil":
			return int(ceilf(float(_in(id, "a"))))
		"sign":
			return signf(float(_in(id, "a")))
		"map_range":
			var in_a := float(_in(id, "in_min"))
			var in_b := float(_in(id, "in_max"))
			var t := 0.0 if is_equal_approx(in_a, in_b) else clampf(inverse_lerp(in_a, in_b, float(_in(id, "valor"))), 0.0, 1.0)
			return lerpf(float(_in(id, "out_min")), float(_in(id, "out_max")), t)
		"in_range":
			var v := float(_in(id, "valor"))
			return v >= float(_in(id, "min")) and v <= float(_in(id, "max"))
		"nearly_equal":
			return absf(float(_in(id, "a")) - float(_in(id, "b"))) <= absf(float(_in(id, "tol")))
		"vec_lerp":
			return (_in(id, "a") as Vector3).lerp(_in(id, "b") as Vector3, float(_in(id, "t")))
		"vec_dot":
			return (_in(id, "a") as Vector3).dot(_in(id, "b") as Vector3)
		"str_contains":
			return str(_in(id, "a")).contains(str(_in(id, "b")))
		"str_length":
			return str(_in(id, "a")).length()
		"reroute":
			return _in(id, "v")
		"get_player":
			return NTUtil.player(self)
		"get_input_axis":
			var neg := StringName(str(p.get("negativo", "")))
			var pos := StringName(str(p.get("positivo", "")))
			var value := 0.0
			if InputMap.has_action(pos):
				value += Input.get_action_strength(pos)
			if InputMap.has_action(neg):
				value -= Input.get_action_strength(neg)
			return value
		"get_var_on":
			var other := _runner_of(_in(id, "alvo"))
			return other.call("get_var", str(_in(id, "nome"))) if other else null
		"get_distance_to":
			var a = _in(id, "a")
			var b = _in(id, "b")
			if not a is Node3D:
				a = c
			if a is Node3D and b is Node3D and is_instance_valid(a) and is_instance_valid(b):
				return (a as Node3D).global_position.distance_to((b as Node3D).global_position)
			return 0.0
		"to_float":
			return NTBehaviorLibrary.convert_to(_in(id, "valor"), "float")
		"to_int":
			return NTBehaviorLibrary.convert_to(_in(id, "valor"), "int")
		"eq":
			return _equal(_in(id, "a"), _in(id, "b"))
		"neq":
			return not _equal(_in(id, "a"), _in(id, "b"))
		"gt":
			return float(_in(id, "a")) > float(_in(id, "b"))
		"lt":
			return float(_in(id, "a")) < float(_in(id, "b"))
		"gte":
			return float(_in(id, "a")) >= float(_in(id, "b"))
		"lte":
			return float(_in(id, "a")) <= float(_in(id, "b"))
		"and":
			return bool(_in(id, "a")) and bool(_in(id, "b"))
		"or":
			return bool(_in(id, "a")) or bool(_in(id, "b"))
		"xor":
			return bool(_in(id, "a")) != bool(_in(id, "b"))
		"not":
			return not bool(_in(id, "a"))
		"select":
			return _in(id, "a") if bool(_in(id, "condicao")) else _in(id, "b")
		"make_vec":
			return Vector3(float(_in(id, "x")), float(_in(id, "y")), float(_in(id, "z")))
		"break_vec":
			var v: Vector3 = _in(id, "v")
			return {"x": v.x, "y": v.y, "z": v.z}.get(out_name, 0.0)
		"vec_add":
			return (_in(id, "a") as Vector3) + (_in(id, "b") as Vector3)
		"vec_sub":
			return (_in(id, "a") as Vector3) - (_in(id, "b") as Vector3)
		"vec_scale":
			return (_in(id, "v") as Vector3) * float(_in(id, "s"))
		"vec_length":
			return (_in(id, "v") as Vector3).length()
		"vec_distance":
			return (_in(id, "a") as Vector3).distance_to(_in(id, "b") as Vector3)
		"vec_normalize":
			return (_in(id, "v") as Vector3).normalized()
		"make_rot":
			return Vector3(float(_in(id, "pitch")), float(_in(id, "yaw")), float(_in(id, "roll")))
		"break_rot":
			var r: Vector3 = _in(id, "r")
			return {"pitch": r.x, "yaw": r.y, "roll": r.z}.get(out_name, 0.0)
		"rot_to_dir":
			var r: Vector3 = _in(id, "r")
			return _rot_basis(r) * Vector3.FORWARD
		"make_transform":
			var b := _rot_basis(_in(id, "rotacao")) * Basis.from_scale(_in(id, "escala") as Vector3)
			return Transform3D(b, _in(id, "posicao") as Vector3)
		"break_transform":
			var t: Transform3D = _in(id, "t")
			match out_name:
				"posicao":
					return t.origin
				"rotacao":
					var e := t.basis.orthonormalized().get_euler()
					return Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z))
				"escala":
					return t.basis.get_scale()
		"make_array":
			var all := [_in(id, "a"), _in(id, "b"), _in(id, "c"), _in(id, "d")]
			return all.slice(0, clampi(int(p.get("quantos", 4)), 0, 4))
		"array_length":
			return (_in(id, "lista") as Array).size()
		"array_get":
			var arr: Array = _in(id, "lista")
			var i := int(_in(id, "indice"))
			return arr[i] if i >= 0 and i < arr.size() else null
		"array_contains":
			return (_in(id, "lista") as Array).has(_in(id, "item"))
		"append":
			return str(_in(id, "a")) + str(_in(id, "b"))
		"to_string":
			return str(_in(id, "valor"))
		"to_name":
			return StringName(str(_in(id, "valor")))
		"to_text":
			return tr(str(_in(id, "valor")))
		"format_text":
			return str(_in(id, "formato")).format([_in(id, "a"), _in(id, "b")])
		"self":
			return c
		"get_velocity":
			return (c as CharacterBody3D).velocity if c is CharacterBody3D else Vector3.ZERO
		"get_speed":
			if c is CharacterBody3D:
				var vel := (c as CharacterBody3D).velocity
				return Vector2(vel.x, vel.z).length()
			return 0.0
		"get_position":
			return (c as Node3D).global_position if c is Node3D else Vector3.ZERO
		"get_rotation":
			var node3 = c.get("visual_root") if c else null
			if not node3 is Node3D:
				node3 = c
			return (node3 as Node3D).global_rotation_degrees if node3 is Node3D else Vector3.ZERO
		"get_transform":
			return (c as Node3D).global_transform if c is Node3D else Transform3D.IDENTITY
		"is_on_floor":
			return c is CharacterBody3D and (c as CharacterBody3D).is_on_floor()
		"is_falling":
			return c is CharacterBody3D and not (c as CharacterBody3D).is_on_floor() and (c as CharacterBody3D).velocity.y < 0.0
		"is_crouching":
			return c != null and c.has_method("is_crouching") and bool(c.call("is_crouching"))
		"is_hidden":
			return c != null and bool(c.get("is_hidden"))
		"get_state":
			var st = c.get("state") if c else null
			return _state_name(int(st)) if st != null else ""
		"is_action_pressed":
			var act := StringName(str(p.get("acao", "")))
			return InputMap.has_action(act) and Input.is_action_pressed(act)
		"get_move_input":
			if c and c.has_method("get_move_axis"):
				var axis: Vector2 = c.call("get_move_axis")
				match out_name:
					"axis_x":
						return axis.x
					"axis_y":
						return axis.y
					"direction":
						return c.call("axis_to_world", axis)
			return 0.0 if out_name != "direction" else Vector3.ZERO
		"is_moving":
			return c != null and c.has_method("is_moving") and bool(c.call("is_moving"))
		"is_running":
			return c != null and c.has_method("is_running") and bool(c.call("is_running"))
		"is_hanging":
			return c != null and c.has_method("is_hanging") and bool(c.call("is_hanging"))
		"get_ledge_point":
			return c.call("get_ledge_point") if c and c.has_method("get_ledge_point") else Vector3.ZERO
		"is_pushing":
			return c != null and bool(c.get("is_pushing"))
		"is_pulling":
			return c != null and bool(c.get("is_pulling"))
		"get_grabbed_object":
			return c.get("grabbed_object") if c else null
		"get_material_slot_count":
			return int(c.call("get_material_slot_count")) if c and c.has_method("get_material_slot_count") else 0
		"get_facing":
			var f = c.get("facing") if c else null
			return f if f is Vector3 else Vector3.FORWARD
		"get_anim_state":
			return str(c.call("get_anim_state_name")) if c and c.has_method("get_anim_state_name") else ""
		"get_node":
			return _resolve_target(_in(id, "caminho"))
		"is_valid":
			var o = _in(id, "alvo")
			return o is Object and is_instance_valid(o)
		"get_property":
			var t := _resolve_target(_in(id, "alvo"))
			return t.get_indexed(NodePath(str(_in(id, "propriedade")))) if t else null
	return null


## Actions (exec nodes). Returns values for the data outputs.
func _do_action(id: String, type: String, p: Dictionary) -> Dictionary:
	var c := character
	match type:
		"jump":
			if c is CharacterBody3D:
				(c as CharacterBody3D).velocity.y = float(_in(id, "forca"))
		"set_speed":
			for pair in [["andar", "walk_speed"], ["correr", "run_speed"], ["agachado", "crouch_speed"]]:
				var v := float(_in(id, pair[0]))
				if v >= 0.0 and pair[1] in c:
					c.set(pair[1], v)
		"add_movement_input":
			if c and c.has_method("add_movement_input"):
				c.call("add_movement_input", _in(id, "direction"), float(_in(id, "scale")))
		"add_movement_axis":
			if c and c.has_method("add_movement_axis"):
				c.call("add_movement_axis", float(_in(id, "axis_x")), float(_in(id, "axis_y")))
		"request_jump":
			if c and c.has_method("request_jump"):
				c.call("request_jump")
		"set_running":
			if c and c.has_method("set_running"):
				c.call("set_running", bool(_in(id, "running")))
		"set_crouching":
			if c and c.has_method("set_crouching"):
				c.call("set_crouching", bool(_in(id, "crouching")))
		"launch_character":
			if c and c.has_method("launch"):
				c.call("launch", _in(id, "velocity"), bool(_in(id, "override_xy")), bool(_in(id, "override_z")))
			elif c is CharacterBody3D:
				(c as CharacterBody3D).velocity += _in(id, "velocity")
		"set_velocity":
			if c is CharacterBody3D:
				(c as CharacterBody3D).velocity = _in(id, "velocity")
		"stop_movement":
			if c and c.has_method("stop_movement"):
				c.call("stop_movement")
			elif c is CharacterBody3D:
				(c as CharacterBody3D).velocity = Vector3.ZERO
		"face_direction":
			if c and c.has_method("face_direction"):
				c.call("face_direction", _in(id, "direction"), bool(_in(id, "instant")))
		"climb_up":
			if c and c.has_method("climb_up"):
				c.call("climb_up")
		"drop_ledge":
			if c and c.has_method("drop_ledge"):
				c.call("drop_ledge")
		"try_grab_ledge":
			if c and c.has_method("try_grab_ledge"):
				c.call("try_grab_ledge")
		"set_grabbing":
			if c and c.has_method("set_grabbing"):
				c.call("set_grabbing", bool(_in(id, "grabbing")))
		"set_material_slot":
			if c and c.has_method("set_material_slot"):
				var m = p.get("material")
				c.call("set_material_slot", int(_in(id, "slot")), m if m is Material else null)
		"set_material_color":
			if c and c.has_method("set_material_slot_color"):
				var rgb: Vector3 = _in(id, "rgb")
				c.call("set_material_slot_color", int(_in(id, "slot")), Color(rgb.x, rgb.y, rgb.z, float(_in(id, "alpha"))))
		"set_builtin_input":
			if c and "use_builtin_input" in c:
				c.set("use_builtin_input", bool(_in(id, "enabled")))
		"set_gravity":
			if c and "gravity_multiplier" in c:
				c.set("gravity_multiplier", float(_in(id, "up")))
				c.set("fall_gravity_multiplier", float(_in(id, "down")))
		"set_position":
			if c is Node3D:
				(c as Node3D).global_position = _in(id, "posicao")
		"set_transform":
			if c is Node3D:
				(c as Node3D).global_transform = _in(id, "t")
		"set_hidden":
			if c and c.has_method("set_hide_source"):
				c.call("set_hide_source", self, bool(_in(id, "escondido")))
		"input_enable":
			if c and "input_enabled" in c:
				c.set("input_enabled", bool(_in(id, "ligado")))
		"set_respawn":
			var g = NTUtil.game(self)
			if g and c is Node3D:
				g.set_respawn_point((c as Node3D).global_transform, StringName(str(c.name)))
				var slot := int(_in(id, "salvar_jogo"))
				if slot >= 0:
					g.save_game(slot)
		"kill":
			var g = NTUtil.game(self)
			if g:
				g.kill_player(StringName(str(_in(id, "motivo"))))
			elif c and c.has_method("die"):
				c.call("die")
		"anim_play_state":
			if c and c.has_method("play_anim_state"):
				c.call("play_anim_state", str(_in(id, "nome")))
		"anim_stop_state":
			if c and c.has_method("stop_anim_state"):
				c.call("stop_anim_state", str(_in(id, "nome")))
		"play_anim":
			var ap = c.get("animation_player") if c else null
			var anim := StringName(str(_in(id, "animacao")))
			if ap is AnimationPlayer and (ap as AnimationPlayer).has_animation(anim):
				(ap as AnimationPlayer).play(anim, float(_in(id, "mistura")))
		"set_anim_speed":
			var ap = c.get("animation_player") if c else null
			if ap is AnimationPlayer:
				(ap as AnimationPlayer).speed_scale = float(_in(id, "velocidade"))
		"socket_attach":
			var scene = p.get("cena")
			if scene is PackedScene and c and c.has_method("attach_to_socket"):
				return {"objeto": c.call("attach_to_socket", str(_in(id, "socket")), scene)}
		"socket_detach":
			if c and c.has_method("detach_from_socket"):
				c.call("detach_from_socket", str(_in(id, "socket")))
		"shake":
			get_tree().call_group(NTUtil.GROUP_CAMERA, "shake", float(_in(id, "forca")))
		"camera_shake_toggle":
			var on := bool(_in(id, "ligado"))
			if bool(_in(id, "global")):
				CSCamera.set_shake_globally(on)
			else:
				get_tree().set_group(NTUtil.GROUP_CAMERA, "shake_enabled", on)
			if not on:
				get_tree().call_group(NTUtil.GROUP_CAMERA, "stop_shake")
		"stop_shake":
			get_tree().call_group(NTUtil.GROUP_CAMERA, "stop_shake")
		"camera_focus":
			var t := _resolve_target(_in(id, "alvo"))
			if t is Node3D:
				get_tree().call_group(NTUtil.GROUP_CAMERA, "focus_on", t, float(_in(id, "duracao")), float(_in(id, "forca")))
		"camera_release":
			get_tree().call_group(NTUtil.GROUP_CAMERA, "release_focus")
		"camera_framing":
			get_tree().call_group(NTUtil.GROUP_CAMERA, "set_framing", _in(id, "distancia"), _in(id, "olhar"),
				float(_in(id, "fov")), float(_in(id, "velocidade")))
		"camera_framing_reset":
			get_tree().call_group(NTUtil.GROUP_CAMERA, "reset_framing", float(_in(id, "velocidade")))
		"print":
			var text := _format(str(_in(id, "texto")))
			print(text)
			if bool(_in(id, "na_tela")):
				_show_message(text, float(_in(id, "duracao")))
		"noise":
			if c is Node3D:
				NTUtil.emit_noise(c, (c as Node3D).global_position, float(_in(id, "raio")))
		"play_sound":
			_play_sound(p.get("som"), float(_in(id, "volume")), float(_in(id, "variacao")))
		"spawn_scene":
			return {"objeto": _spawn_scene(p.get("cena"), _in(id, "deslocamento"), bool(_in(id, "preso")))}
		"set_property":
			var t := _resolve_target(_in(id, "alvo"))
			if t:
				t.set_indexed(NodePath(str(_in(id, "propriedade"))), _in(id, "valor"))
		"call_method":
			var t := _resolve_target(_in(id, "alvo"))
			var m := str(_in(id, "funcao"))
			if t and t.has_method(m):
				var arg = _in(id, "argumento")
				var res = t.call(m) if arg == null or str(arg) == "" else t.call(m, arg)
				return {"resultado": res}
		"set_var_on":
			var other := _runner_of(_in(id, "alvo"))
			if other:
				other.call("set_var", str(_in(id, "nome")), _in(id, "valor"))
		"destroy_node":
			var t = _in(id, "alvo")
			if t is Node and is_instance_valid(t) and t != get_tree().root:
				(t as Node).queue_free()
		"set_visible":
			var t := _resolve_target(_in(id, "alvo"))
			if t and "visible" in t:
				t.set("visible", bool(_in(id, "visivel")))
	return {}


# --- Ready-made conditions ("Quick Condition" node) --------------------------

func _check_condition(p: Dictionary) -> bool:
	var c := character
	var cond := str(p.get("condicao", ""))
	cond = NTBehaviorLibrary.LEGACY_CONDITIONS.get(cond, cond)
	match cond:
		"is on floor":
			return c is CharacterBody3D and (c as CharacterBody3D).is_on_floor()
		"is crouching":
			return c.has_method("is_crouching") and bool(c.call("is_crouching"))
		"is hidden":
			return bool(c.get("is_hidden"))
		"is running":
			return _state_name(int(c.get("state") if c.get("state") != null else -1)) == "RUN"
		"animation state is":
			return c.has_method("get_anim_state_name") and str(c.call("get_anim_state_name")) == str(p.get("valor", ""))
		"state is":
			var st = c.get("state")
			return st != null and _state_name(int(st)) == str(p.get("valor", "")).strip_edges().to_upper()
		"flag is on":
			var g = NTUtil.game(self)
			return g != null and bool(g.get_flag(StringName(str(p.get("nome", "")))))
		"variable":
			return _compare(variables.get(str(p.get("nome", ""))), str(p.get("operador", "==")), NTBehaviorLibrary.parse_value(p.get("valor", "")))
		"chance %":
			return randf() * 100.0 < float(NTBehaviorLibrary.parse_value(p.get("valor", "50")))
	return false


func _compare(a: Variant, op: String, b: Variant) -> bool:
	var numeric := (typeof(a) in [TYPE_INT, TYPE_FLOAT]) and (typeof(b) in [TYPE_INT, TYPE_FLOAT])
	if numeric:
		var x := float(a)
		var y := float(b)
		match op:
			"==": return is_equal_approx(x, y)
			"!=": return not is_equal_approx(x, y)
			">": return x > y
			"<": return x < y
			">=": return x >= y
			"<=": return x <= y
	match op:
		"==": return str(a) == str(b)
		"!=": return str(a) != str(b)
	return false


func _equal(a: Variant, b: Variant) -> bool:
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return is_equal_approx(float(a), float(b))
	if typeof(a) == typeof(b):
		return a == b
	return str(a) == str(b)


# --- Util --------------------------------------------------------------------

## Rotator (degrees: pitch, yaw, roll) -> Basis.
func _rot_basis(r: Variant) -> Basis:
	var v := NTBehaviorLibrary.parse_vector3(r)
	return Basis.from_euler(Vector3(deg_to_rad(v.x), deg_to_rad(v.y), deg_to_rad(v.z)))


## Accepts a node (Object Reference) or a text path. Empty = character.
func _resolve_target(v: Variant) -> Node:
	if v is Node:
		return v if is_instance_valid(v) else null
	var path := str(v) if v != null else ""
	if path == "":
		return character
	var n := character.get_node_or_null(NodePath(path)) if character else null
	if n == null and get_tree().current_scene:
		n = get_tree().current_scene.get_node_or_null(NodePath(path))
	return n


func _debug_notify(id: String) -> void:
	if not EngineDebugger.is_active():
		return
	var scene := get_tree().current_scene
	var rel := str(scene.get_path_to(self)) if scene and (scene == self or scene.is_ancestor_of(self)) else str(get_path())
	EngineDebugger.send_message("nt_behavior:exec", [rel, id])


func _play_sound(stream: Variant, volume: float, variation: float) -> void:
	if not stream is AudioStream or not character is Node3D:
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = volume
	player.pitch_scale = 1.0 + randf_range(-variation, variation)
	character.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


func _spawn_scene(scene: Variant, offset_v: Variant, attached: bool) -> Node:
	if not scene is PackedScene:
		return null
	var inst: Node = (scene as PackedScene).instantiate()
	var offset := NTBehaviorLibrary.parse_vector3(offset_v)
	if attached:
		character.add_child(inst)
		if inst is Node3D:
			(inst as Node3D).position = offset
	else:
		var parent: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
		parent.add_child(inst)
		if inst is Node3D and character is Node3D:
			(inst as Node3D).global_position = (character as Node3D).global_transform * offset
	return inst


func _format(text: String) -> String:
	for k in variables:
		text = text.replace("{%s}" % k, str(variables[k]))
	return text


func _show_message(text: String, duration: float) -> void:
	if _msg_layer == null:
		_msg_layer = CanvasLayer.new()
		_msg_layer.layer = 90
		add_child(_msg_layer)
		_msg_box = VBoxContainer.new()
		_msg_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_msg_box.position = Vector2(-300, -140)
		_msg_box.custom_minimum_size = Vector2(600, 0)
		_msg_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_msg_layer.add_child(_msg_box)
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 22)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	_msg_box.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(max(duration, 0.1))
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)


func _state_name(s: int) -> String:
	var keys := CharacterSystem.State.keys()
	return keys[s] if s >= 0 and s < keys.size() else ""

class_name NTBehaviorRunner
extends Node
## Executa um NTBehaviorGraph durante o jogo. Coloque como filho do personagem
## (ou de qualquer nó) e selecione-o para editar o grafo no painel "Comportamento".

signal event_received(event_name: StringName)
signal node_executed(node_id: String, type: String)

const GROUP := &"nt_behavior"
const MAX_STEPS_PER_FRAME := 2000

@export var graph: NTBehaviorGraph
## Nó controlado pelo grafo. Se vazio, usa o nó pai.
@export var character: Node
@export var enabled := true
## Escreve no Output cada bloco executado (para depurar).
@export var debug_log := false

var variables: Dictionary = {}

var _nodes := {}          # id -> dict
var _outs := {}           # id -> {porta: [ids]}
var _events := {}         # tipo -> [dict]
var _timers := {}         # id -> tempo acumulado
var _done_once := {}
var _steps := 0
var _msg_layer: CanvasLayer
var _msg_box: VBoxContainer


func _ready() -> void:
	add_to_group(GROUP)
	if character == null:
		character = get_parent()
	_build()
	_connect_character_signals()
	set_process(_events.has("on_update") or _events.has("on_timer"))
	_fire.call_deferred("on_start")


func _build() -> void:
	_nodes.clear()
	_outs.clear()
	_events.clear()
	if graph == null:
		return
	variables = graph.variables.duplicate(true)
	for n in graph.nodes:
		var id: String = str(n.get("id", ""))
		_nodes[id] = n
		var type: String = str(n.get("type", ""))
		if NTBehaviorLibrary.get_def(type).get("kind", "") == NTBehaviorLibrary.KIND_EVENT:
			if not _events.has(type):
				_events[type] = []
			_events[type].append(n)
	for c in graph.connections:
		var from: String = str(c.get("from", ""))
		var port: int = int(c.get("from_port", 0))
		if not _outs.has(from):
			_outs[from] = {}
		if not _outs[from].has(port):
			_outs[from][port] = []
		_outs[from][port].append(str(c.get("to", "")))


func _connect_character_signals() -> void:
	if character == null:
		return
	_try_connect("jumped", func(): _fire("on_jump"))
	_try_connect("landed", func(speed: float): _fire("on_landed", {"speed": speed}))
	_try_connect("footstep", func(_running: bool): _fire("on_footstep"))
	_try_connect("died", func(): _fire("on_death"))
	_try_connect("respawned", func(): _fire("on_respawn"))
	_try_connect("hidden_changed", func(h: bool): _fire("on_hidden" if h else "on_unhidden"))
	_try_connect("state_changed", func(_old: int, new_state: int): _fire("on_state", {"state": new_state}))
	_try_connect("anim_state_changed", func(_old: String, new_name: String): _fire("on_anim_state", {"anim": new_name}))


func _try_connect(sig: String, cb: Callable) -> void:
	if character.has_signal(sig):
		character.connect(sig, cb)


func _process(delta: float) -> void:
	_steps = 0
	if not enabled:
		return
	_fire("on_update")
	for n in _events.get("on_timer", []):
		var id: String = n.id
		_timers[id] = float(_timers.get(id, 0.0)) + delta
		var interval: float = max(float(n.params.get("intervalo", 1.0)), 0.01)
		if _timers[id] >= interval:
			_timers[id] -= interval
			_run_outputs(id, 0)


func _physics_process(_delta: float) -> void:
	_steps = 0


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or event.is_echo():
		return
	for n in _events.get("on_action_pressed", []):
		var act := StringName(str(n.params.get("acao", "")))
		if InputMap.has_action(act) and event.is_action_pressed(act):
			_run_outputs(n.id, 0)
	for n in _events.get("on_action_released", []):
		var act := StringName(str(n.params.get("acao", "")))
		if InputMap.has_action(act) and event.is_action_released(act):
			_run_outputs(n.id, 0)


# --- API pública -------------------------------------------------------------

## Dispara os blocos "Ao Receber Evento" com este nome.
func send_event(event_name: StringName) -> void:
	event_received.emit(event_name)
	for n in _events.get("on_custom", []):
		if StringName(str(n.params.get("nome", ""))) == event_name:
			_run_outputs(n.id, 0)


func get_var(var_name: String, default: Variant = null) -> Variant:
	return variables.get(var_name, default)


func set_var(var_name: String, value: Variant) -> void:
	variables[var_name] = value


## Recarrega o grafo (útil se ele for trocado em tempo de jogo).
func reload() -> void:
	_build()
	set_process(_events.has("on_update") or _events.has("on_timer"))


# --- Execução ----------------------------------------------------------------

func _fire(type: String, info: Dictionary = {}) -> void:
	if not enabled:
		return
	for n in _events.get(type, []):
		var p: Dictionary = n.params
		match type:
			"on_landed":
				if float(info.get("speed", 0.0)) < float(p.get("queda_min", 0.0)):
					continue
			"on_anim_state":
				var want_anim: String = str(p.get("nome", ""))
				if want_anim != "" and want_anim != str(info.get("anim", "")):
					continue
			"on_state":
				var want: String = str(p.get("estado", "qualquer"))
				if want != "qualquer" and _state_name(int(info.get("state", -1))) != want:
					continue
		_run_outputs(n.id, 0)


func _run_outputs(id: String, port: int) -> void:
	if not _outs.has(id) or not _outs[id].has(port):
		return
	for to_id in _outs[id][port]:
		_exec(to_id)


func _exec(id: String) -> void:
	if not _nodes.has(id) or not is_inside_tree():
		return
	_steps += 1
	if _steps > MAX_STEPS_PER_FRAME:
		if _steps == MAX_STEPS_PER_FRAME + 1:
			push_error("NTBehaviorRunner: muitos blocos executados num único quadro (laço infinito?). Verifique o grafo de '%s'." % character.name)
		return
	var n: Dictionary = _nodes[id]
	var type: String = n.type
	var p: Dictionary = n.params
	if debug_log:
		print("[Comportamento] ", NTBehaviorLibrary.get_def(type).get("title", type), " (", id, ")")
	node_executed.emit(id, type)
	_debug_notify(id)

	match type:
		"branch":
			_run_outputs(id, 0 if _check_condition(p) else 1)
			return
		"wait":
			await get_tree().create_timer(max(float(p.get("segundos", 1.0)), 0.0)).timeout
			if not is_inside_tree():
				return
		"sequence":
			for port in 3:
				_run_outputs(id, port)
			return
		"do_once":
			if _done_once.has(id):
				return
			_done_once[id] = true
		"random":
			_run_outputs(id, 0 if randf() * 100.0 < float(p.get("chance_a", 50.0)) else 1)
			return
		_:
			_do_action(type, p)
	_run_outputs(id, 0)


## Avisa o editor (quando o jogo roda pelo Godot) qual bloco executou,
## para ele acender no painel Comportamento.
func _debug_notify(id: String) -> void:
	if not EngineDebugger.is_active():
		return
	var scene := get_tree().current_scene
	var rel := str(scene.get_path_to(self)) if scene and (scene == self or scene.is_ancestor_of(self)) else str(get_path())
	EngineDebugger.send_message("nt_behavior:exec", [rel, id])


func _check_condition(p: Dictionary) -> bool:
	var c := character
	match str(p.get("condicao", "")):
		"está no chão":
			return c is CharacterBody3D and (c as CharacterBody3D).is_on_floor()
		"está agachado":
			return c.has_method("is_crouching") and bool(c.call("is_crouching"))
		"está escondido":
			return bool(c.get("is_hidden"))
		"está correndo":
			return _state_name(int(c.get("state") if c.get("state") != null else -1)) == "RUN"
		"animação atual é":
			return c.has_method("get_anim_state_name") and str(c.call("get_anim_state_name")) == str(p.get("valor", ""))
		"estado é":
			var st = c.get("state")
			return st != null and _state_name(int(st)) == str(p.get("valor", "")).strip_edges().to_upper()
		"flag ligada":
			var g = NTUtil.game(self)
			return g != null and bool(g.get_flag(StringName(str(p.get("nome", "")))))
		"variável":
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


func _do_action(type: String, p: Dictionary) -> void:
	var c := character
	match type:
		"jump":
			if c is CharacterBody3D:
				(c as CharacterBody3D).velocity.y = float(p.get("forca", 4.6))
		"set_speed":
			for pair in [["andar", "walk_speed"], ["correr", "run_speed"], ["agachado", "crouch_speed"]]:
				var v := float(p.get(pair[0], -1.0))
				if v >= 0.0 and pair[1] in c:
					c.set(pair[1], v)
		"input_enable":
			if "input_enabled" in c:
				c.set("input_enabled", bool(p.get("ligado", true)))
		"play_anim":
			var ap = c.get("animation_player")
			if ap == null:
				ap = c.find_child("AnimationPlayer", true, false)
			var anim := StringName(str(p.get("animacao", "")))
			if ap is AnimationPlayer and (ap as AnimationPlayer).has_animation(anim):
				(ap as AnimationPlayer).play(anim, float(p.get("mistura", 0.15)))
		"kill":
			var g = NTUtil.game(self)
			if g:
				g.kill_player(StringName(str(p.get("motivo", "grafo"))))
			elif c.has_method("die"):
				c.call("die")
		"noise":
			if c is Node3D:
				NTUtil.emit_noise(c, (c as Node3D).global_position, float(p.get("raio", 5.0)))
		"shake":
			get_tree().call_group(NTUtil.GROUP_CAMERA, "shake", float(p.get("forca", 0.4)))
		"camera_focus":
			var t := _target(str(p.get("alvo", "")))
			if t is Node3D:
				get_tree().call_group(NTUtil.GROUP_CAMERA, "focus_on", t, float(p.get("duracao", 2.0)), float(p.get("forca", 1.0)))
		"camera_framing":
			get_tree().call_group(NTUtil.GROUP_CAMERA, "set_framing",
				NTBehaviorLibrary.parse_vector3(p.get("distancia", "0, 1.5, 5")),
				NTBehaviorLibrary.parse_vector3(p.get("olhar", "0, 0.6, 0")),
				float(p.get("fov", 0.0)), float(p.get("velocidade", 1.5)))
		"camera_framing_reset":
			get_tree().call_group(NTUtil.GROUP_CAMERA, "reset_framing", float(p.get("velocidade", 1.5)))
		"set_respawn":
			var g = NTUtil.game(self)
			if g and c is Node3D:
				g.set_respawn_point((c as Node3D).global_transform, StringName(str(c.name)))
				var slot := int(p.get("salvar_jogo", -1))
				if slot >= 0:
					g.save_game(slot)
		"anim_play_state":
			if c.has_method("play_anim_state"):
				c.call("play_anim_state", str(p.get("nome", "")))
		"anim_stop_state":
			if c.has_method("stop_anim_state"):
				c.call("stop_anim_state", str(p.get("nome", "")))
		"socket_attach":
			var scene = p.get("cena")
			if scene is PackedScene and c.has_method("attach_to_socket"):
				c.call("attach_to_socket", str(p.get("socket", "")), scene)
		"socket_detach":
			if c.has_method("detach_from_socket"):
				c.call("detach_from_socket", str(p.get("socket", "")))
		"camera_release":
			get_tree().call_group(NTUtil.GROUP_CAMERA, "release_focus")
		"camera_shake_toggle":
			var on := bool(p.get("ligado", true))
			if bool(p.get("global", true)):
				CSCamera.set_shake_globally(on)
			else:
				get_tree().set_group(NTUtil.GROUP_CAMERA, "shake_enabled", on)
			if not on:
				get_tree().call_group(NTUtil.GROUP_CAMERA, "stop_shake")
		"stop_shake":
			get_tree().call_group(NTUtil.GROUP_CAMERA, "stop_shake")
		"play_sound":
			_play_sound(p)
		"spawn_scene":
			_spawn_scene(p)
		"print":
			var text := _format(str(p.get("texto", "")))
			print(text)
			if bool(p.get("na_tela", true)):
				_show_message(text, float(p.get("duracao", 2.0)))
		"set_flag":
			var g = NTUtil.game(self)
			if g:
				g.set_flag(StringName(str(p.get("nome", ""))), bool(p.get("valor", true)))
		"set_var":
			variables[str(p.get("nome", ""))] = NTBehaviorLibrary.parse_value(p.get("valor", ""))
		"add_var":
			var key := str(p.get("nome", ""))
			var cur = variables.get(key, 0)
			if typeof(cur) not in [TYPE_INT, TYPE_FLOAT]:
				cur = 0
			var amount := float(p.get("quantia", 1.0))
			if typeof(cur) == TYPE_INT and is_equal_approx(amount, roundf(amount)):
				variables[key] = int(cur) + int(amount)
			else:
				variables[key] = float(cur) + amount
		"emit_event":
			var ev := StringName(str(p.get("nome", "")))
			if bool(p.get("global", false)):
				get_tree().call_group(GROUP, "send_event", ev)
			else:
				send_event(ev)
		"set_property":
			var t := _target(str(p.get("alvo", "")))
			if t:
				t.set_indexed(NodePath(str(p.get("propriedade", ""))), NTBehaviorLibrary.parse_value(p.get("valor", "")))
		"call_method":
			var t := _target(str(p.get("alvo", "")))
			var m := str(p.get("funcao", ""))
			if t and t.has_method(m):
				var arg := str(p.get("argumento", ""))
				if arg == "":
					t.call(m)
				else:
					t.call(m, NTBehaviorLibrary.parse_value(arg))
		"set_visible":
			var t := _target(str(p.get("alvo", "")))
			if t and "visible" in t:
				t.set("visible", bool(p.get("visivel", true)))


func _target(path: String) -> Node:
	if path == "":
		return character
	return character.get_node_or_null(NodePath(path))


func _play_sound(p: Dictionary) -> void:
	var stream = p.get("som")
	if not stream is AudioStream:
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = float(p.get("volume", 0.0))
	var variation := float(p.get("variacao", 0.0))
	player.pitch_scale = 1.0 + randf_range(-variation, variation)
	character.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


func _spawn_scene(p: Dictionary) -> void:
	var scene = p.get("cena")
	if not scene is PackedScene:
		return
	var inst: Node = (scene as PackedScene).instantiate()
	var offset := NTBehaviorLibrary.parse_vector3(p.get("deslocamento", "0,0,0"))
	if bool(p.get("preso", false)):
		character.add_child(inst)
		if inst is Node3D:
			(inst as Node3D).position = offset
	else:
		var parent: Node = get_tree().current_scene if get_tree().current_scene else get_tree().root
		parent.add_child(inst)
		if inst is Node3D and character is Node3D:
			(inst as Node3D).global_position = (character as Node3D).global_transform * offset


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

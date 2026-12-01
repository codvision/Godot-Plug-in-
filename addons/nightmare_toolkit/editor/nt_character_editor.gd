@tool
extends Window
## Janela "Configurador de Personagem": abre com 2 cliques num CharacterSystem.
## Esquerda: componentes. Centro: visualização 3D e Comportamento (blocos).
## Direita: detalhes. Toda alteração vai direto para o nó (com desfazer).

const Builder := preload("res://addons/nightmare_toolkit/editor/nt_character_builder.gd")
const GraphEditorScript := preload("res://addons/nightmare_toolkit/editor/nt_graph_editor.gd")

const STATES := ["IDLE", "WALK", "RUN", "CROUCH", "AIR", "HANG", "CLIMB", "DEAD"]
const STATE_LABELS := {
	"IDLE": "Parado", "WALK": "Andando", "RUN": "Correndo", "CROUCH": "Agachado",
	"AIR": "No ar (pulo/queda)", "HANG": "Pendurado", "CLIMB": "Subindo", "DEAD": "Morto",
}

## [título, [[propriedade, rótulo, min, max, passo] ou [propriedade, rótulo] para sim/não]]
const FIELDS := [
	["Habilidades", [
		["can_run", "Pode correr"],
		["can_jump", "Pode pular"],
		["can_crouch", "Pode agachar"],
		["ledge_grab_enabled", "Pode agarrar bordas"],
		["allow_depth_movement", "Pode andar em profundidade (W/S)"],
		["makes_noise", "Faz barulho (inimigos ouvem)"],
	]],
	["Movimento", [
		["walk_speed", "Velocidade andando", 0.0, 20.0, 0.1],
		["run_speed", "Velocidade correndo", 0.0, 20.0, 0.1],
		["crouch_speed", "Velocidade agachado", 0.0, 10.0, 0.1],
		["acceleration", "Aceleração", 0.0, 100.0, 0.5],
		["deceleration", "Freio", 0.0, 100.0, 0.5],
		["air_control", "Controle no ar", 0.0, 1.0, 0.05],
		["turn_speed", "Rapidez para virar", 0.0, 50.0, 0.5],
		["depth_speed_scale", "Velocidade em profundidade", 0.0, 1.0, 0.05],
	]],
	["Pulo e queda", [
		["jump_velocity", "Força do pulo", 0.0, 20.0, 0.1],
		["gravity_multiplier", "Peso subindo", 0.1, 5.0, 0.05],
		["fall_gravity_multiplier", "Peso caindo", 0.1, 5.0, 0.05],
		["coyote_time", "Tolerância na beirada (s)", 0.0, 0.5, 0.01],
		["jump_buffer_time", "Pulo antecipado (s)", 0.0, 0.5, 0.01],
		["lethal_fall_speed", "Queda mortal (0 = nunca)", 0.0, 40.0, 0.5],
	]],
	["Agachar", [
		["crouch_height_scale", "Altura agachado", 0.2, 1.0, 0.05],
		["crouch_is_toggle", "Apertar uma vez para agachar"],
	]],
	["Bordas", [
		["ledge_max_height", "Altura máx. que alcança", 0.5, 4.0, 0.05],
		["hang_offset", "Altura das mãos", 0.3, 3.0, 0.05],
		["climb_time", "Tempo para subir (s)", 0.1, 3.0, 0.05],
	]],
	["Barulho (raio em metros)", [
		["walk_noise_radius", "Andando", 0.0, 30.0, 0.5],
		["run_noise_radius", "Correndo", 0.0, 30.0, 0.5],
		["crouch_noise_radius", "Agachado", 0.0, 30.0, 0.5],
		["land_noise_radius", "Aterrissando", 0.0, 30.0, 0.5],
		["walk_step_interval", "Ritmo dos passos andando (s)", 0.1, 2.0, 0.05],
		["run_step_interval", "Ritmo dos passos correndo (s)", 0.1, 2.0, 0.05],
	]],
	["Controles", [
		["input_enabled", "Controles ligados ao iniciar"],
		["camera_relative", "Direção segue a câmera"],
	]],
]

const SOUND_FIELDS := [
	["footstep_sound", "Passo"],
	["jump_sound", "Pulo"],
	["land_sound", "Aterrissar"],
	["death_sound", "Morte"],
]

const TIPS := {
	"can_run": "Desligado: o botão de correr não faz nada.",
	"ledge_grab_enabled": "Ao pular contra uma parede baixa, o personagem se pendura na borda.",
	"allow_depth_movement": "Permite andar para dentro/fora da tela com W/S.",
	"makes_noise": "Passos e quedas atraem inimigos que estejam perto.",
	"acceleration": "Quanto maior, mais rápido atinge a velocidade máxima.",
	"deceleration": "Quanto maior, mais rápido para ao soltar o botão.",
	"air_control": "0 = não controla no ar, 1 = controle total.",
	"turn_speed": "Rapidez com que o corpo gira para a direção do movimento.",
	"gravity_multiplier": "Gravidade enquanto sobe. Maior = pulo mais curto.",
	"fall_gravity_multiplier": "Gravidade enquanto cai. Maior = queda mais pesada.",
	"coyote_time": "Tempo que ainda dá para pular depois de sair da beirada.",
	"jump_buffer_time": "Se apertar pular um pouco antes de tocar o chão, o pulo acontece.",
	"lethal_fall_speed": "Velocidade de queda que mata. 0 desliga a morte por queda.",
	"crouch_height_scale": "Fração da altura normal quando agachado (0.6 = 60%).",
	"ledge_max_height": "Até que altura acima dos pés o personagem consegue agarrar.",
	"hang_offset": "Distância entre os pés e a borda quando pendurado.",
	"camera_relative": "Ligado: 'direita' é a direita da câmera. Desligado: eixo X do mundo (melhor para câmera lateral).",
	"shake_enabled": "Desligado: esta câmera nunca treme (sustos, inimigos, gatilhos).",
	"shake_intensity": "Multiplica a força de todos os tremores (0.5 = metade).",
	"follow_jumps": "Desligado: a câmera fica firme durante pulos e só muda quando o chão muda de altura.",
	"jump_follow_threshold": "Se o personagem subir mais que isso (escalando), a câmera acompanha.",
	"dead_zone_enabled": "O personagem anda um pouco no meio da tela antes da câmera se mover.",
	"crouch_distance": "Menor que 1 = câmera chega mais perto quando agachado.",
	"hidden_distance": "Menor que 1 = câmera chega mais perto quando escondido (tensão).",
	"run_fov_boost": "Abre um pouco a visão ao correr, dando sensação de velocidade.",
	"avoid_obstacles": "Se uma parede ficar entre a câmera e o personagem, a câmera se aproxima.",
	"update_in_physics": "Recomendado ligado. Desligue se notar tremidas em monitores de alta taxa.",
	"force_loop_animations": "Repete em loop as animações de parado/andando/correndo mesmo se o modelo não estiver com loop.",
}

## [chave, texto do botão]
const COMPONENTS := [
	["colisao", "Colisão"],
	["visual", "Visual"],
	["animacao", "Animações"],
	["camera", "Câmera"],
	["comportamento", "Comportamento"],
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


func _init() -> void:
	title = "Configurador de Personagem"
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

	# Barra superior
	var bar := HBoxContainer.new()
	outer.add_child(bar)
	_bar_btn(bar, "↶ Desfazer", _undo, "Desfaz a última alteração neste personagem")
	_bar_btn(bar, "↷ Refazer", _redo, "Refaz a alteração desfeita")
	bar.add_child(VSeparator.new())
	_bar_btn(bar, "💾 Salvar cena", _save_scene, "Salva a cena (Ctrl+S)")
	_bar_btn(bar, "▶ Testar cena", _play_scene, "Roda a cena atual para testar o personagem")
	bar.add_child(VSeparator.new())
	_bar_btn(bar, "↻ Atualizar", refresh_all, "Relê o personagem da cena")
	_bar_btn(bar, "Ver no Inspetor", _show_in_inspector, "Mostra todas as propriedades no Inspetor do Godot")
	_bar_btn(bar, "🎞 Animações e Sockets", _open_anim_editor, "Abre o Editor de Animações: estados de animação e sockets nos ossos")
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.modulate = Color(1, 1, 1, 0.6)
	_status.clip_text = true
	bar.add_child(_status)
	_bar_btn(bar, "Fechar", hide, "")

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(split)

	# Esquerda: componentes
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 260
	split.add_child(left)
	_section(left, "Componentes")
	_comp_tree = Tree.new()
	_comp_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_comp_tree.item_selected.connect(_on_comp_selected)
	_comp_tree.item_activated.connect(_on_comp_activated)
	_comp_tree.tooltip_text = "Clique: ver detalhes  ·  Clique 2 vezes: selecionar no editor"
	left.add_child(_comp_tree)
	_section(left, "Adicionar componente")
	_add_box = HFlowContainer.new()
	left.add_child(_add_box)
	_section(left, "Modelo 3D")
	var model_btn := Button.new()
	model_btn.text = "Trocar Modelo 3D (.glb, .fbx...)"
	model_btn.tooltip_text = "Substitui o boneco provisório pelo seu modelo. Animações do modelo são conectadas sozinhas."
	model_btn.pressed.connect(_ask_model)
	left.add_child(model_btn)

	var split2 := HSplitContainer.new()
	split2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(split2)

	# Centro: abas
	_tabs = TabContainer.new()
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split2.add_child(_tabs)
	_tabs.add_child(_make_preview())
	_graph_editor = GraphEditorScript.new()
	_graph_editor.name = "Comportamento"
	_tabs.add_child(_graph_editor)

	# Direita: detalhes
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 380
	split2.add_child(right)
	_section(right, "Detalhes")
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


# --- Abrir / atualizar -------------------------------------------------------

func open(ch: Node) -> void:
	if ch != _ch:
		_selected = ch
	_ch = ch
	_graph_editor.set("plugin", plugin)
	if not _history_connected and plugin:
		var ur: EditorUndoRedoManager = plugin.get_undo_redo()
		ur.version_changed.connect(_on_history_changed)
		_history_connected = true
	title = "Configurador de Personagem — %s" % ch.name
	refresh_all()
	if visible:
		grab_focus()
	else:
		popup_centered()


func refresh_all() -> void:
	if not _valid():
		_status.text = "O personagem não existe mais na cena."
		return
	title = "Configurador de Personagem — %s" % _ch.name
	_refresh_components()
	_refresh_details()
	_refresh_preview()
	_refresh_graph()
	_status.text = "Editando: %s" % _ch.name


## Quando algo muda fora da janela (Ctrl+Z no editor, Inspetor), relê tudo.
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
	_status.text = ("Desfeito." if undo else "Refeito.") if ok else "Nada para %s." % ("desfazer" if undo else "refazer")
	_refresh_timer.start()


func _save_scene() -> void:
	var err := EditorInterface.save_scene()
	_status.text = "Cena salva!" if err == OK else "Não foi possível salvar (a cena já tem um arquivo?). Use Ctrl+S no editor."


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


# --- Componentes -------------------------------------------------------------

func _refresh_components() -> void:
	_building_tree = true
	_comp_tree.clear()
	_sel_item = null
	var root_item := _comp_tree.create_item()
	root_item.set_text(0, "%s (Personagem)" % _ch.name)
	root_item.set_icon(0, _icon_for(_ch))
	root_item.set_metadata(0, _ch.get_path())
	if _selected_node() == _ch:
		_sel_item = root_item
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
		l.text = "Todos os componentes já estão no personagem."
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
		return "aparência"
	if n == _ch.get("collision_shape"):
		return "colisão"
	if n == _ch.get("animation_player"):
		return "animações"
	if n is CSCamera:
		return "câmera"
	if n is NTBehaviorRunner:
		return "lógica em blocos"
	if n.scene_file_path != "":
		return "modelo 3D"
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
	var n := get_tree().root.get_node_or_null(item.get_metadata(0))
	if n and n != _selected:
		_selected = n
		_refresh_details()


func _on_comp_activated() -> void:
	var item := _comp_tree.get_selected()
	if item == null:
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
	ur.create_action("Personagem: adicionar " + key)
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


# --- Modelo 3D ---------------------------------------------------------------

func _ask_model() -> void:
	if _model_dialog == null:
		_model_dialog = EditorFileDialog.new()
		_model_dialog.access = EditorFileDialog.ACCESS_RESOURCES
		_model_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_model_dialog.title = "Escolha o modelo 3D do personagem"
		_model_dialog.add_filter("*.glb, *.gltf, *.fbx, *.blend, *.obj, *.tscn, *.scn", "Modelos 3D e cenas")
		_model_dialog.file_selected.connect(_set_model)
		add_child(_model_dialog)
	_model_dialog.popup_centered_ratio(0.6)


func _set_model(path: String) -> void:
	if not _valid():
		return
	var visual = _ch.get("visual_root")
	if not visual is Node3D:
		_status.text = "Adicione o componente Visual primeiro."
		return
	var res := load(path)
	var model: Node3D
	if res is PackedScene:
		var inst := (res as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
		model = inst as Node3D
		if model == null:
			inst.free()
			_status.text = "Esse arquivo não é um modelo 3D."
			return
	elif res is Mesh:
		var mi := MeshInstance3D.new()
		mi.mesh = res as Mesh
		model = mi
	else:
		_status.text = "Não consegui abrir esse arquivo como modelo 3D."
		return
	model.name = "Modelo"

	var root := EditorInterface.get_edited_scene_root()
	var old: Array[Node] = []
	for c in (visual as Node3D).get_children():
		if String(c.name) in ["Mesh", "FacingMarker", "Modelo"]:
			old.append(c)
	var ap := _find_animation_player(model)

	var ur: EditorUndoRedoManager = plugin.get_undo_redo()
	_self_change = true
	ur.create_action("Personagem: trocar modelo 3D")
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
	_status.text = "Modelo trocado%s. Ajuste tamanho e direção em \"Ajuste do modelo\"." % (" (animações conectadas)" if ap else "")


func _find_animation_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n as AnimationPlayer
	for c in n.get_children():
		var r := _find_animation_player(c)
		if r:
			return r
	return null


## O nó do modelo dentro de Visual (o personagem gira o Visual sozinho no jogo,
## por isso ajustes de tamanho/direção são feitos no modelo).
func _model_node() -> Node3D:
	var vis = _ch.get("visual_root")
	if not vis is Node3D:
		return null
	for model_name in ["Modelo", "Mesh"]:
		var n := (vis as Node3D).get_node_or_null(NodePath(model_name))
		if n is Node3D:
			return n as Node3D
	return null


# --- Detalhes ----------------------------------------------------------------

const HELP_TEXTS := {
	"root": "O personagem em si: habilidades, movimento, pulo, barulho e sons.\nClique nos componentes à esquerda para ver os detalhes de cada um.",
	"collision": "O tamanho físico do corpo (o que bate em paredes e no chão).",
	"visual": "Agrupa a aparência. No jogo, ele gira sozinho para onde o personagem anda.",
	"model": "O modelo 3D. Ajuste tamanho, direção e altura até encaixar na colisão.",
	"anim": "Guarda as animações. Escolha qual animação toca em cada situação.",
	"camera": "A câmera que segue o personagem.",
	"behavior": "A lógica em blocos. Edite na aba Comportamento, no centro.",
	"sockets": "Pontos presos aos ossos para segurar objetos.",
	"other": "Propriedades deste nó.",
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
			_hint("Sockets prendem objetos a ossos do esqueleto. Edite no Editor de Animações, aba Sockets.")
			var b := Button.new()
			b.text = "🎞 Abrir Sockets"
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
	name_edit.tooltip_text = "Nome do nó (Enter para renomear)"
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
			b.tooltip_text = "Ver detalhes deste componente"
			b.pressed.connect(_select_component.bind(comp[1]))
			actions.add_child(b)
	else:
		var back := Button.new()
		back.text = "← Personagem"
		back.pressed.connect(_select_component.bind(_ch))
		actions.add_child(back)
		var sel := Button.new()
		sel.text = "Selecionar no editor"
		sel.pressed.connect(EditorInterface.edit_node.bind(n))
		actions.add_child(sel)
		if n.get_parent() == _ch or n.owner == EditorInterface.get_edited_scene_root():
			var rem := Button.new()
			rem.text = "Remover"
			rem.tooltip_text = "Remove este componente (Ctrl+Z ou ↶ desfaz)"
			rem.pressed.connect(_remove_component.bind(n))
			actions.add_child(rem)


func _quick_components() -> Array:
	var out: Array = []
	var cs = _ch.get("collision_shape")
	if cs is Node:
		out.append(["Colisão", cs])
	var vis = _ch.get("visual_root")
	if vis is Node:
		out.append(["Visual", vis])
	var model := _model_node()
	if model:
		out.append(["Modelo", model])
	var ap = _ch.get("animation_player")
	if ap is Node:
		out.append(["Animações", ap])
	for c in _ch.get_children():
		if c is CSCamera:
			out.append(["Câmera", c])
		elif c is NTBehaviorRunner:
			out.append(["Comportamento", c])
	return out


func _select_component(n: Node) -> void:
	_selected = n
	_refresh_components()
	_refresh_details()


func _details_character() -> void:
	for group in FIELDS:
		_section(_details, group[0])
		for f in group[1]:
			if f.size() == 2:
				_add_bool(_ch, f[0], f[1])
			else:
				_add_number(_ch, f[0], f[1], f[2], f[3], f[4])
	_section(_details, "Sons")
	for f in SOUND_FIELDS:
		_add_resource(_ch, f[0], f[1], "AudioStream")
	_add_number(_ch, "sound_volume_db", "Volume (dB)", -40.0, 12.0, 0.5)
	_add_number(_ch, "sound_pitch_variation", "Variação de tom", 0.0, 0.5, 0.01)


func _details_collision(cs: CollisionShape3D) -> void:
	_section(_details, "Tamanho")
	if cs.shape is CapsuleShape3D:
		var shape := cs.shape as CapsuleShape3D
		_add_slider("Altura do corpo", shape.height, 0.2, 5.0, 0.01,
			"Altura da colisão. A cápsula verde da Visualização mostra o tamanho.", _on_capsule_changed.bind(cs, "height"))
		_add_slider("Largura (raio)", shape.radius, 0.05, 2.0, 0.01,
			"Grossura da colisão.", _on_capsule_changed.bind(cs, "radius"))
		if cs == _ch.get("collision_shape"):
			_add_number(_ch, "body_radius", "Raio usado nas bordas", 0.05, 2.0, 0.01)
	elif cs.shape is BoxShape3D:
		_add_vector3(cs.shape, "size", "Tamanho (x, y, z)")
	else:
		_hint("Formato de colisão sem ajuste rápido. Use \"Selecionar no editor\".")
	_section(_details, "Posição")
	_add_vector3(cs, "position", "Posição (x, y, z)")
	_add_bool(cs, "disabled", "Desativada")


func _details_visual(vis: Node3D) -> void:
	var model := _model_node()
	if model:
		_section(_details, "Ajuste do modelo")
		_add_model_fields(model)
	else:
		_hint("Nenhum modelo dentro do Visual.")
	var b := Button.new()
	b.text = "Trocar Modelo 3D (.glb, .fbx...)"
	b.pressed.connect(_ask_model)
	_details.add_child(b)


func _details_model(model: Node3D) -> void:
	_section(_details, "Ajuste do modelo")
	_add_model_fields(model)
	_add_bool(model, "visible", "Visível")
	var b := Button.new()
	b.text = "Trocar Modelo 3D (.glb, .fbx...)"
	b.pressed.connect(_ask_model)
	_details.add_child(b)


func _add_model_fields(model: Node3D) -> void:
	_add_slider("Tamanho (escala)", model.scale.x, 0.01, 10.0, 0.01,
		"Aumenta ou diminui o modelo sem mudar a colisão.", _on_model_scale.bind(model))
	_add_slider("Girar (graus)", model.rotation_degrees.y, -180.0, 180.0, 1.0,
		"Gire até o rosto do modelo apontar para a seta azul da Visualização.", _on_model_rotation.bind(model))
	_add_slider("Altura", model.position.y, -5.0, 5.0, 0.01,
		"Suba ou desça o modelo até os pés encostarem no chão.", _on_model_height.bind(model))


func _details_camera(cam: Node) -> void:
	_section(_details, "Tremor")
	_add_bool(cam, "shake_enabled", "Tremor ligado")
	_add_number(cam, "shake_intensity", "Força do tremor (x)", 0.0, 3.0, 0.05)
	_add_number(cam, "shake_max_offset", "Deslocamento máximo", 0.0, 2.0, 0.05)
	_add_number(cam, "shake_max_roll", "Inclinação máxima (graus)", 0.0, 20.0, 0.5)
	_add_number(cam, "shake_decay", "Rapidez que o tremor passa", 0.1, 10.0, 0.1)

	_section(_details, "Enquadramento")
	_add_vector3(cam, "offset", "Distância (x, y, z)")
	_add_vector3(cam, "look_offset", "Para onde olha (x, y, z)")
	_add_number(cam, "default_fov", "Campo de visão", 10.0, 120.0, 0.5)

	_section(_details, "Seguir o personagem")
	_add_number(cam, "follow_smoothing", "Suavidade (lados)", 0.1, 20.0, 0.1)
	_add_number(cam, "vertical_smoothing", "Suavidade (altura)", 0.1, 20.0, 0.1)
	_add_number(cam, "rotation_smoothing", "Suavidade ao girar", 0.1, 20.0, 0.1)
	_add_number(cam, "look_ahead", "Olhar à frente", 0.0, 5.0, 0.1)
	_add_bool(cam, "follow_jumps", "Subir/descer junto com os pulos")
	_add_number(cam, "jump_follow_threshold", "Altura para seguir escaladas", 0.2, 10.0, 0.1)
	_add_bool(cam, "dead_zone_enabled", "Zona morta (câmera parada no meio)")
	_add_vector2(cam, "dead_zone_size", "Tamanho da zona morta")

	_section(_details, "Reagir ao personagem")
	_add_bool(cam, "react_to_character", "Ligado")
	_add_number(cam, "crouch_distance", "Distância agachado (x)", 0.3, 2.0, 0.05)
	_add_number(cam, "hidden_distance", "Distância escondido (x)", 0.3, 2.0, 0.05)
	_add_number(cam, "run_fov_boost", "Abrir visão correndo (graus)", 0.0, 30.0, 0.5)
	_add_number(cam, "reaction_speed", "Rapidez da reação", 0.1, 10.0, 0.1)

	_section(_details, "Paredes e limites")
	_add_bool(cam, "avoid_obstacles", "Aproximar quando há parede na frente")
	_add_number(cam, "obstacle_margin", "Distância da parede", 0.0, 2.0, 0.05)
	_add_bool(cam, "use_bounds", "Limitar área da câmera")
	_add_vector3(cam, "bounds_min", "Limite mínimo")
	_add_vector3(cam, "bounds_max", "Limite máximo")

	_section(_details, "Balanço (câmera na mão)")
	_add_number(cam, "sway_amount", "Quantidade", 0.0, 2.0, 0.05)
	_add_number(cam, "sway_speed", "Velocidade", 0.0, 5.0, 0.05)
	_add_bool(cam, "update_in_physics", "Atualizar junto com a física")


func _add_vector2(obj: Object, prop: String, label: String) -> void:
	if not (prop in obj):
		return
	var row := _row(label, TIPS.get(prop, ""))
	var v: Vector2 = obj.get(prop)
	for axis in 2:
		var s := EditorSpinSlider.new()
		s.label = ["largura", "altura"][axis]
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
	_section(_details, "Comportamento")
	_add_bool(r, "enabled", "Ligado")
	_add_bool(r, "debug_log", "Mostrar cada bloco no Output")
	var g = r.get("graph")
	if g is NTBehaviorGraph:
		var info := Label.new()
		info.text = "%d blocos · %d ligações · %d variáveis" % [(g as NTBehaviorGraph).nodes.size(), (g as NTBehaviorGraph).connections.size(), (g as NTBehaviorGraph).variables.size()]
		info.modulate = Color(1, 1, 1, 0.6)
		_details.add_child(info)
	var open_b := Button.new()
	open_b.text = "Abrir o grafo (aba Comportamento)"
	open_b.pressed.connect(_open_graph_tab)
	_details.add_child(open_b)
	var vars_b := Button.new()
	vars_b.text = "Editar variáveis"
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
		_hint("Este não é o AnimationPlayer usado pelo personagem.")
		var use := Button.new()
		use.text = "Usar este AnimationPlayer no personagem"
		use.pressed.connect(_set_prop.bind(_ch, "animation_player", ap))
		_details.add_child(use)
	var open_b := Button.new()
	open_b.text = "🎞 Abrir Editor de Animações (estados e sockets)"
	open_b.custom_minimum_size.y = 34
	open_b.pressed.connect(_open_anim_editor)
	_details.add_child(open_b)
	var states = _ch.get("animation_states")
	if states is Array and not (states as Array).is_empty():
		_section(_details, "Estados de Animação")
		for st in states:
			if st is CSAnimState:
				var s := st as CSAnimState
				_hint("• %s → %s  (%s)" % [s.state_name, s.animation if s.animation != &"" else "sem animação", CSAnimState.condition_label(s.condition)])
		_section(_details, "Reprodução")
		_add_number(ap, "speed_scale", "Velocidade das animações", 0.0, 5.0, 0.05)
		return
	_hint("Mapeamento simples (abaixo) ou, para estados ilimitados com regras próprias, use o Editor de Animações.")
	_section(_details, "Animação de cada situação")
	if anims.is_empty():
		_hint("Ainda não há animações. Clique em \"Selecionar no editor\" e crie no painel Animação do Godot.")
		return
	var mapping: Dictionary = _ch.get("state_animations")
	for st in STATES:
		var row := _row(STATE_LABELS[st], "")
		var ob := OptionButton.new()
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ob.add_item("(nenhuma)")
		var selected := 0
		for i in anims.size():
			ob.add_item(anims[i])
			if str(mapping.get(st, "")) == anims[i]:
				selected = i + 1
		ob.select(selected)
		ob.item_selected.connect(_on_anim_selected.bind(st, ob))
		row.add_child(ob)
	_add_bool(_ch, "force_loop_animations", "Repetir em loop")
	_section(_details, "Reprodução")
	_add_number(ap, "speed_scale", "Velocidade das animações", 0.0, 5.0, 0.05)


func _details_generic(n: Node) -> void:
	if n is Node3D:
		_section(_details, "Transformação")
		_add_vector3(n, "position", "Posição")
		_add_vector3(n, "rotation_degrees", "Rotação (graus)")
		_add_vector3(n, "scale", "Escala")
		_add_bool(n, "visible", "Visível")
	var any := false
	for p in n.get_property_list():
		var usage: int = p.usage
		if (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0 or (usage & PROPERTY_USAGE_EDITOR) == 0:
			continue
		if not any:
			_section(_details, "Propriedades do script")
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
		_hint("Este nó não tem ajustes rápidos. Use \"Selecionar no editor\" para ver no Inspetor.")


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
	ur.create_action("Personagem: renomear")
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
	ur.create_action("Personagem: remover " + String(n.name))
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
	ur.create_action("Personagem: colisão " + prop, UndoRedo.MERGE_ENDS, _ch)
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
	var row := _row(label, "Arraste um arquivo de áudio do Sistema de Arquivos para cá.")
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
	ur.create_action("Personagem: " + prop, UndoRedo.MERGE_ENDS, _ch if _valid() else obj)
	ur.add_do_property(obj, prop, value)
	ur.add_undo_property(obj, prop, obj.get(prop))
	ur.commit_action()
	_self_change = false
	_last_self_change = Time.get_ticks_msec()
	_preview_timer.start()


# --- Visualização 3D ---------------------------------------------------------

func _make_preview() -> Control:
	var box := VBoxContainer.new()
	box.name = "Visualização"
	var top := HBoxContainer.new()
	box.add_child(top)
	var col_cb := CheckBox.new()
	col_cb.text = "Mostrar colisão"
	col_cb.button_pressed = _show_collision
	col_cb.toggled.connect(_on_show_collision_toggled)
	top.add_child(col_cb)
	var reset := Button.new()
	reset.text = "Centralizar"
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
	# Seta no chão mostrando a frente do personagem (-Z)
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
	hint.text = "Arraste para girar  ·  Roda do mouse: zoom  ·  Seta azul = frente do personagem  ·  Cápsula verde = colisão"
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


# --- Comportamento -----------------------------------------------------------

func _refresh_graph() -> void:
	var runner := _find_runner()
	if runner:
		_graph_editor.call("edit_runner", runner)
	else:
		_graph_editor.call("edit_graph", null)
		_graph_editor.call("set_empty_text", "Este personagem ainda não tem Comportamento.\nClique em \"+ Comportamento\" em Adicionar componente (à esquerda).")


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

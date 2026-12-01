@tool
class_name NTBehaviorLibrary
extends RefCounted
## Catálogo de todos os blocos disponíveis no Grafo de Comportamento.
## Cada bloco: título, categoria, tipo (event/flow/action), se tem entrada,
## nomes das saídas e parâmetros [chave, rótulo, tipo, padrão, (opções)].
## Tipos de parâmetro: string, float, int, bool, enum, action, vector3,
## resource:<Classe>.

const KIND_NOTE := "note"
const KIND_EVENT := "event"
const KIND_FLOW := "flow"
const KIND_ACTION := "action"

const KIND_COLORS := {
	"event": Color(0.62, 0.16, 0.16),
	"flow": Color(0.35, 0.35, 0.4),
	"action": Color(0.16, 0.36, 0.62),
	"note": Color(0.55, 0.48, 0.15),
}

const CONDITIONS := [
	"está no chão", "está agachado", "está escondido", "está correndo",
	"estado é", "animação atual é", "flag ligada", "variável", "chance %",
]
const OPERATORS := ["==", "!=", ">", "<", ">=", "<="]
const STATES := ["qualquer", "IDLE", "WALK", "RUN", "CROUCH", "AIR", "HANG", "CLIMB", "DEAD"]

const NODES := {
	# --- Eventos -------------------------------------------------------------
	"on_start": {"title": "Ao Iniciar", "cat": "Eventos", "kind": "event", "outs": [""], "params": []},
	"on_update": {"title": "A Cada Quadro", "cat": "Eventos", "kind": "event", "outs": [""], "params": []},
	"on_timer": {"title": "A Cada X Segundos", "cat": "Eventos", "kind": "event", "outs": [""],
		"params": [["intervalo", "Intervalo (s)", "float", 1.0]]},
	"on_action_pressed": {"title": "Ao Apertar Botão", "cat": "Eventos", "kind": "event", "outs": [""],
		"params": [["acao", "Ação", "action", "nt_interact"]]},
	"on_action_released": {"title": "Ao Soltar Botão", "cat": "Eventos", "kind": "event", "outs": [""],
		"params": [["acao", "Ação", "action", "nt_interact"]]},
	"on_jump": {"title": "Ao Pular", "cat": "Eventos", "kind": "event", "outs": [""], "params": []},
	"on_landed": {"title": "Ao Aterrissar", "cat": "Eventos", "kind": "event", "outs": [""],
		"params": [["queda_min", "Queda mínima (m/s)", "float", 0.0]]},
	"on_footstep": {"title": "Ao Dar Passo", "cat": "Eventos", "kind": "event", "outs": [""], "params": []},
	"on_state": {"title": "Ao Mudar Estado", "cat": "Eventos", "kind": "event", "outs": [""],
		"params": [["estado", "Novo estado", "enum", "qualquer", STATES]]},
	"on_hidden": {"title": "Ao Se Esconder", "cat": "Eventos", "kind": "event", "outs": [""], "params": []},
	"on_unhidden": {"title": "Ao Sair do Esconderijo", "cat": "Eventos", "kind": "event", "outs": [""], "params": []},
	"on_death": {"title": "Ao Morrer", "cat": "Eventos", "kind": "event", "outs": [""], "params": []},
	"on_respawn": {"title": "Ao Renascer", "cat": "Eventos", "kind": "event", "outs": [""], "params": []},
	"on_anim_state": {"title": "Ao Mudar Animação", "cat": "Eventos", "kind": "event", "outs": [""],
		"params": [["nome", "Estado de animação (vazio = qualquer)", "animstate", ""]]},
	"on_custom": {"title": "Ao Receber Evento", "cat": "Eventos", "kind": "event", "outs": [""],
		"params": [["nome", "Nome do evento", "string", "meu_evento"]]},

	# --- Fluxo ---------------------------------------------------------------
	"branch": {"title": "Se", "cat": "Fluxo", "kind": "flow", "in": true, "outs": ["Verdadeiro", "Falso"],
		"params": [
			["condicao", "Condição", "enum", "está no chão", CONDITIONS],
			["nome", "Flag / variável", "string", ""],
			["operador", "Operador", "enum", "==", OPERATORS],
			["valor", "Valor", "string", ""],
		]},
	"wait": {"title": "Esperar", "cat": "Fluxo", "kind": "flow", "in": true, "outs": [""],
		"params": [["segundos", "Segundos", "float", 1.0]]},
	"sequence": {"title": "Sequência", "cat": "Fluxo", "kind": "flow", "in": true, "outs": ["Primeiro", "Depois", "Por último"], "params": []},
	"do_once": {"title": "Só Uma Vez", "cat": "Fluxo", "kind": "flow", "in": true, "outs": [""], "params": []},
	"random": {"title": "Aleatório", "cat": "Fluxo", "kind": "flow", "in": true, "outs": ["A", "B"],
		"params": [["chance_a", "Chance de A (%)", "float", 50.0]]},

	# --- Personagem ----------------------------------------------------------
	"jump": {"title": "Fazer Pular", "cat": "Personagem", "kind": "action", "in": true, "outs": [""],
		"params": [["forca", "Força", "float", 4.6]]},
	"set_speed": {"title": "Definir Velocidades", "cat": "Personagem", "kind": "action", "in": true, "outs": [""],
		"params": [["andar", "Andar (-1 = manter)", "float", -1.0], ["correr", "Correr (-1 = manter)", "float", -1.0],
			["agachado", "Agachado (-1 = manter)", "float", -1.0]]},
	"input_enable": {"title": "Ligar/Desligar Controles", "cat": "Personagem", "kind": "action", "in": true, "outs": [""],
		"params": [["ligado", "Controles ligados", "bool", true]]},
	"play_anim": {"title": "Tocar Animação", "cat": "Personagem", "kind": "action", "in": true, "outs": [""],
		"params": [["animacao", "Animação", "anim", ""], ["mistura", "Transição (s)", "float", 0.15]]},
	"set_respawn": {"title": "Salvar Ponto de Renascimento", "cat": "Personagem", "kind": "action", "in": true, "outs": [""],
		"params": [["salvar_jogo", "Também salvar o jogo (slot)", "int", -1]]},
	"anim_play_state": {"title": "Tocar Estado de Animação", "cat": "Animação", "kind": "action", "in": true, "outs": [""],
		"params": [["nome", "Estado (condição Manual)", "animstate", ""]]},
	"anim_stop_state": {"title": "Parar Estado de Animação", "cat": "Animação", "kind": "action", "in": true, "outs": [""],
		"params": [["nome", "Estado (condição Manual)", "animstate", ""]]},
	"socket_attach": {"title": "Colocar Objeto no Socket", "cat": "Animação", "kind": "action", "in": true, "outs": [""],
		"params": [["socket", "Socket", "socket", ""], ["cena", "Objeto (cena)", "resource:PackedScene", null]]},
	"socket_detach": {"title": "Tirar Objeto do Socket", "cat": "Animação", "kind": "action", "in": true, "outs": [""],
		"params": [["socket", "Socket", "socket", ""]]},
	"kill": {"title": "Matar Personagem", "cat": "Personagem", "kind": "action", "in": true, "outs": [""],
		"params": [["motivo", "Motivo", "string", "grafo"]]},

	# --- Mundo / efeitos -----------------------------------------------------
	"noise": {"title": "Fazer Barulho", "cat": "Efeitos", "kind": "action", "in": true, "outs": [""],
		"params": [["raio", "Raio (m)", "float", 5.0]]},
	"shake": {"title": "Tremer Câmera", "cat": "Câmera", "kind": "action", "in": true, "outs": [""],
		"params": [["forca", "Força (0-1)", "float", 0.4]]},
	"camera_focus": {"title": "Focar Câmera", "cat": "Câmera", "kind": "action", "in": true, "outs": [""],
		"params": [["alvo", "Nó (vazio = personagem)", "string", ""], ["duracao", "Duração (0 = até voltar)", "float", 2.0],
			["forca", "Força (0-1)", "float", 1.0]]},
	"camera_framing": {"title": "Mudar Enquadramento", "cat": "Câmera", "kind": "action", "in": true, "outs": [""],
		"params": [["distancia", "Distância (x, y, z)", "vector3", "0, 1.5, 5"], ["olhar", "Para onde olha (x, y, z)", "vector3", "0, 0.6, 0"],
			["fov", "Campo de visão (0 = padrão)", "float", 0.0], ["velocidade", "Velocidade da transição", "float", 1.5]]},
	"camera_framing_reset": {"title": "Enquadramento Padrão", "cat": "Câmera", "kind": "action", "in": true, "outs": [""],
		"params": [["velocidade", "Velocidade da transição", "float", 1.5]]},
	"camera_release": {"title": "Câmera Voltar ao Normal", "cat": "Câmera", "kind": "action", "in": true, "outs": [""], "params": []},
	"camera_shake_toggle": {"title": "Ligar/Desligar Tremor", "cat": "Câmera", "kind": "action", "in": true, "outs": [""],
		"params": [["ligado", "Tremor ligado", "bool", true], ["global", "Em todas as câmeras", "bool", true]]},
	"stop_shake": {"title": "Parar Tremor", "cat": "Câmera", "kind": "action", "in": true, "outs": [""], "params": []},
	"play_sound": {"title": "Tocar Som", "cat": "Efeitos", "kind": "action", "in": true, "outs": [""],
		"params": [["som", "Som", "resource:AudioStream", null], ["volume", "Volume (dB)", "float", 0.0],
			["variacao", "Variação de tom", "float", 0.1]]},
	"spawn_scene": {"title": "Criar Cena", "cat": "Efeitos", "kind": "action", "in": true, "outs": [""],
		"params": [["cena", "Cena", "resource:PackedScene", null], ["deslocamento", "Deslocamento (x, y, z)", "vector3", "0, 0, 0"],
			["preso", "Presa ao personagem", "bool", false]]},
	"print": {"title": "Mostrar Mensagem", "cat": "Efeitos", "kind": "action", "in": true, "outs": [""],
		"params": [["texto", "Texto ({variavel})", "string", "Olá!"], ["na_tela", "Mostrar na tela", "bool", true],
			["duracao", "Duração (s)", "float", 2.0]]},

	# --- Dados ---------------------------------------------------------------
	"set_flag": {"title": "Definir Flag", "cat": "Dados", "kind": "action", "in": true, "outs": [""],
		"params": [["nome", "Flag", "string", "minha_flag"], ["valor", "Ligada", "bool", true]]},
	"set_var": {"title": "Definir Variável", "cat": "Dados", "kind": "action", "in": true, "outs": [""],
		"params": [["nome", "Variável", "string", "contador"], ["valor", "Valor", "string", "0"]]},
	"add_var": {"title": "Somar à Variável", "cat": "Dados", "kind": "action", "in": true, "outs": [""],
		"params": [["nome", "Variável", "string", "contador"], ["quantia", "Quantia", "float", 1.0]]},
	"emit_event": {"title": "Enviar Evento", "cat": "Dados", "kind": "action", "in": true, "outs": [""],
		"params": [["nome", "Nome do evento", "string", "meu_evento"], ["global", "Para todos os grafos", "bool", false]]},

	# --- Avançado ------------------------------------------------------------
	"set_property": {"title": "Definir Propriedade", "cat": "Avançado", "kind": "action", "in": true, "outs": [""],
		"params": [["alvo", "Nó (vazio = personagem)", "string", ""], ["propriedade", "Propriedade", "string", "jump_velocity"],
			["valor", "Valor", "string", "5.0"]]},
	"call_method": {"title": "Chamar Função", "cat": "Avançado", "kind": "action", "in": true, "outs": [""],
		"params": [["alvo", "Nó (vazio = personagem)", "string", ""], ["funcao", "Função", "string", ""],
			["argumento", "Argumento (opcional)", "string", ""]]},
	"note": {"title": "Nota", "cat": "Organização", "kind": "note", "outs": [],
		"params": [["texto", "", "text", "Escreva uma anotação aqui..."]]},
	"set_visible": {"title": "Mostrar/Esconder Nó", "cat": "Avançado", "kind": "action", "in": true, "outs": [""],
		"params": [["alvo", "Nó", "string", "Visual"], ["visivel", "Visível", "bool", true]]},
}

const CATEGORY_ORDER := ["Eventos", "Fluxo", "Personagem", "Animação", "Câmera", "Efeitos", "Dados", "Avançado", "Organização"]

## Explicação curta de cada bloco (aparece na busca e ao passar o mouse).
const DESCRIPTIONS := {
	"on_start": "Roda uma vez quando o jogo/fase começa.",
	"on_update": "Roda o tempo todo, a cada quadro. Use com cuidado.",
	"on_timer": "Roda repetidamente a cada X segundos.",
	"on_action_pressed": "Quando o jogador aperta um botão (ação de input).",
	"on_action_released": "Quando o jogador solta um botão.",
	"on_jump": "Quando o personagem pula.",
	"on_landed": "Quando o personagem toca o chão depois de cair.",
	"on_footstep": "A cada passo do personagem.",
	"on_state": "Quando o personagem muda de estado (parado, correndo, no ar...).",
	"on_hidden": "Quando o personagem entra num esconderijo.",
	"on_unhidden": "Quando o personagem sai do esconderijo.",
	"on_death": "Quando o personagem morre.",
	"on_respawn": "Quando o personagem renasce no checkpoint.",
	"on_anim_state": "Quando o personagem troca de estado de animação (Editor de Animações).",
	"anim_play_state": "Liga um estado de animação com condição Manual (ex.: Puxar objeto, Acenar).",
	"anim_stop_state": "Desliga um estado de animação Manual.",
	"socket_attach": "Coloca um objeto (lanterna, chapéu...) preso num socket/osso do personagem.",
	"socket_detach": "Remove o objeto que estiver no socket.",
	"on_custom": "Quando alguém envia um evento com este nome (bloco Enviar Evento, Gatilho ou Interagível).",
	"branch": "Escolhe um caminho: Verdadeiro ou Falso, conforme a condição.",
	"wait": "Espera alguns segundos antes de continuar.",
	"sequence": "Executa as saídas em ordem: Primeiro, Depois, Por último.",
	"do_once": "Deixa passar só na primeira vez.",
	"random": "Escolhe A ou B aleatoriamente.",
	"jump": "Faz o personagem pular agora.",
	"set_speed": "Muda as velocidades de andar/correr/agachado.",
	"input_enable": "Liga ou desliga os controles do jogador (útil em cenas).",
	"play_anim": "Toca uma animação do personagem.",
	"kill": "Mata o personagem (ele renasce no checkpoint).",
	"noise": "Faz um barulho que atrai inimigos próximos.",
	"shake": "Treme a câmera (não faz nada se o tremor estiver desligado).",
	"camera_focus": "A câmera olha para um nó (ex.: revelar um inimigo) por alguns segundos.",
	"camera_framing": "Troca o enquadramento da câmera com transição suave (ex.: corredor apertado, sala grande).",
	"camera_framing_reset": "Volta a câmera ao enquadramento padrão.",
	"set_respawn": "Marca a posição atual do personagem como ponto de renascimento (checkpoint). Slot -1 = não salva o jogo.",
	"camera_release": "A câmera para de focar e volta a seguir o personagem.",
	"camera_shake_toggle": "Liga ou desliga o tremor de câmera (ex.: opção de acessibilidade).",
	"stop_shake": "Para imediatamente um tremor em andamento.",
	"play_sound": "Toca um som na posição do personagem.",
	"spawn_scene": "Cria uma cena (partículas, objeto...) perto do personagem.",
	"print": "Mostra um texto na tela e no Output. Use {nome} para mostrar variáveis.",
	"set_flag": "Liga/desliga uma flag global (salva no save do jogo).",
	"set_var": "Define o valor de uma variável deste grafo.",
	"add_var": "Soma (ou subtrai, com valor negativo) numa variável.",
	"emit_event": "Envia um evento com nome para este ou para todos os grafos.",
	"set_property": "Muda qualquer propriedade de um nó (avançado).",
	"call_method": "Chama uma função de um nó (avançado).",
	"set_visible": "Mostra ou esconde um nó.",
	"note": "Anotação para organizar o grafo. Não faz nada no jogo.",
}


static func describe(type: String) -> String:
	return DESCRIPTIONS.get(type, "")


static func get_def(type: String) -> Dictionary:
	return NODES.get(type, {})


static func default_params(type: String) -> Dictionary:
	var out := {}
	for p in get_def(type).get("params", []):
		out[p[0]] = p[3]
	return out


static func has_input(type: String) -> bool:
	return bool(get_def(type).get("in", false))


## Converte texto digitado em número/booleano quando possível.
static func parse_value(v: Variant) -> Variant:
	if typeof(v) != TYPE_STRING:
		return v
	var s: String = v.strip_edges()
	if s.is_valid_int():
		return s.to_int()
	if s.is_valid_float():
		return s.to_float()
	var low := s.to_lower()
	if low in ["true", "verdadeiro", "sim"]:
		return true
	if low in ["false", "falso", "não", "nao"]:
		return false
	return s


static func parse_vector3(v: Variant) -> Vector3:
	if v is Vector3:
		return v
	var parts := str(v).split(",")
	var out := Vector3.ZERO
	for i in min(parts.size(), 3):
		out[i] = parts[i].strip_edges().to_float()
	return out

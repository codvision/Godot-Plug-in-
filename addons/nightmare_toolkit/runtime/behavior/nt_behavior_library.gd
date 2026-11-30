@tool
class_name NTBehaviorLibrary
extends RefCounted
## Catálogo de todos os blocos disponíveis no Grafo de Comportamento.
## Cada bloco: título, categoria, tipo (event/flow/action), se tem entrada,
## nomes das saídas e parâmetros [chave, rótulo, tipo, padrão, (opções)].
## Tipos de parâmetro: string, float, int, bool, enum, action, vector3,
## resource:<Classe>.

const KIND_EVENT := "event"
const KIND_FLOW := "flow"
const KIND_ACTION := "action"

const KIND_COLORS := {
	"event": Color(0.62, 0.16, 0.16),
	"flow": Color(0.35, 0.35, 0.4),
	"action": Color(0.16, 0.36, 0.62),
}

const CONDITIONS := [
	"está no chão", "está agachado", "está escondido", "está correndo",
	"está segurando objeto", "flag ligada", "variável", "chance %",
]
const OPERATORS := ["==", "!=", ">", "<", ">=", "<="]
const STATES := ["qualquer", "IDLE", "WALK", "RUN", "CROUCH", "AIR", "HANG", "CLIMB", "GRAB", "DEAD"]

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
		"params": [["animacao", "Animação", "string", ""], ["mistura", "Transição (s)", "float", 0.15]]},
	"kill": {"title": "Matar Personagem", "cat": "Personagem", "kind": "action", "in": true, "outs": [""],
		"params": [["motivo", "Motivo", "string", "grafo"]]},

	# --- Mundo / efeitos -----------------------------------------------------
	"noise": {"title": "Fazer Barulho", "cat": "Efeitos", "kind": "action", "in": true, "outs": [""],
		"params": [["raio", "Raio (m)", "float", 5.0]]},
	"shake": {"title": "Tremer Câmera", "cat": "Efeitos", "kind": "action", "in": true, "outs": [""],
		"params": [["forca", "Força (0-1)", "float", 0.4]]},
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
	"set_visible": {"title": "Mostrar/Esconder Nó", "cat": "Avançado", "kind": "action", "in": true, "outs": [""],
		"params": [["alvo", "Nó", "string", "Visual"], ["visivel", "Visível", "bool", true]]},
}

const CATEGORY_ORDER := ["Eventos", "Fluxo", "Personagem", "Efeitos", "Dados", "Avançado"]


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

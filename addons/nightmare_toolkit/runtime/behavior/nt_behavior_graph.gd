@tool
class_name NTBehaviorGraph
extends Resource
## Grafo de Comportamento: a lógica visual de um personagem (ou de qualquer nó).
## Edite pelo painel inferior "Comportamento" do editor.
## Pode ficar embutido na cena ou salvo como arquivo .tres para reutilizar.

## Variáveis iniciais do grafo (nome -> valor). Lidas/escritas pelos blocos
## "Definir Variável", "Somar à Variável" e pela condição "variável".
@export var variables: Dictionary = {}

@export_group("Dados internos (edite pelo painel Comportamento)")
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


func connect_nodes(from_id: String, from_port: int, to_id: String, to_port: int = 0) -> void:
	connections.append({"from": from_id, "from_port": from_port, "to": to_id, "to_port": to_port})


## Grafo inicial com exemplos, usado pelo "Molde de Personagem".
static func create_starter() -> NTBehaviorGraph:
	var g := NTBehaviorGraph.new()
	g.variables = {"passos": 0}
	var a := g.add_node("on_start", Vector2(0, 0))
	var b := g.add_node("print", Vector2(260, 0), {"texto": "Personagem pronto!", "duracao": 1.5})
	g.connect_nodes(a, 0, b)

	var c := g.add_node("on_landed", Vector2(0, 220), {"queda_min": 7.0})
	var d := g.add_node("shake", Vector2(260, 220), {"forca": 0.3})
	g.connect_nodes(c, 0, d)

	var e := g.add_node("on_hidden", Vector2(0, 400))
	var f := g.add_node("print", Vector2(260, 400), {"texto": "Escondido...", "duracao": 1.0})
	g.connect_nodes(e, 0, f)

	var h := g.add_node("on_footstep", Vector2(0, 600))
	var i := g.add_node("add_var", Vector2(260, 600), {"nome": "passos", "quantia": 1.0})
	var j := g.add_node("branch", Vector2(540, 600), {"condicao": "variável", "nome": "passos", "operador": "==", "valor": "50"})
	var k := g.add_node("print", Vector2(840, 600), {"texto": "Você já deu {passos} passos.", "duracao": 2.0})
	g.connect_nodes(h, 0, i)
	g.connect_nodes(i, 0, j)
	g.connect_nodes(j, 0, k)
	return g

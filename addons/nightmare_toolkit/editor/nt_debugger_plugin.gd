@tool
extends EditorDebuggerPlugin
## Recebe do jogo em execução quais blocos do Grafo de Comportamento rodaram.

var on_exec: Callable


func _has_capture(prefix: String) -> bool:
	return prefix == "nt_behavior"


func _capture(message: String, data: Array, _session_id: int) -> bool:
	if message == "nt_behavior:exec" and data.size() >= 2 and on_exec.is_valid():
		on_exec.call(str(data[0]), str(data[1]))
		return true
	return false

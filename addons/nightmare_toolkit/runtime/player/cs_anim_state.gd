@tool
class_name CSAnimState
extends Resource
## Um estado de animação do CharacterSystem: qual animação tocar e quando.
## A lista de estados fica em CharacterSystem.animation_states; o primeiro da
## lista cuja condição for verdadeira é o que toca (de cima para baixo).
## Edite pelo Editor de Animações (Configurador → Animações).

## Condição -> texto mostrado no editor.
const CONDITIONS := {
	"manual": "Manual (pelo grafo ou código)",
	"dead": "Morto",
	"hang": "Pendurado na borda",
	"climb": "Subindo a borda",
	"land": "Aterrissando",
	"jump_up": "Pulando (subindo)",
	"fall": "Caindo",
	"hidden": "Escondido",
	"crouch_walk": "Agachado andando",
	"crouch_idle": "Agachado parado",
	"turn": "Virando de lado",
	"depth": "Andando em profundidade (W/S)",
	"run": "Correndo",
	"walk": "Andando",
	"idle": "Parado",
	"always": "Sempre (padrão / reserva)",
}

## Palavras usadas para sugerir automaticamente a animação de cada condição.
const NAME_HINTS := {
	"dead": ["death", "dying", "die", "dead", "morte", "morr"],
	"hang": ["hang", "pendur", "ledge"],
	"climb": ["climb", "escal", "subir", "mantle"],
	"land": ["land", "aterr"],
	"jump_up": ["jump", "pul"],
	"fall": ["fall", "cai", "air"],
	"hidden": ["hide", "escond"],
	"crouch_walk": ["crouchwalk", "crouchedwalk", "sneak", "agachadoand", "esgueir"],
	"crouch_idle": ["crouch", "agach"],
	"turn": ["turn", "vira"],
	"depth": ["walkback", "walkforward", "strafe"],
	"run": ["run", "corr", "sprint"],
	"walk": ["walk", "andar", "andando"],
	"idle": ["idle", "parad", "stand"],
}

@export var state_name := "Novo estado"
@export var animation: StringName = &""
@export var condition := "idle"
@export var enabled := true
@export var loop := true
@export_range(0.05, 5.0) var speed := 1.0
## Tempo de mistura com a animação anterior (segundos).
@export_range(0.0, 2.0) var blend_time := 0.15
## Toca até o fim antes de trocar (pulo, aterrissar, ação manual).
@export var play_to_end := false


static func condition_label(key: String) -> String:
	return CONDITIONS.get(key, key)


static func create(p_name: String, p_condition: String, p_animation: StringName = &"", p_loop := true) -> CSAnimState:
	var s := CSAnimState.new()
	s.state_name = p_name
	s.condition = p_condition
	s.animation = p_animation
	s.loop = p_loop
	s.play_to_end = not p_loop and p_condition in ["land", "manual"]
	return s


## Escolhe a animação mais provável para uma condição, pelo nome.
## Entre as que combinam, prefere o nome mais curto ("Idle" ganha de "Falling Idle").
static func guess_animation(cond: String, anims: PackedStringArray) -> StringName:
	var hints: Array = NAME_HINTS.get(cond, [])
	for h in hints:
		var best := ""
		for a in anims:
			var simple := _simplify(String(a).get_file())
			if simple.contains(h) and (best == "" or simple.length() < _simplify(best.get_file()).length()):
				best = String(a)
		if best != "":
			return StringName(best)
	return &""


static func _simplify(s: String) -> String:
	var out := ""
	for c in s.to_lower():
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
	return out

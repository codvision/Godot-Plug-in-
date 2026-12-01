@tool
class_name CSAnimState
extends Resource
## One animation state of the CharacterSystem: which animation to play and when.
## The list lives in CharacterSystem.animation_states; the first state (top to
## bottom) whose condition is true is the one that plays.
## Edit it in the Animation Editor (Configurator → Animations).

## Condition key -> label shown in the editor. (Keys are saved in scenes.)
const CONDITIONS := {
	"manual": "Manual (from graph or code)",
	"variable": "Graph Variable is true (animation logic)",
	"dead": "Dead",
	"shimmy_left": "Shimmying left on ledge",
	"shimmy_right": "Shimmying right on ledge",
	"hang": "Hanging on ledge",
	"climb": "Climbing ledge",
	"land": "Landing",
	"jump_up": "Jumping (going up)",
	"fall": "Falling",
	"hidden": "Hidden",
	"pull": "Pulling (grab + walk backwards)",
	"push": "Pushing (walking against wall/object)",
	"grab": "Grabbing (holding, standing still)",
	"crouch_walk": "Crouch walking",
	"crouch_idle": "Crouch idle",
	"turn": "Turning around",
	"depth": "Walking in depth (W/S)",
	"run": "Running",
	"walk": "Walking",
	"idle": "Idle",
	"always": "Always (default / fallback)",
}

## Words used to auto-suggest the animation for each condition.
const NAME_HINTS := {
	"dead": ["death", "dying", "die", "dead", "morte", "morr"],
	"shimmy_left": ["leftshimmy", "shimmyleft", "shimmyl"],
	"shimmy_right": ["rightshimmy", "shimmyright", "shimmyr", "shimmy"],
	"hang": ["hangingidle", "hangidle", "hang", "pendur", "ledge"],
	"climb": ["climbup", "tocrouch", "climbing", "climb", "escal", "subir", "mantle"],
	"land": ["land", "aterr"],
	"jump_up": ["jump", "pul"],
	"fall": ["fall", "cai", "air"],
	"hidden": ["hide", "escond"],
	"pull": ["pull", "pux", "drag", "arrast"],
	"push": ["push", "empurr"],
	"grab": ["grab", "hold", "segur"],
	"crouch_walk": ["crouchwalk", "crouchedwalk", "sneak", "agachadoand", "esgueir"],
	"crouch_idle": ["crouch", "agach"],
	"turn": ["turn", "vira"],
	"depth": ["walkback", "walkforward", "strafe"],
	"run": ["run", "corr", "sprint"],
	"walk": ["walk", "andar", "andando"],
	"idle": ["idle", "parad", "stand"],
}

@export var state_name := "New State"
@export var animation: StringName = &""
@export var condition := "idle"
## Behavior Graph Boolean variable used when condition = "variable".
@export var variable_name := ""
## Inverts the variable test (plays while the variable is FALSE).
@export var invert_variable := false
@export var enabled := true
@export var loop := true
@export_range(0.05, 5.0) var speed := 1.0
## Blend time from the previous animation (seconds).
@export_range(0.0, 2.0) var blend_time := 0.15
## Plays to the end before switching (jump, land, manual actions).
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


## Picks the most likely animation for a condition by name.
## Among matches, prefers the shortest name ("Idle" beats "Falling Idle").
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

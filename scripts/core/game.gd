extends Node
## Autoload "Game": settings, key bindings and the online-play switch.

enum Stage { RANDOM = -1, CONSTRUCTION, ROOFTOPS, OFFICE }
const STAGE_NAMES := ["Construction Site", "City Rooftops", "Office Block"]

# Physics layers, matching the names in Project Settings.
const LAYER_WORLD := 1
const LAYER_FIGHTERS := 2
const LAYER_PROPS := 4
const LAYER_PROJECTILES := 8

var bot_count := 3
var stage: int = Stage.RANDOM
var wins_needed := 3
var mouse_sensitivity := 0.0028

const KEYS := {
	"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
	"jump": [KEY_SPACE], "grab_left": [KEY_Q], "grab_right": [KEY_E],
	"headbutt": [KEY_F], "drop_weapon": [KEY_G], "pause": [KEY_ESCAPE],
}
const MOUSE := {"attack": MOUSE_BUTTON_LEFT, "punch": MOUSE_BUTTON_RIGHT}


func _enter_tree() -> void:
	for action in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			for key in KEYS[action]:
				var e := InputEventKey.new()
				e.physical_keycode = key
				InputMap.action_add_event(action, e)
	for action in MOUSE:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE[action]
			InputMap.action_add_event(action, e)


## True on the machine that decides hits, KOs, drops and scores: yours when offline
## or hosting, never when you are a guest in someone else's game.
func is_authority() -> bool:
	return Net.mode != Net.Mode.GUEST

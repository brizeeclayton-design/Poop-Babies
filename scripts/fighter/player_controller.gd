class_name PlayerController extends Node
## Turns mouse and keyboard into a FighterInput. To drive a fighter over the network,
## write a controller that calls fighter.input.from_bytes(...) instead.

var fighter: RagdollFighter
var camera: GameCamera


func _physics_process(_dt: float) -> void:
	if fighter == null or fighter.eliminated:
		return
	var i := fighter.input
	i.buttons = 0
	i.move = Vector2.ZERO
	i.aim_yaw = camera.yaw
	i.aim_pitch = camera.pitch
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var stick := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	i.move = stick.rotated(-camera.yaw)
	i.press(FighterInput.ATTACK, Input.is_action_pressed("attack"))
	i.press(FighterInput.PUNCH, Input.is_action_pressed("punch"))
	i.press(FighterInput.HEADBUTT, Input.is_action_pressed("headbutt"))
	i.press(FighterInput.GRAB_LEFT, Input.is_action_pressed("grab_left"))
	i.press(FighterInput.GRAB_RIGHT, Input.is_action_pressed("grab_right"))
	i.press(FighterInput.JUMP, Input.is_action_pressed("jump"))
	i.press(FighterInput.DROP, Input.is_action_pressed("drop_weapon"))
	# Aim from his chest at whatever the crosshair is really over.
	var aim: Vector3 = camera.aim_point(fighter) - (fighter.parts.chest.global_position + Vector3.UP * 0.3)
	if aim.length() > 1.5:
		i.aim_yaw = atan2(-aim.x, -aim.z)
		i.aim_pitch = asin(clampf(aim.normalized().y, -1.0, 1.0))

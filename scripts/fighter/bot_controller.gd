class_name BotController extends Node
## A computer opponent. It only writes to FighterInput, exactly like a player does.

var fighter: RagdollFighter
var arena: Arena
var skill := 0.6 ## 0 = hopeless, 1 = accurate.

var _target: RagdollFighter
var _goal := Vector3.ZERO
var _think := 0.0
var _heading := Vector2.ZERO
var _attack_hold := 0.0
var _rest := 0.6
var _aim_error := Vector2.ZERO
var _stuck := 0.0
var _strafe := 1.0
var _button := 0
var _button_time := 0.0


func _physics_process(dt: float) -> void:
	if fighter == null or fighter.eliminated or not Game.is_authority():
		return
	var me := fighter.centre()
	_think -= dt
	if _think <= 0.0:
		_think = randf_range(0.12, 0.2)
		_decide(me)
	var i := fighter.input
	i.buttons = 0
	i.move = _heading
	if _target:
		_aim(i)
		_attack(i, dt, me)
	_button_time -= dt
	if _button_time > 0.0:
		i.press(_button)
	var moving := Vector2(fighter.parts.pelvis.linear_velocity.x, fighter.parts.pelvis.linear_velocity.z).length()
	_stuck = _stuck + dt if _heading.length() > 0.5 and moving < 0.7 and fighter.grounded else 0.0
	if _stuck > 0.6:
		_stuck = 0.0
		_strafe = -_strafe
		_tap(FighterInput.JUMP, 0.1)


func _tap(button: int, time: float) -> void:
	_button = button
	_button_time = time


func _decide(me: Vector3) -> void:
	_target = null
	var best := 1e9
	for f: RagdollFighter in get_tree().get_nodes_in_group("fighters"):
		if f == fighter or f.eliminated:
			continue
		var d := f.centre().distance_to(me) + (4.0 if f.ko else 0.0) + absf(f.centre().y - me.y) * 2.0
		if d < best:
			best = d
			_target = f
	_goal = _target.centre() if _target else Vector3.ZERO
	var keep := 0.0
	if _target:
		keep = 5.0 if fighter.weapon == null else (3.5 if fighter.weapon.is_gun() else 0.5)
	if fighter.weapon == null:
		for drop in get_tree().get_nodes_in_group("weapon_drops"):
			var d: float = Vector2(drop.global_position.x - me.x, drop.global_position.z - me.z).length()
			if d < minf(best, 9.0) and drop.global_position.y - me.y < 6.0:
				_goal = drop.global_position
				keep = 0.0
				best = d
	var to := Vector2(_goal.x - me.x, _goal.z - me.z)
	var want := to.normalized()
	if keep > 0.6:
		var side := Vector2(-want.y, want.x) * _strafe
		want = (want * clampf((to.length() - keep) * 0.6, -0.8, 1.0) + side * 0.5).normalized()
		if randf() < 0.03:
			_strafe = -_strafe
	# Being near an edge with someone close is how you lose. Drift to the middle.
	if not _floor_at(me + Vector3(want.x, 0, want.y) * 1.8):
		want = (want * 0.3 + Vector2(-me.x, -me.z).normalized()).normalized()
	_heading = _steer(me, want)


## Tries headings around the wanted one, and takes the first with floor and no wall.
func _steer(me: Vector3, want: Vector2) -> Vector2:
	var space := fighter.get_world_3d().direct_space_state
	for turn in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]:
		var dir := want.rotated(turn * _strafe)
		var d3 := Vector3(dir.x, 0, dir.y)
		var gap := not _floor_at(me + d3 * 0.8) or not _floor_at(me + d3 * 1.5)
		if gap:
			# A short gap with a roof on the far side is worth a jump, sometimes.
			if absf(turn) < 0.6 and _floor_at(me + d3 * 3.1) and _floor_at(me + d3 * 3.8) and randf() < 0.6:
				_tap(FighterInput.JUMP, 0.1)
				return dir
			continue
		var from := me + Vector3.UP * 0.45
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d3 * 1.1, Game.LAYER_WORLD)):
			continue
		return dir
	return Vector2(-me.x, -me.z).normalized() * 0.5 if _floor_at(me + Vector3(-me.x, 0, -me.z).normalized()) else Vector2.ZERO


func _floor_at(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.6, p + Vector3.DOWN * 2.6, Game.LAYER_WORLD)
	return not fighter.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _aim(i: FighterInput) -> void:
	var from: Vector3 = fighter.parts.chest.global_position + Vector3.UP * 0.3
	var to: Vector3 = _target.parts.chest.global_position
	var flat := Vector2(to.x - from.x, to.z - from.z).length()
	var speed := 17.0
	if fighter.weapon and fighter.weapon.kind == "plunger":
		speed = 24.0
	elif fighter.weapon and fighter.weapon.kind == "bean":
		speed = 12.0
	var time := flat / speed
	to += _target.parts.pelvis.linear_velocity * time * skill * 0.8
	to.y += 4.9 * time * time - 0.07 * flat
	var dir := (to - from).normalized()
	i.aim_yaw = atan2(-dir.x, -dir.z) + _aim_error.x
	i.aim_pitch = asin(clampf(dir.y, -1.0, 1.0)) + _aim_error.y


func _attack(i: FighterInput, dt: float, me: Vector3) -> void:
	var dist := me.distance_to(_target.centre())
	if _attack_hold > 0.0:
		_attack_hold -= dt
		i.press(FighterInput.ATTACK)
		return
	_rest -= dt
	if _rest > 0.0:
		return
	var spread := (1.0 - skill) * 0.28
	_aim_error = Vector2(randfn(0.0, spread), randfn(0.0, spread * 0.5))
	var w := fighter.weapon
	if w:
		var reach: float = {"megaphone": 7.0, "blower": 5.5, "plunger": 14.0, "bean": 9.0}.get(w.kind, 1.7)
		if dist < reach:
			_attack_hold = 1.0 if w.kind == "blower" else 0.05
			_rest = randf_range(0.5, 1.1)
		return
	if dist < 1.5:
		var roll := randf()
		if roll < 0.55:
			_tap(FighterInput.PUNCH, 0.05)
			_rest = randf_range(0.35, 0.7)
		elif roll < 0.8:
			_tap(FighterInput.HEADBUTT, 0.05)
			_rest = randf_range(0.8, 1.2)
		else:
			_tap(FighterInput.GRAB_LEFT, 1.2)
			_rest = 1.3
	elif dist < 14.0:
		_attack_hold = randf_range(0.6, 1.2)
		_rest = randf_range(0.7, 1.7) + (1.0 - skill)

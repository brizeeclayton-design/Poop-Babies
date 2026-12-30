class_name RagdollFighter extends Node3D
## A physics-driven ragdoll fighter. No canned animation anywhere: every pose is a
## target that springs try to reach, so anything that hits him shows up in how he moves.
##
## HOW TO TUNE THE FEEL
##   Heavier, slower man:   raise body_mass_scale to 1.5, lower joint_spring to about 40,
##                          raise joint_damping to about 6, lower walk_accel to about 5.
##   Bouncier, sillier man: lower joint_damping to about 2, lower upright_damping to about 22,
##                          raise joint_spring to about 90.
##   Drunker:               lower upright_torque (250 staggers, 700 is nearly sober).
##   Rule of thumb: spring decides how hard he returns to a pose, damping decides how
##   quickly the wobble dies. If limbs buzz, raise damping before you lower the spring.
##   The springs are solved implicitly (see _spring_torque), so extreme values
##   go stiff or sluggish instead of exploding at 60 physics ticks.

signal fx(kind: String, pos: Vector3, data: Dictionary)
signal throw_requested(kind: String, pos: Vector3, velocity: Vector3)
signal knocked_out(attacker: RagdollFighter)

@export_group("Balance")
@export var upright_torque := 430.0 ## N*m per radian of lean, split across pelvis and torso.
@export var upright_damping := 38.0 ## Low = drunken wobble. High = steady.
@export var turn_torque := 210.0 ## Turns him to face where he is going.
@export var turn_damping := 26.0
@export var stand_spring := 15.0 ## Leg push, as a frequency (rad/s). Higher = stiffer legs.
@export var stand_damping := 0.75 ## 1 = no bounce when landing, 0.4 = very springy.

@export_group("Joints")
@export var joint_spring := 60.0 ## N*m per radian for an arm. Other joints scale from it.
@export var joint_damping := 3.6
@export var body_mass_scale := 1.0

@export_group("Walking")
@export var walk_speed := 4.6
@export var walk_accel := 9.0
@export var air_control := 0.3
@export var jump_speed := 5.6
@export var stride_rate := 13.0 ## Leg cycles, in radians per second at full speed.
@export var stride_angle := 0.75 ## Hip swing in radians.
@export var knee_bend := 1.1
@export var foot_plant_force := 70.0 ## Extra downward push on the foot that is on the floor.

@export_group("Grabbing")
@export var grab_radius := 0.34
@export var grab_spring := 5200.0 ## Stiffness of the hand-to-target joint.
@export var grab_damping := 160.0
@export var grab_break_force := 1500.0 ## Newtons before the grip slips.
@export var grab_hold_time := 3.0 ## An awake victim wriggles free after this long.
@export var climb_force := 1.45 ## Pull-up strength, as a multiple of body weight.

@export_group("Fighting")
@export var punch_impulse := 13.0
@export var headbutt_impulse := 26.0
@export var punch_knockback := 4.2
@export var headbutt_knockback := 6.0
@export var throw_speed_min := 11.0
@export var throw_speed_max := 21.0
@export var follow_through := 0.4 ## Torso stiffness while attacking. Lower = floppier.

@export_group("Knockout")
@export var ko_threshold := 7.5 ## Closing speed (m/s) at the head that knocks him out.
@export var ko_duration := 2.6 ## Seconds spent completely limp.
@export var recover_time := 1.3 ## Seconds to ramp the stiffness back up.
@export_group("")

const HIP_HEIGHT := 0.64
# name: [parent, body centre, joint position, mass, radius, height (0 = ball), inertia]
const PARTS := {
	"pelvis": ["", Vector3(0, 0.64, 0), Vector3.ZERO, 12.0, 0.31, 0.0, 1.2],
	"chest": ["pelvis", Vector3(0, 1.04, 0), Vector3(0, 0.80, 0), 11.0, 0.34, 0.0, 1.3],
	"head": ["chest", Vector3(0, 1.60, 0), Vector3(0, 1.34, 0), 4.0, 0.28, 0.0, 0.28],
	"upper_arm_l": ["chest", Vector3(-0.41, 1.07, 0), Vector3(-0.36, 1.22, 0), 1.4, 0.105, 0.38, 0.06],
	"upper_arm_r": ["chest", Vector3(0.41, 1.07, 0), Vector3(0.36, 1.22, 0), 1.4, 0.105, 0.38, 0.06],
	"lower_arm_l": ["upper_arm_l", Vector3(-0.42, 0.79, 0), Vector3(-0.42, 0.93, 0), 1.2, 0.10, 0.36, 0.05],
	"lower_arm_r": ["upper_arm_r", Vector3(0.42, 0.79, 0), Vector3(0.42, 0.93, 0), 1.2, 0.10, 0.36, 0.05],
	"upper_leg_l": ["pelvis", Vector3(-0.17, 0.44, 0), Vector3(-0.17, 0.56, 0), 2.5, 0.145, 0.36, 0.12],
	"upper_leg_r": ["pelvis", Vector3(0.17, 0.44, 0), Vector3(0.17, 0.56, 0), 2.5, 0.145, 0.36, 0.12],
	"lower_leg_l": ["upper_leg_l", Vector3(-0.17, 0.185, 0), Vector3(-0.17, 0.32, 0), 2.3, 0.125, 0.33, 0.09],
	"lower_leg_r": ["upper_leg_r", Vector3(0.17, 0.185, 0), Vector3(0.17, 0.32, 0), 2.3, 0.125, 0.33, 0.09],
}
# Joint limits in degrees [min, max] around X (forward/back), Y (twist), Z (sideways).
# Positive X swings a limb forward. Elbows only bend forward and knees only bend back.
# The last number multiplies joint_spring for that joint.
const LIMITS := {
	"chest": [Vector2(-25, 35), Vector2(-25, 25), Vector2(-20, 20), 6.0],
	"head": [Vector2(-40, 40), Vector2(-60, 60), Vector2(-30, 30), 1.5],
	"upper_arm": [Vector2(-80, 175), Vector2(-50, 50), Vector2(-20, 85), 1.0],
	"lower_arm": [Vector2(0, 140), Vector2(0, 0), Vector2(0, 0), 0.6],
	"upper_leg": [Vector2(-45, 95), Vector2(-15, 15), Vector2(-12, 25), 1.6],
	"lower_leg": [Vector2(-125, 0), Vector2(0, 0), Vector2(0, 0), 0.9],
}
const HAND := Vector3(0, -0.19, 0) ## Hand position inside a lower arm.

enum Arm { IDLE, REACH_BACK, AIM, THROW, PUNCH_WIND, PUNCH, SWING }

var input := FighterInput.new()
var fighter_id := 0
var display_name := "Gary"
var parts := {}
var looks: FighterLooks
var weapon: Weapon = null
var stink := 0.0 ## Goes up when hit. More stink means he flies further.
var last_attacker: RagdollFighter = null
var eliminated := false
var grounded := false
var ko := false
var stiffness := 1.0 ## 0 = limp ragdoll, 1 = full strength.
var control := 1.0 ## Drops when hit, so knockback is not cancelled by his feet.
var is_puppet := false ## True when another machine simulates this fighter.

var _joints := []
var _mass := 0.0
var _phase := 0.0
var _face_yaw := 0.0
var _ko_timer := 0.0
var _recover := 0.0
var _loose := 0.0
var _jump_cool := 0.0
var _coyote := 0.0
var _arm := Arm.IDLE
var _arm_time := 0.0
var _charge := 0.0
var _punch_side := "r"
var _punch_cool := 0.0
var _butt_time := -1.0
var _hit_this_swing := []
var _head_velocity := Vector3.ZERO
var _grabs := {"l": {}, "r": {}}
var _grab_cool := {"l": 0.0, "r": 0.0}
var _was := 0
var _ground_velocity := Vector3.ZERO
var _step_side := 1.0
var _snapshot_target := []


static func of(body: Object) -> RagdollFighter:
	if body and body.has_meta("fighter"):
		return body.get_meta("fighter")
	return null


func setup(id: int, spawn: Vector3, yaw: float) -> void:
	fighter_id = id
	_face_yaw = yaw
	input.aim_yaw = yaw
	add_to_group("fighters")
	_build(Transform3D(Basis(Vector3.UP, yaw), spawn))
	looks = FighterLooks.new()
	looks.dress(self, id)


# --- 1. PHYSICAL SKELETON --------------------------------------------------

func _build(at: Transform3D) -> void:
	for key: String in PARTS:
		var p: Array = PARTS[key]
		var body := RigidBody3D.new()
		body.name = key
		body.mass = p[3] * body_mass_scale
		body.transform = at * Transform3D(Basis(), p[1])
		body.collision_layer = Game.LAYER_FIGHTERS
		body.collision_mask = Game.LAYER_WORLD | Game.LAYER_FIGHTERS | Game.LAYER_PROPS
		body.can_sleep = false
		body.angular_damp = 0.6
		body.linear_damp = 0.05
		var pm := PhysicsMaterial.new()
		pm.friction = 0.35 if key.contains("leg") else 0.6
		pm.bounce = 0.15
		body.physics_material_override = pm
		var shape := CollisionShape3D.new()
		if p[5] > 0.0:
			var c := CapsuleShape3D.new()
			c.radius = p[4]
			c.height = p[5]
			shape.shape = c
		else:
			var s := SphereShape3D.new()
			s.radius = p[4]
			shape.shape = s
		# Small bodies have tiny real inertia, which is what makes ragdolls jitter.
		# Rounding it up costs nothing visible and keeps the solver calm.
		body.inertia = Vector3.ONE * p[6] * body_mass_scale
		body.add_child(shape)
		body.set_meta("fighter", self)
		body.set_meta("part", key)
		add_child(body)
		parts[key] = body
		_mass += body.mass
	# His own limbs never collide with each other. Round bellies and short arms overlap
	# constantly, and letting them collide is the usual cause of exploding ragdolls.
	var all := parts.values()
	for i in all.size():
		for j in range(i + 1, all.size()):
			all[i].add_collision_exception_with(all[j])
	for key: String in PARTS:
		if PARTS[key][0] != "":
			_connect_joint(key, at)
	var head: RigidBody3D = parts.head
	head.contact_monitor = true
	head.max_contacts_reported = 6
	head.body_entered.connect(_on_head_hit)


func _connect_joint(key: String, at: Transform3D) -> void:
	var p: Array = PARTS[key]
	var kind := key.trim_suffix("_l").trim_suffix("_r")
	var lim: Array = LIMITS[kind]
	var joint := Generic6DOFJoint3D.new()
	joint.name = "joint_" + key
	joint.transform = at * Transform3D(Basis(), p[2])
	add_child(joint)
	for i in 3:
		var axis := "xyz"[i]
		var range_deg: Vector2 = lim[i]
		if i == 2 and key.ends_with("_l"):
			range_deg = Vector2(-range_deg.y, -range_deg.x) # mirror the left side
		# Godot measures these limits the opposite way round to the limb's rotation.
		joint.set("angular_limit_%s/lower_angle" % axis, deg_to_rad(-range_deg.y))
		joint.set("angular_limit_%s/upper_angle" % axis, deg_to_rad(-range_deg.x))
	joint.exclude_nodes_from_collision = true
	joint.node_a = joint.get_path_to(parts[p[0]])
	joint.node_b = joint.get_path_to(parts[key])
	_joints.append({"key": key, "parent": parts[p[0]], "child": parts[key],
		"mult": lim[3],
		"inertia": body_mass_scale / (1.0 / float(p[6]) + 1.0 / float(PARTS[p[0]][6]))})


## Spring torque that cannot overshoot in a single tick (implicit Euler). A plain
## `spring * error - damping * speed` blows up on light limbs at 60 Hz; this does not.
static func _spring_torque(error: Vector3, speed: Vector3, spring: float, damping: float,
		inertia: float, dt: float) -> Vector3:
	return (error * spring - speed * (damping + spring * dt)) \
			/ (1.0 + dt * (damping + spring * dt) / inertia)


static func _rotation_error(from: Quaternion, to: Quaternion) -> Vector3:
	var q := (to * from.inverse()).normalized()
	if q.w < 0.0:
		q = -q
	var angle := q.get_angle()
	return Vector3.ZERO if angle < 0.0001 else q.get_axis() * angle


func _physics_process(dt: float) -> void:
	if is_puppet:
		_follow_snapshot(dt)
		return
	if eliminated or parts.is_empty():
		return
	_update_timers(dt)
	_check_ground(dt)
	if stiffness > 0.01:
		_balance(dt)
		_stand_and_walk(dt)
	_pose_limbs(dt)
	_fight(dt)
	_grab_and_climb(dt)
	_was = input.buttons
	_head_velocity = parts.head.linear_velocity


func _pressed(button: int) -> bool:
	return input.down(button) and _was & button == 0


func _update_timers(dt: float) -> void:
	_jump_cool -= dt
	_punch_cool -= dt
	_loose = maxf(0.0, _loose - dt)
	control = move_toward(control, 1.0, dt / 0.9)
	for side in _grab_cool:
		_grab_cool[side] -= dt
	if ko:
		_ko_timer -= dt
		if _ko_timer <= 0.0:
			ko = false
			_recover = 0.0
			looks.set_ko(false)
	elif stiffness < 1.0:
		# --- 6. RECOVERY: ramp from limp to standing instead of snapping upright.
		_recover = minf(1.0, _recover + dt / recover_time)
		stiffness = smoothstep(0.0, 1.0, _recover)


# --- 2. UPRIGHT BALANCE ----------------------------------------------------

func _balance(dt: float) -> void:
	var attacking := _arm != Arm.IDLE or _butt_time >= 0.0 or weapon != null \
			or input.down(FighterInput.GRAB_LEFT) or input.down(FighterInput.GRAB_RIGHT)
	var want := _face_yaw
	if attacking:
		want = input.aim_yaw
	elif input.move.length() > 0.1:
		want = atan2(-input.move.x, -input.move.y)
	_face_yaw = lerp_angle(_face_yaw, want, 1.0 - exp(-11.0 * dt))
	var speed := input.move.length()
	# A waddle: lean into the walk and rock from foot to foot.
	var lean := Basis(Vector3.RIGHT, -0.12 * speed) * Basis(Vector3.BACK, 0.13 * sin(_phase) * speed)
	var target := Basis(Vector3.UP, _face_yaw) * lean
	var strength := stiffness * (follow_through if _loose > 0.0 else 1.0)
	if not grounded:
		strength *= 0.6
	for key in ["pelvis", "chest"]:
		var body: RigidBody3D = parts[key]
		var err := _rotation_error(body.global_basis.get_rotation_quaternion(), target.get_rotation_quaternion())
		var spin := body.angular_velocity
		var tilt := Vector3(err.x, 0, err.z)
		var torque := _spring_torque(tilt, Vector3(spin.x, 0, spin.z),
				upright_torque * 0.5, upright_damping * 0.5, 0.9 * body_mass_scale, dt)
		torque.y = _spring_torque(Vector3(0, err.y, 0), Vector3(0, spin.y, 0),
				turn_torque * 0.5, turn_damping * 0.5, 0.9 * body_mass_scale, dt).y
		body.apply_torque(torque * strength)


func _check_ground(dt: float) -> void:
	var pelvis: RigidBody3D = parts.pelvis
	var space := get_world_3d().direct_space_state
	var best := {}
	var reach := HIP_HEIGHT + (0.22 if _jump_cool <= 0.0 else -0.15)
	# Several rays, so he does not drop the moment his middle passes a ledge.
	for off: Vector3 in [Vector3.ZERO, Vector3(0.2, 0, 0), Vector3(-0.2, 0, 0), Vector3(0, 0, 0.2), Vector3(0, 0, -0.2)]:
		var from: Vector3 = pelvis.global_position + off
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * reach,
				Game.LAYER_WORLD | Game.LAYER_PROPS | Game.LAYER_FIGHTERS, _own_rids())
		var hit := space.intersect_ray(q)
		if hit and hit.normal.y > 0.5 and (best.is_empty() or hit.position.y > best.position.y):
			best = hit
	grounded = not best.is_empty()
	_coyote = 0.12 if grounded else _coyote - dt
	_ground_velocity = Vector3.ZERO
	if not grounded or stiffness < 0.02:
		return
	# The legs push the pelvis up to standing height, and push back on whatever is below.
	var other := best.collider as RigidBody3D
	if other:
		_ground_velocity = other.linear_velocity
	elif best.collider is AnimatableBody3D:
		_ground_velocity = (best.collider as AnimatableBody3D).constant_linear_velocity
	var gap: float = HIP_HEIGHT - (pelvis.global_position.y - best.position.y)
	var rise := _body_velocity().y - _ground_velocity.y
	var push := _mass * (stand_spring * stand_spring * gap - 2.0 * stand_damping * stand_spring * rise + 9.8)
	push = clampf(push, 0.0, _mass * 60.0) * stiffness
	pelvis.apply_central_force(Vector3.UP * push * 0.65)
	parts.chest.apply_central_force(Vector3.UP * push * 0.35)
	if other and not other.freeze:
		other.apply_force(Vector3.DOWN * minf(push, _mass * 12.0), best.position - other.global_position)


func _body_velocity() -> Vector3:
	return (parts.pelvis.linear_velocity * parts.pelvis.mass + parts.chest.linear_velocity * parts.chest.mass) \
			/ (parts.pelvis.mass + parts.chest.mass)


# --- 3. PROCEDURAL WALK ----------------------------------------------------

func _stand_and_walk(dt: float) -> void:
	var v := _body_velocity() - _ground_velocity
	var goal := Vector3(input.move.x, 0, input.move.y) * walk_speed
	if weapon and weapon.kind == "blower" and input.down(FighterInput.ATTACK):
		goal *= 0.6
	var grip := walk_accel * stiffness * control * (1.0 if grounded else air_control)
	# In the air, holding nothing keeps your momentum instead of braking.
	if not grounded and goal.length() < 0.1:
		grip = 0.0
	var force := (goal - Vector3(v.x, 0, v.z)) * _mass * grip
	force = force.limit_length(_mass * 32.0)
	parts.pelvis.apply_central_force(force * 0.6)
	parts.chest.apply_central_force(force * 0.4)

	var pace := clampf(Vector2(v.x, v.z).length() / walk_speed, 0.0, 1.3)
	if not grounded:
		pace = 0.9 # legs pedal in mid-air
	_phase = wrapf(_phase + stride_rate * maxf(pace, 0.0) * dt, 0.0, TAU)
	var planted := "l" if cos(_phase) > 0.0 else "r"
	if grounded and pace > 0.15:
		# Press the standing foot into the floor. The equal push up goes through the hips.
		var plant := foot_plant_force * stiffness * absf(cos(_phase))
		parts["lower_leg_" + planted].apply_central_force(Vector3.DOWN * plant)
		parts.pelvis.apply_central_force(Vector3.UP * plant)
		if signf(cos(_phase)) != _step_side:
			_step_side = signf(cos(_phase))
			fx.emit("step", parts["lower_leg_" + planted].global_position, {})

	if input.down(FighterInput.JUMP) and _coyote > 0.0 and _jump_cool <= 0.0 \
			and stiffness > 0.7 and _grabs.l.is_empty() and _grabs.r.is_empty():
		_jump_cool = 0.45
		_coyote = 0.0
		var boost := jump_speed - _body_velocity().y
		for body: RigidBody3D in parts.values():
			body.linear_velocity.y += boost
		fx.emit("jump", parts.pelvis.global_position, {"id": fighter_id})


# --- LIMB POSES: every joint springs toward a target rotation ---------------

func _pose_limbs(dt: float) -> void:
	var speed := clampf(Vector2(_body_velocity().x, _body_velocity().z).length() / walk_speed, 0.0, 1.0)
	if not grounded:
		speed = 1.0
	var pose := {}
	for s in ["l", "r"]:
		var out := 1.0 if s == "r" else -1.0
		var wave := _phase if s == "r" else _phase + PI
		pose["upper_leg_" + s] = _bend(sin(wave) * stride_angle * speed + 0.05, 0.05 * out)
		pose["lower_leg_" + s] = _bend(-maxf(0.0, cos(wave)) * knee_bend * speed - 0.05)
		pose["upper_arm_" + s] = _bend(-sin(wave) * 0.7 * speed, 0.4 * out)
		pose["lower_arm_" + s] = _bend(0.5 + 0.3 * speed)
	if not grounded and stiffness > 0.5: # flap like a panicked bird
		for s in ["l", "r"]:
			pose["upper_arm_" + s] = _bend(0.3 * sin(_phase * 2.0), (1.1 + 0.35 * sin(_phase * 3.0)) * (1.0 if s == "r" else -1.0))
	pose["chest"] = Quaternion.IDENTITY
	pose["head"] = _bend(clampf(input.aim_pitch * 0.4, -0.4, 0.4))
	var hard := {}
	_pose_attack(pose, hard)
	for s in ["l", "r"]:
		if input.down(FighterInput.GRAB_LEFT if s == "l" else FighterInput.GRAB_RIGHT) and not ko:
			var raise := PI * 0.5 + clampf(input.aim_pitch * 1.3 + 0.1, -1.0, 1.35)
			var elbow := 0.15
			if _climbing(s): # hauling himself up: arms fold down and in
				raise = 0.5
				elbow = 1.4
			pose["upper_arm_" + s] = _bend(raise, 0.05 * (1.0 if s == "r" else -1.0))
			pose["lower_arm_" + s] = _bend(elbow)
			hard["upper_arm_" + s] = 2.0
			hard["lower_arm_" + s] = 2.0

	var loose := follow_through if _loose > 0.0 else 1.0
	for j: Dictionary in _joints:
		var key: String = j.key
		var k := maxf(stiffness, 0.015) * float(j.mult) * float(hard.get(key, 1.0))
		if key == "chest" or key == "head":
			k *= loose
		var parent: RigidBody3D = j.parent
		var child: RigidBody3D = j.child
		var basis_q := parent.global_basis.get_rotation_quaternion()
		var target: Quaternion = basis_q * (pose[key] as Quaternion)
		var err := _rotation_error(child.global_basis.get_rotation_quaternion(), target)
		var spin := child.angular_velocity - parent.angular_velocity
		var torque := _spring_torque(err, spin, joint_spring * k, joint_damping * maxf(k, 0.12), j.inertia, dt)
		child.apply_torque(torque)
		parent.apply_torque(-torque)


static func _bend(forward: float, sideways := 0.0) -> Quaternion:
	return Quaternion(Vector3.RIGHT, forward) * Quaternion(Vector3.BACK, sideways)


func _pose_attack(pose: Dictionary, hard: Dictionary) -> void:
	var arm := "upper_arm_" + _punch_side
	var fore := "lower_arm_" + _punch_side
	match _arm:
		Arm.REACH_BACK: # hand down the back of the diaper
			pose.upper_arm_r = _bend(-1.15, -0.25)
			pose.lower_arm_r = _bend(0.75)
			hard.upper_arm_r = 2.5
			hard.lower_arm_r = 2.0
		Arm.AIM: # clump held up beside the ear
			pose.upper_arm_r = _bend(2.5, 0.35)
			pose.lower_arm_r = _bend(1.2)
			hard.upper_arm_r = 2.5
			hard.lower_arm_r = 2.0
		Arm.THROW:
			pose.upper_arm_r = _bend(1.0, 0.0)
			pose.lower_arm_r = _bend(0.1)
			hard.upper_arm_r = 3.0
		Arm.PUNCH_WIND:
			pose[arm] = _bend(-0.7, 0.3 if _punch_side == "r" else -0.3)
			pose[fore] = _bend(2.0)
			hard[arm] = 2.5
		Arm.PUNCH:
			pose[arm] = _bend(1.6 + input.aim_pitch * 0.6)
			pose[fore] = _bend(0.0)
			hard[arm] = 2.5
		Arm.SWING:
			var t := clampf(_arm_time / 0.32, 0.0, 1.0)
			pose.upper_arm_r = _bend(lerpf(2.7, 0.5, t), lerpf(0.5, -0.2, t))
			pose.lower_arm_r = _bend(lerpf(1.2, 0.1, t))
			hard.upper_arm_r = 4.0
			hard.lower_arm_r = 3.0
		Arm.IDLE:
			if weapon:
				pose.upper_arm_r = _bend(1.35 + input.aim_pitch, -0.05) if weapon.is_gun() else _bend(0.6, 0.2)
				pose.lower_arm_r = _bend(0.15 if weapon.is_gun() else 1.1)
				hard.upper_arm_r = 2.0
				hard.lower_arm_r = 2.0
	if _butt_time >= 0.0 and _butt_time < 0.14: # rear back before the headbutt
		pose.head = _bend(-0.6)
		pose.chest = _bend(-0.4)


# --- 5. FLOPPY ATTACKS -----------------------------------------------------

func _fight(dt: float) -> void:
	_arm_time += dt
	if _butt_time >= 0.0:
		_butt_time += dt
	if ko or stiffness < 0.6:
		if _arm != Arm.IDLE:
			_set_arm(Arm.IDLE)
		_butt_time = -1.0
		return
	if _pressed(FighterInput.DROP) and weapon:
		drop_weapon()
	match _arm:
		Arm.IDLE:
			if weapon:
				weapon.tick(self, input.down(FighterInput.ATTACK), _pressed(FighterInput.ATTACK), dt)
			elif input.down(FighterInput.ATTACK) and _punch_cool <= 0.0:
				_set_arm(Arm.REACH_BACK)
				fx.emit("reach", parts.pelvis.global_position, {"id": fighter_id})
			if _arm == Arm.IDLE and _pressed(FighterInput.PUNCH) and _punch_cool <= 0.0:
				_punch_side = "l" if _punch_side == "r" or weapon else "r"
				_set_arm(Arm.PUNCH_WIND)
		Arm.REACH_BACK:
			if _arm_time > 0.32:
				_set_arm(Arm.AIM)
				_charge = 0.0
				looks.show_clump(true)
				fx.emit("squelch", hand_position("r"), {})
		Arm.AIM:
			_charge = minf(1.0, _charge + dt / 0.8)
			if _arm_time > 0.16 and not input.down(FighterInput.ATTACK):
				_throw_clump()
		Arm.THROW:
			if _arm_time > 0.28:
				_set_arm(Arm.IDLE)
		Arm.PUNCH_WIND:
			if _arm_time > 0.11:
				_set_arm(Arm.PUNCH)
				_loose = 0.35
				var dir := input.aim_dir()
				parts["lower_arm_" + _punch_side].apply_central_impulse(dir * punch_impulse)
				parts.chest.apply_central_impulse(dir * punch_impulse * 0.9)
				fx.emit("whoosh", hand_position(_punch_side), {"id": fighter_id})
		Arm.PUNCH:
			if _arm_time < 0.22:
				_strike(hand_position(_punch_side), 0.24, punch_knockback, "punch", 6.0)
			elif _arm_time > 0.34:
				_set_arm(Arm.IDLE)
				_punch_cool = 0.12
		Arm.SWING:
			if weapon and _arm_time < 0.3:
				_strike(hand_position("r") + _hand_dir("r") * 0.45, 0.42, weapon.power(), weapon.kind, weapon.stink())
			elif _arm_time > 0.42:
				_set_arm(Arm.IDLE)
				if weapon:
					weapon.swing_done(self)
	if _pressed(FighterInput.HEADBUTT) and _butt_time < 0.0:
		_butt_time = 0.0
		_hit_this_swing.clear()
	if _butt_time >= 0.14 and _butt_time - dt < 0.14:
		_loose = 0.5
		var dir := (input.aim_dir() + Vector3.UP * 0.1).normalized()
		parts.head.apply_central_impulse(dir * headbutt_impulse)
		parts.chest.apply_central_impulse(dir * headbutt_impulse * 1.3)
		fx.emit("whoosh", parts.head.global_position, {"id": fighter_id})
	elif _butt_time > 0.14 and _butt_time < 0.4:
		_strike(parts.head.global_position + input.aim_dir() * 0.12, 0.36, headbutt_knockback, "headbutt", 9.0)
	elif _butt_time > 0.75:
		_butt_time = -1.0


func _set_arm(state: Arm) -> void:
	_arm = state
	_arm_time = 0.0
	_hit_this_swing.clear()
	if state != Arm.AIM:
		looks.show_clump(false)


func start_swing() -> void:
	_set_arm(Arm.SWING)
	_loose = 0.35
	parts.chest.apply_central_impulse(input.aim_dir() * 14.0)
	parts.lower_arm_r.apply_central_impulse(input.aim_dir() * 6.0)
	fx.emit("whoosh", hand_position("r"), {"id": fighter_id})


func _throw_clump() -> void:
	var dir := (input.aim_dir() + Vector3.UP * 0.07).normalized()
	var from: Vector3 = parts.chest.global_position + Vector3.UP * 0.35 + dir * 0.5
	from += Basis(Vector3.UP, input.aim_yaw) * Vector3(0.25, 0, 0)
	_set_arm(Arm.THROW)
	_loose = 0.3
	_punch_cool = 0.25
	parts.lower_arm_r.apply_central_impulse(dir * punch_impulse)
	parts.chest.apply_central_impulse(dir * 8.0)
	fx.emit("fart", parts.pelvis.global_position, {"id": fighter_id})
	throw_requested.emit("poo", from, dir * lerpf(throw_speed_min, throw_speed_max, _charge))


func hand_position(side: String) -> Vector3:
	return parts["lower_arm_" + side].global_transform * HAND


func _hand_dir(side: String) -> Vector3:
	return -parts["lower_arm_" + side].global_basis.y


func _strike(at: Vector3, radius: float, knock: float, kind: String, stink_added: float) -> void:
	if not Game.is_authority():
		return
	for hit in _overlap(at, radius):
		var body: Object = hit.collider
		var victim := of(body)
		var who: Object = victim if victim else body
		if who in _hit_this_swing:
			continue
		var dir := input.aim_dir()
		if victim:
			_hit_this_swing.append(victim)
			victim.receive_hit(body, dir, knock, stink_added, self)
			fx.emit("hit", at, {"kind": kind, "id": victim.fighter_id})
		elif body is RigidBody3D:
			_hit_this_swing.append(body)
			body.apply_impulse(dir * knock * minf(body.mass, 12.0), at - body.global_position)
			fx.emit("hit", at, {"kind": kind, "id": -1})
		elif body.is_in_group("glass"):
			_hit_this_swing.append(body)
			body.get_meta("shatter").call(dir * 6.0)


## The one place damage happens. Call it only on the authority (see Game.is_authority).
func receive_hit(body: RigidBody3D, dir: Vector3, knock: float, stink_added: float,
		attacker: RagdollFighter) -> void:
	if eliminated or is_puppet:
		return
	stink = minf(stink + stink_added, 300.0)
	if attacker and attacker != self:
		last_attacker = attacker
	var speed := knock * (1.0 + stink / 90.0)
	var push := (dir * Vector3(1, 0.35, 1)).normalized() * speed
	push.y = maxf(push.y, 0.0) + speed * 0.32
	for p: RigidBody3D in parts.values():
		p.linear_velocity += push * 0.8
	body.apply_central_impulse(push * minf(body.mass, 4.0) * 0.8)
	parts.chest.apply_torque_impulse(Vector3.UP.cross(dir) * speed * 1.2)
	control = minf(control, clampf(1.0 - speed / 7.0, 0.0, 0.6))
	_jump_cool = maxf(_jump_cool, 0.2)
	looks.wince()
	# Only his own head being hit hard counts toward a knockout.
	if body == parts.head and speed * 1.25 > ko_threshold:
		knock_out(attacker)
	elif speed > ko_threshold * 1.9:
		knock_out(attacker)


# --- 6. KNOCKOUT -----------------------------------------------------------

func _on_head_hit(other: Node) -> void:
	if ko or eliminated or is_puppet or not Game.is_authority() or of(other) == self:
		return
	var other_v := Vector3.ZERO
	if other is RigidBody3D:
		other_v = other.linear_velocity
		if other.mass < 1.5 and not of(other):
			return # a stapler is not going to knock anyone out
	elif other is AnimatableBody3D and other.has_meta("velocity"):
		other_v = other.get_meta("velocity")
	# Use last tick's speed: by now the solver has already stopped the head.
	if (_head_velocity - other_v).length() > ko_threshold:
		knock_out(of(other))


func knock_out(attacker: RagdollFighter = null) -> void:
	if eliminated:
		return
	if attacker and attacker != self:
		last_attacker = attacker
	_ko_timer = ko_duration
	stiffness = 0.0
	if ko:
		return
	ko = true
	# Tip him over, or he would just crumple into a neat sitting position.
	var v := _body_velocity()
	var tip := Vector3(v.x, 0, v.z).normalized() if Vector2(v.x, v.z).length() > 1.0 else Vector3(parts.chest.global_basis.z)
	parts.chest.apply_central_impulse(tip * 26.0)
	parts.head.apply_central_impulse(tip * 12.0)
	_release("l")
	_release("r")
	if weapon:
		drop_weapon()
	looks.set_ko(true)
	fx.emit("ko", parts.head.global_position, {"id": fighter_id})
	knocked_out.emit(attacker)


# --- 4. GRABBING AND CLIMBING ----------------------------------------------

func _grab_and_climb(dt: float) -> void:
	for side in ["l", "r"]:
		var held := input.down(FighterInput.GRAB_LEFT if side == "l" else FighterInput.GRAB_RIGHT)
		var g: Dictionary = _grabs[side]
		if not held or ko or stiffness < 0.5:
			if not g.is_empty():
				_release(side)
			continue
		if g.is_empty():
			if _grab_cool[side] <= 0.0 and not (side == "r" and (_arm != Arm.IDLE or weapon)):
				_try_grab(side)
			continue
		if not is_instance_valid(g.body) or not g.body.is_inside_tree():
			_release(side)
			continue
		g.time += dt
		# The joint is a spring, so how far it stretches tells us how hard it is pulling.
		var anchor: Vector3 = g.body.global_transform * (g.local as Vector3)
		var pull := hand_position(side).distance_to(anchor) * grab_spring
		var victim := of(g.body)
		g.strain = lerpf(g.strain, pull, 0.35) # ignore one-tick spikes
		if g.strain > grab_break_force or (victim and not victim.ko and g.time > grab_hold_time):
			_release(side)
			_grab_cool[side] = 0.7
			fx.emit("slip", anchor, {})
			continue
		if victim:
			victim.last_attacker = self
		if _climbing(side):
			if parts.pelvis.global_position.y > anchor.y - 0.3:
				_vault()
				return
			var lift := _mass * 9.8 * climb_force * (0.5 if not _grabs.l.is_empty() and not _grabs.r.is_empty() else 1.0)
			if _body_velocity().y > 2.6:
				lift *= 0.3
			var over := Vector3(input.move.x, 0, input.move.y) * _mass * 5.0
			parts.chest.apply_central_force(Vector3.UP * lift * 0.5 + over * 0.5)
			parts.pelvis.apply_central_force(Vector3.UP * lift * 0.5 + over * 0.5)


## Hips are level with his hands: let go and heave himself over. On a taller wall he
## simply grabs again higher up, so holding the grab keys climbs any height.
func _vault() -> void:
	_release("l")
	_release("r")
	_grab_cool = {"l": 0.3, "r": 0.3}
	_jump_cool = 0.25
	var over := Vector3(input.move.x, 0, input.move.y) * 1.5
	for body: RigidBody3D in parts.values():
		body.linear_velocity.y = maxf(body.linear_velocity.y, 4.8)
		body.linear_velocity += over
	fx.emit("jump", centre(), {"id": fighter_id})


## Climbing means: holding something fixed that is not below his waist, and pushing on.
func _climbing(side: String) -> bool:
	var g: Dictionary = _grabs[side]
	if g.is_empty() or not is_instance_valid(g.body) or g.body is RigidBody3D:
		return false
	var anchor: Vector3 = g.body.global_transform * (g.local as Vector3)
	return anchor.y > parts.pelvis.global_position.y - 0.5 \
			and (input.move.length() > 0.2 or input.down(FighterInput.JUMP))


func _try_grab(side: String) -> void:
	var hand := hand_position(side)
	var best: Object = null
	for hit in _overlap(hand, grab_radius):
		# Prefer people over furniture, and furniture over walls.
		if best == null or of(hit.collider) or (hit.collider is RigidBody3D and not of(best)):
			best = hit.collider
	if best == null or best.is_in_group("glass"):
		return
	var joint := Generic6DOFJoint3D.new()
	add_child(joint)
	joint.global_position = hand
	for axis in ["x", "y", "z"]:
		joint.set("linear_limit_%s/enabled" % axis, false)
		joint.set("angular_limit_%s/enabled" % axis, false)
		joint.set("linear_spring_%s/enabled" % axis, true)
		joint.set("linear_spring_%s/stiffness" % axis, grab_spring)
		joint.set("linear_spring_%s/damping" % axis, grab_damping)
	joint.exclude_nodes_from_collision = true
	joint.node_a = joint.get_path_to(best)
	joint.node_b = joint.get_path_to(parts["lower_arm_" + side])
	_grabs[side] = {"joint": joint, "body": best, "time": 0.0, "strain": 0.0,
		"local": best.global_transform.affine_inverse() * hand}
	fx.emit("grab", hand, {})


func _release(side: String) -> void:
	var g: Dictionary = _grabs[side]
	if not g.is_empty() and is_instance_valid(g.joint):
		g.joint.queue_free()
	_grabs[side] = {}


func is_grabbing() -> bool:
	return not _grabs.l.is_empty() or not _grabs.r.is_empty()


func _own_rids() -> Array[RID]:
	var rids: Array[RID] = []
	for body: RigidBody3D in parts.values():
		rids.append(body.get_rid())
	return rids


func _overlap(at: Vector3, radius: float) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = radius
	q.shape = s
	q.transform.origin = at
	q.collision_mask = Game.LAYER_WORLD | Game.LAYER_FIGHTERS | Game.LAYER_PROPS
	q.exclude = _own_rids()
	return get_world_3d().direct_space_state.intersect_shape(q, 12)


# --- WEAPONS AND ELIMINATION -----------------------------------------------

func equip(kind: String) -> void:
	if weapon:
		weapon.free()
	_release("r")
	_set_arm(Arm.IDLE)
	weapon = Weapon.create(kind)
	parts.lower_arm_r.add_child(weapon)
	weapon.position = HAND


func drop_weapon() -> void:
	weapon.queue_free()
	weapon = null


func centre() -> Vector3:
	return parts.pelvis.global_position


func eliminate() -> void:
	eliminated = true
	_release("l")
	_release("r")
	for body: RigidBody3D in parts.values():
		body.freeze = true
		body.collision_layer = 0
	visible = false


# --- ONLINE PLAY HOOKS -----------------------------------------------------
# Guests turn every fighter into a puppet and feed it what the host reports. MatchSync
# packs the same fields into bytes; to_snapshot() is the readable version for tests.

func to_snapshot() -> Dictionary:
	var pose := []
	for body: RigidBody3D in parts.values():
		pose.append(body.global_position)
		pose.append(body.global_basis.get_rotation_quaternion())
	return {"id": fighter_id, "pose": pose, "ko": ko, "stink": stink,
		"out": eliminated, "clump": _arm == Arm.AIM, "weapon": weapon.kind if weapon else "",
		"uses": weapon.uses if weapon else 0}


func make_puppet() -> void:
	is_puppet = true
	for body: RigidBody3D in parts.values():
		body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		body.freeze = true


func apply_snapshot(s: Dictionary) -> void:
	if s.out and not eliminated:
		eliminate()
	if eliminated:
		return
	_snapshot_target = s.pose
	stink = s.stink
	if s.ko != ko:
		ko = s.ko
		looks.set_ko(ko)
	looks.show_clump(s.clump)
	if s.weapon != (weapon.kind if weapon else ""):
		if s.weapon == "":
			drop_weapon()
		else:
			equip(s.weapon)
	if weapon:
		weapon.uses = s.uses


func _follow_snapshot(dt: float) -> void:
	if _snapshot_target.is_empty() or eliminated:
		return
	var blend := 1.0 - exp(-28.0 * dt)
	var i := 0
	for body: RigidBody3D in parts.values():
		var q := body.global_basis.get_rotation_quaternion().slerp(_snapshot_target[i + 1], blend)
		body.global_transform = Transform3D(Basis(q), body.global_position.lerp(_snapshot_target[i], blend))
		i += 2

class_name WeaponDrop extends RigidBody3D
## A weapon floating down on a pair of parachute underpants.

var kind := "megaphone"
var net_id := 0
var is_view := false ## A guest's copy: the host decides where it is.
var _age := 0.0
var _landed := false
var _chute: Node3D
var _look: Node3D


func _ready() -> void:
	mass = 3.0
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = is_view
	collision_layer = 0
	collision_mask = Game.LAYER_WORLD
	lock_rotation = true
	gravity_scale = 0.25
	linear_damp = 1.0
	contact_monitor = true
	max_contacts_reported = 1
	var c := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.3
	c.shape = s
	add_child(c)
	_look = Node3D.new()
	_look.rotation_degrees.x = 60
	_look.scale = Vector3.ONE * 1.5
	add_child(_look)
	Weapon.build_look(_look, kind)
	LowPoly.add(self, LowPoly.ring(0.5, 0.58), Color("ffe066"), Vector3(0, -0.25, 0), Vector3.ONE, Vector3.ZERO, 1.2)
	LowPoly.add(self, LowPoly.tube(1.0, 1.0, 10), Color(1, 0.9, 0.4, 0.13), Vector3(0, 2.2, 0), Vector3(0.42, 5.0, 0.42), Vector3.ZERO, 0.6)
	_chute = Node3D.new()
	add_child(_chute)
	LowPoly.add(_chute, LowPoly.ball(10, 5), Color("fdfdfd"), Vector3(0, 1.7, 0), Vector3(0.95, 0.4, 0.8))
	for x in [-1.0, 1.0]:
		LowPoly.add(_chute, LowPoly.ball(8, 5), Color("ff8fab"), Vector3(0.45 * x, 1.85, -0.4), Vector3.ONE * 0.16)
		LowPoly.add(_chute, LowPoly.tube(), Color("dddddd"), Vector3(0.35 * x, 0.95, 0), Vector3(0.012, 1.4, 0.012), Vector3(0, 0, -22 * x))
	body_entered.connect(func(_b): _land())


func _land() -> void:
	if _landed:
		return
	_landed = true
	gravity_scale = 1.0
	var t := create_tween()
	t.tween_property(_chute, "scale", Vector3(1.3, 0.02, 1.3), 0.4)
	t.tween_callback(_chute.hide)


func _physics_process(dt: float) -> void:
	_age += dt
	_look.rotation.y += dt * 2.0
	if is_view:
		return
	if _age > 28.0 or global_position.y < -20.0:
		queue_free()

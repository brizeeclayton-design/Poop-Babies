class_name SteamVent extends Area3D
## Hisses, then launches anyone standing on it.

signal fx(kind: String, pos: Vector3, data: Dictionary)

const CYCLE := 5.0
const BLOW := 0.7

var offset := 0.0
var _time := 0.0
var _steam: CPUParticles3D
var _blowing := false
var _launched := []


func _ready() -> void:
	_time = offset
	collision_layer = 0
	collision_mask = Game.LAYER_FIGHTERS | Game.LAYER_PROPS
	var c := CollisionShape3D.new()
	var s := CylinderShape3D.new()
	s.radius = 0.6
	s.height = 1.6
	c.shape = s
	c.position.y = 0.8
	add_child(c)
	LowPoly.add(self, LowPoly.tube(1, 1, 12), Color("c1121f"), Vector3(0, 0.03, 0), Vector3(0.72, 0.05, 0.72))
	LowPoly.add(self, LowPoly.tube(1, 1, 12), Color("3b3f46"), Vector3(0, 0.05, 0), Vector3(0.6, 0.05, 0.6))
	for i in 4:
		LowPoly.add(self, LowPoly.cube(), Color("8a8f98"), Vector3(-0.33 + i * 0.22, 0.08, 0), Vector3(0.06, 0.03, 0.95))
	_steam = CPUParticles3D.new()
	_steam.amount = 26
	_steam.lifetime = 0.8
	_steam.mesh = LowPoly.ball(6, 3)
	_steam.material_override = LowPoly.mat(Color(1, 1, 1, 0.5))
	_steam.direction = Vector3.UP
	_steam.spread = 9.0
	_steam.gravity = Vector3.ZERO
	_steam.initial_velocity_min = 5.0
	_steam.initial_velocity_max = 8.0
	_steam.scale_amount_min = 0.1
	_steam.scale_amount_max = 0.28
	_steam.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_steam.emission_sphere_radius = 0.35
	_steam.emitting = false
	add_child(_steam)


func _physics_process(dt: float) -> void:
	_time = fmod(_time + dt, CYCLE)
	var on := _time < BLOW
	if on != _blowing:
		_blowing = on
		_steam.emitting = on
		_launched.clear()
		if on:
			fx.emit("steam", global_position, {})
	if not on or not Game.is_authority():
		return
	for body in get_overlapping_bodies():
		var f := RagdollFighter.of(body)
		if f and not f in _launched and not f.eliminated:
			_launched.append(f)
			f._jump_cool = 0.5
			f.control = 0.3
			for p: RigidBody3D in f.parts.values():
				p.linear_velocity.y = 9.0
		elif not f and body is RigidBody3D and not body in _launched:
			_launched.append(body)
			body.linear_velocity.y = 8.0

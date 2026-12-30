class_name WreckingBall extends Node3D
## Swings through the middle of the stage. The swing direction slowly turns.

signal fx(kind: String, pos: Vector3, data: Dictionary)

const LENGTH := 19.0
const PIVOT := Vector3(0, 20.2, 0)
const SWING := 0.62
const PERIOD := 6.4

var plane_angle := 0.0
var _time := -2.0
var _ball: AnimatableBody3D
var _chain: MeshInstance3D
var _hit_cool := {}


func _ready() -> void:
	_ball = AnimatableBody3D.new()
	_ball.sync_to_physics = false
	_ball.collision_layer = Game.LAYER_WORLD
	_ball.collision_mask = 0
	var c := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.85
	c.shape = s
	_ball.add_child(c)
	LowPoly.add(_ball, LowPoly.ball(10, 7), Color("3d4048"), Vector3.ZERO, Vector3.ONE * 0.88, Vector3.ZERO, 0.0, 0.7)
	LowPoly.add(_ball, LowPoly.ring(0.14, 0.24), Color("3d4048"), Vector3(0, 0.95, 0), Vector3.ONE, Vector3(90, 0, 0))
	add_child(_ball)
	_chain = LowPoly.add(self, LowPoly.tube(), Color("5b606b"), Vector3.ZERO, Vector3(0.06, LENGTH, 0.06))
	_place()


func _place() -> void:
	# It starts hauled back and is held there for the countdown.
	var t := maxf(0.0, _time)
	var a := SWING * cos(TAU * t / PERIOD)
	var side := Vector3(cos(plane_angle + t * 0.05), 0, sin(plane_angle + t * 0.05))
	var arm := side * sin(a) + Vector3.DOWN * cos(a)
	_ball.position = PIVOT + arm * LENGTH
	_chain.position = PIVOT + arm * LENGTH * 0.5
	_chain.quaternion = Quaternion(Vector3.DOWN, arm)


func _physics_process(dt: float) -> void:
	_time += dt
	var before := _ball.global_position
	_place()
	var velocity := (_ball.global_position - before) / dt
	_ball.set_meta("velocity", velocity)
	if not Game.is_authority() or velocity.length() < 3.0:
		return
	for f: RagdollFighter in get_tree().get_nodes_in_group("fighters"):
		_hit_cool[f] = _hit_cool.get(f, 0.0) - dt
		if f.eliminated or _hit_cool[f] > 0.0:
			continue
		for body: RigidBody3D in [f.parts.chest, f.parts.head, f.parts.pelvis]:
			if body.global_position.distance_to(_ball.global_position) < 1.3:
				_hit_cool[f] = 1.5
				f.receive_hit(body, velocity.normalized(), velocity.length() * 0.75, 10.0, null)
				fx.emit("hit", body.global_position, {"kind": "pan", "id": f.fighter_id})
				break

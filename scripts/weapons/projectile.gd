class_name Projectile extends RigidBody3D
## Thrown poo, plungers and bean bombs. Hits are decided on the authority.

signal fx(kind: String, pos: Vector3, data: Dictionary)

const BASE := {
	"poo": {"mass": 0.9, "radius": 0.15, "knock": 3.6, "stink": 10.0, "life": 6.0},
	"plunger": {"mass": 1.2, "radius": 0.13, "knock": 8.0, "stink": 8.0, "life": 6.0},
	"bean": {"mass": 2.0, "radius": 0.15, "knock": 10.0, "stink": 14.0, "life": 1.7},
}
var kind := "poo"
var net_id := 0
var thrower: RagdollFighter
var _age := 0.0
var _last_velocity := Vector3.ZERO
var _done := false
var _beep := 0.0


static func create(which: String, from: RagdollFighter, pos: Vector3, velocity: Vector3) -> Projectile:
	var p := Projectile.new()
	p.kind = which
	p.thrower = from
	p.position = pos
	p.linear_velocity = velocity
	p._last_velocity = velocity
	return p


func _ready() -> void:
	var d: Dictionary = BASE[kind]
	mass = d.mass
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 4
	collision_layer = Game.LAYER_PROJECTILES
	collision_mask = Game.LAYER_WORLD | Game.LAYER_FIGHTERS | Game.LAYER_PROPS
	gravity_scale = 0.75 if kind == "plunger" else 1.0
	var c := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = d.radius
	c.shape = s
	add_child(c)
	if thrower:
		for body in thrower.parts.values():
			add_collision_exception_with(body)
	build_look(self, kind)
	match kind:
		"poo":
			angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
		"plunger":
			lock_rotation = true
			look_at_from_position(position, position + linear_velocity, Vector3.UP)
		"bean":
			var pm := PhysicsMaterial.new()
			pm.bounce = 0.4
			physics_material_override = pm
	body_entered.connect(_on_body)


static func build_look(n: Node3D, which: String) -> void:
	match which:
		"poo":
			n.add_child(FighterLooks.make_poo())
		"plunger":
			LowPoly.add(n, LowPoly.tube(), Color("c98b4b"), Vector3(0, 0, 0.3), Vector3(0.03, 0.5, 0.03), Vector3(90, 0, 0))
			LowPoly.add(n, LowPoly.tube(0.45, 1.0), Color("d33f3f"), Vector3.ZERO, Vector3(0.15, 0.15, 0.15), Vector3(90, 0, 0))
		"bean":
			var look := Node3D.new()
			look.position.y = 0.14
			n.add_child(look)
			Weapon.build_look(look, "bean")


func _physics_process(dt: float) -> void:
	_age += dt
	_last_velocity = linear_velocity
	if kind == "bean":
		_beep -= dt
		if _beep <= 0.0:
			_beep = maxf(0.08, 0.35 * (1.0 - _age / float(BASE.bean.life)))
			fx.emit("beep", global_position, {})
		if _age > BASE.bean.life and not _done:
			_explode()
	elif _age > BASE[kind].life or global_position.y < -40.0:
		queue_free()


func _on_body(body: Node) -> void:
	if _done or kind == "bean":
		return
	_done = true
	var dir := _last_velocity.normalized()
	var victim := RagdollFighter.of(body)
	if Game.is_authority():
		var d: Dictionary = BASE[kind]
		if victim:
			var fast := clampf(_last_velocity.length() / 16.0, 0.7, 1.35)
			victim.receive_hit(body, dir, d.knock * fast, d.stink, thrower)
		elif body is RigidBody3D:
			body.apply_central_impulse(dir * d.knock * minf(body.mass, 10.0))
		elif body.is_in_group("glass"):
			body.get_meta("shatter").call(dir * 6.0)
	fx.emit("splat" if kind == "poo" else "stick", global_position,
			{"dir": dir, "on": body if body.is_inside_tree() else null, "id": victim.fighter_id if victim else -1})
	queue_free()


func _explode() -> void:
	_done = true
	fx.emit("explode", global_position, {})
	if Game.is_authority():
		for v: RagdollFighter in get_tree().get_nodes_in_group("fighters"):
			var to: Vector3 = v.parts.chest.global_position - global_position
			if not v.eliminated and to.length() < 4.5:
				var fall := 1.0 - 0.6 * to.length() / 4.5
				var up := (to.normalized() + Vector3.UP * 0.5).normalized()
				v.receive_hit(v.parts.chest, up, BASE.bean.knock * fall, BASE.bean.stink, thrower)
		for b in get_tree().get_nodes_in_group("props"):
			var to: Vector3 = b.global_position - global_position
			if b is RigidBody3D and to.length() < 5.0:
				b.apply_central_impulse((to.normalized() + Vector3.UP) * minf(b.mass, 25.0) * 6.0)
		for g in get_tree().get_nodes_in_group("glass"):
			if g.global_position.distance_to(global_position) < 5.0:
				g.get_meta("shatter").call((g.global_position - global_position).normalized() * 6.0)
	queue_free()

extends Node3D
## Automated physics checks. Run this scene (F6) and read the Output panel.

var failed := 0


func check(what: String, ok: bool, detail: String) -> void:
	print("%s  %s  (%s)" % ["PASS" if ok else "FAIL", what, detail])
	if not ok:
		failed += 1


func make_floor(center: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.position = center
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	add_child(b)
	return b


func make_fighter(id: int, pos: Vector3, yaw := 0.0) -> RagdollFighter:
	var f := RagdollFighter.new()
	add_child(f)
	f.setup(id, pos, yaw)
	return f


func steps(n: int, each := Callable()) -> void:
	for i in n:
		await get_tree().physics_frame
		if each.is_valid():
			each.call()


func tilt(f: RagdollFighter) -> float:
	return rad_to_deg(f.parts.chest.global_basis.y.angle_to(Vector3.UP))


## Largest gap between two bones at a joint. Rises when a ragdoll is coming apart.
func joint_gap(f: RagdollFighter) -> float:
	var worst := 0.0
	for key in f.PARTS:
		var p: Array = f.PARTS[key]
		if p[0] != "":
			var a: Vector3 = f.parts[p[0]].global_transform * ((p[2] as Vector3) - (f.PARTS[p[0]][1] as Vector3))
			var b: Vector3 = f.parts[key].global_transform * ((p[2] as Vector3) - (p[1] as Vector3))
			worst = maxf(worst, a.distance_to(b))
	return worst


func top_spin(f: RagdollFighter) -> float:
	var worst := 0.0
	for b in f.parts.values():
		worst = maxf(worst, b.angular_velocity.length())
	return worst


func _ready() -> void:
	make_floor(Vector3(0, -0.5, 0), Vector3(200, 1, 200))
	var m := {"a": 0.0, "b": 0.0, "c": 0.0}

	var f := make_fighter(0, Vector3.ZERO)
	await steps(120)
	await steps(120, func(): m.a = maxf(m.a, top_spin(f)); m.b = maxf(m.b, tilt(f)))
	check("stands still without jitter", m.a < 1.0 and m.b < 10.0 and absf(f.centre().y - 0.64) < 0.08,
			"max spin %.2f rad/s, tilt %.1f deg, hip height %.2f" % [m.a, m.b, f.centre().y])

	f.input.move = Vector2(1, 0)
	await steps(90)
	var x0 := f.centre().x
	m.b = 0.0
	m.c = 0.0
	m.a = 9.0
	await steps(120, func():
		m.b = maxf(m.b, tilt(f))
		var knee: float = (f.parts.upper_leg_l.global_basis.inverse() * f.parts.lower_leg_l.global_basis).get_euler().x
		m.c = maxf(m.c, -knee)
		m.a = minf(m.a, -knee))
	var speed := (f.centre().x - x0) / 2.0
	check("walks", speed > 3.0 and m.b < 40.0 and m.c - m.a > 0.4, "%.1f m/s, max tilt %.0f deg, knee swings %.1f rad" % [speed, m.b, m.c - m.a])
	var faces: Vector3 = -f.parts.pelvis.global_basis.z
	check("faces where he walks", faces.x > 0.8, "facing dot %.2f" % faces.x)

	f.input.move = Vector2(-1, 0)
	m.b = 0.0
	await steps(60, func(): m.b = maxf(m.b, tilt(f)))
	check("wobbles but survives a sharp turn", m.b > 4.0 and m.b < 60.0, "max tilt %.0f deg" % m.b)
	f.input.move = Vector2.ZERO
	await steps(60)

	m.a = 0.0
	f.input.press(FighterInput.JUMP)
	await steps(3)
	f.input.buttons = 0
	await steps(80, func(): m.a = maxf(m.a, f.centre().y))
	check("jumps", m.a > 1.6 and m.a < 3.0, "peak hip height %.2f m" % m.a)
	await steps(60)

	var start := f.centre()
	f.receive_hit(f.parts.chest, Vector3.RIGHT, 3.6, 10.0, null)
	await steps(120)
	var pushed := f.centre().distance_to(start)
	check("one clump shoves him", pushed > 0.6 and pushed < 5.0 and tilt(f) < 15.0, "moved %.1f m, tilt after %.0f" % [pushed, tilt(f)])

	f.knock_out()
	m.a = 0.0
	await steps(110, func(): m.a = maxf(m.a, tilt(f)))
	var low: float = f.centre().y
	check("goes limp when knocked out", m.a > 40.0 and low < 0.5, "tilt %.0f deg, hip height %.2f" % [m.a, low])
	await steps(260)
	check("gets back up", tilt(f) < 15.0 and f.centre().y > 0.55, "tilt %.0f deg, hip height %.2f" % [tilt(f), f.centre().y])

	# Head KO threshold: a slow bump must not count, a fast one must.
	for v: float in [4.0, 12.0]:
		var ball := RigidBody3D.new()
		ball.mass = 6.0
		ball.gravity_scale = 0.0
		var c := CollisionShape3D.new()
		c.shape = SphereShape3D.new()
		c.shape.radius = 0.2
		ball.add_child(c)
		add_child(ball)
		ball.global_position = f.parts.head.global_position + Vector3(0, 0.05, 1.2)
		ball.linear_velocity = Vector3(0, 0, -v)
		await steps(30)
		check("head hit at %.0f m/s" % v, f.ko == (v > f.ko_threshold), "ko=%s" % f.ko)
		ball.queue_free()
		await steps(60)
	f.queue_free()

	# Punch and headbutt someone.
	var a := make_fighter(1, Vector3(20, 0, 0))
	var b := make_fighter(2, Vector3(20, 0, -0.95), PI)
	await steps(60)
	a.input.press(FighterInput.PUNCH)
	await steps(40)
	a.input.buttons = 0
	check("punch lands", b.stink > 0.0, "stink %.0f" % b.stink)
	await steps(60)
	b.queue_free()
	b = make_fighter(2, a.centre() + Vector3(0, -0.64, -0.95), PI)
	await steps(50)
	a.input.press(FighterInput.HEADBUTT)
	await steps(50)
	a.input.buttons = 0
	check("headbutt lands", b.stink > 0.0, "stink %.0f, ko=%s" % [b.stink, b.ko])
	b.queue_free()
	await steps(90)

	# Throw: the clump must leave his hand and fly forward.
	var got := []
	a.throw_requested.connect(func(kind, pos, vel): got.append([kind, pos, vel]))
	a.input.press(FighterInput.ATTACK)
	await steps(45)
	var reach: Vector3 = a.parts.pelvis.global_basis.inverse() * (a.hand_position("r") - a.centre())
	a.input.buttons = 0
	await steps(20)
	check("throws poo", got.size() == 1 and got[0][2].z < -8.0, "%s, hand at %s" % [got, reach])
	a.queue_free()

	# Grab and drag.
	a = make_fighter(3, Vector3(40, 0, 0))
	b = make_fighter(4, Vector3(40, 0, -0.95), PI)
	await steps(50)
	a.input.press(FighterInput.GRAB_LEFT)
	a.input.press(FighterInput.GRAB_RIGHT)
	await steps(40)
	var held := a.is_grabbing()
	var bz := b.centre().z
	a.input.move = Vector2(0, 1)
	await steps(90)
	check("grabs and drags", held and b.centre().z - bz > 0.7, "grabbed=%s, dragged %.1f m" % [held, b.centre().z - bz])
	a.queue_free()
	b.queue_free()

	# Climb a ledge he cannot jump onto.
	make_floor(Vector3(60, 1.1, -3.0), Vector3(6, 2.2, 4))
	a = make_fighter(5, Vector3(60, 0, 0))
	await steps(30)
	a.input.aim_pitch = 0.75
	a.input.move = Vector2(0, -1)
	a.input.press(FighterInput.JUMP)
	await steps(8)
	a.input.buttons = FighterInput.GRAB_LEFT | FighterInput.GRAB_RIGHT
	m.a = 0.0
	m.b = 0.0
	await steps(200, func():
		m.b = maxf(m.b, a.centre().y)
		if a.is_grabbing(): m.a += 1.0
		if a.centre().z < -2.0: a.input.move = Vector2.ZERO)
	a.input.buttons = 0
	await steps(60)
	check("climbs a 2.2 m wall", a.centre().y > 2.6, "hip height %.2f, peak %.2f, held on for %d ticks" % [a.centre().y, m.b, m.a])
	a.queue_free()

	# Abuse: 6 fighters in a pile, random shoves and knockouts for 20 seconds.
	var mob: Array[RagdollFighter] = []
	for i in 6:
		mob.append(make_fighter(i, Vector3(-40 + (i % 3) * 0.9, 0.1 + (i / 3) * 0.1, (i / 3) * 0.9)))
	m.a = 0.0
	m.b = 0.0
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 1200:
		await get_tree().physics_frame
		if i % 12 == 0:
			var v: RagdollFighter = mob[r.randi() % 6]
			var part: RigidBody3D = v.parts.values()[r.randi() % 11]
			part.apply_central_impulse(Vector3(r.randf_range(-1, 1), r.randf_range(-0.3, 1), r.randf_range(-1, 1)) * 40.0)
			v.input.move = Vector2(-40 - v.centre().x, -v.centre().z).limit_length(1.0)
			v.input.buttons = r.randi() & 63
			if r.randf() < 0.1:
				v.knock_out()
		for v in mob:
			m.a = maxf(m.a, joint_gap(v))
			m.b = maxf(m.b, v.parts.chest.linear_velocity.length())
	check("nothing explodes in a brawl", m.a < 0.35 and m.b < 30.0, "worst joint gap %.2f m, top speed %.1f m/s" % [m.a, m.b])
	for v in mob:
		v.input = FighterInput.new()
	await steps(400)
	var up := mob.filter(func(v): return tilt(v) < 25.0).size()
	check("everyone gets back up", up == 6, "%d of 6 standing" % up)

	# Online groundwork: input survives the wire, and a puppet follows a snapshot.
	var i1 := FighterInput.new()
	i1.move = Vector2(0.6, -0.8)
	i1.aim_yaw = 2.1
	i1.aim_pitch = -0.4
	i1.buttons = 37
	var i2 := FighterInput.new()
	i2.from_bytes(i1.to_bytes())
	check("input packs into 7 bytes", i2.buttons == 37 and i2.move.distance_to(i1.move) < 0.02 and absf(i2.aim_yaw - 2.1) < 0.001 and absf(i2.aim_pitch + 0.4) < 0.001, "%s %s" % [i2.move, i2.aim_yaw])
	var ghost := make_fighter(0, Vector3(-60, 0, 0))
	ghost.make_puppet()
	for body in ghost.parts.values(): # it stands inside the original here, so no touching
		body.collision_layer = 0
		body.collision_mask = 0
	mob[0].input.move = Vector2(1, 0)
	mob[0].equip("pan")
	for i in 120:
		await get_tree().physics_frame
		if i % 3 == 0:
			ghost.apply_snapshot(bytes_to_var(var_to_bytes(mob[0].to_snapshot())))
	check("puppet follows a remote fighter", ghost.centre().distance_to(mob[0].centre()) < 1.1 and ghost.weapon != null, "lag %.2f m" % ghost.centre().distance_to(mob[0].centre()))

	# Same seed, same map.
	for stage in 3:
		var prints := []
		for k in 2:
			var arena := Arena.create(stage, 4242)
			add_child(arena)
			var h := []
			for n in arena.get_children():
				if n is Node3D:
					h.append(n.position.snappedf(0.001))
			prints.append(hash(h))
			arena.free()
		check("%s is the same for the same seed" % Game.STAGE_NAMES[stage], prints[0] == prints[1], str(prints))
	print("RESULT: %s" % ("all checks passed" if failed == 0 else "%d failed" % failed))
	get_tree().quit(failed)

class_name FighterLooks extends RefCounted
## Dresses the ragdoll in low-poly meshes: round belly, cute face, facial hair, diaper.
## Purely visual, so change anything here without touching the physics.

const NAMES := ["Big Gary", "Uncle Lou", "Meatball Mike", "Sir Dumps", "Tony Two-Ply", "Grandpa Gus"]
const COLORS := [Color("ff5a5f"), Color("3da5ff"), Color("ffc93c"), Color("59d36b"), Color("c77dff"), Color("ff924c")]
const SKINS := [Color("f7c6a3"), Color("c98a5e"), Color("ffd9bd"), Color("8d5a3b"), Color("eab08a"), Color("f3c9b0")]
const HAIRS := [Color("5b3a22"), Color("22201f"), Color("d9772b"), Color("1c1614"), Color("7a4a24"), Color("e6e6e6")]
const POO := Color("6b3f1d")
const POO_LIGHT := Color("84522a")

var _f: RagdollFighter
var _pupils := []
var _ko_eyes := []
var _whites := []
var _lids := []
var _mouth: MeshInstance3D
var _clump: Node3D
var _stars: Node3D
var _tween: Tween


func dress(f: RagdollFighter, id: int) -> void:
	_f = f
	var i := id % NAMES.size()
	f.display_name = NAMES[i]
	var skin: Color = SKINS[i]
	var hair: Color = HAIRS[i]
	var team: Color = COLORS[i]
	var ball := LowPoly.ball()

	# Diaper: puffy white pants, coloured waistband, side tabs and a saggy seat.
	var pelvis: Node3D = f.parts.pelvis
	var white := Color("f7f5ee")
	LowPoly.add(pelvis, LowPoly.ball(12, 7), white, Vector3(0, -0.02, 0), Vector3(0.37, 0.29, 0.35))
	LowPoly.add(pelvis, ball, white.darkened(0.05), Vector3(0, -0.08, 0.17), Vector3(0.25, 0.2, 0.2))
	LowPoly.add(pelvis, LowPoly.tube(1.0, 1.0, 12), team, Vector3(0, 0.13, 0), Vector3(0.355, 0.07, 0.335))
	for x in [-1.0, 1.0]:
		LowPoly.add(pelvis, LowPoly.cube(), Color.WHITE, Vector3(0.17 * x, 0.08, -0.30), Vector3(0.12, 0.08, 0.04), Vector3(0, -28 * x, 8 * x))
		LowPoly.add(pelvis, ball, team, Vector3(0.17 * x, 0.08, -0.325), Vector3.ONE * 0.025)

	# Belly, moobs, belly button and a little chest hair.
	var chest: Node3D = f.parts.chest
	LowPoly.add(chest, LowPoly.ball(12, 7), skin, Vector3(0, -0.05, -0.05), Vector3(0.39, 0.35, 0.38))
	LowPoly.add(chest, ball, skin, Vector3(0, 0.16, 0.0), Vector3(0.35, 0.2, 0.26))
	for x in [-1.0, 1.0]:
		LowPoly.add(chest, ball, skin.lightened(0.04), Vector3(0.14 * x, 0.12, -0.2), Vector3(0.14, 0.1, 0.1))
	LowPoly.add(chest, ball, skin.darkened(0.45), Vector3(0, -0.1, -0.425), Vector3(0.026, 0.03, 0.015))
	if i % 2 == 0:
		for p in [Vector3(0, 0.17, -0.25), Vector3(0.04, 0.13, -0.27), Vector3(-0.04, 0.13, -0.27)]:
			LowPoly.add(chest, LowPoly.cube(), hair, p, Vector3(0.035, 0.05, 0.03), Vector3(0, 0, p.x * 500))

	for s in ["l", "r"]:
		var x := 1.0 if s == "r" else -1.0
		LowPoly.add(f.parts["upper_arm_" + s], LowPoly.capsule(0.115, 0.42), skin)
		var fore: Node3D = f.parts["lower_arm_" + s]
		LowPoly.add(fore, LowPoly.capsule(0.095, 0.36), skin, Vector3(0, 0.02, 0))
		LowPoly.add(fore, ball, skin.lightened(0.05), RagdollFighter.HAND, Vector3(0.115, 0.105, 0.115))
		LowPoly.add(fore, ball, skin.lightened(0.05), RagdollFighter.HAND + Vector3(-0.07 * x, 0.03, -0.06), Vector3(0.045, 0.06, 0.045))
		LowPoly.add(f.parts["upper_leg_" + s], LowPoly.capsule(0.155, 0.38), skin)
		var shin: Node3D = f.parts["lower_leg_" + s]
		LowPoly.add(shin, LowPoly.capsule(0.12, 0.3), skin, Vector3(0, 0.03, 0))
		LowPoly.add(shin, LowPoly.tube(1.0, 1.0), team, Vector3(0, -0.03, 0), Vector3(0.128, 0.05, 0.128))
		LowPoly.add(shin, LowPoly.tube(1.0, 1.0), Color.WHITE, Vector3(0, -0.085, 0), Vector3(0.13, 0.08, 0.13))
		LowPoly.add(shin, ball, Color.WHITE, Vector3(0, -0.12, -0.07), Vector3(0.125, 0.075, 0.19))

	_build_face(f.parts.head, i, skin, hair)
	_build_clump(f.parts.lower_arm_r)
	_blink_loop()


func _build_face(head: Node3D, i: int, skin: Color, hair: Color) -> void:
	var ball := LowPoly.ball()
	LowPoly.add(head, LowPoly.ball(12, 8), skin, Vector3.ZERO, Vector3(0.31, 0.29, 0.29))
	LowPoly.add(head, ball, skin, Vector3(0, -0.13, -0.05), Vector3(0.25, 0.15, 0.23)) # double chin
	LowPoly.add(head, ball, skin.darkened(0.08), Vector3(0, -0.03, -0.3), Vector3(0.05, 0.045, 0.05))
	for x in [-1.0, 1.0]:
		LowPoly.add(head, ball, skin.darkened(0.06), Vector3(0.31 * x, 0.0, 0.0), Vector3(0.05, 0.08, 0.06))
		LowPoly.add(head, ball, skin.lerp(Color("ff6f7d"), 0.5), Vector3(0.18 * x, -0.06, -0.225), Vector3(0.055, 0.04, 0.03))
		var eye := Vector3(0.105 * x, 0.055, -0.245)
		_whites.append(LowPoly.add(head, LowPoly.ball(12, 8), Color.WHITE, eye, Vector3(0.078, 0.092, 0.05)))
		_pupils.append(LowPoly.add(head, LowPoly.ball(12, 8), Color("1d1b22"), eye + Vector3(-0.012 * x, -0.004, -0.032), Vector3(0.05, 0.06, 0.03)))
		_pupils.append(LowPoly.add(head, ball, Color.WHITE, eye + Vector3(0.012, 0.024, -0.058), Vector3.ONE * 0.017, Vector3.ZERO, 0.6))
		var lid := LowPoly.add(head, LowPoly.ball(12, 8), skin.darkened(0.1), eye + Vector3(0, 0, -0.012), Vector3(0.084, 0.098, 0.058))
		lid.visible = false
		_lids.append(lid)
		LowPoly.add(head, LowPoly.cube(), hair, eye + Vector3(0.005 * x, 0.12, -0.01), Vector3(0.11, 0.028, 0.04), Vector3(0, -15 * x, 9 * x))
		for r in [45.0, -45.0]:
			var bar := LowPoly.add(head, LowPoly.cube(), Color("1d1b22"), eye + Vector3(0, 0, -0.045), Vector3(0.13, 0.03, 0.02), Vector3(0, 0, r))
			bar.visible = false
			_ko_eyes.append(bar)
	_mouth = LowPoly.add(head, ball, Color("7a2430"), Vector3(0, -0.13, -0.265), Vector3(0.055, 0.02, 0.03))
	match i:
		0: # moustache and a comb-over
			for x in [-1.0, 1.0]:
				LowPoly.add(head, ball, hair, Vector3(0.06 * x, -0.085, -0.285), Vector3(0.075, 0.03, 0.035), Vector3(0, 0, -14 * x))
			for k in 4:
				LowPoly.add(head, LowPoly.cube(), hair, Vector3(-0.09 + k * 0.06, 0.285 - absf(k - 1.5) * 0.012, 0.0), Vector3(0.03, 0.02, 0.3), Vector3(0, 12, 0))
		1: # full beard
			LowPoly.add(head, ball, hair, Vector3(0, -0.2, -0.1), Vector3(0.24, 0.13, 0.2))
			LowPoly.add(head, ball, hair, Vector3(0, 0.12, 0.08), Vector3(0.29, 0.2, 0.25))
		2: # ginger mohawk and sideburns
			for k in 5:
				LowPoly.add(head, LowPoly.tube(0.0, 1.0, 5), hair, Vector3(0, 0.33 - absf(k - 2) * 0.035, -0.14 + k * 0.08), Vector3(0.05, 0.16, 0.05), Vector3(-25 + k * 14, 0, 0))
			for x in [-1.0, 1.0]:
				LowPoly.add(head, LowPoly.cube(), hair, Vector3(0.27 * x, -0.08, -0.1), Vector3(0.05, 0.16, 0.1))
		3: # curled moustache, monocle, top hat
			for x in [-1.0, 1.0]:
				LowPoly.add(head, ball, hair, Vector3(0.07 * x, -0.08, -0.285), Vector3(0.08, 0.02, 0.03), Vector3(0, 0, 16 * x))
			LowPoly.add(head, LowPoly.ring(0.085, 0.105), Color("e8c04a"), Vector3(0.105, 0.055, -0.3), Vector3.ONE, Vector3(90, 0, 0), 0.0, 0.8)
			LowPoly.add(head, LowPoly.tube(), Color("26222c"), Vector3(0, 0.25, 0), Vector3(0.27, 0.03, 0.27))
			LowPoly.add(head, LowPoly.tube(1.08, 1.0), Color("26222c"), Vector3(0, 0.38, 0), Vector3(0.17, 0.25, 0.17))
			LowPoly.add(head, LowPoly.tube(), COLORS[3], Vector3(0, 0.29, 0), Vector3(0.178, 0.05, 0.178))
		4: # slick hair and goatee
			LowPoly.add(head, ball, hair, Vector3(0, 0.15, 0.06), Vector3(0.3, 0.19, 0.27))
			LowPoly.add(head, ball, hair, Vector3(0, -0.215, -0.22), Vector3(0.06, 0.06, 0.05))
		5: # white tufts, big moustache, glasses
			for x in [-1.0, 1.0]:
				LowPoly.add(head, ball, hair, Vector3(0.28 * x, 0.07, 0.08), Vector3(0.09, 0.12, 0.14))
				LowPoly.add(head, ball, hair, Vector3(0.07 * x, -0.09, -0.285), Vector3(0.09, 0.045, 0.045), Vector3(0, 0, -20 * x))
				LowPoly.add(head, LowPoly.ring(0.085, 0.102), Color("333333"), Vector3(0.105 * x, 0.055, -0.3), Vector3.ONE, Vector3(90, 0, 0))
	_stars = Node3D.new()
	_stars.position.y = 0.45
	_stars.visible = false
	head.add_child(_stars)
	for k in 4:
		var a := TAU * k / 4.0
		LowPoly.add(_stars, LowPoly.ball(4, 2), Color("ffe066"), Vector3(cos(a), 0, sin(a)) * 0.34, Vector3.ONE * 0.06, Vector3.ZERO, 1.0)


func _build_clump(hand: Node3D) -> void:
	_clump = make_poo()
	_clump.position = RagdollFighter.HAND + Vector3(0, -0.12, 0)
	_clump.visible = false
	hand.add_child(_clump)


## A swirly clump with green stink wisps and flies. Also used by the thrown version.
static func make_poo() -> Node3D:
	var n := Node3D.new()
	var ball := LowPoly.ball(8, 5)
	LowPoly.add(n, ball, POO, Vector3(0, -0.05, 0), Vector3(0.17, 0.09, 0.17))
	LowPoly.add(n, ball, POO_LIGHT, Vector3(0.01, 0.03, 0), Vector3(0.125, 0.075, 0.125))
	LowPoly.add(n, ball, POO, Vector3(-0.01, 0.1, 0), Vector3(0.08, 0.06, 0.08))
	LowPoly.add(n, LowPoly.tube(0.0, 1.0, 6), POO_LIGHT, Vector3(0, 0.17, 0), Vector3(0.045, 0.09, 0.045), Vector3(12, 0, 14))
	LowPoly.add(n, LowPoly.ball(8, 5), Color(0.55, 0.85, 0.2, 0.16), Vector3(0, 0.03, 0), Vector3.ONE * 0.3)
	n.add_child(stink_cloud(14, 0.22))
	for k in 3:
		var a := TAU * k / 3.0
		LowPoly.add(n, ball, Color("15151a"), Vector3(cos(a) * 0.26, 0.12 + 0.05 * k, sin(a) * 0.26), Vector3.ONE * 0.016)
	return n


static func stink_cloud(amount: int, spread: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.9
	p.mesh = LowPoly.ball(6, 3)
	p.material_override = LowPoly.mat(Color(0.6, 0.85, 0.25, 0.4))
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = spread
	p.direction = Vector3.UP
	p.spread = 25.0
	p.gravity = Vector3.UP * 0.6
	p.initial_velocity_min = 0.2
	p.initial_velocity_max = 0.6
	p.scale_amount_min = 0.03
	p.scale_amount_max = 0.075
	var c := Curve.new()
	c.add_point(Vector2(0, 0.3))
	c.add_point(Vector2(0.4, 1))
	c.add_point(Vector2(1, 0))
	p.scale_amount_curve = c
	return p


func show_clump(on: bool) -> void:
	if _clump.visible != on:
		_clump.visible = on
		_face(0.075 if on else 0.02)


func set_ko(on: bool) -> void:
	for m in _pupils + _whites:
		m.visible = not on
	for m in _ko_eyes:
		m.visible = on
	_stars.visible = on
	_face(0.08 if on else 0.02)
	if on:
		var t := _f.create_tween().set_loops(12)
		t.tween_property(_stars, "rotation:y", TAU, 0.6).from(0.0)


func wince() -> void:
	if _f.ko:
		return
	_face(0.09)
	_shut(0.18)
	if _tween:
		_tween.kill()
	_tween = _f.create_tween()
	_tween.tween_interval(0.45)
	_tween.tween_callback(func(): if not _f.ko: _face(0.02))


func _face(open: float) -> void:
	_mouth.scale = Vector3(0.05 + open * 0.2, open, 0.03)


func _shut(seconds: float) -> void:
	for l in _lids:
		l.visible = true
	_f.create_tween().tween_callback(func():
		for l in _lids:
			l.visible = false).set_delay(seconds)


func _blink_loop() -> void:
	var t := _f.create_tween().set_loops()
	t.tween_interval(randf_range(2.0, 4.0))
	t.tween_callback(func(): if not _f.ko: _shut(0.11))

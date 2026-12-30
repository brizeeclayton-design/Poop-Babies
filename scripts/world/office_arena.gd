class_name OfficeArena extends Arena
## Top floor of an office block. The windows are only glass.

const CARPETS := [Color("6d8bb3"), Color("8a7fb0"), Color("6fa08c"), Color("b08a6d")]
const WALL := Color("efe9dd")
const WOOD := Color("c8965a")


func _generate() -> void:
	var w := rng.randf_range(20.0, 24.0)
	var d := rng.randf_range(15.0, 18.0)
	var carpet: Color = CARPETS[rng.randi() % CARPETS.size()]
	# The floor is a ring of four slabs when there is a hole in the middle.
	var hole := Vector2(rng.randf_range(3.5, 5.0), rng.randf_range(3.0, 4.2)) if rng.randf() < 0.6 else Vector2.ZERO
	var mid := Vector3(rng.randf_range(-3, 3), 0, rng.randf_range(-1.5, 1.5)) if hole != Vector2.ZERO else Vector3.ZERO
	if hole == Vector2.ZERO:
		_floor(Vector3.ZERO, Vector2(w, d), carpet)
	else:
		var left := mid.x - hole.x / 2 + w / 2
		var right := w / 2 - mid.x - hole.x / 2
		var back := mid.z - hole.y / 2 + d / 2
		var front := d / 2 - mid.z - hole.y / 2
		_floor(Vector3(-w / 2 + left / 2, 0, 0), Vector2(left, d), carpet)
		_floor(Vector3(w / 2 - right / 2, 0, 0), Vector2(right, d), carpet)
		_floor(Vector3(mid.x, 0, -d / 2 + back / 2), Vector2(hole.x, back), carpet)
		_floor(Vector3(mid.x, 0, d / 2 - front / 2), Vector2(hole.x, front), carpet)
		for s in [-1, 1]:
			deco(LowPoly.cube(), mid + Vector3(s * (hole.x / 2 + 0.1), 0.01, 0), Vector3(0.2, 0.03, hole.y + 0.4), Color("f7b61b"))
			deco(LowPoly.cube(), mid + Vector3(0, 0.01, s * (hole.y / 2 + 0.1)), Vector3(hole.x, 0.03, 0.2), Color("f7b61b"))
	_tower_below(w, d, mid, hole)
	_windows(w, d)
	_boss_stage(w, d)
	place_spawns()
	place_drops()
	_rooms()
	_scatter()


func _floor(c: Vector3, size: Vector2, carpet: Color) -> void:
	box(c + Vector3.DOWN * 0.3, Vector3(size.x, 0.6, size.y), WALL.darkened(0.2))
	deco(LowPoly.cube(), c + Vector3.UP * 0.003, Vector3(size.x, 0.02, size.y), carpet)
	surface(c, size)


func _tower_below(w: float, d: float, mid: Vector3, hole: Vector2) -> void:
	# Four walls around the hole, so you can see all the way down the atrium.
	var h := -STREET_Y - 1.0
	var y := -0.6 - h / 2
	var m := window_material(Color("a9c1d6"), Color("fff1b8"), 0.4)
	for s in [-1, 1]:
		deco(LowPoly.cube(), Vector3(s * (w / 2 - 1.2), y, 0), Vector3(1.2, h, d - 1.4), WALL).material_override = m
		deco(LowPoly.cube(), Vector3(0, y, s * (d / 2 - 1.2)), Vector3(w - 1.4, h, 1.2), WALL).material_override = m
	if hole != Vector2.ZERO:
		deco(LowPoly.cube(), Vector3(mid.x, -24, mid.z), Vector3(w - 4, 0.5, d - 4), Color("39404d"))


func _windows(w: float, d: float) -> void:
	# The glass sits in from the edge, leaving a window-cleaner's ledge outside.
	var ix := w / 2 - 0.9
	var iz := d / 2 - 0.9
	for side in 4:
		var along_x := side < 2
		var s := -1.0 if side % 2 == 0 else 1.0
		var length := (ix if along_x else iz) * 2
		var n := int(round(length / 3.6))
		var step := length / n
		for i in n + 1:
			var u := -length / 2 + i * step
			var p := Vector3(u, 0, s * iz) if along_x else Vector3(s * ix, 0, u)
			if along_x or (i > 0 and i < n):
				box(p + Vector3.UP * 1.35, Vector3(0.3, 2.7, 0.3), WALL)
			if i < n and rng.randf() < 0.62:
				var g := p + (Vector3(step / 2, 1.3, 0) if along_x else Vector3(0, 1.3, step / 2))
				var size := Vector3(step - 0.3, 2.5, 0.08) if along_x else Vector3(0.08, 2.5, step - 0.3)
				glass(g, size)
		var beam := Vector3(0, 2.8, s * iz) if along_x else Vector3(s * ix, 2.8, 0)
		deco(LowPoly.cube(), beam, Vector3(length + 0.3 if along_x else 0.32, 0.22, 0.32 if along_x else length), WALL.darkened(0.12))
	# Keep furniture off the ledge.
	for r in _surfaces:
		r.rect = (r.rect as Rect2).intersection(Rect2(-ix + 0.3, -iz + 0.3, ix * 2 - 0.6, iz * 2 - 0.6))


func _boss_stage(w: float, d: float) -> void:
	var s := -1.0 if rng.randf() < 0.5 else 1.0
	var c := Vector3(s * (w / 2 - 3.0), 0, (-1.0 if rng.randf() < 0.5 else 1.0) * (d / 2 - 3.2))
	box(c + Vector3.UP * 0.45, Vector3(3.6, 0.9, 3.8), WOOD.darkened(0.25))
	deco(LowPoly.cube(), c + Vector3.UP * 0.91, Vector3(3.3, 0.03, 3.5), Color("a4243b"))
	box(c + Vector3(-s * 2.15, 0.22, 0), Vector3(0.7, 0.44, 2.2), WOOD.darkened(0.15))
	box(c + Vector3(s * 0.6, 1.3, 0), Vector3(0.9, 0.8, 2.0), WOOD)
	sign_text(c + Vector3(s * 0.14, 1.35, 0), "BIG BOSS", Color("ffe066"), 0.0028, -90.0 * s)
	drops.append(c + Vector3(-s * 0.8, 0.9, 0))
	take(c, 2.9)


func _rooms() -> void:
	for i in rng.randi_range(4, 6): # cubicles
		var p := spot(1.75, 0.2)
		if p == Vector3.INF:
			continue
		var turn := Basis(Vector3.UP, PI / 2 * (rng.randi() % 4))
		var yaw := rad_to_deg(turn.get_euler().y)
		var fabric: Color = [Color("7d8597"), Color("8fb39a"), Color("c08a8a")][rng.randi() % 3]
		box(p + turn * Vector3(0, 0.65, -1.1), Vector3(2.4, 1.3, 0.12), fabric, Vector3(0, yaw, 0))
		box(p + turn * Vector3(-1.2, 0.65, -0.2), Vector3(0.12, 1.3, 1.9), fabric, Vector3(0, yaw, 0))
		box(p + turn * Vector3(0, 0.74, -0.65), Vector3(2.1, 0.09, 0.75), WOOD.lightened(0.2), Vector3(0, yaw, 0))
		for x in [-0.95, 0.95]:
			box(p + turn * Vector3(x, 0.35, -0.65), Vector3(0.08, 0.7, 0.65), Color("5b606b"), Vector3(0, yaw, 0))
		prop(p + turn * Vector3(-0.3, 0.79, -0.72), Vector3(0.62, 0.48, 0.16), 2.2, Color.WHITE, false, false, func(b):
			b.rotation.y = turn.get_euler().y
			LowPoly.add(b, LowPoly.cube(), Color("2b2d33"), Vector3(0, 0.04, 0), Vector3(0.62, 0.38, 0.07))
			LowPoly.add(b, LowPoly.cube(), Color("7ad7f0"), Vector3(0, 0.04, 0.04), Vector3(0.55, 0.31, 0.01), Vector3.ZERO, 0.6)
			LowPoly.add(b, LowPoly.cube(), Color("2b2d33"), Vector3(0, -0.2, 0), Vector3(0.24, 0.08, 0.15)))
		_chair(p + turn * Vector3(0.1, 0, 0.5))


func _chair(p: Vector3) -> void:
	var c: Color = [Color("e63946"), Color("3a86ff"), Color("2b2d33"), Color("ff9f1c")][rng.randi() % 4]
	prop(p, Vector3(0.62, 1.0, 0.62), 6.0, c, true, true, func(b):
		LowPoly.add(b, LowPoly.cube(), c, Vector3(0, -0.03, 0), Vector3(0.56, 0.1, 0.54))
		LowPoly.add(b, LowPoly.cube(), c, Vector3(0, 0.3, 0.25), Vector3(0.5, 0.5, 0.08), Vector3(8, 0, 0))
		LowPoly.add(b, LowPoly.tube(), Color("4b5059"), Vector3(0, -0.25, 0), Vector3(0.04, 0.36, 0.04))
		for k in 3:
			LowPoly.add(b, LowPoly.cube(), Color("4b5059"), Vector3(0, -0.44, 0), Vector3(0.58, 0.05, 0.07), Vector3(0, k * 60, 0)))


func _scatter() -> void:
	for i in 2: # photocopiers
		var p := spot(0.9)
		if p != Vector3.INF:
			box(p + Vector3.UP * 0.5, Vector3(1.1, 1.0, 0.8), Color("e5e7eb"))
			deco(LowPoly.cube(), p + Vector3.UP * 1.03, Vector3(1.0, 0.07, 0.72), Color("4b5059"))
			deco(LowPoly.cube(), p + Vector3(0.35, 1.08, 0.2), Vector3(0.2, 0.03, 0.15), Color("59d36b"), Vector3.ZERO, 1.0)
	for i in 2: # water coolers
		var p := spot(0.5)
		if p != Vector3.INF:
			prop(p, Vector3(0.45, 1.3, 0.45), 11.0, Color.WHITE, false, false, func(b):
				LowPoly.add(b, LowPoly.cube(), Color("f1f3f5"), Vector3(0, -0.2, 0), Vector3(0.45, 0.9, 0.45))
				LowPoly.add(b, LowPoly.tube(1, 1, 10), Color(0.4, 0.75, 1.0, 0.65), Vector3(0, 0.45, 0), Vector3(0.18, 0.42, 0.18)))
	var v := spot(0.8)
	if v != Vector3.INF: # vending machine
		prop(v, Vector3(1.0, 1.9, 0.75), 38.0, Color.WHITE, false, false, func(b):
			LowPoly.add(b, LowPoly.cube(), Color("d62839"), Vector3.ZERO, Vector3(1.0, 1.9, 0.75))
			LowPoly.add(b, LowPoly.cube(), Color("bff0ff"), Vector3(-0.12, 0.2, 0.38), Vector3(0.62, 1.2, 0.02), Vector3.ZERO, 0.4)
			for k in 9:
				LowPoly.add(b, LowPoly.cube(), [Color("ffbe0b"), Color("6b3f1d"), Color("59d36b")][k % 3], Vector3(-0.32 + (k % 3) * 0.2, -0.15 + (k / 3) * 0.35, 0.4), Vector3(0.12, 0.18, 0.02)))
	for i in 5: # pot plants
		var p := spot(0.45)
		if p != Vector3.INF:
			prop(p, Vector3(0.45, 0.5, 0.45), 4.5, Color.WHITE, true, false, func(b):
				LowPoly.add(b, LowPoly.tube(1.0, 0.75), Color("f4f1ea"), Vector3.ZERO, Vector3(0.22, 0.5, 0.22))
				for k in 6:
					LowPoly.add(b, LowPoly.tube(0.0, 1.0, 4), Color("3a9d5d"), Vector3(cos(k * 1.05) * 0.14, 0.55, sin(k * 1.05) * 0.14), Vector3(0.09, 0.7, 0.03), Vector3(sin(k * 1.05) * 28, 0, -cos(k * 1.05) * 28)))
	for i in 7: # cardboard boxes and spare chairs
		var p := spot(0.5)
		if p == Vector3.INF:
			continue
		if i < 3:
			_chair(p)
		else:
			prop(p, Vector3(0.6, 0.5, 0.5), 3.0, Color("c99a5b"))

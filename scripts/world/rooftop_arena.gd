class_name RooftopArena extends Arena
## Four neighbouring roofs at different heights, joined by planks. Mind the gaps.

const ROOFS := [Color("8d99ae"), Color("b08968"), Color("7f9c8a"), Color("a5748c")]
const ADS := ["EAT MORE\nBEANS", "NAPPY DAYS\nDIAPER CO.", "BIG GARY'S\nPLUMBING", "LOST: ONE\nDIGNITY", "PRUNES!\nTHEY WORK"]


func sky_colors() -> Array:
	return [Color("6a6fd1"), Color("ffc2b0"), Color("ffd6c0")]


func _generate() -> void:
	var gap := rng.randf_range(1.9, 2.5)
	var split := Vector2(rng.randf_range(-1.2, 1.2), rng.randf_range(-1.2, 1.2))
	var roofs := []
	for i in 4:
		var sx := -1.0 if i % 2 == 0 else 1.0
		var sz := -1.0 if i < 2 else 1.0
		var size := Vector2(rng.randf_range(8.5, 10.5), rng.randf_range(7.5, 9.5))
		var h: float = [0.0, 0.7, 1.3][rng.randi() % 3]
		var c := Vector3(split.x + sx * (gap / 2 + size.x / 2), h, split.y + sz * (gap / 2 + size.y / 2))
		roofs.append({"c": c, "size": size})
		_roof(c, size, ROOFS[(i + rng.randi() % 4) % 4])
	for pair in [[0, 1, true], [2, 3, true], [0, 2, false], [1, 3, false]]:
		_plank(roofs[pair[0]], roofs[pair[1]], pair[2], gap)
	place_spawns()
	place_drops()
	_scatter()


func _roof(c: Vector3, size: Vector2, color: Color) -> void:
	var depth := c.y - STREET_Y
	var b := box(c + Vector3.DOWN * depth / 2, Vector3(size.x, depth, size.y), color)
	(b.get_child(1) as MeshInstance3D).material_override = window_material(color.lightened(0.1), Color("ffe9a8"), 0.35)
	deco(LowPoly.cube(), c + Vector3.UP * 0.01, Vector3(size.x, 0.06, size.y), color.darkened(0.18))
	surface(c + Vector3.UP * 0.04, size)
	# Low broken walls: enough to trip over, not enough to save anyone.
	for i in 4:
		var along_x := i < 2
		var s := -1.0 if i % 2 == 0 else 1.0
		var length := size.x if along_x else size.y
		var x := -length / 2
		while x < length / 2 - 0.5:
			var seg := minf(rng.randf_range(1.5, 3.0), length / 2 - x)
			var middle := x + seg / 2
			if rng.randf() < 0.45 and absf(c.x + s * size.x) > 9.0 and absf(c.z + s * size.y) > 9.0:
				var p := Vector3(middle, 0.2, s * (size.y / 2 - 0.12)) if along_x else Vector3(s * (size.x / 2 - 0.12), 0.2, middle)
				box(c + p, Vector3(seg if along_x else 0.24, 0.4, 0.24 if along_x else seg), color.lightened(0.25))
			x += seg
	for s in [-1, 1]: # painted edge
		deco(LowPoly.cube(), c + Vector3(0, 0.05, s * (size.y / 2 - 0.08)), Vector3(size.x, 0.03, 0.14), Color("fff3b0"))
		deco(LowPoly.cube(), c + Vector3(s * (size.x / 2 - 0.08), 0.05, 0), Vector3(0.14, 0.03, size.y), Color("fff3b0"))


func _plank(a: Dictionary, b: Dictionary, along_x: bool, gap: float) -> void:
	var ax: Vector3 = a.c
	var bx: Vector3 = b.c
	var from: Vector3
	var to: Vector3
	var over := 0.7
	if along_x:
		var z := (maxf(ax.z - a.size.y / 2, bx.z - b.size.y / 2) + minf(ax.z + a.size.y / 2, bx.z + b.size.y / 2)) / 2 + rng.randf_range(-1.5, 1.5)
		from = Vector3(ax.x + a.size.x / 2 - over, ax.y, z)
		to = Vector3(bx.x - b.size.x / 2 + over, bx.y, z)
	else:
		var x := (maxf(ax.x - a.size.x / 2, bx.x - b.size.x / 2) + minf(ax.x + a.size.x / 2, bx.x + b.size.x / 2)) / 2 + rng.randf_range(-1.5, 1.5)
		from = Vector3(x, ax.y, ax.z + a.size.y / 2 - over)
		to = Vector3(x, bx.y, bx.z - b.size.y / 2 + over)
	var plank := box((from + to) / 2 + Vector3.UP * 0.1, Vector3(1.5, 0.12, from.distance_to(to)), Color("d4a05a"))
	plank.basis = Basis.looking_at((to - from).normalized(), Vector3.UP)
	take(from, 1.3)
	take(to, 1.3)


func _scatter() -> void:
	for i in 4: # air conditioners
		var p := spot(1.1, 0.8)
		if p != Vector3.INF:
			box(p + Vector3.UP * 0.5, Vector3(1.7, 1.0, 1.2), Color("dfe3e8"))
			deco(LowPoly.tube(1, 1, 12), p + Vector3.UP * 1.02, Vector3(0.45, 0.06, 0.45), Color("4b5059"))
			deco(LowPoly.cube(), p + Vector3.UP * 1.06, Vector3(0.8, 0.03, 0.1), Color("9aa3ad"), Vector3(0, rng.randf() * 180, 0))
	var w := spot(1.7, 1.0) # water tower
	if w != Vector3.INF:
		for x in [-0.8, 0.8]:
			for z in [-0.8, 0.8]:
				pillar(w + Vector3(x, 0, z), 0.08, 1.9, Color("6b4f3a"))
		pillar(w + Vector3.UP * 1.9, 1.15, 1.8, Color("a47148"))
		deco(LowPoly.tube(0.05, 1.0, 10), w + Vector3.UP * 4.0, Vector3(1.3, 0.7, 1.3), Color("6b4f3a"))
	for i in 2: # billboards
		var p := spot(1.8, 1.0)
		if p != Vector3.INF:
			var yaw := 90.0 * (rng.randi() % 4)
			var turn := Basis(Vector3.UP, deg_to_rad(yaw))
			box(p + Vector3.UP * 2.0, Vector3(3.2, 1.7, 0.16), [Color("ef476f"), Color("118ab2"), Color("06a77d")][rng.randi() % 3], Vector3(0, yaw, 0))
			for x in [-1.2, 1.2]:
				pillar(p + turn * Vector3(x, 0, 0), 0.07, 1.2, Color("555b66"))
			var words: String = ADS[rng.randi() % ADS.size()]
			for side in [0.0, 180.0]:
				sign_text(p + Vector3.UP * 2.0 + turn * Basis(Vector3.UP, deg_to_rad(side)) * Vector3(0, 0, 0.1), words, Color.WHITE, 0.0055, yaw + side)
	for i in 3: # steam vents
		var p := spot(0.9, 0.8)
		if p != Vector3.INF:
			var v := SteamVent.new()
			v.position = p
			v.offset = rng.randf_range(0.0, 4.0)
			v.fx.connect(func(k, q, data): fx.emit(k, q, data))
			add_child(v)
	for i in 6: # flower pots and crates
		var p := spot(0.5)
		if p == Vector3.INF:
			continue
		if i % 2 == 0:
			prop(p, Vector3(0.7, 0.7, 0.7), 7.0, Color("c99a5b"))
		else:
			prop(p, Vector3(0.5, 0.55, 0.5), 5.0, Color.WHITE, true, false, func(b):
				LowPoly.add(b, LowPoly.tube(1.0, 0.7), Color("c8553d"), Vector3(0, -0.05, 0), Vector3(0.25, 0.45, 0.25))
				LowPoly.add(b, LowPoly.ball(7, 4), Color("4caf50"), Vector3(0, 0.35, 0), Vector3(0.3, 0.32, 0.3)))
	for i in 3: # dishes and aerials
		var p := spot(0.4, 0.5)
		if p != Vector3.INF:
			pillar(p, 0.05, 1.1, Color("8a8f98"))
			deco(LowPoly.ball(10, 5), p + Vector3(0, 1.2, 0), Vector3(0.45, 0.45, 0.12), Color("eceff4"), Vector3(-35, rng.randf() * 360, 0))

class_name ConstructionArena extends Arena
## An unfinished tower: broken concrete slabs, girders over nothing, a wrecking ball.

const CELL := 3.2
const CONCRETE := Color("b9b4a8")
const STEEL := Color("d9622b")
const WARN := Color("f7b61b")


func sky_colors() -> Array:
	return [Color("5b8fd6"), Color("ffd9a0"), Color("ffe2b0")]


func _generate() -> void:
	var w := rng.randi_range(6, 7)
	var d := rng.randi_range(5, 6)
	var cells := {}
	for x in w:
		for z in d:
			var edge := x == 0 or z == 0 or x == w - 1 or z == d - 1
			if rng.randf() > (0.26 if edge else 0.12):
				cells[Vector2i(x, z)] = true
	cells = _largest_island(cells)
	var at := func(c: Vector2i) -> Vector3:
		return Vector3((c.x - (w - 1) / 2.0) * CELL, 0, (c.y - (d - 1) / 2.0) * CELL)

	for c: Vector2i in cells:
		var p: Vector3 = at.call(c)
		box(p + Vector3.DOWN * 0.3, Vector3(CELL, 0.6, CELL), CONCRETE.darkened(0.05 * ((c.x + c.y) % 2)))
		surface(p, Vector2(CELL, CELL))
		# Hazard paint along every drop, so edges read clearly.
		for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if not cells.has(c + dir):
				var off := Vector3(dir.x, 0, dir.y) * (CELL / 2 - 0.1)
				deco(LowPoly.cube(), p + off + Vector3.UP * 0.01, Vector3(0.2 if dir.x else CELL, 0.03, 0.2 if dir.y else CELL), WARN)
		if (c.x + c.y) % 2 == 0:
			deco(LowPoly.cube(), Vector3(p.x, STREET_Y / 2 - 0.6, p.z), Vector3(0.6, -STREET_Y, 0.6), CONCRETE.darkened(0.25))
	for y in [-6.0, -12.0, -18.0]:
		for x in [-1, 1]:
			deco(LowPoly.cube(), Vector3(x * w * CELL * 0.25, y, 0), Vector3(0.35, 0.45, d * CELL), STEEL)
			deco(LowPoly.cube(), Vector3(0, y, x * d * CELL * 0.25), Vector3(w * CELL, 0.45, 0.35), STEEL)

	_upper_deck(cells, at)
	_girders(cells, at)
	place_spawns()
	place_drops()
	_scatter()
	ball = WreckingBall.new()
	ball.plane_angle = rng.randf_range(0, PI)
	ball.fx.connect(func(k, p, data): fx.emit(k, p, data))
	add_child(ball)
	_crane()


func _largest_island(cells: Dictionary) -> Dictionary:
	var best := {}
	var seen := {}
	for start in cells:
		if seen.has(start):
			continue
		var island := {}
		var queue := [start]
		while not queue.is_empty():
			var c: Vector2i = queue.pop_back()
			if seen.has(c) or not cells.has(c):
				continue
			seen[c] = true
			island[c] = true
			for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				queue.append(c + dir)
		if island.size() > best.size():
			best = island
	return best


## A raised slab on columns with a ramp up to it, wherever two floor cells line up.
func _upper_deck(cells: Dictionary, at: Callable) -> void:
	var options := []
	for c: Vector2i in cells:
		for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var side := Vector2i(dir.y, dir.x)
			if cells.has(c + side) and cells.has(c + dir) and cells.has(c + dir * 2):
				options.append([c, dir, side])
	if options.is_empty():
		return
	var pick: Array = options[rng.randi() % options.size()]
	var dir := Vector3(pick[1].x, 0, pick[1].y)
	var a: Vector3 = at.call(pick[0])
	var b: Vector3 = at.call(pick[0] + pick[2])
	var mid := (a + b) / 2
	var h := 2.7
	var size := Vector3(CELL, 0.4, CELL) + (b - a).abs()
	box(mid + Vector3.UP * (h - 0.2), size, CONCRETE.lightened(0.08))
	surface(mid + Vector3.UP * h, Vector2(size.x, size.z))
	top_y = h
	for x in [-1, 1]:
		for z in [-1, 1]:
			var p := mid + Vector3(x * (size.x / 2 - 0.25), 0, z * (size.z / 2 - 0.25))
			box(p + Vector3.UP * (h - 0.4) / 2, Vector3(0.4, h - 0.4, 0.4), CONCRETE.darkened(0.12))
			for r in 3: # bare rebar
				deco(LowPoly.tube(), p + Vector3(r * 0.1 - 0.1, h + 0.3, 0), Vector3(0.02, 0.7, 0.02), Color("8a4b2a"), Vector3(rng.randf_range(-12, 12), 0, rng.randf_range(-12, 12)))
	# The ramp runs down over the next two cells.
	var run := CELL * 1.75
	var length := sqrt(run * run + h * h)
	var center := a + dir * (CELL / 2 + run / 2) + Vector3.UP * (h / 2 - 0.1)
	var ramp := box(center, Vector3(1.9, 0.2, length), Color("c79a5b"))
	ramp.basis = Basis.looking_at((-dir * run + Vector3.UP * h).normalized(), Vector3.UP)
	for i in 4:
		take(a + dir * (CELL * 0.5 + run * i / 3.0), 1.1)
	take(a, 1.6)
	take(b, 1.6)


## Steel beams that stick out over the drop. Brave or stupid fighters only.
func _girders(cells: Dictionary, at: Callable) -> void:
	var edges := []
	for c: Vector2i in cells:
		for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if not cells.has(c + dir):
				edges.append([c, dir])
	for i in mini(5, edges.size()):
		var e: Array = edges[rng.randi() % edges.size()]
		var dir := Vector3(e[1].x, 0, e[1].y)
		var p: Vector3 = at.call(e[0]) + dir * (CELL / 2 + 1.9)
		var size := Vector3(4.2 if e[1].x else 0.55, 0.12, 4.2 if e[1].y else 0.55)
		box(p + Vector3.DOWN * 0.06, size, STEEL)
		box(p + Vector3.DOWN * 0.3, size * Vector3(0.25 if e[1].y else 1.0, 3.0, 0.25 if e[1].x else 1.0), STEEL.darkened(0.15))
		deco(LowPoly.cube(), p + Vector3.DOWN * 0.52, size, STEEL)


func _scatter() -> void:
	var potty := spot(1.2)
	if potty != Vector3.INF:
		box(potty + Vector3.UP * 1.1, Vector3(1.2, 2.2, 1.2), Color("2a9d8f"))
		box(potty + Vector3.UP * 2.28, Vector3(1.35, 0.16, 1.35), Color("f1faee"))
		deco(LowPoly.cube(), potty + Vector3(0, 1.0, 0.61), Vector3(0.85, 1.8, 0.04), Color("238276"))
		sign_text(potty + Vector3(0, 1.55, 0.65), "OUT OF\nORDER", Color.WHITE, 0.0024)
	for i in rng.randi_range(2, 3): # scaffolding
		var p := spot(1.4)
		if p == Vector3.INF:
			continue
		var h := 1.5
		box(p + Vector3.UP * h, Vector3(2.4, 0.12, 1.3), Color("c79a5b"))
		for x in [-1.1, 1.1]:
			for z in [-0.55, 0.55]:
				pillar(p + Vector3(x, 0, z), 0.05, 2.5, Color("9aa3ad"))
		deco(LowPoly.cube(), p + Vector3(0, 2.4, 0.55), Vector3(2.3, 0.07, 0.07), Color("9aa3ad"))
		drops.append(p + Vector3.UP * h)
	for i in rng.randi_range(2, 3): # brick pallets
		var p := spot(0.9)
		if p != Vector3.INF:
			box(p + Vector3.UP * 0.08, Vector3(1.4, 0.16, 1.1), Color("a87b45"))
			box(p + Vector3.UP * 0.55, Vector3(1.25, 0.8, 0.95), Color("b5523b"))
	for i in 5: # barrels
		var p := spot(0.5)
		if p != Vector3.INF:
			prop(p, Vector3(0.62, 0.9, 0.62), 9.0, [Color("e63946"), Color("3a86ff"), Color("ffbe0b")][i % 3], true)
	for i in 5: # cement bags, stacked in twos
		var p := spot(0.5)
		if p != Vector3.INF:
			for k in 2:
				prop(p + Vector3.UP * 0.24 * k, Vector3(0.75, 0.22, 0.48), 8.0, Color("d8cfbd"))
	for i in 7: # traffic cones
		var p := spot(0.35, 0.1)
		if p != Vector3.INF:
			prop(p, Vector3(0.36, 0.6, 0.36), 1.6, STEEL, false, false, func(b):
				LowPoly.add(b, LowPoly.cube(), Color("ff6b1a"), Vector3(0, -0.27, 0), Vector3(0.42, 0.05, 0.42))
				LowPoly.add(b, LowPoly.tube(0.15, 1.0), Color("ff6b1a"), Vector3.ZERO, Vector3(0.16, 0.55, 0.16))
				LowPoly.add(b, LowPoly.tube(0.75, 1.0), Color.WHITE, Vector3(0, 0.02, 0), Vector3(0.115, 0.12, 0.115)))


func _crane() -> void:
	var base := Vector3(-24, 0, -22)
	deco(LowPoly.cube(), base + Vector3.UP * -10, Vector3(1.8, 72, 1.8), WARN)
	deco(LowPoly.cube(), Vector3(0, 21, 0), Vector3(1.3, 1.3, 75), WARN, Vector3(0, 47.5, 0))
	deco(LowPoly.cube(), base + Vector3(0, 19.4, 0), Vector3(3, 2.4, 3), Color("f1faee"))
	deco(LowPoly.cube(), Vector3(-24, 19, -22) * 1.1, Vector3(3.5, 3, 3.5), CONCRETE.darkened(0.3))

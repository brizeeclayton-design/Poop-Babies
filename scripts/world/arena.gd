class_name Arena extends Node3D
## Base for every generated stage: building blocks, props, free-spot search and city.
## The same seed always builds the same map, so online players only need to share the seed.

signal fx(kind: String, pos: Vector3, data: Dictionary)

const KILL_Y := -13.0
const STREET_Y := -46.0

var rng := RandomNumberGenerator.new()
var spawns: Array[Vector3] = []
var drops: Array[Vector3] = []
var top_y := 0.0
var props: Array[RigidBody3D] = [] ## In build order, so an index means the same online.
var panes: Array = []
var ball: WreckingBall
var _surfaces: Array = [] # {"rect": Rect2, "y": float}
var _taken: Array = [] # Vector3(x, z, radius)
var _prop_count := 0

static var _window_mats := {}


static func create(stage: int, map_seed: int) -> Arena:
	var a: Arena = [ConstructionArena, RooftopArena, OfficeArena][stage].new()
	a.rng.seed = map_seed
	return a


func _ready() -> void:
	_generate()
	_build_city()


func _generate() -> void:
	pass


func sky_colors() -> Array:
	return [Color("6db9f2"), Color("cfeaff"), Color("fff3dc")] # top, horizon, sun


# --- Free spots ------------------------------------------------------------

func surface(center: Vector3, size: Vector2) -> void:
	_surfaces.append({"rect": Rect2(center.x - size.x / 2, center.z - size.y / 2, size.x, size.y), "y": center.y})


func take(p: Vector3, radius: float) -> void:
	_taken.append(Vector3(p.x, p.z, radius))


func _is_free(x: float, z: float, radius: float) -> bool:
	for t: Vector3 in _taken:
		if Vector2(t.x - x, t.y - z).length() < t.z + radius:
			return false
	return true


## A random unused place on any floor, or Vector3.INF if it is too crowded.
func spot(radius: float, margin := 0.4) -> Vector3:
	for attempt in 50:
		var s: Dictionary = _surfaces[rng.randi() % _surfaces.size()]
		var r: Rect2 = s.rect.grow(-margin - radius * 0.5)
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		var x := rng.randf_range(r.position.x, r.end.x)
		var z := rng.randf_range(r.position.y, r.end.y)
		if _is_free(x, z, radius):
			take(Vector3(x, 0, z), radius)
			return Vector3(x, s.y, z)
	return Vector3.INF


## Spreads fighters out: each new spawn is the candidate farthest from the others.
func place_spawns(count := 6) -> void:
	for i in count:
		var best := Vector3.INF
		var best_d := -1.0
		for attempt in 60:
			var s: Dictionary = _surfaces[rng.randi() % _surfaces.size()]
			var r: Rect2 = s.rect.grow(-1.0)
			if r.size.x <= 0.0 or r.size.y <= 0.0:
				continue
			var p := Vector3(rng.randf_range(r.position.x, r.end.x), s.y, rng.randf_range(r.position.y, r.end.y))
			if not _is_free(p.x, p.z, 0.8):
				continue
			var d := 100.0
			for q in spawns:
				d = minf(d, p.distance_to(q))
			if d > best_d:
				best_d = d
				best = p
		if best != Vector3.INF:
			spawns.append(best)
	for p in spawns:
		take(p, 1.1)


func place_drops(count := 12) -> void:
	for i in count:
		var s: Dictionary = _surfaces[rng.randi() % _surfaces.size()]
		var r: Rect2 = s.rect.grow(-0.9)
		if r.size.x > 0.0 and r.size.y > 0.0:
			drops.append(Vector3(rng.randf_range(r.position.x, r.end.x), s.y, rng.randf_range(r.position.y, r.end.y)))


# --- Building blocks -------------------------------------------------------

func box(center: Vector3, size: Vector3, color: Color, rot := Vector3.ZERO, metal := 0.0) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = Game.LAYER_WORLD
	b.collision_mask = 0
	b.position = center
	b.rotation_degrees = rot
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	LowPoly.add(b, LowPoly.cube(), color, Vector3.ZERO, size, Vector3.ZERO, 0.0, metal)
	add_child(b)
	return b


func pillar(base: Vector3, radius: float, height: float, color: Color) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = Game.LAYER_WORLD
	b.position = base + Vector3.UP * height / 2
	var c := CollisionShape3D.new()
	var s := CylinderShape3D.new()
	s.radius = radius
	s.height = height
	c.shape = s
	b.add_child(c)
	LowPoly.add(b, LowPoly.tube(1, 1, 10), color, Vector3.ZERO, Vector3(radius, height, radius))
	add_child(b)
	return b


## Decoration only, no collision.
func deco(mesh: Mesh, pos: Vector3, size: Vector3, color: Color, rot := Vector3.ZERO, glow := 0.0) -> MeshInstance3D:
	return LowPoly.add(self, mesh, color, pos, size, rot, glow)


## A loose object. Pass `look` to add meshes; otherwise it is a plain box.
func prop(pos: Vector3, size: Vector3, mass: float, color: Color, round_shape := false,
		slippery := false, look := Callable()) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.name = "Prop%d" % _prop_count
	_prop_count += 1
	b.mass = mass
	b.collision_layer = Game.LAYER_PROPS
	b.collision_mask = Game.LAYER_WORLD | Game.LAYER_FIGHTERS | Game.LAYER_PROPS | Game.LAYER_PROJECTILES
	b.position = pos + Vector3.UP * (size.y / 2 + 0.02)
	b.add_to_group("props")
	var pm := PhysicsMaterial.new()
	pm.friction = 0.06 if slippery else 0.7
	pm.bounce = 0.1
	b.physics_material_override = pm
	var c := CollisionShape3D.new()
	if round_shape:
		var s := CylinderShape3D.new()
		s.radius = size.x / 2
		s.height = size.y
		c.shape = s
	else:
		var s := BoxShape3D.new()
		s.size = size
		c.shape = s
	b.add_child(c)
	if look.is_valid():
		look.call(b)
	elif round_shape:
		LowPoly.add(b, LowPoly.tube(1, 1, 10), color, Vector3.ZERO, Vector3(size.x / 2, size.y, size.x / 2))
	else:
		LowPoly.add(b, LowPoly.cube(), color, Vector3.ZERO, size)
	if not Game.is_authority(): # the host moves it for us
		b.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		b.freeze = true
	add_child(b)
	props.append(b)
	return b


## A pane that shatters when a fighter is thrown through it or something hits it.
func glass(center: Vector3, size: Vector3) -> void:
	var b := box(center, size, Color(0.65, 0.88, 1.0, 0.28))
	b.name = "Glass%d" % _prop_count
	_prop_count += 1
	b.add_to_group("glass")
	panes.append(b)
	b.set_meta("shatter", func(push: Vector3):
		if b.is_queued_for_deletion():
			return
		fx.emit("glass", b.global_position, {"dir": push, "size": size})
		b.queue_free())
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = Game.LAYER_FIGHTERS | Game.LAYER_PROPS
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size + Vector3.ONE * 0.5
	c.shape = s
	area.add_child(c)
	b.add_child(area)
	area.body_entered.connect(func(body):
		if Game.is_authority() and body is RigidBody3D and body.linear_velocity.length() > 6.5 and body.mass > 2.0:
			b.get_meta("shatter").call(body.linear_velocity * 0.6))


func sign_text(pos: Vector3, text: String, color: Color, size := 0.01, yaw := 0.0) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 96
	l.pixel_size = size
	l.modulate = color
	l.outline_size = 12
	l.position = pos
	l.rotation_degrees.y = yaw
	add_child(l)


# --- City backdrop ---------------------------------------------------------

static func window_material(base: Color, lit: Color, chance: float) -> StandardMaterial3D:
	var key := [base, lit, chance]
	if not _window_mats.has(key):
		var r := RandomNumberGenerator.new()
		r.seed = hash(key)
		var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
		img.fill(base)
		for y in 8:
			for x in 8:
				var c := lit if r.randf() < chance else base.darkened(0.45)
				img.fill_rect(Rect2i(x * 8 + 2, y * 8 + 2, 4, 5), c)
		img.generate_mipmaps()
		var m := StandardMaterial3D.new()
		m.albedo_texture = ImageTexture.create_from_image(img)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE / 16.0
		m.roughness = 1.0
		_window_mats[key] = m
	return _window_mats[key]


func tower(center: Vector3, size: Vector3, color: Color) -> void:
	var m := deco(LowPoly.cube(), center, size, color)
	m.material_override = window_material(color, Color("ffe9a8"), 0.3)
	deco(LowPoly.cube(), center + Vector3.UP * (size.y / 2 + 0.2), Vector3(size.x + 0.5, 0.6, size.z + 0.5), color.darkened(0.25))


func _build_city() -> void:
	deco(LowPoly.cube(), Vector3(0, STREET_Y - 0.5, 0), Vector3(400, 1, 400), Color("4a4e57"))
	var palette := [Color("d9a68b"), Color("9fb3c8"), Color("c7b7a3"), Color("8fa6a0"), Color("b38a9b"), Color("e0c097")]
	for gx in range(-5, 6):
		for gz in range(-5, 6):
			var p := Vector3(gx * 24.0, 0, gz * 24.0)
			if gx != 5: # road markings
				deco(LowPoly.cube(), Vector3(p.x + 12, STREET_Y + 0.05, p.z), Vector3(0.6, 0.1, 9), Color("f2d25c"))
			if maxi(absi(gx), absi(gz)) < 2:
				continue
			var far := p.length() / 24.0
			var h := rng.randf_range(22.0, 44.0) + far * rng.randf_range(0.0, 11.0)
			var size := Vector3(rng.randf_range(12, 18), h, rng.randf_range(12, 18))
			tower(Vector3(p.x, STREET_Y + h / 2, p.z), size, palette[rng.randi() % palette.size()])

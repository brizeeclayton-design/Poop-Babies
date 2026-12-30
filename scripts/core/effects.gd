class_name Effects extends Node3D
## Every sound and particle in the game goes through play(kind, pos, data).
## Online, the host sends these three values and clients call the same function.

signal played(kind: String, pos: Vector3, data: Dictionary)

var camera: GameCamera
var _env: Environment
var _sky: ProceduralSkyMaterial
var _sun: DirectionalLight3D


func _ready() -> void:
	_sky = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = _sky
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_energy = 0.42
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_env.fog_enabled = true
	_env.fog_density = 0.006
	_env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-52, 38, 0)
	_sun.light_energy = 0.62
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 45.0
	_sun.shadow_blur = 0.6
	add_child(_sun)


func set_sky(colors: Array) -> void:
	_sky.sky_top_color = colors[0]
	_sky.sky_horizon_color = colors[1]
	_sky.ground_horizon_color = colors[1]
	_sky.ground_bottom_color = colors[1].darkened(0.15)
	_env.fog_light_color = colors[1]
	_env.ambient_light_color = colors[1].lerp(Color.WHITE, 0.5)
	_sun.light_color = colors[2]


func play(kind: String, pos: Vector3, data := {}) -> void:
	played.emit(kind, pos, data)
	var pitch := 1.0
	if data.has("id") and data.id >= 0:
		pitch = [1.0, 0.86, 1.12, 0.94, 1.2, 0.8][data.id % 6] # everyone gets his own voice
	match kind:
		"step": Sfx.play_at("step", pos, 1.0, -16.0)
		"jump": Sfx.play_at("grunt", pos, pitch, -6.0)
		"reach": Sfx.play_at("rustle", pos, 1.0, -5.0)
		"squelch":
			Sfx.play_at("squelch", pos, 1.0, -2.0)
			_burst(pos, Color("84522a"), 6, 1.5, 0.05)
		"fart":
			Sfx.play_at("fart", pos, pitch, -4.0)
			_burst(pos, Color(0.6, 0.85, 0.25, 0.5), 8, 1.2, 0.12, 0.3)
		"splat":
			Sfx.play_at("splat", pos)
			_burst(pos, FighterLooks.POO, 16, 4.0, 0.08)
			_burst(pos, Color(0.6, 0.85, 0.25, 0.45), 10, 1.4, 0.16, 0.5)
			_smear(pos, data)
			_kick(pos, 0.25)
			if data.get("id", -1) >= 0:
				Sfx.play_at("ouch", pos, pitch, -4.0)
		"stick":
			Sfx.play_at("pop", pos, 0.8)
			_burst(pos, Color("d33f3f"), 10, 3.0, 0.06)
			_kick(pos, 0.3)
			if data.get("id", -1) >= 0:
				Sfx.play_at("ouch", pos, pitch, -4.0)
		"whoosh": Sfx.play_at("whoosh", pos, 1.0, -5.0)
		"hit":
			var sound: String = {"pan": "bonk", "chicken": "squeak", "headbutt": "coconut"}.get(data.kind, "slap")
			Sfx.play_at(sound, pos)
			_burst(pos, Color("ffe066"), 10, 4.0, 0.06, 0.0, 1.0)
			_kick(pos, 0.35)
			if data.id >= 0:
				Sfx.play_at("ouch", pos, pitch, -5.0)
		"ko":
			Sfx.play_at("ko", pos)
			_burst(pos, Color("ffe066"), 18, 5.0, 0.08, 0.0, 1.0)
			_kick(pos, 0.5)
		"grab": Sfx.play_at("squelch", pos, 1.5, -10.0)
		"slip": Sfx.play_at("pop", pos, 1.4, -4.0)
		"moan": Sfx.play_at("moan", pos, pitch, 4.0)
		"blast":
			Sfx.play_at("blast", pos, 1.0, 2.0)
			_shout_rings(pos, data.dir)
			_kick(pos, 0.7)
		"blow":
			Sfx.play_at("blow", pos, 1.0, -7.0)
			_burst(pos, Color(1, 1, 1, 0.4), 7, 9.0, 0.09, 0.0, 0.0, data.dir)
		"pop": Sfx.play_at("pop", pos)
		"beep": Sfx.play_at("tick", pos, 1.6, -8.0)
		"explode":
			Sfx.play_at("bigfart", pos, 1.0, 5.0)
			_burst(pos, Color(0.55, 0.8, 0.2, 0.6), 40, 7.0, 0.4, 0.5)
			_burst(pos, Color("8a3b1c"), 26, 9.0, 0.09)
			_ring(pos, Vector3.UP, Color(0.7, 0.9, 0.3, 0.6), 4.5, 0.4)
			_kick(pos, 1.0)
		"glass":
			Sfx.play_at("glass", pos)
			_shards(pos, data)
		"steam": Sfx.play_at("steam", pos, 1.0, -3.0)
		"drop": Sfx.play_at("slide_down", pos, 1.0, -4.0)
		"pickup":
			Sfx.play_at("pickup", pos)
			_burst(pos, Color("ffe066"), 12, 3.0, 0.06, 0.0, 1.0)
		"break": Sfx.play_at("pop", pos, 0.6)
		"fall": Sfx.play_at("fall", camera.global_position if camera else pos, pitch, -4.0)
		"out": Sfx.play_ui("out")


func _kick(pos: Vector3, amount: float) -> void:
	if camera and not camera.orbit:
		camera.shake(amount * clampf(1.0 - camera.global_position.distance_to(pos) / 16.0, 0.0, 1.0))


func _burst(pos: Vector3, color: Color, amount: int, speed: float, size: float,
		float_up := 0.0, glow := 0.0, dir := Vector3.ZERO) -> void:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 0.55 if float_up == 0.0 else 1.1
	p.mesh = LowPoly.ball(6, 3)
	p.material_override = LowPoly.mat(color, glow)
	p.direction = dir if dir != Vector3.ZERO else Vector3.UP
	p.spread = 14.0 if dir != Vector3.ZERO else 180.0
	p.gravity = Vector3.UP * 0.8 if float_up > 0.0 else (Vector3.ZERO if dir != Vector3.ZERO else Vector3.DOWN * 12.0)
	p.damping_min = 3.0 if float_up > 0.0 else 0.0
	p.damping_max = 5.0 if float_up > 0.0 else 0.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.3
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0))
	p.scale_amount_curve = c
	p.position = pos
	add_child(p)
	p.emitting = true
	get_tree().create_timer(p.lifetime + 0.3).timeout.connect(p.queue_free)


## Leaves a stinking smear stuck to whatever got hit, people included.
func _smear(pos: Vector3, data: Dictionary) -> void:
	var on = data.get("on")
	if not is_instance_valid(on) or not on is Node3D:
		return
	var n := Node3D.new()
	on.add_child(n)
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	var facing: Vector3 = data.get("dir", Vector3.DOWN)
	n.global_position = pos + facing * 0.1
	for i in 4:
		var off := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (0.13 if i else 0.0)
		var s := randf_range(0.06, 0.1) if i else 0.14
		LowPoly.add(n, LowPoly.ball(8, 4), FighterLooks.POO if i % 2 else FighterLooks.POO_LIGHT, off, Vector3(s, s * 0.7, s))
	n.add_child(FighterLooks.stink_cloud(6, 0.15))
	var t := n.create_tween()
	t.tween_interval(7.0)
	t.tween_property(n, "scale", Vector3.ONE * 0.01, 0.6)
	t.tween_callback(n.queue_free)


func _shout_rings(pos: Vector3, dir: Vector3) -> void:
	for i in 4:
		get_tree().create_timer(i * 0.06).timeout.connect(
				_ring.bind(pos + dir * i * 0.7, dir, Color(1.0, 0.45, 0.75, 0.75), 1.5 + i * 0.6, 0.35, dir * 5.0))


func _ring(pos: Vector3, axis: Vector3, color: Color, size: float, time: float, travel := Vector3.ZERO) -> void:
	var m := LowPoly.add(self, LowPoly.ring(0.88, 1.0), color, pos, Vector3.ONE * 0.2, Vector3.ZERO, 0.8)
	m.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	m.quaternion = Quaternion(Vector3.UP, axis.normalized()) if axis.normalized().dot(Vector3.UP) > -0.999 else Quaternion(Vector3.RIGHT, PI)
	var t := create_tween().set_parallel()
	t.tween_property(m, "scale", Vector3.ONE * size, time).set_ease(Tween.EASE_OUT)
	t.tween_property(m, "position", pos + travel, time)
	t.tween_property(m, "transparency", 1.0, time)
	t.chain().tween_callback(m.queue_free)


func _shards(pos: Vector3, data: Dictionary) -> void:
	var size: Vector3 = data.size
	for i in 16:
		var b := RigidBody3D.new()
		b.collision_layer = 0
		b.collision_mask = Game.LAYER_WORLD
		b.mass = 0.2
		b.position = pos + Vector3(randf_range(-0.5, 0.5) * size.x, randf_range(-0.5, 0.5) * size.y, randf_range(-0.5, 0.5) * size.z)
		b.linear_velocity = data.dir * randf_range(0.5, 1.2) + Vector3(randf_range(-2, 2), randf_range(0, 3), randf_range(-2, 2))
		b.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
		var c := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = Vector3(0.2, 0.2, 0.05)
		c.shape = s
		b.add_child(c)
		LowPoly.add(b, LowPoly.tube(1, 1, 3), Color(0.75, 0.93, 1.0, 0.55), Vector3.ZERO, Vector3(randf_range(0.12, 0.3), 0.04, randf_range(0.12, 0.3)), Vector3(90, 0, 0))
		add_child(b)
		get_tree().create_timer(randf_range(2.0, 3.0)).timeout.connect(b.queue_free)

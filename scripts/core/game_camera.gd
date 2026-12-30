class_name GameCamera extends Camera3D
## Over-the-shoulder camera. With no player to follow it circles the arena.

var yaw := 0.0
var pitch := -0.12
var follow: RagdollFighter
var orbit := false
var _shake := 0.0
var _focus := Vector3.ZERO
var _dist := 4.6


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fov = 72.0
	far = 260.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw = wrapf(yaw - event.relative.x * Game.mouse_sensitivity, -PI, PI)
		pitch = clampf(pitch - event.relative.y * Game.mouse_sensitivity, -1.2, 1.1)


func shake(amount: float) -> void:
	_shake = minf(_shake + amount, 1.0)


func snap_to(f: RagdollFighter) -> void:
	follow = f
	orbit = false
	yaw = f.input.aim_yaw
	pitch = -0.12
	_focus = f.centre()


func _process(dt: float) -> void:
	_shake = maxf(0.0, _shake - dt * 1.8)
	if orbit or not is_instance_valid(follow):
		yaw += dt * 0.12
		var p := Vector3(sin(yaw) * 15.0, 9.0, cos(yaw) * 15.0)
		look_at_from_position(p, Vector3(0, 0.6, 0))
	else:
		var at: Vector3 = follow.parts.pelvis.get_global_transform_interpolated().origin
		_focus = _focus.lerp(at, 1.0 - exp(-16.0 * dt))
		var turn := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
		var head := _focus + Vector3.UP * 1.05
		var pivot := head + turn.x * 0.55
		var q := PhysicsRayQueryParameters3D.create(head, pivot + turn.z * 4.9, Game.LAYER_WORLD)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		var want := 4.6
		if hit and not hit.collider.is_in_group("glass"):
			want = clampf(head.distance_to(hit.position) - 0.35, 0.9, 4.6)
		_dist = minf(want, lerpf(_dist, want, 1.0 - exp(-6.0 * dt)))
		global_transform = Transform3D(turn, pivot + turn.z * _dist)
	if _shake > 0.0:
		var s := _shake * _shake * 0.35
		h_offset = randf_range(-s, s)
		v_offset = randf_range(-s, s)
	else:
		h_offset = 0.0
		v_offset = 0.0


func aim_point(f: RagdollFighter) -> Vector3:
	var dir := -(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)).z
	# Start level with the player, so things between him and the camera are ignored.
	var from := global_position + dir * (_dist + 0.6)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 60.0,
			Game.LAYER_WORLD | Game.LAYER_FIGHTERS | Game.LAYER_PROPS, f._own_rids())
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if hit else from + dir * 25.0

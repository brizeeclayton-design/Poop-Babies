class_name Weapon extends Node3D
## A held weapon. Add a new one by adding a line to DEFS, a look in _build and, if it
## does something new, a case in tick().

# uses = shots or swings before it breaks. power = knockback in m/s.
const DEFS := {
	"megaphone": {"title": "Megaphone", "uses": 4, "power": 11.0, "stink": 6.0, "gun": true, "cool": 1.0},
	"plunger": {"title": "Plunger Launcher", "uses": 5, "power": 8.0, "stink": 8.0, "gun": true, "cool": 0.55},
	"bean": {"title": "Bean Bomb", "uses": 2, "power": 10.0, "stink": 14.0, "gun": true, "cool": 0.8},
	"blower": {"title": "Leaf Blower", "uses": 100, "power": 21.0, "stink": 0.0, "gun": true, "cool": 0.0},
	"chicken": {"title": "Rubber Chicken", "uses": 8, "power": 6.2, "stink": 7.0, "gun": false, "cool": 0.15},
	"pan": {"title": "Frying Pan", "uses": 4, "power": 8.0, "stink": 12.0, "gun": false, "cool": 0.35},
}
const MOAN_TIME := 0.45 ## Beat between the megaphone's moan and its blast.

var kind := ""
var uses := 0
var _cool := 0.15
var _moan := -1.0
var _blow_sound := 0.0


static func create(which: String) -> Weapon:
	var w := Weapon.new()
	w.kind = which
	w.uses = DEFS[which].uses
	build_look(w, which)
	return w


func title() -> String:
	return DEFS[kind].title


func power() -> float:
	return DEFS[kind].power


func stink() -> float:
	return DEFS[kind].stink


func is_gun() -> bool:
	return DEFS[kind].gun


func tick(f: RagdollFighter, held: bool, pressed: bool, dt: float) -> void:
	_cool -= dt
	if _moan >= 0.0:
		_moan -= dt
		if _moan < 0.0:
			_blast(f)
		return
	if kind == "blower":
		if held and uses > 0:
			_blow(f, dt)
		return
	if not pressed or _cool > 0.0 or uses <= 0:
		return
	_cool = DEFS[kind].cool
	var dir := (f.input.aim_dir() + Vector3.UP * 0.05).normalized()
	var muzzle: Vector3 = f.parts.chest.global_position + Vector3.UP * 0.25 + dir * 0.75
	match kind:
		"megaphone":
			_moan = MOAN_TIME
			f.fx.emit("moan", muzzle, {"id": f.fighter_id})
		"plunger":
			f.fx.emit("pop", muzzle, {})
			f.throw_requested.emit("plunger", muzzle, dir * 24.0)
			f.parts.chest.apply_central_impulse(-dir * 25.0)
			_spend(f)
		"bean":
			f.fx.emit("whoosh", muzzle, {"id": f.fighter_id})
			f.throw_requested.emit("bean", muzzle, (dir + Vector3.UP * 0.25) * 12.0)
			_spend(f)
		_:
			f.start_swing()


func swing_done(f: RagdollFighter) -> void:
	_spend(f)


func _spend(f: RagdollFighter) -> void:
	uses -= 1
	if uses <= 0:
		f.fx.emit("break", f.hand_position("r"), {})
		f.drop_weapon()


func _blast(f: RagdollFighter) -> void:
	var dir := f.input.aim_dir()
	var from: Vector3 = f.parts.chest.global_position + Vector3.UP * 0.2
	f.fx.emit("blast", from + dir * 0.9, {"dir": dir})
	for t in _targets(f, from, dir, 9.0, 0.72):
		var fall := 1.0 - 0.45 * float(t.dist) / 9.0
		if t.victim:
			t.victim.receive_hit(t.victim.parts.chest, t.dir, power() * fall, stink(), f)
		else:
			t.body.apply_central_impulse(t.dir * power() * fall * minf(t.body.mass, 20.0))
	for body: RigidBody3D in f.parts.values(): # recoil
		body.linear_velocity -= dir * Vector3(1, 0, 1) * 2.2
	_spend(f)


func _blow(f: RagdollFighter, dt: float) -> void:
	var dir := f.input.aim_dir()
	var from: Vector3 = f.parts.chest.global_position + Vector3.UP * 0.1
	for t in _targets(f, from, dir, 6.5, 0.8):
		var gain: Vector3 = t.dir * power() * dt * (1.0 - 0.5 * float(t.dist) / 6.5)
		if t.victim:
			t.victim.control = minf(t.victim.control, 0.25)
			t.victim.last_attacker = f
			gain *= 1.0 + t.victim.stink / 150.0
			for body: RigidBody3D in t.victim.parts.values():
				body.linear_velocity += gain
		else:
			t.body.linear_velocity += gain
	_blow_sound -= dt
	if _blow_sound <= 0.0:
		_blow_sound = 0.2
		f.fx.emit("blow", from + dir * 0.9, {"dir": dir})
		uses -= 4
		if uses <= 0:
			_spend(f)


## Everyone and everything loose inside a cone, skipping what is behind a wall.
func _targets(f: RagdollFighter, from: Vector3, dir: Vector3, reach: float, min_dot: float) -> Array:
	var out := []
	if not Game.is_authority():
		return out
	var space := get_world_3d().direct_space_state
	var candidates := []
	for v: RagdollFighter in get_tree().get_nodes_in_group("fighters"):
		if v != f and not v.eliminated:
			candidates.append([v, v.parts.chest])
	for b in get_tree().get_nodes_in_group("props"):
		if b is RigidBody3D:
			candidates.append([null, b])
	for c in candidates:
		var to: Vector3 = c[1].global_position - from
		var dist := to.length()
		if dist > reach or (dist > 1.2 and to.normalized().dot(dir) < min_dot):
			continue
		var ray := PhysicsRayQueryParameters3D.create(from, c[1].global_position, Game.LAYER_WORLD)
		if space.intersect_ray(ray):
			continue
		var push := (to.normalized() + dir).normalized()
		out.append({"victim": c[0], "body": c[1], "dir": push, "dist": dist})
	return out


## Held weapons point along the forearm (local -Y).
static func build_look(n: Node3D, which: String) -> void:
	var ball := LowPoly.ball(8, 5)
	match which:
		"megaphone":
			LowPoly.add(n, LowPoly.tube(0.35, 1.0, 10), Color("ff4d4d"), Vector3(0, -0.28, 0), Vector3(0.2, 0.36, 0.2))
			LowPoly.add(n, LowPoly.tube(1.0, 1.0, 10), Color.WHITE, Vector3(0, -0.47, 0), Vector3(0.215, 0.05, 0.215))
			LowPoly.add(n, LowPoly.tube(), Color("f1f1f1"), Vector3(0, -0.06, 0), Vector3(0.075, 0.14, 0.075))
			LowPoly.add(n, LowPoly.cube(), Color("333333"), Vector3(0, -0.12, 0.12), Vector3(0.05, 0.08, 0.16))
		"plunger":
			LowPoly.add(n, LowPoly.tube(), Color("5a6b7b"), Vector3(0, -0.15, 0), Vector3(0.075, 0.5, 0.075), Vector3.ZERO, 0.0, 0.6)
			LowPoly.add(n, LowPoly.cube(), Color("ff9f1c"), Vector3(0, -0.02, 0.1), Vector3(0.06, 0.09, 0.16))
			LowPoly.add(n, LowPoly.tube(), Color("c98b4b"), Vector3(0, -0.45, 0), Vector3(0.025, 0.2, 0.025))
			LowPoly.add(n, LowPoly.tube(0.45, 1.0), Color("d33f3f"), Vector3(0, -0.58, 0), Vector3(0.13, 0.12, 0.13))
		"bean":
			LowPoly.add(n, LowPoly.tube(1.0, 1.0, 10), Color("3fa34d"), Vector3(0, -0.14, 0), Vector3(0.13, 0.26, 0.13))
			for y in [-0.27, -0.01]:
				LowPoly.add(n, LowPoly.tube(1.0, 1.0, 10), Color("cfd6dc"), Vector3(0, y, 0), Vector3(0.137, 0.03, 0.137), Vector3.ZERO, 0.0, 0.8)
			LowPoly.add(n, ball, Color("8a3b1c"), Vector3(0, -0.14, -0.12), Vector3(0.05, 0.075, 0.03))
			LowPoly.add(n, ball, Color("ffb703"), Vector3(0, 0.05, 0), Vector3.ONE * 0.03, Vector3.ZERO, 2.0)
		"blower":
			LowPoly.add(n, LowPoly.cube(), Color("ff8c1a"), Vector3(0, -0.02, 0.06), Vector3(0.2, 0.24, 0.24))
			LowPoly.add(n, LowPoly.tube(0.7, 1.0), Color("2b2d33"), Vector3(0, -0.38, 0), Vector3(0.1, 0.55, 0.1))
			LowPoly.add(n, LowPoly.tube(), Color("444a55"), Vector3(0.11, -0.02, 0.06), Vector3(0.08, 0.04, 0.08), Vector3(0, 0, 90))
		"chicken":
			var y := Color("ffd93d")
			LowPoly.add(n, ball, y, Vector3(0, -0.3, 0), Vector3(0.1, 0.19, 0.11))
			LowPoly.add(n, LowPoly.tube(), y, Vector3(0, -0.52, 0), Vector3(0.045, 0.22, 0.045))
			LowPoly.add(n, ball, y, Vector3(0, -0.66, 0), Vector3(0.075, 0.08, 0.08))
			LowPoly.add(n, LowPoly.tube(0.0, 1.0, 5), Color("ff8c1a"), Vector3(0, -0.67, -0.1), Vector3(0.03, 0.09, 0.03), Vector3(-90, 0, 0))
			LowPoly.add(n, ball, Color("e63946"), Vector3(0, -0.73, 0.02), Vector3(0.025, 0.05, 0.06))
			for x in [-1.0, 1.0]:
				LowPoly.add(n, ball, Color.BLACK, Vector3(0.06 * x, -0.68, -0.04), Vector3.ONE * 0.016)
				LowPoly.add(n, LowPoly.tube(), Color("ff8c1a"), Vector3(0.04 * x, -0.06, 0), Vector3(0.018, 0.2, 0.018))
				LowPoly.add(n, ball, y.darkened(0.1), Vector3(0.1 * x, -0.32, 0), Vector3(0.03, 0.12, 0.07))
		"pan":
			LowPoly.add(n, LowPoly.tube(), Color("2b2b30"), Vector3(0, -0.17, 0), Vector3(0.028, 0.36, 0.028))
			LowPoly.add(n, LowPoly.tube(1.0, 0.85, 12), Color("3b3b42"), Vector3(0, -0.53, 0), Vector3(0.23, 0.06, 0.23), Vector3(90, 0, 0), 0.0, 0.7)
			LowPoly.add(n, LowPoly.tube(1.0, 1.0, 10), Color.WHITE, Vector3(0, -0.53, 0.035), Vector3(0.12, 0.015, 0.13), Vector3(90, 0, 0))
			LowPoly.add(n, ball, Color("ffb703"), Vector3(0, -0.53, 0.045), Vector3(0.05, 0.05, 0.03))

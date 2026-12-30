class_name MatchSync extends Node
## Keeps a match the same on every screen. On the host it packs the world into a small
## packet 20 times a second. On a guest it unpacks it and sends the guest's input back.

const EVERY := 3 ## Physics ticks between packets: 60 / 3 = 20 a second.
const PROP_LIMIT := 40
## Guests make these themselves, so sending them would play them twice.
const LOCAL_FX := ["glass", "steam"]

var game: Match
var _tick := 0
var _seq := 0
var _last_seq := -1
var _fx := []
var _props_sent := {}
var _prop_cursor := 0
var _prop_goal := {}
var _shots := {}
var _held := 0
var _history := [0, 0, 0, 0, 0]


func _ready() -> void:
	Net.message.connect(_on_message)
	if Net.mode == Net.Mode.HOST:
		game.effects.played.connect(_record_fx)


func new_round() -> void:
	_last_seq = -1
	_props_sent.clear()
	_prop_goal.clear()
	_shots.clear()
	_fx.clear()


func _physics_process(dt: float) -> void:
	_tick += 1
	if Net.mode == Net.Mode.HOST:
		if _tick % EVERY == 0 and Net.players.size() > 1:
			_seq += 1
			Net.send_fast(Net.EVERYONE, "world", _pack())
			if not _fx.is_empty():
				Net.send_fast(Net.EVERYONE, "fx", [game.round_number, _fx])
		if _tick % EVERY == 0:
			_fx = []
	elif Net.mode == Net.Mode.GUEST:
		_send_input()
		_glide(dt)


# --- Guest to host ---------------------------------------------------------

func _send_input() -> void:
	if not is_instance_valid(game.player) or game.player.eliminated:
		return
	# Overlapping packets carry every recent press, so a quick tap survives a lost one.
	_history.push_back(game.player.input.buttons)
	_history.pop_front()
	if _tick % EVERY != 0:
		return
	var i := FighterInput.new()
	i.from_bytes(game.player.input.to_bytes())
	for b in _history:
		i.buttons |= b
	_seq += 1
	Net.send_fast(Net.HOST_ID, "input", [_seq, i.to_bytes()])


func _on_message(from: int, kind: String, data: Variant) -> void:
	if Net.mode == Net.Mode.HOST:
		if kind == "input" and data is Array and data.size() == 2 and data[0] is int and data[1] is PackedByteArray:
			for i in game.slots.size():
				if game.slots[i].peer == from and data[0] > game.slots[i].get("seq", -1):
					game.slots[i]["seq"] = data[0]
					if i < game.fighters.size():
						game.fighters[i].input.from_bytes(data[1])
	else:
		if kind == "world" and data is PackedByteArray:
			_unpack(data)
		elif kind == "fx" and data is Array and data[0] == game.round_number:
			for f in data[1]:
				_play_fx(f)


# --- Sounds and particles --------------------------------------------------

func _record_fx(kind: String, pos: Vector3, data: Dictionary) -> void:
	if kind in LOCAL_FX or _fx.size() > 30:
		return
	var d := data.duplicate()
	if d.has("on"): # nodes cannot be sent, so say which one it was
		var on = d.on
		d.erase("on")
		var f := RagdollFighter.of(on) if is_instance_valid(on) else null
		if f:
			d["on_part"] = [f.fighter_id, on.get_meta("part")]
		elif is_instance_valid(on):
			d["on_prop"] = game.arena.props.find(on) if on is RigidBody3D else -1
	_fx.append([kind, pos, d])


func _play_fx(f: Array) -> void:
	var d: Dictionary = f[2]
	if d.has("on_part") and d.on_part[0] < game.fighters.size():
		d["on"] = game.fighters[d.on_part[0]].parts.get(d.on_part[1])
	elif d.has("on_prop"):
		var p = game.arena.props[d.on_prop] if d.on_prop >= 0 and d.on_prop < game.arena.props.size() else game.arena
		if is_instance_valid(p):
			d["on"] = p
	game.effects.play(f[0], f[1], d)


# --- The world packet ------------------------------------------------------

func _put_vec(b: StreamPeerBuffer, v: Vector3) -> void:
	b.put_float(v.x)
	b.put_float(v.y)
	b.put_float(v.z)


func _get_vec(b: StreamPeerBuffer) -> Vector3:
	var x := b.get_float()
	var y := b.get_float()
	return Vector3(x, y, b.get_float())


func _put_quat(b: StreamPeerBuffer, q: Quaternion) -> void:
	for v in [q.x, q.y, q.z, q.w]:
		b.put_16(int(clampf(v, -1.0, 1.0) * 32767.0))


func _get_quat(b: StreamPeerBuffer) -> Quaternion:
	var x := b.get_16() / 32767.0
	var y := b.get_16() / 32767.0
	var z := b.get_16() / 32767.0
	var q := Quaternion(x, y, z, b.get_16() / 32767.0)
	return q.normalized() if q.length_squared() > 0.01 else Quaternion.IDENTITY


func _pack() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u16(game.round_number)
	b.put_u32(_seq)
	var kinds := Weapon.DEFS.keys()
	b.put_u8(game.fighters.size())
	for f in game.fighters:
		var aiming: bool = f._arm == RagdollFighter.Arm.AIM
		b.put_u8(int(f.ko) | int(f.eliminated) << 1 | int(aiming) << 2)
		b.put_u8(kinds.find(f.weapon.kind) if f.weapon else 255)
		b.put_u8(clampi(f.weapon.uses, 0, 255) if f.weapon else 0)
		b.put_u16(int(f.stink))
		b.put_u8(int(f._charge * 255.0))
		if f.eliminated:
			continue
		var c := f.centre()
		_put_vec(b, c)
		for body: RigidBody3D in f.parts.values():
			var off := (body.global_position - c) * 8000.0
			for v in [off.x, off.y, off.z]:
				b.put_16(clampi(int(v), -32767, 32767))
			_put_quat(b, body.global_basis.get_rotation_quaternion())
	b.put_float(game.arena.ball._time if game.arena.ball else 0.0)
	var broken := 0
	for i in game.arena.panes.size():
		if not is_instance_valid(game.arena.panes[i]) or game.arena.panes[i].is_queued_for_deletion():
			broken |= 1 << i
	b.put_u64(broken)
	_pack_group(b, "projectiles")
	_pack_group(b, "weapon_drops")
	_pack_props(b)
	return b.data_array


func _pack_group(b: StreamPeerBuffer, group: String) -> void:
	var list := get_tree().get_nodes_in_group(group).filter(
			func(n): return not n.is_queued_for_deletion()).slice(0, 40)
	b.put_u8(list.size())
	for n in list:
		b.put_u32(n.net_id)
		b.put_u8((Projectile.BASE if n is Projectile else Weapon.DEFS).keys().find(n.kind))
		b.put_u8(int(n is WeaponDrop and n._landed))
		_put_vec(b, n.global_position)
		_put_quat(b, n.global_basis.get_rotation_quaternion())


## Only furniture that moved, plus two more in turn in case an earlier packet was lost.
func _pack_props(b: StreamPeerBuffer) -> void:
	var props := game.arena.props
	var pick := []
	for i in props.size():
		if pick.size() < PROP_LIMIT:
			var t := props[i].global_transform
			var old = _props_sent.get(i)
			if old == null or t.origin.distance_to(old.origin) > 0.01 or t.basis.x.distance_to(old.basis.x) + t.basis.y.distance_to(old.basis.y) > 0.02:
				pick.append(i)
				_props_sent[i] = t
	for k in mini(2, props.size()):
		_prop_cursor = (_prop_cursor + 1) % props.size()
		if not _prop_cursor in pick:
			pick.append(_prop_cursor)
	b.put_u8(pick.size())
	for i in pick:
		b.put_u8(i)
		_put_vec(b, props[i].global_position)
		_put_quat(b, props[i].global_basis.get_rotation_quaternion())


func _unpack(bytes: PackedByteArray) -> void:
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	if b.get_u16() != game.round_number:
		return # left over from another round
	var seq := b.get_u32()
	if seq <= _last_seq:
		return # arrived late, and something newer is already on screen
	_last_seq = seq
	var kinds := Weapon.DEFS.keys()
	var count := b.get_u8()
	if count != game.fighters.size():
		return
	for f in game.fighters:
		var flags := b.get_u8()
		var w := b.get_u8()
		var s := {"ko": flags & 1 != 0, "out": flags & 2 != 0, "clump": flags & 4 != 0,
			"weapon": kinds[w] if w < kinds.size() else "", "uses": b.get_u8(), "stink": float(b.get_u16()), "pose": []}
		f._charge = b.get_u8() / 255.0
		f._arm = RagdollFighter.Arm.AIM if s.clump else RagdollFighter.Arm.IDLE
		if not s.out:
			var c := _get_vec(b)
			for i in f.parts.size():
				var x := b.get_16()
				var y := b.get_16()
				s.pose.append(c + Vector3(x, y, b.get_16()) / 8000.0)
				s.pose.append(_get_quat(b))
		f.apply_snapshot(s)
	var clock := b.get_float()
	if game.arena.ball and absf(game.arena.ball._time - clock) > 0.12:
		game.arena.ball._time = clock
	var broken := b.get_u64()
	for i in game.arena.panes.size():
		if broken & (1 << i) and is_instance_valid(game.arena.panes[i]):
			game.arena.panes[i].get_meta("shatter").call(Vector3.ZERO)
	_unpack_group(b, "projectiles")
	_unpack_group(b, "weapon_drops")
	for k in b.get_u8():
		var i := b.get_u8()
		var pos := _get_vec(b)
		_prop_goal[i] = [pos, _get_quat(b)]


func _unpack_group(b: StreamPeerBuffer, group: String) -> void:
	var seen := {}
	for k in b.get_u8():
		var id := b.get_u32()
		var kind := b.get_u8()
		var landed := b.get_u8() == 1
		var pos := _get_vec(b)
		var turn := _get_quat(b)
		var key := "%s%d" % [group, id]
		seen[key] = true
		if not is_instance_valid(_shots.get(key)):
			_shots[key] = _make_view(group, kind, pos)
		_shots[key].set_meta("goal", [pos, turn])
		if landed and _shots[key] is WeaponDrop:
			_shots[key]._land()
	for key: String in _shots.keys():
		if key.begins_with(group) and not seen.has(key):
			if is_instance_valid(_shots[key]):
				_shots[key].queue_free()
			_shots.erase(key)


func _make_view(group: String, kind: int, pos: Vector3) -> Node3D:
	var n: Node3D
	if group == "projectiles":
		n = Node3D.new()
		Projectile.build_look(n, Projectile.BASE.keys()[kind % Projectile.BASE.size()])
	else:
		n = WeaponDrop.new()
		n.kind = Weapon.DEFS.keys()[kind % Weapon.DEFS.size()]
		n.is_view = true
	n.position = pos
	n.add_to_group("round_only")
	game.add_child(n)
	return n


## Slides everything toward the last reported place, so 20 updates a second look smooth.
func _glide(dt: float) -> void:
	var blend := 1.0 - exp(-24.0 * dt)
	for n in _shots.values():
		if is_instance_valid(n):
			_slide(n, n.get_meta("goal"), blend)
	for i: int in _prop_goal:
		if i < game.arena.props.size():
			_slide(game.arena.props[i], _prop_goal[i], blend)


func _slide(n: Node3D, goal: Array, blend: float) -> void:
	var q := n.global_basis.get_rotation_quaternion().slerp(goal[1], blend)
	n.global_transform = Transform3D(Basis(q), n.global_position.lerp(goal[0], blend))

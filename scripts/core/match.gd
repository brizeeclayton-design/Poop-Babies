class_name Match extends Node3D
## Runs one round after another: map, fighters, weapon drops, falls and scores.
##
## Online, the host runs this for real and guests run it as a picture: they build the
## same map from the same seed, then MatchSync tells them where everything is.

signal event(kind: String, data: Dictionary) ## Drives the HUD: "round", "go", "out", "win", "champion", "pickup".

const STORM_AFTER := 75.0 ## Seconds before bean bombs start raining, so rounds always end.

enum State { COUNTDOWN, FIGHT, ROUND_OVER, MATCH_OVER }

var slots: Array[Dictionary] = [] ## {"name", "peer"} for each fighter. peer -1 is a bot.
var demo := false ## All bots, used behind the menu.
var fighters: Array[RagdollFighter] = []
var scores: Array[int] = []
var state := State.COUNTDOWN
var round_number := 0
var stage := 0
var map_seed := 0
var player: RagdollFighter
var arena: Arena
var camera: GameCamera
var effects: Effects

var _timer := 0.0
var _tick := -1
var _next_drop := 3.0
var _fight_time := 0.0
var _next_bean := 0.0
var _drop_count := 0
var _rng := RandomNumberGenerator.new()
var _last_stage := -1
var _sync: MatchSync


func _ready() -> void:
	_rng.randomize()
	effects = Effects.new()
	add_child(effects)
	camera = GameCamera.new()
	add_child(camera)
	camera.make_current()
	effects.camera = camera
	if Net.is_online() and not demo:
		_sync = MatchSync.new()
		_sync.game = self
		add_child(_sync)
		Net.guest_left.connect(_on_guest_left)
		Net.message.connect(_on_net_message)
	if Game.is_authority() or demo:
		next_round()


## Decides who sits where. People keep their fighter between rounds, newcomers take
## over a bot, and bots fill the rest.
func _fill_slots() -> void:
	var total := 5 if demo else Game.bot_count + 1
	if slots.is_empty():
		if not demo:
			slots.append({"name": Net.my_name, "peer": Net.my_id})
	if Net.mode == Net.Mode.HOST and not demo:
		total = maxi(total, Net.players.size())
		for id in Net.players:
			if slots.any(func(s): return s.peer == id):
				continue
			var bot := slots.find_custom(func(s): return s.peer == -1)
			if bot >= 0:
				slots[bot] = {"name": Net.players[id], "peer": id}
			elif slots.size() < Net.MAX_PLAYERS:
				slots.append({"name": Net.players[id], "peer": id})
	while slots.size() < total:
		slots.append({"name": "", "peer": -1})
	while scores.size() < slots.size():
		scores.append(0)


func _round_data() -> Dictionary:
	return {"stage": stage, "seed": map_seed, "number": round_number, "slots": slots.map(
			func(s): return {"name": s.name, "peer": s.peer}), "scores": scores, "wins": Game.wins_needed}


## Called by main.gd on guests when the host starts a round.
func join_round(d: Dictionary) -> void:
	slots.assign(d.slots)
	scores.assign(d.scores)
	Game.wins_needed = d.wins
	round_number = d.number
	start_round(d.stage, d.seed)


func _on_guest_left(id: int) -> void:
	for i in slots.size():
		if slots[i].peer == id:
			slots[i] = {"name": "", "peer": -1}
			var f := fighters[i]
			event.emit("left", {"who": f})
			_add_bot(f, state != State.COUNTDOWN)


func _on_net_message(from: int, kind: String, data: Variant) -> void:
	if kind == "joined" and Net.mode == Net.Mode.HOST:
		Net.send(from, "round", _round_data()) # watch this one, play the next
	elif kind == "event" and Net.mode == Net.Mode.GUEST:
		_from_host(data)


## Tells the HUD here, and the HUD on every guest.
func _announce(kind: String, data: Dictionary) -> void:
	event.emit(kind, data)
	if Net.mode == Net.Mode.HOST and not demo:
		var d := data.duplicate()
		d["round"] = round_number
		d["scores"] = scores
		if d.has("who"):
			d.who = d.who.fighter_id if d.who else -1
		Net.send(Net.EVERYONE, "event", [kind, d])


func _from_host(msg: Array) -> void:
	var d: Dictionary = msg[1]
	if d.round != round_number:
		return
	scores.assign(d.scores)
	if d.has("who"):
		d.who = fighters[d.who] if d.who >= 0 else null
	if d.has("by_id"):
		d["by"] = fighters[d.by_id].display_name if d.by_id >= 0 else ""
	match msg[0]:
		"win": state = State.ROUND_OVER
		"champion": state = State.MATCH_OVER
	event.emit(msg[0], d)
	_round_sound(msg[0])


func _round_sound(kind: String) -> void:
	if not demo and kind in ["win", "champion"]:
		Sfx.play_ui(kind)


func next_round() -> void:
	_fill_slots()
	stage = Game.stage
	if stage == Game.Stage.RANDOM or demo:
		stage = _rng.randi() % 3
		if stage == _last_stage:
			stage = (stage + 1 + _rng.randi() % 2) % 3
	_last_stage = stage
	round_number += 1
	start_round(stage, _rng.randi())
	if Net.mode == Net.Mode.HOST and not demo:
		Net.send(Net.EVERYONE, "round", _round_data())


## Everything a client needs to build the same round is in these two numbers.
func start_round(which: int, with_seed: int) -> void:
	stage = which
	map_seed = with_seed
	for f in fighters:
		f.queue_free()
	fighters.clear()
	player = null
	if _sync:
		_sync.new_round()
	for n in get_tree().get_nodes_in_group("round_only"):
		n.queue_free()
	if arena:
		remove_child(arena)
		arena.queue_free()
	arena = Arena.create(stage, map_seed)
	arena.fx.connect(effects.play)
	add_child(arena)
	effects.set_sky(arena.sky_colors())
	var spots := arena.spawns.duplicate()
	for i in slots.size():
		var p: Vector3 = spots[i % spots.size()]
		var f := RagdollFighter.new()
		f.name = "Fighter%d" % i
		add_child(f)
		f.setup(i, p + Vector3.UP * 0.05, atan2(p.x, p.z))
		f.set_physics_process(false) # hold still until the countdown ends
		_hold(f, true)
		f.fx.connect(effects.play)
		f.throw_requested.connect(_on_throw.bind(f))
		fighters.append(f)
		if slots[i].name != "":
			f.display_name = slots[i].name
		if not Game.is_authority():
			f.make_puppet()
		if slots[i].peer == Net.my_id:
			player = f
			f.display_name = "You"
			var c := PlayerController.new()
			c.fighter = f
			c.camera = camera
			f.add_child(c)
			camera.snap_to(f)
		elif slots[i].peer == -1 and Game.is_authority():
			_add_bot(f, false)
	camera.orbit = demo
	if player == null and not demo:
		camera.snap_to(fighters[0])
	state = State.COUNTDOWN
	_timer = 3.0 if not demo else 0.5
	_tick = -1
	_next_drop = 3.0
	_fight_time = 0.0
	event.emit("round", {"number": round_number, "stage": Game.STAGE_NAMES[stage]})


func _add_bot(f: RagdollFighter, running: bool) -> void:
	var b := BotController.new()
	b.fighter = f
	b.arena = arena
	b.skill = randf_range(0.4, 0.8)
	b.set_physics_process(running)
	f.add_child(b)


func _hold(f: RagdollFighter, on: bool) -> void:
	for body: RigidBody3D in f.parts.values():
		body.freeze = on


func _physics_process(dt: float) -> void:
	_timer -= dt
	match state:
		State.COUNTDOWN:
			var n := int(ceil(_timer))
			if n != _tick and n > 0 and not demo:
				_tick = n
				event.emit("count", {"n": n})
				Sfx.play_ui("tick")
			if _timer <= 0.0:
				state = State.FIGHT
				event.emit("go", {})
				if not demo:
					Sfx.play_ui("go")
				for f in fighters:
					if not f.is_puppet:
						_hold(f, false)
					f.set_physics_process(true)
					for c in f.get_children():
						if c is BotController:
							c.set_physics_process(true)
		State.FIGHT:
			_watch_survivor()
			if Game.is_authority():
				_check_falls()
				_drop_weapons(dt)
				_bean_storm(dt)
				_check_pickups()
				_check_winner()
		State.ROUND_OVER:
			if Game.is_authority():
				_check_falls()
			if _timer <= 0.0 and Game.is_authority():
				next_round()


func _check_falls() -> void:
	for f in fighters:
		if f.eliminated:
			continue
		if f.centre().y < arena.KILL_Y and not f.has_meta("screamed"):
			f.set_meta("screamed", true)
			effects.play("fall", f.centre(), {"id": f.fighter_id})
		if f.centre().y < arena.KILL_Y - 9.0:
			f.eliminate()
			effects.play("out", f.centre(), {})
			var by := f.last_attacker if is_instance_valid(f.last_attacker) else null
			_announce("out", {"who": f, "by": by.display_name if by else "", "by_id": by.fighter_id if by else -1})


## Once the man on camera is out, follow somebody who is still fighting.
func _watch_survivor() -> void:
	if not is_instance_valid(camera.follow) or not camera.follow.eliminated:
		return
	for f in fighters:
		if not f.eliminated:
			camera.follow = f
			return


func _check_winner() -> void:
	var alive := fighters.filter(func(f): return not f.eliminated and not f.has_meta("screamed"))
	if alive.size() > 1:
		return
	var who: RagdollFighter = alive[0] if alive.size() == 1 else null
	state = State.ROUND_OVER
	_timer = 4.0
	if who:
		scores[who.fighter_id] += 1
		if scores[who.fighter_id] >= Game.wins_needed and not demo:
			state = State.MATCH_OVER
			_announce("champion", {"who": who})
			_round_sound("champion")
			return
	_announce("win", {"who": who})
	_round_sound("win")


# --- Weapons falling from the sky ------------------------------------------

func _drop_weapons(dt: float) -> void:
	_next_drop -= dt
	if _next_drop > 0.0:
		return
	_next_drop = _rng.randf_range(4.0, 7.0)
	if get_tree().get_nodes_in_group("weapon_drops").size() >= 4 or arena.drops.is_empty():
		return
	var kinds := Weapon.DEFS.keys()
	spawn_drop(kinds[_rng.randi() % kinds.size()], arena.drops[_rng.randi() % arena.drops.size()])


## Sudden death: bean bombs rain down near whoever is left.
func _bean_storm(dt: float) -> void:
	var before := _fight_time
	_fight_time += dt
	if _fight_time < STORM_AFTER:
		return
	if before < STORM_AFTER:
		_announce("storm", {})
	_next_bean -= dt
	if _next_bean > 0.0:
		return
	_next_bean = 0.8
	var alive := fighters.filter(func(f): return not f.eliminated)
	if alive.is_empty():
		return
	var near: Vector3 = alive[_rng.randi() % alive.size()].centre()
	_on_throw("bean", near + Vector3(_rng.randf_range(-3, 3), 9.0, _rng.randf_range(-3, 3)), Vector3.DOWN * 4.0, null)


func spawn_drop(kind: String, at: Vector3) -> WeaponDrop:
	var d := WeaponDrop.new()
	d.kind = kind
	d.net_id = _drop_count
	_drop_count += 1
	d.position = at + Vector3.UP * 10.0
	d.add_to_group("weapon_drops")
	d.add_to_group("round_only")
	add_child(d)
	effects.play("drop", d.position, {})
	return d


func _check_pickups() -> void:
	for d: WeaponDrop in get_tree().get_nodes_in_group("weapon_drops"):
		if d.is_queued_for_deletion():
			continue
		for f in fighters:
			if f.eliminated or f.ko or f.weapon or f.stiffness < 0.7:
				continue
			if f.centre().distance_to(d.global_position) < 1.1:
				f.equip(d.kind)
				effects.play("pickup", d.global_position, {})
				_announce("pickup", {"who": f, "title": f.weapon.title()})
				d.queue_free()
				break


func _on_throw(kind: String, pos: Vector3, velocity: Vector3, from: RagdollFighter) -> void:
	if not Game.is_authority():
		return
	var p := Projectile.create(kind, from, pos, velocity)
	p.fx.connect(effects.play)
	p.net_id = _drop_count
	_drop_count += 1
	p.add_to_group("projectiles")
	p.add_to_group("round_only")
	add_child(p)

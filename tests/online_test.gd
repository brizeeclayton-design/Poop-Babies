extends Node
## One side of an online match, driven without a person. tests/online_test.sh runs a host
## and two guests against a local room server and compares what they saw.
var main: Node
func arg(n: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % n):
			return a.get_slice("=", 1)
	return ""
func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout
func _ready() -> void:
	var role := arg("role")
	var file := arg("code")
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	Net.closed.connect(func(r): print("CLOSED ", r))
	if role == "host":
		Game.stage = int(arg("stage"))
		Game.bot_count = 3
		main.online._name.text = "Hosty"
		Net.host("Hosty")
		await Net.room_ready
		var f := FileAccess.open(file, FileAccess.WRITE)
		f.store_string(Net.code)
		f.close()
		while Net.players.size() < 3: await wait(0.1)
		main.start_match()
	else:
		while not FileAccess.file_exists(file) or FileAccess.get_file_as_string(file).length() != 5: await wait(0.1)
		Net.join(FileAccess.get_file_as_string(file), role)
		await Net.room_ready
		while main.current.demo: await wait(0.05)
	var events := []
	main.current.event.connect(func(k, d): events.append(k + (":%d" % d.who.fighter_id if d.get("who") else "")))
	await wait(3.6)
	if role != "host" and main.current.player: # walk and jump, and see whether the host moved us
		var p: RagdollFighter = main.current.player
		for c in p.get_children(): if c is PlayerController: c.free()
		var a := p.centre()
		p.input.press(FighterInput.ATTACK)
		p.input.move = Vector2(-a.x, -a.z).normalized()
		await wait(0.7)
		print("%s moved %.1f m" % [role, p.centre().distance_to(a)])
		p.input.buttons = 0
		p.input.move = Vector2.ZERO
	for k in 4:
		while fmod(Time.get_unix_time_from_system(), 3.0) > 0.05: await get_tree().process_frame
		var m: Match = main.current
		var at := []
		for f in m.fighters: at.append("out" if f.eliminated else "%.1f,%.1f,%.1f" % [f.centre().x, f.centre().y, f.centre().z])
		var fur := Vector3.ZERO
		for p in m.arena.props: fur += p.global_position
		var panes := m.arena.panes.filter(func(g): return is_instance_valid(g)).size()
		print("%s r%d %s props %d %s glass %d stink %s weapons %s" % [role, m.round_number, at, m.arena.props.size(), fur.snappedf(0.1), panes, m.fighters.map(func(f): return int(f.stink)), m.fighters.map(func(f): return f.weapon.kind if f.weapon else "-")])
		if role == "Amy" and k == 1:
			break
		await wait(0.5)
	print(role, " events ", events, " names ", main.current.fighters.map(func(f): return f.display_name))
	if role == "host": print("host slots after Amy left ", main.current.slots.map(func(s): return s.peer))
	else: await wait(0.2)
	get_tree().quit()

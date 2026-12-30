extends Node3D
## Swaps between the menus (with bots brawling behind them) and a real match.

var current: Match
var hud: Hud
var menu: Menu
var online: OnlineMenu


func _ready() -> void:
	hud = Hud.new()
	add_child(hud)
	menu = Menu.new()
	add_child(menu)
	online = OnlineMenu.new()
	add_child(online)
	menu.play_pressed.connect(start_match)
	menu.online_pressed.connect(show_online)
	online.back_pressed.connect(show_menu)
	online.start_pressed.connect(start_match)
	hud.quit_pressed.connect(show_menu)
	hud.again_pressed.connect(start_match)
	Net.closed.connect(_on_closed)
	Net.message.connect(_on_message)
	show_menu()
	if Net.invited_code() != "":
		show_online()


func _swap(demo: bool) -> void:
	get_tree().paused = false
	if current:
		remove_child(current)
		current.queue_free()
	current = Match.new()
	current.demo = demo
	current.process_mode = Node.PROCESS_MODE_PAUSABLE
	current.event.connect(hud.on_event)
	hud.game = current
	add_child(current)


func show_menu() -> void:
	Net.leave()
	if current == null or not current.demo:
		_swap(true)
	hud.visible = false
	online.visible = false
	menu.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func show_online(note := "") -> void:
	menu.visible = false
	online.visible = true
	online.open(note)


func start_match() -> void:
	_enter_fight()
	_swap(false)


func _enter_fight() -> void:
	menu.visible = false
	online.visible = false
	hud.reset()
	hud.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _on_message(_from: int, kind: String, data: Variant) -> void:
	if kind != "round" or Net.mode != Net.Mode.GUEST:
		return
	if current.demo or data.number == 1:
		_enter_fight()
		_swap(false)
	current.join_round(data)


func _on_closed(reason: String) -> void:
	if reason == "":
		return # we left on purpose
	show_menu()
	show_online(reason)

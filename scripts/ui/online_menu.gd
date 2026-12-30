class_name OnlineMenu extends CanvasLayer
## Host or join, then wait in the lobby. Net does the talking.

signal back_pressed
signal start_pressed

const SETTINGS := "user://player.cfg"

var _name: LineEdit
var _code: LineEdit
var _status: Label
var _choose: Control
var _lobby: Control
var _lobby_title: Label
var _lobby_code: Label
var _list: Label
var _start: Button
var _copy: Button
var _busy: Array[Button] = []


func _ready() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.12, 0.07, 0.05, 0.42)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiKit.panel(Color(0.17, 0.1, 0.07, 0.88), 22, 34))
	frame.custom_minimum_size.x = 560
	center.add_child(frame)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	frame.add_child(v)
	v.add_child(UiKit.label("PLAY ONLINE", 48, Color("ffd166"), 12))

	_choose = VBoxContainer.new()
	_choose.add_theme_constant_override("separation", 12)
	v.add_child(_choose)
	_choose.add_child(UiKit.label("Your name", 18, Color("fff3dc"), 5))
	_name = _field("Player", 14)
	_choose.add_child(_name)
	var host := UiKit.button("Host a game", Color("7bd389"), 26)
	host.pressed.connect(func(): _go(func(): Net.host(_name.text), "Opening a room..."))
	_choose.add_child(host)
	_choose.add_child(UiKit.label("or join a friend with their room code", 18, Color("fff3dc"), 5))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_choose.add_child(row)
	_code = _field("CODE", 5)
	_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code.text_changed.connect(func(t: String):
		var clean := Net.clean_code(t)
		if clean != t:
			_code.text = clean
			_code.caret_column = clean.length())
	row.add_child(_code)
	var join := UiKit.button("Join", Color("8ecbf0"), 26)
	join.custom_minimum_size.x = 150
	join.pressed.connect(_join)
	_code.text_submitted.connect(func(_t): _join())
	row.add_child(join)
	_busy = [host, join]

	_lobby = VBoxContainer.new()
	_lobby.add_theme_constant_override("separation", 12)
	v.add_child(_lobby)
	_lobby_title = UiKit.label("", 20, Color("fff3dc"), 5)
	_lobby.add_child(_lobby_title)
	_lobby_code = UiKit.label("", 76, Color("8ecbf0"), 16)
	_lobby.add_child(_lobby_code)
	_copy = UiKit.button("Copy invite link" if OS.has_feature("web") else "Copy code", Color("e8dcc8"), 20)
	_copy.pressed.connect(func():
		DisplayServer.clipboard_set(Net.invite_text())
		_copy.text = "Copied")
	_lobby.add_child(_copy)
	_list = UiKit.label("", 24)
	_lobby.add_child(_list)
	_start = UiKit.button("Start the fight", Color("7bd389"), 30)
	_start.pressed.connect(func(): start_pressed.emit())
	_lobby.add_child(_start)

	_status = UiKit.label("", 18, Color("ffc9a8"), 5)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_status)
	var back := UiKit.button("Back", Color("e8dcc8"), 20)
	back.pressed.connect(func(): back_pressed.emit())
	v.add_child(back)

	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		_name.text = str(cfg.get_value("player", "name", ""))
	_code.text = Net.invited_code()
	Net.room_ready.connect(_show_lobby)
	Net.lobby_changed.connect(_refresh)
	open("")


func _field(hint: String, length: int) -> LineEdit:
	var f := LineEdit.new()
	f.placeholder_text = hint
	f.max_length = length
	f.alignment = HORIZONTAL_ALIGNMENT_CENTER
	f.add_theme_font_size_override("font_size", 28)
	f.add_theme_stylebox_override("normal", UiKit.panel(Color(0, 0, 0, 0.45), 12, 10))
	return f


func open(note: String) -> void:
	_choose.visible = true
	_lobby.visible = false
	_status.text = note
	_wait(false)
	if Net.server_url() == "":
		_status.text = "Online play is not switched on yet: the room server still needs setting up."
		_wait(true)


func _wait(on: bool) -> void:
	for b in _busy:
		b.disabled = on


func _join() -> void:
	if _code.text.length() != 5:
		_status.text = "Room codes have 5 letters."
		return
	_go(func(): Net.join(_code.text, _name.text), "Joining...")


func _go(connect_with: Callable, text: String) -> void:
	if Net.server_url() == "":
		return
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", _name.text)
	cfg.save(SETTINGS)
	_status.text = text
	_wait(true)
	connect_with.call()


func _show_lobby() -> void:
	_choose.visible = false
	_lobby.visible = true
	_status.text = ""
	_copy.text = "Copy invite link" if OS.has_feature("web") else "Copy code"
	var hosting := Net.mode == Net.Mode.HOST
	_lobby_title.text = "Give your friends this room code" if hosting else "You are in. Waiting for the host to start"
	_lobby_code.text = Net.code
	_start.visible = hosting
	if hosting:
		_status.text = "The fight runs on your computer, so keep this window open and in front. Stage and number of fighters come from the main menu."
	_refresh()


func _refresh() -> void:
	var lines := []
	for id in Net.players:
		lines.append(str(Net.players[id]) + (" (host)" if id == Net.HOST_ID else ""))
	_list.text = "\n".join(lines)

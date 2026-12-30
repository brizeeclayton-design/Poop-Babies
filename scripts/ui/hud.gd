class_name Hud extends CanvasLayer
## Scoreboard, crosshair, weapon readout and announcements.

signal quit_pressed
signal again_pressed

var game: Match
var _cards: HBoxContainer
var _big: Label
var _small: Label
var _weapon: Label
var _power: ProgressBar
var _feed: VBoxContainer
var _pause: Control
var _end: Control
var _end_title: Label
var _cross: Control
var _tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_cross = Control.new()
	_cross.set_anchors_preset(Control.PRESET_CENTER)
	_cross.draw.connect(func():
		_cross.draw_arc(Vector2.ZERO, 9, 0, TAU, 20, Color(0, 0, 0, 0.6), 5, true)
		_cross.draw_arc(Vector2.ZERO, 9, 0, TAU, 20, Color.WHITE, 2.5, true)
		_cross.draw_circle(Vector2.ZERO, 2, Color.WHITE))
	root.add_child(_cross)

	_cards = HBoxContainer.new()
	_cards.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 14)
	_cards.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_cards.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_cards.add_theme_constant_override("separation", 10)
	root.add_child(_cards)

	var mid := VBoxContainer.new()
	mid.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 90)
	mid.grow_horizontal = Control.GROW_DIRECTION_BOTH
	root.add_child(mid)
	_big = UiKit.label("", 84, Color("ffd166"), 20)
	_small = UiKit.label("", 28)
	mid.add_child(_big)
	mid.add_child(_small)

	var low := VBoxContainer.new()
	low.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 125)
	low.grow_horizontal = Control.GROW_DIRECTION_BOTH
	low.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(low)
	_weapon = UiKit.label("", 24, Color("ffe9a8"))
	low.add_child(_weapon)
	_power = ProgressBar.new()
	_power.custom_minimum_size = Vector2(220, 16)
	_power.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_power.show_percentage = false
	_power.max_value = 1.0
	_power.step = 0.01
	_power.add_theme_stylebox_override("background", UiKit.panel(Color(0, 0, 0, 0.5), 8, 0))
	_power.add_theme_stylebox_override("fill", UiKit.panel(Color("9c6b3a"), 8, 0))
	low.add_child(_power)

	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_feed.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	root.add_child(_feed)

	_pause = _dialog(root, "PAUSED", [["Keep fighting", Color("7bd389"), _toggle_pause], ["Main menu", Color("e8dcc8"), _leave]])
	_end = _dialog(root, "", [["Fight again", Color("7bd389"), func(): again_pressed.emit()], ["Main menu", Color("e8dcc8"), _leave]])
	_end_title = _end.find_child("Title", true, false)
	var wait := UiKit.label("Waiting for the host to go again", 20)
	wait.name = "Wait"
	_end_title.add_sibling(wait)


func _dialog(root: Control, title: String, buttons: Array) -> Control:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.visible = false
	root.add_child(c)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.panel(Color(0.17, 0.1, 0.07, 0.88), 22, 34))
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var l := UiKit.label(title, 48, Color("ffd166"), 12)
	l.name = "Title"
	v.add_child(l)
	for b in buttons:
		var btn := UiKit.button(b[0], b[1], 26)
		btn.name = b[0]
		btn.pressed.connect(b[2])
		v.add_child(btn)
	return c


func reset() -> void:
	_end.visible = false
	_pause.visible = false
	_big.text = ""
	_small.text = ""


func _unhandled_input(e: InputEvent) -> void:
	if not visible or _end.visible:
		return
	if e.is_action_pressed("pause"):
		_toggle_pause()
	elif e is InputEventMouseButton and e.pressed and not _pause.visible \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# Browsers only allow the mouse to be captured right after a click.
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _toggle_pause() -> void:
	var on := not _pause.visible
	_pause.visible = on
	get_tree().paused = on and not Net.is_online() # a friend's fight cannot wait
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


func _leave() -> void:
	reset()
	quit_pressed.emit()


func _process(_dt: float) -> void:
	if not visible or game == null:
		return
	if _cards.get_child_count() != game.fighters.size():
		_make_cards()
	for i in mini(_cards.get_child_count(), game.fighters.size()):
		var f := game.fighters[i]
		if not is_instance_valid(f):
			continue
		var card := _cards.get_child(i)
		card.modulate = Color(1, 1, 1, 0.35) if f.eliminated else Color.WHITE
		var stink: Label = card.get_meta("stink")
		stink.text = "OUT" if f.eliminated else ("KO!" if f.ko else "%d%% stink" % roundi(f.stink))
		stink.add_theme_color_override("font_color", Color.WHITE.lerp(Color("a6e22e"), clampf(f.stink / 120.0, 0, 1)))
		card.get_meta("wins").text = "%d / %d wins" % [game.scores[i], Game.wins_needed]
	var p := game.player
	var live := is_instance_valid(p) and not p.eliminated
	_cross.visible = live
	_weapon.text = ""
	_power.visible = false
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _pause.visible and not _end.visible:
		_weapon.text = "Click to take control"
	if p == null and game.fighters.size() > 0:
		_weapon.text = "You join in the next round"
	if live:
		if p.weapon:
			_weapon.text = "%s  %s" % [p.weapon.title(), ("%d%%" % maxi(0, p.weapon.uses)) if p.weapon.kind == "blower" else "x%d" % p.weapon.uses]
		elif p._arm == RagdollFighter.Arm.AIM:
			_power.visible = true
			_power.value = p._charge


func _make_cards() -> void:
	for c in _cards.get_children():
		_cards.remove_child(c)
		c.queue_free()
	for f in game.fighters:
		var card := PanelContainer.new()
		var color: Color = FighterLooks.COLORS[f.fighter_id % 6]
		var s := UiKit.panel(Color(0.13, 0.08, 0.06, 0.78), 12, 8)
		s.border_width_top = 6
		s.border_color = color
		card.add_theme_stylebox_override("panel", s)
		card.custom_minimum_size.x = 138
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -2)
		card.add_child(v)
		v.add_child(UiKit.label(f.display_name, 18, color.lightened(0.35), 5))
		var stink := UiKit.label("", 20, Color.WHITE, 5)
		v.add_child(stink)
		var wins := UiKit.label("", 18, Color("ffd166"), 3)
		v.add_child(wins)
		card.set_meta("stink", stink)
		card.set_meta("wins", wins)
		_cards.add_child(card)


func on_event(kind: String, data: Dictionary) -> void:
	if game == null or game.demo:
		return
	match kind:
		"round":
			_make_cards.call_deferred()
			_say("ROUND %d" % data.number, data.stage, 1.2)
		"count":
			_say(str(data.n), _small.text, 1.0)
		"go":
			_say("BRAWL!", "Knock them all off", 1.2)
		"left":
			_log("%s left, a bot took over" % data.who.display_name)
		"storm":
			_say("BEAN STORM!", "Finish it", 1.6)
		"out":
			var who: String = data.who.display_name
			_log("%s fell off" % who if data.by == "" else "%s knocked %s off" % [data.by, who.replace("You", "you")])
			if data.who == game.player:
				_say("SPLAT", "You fell off", 2.0)
		"pickup":
			_log("%s got the %s" % [data.who.display_name, data.title])
		"win":
			_say("DRAW" if data.who == null else ("YOU WIN!" if data.who == game.player else "%s WINS" % data.who.display_name.to_upper()),
					"Next stage coming up", 3.6)
		"champion":
			_big.text = ""
			_small.text = ""
			_end_title.text = "You are the\nsupreme pooper!" if data.who == game.player else "%s is the\nsupreme pooper!" % data.who.display_name
			_end.find_child("Fight again", true, false).visible = Net.mode != Net.Mode.GUEST
			_end.find_child("Wait", true, false).visible = Net.mode == Net.Mode.GUEST
			_end.visible = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _say(big: String, small: String, time: float) -> void:
	_big.text = big
	_small.text = small
	if _tween:
		_tween.kill()
	_big.modulate.a = 1.0
	_small.modulate.a = 1.0
	_tween = create_tween()
	_tween.tween_interval(time)
	_tween.tween_property(_big, "modulate:a", 0.0, 0.4)
	_tween.parallel().tween_property(_small, "modulate:a", 0.0, 0.4)


func _log(text: String) -> void:
	var l := UiKit.label(text, 18, Color.WHITE, 6)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_feed.add_child(l)
	if _feed.get_child_count() > 5:
		_feed.get_child(0).queue_free()
	var t := l.create_tween()
	t.tween_interval(4.0)
	t.tween_property(l, "modulate:a", 0.0, 0.5)
	t.tween_callback(l.queue_free)

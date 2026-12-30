class_name Menu extends CanvasLayer

signal play_pressed
signal online_pressed

const CONTROLS := "WASD move    SPACE jump    LEFT CLICK throw poo / use weapon (hold for power)
RIGHT CLICK punch    F headbutt    Q / E grab with each hand (hold, then walk to climb)    G drop weapon"


func _ready() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.12, 0.07, 0.05, 0.42)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(v)
	v.add_child(UiKit.label("POOP BABIES", 84, Color("ffd166"), 22))
	v.add_child(UiKit.label("Fat men. Full diapers. Long drops.", 24, Color("fff3dc")))
	v.add_child(Control.new())

	v.add_child(UiKit.label("Stage", 20, Color("fff3dc"), 6))
	var stages := HBoxContainer.new()
	stages.alignment = BoxContainer.ALIGNMENT_CENTER
	stages.add_theme_constant_override("separation", 10)
	v.add_child(stages)
	_choices(stages, ["Random"] + Array(Game.STAGE_NAMES), Game.stage + 1, func(i): Game.stage = i - 1)

	v.add_child(UiKit.label("Opponents", 20, Color("fff3dc"), 6))
	var bots := HBoxContainer.new()
	bots.alignment = BoxContainer.ALIGNMENT_CENTER
	bots.add_theme_constant_override("separation", 10)
	v.add_child(bots)
	_choices(bots, ["1", "2", "3", "4", "5"], Game.bot_count - 1, func(i): Game.bot_count = i + 1)

	v.add_child(Control.new())
	var play := UiKit.button("FIGHT!", Color("7bd389"), 38)
	play.custom_minimum_size = Vector2(300, 76)
	play.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	play.pressed.connect(func(): play_pressed.emit())
	v.add_child(play)
	var online := UiKit.button("Play online", Color("8ecbf0"), 24)
	online.custom_minimum_size.x = 300
	online.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	online.pressed.connect(func(): online_pressed.emit())
	v.add_child(online)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var music := UiKit.button("Music: on", Color("e8dcc8"), 18)
	music.pressed.connect(func():
		Sfx.set_music(not Sfx.music_on)
		music.text = "Music: on" if Sfx.music_on else "Music: off")
	row.add_child(music)
	var quit := UiKit.button("Quit", Color("e8dcc8"), 18)
	quit.pressed.connect(func(): get_tree().quit())
	row.add_child(quit)
	quit.visible = not OS.has_feature("web")
	v.add_child(UiKit.label(CONTROLS, 17, Color.WHITE, 6))
	visibility_changed.connect(func(): if visible: play.grab_focus())
	play.grab_focus.call_deferred()


func _choices(row: HBoxContainer, names: Array, selected: int, on_pick: Callable) -> void:
	var group := ButtonGroup.new()
	for i in names.size():
		var b := UiKit.button(names[i], Color("e8dcc8"), 20)
		b.toggle_mode = true
		b.button_group = group
		var picked := UiKit.panel(Color("ffd166"), 14, 12)
		picked.border_width_bottom = 5
		picked.border_color = Color("a87b1c")
		b.add_theme_stylebox_override("pressed", picked)
		b.add_theme_stylebox_override("hover_pressed", picked)
		b.button_pressed = i == selected
		b.custom_minimum_size.x = 64
		b.pressed.connect(func(): on_pick.call(i))
		row.add_child(b)

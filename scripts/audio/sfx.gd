extends Node
## Autoload "Sfx". Sounds live in res://audio as name_1.wav, name_2.wav and so on, and
## a random one is picked each time. Swap any file for your own recording, same name.

const NAMES := ["fart", "bigfart", "splat", "squelch", "slap", "bonk", "coconut", "squeak",
	"ouch", "grunt", "moan", "blast", "blow", "pop", "whoosh", "ko", "fall", "slide_down",
	"pickup", "glass", "steam", "step", "rustle", "tick", "go", "win", "champion", "out", "click"]

var _sounds := {}
var _music: AudioStreamPlayer
var music_on := true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for n in NAMES:
		_sounds[n] = []
		for i in range(1, 7):
			var path := "res://audio/%s_%d.wav" % [n, i]
			if ResourceLoader.exists(path):
				_sounds[n].append(load(path))
		if _sounds[n].is_empty():
			push_warning("No sound file for '%s'" % n)
	_music = AudioStreamPlayer.new()
	_music.volume_db = -15.0
	add_child(_music)
	if ResourceLoader.exists("res://audio/music_1.wav"):
		_music.stream = load("res://audio/music_1.wav")
		_music.finished.connect(func(): if music_on: _music.play())
		_music.play()


func set_music(on: bool) -> void:
	music_on = on
	if on:
		_music.play()
	else:
		_music.stop()


func _pick(sound: String) -> AudioStream:
	var list: Array = _sounds.get(sound, [])
	return null if list.is_empty() else list.pick_random()


func play_at(sound: String, pos: Vector3, pitch := 1.0, volume := 0.0) -> void:
	var stream := _pick(sound)
	if stream == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.pitch_scale = pitch * randf_range(0.93, 1.08)
	p.volume_db = volume
	p.unit_size = 9.0
	p.max_db = 6.0
	p.position = pos
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)


func play_ui(sound: String) -> void:
	var stream := _pick(sound)
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = -5.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

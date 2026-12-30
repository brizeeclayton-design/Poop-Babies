extends Node3D
## Bots play many rounds at full speed: checks every stage plays out, and prints how
## rounds end. Run from a terminal with: godot --headless --fixed-fps 60 res://tests/soak.tscn
func _ready() -> void:
	var stats := {}
	var kos := [0]
	var offs := {"self": 0, "by": 0}
	for which in 3:
		stats[which] = []
		for n in 6:
			Game.stage = which
			seed(which * 100 + n)
			var m := Match.new()
			m.demo = true
			add_child(m)
			m.start_round(which, which * 1000 + n)
			m.event.connect(func(k, d):
				if k == "out": offs["self" if d.by == "" else "by"] += 1)
			for f in m.fighters:
				f.knocked_out.connect(func(_a): kos[0] += 1)
			var ticks := 0
			while m.state != Match.State.ROUND_OVER and ticks < 60 * 150:
				await get_tree().physics_frame
				ticks += 1
			var left := m.fighters.filter(func(f): return not f.eliminated).size()
			stats[which].append("%ds%s" % [ticks / 60, "" if ticks < 9000 else "(%d left)" % left])
			remove_child(m)
			m.free()
		print(Game.STAGE_NAMES[which], " round lengths: ", stats[which])
	print("knockouts ", kos[0], ", falls after a hit ", offs.by, ", unforced falls ", offs.self)
	get_tree().quit()

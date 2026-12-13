class_name Shots
## Self-test: plays through a pump and a trip ending, saving a screenshot of each screen
## to build/shots/. Never touches the real save or plays sound.
##   /Applications/Godot.app/Contents/MacOS/Godot --path ~/spelling-road -- --shots


static func run(main: Control) -> void:
	Game.test_mode = true
	Game.data.weeks = {}
	Game.load_week(Game.week.id)
	var tree := main.get_tree()
	var dir := ProjectSettings.globalize_path("res://build/shots")
	DirAccess.make_dir_recursive_absolute(dir)
	var shot := func(name: String) -> void:
		await RenderingServer.frame_post_draw
		main.get_viewport().get_texture().get_image().save_png(dir + "/" + name + ".png")
		print("shot ", name)
	var wait := func(secs: float) -> void:
		await tree.create_timer(secs).timeout

	await wait.call(1.0)
	await shot.call("1_title")
	main._start("trip")
	await wait.call(0.8)
	await shot.call("2_driving")
	var road: Road = main.road
	while road.state != "pump":
		await tree.process_frame
	await wait.call(0.5)
	await shot.call("3_pick")
	var pump: Pump = road._pump
	pump._on_card(1)
	await wait.call(0.3)
	await shot.call("4_picked")
	pump._on_picked()
	await wait.call(1.5)
	await shot.call("5_learn")
	pump._spell()
	await wait.call(0.5)
	var word: String = pump.w.word
	for i in 3:
		for b in pump.tiles:
			if not b.disabled and b.get_meta("letter") == word[i]:
				pump._on_tile(b)
				break
	await wait.call(0.3)
	await shot.call("6_spelling")
	# Finish the word.
	while pump.placed.size() < word.length():
		var i := pump.placed.size()
		for b in pump.tiles:
			if not b.disabled and b.get_meta("letter") == word[i]:
				pump._on_tile(b)
				break
	await wait.call(0.5)
	await shot.call("7_right")
	var waited := 0
	while road.state != "drive":
		await tree.process_frame
		waited += 1
		if waited % 60 == 0:
			print("state ", road.state, " pump_x ", road.pump_x, " fuel ", road.fuel, " speed ", road.speed)
	# A recall pump: spell it wrong to see the "look at it together" screen.
	var w2: Dictionary = road.queue[0]
	Game.word_state(w2).pick = 0
	Game.word_state(w2).right = 1
	Game.word_state(w2).streak = 1
	road.fuel = 0.1
	while road.state != "pump":
		await tree.process_frame
	await wait.call(0.5)
	await shot.call("8_recall")
	pump = road._pump
	var n: int = pump.w.word.length()
	for b in pump.tiles.duplicate():
		if pump.placed.size() < n:
			pump._on_tile(b)
	await wait.call(0.8)
	await shot.call("9_oops")
	# Jump to the end of the trip.
	pump.finished.emit(true, pump.w.word)
	road.queue.clear()
	road.done = road.total
	while road.state != "done":
		await tree.process_frame
	await wait.call(0.6)
	await shot.call("10_arrived")
	tree.quit()

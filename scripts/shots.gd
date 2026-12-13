class_name Shots
## Self-test: plays a warm-up test (with a few made-up mistakes), then a trip with helpers,
## saving a screenshot of each screen to build/shots/. Never touches the real save or plays
## sound.
##   /Applications/Godot.app/Contents/MacOS/Godot --path ~/spelling-road -- --shots

const MISTAKES := {"holiday": "holaday", "December": "desember", "sleigh": "slay"}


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
	var road: Road = main.road

	for pair in [["surprise", "suprise"], ["holiday", "holaday"], ["December", "desember"], ["sleigh", "slay"], ["friend", "frend"], ["candle", "candel"]]:
		print(pair[0], " / ", pair[1], " -> ", Game.mark_from_mask(pair[0], Game.error_mask(pair[0], pair[1])))
	print("helper: ", Game.helper_marked("surprise", "sur-PRISE"), "  ", Game.helper_marked("December", "Dec-EMBER"),
		"  bad: '", Game.helper_marked("holiday", "HOLLY-day"), "'")

	await wait.call(1.0)
	await shot.call("01_title_warmup")
	main._start("warmup")
	var first := true
	while road.state != "done":
		if road.state != "pump" or road._pump == null:
			await tree.process_frame
			continue
		await wait.call(0.3)
		var pump: Pump = road._pump
		var word: String = pump.w.word
		var attempt: String = MISTAKES.get(word, word.to_lower())
		if first:
			await shot.call("02_warmup_keyboard")
		for ch in attempt:
			pump._on_key(ch)
		if first:
			await wait.call(0.2)
			await shot.call("03_warmup_typed")
			first = false
		pump._on_done()
		while road.state == "pump":
			await tree.process_frame
	await wait.call(0.8)
	await shot.call("04_warmup_results")
	print(Game.warmup_report())

	# A trip, with helpers made for holiday (as the weekly script would).
	Game.week.words[0]["helpers"] = [
		{"kind": "catchphrase", "show": "Holiday has just one L!", "say": "Holiday has just one L!", "picture": ""},
		{"kind": "silly", "show": "hol-I-day", "say": "Hol. Eye. Day.", "picture": ""},
		{"kind": "hidden", "show": "HOLI-day", "say": "Holly. Day.", "picture": ""},
	]
	road.reset()
	main._show_title()
	await wait.call(0.6)
	await shot.call("05_title_after")
	main._start("trip")
	while road.state != "pump" or road._pump == null:
		await tree.process_frame
	await wait.call(0.5)
	var p: Pump = road._pump
	print("first trip word: ", p.w.word, " phase ", p.phase)
	await shot.call("06_pick_helper")
	if p.phase == "pick":
		p._on_card(1)
		p._on_picked()
		await wait.call(1.5)
	await shot.call("07_learn_helper")
	p._spell()
	await wait.call(0.4)
	await shot.call("08_spell_missed_spots")
	var word2: String = p.w.word
	while p.placed.size() < word2.length():
		var i := p.placed.size()
		for b in p.tiles:
			if not b.disabled and b.get_meta("letter") == word2[i]:
				p._on_tile(b)
				break
	while road.state != "drive":
		await tree.process_frame
	road.fuel = 0.1
	while road.state != "pump" or road._pump == null:
		await tree.process_frame
	await wait.call(0.5)
	print("second trip word: ", road._pump.w.word, " mode ", road._pump.mode)
	await shot.call("09_next_word")
	tree.quit()

class_name Shots
## Self-test: plays a warm-up test (with a few made-up mistakes), then a trip with helpers,
## saving a screenshot of each screen to build/shots/. Never touches the real save or plays
## sound.
##   /Applications/Godot.app/Contents/MacOS/Godot --path ~/spelling-road -- --shots

const MISTAKES := {"holiday": "holaday", "candy canes": "candy kanes", "Christmas": "crismas", "reindeer": "raindeer"}


static func run(main: Control) -> void:
	Game.test_mode = true
	main.road.autopilot = true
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
	print("candy canes / candy kanes -> ", Game.mark_from_mask("candy canes", Game.error_mask("candy canes", "candy kanes")))
	print("spaced helper: ", Game.helper_marked("candy canes", "candy-CANES"), "  ", Game.helper_marked("candy canes", "CAN-dy canes"), "  ", Game.helper_marked("candy canes", "candy CANE-s"), "  ", Game.helper_marked("candy canes", "candy ca-NE-s"))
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
	var hw: Dictionary = Game.words().filter(func(x): return x.word == "holiday")[0]
	hw["helpers"] = [
		{"kind": "catchphrase", "show": "Holiday has just one L!", "say": "Holiday has just one L!", "picture": ""},
		{"kind": "silly", "show": "hol-I-day", "say": "Hol. Eye. Day.", "picture": ""},
		{"kind": "hidden", "show": "HOLI-day", "say": "Holly. Day.", "picture": ""},
	]
	road.reset()
	main._show_title()
	await wait.call(0.6)
	await shot.call("05_title_after")
	# Home screen taps, sent through the real window so anything in the way is caught.
	var win := main.get_viewport()
	var poke := func(at: Vector2) -> void:
		for down_now in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down_now
			ev.position = win.get_final_transform() * at
			ev.global_position = ev.position
			Input.parse_input_event(ev)
			await tree.process_frame
	var bad := 0
	for hp in road._props:
		await poke.call(road._prop_rect(hp).get_center())
		if hp.hit_t < 0.0:
			bad += 1
	var beep0 := road._beep_t
	await poke.call(Vector2(road.car_x(), road.road_y() - 60))
	if road._beep_t == beep0:
		bad += 1
	var bits := road._parts.size()
	await poke.call(Vector2(80, 200))
	if road._parts.size() < bits + 10:
		bad += 1
	var wavy: Control = main.wavy
	await poke.call(wavy.global_position + Vector2(wavy.size.x * 0.42, wavy.size.y * 0.5))
	if wavy.hit.is_empty():
		bad += 1
	print("home taps: ", road._props.size(), " characters, failed ", bad)
	if bad > 0 or road._props.is_empty():
		push_error("home screen taps failed")
	await wait.call(0.12)
	await shot.call("05b_home_tapped")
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

	# Two-word spelling: candy canes, built from tiles (the space is filled in for her).
	road._pump.queue_free()
	var cc: Dictionary = {}
	for x in Game.words():
		if x.word == "candy canes":
			cc = x
	var cp := Pump.make(cc, "learn")
	road.add_child(cp)
	road._pump = cp
	await wait.call(1.0)
	await shot.call("09a_candy_canes_pick")
	cp._on_card(1)
	cp._on_picked()
	await wait.call(1.6)
	await shot.call("09b_candy_canes_learn")
	cp._spell()
	await wait.call(0.15)
	# Tap the first tile while the tiles are still popping in: it must stay gone.
	for b in cp.tiles:
		if b.get_meta("letter") == "c":
			cp._on_tile(b)
			break
	await shot.call("10_candy_canes_popping")
	await wait.call(1.2)
	for i in 6:
		for b in cp.tiles:
			if not b.disabled and b.get_meta("letter") == cp._target()[cp.placed.size()]:
				cp._on_tile(b)
				break
	await wait.call(0.06)
	await shot.call("11_candy_canes_boing")
	await wait.call(0.8)
	print("candy canes with spaces: '", cp._with_spaces("candycanes"), "'")
	cp.queue_free()
	road._pump = null
	for x in Game.words():
		if x.word == "Christmas":
			Game.word_state(x).pick = 1
			var xp := Pump.make(x, "learn")
			road.add_child(xp)
			await wait.call(1.5)
			await shot.call("11a_christmas_learn")
			xp.queue_free()
	# The car mid-hop, leaving a pump.
	road.state = "drive"
	road.has_pump = false
	road._jolt(-170.0, -0.8)
	await wait.call(0.12)
	await shot.call("12_car_hop")
	# Scenery: layers and a prop by the road; tap it.
	road.autopilot = true
	road.state = "drive"
	road.fuel = 1.0
	road.has_pump = false
	road.has_goal = false
	road._props.clear()
	road._next_prop = road.scroll
	await wait.call(1.2)
	road.autopilot = false
	road.speed = 0.0
	await wait.call(0.8)
	print("props on screen: ", road._props.size())
	await shot.call("15_scenery_prop")
	if not road._props.is_empty():
		var pr: Dictionary = road._props[0]
		var hit := road._prop_rect(pr).get_center()
		var tap := InputEventMouseButton.new()
		tap.button_index = MOUSE_BUTTON_LEFT
		tap.pressed = true
		tap.position = hit
		road._gui_input(tap)
		var lift := tap.duplicate()
		lift.pressed = false
		road._gui_input(lift)
		print("tapped prop: ", pr.info.file, " hit? ", road.t - pr.hit_t < 0.1, " dragging? ", road._dragging)
		await wait.call(0.35)
		await shot.call("16_prop_tapped")
		# The same thing right behind the car: dragging must drive, not tap it.
		pr.x = road.car_x()
		pr.hit_t = -99.0
		var on_car := tap.duplicate()
		on_car.position = road._prop_rect(pr).get_center()
		road._gui_input(on_car)
		var pull := InputEventMouseMotion.new()
		pull.position = on_car.position + Vector2(130, 0)
		road._gui_input(pull)
		await wait.call(0.4)
		var went := road.speed
		var let_go := on_car.duplicate()
		let_go.pressed = false
		road._gui_input(let_go)
		print("drag over prop: speed ", int(went), " tapped? ", pr.hit_t > 0.0, " still dragging? ", road._dragging)
		if went < 50.0 or pr.hit_t > 0.0 or road._dragging:
			push_error("dragging the car over a prop failed")
		road.speed = 0.0
	# A new scene driving in (a pink-sky copy stands in for a second scene).
	road._scene_ids = ["snowy_woods", "snowy_woods"]
	road.next_scene()
	road._incoming.scene.sky = ["#ff9fc6", "#ffe3ef"]
	road.autopilot = true
	road.fuel = 1.0
	await wait.call(1.6)
	await shot.call("17_scene_driving_in")
	await wait.call(3.5)
	print("scene swapped: ", road._incoming == null)
	road.autopilot = false
	road.speed = 0.0

	# Each kind of stop: the building by the road, the mini game half built, then the reward.
	var sw: Dictionary = {}
	for x in Game.words():
		if x.word == "snowman":
			sw = x
	Game.word_state(sw).pick = 0
	if road._pump:
		road._pump.queue_free()
		road._pump = null
	for kind in ["icecream", "friend", "carwash", "stickers"]:
		road.state = "pump"
		road.speed = 0.0
		road.stop_kind = kind
		road.has_pump = true
		road._pump_used = true
		road.pump_x = road.car_x() + 230
		await wait.call(0.3)
		await shot.call("18_stop_%s_road" % kind)
		var sp := Pump.make(sw, "recall")
		sp.kind = kind
		sp.friend = "bear.png"
		sp.sticker = Sticker.next_new()
		road.add_child(sp)
		road._pump = sp
		await wait.call(1.2)
		for i in 5:
			for b in sp.tiles:
				if not b.disabled and b.get_meta("letter") == sp._target()[sp.placed.size()]:
					sp._on_tile(b)
					break
		await wait.call(0.5)
		await shot.call("19_stop_%s_game" % kind)
		for i in 7:
			for b in sp.tiles:
				if not b.disabled and sp.placed.size() < sp._target().length() and b.get_meta("letter") == sp._target()[sp.placed.size()]:
					sp._on_tile(b)
					break
		await wait.call(0.9)
		await shot.call("19_stop_%s_done" % kind)
		road._on_pump_done(true, "snowman", sw)
		road.state = "pump"
		await wait.call(0.3)
	road.has_pump = false
	road.state = "drive"
	await wait.call(0.5)
	print("stickers: ", Game.data.get("stickers", []), " balloons: ", road._balloons.size())
	await shot.call("20_rewards_on_car")

	# Parked, waiting for her: the "Drag to drive!" hint. Then she drags.
	road.autopilot = false
	road.speed = 0.0
	road.fuel = 0.9
	await wait.call(2.0)
	await shot.call("13_drag_hint")
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = Vector2(300, 600)
	road._gui_input(down)
	var move := InputEventMouseMotion.new()
	move.position = Vector2(420, 600)
	road._gui_input(move)
	var f0 := road.fuel
	await wait.call(1.0)
	print("dragging: speed ", int(road.speed), " fuel used ", snappedf(f0 - road.fuel, 0.001))
	await shot.call("14_dragging")
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	road._gui_input(up)
	await wait.call(2.5)
	var f1 := road.fuel
	await wait.call(1.0)
	print("let go: speed ", int(road.speed), " fuel used while parked ", snappedf(f1 - road.fuel, 0.001))

	# A tour of every scene, with two of its characters by the road.
	road.state = "drive"
	road.speed = 0.0
	road.has_pump = false
	var only := OS.get_environment("SCENE")
	if OS.get_environment("CAR") != "":
		road._car = load(OS.get_environment("CAR"))
	for id in (Scenery.scene_ids() if only == "" or only in Scenery.scene_ids() else [only]):
		if only != "" and id != only:
			continue
		road.scenery.queue_free()
		road.scenery = Scenery.make(road, id)
		road.add_child(road.scenery)
		road.move_child(road.scenery, 0)
		road._props.clear()
		var props: Array = road.scenery.scene.get("props", [])
		for k in mini(2, props.size()):
			var tex := Scenery.texture(id, props[k].file)
			print("scene ", id, " prop ", props[k].file, " loaded ", tex != null)
			if tex:
				road._props.append({"tex": tex, "info": props[k], "x": 560.0 + k * 300.0, "hit_t": -99.0})
		await wait.call(0.5)
		await shot.call("30_scene_" + id)
	tree.quit()

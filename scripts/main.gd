class_name Main
extends Control
## The road with a title card on top. "Let's drive!" starts the week's trip;
## "Practice test" runs the words as a test. With more than one week, the week button
## switches between them.

const PocketSplash := preload("res://scripts/pocket_splash.gd")

var road: Road
var title: Control
var wavy: WavyTitle


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	road = Road.new()
	add_child(road)
	road.home.connect(_show_title)
	await PocketSplash.play(self)
	_show_title()
	if "--shots" in OS.get_cmdline_user_args():
		Shots.run(self)


func _show_title() -> void:
	road.reset()
	if title:
		title.queue_free()
	title = Control.new()
	add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE   # taps reach the road behind it
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Game.style(Color(1, 0.98, 0.92, 0.95), 34, 5, Color("8fd3f4"), 10))
	title.add_child(box)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	box.add_child(v)
	var name := WavyTitle.new()
	name.text = "Biscuit's Road Trip"
	name.custom_minimum_size = Vector2(620, 84)
	v.add_child(name)
	wavy = name
	var sub := Label.new()
	sub.text = "Spell the words to fill up the tank!"
	sub.add_theme_font_size_override("font_size", 28)
	sub.add_theme_color_override("font_color", Game.SOFT_INK)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	if Game.weeks.size() > 1:
		var wk := Game.button("This week: " + Game.week.get("title", ""), Color("845ef7"), 26)
		wk.custom_minimum_size = Vector2(0, 60)
		wk.pressed.connect(_next_week)
		v.add_child(wk)
	else:
		var wk := Label.new()
		wk.text = Game.week.get("title", "No words yet")
		wk.add_theme_font_size_override("font_size", 34)
		wk.add_theme_color_override("font_color", Game.INK)
		wk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(wk)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	v.add_child(row)
	if Game.words().is_empty():
		pass
	elif not Game.warmed_up():
		# A new week starts with a warm-up test, to find the letters she misses.
		var warm := Game.button("Warm-up test", Game.GO, 36)
		warm.custom_minimum_size = Vector2(300, 84)
		warm.pressed.connect(_start.bind("warmup"))
		row.add_child(warm)
	else:
		var go := Game.button("Let's drive!", Game.GO, 36)
		go.custom_minimum_size = Vector2(270, 84)
		go.pressed.connect(_start.bind("trip"))
		row.add_child(go)
		var test := Game.button("Practice test", Color("f08c3a"), 30)
		test.custom_minimum_size = Vector2(240, 84)
		test.pressed.connect(_start.bind("test"))
		row.add_child(test)
		var send := Game.button("Send warm-up to Dad", Color("9aa5b1"), 20)
		send.custom_minimum_size = Vector2(0, 44)
		send.pressed.connect(func():
			Game.share(Game.warmup_report())
			send.text = "Sent / copied!")
		v.add_child(send)
	var ver := Label.new()
	ver.text = "Version " + Game.version()
	ver.add_theme_font_size_override("font_size", 22)
	ver.add_theme_color_override("font_color", Game.SOFT_INK)
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ver)
	Main.center_top(box, 70)
	road.biscuit.set_for("wave", road.t, 2.5)
	Game.pop_in(box, 0.0, 0.6)
	var k := 0
	for c in row.get_children():
		Game.pop_in(c, 0.3 + k * 0.12)
		k += 1


func _next_week() -> void:
	var ids: Array = Game.weeks.map(func(w): return w.id)
	var i := (ids.find(Game.week.id) + 1) % ids.size()
	Game.load_week(ids[i])
	_show_title()


func _start(how: String) -> void:
	title.queue_free()
	title = null
	road.start(how)


## Keeps a panel centred near the top as the screen size changes.
static func center_top(c: Control, top: float) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.offset_top = top


## The title, its letters bobbing in a slow wave. Tap a letter and it jumps.
class WavyTitle extends Control:
	var text := ""
	var t := 0.0
	var hit := {}   # letter index: when she tapped it

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			var i := letter_at(e.position.x)
			if i >= 0:
				hit[i] = t
			accept_event()

	func letter_at(px: float) -> int:
		var font := get_theme_default_font()
		var x := (size.x - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 60).x) / 2.0
		for i in text.length():
			var w := font.get_string_size(text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 60).x
			if px >= x and px < x + w:
				return i
			x += w
		return -1

	func _process(d: float) -> void:
		t += d
		queue_redraw()

	func _draw() -> void:
		var font := get_theme_default_font()
		var fs := 60
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var x := (size.x - w) / 2.0
		for i in text.length():
			var ch := text[i]
			var y := size.y * 0.72 + sin(t * 3.0 - i * 0.45) * 5.0
			var col := Color("d6336c")
			var dt: float = t - hit.get(i, -9.0)
			if dt < 1.5:
				y += Game.hops(dt, 42.0, 8.0, 2.5)
				col = Color.from_hsv(fmod(i * 0.13 + dt * 0.5, 1.0), 0.75, 0.9).lerp(col, dt / 1.5)
			draw_string(font, Vector2(x, y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

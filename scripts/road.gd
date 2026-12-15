class_name Road
extends Control
## The road trip. Penny drives by dragging: hold and pull right to go (the farther, the
## faster), let go and the car coasts to a stop. Driving burns gas; when it runs low a pump
## rolls in, and each pump is one spelling word. Spell it and the tank fills. After the last
## word she reaches the week's destination. A missed word comes back a few pumps later.

signal home

const CAR_SCALE := 1.75
const PUMP_SCALE := 1.5
const MAX_SPEED := 300.0
const TANK_PX := 1500.0   # how far a full tank goes, in screen pixels
const LOW := 0.5          # a pump rolls in when the tank gets this low
const PULL := 2.6         # speed per pixel she drags right of where she touched

var mode := "trip"        # trip, test or warmup
var t := 0.0
var scroll := 0.0
var speed := 0.0
var fuel := 1.0
var state := "idle"       # idle, drive, stopping, pump, filling, done
var queue: Array = []     # words still to spell
var done := 0
var total := 0
var results: Array = []   # test: [{word, attempt, right}]
var pump_x := 0.0         # screen x of the pump while one is in view
var goal_x := 0.0
var has_pump := false
var has_goal := false
var biscuit := Biscuit.Mood.new()
var _backdrop: Texture2D
var _car: Texture2D
var _pump_tex: Texture2D
var _goal: Texture2D
var _pump: Pump
var _end_box: Control
var _confetti: Array = []
# Springs that make the car bouncy: body height, tilt (nose up is negative), Biscuit a beat
# behind the car, the gas needle, the pump's wobble and the trip dots popping.
var _body_y := 0.0
var _body_v := 0.0
var _tilt := 0.0
var _tilt_v := 0.0
var _rider_y := 0.0
var _rider_v := 0.0
var _last_speed := 0.0
var _next_bump := 0.0
var _fuel_shown := 1.0
var _fuel_v := 0.0
var _pump_wobble_t := -9.0
var _dot_t := {}
var _shown_done := 0
# Dragging: where her finger went down, where it is now, and the car's nudge toward it.
var _dragging := false
var _grab_x := 0.0
var _finger_x := 0.0
var _nudge := 0.0
var _still_t := 0.0       # seconds parked while she could be driving (for the hint)
var _hint_said_t := -99.0
var _pump_used := false   # the pump on screen has been used (drive away from it)
var autopilot := false    # self-test: drives itself


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scene: String = Game.week.get("scene", "snow")
	_backdrop = _mirrored(_load_art("backdrop_" + scene, "backdrop_snow"))
	_car = load("res://assets/art/car.png")
	_pump_tex = load("res://assets/art/pump.png")
	_goal = _load_art("goal_" + scene, "goal_snow")


static func _load_art(name: String, fallback: String) -> Texture2D:
	var p := "res://assets/art/%s.png" % name
	return load(p if ResourceLoader.exists(p) else "res://assets/art/%s.png" % fallback)


## The backdrop next to a mirror image of itself, so it scrolls without a seam.
static func _mirrored(tex: Texture2D) -> Texture2D:
	var img := tex.get_image()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	var flip := img.duplicate()
	flip.flip_x()
	var both := Image.create(img.get_width() * 2, img.get_height(), false, img.get_format())
	both.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
	both.blit_rect(flip, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(img.get_width(), 0))
	both.generate_mipmaps()
	return ImageTexture.create_from_image(both)


func start(how: String) -> void:
	mode = how
	queue = Game.words().duplicate()
	if mode == "trip":
		# Words she hasn't got right yet come first.
		queue.sort_custom(func(a, b): return Game.word_state(a).right < Game.word_state(b).right)
	else:
		queue.shuffle()
	total = queue.size()
	done = 0
	results.clear()
	fuel = 0.55
	_fuel_shown = 0.0
	_dot_t.clear()
	_shown_done = 0
	speed = 0.0
	state = "drive"
	_dragging = false
	_still_t = 0.0
	_hint_said_t = t
	has_pump = false
	_jolt(-160.0, -0.6)
	if mode == "warmup":
		Game.say(Game.line("warmup_intro"))
	elif mode == "test":
		Game.say(Game.line("test_intro"))
	elif Game.week_state().trips > 0:
		Game.say(Game.line("drive_again"))
	else:
		Game.say(Game.line("intro"))
	biscuit.set_for("wave", t, 2.0)


func car_x() -> float:
	return size.x * 0.24


func road_y() -> float:
	return size.y - 18.0


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if not e.pressed and _dragging and state == "drive":
			# A flick to the right launches the car, and it coasts.
			var top := MAX_SPEED if fuel > 0.0 else 70.0
			speed = maxf(speed, clampf((e.position.x - _grab_x) * PULL * 0.7, 0.0, top))
		_dragging = e.pressed and state == "drive"
		_grab_x = e.position.x
		_finger_x = e.position.x
		accept_event()
	elif e is InputEventMouseMotion and _dragging:
		_finger_x = e.position.x
		# Dragging back past where she touched moves the grab point, so pulling right
		# again always goes.
		_grab_x = minf(_grab_x, _finger_x)
		accept_event()


## How fast she wants to go: pulling right is the gas pedal; letting go coasts.
func _drive_speed(delta: float) -> float:
	if autopilot:
		return move_toward(speed, MAX_SPEED, 260 * delta)
	var top := MAX_SPEED if fuel > 0.0 else 70.0   # on empty it still putters along
	if _dragging:
		var want := clampf((_finger_x - _grab_x) * PULL, 0.0, top)
		return move_toward(speed, want, 900 * delta)
	return move_toward(speed, 0.0, 170 * delta)


func _springs(delta: float) -> void:
	var dt := minf(delta, 0.05)
	var accel := (speed - _last_speed) / maxf(delta, 0.001)
	_last_speed = speed
	# Speeding up tips the nose up; braking dips it down. Then it springs back level.
	var tilt_target := clampf(-accel * 0.00035, -0.09, 0.09)
	_tilt_v += ((tilt_target - _tilt) * 140.0 - _tilt_v * 8.0) * dt
	_tilt += _tilt_v * dt
	# Little bumps in the road while driving.
	if speed > 40.0 and scroll >= _next_bump:
		_body_v -= randf_range(70.0, 150.0) * speed / MAX_SPEED
		_next_bump = scroll + randf_range(110.0, 300.0)
	_body_v += (-_body_y * 170.0 - _body_v * 6.5) * dt
	_body_y += _body_v * dt
	# Biscuit is a softer spring riding on the car, so she bounces a beat later.
	_rider_v += ((_body_y - _rider_y) * 80.0 - _rider_v * 5.0) * dt
	_rider_y += _rider_v * dt
	# The gas bar swings to its level and settles.
	_fuel_v += ((fuel - _fuel_shown) * 90.0 - _fuel_v * 11.0) * dt
	_fuel_shown += _fuel_v * dt
	if done > _shown_done:
		_dot_t[done - 1] = t
	_shown_done = done
	# The car leans toward her finger while she pulls it.
	var nudge_to := clampf((_finger_x - _grab_x) * 0.25, 0.0, 70.0) if _dragging and state == "drive" else 0.0
	_nudge = lerpf(_nudge, nudge_to, 1.0 - exp(-8.0 * delta))


## A jolt to the car: hop is up (negative), nose is a tip (positive dips the front).
func _jolt(hop: float, nose: float) -> void:
	_body_v += hop
	_tilt_v += nose


func _process(delta: float) -> void:
	t += delta
	_springs(delta)
	match state:
		"drive":
			speed = _drive_speed(delta)
			fuel = maxf(0.0, fuel - speed * delta / TANK_PX)
			if has_pump and _pump_used and pump_x < -200:
				has_pump = false
			if queue.is_empty() and not has_goal and not has_pump:
				goal_x = size.x + 160
				has_goal = true
			elif not queue.is_empty() and fuel < LOW and not has_pump:
				pump_x = size.x + 80
				has_pump = true
				_pump_used = false
				Game.say(Game.line("low_fuel"))
				biscuit.set_for("think", t, 2.0)
			# Close to the pump (or the goal)? The car pulls in by itself.
			if has_pump and not _pump_used and pump_x - (car_x() + 230) < 70:
				state = "stopping"
				_dragging = false
			elif has_goal and goal_x - (car_x() + 380) < 70:
				state = "stopping"
				_dragging = false
			# Parked a while? Remind her how to drive.
			_still_t = _still_t + delta if speed < 5.0 and not _dragging else 0.0
			if _still_t > 4.0 and t - _hint_said_t > 15.0 and not Game.is_speaking():
				Game.say(Game.line("drag_hint"))
				_hint_said_t = t
		"stopping":
			# Ease to a stop with the pump (or the goal) right behind the car.
			var target := car_x() + 230 if has_pump else car_x() + 380
			var x := pump_x if has_pump else goal_x
			var dist := x - target
			speed = clampf(dist * 2.2, 0.0, MAX_SPEED)
			if dist < 2.0:
				speed = 0.0
				_jolt(70.0, 0.9)
				_pump_wobble_t = t
				if has_pump:
					_open_pump()
				else:
					_arrive()
		"filling":
			# Tests refill only partway, so the next pump comes quickly.
			var full := 1.0 if mode == "trip" else LOW + 0.1
			fuel = move_toward(fuel, full, delta * 0.9)
			if fuel >= full:
				state = "drive"
				_still_t = 0.0
				Game.say(Game.line("vroom"))
				_jolt(-120.0, -0.4)
	scroll += speed * delta
	if has_pump:
		pump_x -= speed * delta
	if has_goal and state != "done":
		goal_x -= speed * delta
	for c in _confetti:
		c.v.y += 260 * delta
		c.p += c.v * delta
	queue_redraw()


func _open_pump() -> void:
	state = "pump"
	_pump_used = true
	var w: Dictionary = queue.pop_front()
	var st := Game.word_state(w)
	var how := mode
	if mode == "trip":
		# Words she spelled right in the warm-up go straight to "from memory".
		var warm_right: bool = Game.warmup_of(w).to_lower() == w.word.to_lower() and st.miss == 0
		how = "recall" if (st.right > 0 and st.streak > 0) or warm_right else "learn"
	_pump = Pump.make(w, how)
	_pump.finished.connect(_on_pump_done.bind(w))
	add_child(_pump)


func _on_pump_done(right: bool, attempt: String, w: Dictionary) -> void:
	_pump.queue_free()
	_pump = null
	var st := Game.word_state(w)
	if mode in ["test", "warmup"]:
		results.append({"word": w.word, "attempt": attempt, "right": right})
		if mode == "warmup":
			st.warmup = attempt
		done += 1
	elif right:
		st.right += 1
		st.streak += 1
		done += 1
	else:
		st.miss += 1
		st.streak = 0
		# Comes back a few pumps later. (She did finish building it, so the car still goes.)
		queue.insert(mini(3, queue.size()), w)
	Game.save()
	biscuit.set_for("cheer" if right or mode != "trip" else "happy", t, 1.8)
	state = "filling"


func _arrive() -> void:
	state = "done"
	biscuit.set_for("cheer", t, 4.0)
	for i in 120:
		_confetti.append({"p": Vector2(randf() * size.x, -randf() * 300),
			"v": Vector2(randf_range(-60, 60), randf_range(0, 120)),
			"c": Color.from_hsv(randf(), 0.6, 1.0)})
	var ws := Game.week_state()
	if mode == "trip":
		ws.trips += 1
		Game.say(Game.line("arrived"))
	elif mode == "warmup":
		ws["warmup_time"] = Time.get_datetime_string_from_system()
		Game.say(Game.line("warmup_done"))
	else:
		var right: int = results.filter(func(r): return r.right).size()
		ws.tests.append({"right": right, "of": results.size(),
			"time": Time.get_datetime_string_from_system(), "results": results.duplicate()})
		Game.say(Game.line("test_done"))
	Game.save()
	_show_end()


func _show_end() -> void:
	_end_box = PanelContainer.new()
	_end_box.add_theme_stylebox_override("panel", Game.style(Game.PAGE, 30, 5, Color("8fd3f4"), 10))
	add_child(_end_box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	_end_box.add_child(v)
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Game.INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	if mode == "trip":
		title.text = "You made it to %s!" % Game.week.get("destination", "the end")
	else:
		var right: int = results.filter(func(r): return r.right).size()
		if mode == "warmup":
			title.text = "Warm-up done! %d out of %d right away" % [right, results.size()]
		else:
			title.text = "Practice test: %d out of %d" % [right, results.size()]
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 26)
		for r in results:
			var l := Label.new()
			l.add_theme_font_size_override("font_size", 26)
			if r.right:
				l.text = "%s  ✓" % r.word
				l.add_theme_color_override("font_color", Color("2f9e44"))
			else:
				l.text = "%s  (%s)" % [r.word, r.attempt]
				l.add_theme_color_override("font_color", Game.TRICKY)
			grid.add_child(l)
		v.add_child(grid)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	v.add_child(row)
	if mode == "warmup":
		var send := Game.button("Send to Dad", Color("845ef7"), 30)
		send.custom_minimum_size = Vector2(230, 72)
		send.pressed.connect(func():
			Game.share(Game.warmup_report())
			send.text = "Sent / copied!")
		row.add_child(send)
	var again := Game.button("Let's drive!" if mode == "warmup" else "Drive again", Game.GO, 30)
	again.custom_minimum_size = Vector2(230, 72)
	again.pressed.connect(func(): _restart("trip"))
	row.add_child(again)
	if mode != "warmup":
		var test := Game.button("Practice test", Color("f08c3a"), 30)
		test.custom_minimum_size = Vector2(230, 72)
		test.pressed.connect(func(): _restart("test"))
		row.add_child(test)
	var h := Game.button("Home", Game.BUTTON, 30)
	h.custom_minimum_size = Vector2(150, 72)
	h.pressed.connect(func(): home.emit())
	row.add_child(h)
	Main.center_top(_end_box, 90)


func _restart(how: String) -> void:
	reset()
	start(how)


## Back to a parked car with nothing on the road.
func reset() -> void:
	if _end_box:
		_end_box.queue_free()
		_end_box = null
	if _pump:
		_pump.queue_free()
		_pump = null
	_confetti.clear()
	has_goal = false
	has_pump = false
	speed = 0.0
	state = "idle"


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	# Scenery: the backdrop fills the height and scrolls left.
	var s := size.y / _backdrop.get_height()
	var tw := _backdrop.get_width() * s
	var off := fmod(scroll, tw)
	var x := -off
	while x < size.x:
		draw_texture_rect(_backdrop, Rect2(x, 0, tw + 1, size.y), false)
		x += tw
	var ground := road_y() - 46

	if has_goal:
		var gs := 2.2
		var gsz := _goal.get_size() * gs
		draw_texture_rect(_goal, Rect2(Vector2(goal_x - gsz.x / 2, ground - gsz.y + 20 * gs), gsz), false)
	if has_pump:
		var psz := _pump_tex.get_size() * PUMP_SCALE
		var pdt := t - _pump_wobble_t
		var sway := sin(pdt * 14.0) * 0.07 * exp(-pdt * 3.0) if pdt > 0.0 else 0.0
		draw_set_transform(Vector2(pump_x, ground + 8), sway)
		draw_texture_rect(_pump_tex, Rect2(Vector2(-psz.x / 2, -psz.y), psz), false)
		draw_set_transform(Vector2.ZERO)

	_draw_car()
	if state == "drive" and _still_t > 1.2 and not autopilot:
		_draw_drag_hint()
	if state != "idle":
		_draw_hud()
	for c in _confetti:
		draw_rect(Rect2(c.p, Vector2(10, 6)), c.c)


func _draw_car() -> void:
	var csz := _car.get_size() * CAR_SCALE
	# A soft shadow that shrinks when the car hops.
	var lift := clampf(-_body_y / 30.0, 0.0, 1.0)
	var cx := car_x() + _nudge
	draw_set_transform(Vector2(cx, road_y() - 2), 0.0, Vector2(1.0 - lift * 0.25, 0.1))
	draw_circle(Vector2.ZERO, csz.x * 0.42, Color(0, 0, 0, 0.12 - lift * 0.05))
	# The car squashes when it lands and stretches when it hops, tipping around its wheels.
	var stretch := clampf(-_body_v * 0.0011, -0.12, 0.12)
	var purr := sin(t * 22.0) * 0.006 if speed > 5 else sin(t * 9.0) * 0.004
	var sc := Vector2(1.0 - stretch * 0.6, 1.0 + stretch + purr)
	draw_set_transform(Vector2(cx, road_y() + 4 + _body_y), _tilt, sc)
	var pos := Vector2(-csz.x / 2, -csz.y)
	draw_texture_rect(_car, Rect2(pos, csz), false)
	# Biscuit sits in the driver's seat; the car's door is drawn back over her legs.
	var seat := pos + Vector2(0.45, 0.47) * csz
	var m := biscuit.get_mood(t)
	var ride := clampf(_rider_y - _body_y, -14.0, 14.0) + Biscuit.hop(m, t) * 0.6
	Biscuit.draw(self, seat + Vector2(0, 52 + ride), 1.25, t, m, Game.is_speaking())
	var door_top := 0.47
	var src := Rect2(0, _car.get_height() * door_top, _car.get_width(), _car.get_height() * (1.0 - door_top))
	draw_texture_rect_region(_car, Rect2(pos + Vector2(0, csz.y * door_top), csz * Vector2(1, 1.0 - door_top)), src)
	draw_set_transform(Vector2.ZERO)


## "Drag to drive!" above the car, with an arrow that swoops to the right.
func _draw_drag_hint() -> void:
	var font := get_theme_default_font()
	var a := clampf((_still_t - 1.2) * 3.0, 0.0, 1.0)
	var c := Vector2(car_x() + 40, road_y() - 250 + sin(t * 4.0) * 6.0)
	var box := Rect2(c - Vector2(150, 34), Vector2(300, 68))
	draw_style_box(Game.style(Color(1, 1, 1, 0.95 * a), 34, 4, Color(Game.GO, a), 6), box)
	draw_string(font, box.position + Vector2(0, 45), "Drag to drive!", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 32, Color(Game.INK, a))
	# The arrow: slides right and fades, again and again.
	var k := fmod(t * 0.9, 1.0)
	var ax := car_x() + 60 + k * 160
	var ay := road_y() - 150
	var col := Color(Game.GO, a * (1.0 - k))
	draw_line(Vector2(ax - 70, ay), Vector2(ax, ay), col, 12, true)
	draw_colored_polygon(PackedVector2Array([Vector2(ax + 26, ay), Vector2(ax - 4, ay - 24), Vector2(ax - 4, ay + 24)]), col)


func _draw_hud() -> void:
	var font := get_theme_default_font()
	# Gas gauge, top left.
	var g := Rect2(20, 18, 260, 64)
	var pulse := 1.0 + (0.05 * absf(sin(t * 6.0)) if fuel < 0.25 else 0.0)
	draw_set_transform(g.get_center() * (1.0 - pulse), 0.0, Vector2(pulse, pulse))
	draw_style_box(Game.style(Color(1, 1, 1, 0.92), 20, 3, Color("8fd3f4"), 4), g)
	draw_string(font, g.position + Vector2(16, 42), "GAS", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Game.INK)
	var bar := Rect2(g.position + Vector2(84, 20), Vector2(156, 26))
	draw_style_box(Game.style(Color("e9ecef"), 13, 0, Color.WHITE, 0), bar)
	var col := Color("e03131") if fuel < 0.25 else (Color("f59f00") if fuel < 0.5 else Game.GO)
	var level := clampf(_fuel_shown, 0.0, 1.06)
	if level > 0.02:
		draw_style_box(Game.style(col, 13, 0, Color.WHITE, 0), Rect2(bar.position, Vector2(bar.size.x * level, bar.size.y)))
	draw_set_transform(Vector2.ZERO)

	# Trip progress, top right: a pump dot per word, filled when spelled.
	if total == 0:
		return
	var w := minf(460.0, size.x - 340)
	var p := Rect2(size.x - w - 20, 18, w, 64)
	draw_style_box(Game.style(Color(1, 1, 1, 0.92), 20, 3, Color("8fd3f4"), 4), p)
	var x0 := p.position.x + 30
	var x1 := p.end.x - 56
	var y := p.position.y + 32
	draw_line(Vector2(x0, y), Vector2(x1, y), Color("ced4da"), 6, true)
	for i in total:
		var dx := x0 + (x1 - x0) * (i + 0.5) / total
		var r := 9.0 * (Game.spring(t - _dot_t[i]) if _dot_t.has(i) and t - _dot_t[i] < 1.0 else 1.0)
		if _dot_t.has(i) and t - _dot_t[i] < 1.0:
			draw_circle(Vector2(dx, y), 9, Color("adb5bd"))
		draw_circle(Vector2(dx, y), r, Game.GO if i < done else Color("adb5bd"))
	var gx := p.end.x - 30
	draw_texture_rect(_goal, Rect2(gx - 22, y - 24, 44, 44), false)

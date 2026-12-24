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
# A touch that landed on a roadside thing: a tap if her finger stays put, a drive if it
# moves. So a thing behind the car never gets in the way of dragging.
const TAP_SLOP := 20.0
var _touched := {}
var _beep_t := -9.0
var _touch_at := Vector2.ZERO
var _finger_x := 0.0
var _nudge := 0.0
var _still_t := 0.0       # seconds parked while she could be driving (for the hint)
var _hint_said_t := -99.0
var _pump_used := false   # the pump on screen has been used (drive away from it)
var autopilot := false    # self-test: drives itself
# Scenery: the scene on screen, and the next one while it drives in. A new scene comes
# every SCENE_EVERY pumps.
const SCENE_EVERY := 3
var scenery: Scenery
var _incoming: Scenery
var _reveal_from := 0.0   # scroll when the new scene started driving in
var _scene_ids: Array = []
var _scene_i := 0
var _pumps_here := 0
# Things by the road she can tap, and what pops out of them.
var _props: Array = []    # {tex, info, x, hit_t}
var _next_prop := 600.0   # scroll at which the next prop appears
var _parts: Array = []    # little flying bits: {kind, p, v, r, spin, life, age, c}
var _weather_due := 0.0
var _said_t := -99.0

# Stops: each pump is one of these (StopView.KINDS), in turn. Friends take turns too.
const FRIENDS := [
	{"file": "fox.png", "line": "stop_friend_fox"}, {"file": "bear.png", "line": "stop_friend_bear"},
	{"file": "frog.png", "line": "stop_friend_frog"}, {"file": "owl.png", "line": "stop_friend_owl"}]
const STOP_ART := {"icecream": "icecream.png", "friend": "friend_house.png", "carwash": "carwash.png",
	"stickers": "stickers.png"}
var stop_kind := "gas"
var _stop_n := 0
var _friend_n := 0
var _stop_tex := {}
# Rewards she carries along: balloons from friends, a shine from the car wash, an ice
# cream cone, and stickers on the car (those are saved).
var _balloons: Array = []    # colours
var _shine_until := -1.0
var _cone_until := -1.0
var _cone_scoops := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scene: String = Game.week.get("scene", "snow")
	_backdrop = _mirrored(_load_art("backdrop_" + scene, "backdrop_snow"))
	_car = load("res://assets/art/car.png")
	_pump_tex = load("res://assets/art/pump.png")
	for k in STOP_ART:
		_stop_tex[k] = load("res://assets/stops/" + STOP_ART[k])
	for f in FRIENDS:
		_stop_tex[f.file] = load("res://assets/stops/" + f.file)
	_goal = _load_art("goal_" + scene, "goal_snow")
	_scene_ids = Scenery.scene_ids()
	if not _scene_ids.is_empty():
		# The week can name its first scene; otherwise start at the top of the list.
		_scene_i = maxi(0, _scene_ids.find(scene))
		scenery = Scenery.make(self, _scene_ids[_scene_i])
		add_child(scenery)


func road_top() -> float:
	return size.y - 76.0


## Drives a new scene in from the right (the next one in the list).
func next_scene() -> void:
	if _scene_ids.size() < 2 or _incoming:
		return
	_scene_i = (_scene_i + 1) % _scene_ids.size()
	_incoming = Scenery.make(self, _scene_ids[_scene_i])
	add_child(_incoming)
	move_child(_incoming, scenery.get_index() + 1)
	_incoming.begin_reveal()
	_reveal_from = scroll
	_pumps_here = 0


func _update_reveal() -> void:
	if _incoming == null:
		return
	# The soft edge moves with the road: she drives into the new scene.
	var e := 1.0 + Scenery.SOFT - (scroll - _reveal_from) / (size.x * 0.9)
	_incoming.set_edge(e)
	if e < -Scenery.SOFT:
		scenery.queue_free()
		scenery = _incoming
		scenery.end_reveal()
		_incoming = null


## The scene new props and weather come from (the incoming one, once it starts).
func _scene_now() -> Dictionary:
	if _incoming:
		return _incoming.scene
	return scenery.scene if scenery else {}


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
	_touched = {}
	_still_t = 0.0
	_hint_said_t = t
	has_pump = false
	_balloons.clear()
	_shine_until = -1.0
	_cone_until = -1.0
	_next_prop = scroll + 500.0
	_pumps_here = 0
	# Each trip, the scenes after the one on screen come in a new order.
	if _scene_ids.size() > 2:
		var cur: String = _scene_ids[_scene_i]
		var rest := _scene_ids.filter(func(x): return x != cur)
		rest.shuffle()
		_scene_ids = [cur] + rest
		_scene_i = 0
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
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		_touched = _prop_at(e.position)
		_touch_at = e.position
		if not _touched.is_empty():
			accept_event()
			return
		if state == "idle":
			_tap_home(e.position)
			accept_event()
			return
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not _touched.is_empty():
		_tap_prop(_touched)
		_touched = {}
		accept_event()
		return
	elif e is InputEventMouseMotion and not _touched.is_empty():
		if e.position.distance_to(_touch_at) < TAP_SLOP:
			return
		# Her finger is moving: she wants to drive.
		_touched = {}
		_dragging = state == "drive"
		_grab_x = _touch_at.x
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
	_update_reveal()
	_update_props(delta)
	_update_parts(delta)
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
				_choose_stop()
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
				_pumps_here += 1
				if _pumps_here >= SCENE_EVERY and not queue.is_empty():
					next_scene()
				if stop_kind == "gas":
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
	_pump.kind = stop_kind
	if stop_kind == "friend":
		_pump.friend = FRIENDS[_friend_n % FRIENDS.size()].file
	elif stop_kind == "stickers":
		_pump.sticker = Sticker.next_new()
	_pump.finished.connect(_on_pump_done.bind(w))
	add_child(_pump)


func _on_pump_done(right: bool, attempt: String, w: Dictionary) -> void:
	_reward(_pump)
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


## Picks the next stop and has Biscuit announce it.
func _choose_stop() -> void:
	stop_kind = StopView.KINDS[_stop_n % StopView.KINDS.size()]
	_stop_n += 1
	if stop_kind == "friend":
		_friend_n += 1
		Game.say(Game.line(FRIENDS[_friend_n % FRIENDS.size()].line))
	else:
		Game.say(Game.line("low_fuel" if stop_kind == "gas" else "stop_" + stop_kind))


## What she takes away from a stop.
func _reward(p: Pump) -> void:
	match stop_kind:
		"icecream":
			_cone_scoops = clampi(p.stop._added.size(), 1, 6)
			_cone_until = t + 40.0
		"friend":
			_balloons.append(Color(["ff6b9a", "74c0fc", "ffd43b", "8ce99a", "b197fc"][_balloons.size() % 5]))
			if _balloons.size() > 3:
				_balloons.pop_front()
		"carwash":
			_shine_until = t + 30.0
		"stickers":
			var have: Array = Game.data.get("stickers", [])
			if not p.sticker in have:
				have.append(p.sticker)
			Game.data["stickers"] = have
	if stop_kind != "gas":
		Game.say(Game.line("done_" + stop_kind))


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
	_balloons.clear()
	_shine_until = -1.0
	_cone_until = -1.0
	speed = 0.0
	state = "idle"
	_props.clear()


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	if scenery == null:
		# No scenes: the old single backdrop picture.
		var s := size.y / _backdrop.get_height()
		var tw := _backdrop.get_width() * s
		var x := -fmod(scroll, tw)
		while x < size.x:
			draw_texture_rect(_backdrop, Rect2(x, 0, tw + 1, size.y), false)
			x += tw
	else:
		_draw_road()
	var ground := road_y() - 46
	_draw_props()

	if has_goal:
		var gs := 2.2
		var gsz := _goal.get_size() * gs
		draw_texture_rect(_goal, Rect2(Vector2(goal_x - gsz.x / 2, ground - gsz.y + 20 * gs), gsz), false)
	if has_pump:
		var psz := _pump_tex.get_size() * PUMP_SCALE
		var pdt := t - _pump_wobble_t
		var sway := sin(pdt * 14.0) * 0.07 * exp(-pdt * 3.0) if pdt > 0.0 else 0.0
		if stop_kind != "gas" and _stop_tex.has(stop_kind):
			var tex: Texture2D = _stop_tex[stop_kind]
			psz = tex.get_size() * 1.75
			draw_set_transform(Vector2(pump_x + 30, ground + 14), sway * 0.6)
			draw_texture_rect(tex, Rect2(Vector2(-psz.x / 2, -psz.y), psz), false)
			draw_set_transform(Vector2.ZERO)
			if stop_kind == "friend":
				var ft: Texture2D = _stop_tex[FRIENDS[_friend_n % FRIENDS.size()].file]
				var fsz := ft.get_size() * 1.3
				var wave := Game.hops(fmod(t, 2.4), 10.0, 10.0, 4.0)
				draw_texture_rect(ft, Rect2(Vector2(pump_x + 30 + psz.x * 0.42, ground + 18 - fsz.y + wave), fsz), false)
		else:
			draw_set_transform(Vector2(pump_x, ground + 8), sway)
			draw_texture_rect(_pump_tex, Rect2(Vector2(-psz.x / 2, -psz.y), psz), false)
			draw_set_transform(Vector2.ZERO)

	_draw_car()
	_draw_parts()
	if state == "drive" and _still_t > 1.2 and not autopilot:
		_draw_drag_hint()
	if state != "idle":
		_draw_hud()
	for c in _confetti:
		draw_rect(Rect2(c.p, Vector2(10, 6)), c.c)


## The road itself: grey with a pale edge and yellow dashes that roll by.
func _draw_road() -> void:
	var top := road_top()
	draw_rect(Rect2(0, top, size.x, size.y - top), Color("6f737a"))
	draw_rect(Rect2(0, top, size.x, 7), Color("a3a8ae"))
	draw_rect(Rect2(0, top + 7, size.x, 3), Color("5d6168"))
	var y := top + 44
	var x := -fposmod(scroll, 120.0)
	while x < size.x:
		draw_rect(Rect2(x, y, 64, 7), Color("f4d35e"))
		x += 120.0


# ------------------------------------------------------------------ props

const PROP_SCALE := 1.45


## On the home screen the scene's characters stand in a row beside the car. They stay put
## when a trip starts, so she drives past them.
func _place_home_props() -> void:
	var info: Array = _scene_now().get("props", [])
	var from := car_x() + _car.get_width() * CAR_SCALE * 0.5 + 20.0
	var n := clampi(int((size.x - from) / 145.0), 0, info.size())
	if _props.is_empty():
		var sid: String = _incoming.id if _incoming else scenery.id if scenery else ""
		for i in n:
			var tex := Scenery.texture(sid, info[i].file)
			if tex:
				_props.append({"tex": tex, "info": info[i], "x": 0.0, "hit_t": -99.0})
	for i in _props.size():
		_props[i].x = from + (size.x - from) * (i + 0.5) / _props.size()


## Home screen: the car beeps and hops; anywhere else, a little burst at her finger.
func _tap_home(pos: Vector2) -> void:
	var csz := _car.get_size() * CAR_SCALE
	var car := Rect2(Vector2(car_x() - csz.x / 2, road_y() - csz.y - 40), csz + Vector2(0, 40))
	if not car.has_point(pos):
		_burst(_scene_now().get("weather", "stars"), pos)
		return
	if t - _beep_t < 0.4:
		return
	_beep_t = t
	_jolt(-260.0, -0.8)
	_burst("notes", Vector2(car.get_center().x, car.position.y + 30))
	biscuit.set_for("cheer", t, 1.6)
	if not Game.is_speaking() and t - _said_t > 1.5:
		Game.say(Game.line("tap_car"))
		_said_t = t


func _update_props(delta: float) -> void:
	if state == "idle":
		_place_home_props()
		return
	for p in _props:
		p.x -= speed * delta
	_props = _props.filter(func(p): return p.x > -200)
	var info: Array = _scene_now().get("props", [])
	if info.is_empty() or scroll < _next_prop or state != "drive":
		return
	# Not on top of a pump or the goal.
	if (has_pump and pump_x > size.x - 260) or (has_goal and goal_x > size.x - 300):
		_next_prop = scroll + 120.0
		return
	var pick: Dictionary = info[randi() % info.size()]
	# Try not to repeat the last one.
	if info.size() > 1 and not _props.is_empty() and _props[-1].info == pick:
		pick = info[(info.find(pick) + 1) % info.size()]
	var sid: String = _incoming.id if _incoming else scenery.id
	var tex := Scenery.texture(sid, pick.file)
	if tex:
		_props.append({"tex": tex, "info": pick, "x": size.x + 90.0, "hit_t": -99.0})
	_next_prop = scroll + randf_range(520.0, 900.0)


func _prop_rect(p: Dictionary) -> Rect2:
	var sc := PROP_SCALE * float(p.info.get("scale", 1.0))
	var sz: Vector2 = p.tex.get_size() * sc
	return Rect2(Vector2(p.x - sz.x / 2, road_top() + 10 - sz.y), sz)


## The roadside thing under her finger, or {} if there is none.
func _prop_at(pos: Vector2) -> Dictionary:
	for i in range(_props.size() - 1, -1, -1):
		if _prop_rect(_props[i]).grow(24).has_point(pos):
			return _props[i]
	return {}


func _tap_prop(p: Dictionary) -> void:
	if t - p.hit_t < 0.4:
		return
	p.hit_t = t
	var r := _prop_rect(p)
	_burst(p.info.get("burst", "stars"), r.get_center() - Vector2(0, r.size.y * 0.15))
	biscuit.set_for("happy", t, 1.6)
	var line: String = p.info.get("say", "")
	if line != "" and not Game.is_speaking() and t - _said_t > 4.0:
		Game.say(line)
		_said_t = t


func _draw_props() -> void:
	for p in _props:
		var r := _prop_rect(p)
		var foot := Vector2(p.x, r.end.y)
		var dt: float = t - p.hit_t
		# Alive: a gentle sway while waiting.
		var rot := sin(t * 2.2 + p.x * 0.01) * 0.03
		var sc := Vector2.ONE
		var off := Vector2.ZERO
		var alpha := 1.0
		if dt < 3.0:
			match p.info.get("action", "hop"):
				"hop":
					off.y = Game.hops(dt, 70.0, 8.0, 2.2)
					var st := sin(dt * 16.0) * 0.16 * exp(-dt * 2.5)
					sc = Vector2(1.0 - st * 0.6, 1.0 + st)
				"spin":
					var k := clampf(dt / 0.8, 0.0, 1.0)
					rot += TAU * (1.0 - pow(1.0 - k, 3.0))
					off.y = -sin(k * PI) * 50.0
					sc = Vector2.ONE * (1.0 + 0.25 * sin(k * PI))
				"wiggle":
					rot += sin(dt * 24.0) * 0.32 * exp(-dt * 2.6)
				"grow":
					sc = Vector2.ONE * (1.0 + 0.5 * sin(dt * 12.0) * exp(-dt * 3.2))
				"fly":
					if dt < 1.5:
						off = Vector2(dt * 90.0, -dt * dt * 260.0)
						alpha = 1.0 - dt / 1.5
					elif dt < 2.4:
						sc = Vector2.ONE * Game.spring(dt - 1.5)
		var pivot := foot
		if p.info.get("action", "") == "spin":
			pivot = r.get_center()
		draw_set_transform(pivot + off, rot, sc)
		draw_texture_rect(p.tex, Rect2(r.position - pivot, r.size), false, Color(1, 1, 1, alpha))
		draw_set_transform(Vector2.ZERO)


# ------------------------------------------------------------------ little flying bits

func _burst(kind: String, at: Vector2) -> void:
	for i in 16:
		var a := randf_range(-PI * 0.95, -PI * 0.05)
		var v := Vector2(cos(a), sin(a)) * randf_range(140.0, 360.0)
		_parts.append(_part(kind, at, v, randf_range(1.0, 1.7)))


func _part(kind: String, p: Vector2, v: Vector2, life: float) -> Dictionary:
	var cols := {"hearts": ["ff6b9a", "ff8fab", "e64980"], "stars": ["ffd43b", "fcc419", "ffe066"],
		"snow": ["ffffff", "f1f8ff"], "notes": ["7950f2", "339af0", "f06595"],
		"bubbles": ["a5d8ff", "d0ebff"], "leaves": ["f08c00", "e8590c", "74b816", "fab005"],
		"sparkles": ["fff3bf", "ffffff", "ffd8a8"], "letters": ["ffffff"], "petals": ["ffc9de", "fcc2d7", "ffffff"]}
	var c: Array = cols.get(kind, cols.stars)
	return {"kind": kind, "p": p, "v": v, "r": randf() * TAU, "spin": randf_range(-4.0, 4.0),
		"life": life, "age": 0.0, "c": Color(c[randi() % c.size()]), "size": randf_range(0.8, 1.3)}


func _update_parts(delta: float) -> void:
	for q in _parts:
		q.age += delta
		var g := 420.0
		match q.kind:
			"snow", "petals", "leaves":
				g = 60.0
				q.v.x += sin(q.age * 3.0 + q.r) * 30.0 * delta
				q.v *= 1.0 - 1.5 * delta
			"bubbles", "notes", "sparkles":
				g = -80.0
				q.v *= 1.0 - 1.8 * delta
		q.v.y += g * delta
		q.p += q.v * delta
		q.r += q.spin * delta
		# Weather drifts with the scenery as she drives.
		if q.get("weather", false):
			q.p.x -= speed * 0.6 * delta
	_parts = _parts.filter(func(q): return q.age < q.life and q.p.y < size.y + 40)
	# Weather: a few bits drifting down (or up) across the scene.
	var w: String = _scene_now().get("weather", "")
	if w != "" and t >= _weather_due:
		var up := w in ["bubbles", "sparkles"]
		var p := Vector2(randf_range(0, size.x + 200), size.y - 60 if up else -20.0)
		var q := _part(w, p, Vector2(randf_range(-30, 10), -50.0 if up else 50.0), 9.0)
		q["weather"] = true
		q.size *= 0.8
		_parts.append(q)
		_weather_due = t + 0.22


func _draw_parts() -> void:
	for q in _parts:
		var a := clampf((q.life - q.age) / 0.4, 0.0, 1.0)
		var c: Color = q.c
		c.a *= a
		var s: float = 9.0 * q.size
		draw_set_transform(q.p, q.r)
		match q.kind:
			"hearts":
				draw_circle(Vector2(-s * 0.5, 0), s * 0.55, c)
				draw_circle(Vector2(s * 0.5, 0), s * 0.55, c)
				draw_colored_polygon(PackedVector2Array([Vector2(-s * 1.02, s * 0.15), Vector2(s * 1.02, s * 0.15), Vector2(0, s * 1.3)]), c)
			"stars", "sparkles":
				var pts := PackedVector2Array()
				for i in 10:
					var rr := s * (1.1 if i % 2 == 0 else 0.45)
					var ang := i * PI / 5.0 - PI / 2.0
					pts.append(Vector2(cos(ang), sin(ang)) * rr)
				draw_colored_polygon(pts, c)
			"snow":
				draw_circle(Vector2.ZERO, s * 0.5, c)
			"bubbles":
				draw_arc(Vector2.ZERO, s * 0.8, 0, TAU, 20, c, 2.5, true)
				draw_circle(Vector2(-s * 0.3, -s * 0.3), s * 0.18, Color(1, 1, 1, c.a))
			"notes":
				draw_circle(Vector2(0, s * 0.6), s * 0.45, c)
				draw_line(Vector2(s * 0.4, s * 0.6), Vector2(s * 0.4, -s * 0.9), c, 3.0)
				draw_line(Vector2(s * 0.4, -s * 0.9), Vector2(s * 1.0, -s * 0.5), c, 3.0)
			"leaves", "petals":
				draw_colored_polygon(PackedVector2Array([Vector2(-s, 0), Vector2(0, -s * 0.5), Vector2(s, 0), Vector2(0, s * 0.5)]), c)
			"letters":
				var r := Rect2(-s, -s * 0.65, s * 2, s * 1.3)
				draw_rect(r, c)
				draw_rect(r, Color(0.6, 0.6, 0.65, c.a), false, 1.5)
				draw_polyline(PackedVector2Array([r.position, Vector2(0, 0), Vector2(r.end.x, r.position.y)]), Color(0.6, 0.6, 0.65, c.a), 1.5)
			_:
				draw_circle(Vector2.ZERO, s * 0.5, c)
		draw_set_transform(Vector2.ZERO)


func _draw_car() -> void:
	var csz := _car.get_size() * CAR_SCALE
	# A soft shadow that shrinks when the car hops.
	var lift := clampf(-_body_y / 30.0, 0.0, 1.0)
	var cx := car_x() + _nudge
	_draw_balloons(Vector2(cx, road_y() + 4 + _body_y) + Vector2(-csz.x * 0.36, -csz.y * 0.62))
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
	if t < _cone_until:
		_draw_cone(seat + Vector2(40, -18 + ride))
	var door_top := 0.47
	var src := Rect2(0, _car.get_height() * door_top, _car.get_width(), _car.get_height() * (1.0 - door_top))
	draw_texture_rect_region(_car, Rect2(pos + Vector2(0, csz.y * door_top), csz * Vector2(1, 1.0 - door_top)), src)
	# Her stickers on the side of the car.
	var have: Array = Game.data.get("stickers", [])
	for i in have.size():
		var sp := pos + csz * Vector2(0.3 + (i % 5) * 0.1, 0.62 + (i / 5) * 0.12)
		Sticker.draw(self, have[i], sp, 9.0)
	# Fresh from the car wash: twinkles all over.
	if t < _shine_until:
		for i in 7:
			var tw := absf(sin(t * 3.0 + i * 1.7))
			var sp := pos + csz * Vector2(fposmod(i * 0.37, 0.9) + 0.05, 0.35 + fposmod(i * 0.23, 0.45))
			Sticker.draw(self, "star", sp, 3.0 + tw * 7.0, tw)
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


## Balloons from friends, tied to the back of the car, bobbing in the wind.
func _draw_balloons(tie: Vector2) -> void:
	for i in _balloons.size():
		var top := tie + Vector2(-30 - i * 26 - speed * 0.06, -110 - i * 18) + Vector2(sin(t * 2.0 + i) * 6.0, cos(t * 1.6 + i) * 4.0)
		draw_line(tie, top + Vector2(0, 26), Color("868e96"), 2.0)
		draw_set_transform(top, sin(t * 2.0 + i) * 0.1, Vector2(1.0, 1.15))
		draw_circle(Vector2.ZERO, 24, _balloons[i])
		draw_circle(Vector2(-8, -9), 6, Color(1, 1, 1, 0.55))
		draw_set_transform(Vector2.ZERO)
		draw_colored_polygon(PackedVector2Array([top + Vector2(-5, 30), top + Vector2(5, 30), top + Vector2(0, 24)]), _balloons[i])


## The ice cream cone she got, held up beside Biscuit.
func _draw_cone(at: Vector2) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(-11, 0), at + Vector2(11, 0), at + Vector2(0, 28)]), Color("e8a95a"))
	for i in _cone_scoops:
		var c := Color(StopView.SCOOPS[i % StopView.SCOOPS.size()])
		draw_circle(at + Vector2(sin(t * 3.0 + i) * i * 0.5, -6 - i * 11), 12, c)

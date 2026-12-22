class_name StopView
extends Control
## The little game beside the spelling at a stop: every letter she places builds it.
##   gas       - the pump's tank fills a bit with each letter
##   icecream  - each letter is a scoop on her cone (the letter is on the scoop)
##   friend    - each letter flies to her friend as a letter in the mail; at the end the
##               friend gives her a balloon
##   carwash   - each letter scrubs a mud spot off the car; at the end it sparkles
##   stickers  - each letter makes the sticker bigger; at the end it goes on the car
## add(ch) for a letter, remove() for Back/Undo, finish() when the word is done.

const KINDS := ["gas", "icecream", "friend", "carwash", "stickers"]
const TITLES := {"gas": "Gas Station", "icecream": "Ice Cream", "friend": "Friend's House",
	"carwash": "Car Wash", "stickers": "Sticker Shop"}
const COLORS := {"gas": "8fd3f4", "icecream": "ff9ec7", "friend": "ffc078", "carwash": "74c0fc",
	"stickers": "b197fc"}
const SCOOPS := ["ff8fab", "ffe066", "a9e34b", "d0bfff", "ffc078", "8ce99a", "fcc2d7", "99e9f2"]

var kind := "gas"
var target := 5          # letters in the word
var friend := ""         # friend sprite file (friend stops)
var sticker := "star"    # the sticker being made (sticker stops)
var t := 0.0
var _added: Array = []   # [{ch, at}]
var _done_t := -1.0
var _bubbles: Array = []
var _friend_tex: Texture2D
var _pump_tex: Texture2D
var _car_tex: Texture2D


static func make(stop_kind: String, letters: int, friend_file := "", sticker_kind := "star") -> StopView:
	var v := StopView.new()
	v.kind = stop_kind
	v.target = maxi(1, letters)
	v.friend = friend_file
	v.sticker = sticker_kind
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


func _ready() -> void:
	_pump_tex = load("res://assets/art/pump.png")
	_car_tex = load("res://assets/art/car.png")
	if friend != "" and ResourceLoader.exists("res://assets/stops/" + friend):
		_friend_tex = load("res://assets/stops/" + friend)


func add(ch: String) -> void:
	_added.append({"ch": ch, "at": t})


func remove() -> void:
	if not _added.is_empty():
		_added.pop_back()


func reset() -> void:
	_added.clear()
	_done_t = -1.0


func finish() -> void:
	_done_t = t


func done_for() -> float:
	return t - _done_t if _done_t >= 0.0 else -1.0


func _process(d: float) -> void:
	t += d
	if kind == "carwash" and randf() < d * 6.0:
		_bubbles.append({"p": Vector2(randf_range(10, size.x - 10), size.y * 0.62), "v": Vector2(randf_range(-15, 15), randf_range(-60, -30)), "age": 0.0, "r": randf_range(4, 10)})
	for b in _bubbles:
		b.age += d
		b.p += b.v * d
	_bubbles = _bubbles.filter(func(b): return b.age < 2.2)
	queue_redraw()


func _progress() -> float:
	return clampf(float(_added.size()) / target, 0.0, 1.0)


func _draw() -> void:
	var font := get_theme_default_font()
	var col := Color(COLORS.get(kind, "8fd3f4"))
	draw_string(font, Vector2(0, 34), TITLES.get(kind, ""), HORIZONTAL_ALIGNMENT_CENTER, size.x, 30, col.darkened(0.35))
	var done := done_for()
	match kind:
		"gas":
			_draw_gas(done)
		"icecream":
			_draw_icecream(done)
		"friend":
			_draw_friend(done)
		"carwash":
			_draw_carwash(done)
		"stickers":
			_draw_sticker(done)
	if done >= 0.0 and done < 2.5:
		# Sparkles fly out at the end.
		for i in 10:
			var a := i * TAU / 10.0 + done
			var p := size / 2.0 + Vector2(cos(a), sin(a)) * (40.0 + done * 120.0)
			Sticker.draw(self, "star", p, 7.0 * (1.0 - done / 2.5), 1.0 - done / 2.5)


func _draw_gas(done: float) -> void:
	var s := 1.4
	var psz := _pump_tex.get_size() * s
	var pos := Vector2((size.x - psz.x) / 2.0, 60)
	var hop := Game.hops(done, 14.0) if done >= 0.0 else 0.0
	draw_texture_rect(_pump_tex, Rect2(pos + Vector2(0, hop), psz), false)
	# The tank: a rounded gauge that fills a step with each letter.
	var g := Rect2(18, pos.y + psz.y + 30, size.x - 36, 34)
	draw_style_box(Game.style(Color("e9ecef"), 17, 3, Color.WHITE, 0), g)
	var fill := _progress()
	var last := _added.size() - 1
	if last >= 0:
		fill = lerpf(float(last) / target, float(last + 1) / target, clampf((t - _added[last].at) * 4.0, 0.0, 1.0))
	if fill > 0.01:
		draw_style_box(Game.style(Game.GO, 17, 0, Color.WHITE, 0), Rect2(g.position, Vector2(g.size.x * fill, g.size.y)))


func _draw_icecream(done: float) -> void:
	var base := Vector2(size.x / 2.0, size.y - 40)
	# The cone: a waffle triangle.
	var cone := PackedVector2Array([base + Vector2(-34, -70), base + Vector2(34, -70), base])
	draw_colored_polygon(cone, Color("e8a95a"))
	for i in 4:
		draw_line(base + Vector2(-34 + i * 17, -70), base + Vector2(-8 + i * 9, -14), Color("c98a3e"), 2.0)
		draw_line(base + Vector2(34 - i * 17, -70), base + Vector2(8 - i * 9, -14), Color("c98a3e"), 2.0)
	var step := minf(44.0, (size.y - 170.0) / float(target))
	var font := get_theme_default_font()
	for i in _added.size():
		var a: Dictionary = _added[i]
		var dt: float = t - a.at
		# Each scoop drops onto the stack and squishes.
		var drop := (1.0 - clampf(dt * 3.5, 0.0, 1.0))
		var sway := sin(t * 2.0 + i * 0.7) * i * 0.6
		var c := base + Vector2(sway, -82 - i * step - drop * drop * 220.0)
		var sq := 1.0 + sin(clampf(dt * 3.5 - 1.0, 0.0, 1.0) * PI) * 0.18
		draw_set_transform(c, 0.0, Vector2(sq, 1.0 / sq))
		var colr := Color(SCOOPS[i % SCOOPS.size()])
		draw_circle(Vector2(0, 3), 25, colr.darkened(0.12))
		draw_circle(Vector2.ZERO, 24, colr)
		draw_circle(Vector2(-12, -10), 5, Color(1, 1, 1, 0.55))
		draw_string(font, Vector2(-24, 10), a.ch, HORIZONTAL_ALIGNMENT_CENTER, 48, 30, Game.INK)
		draw_set_transform(Vector2.ZERO)
	if done >= 0.0:
		var top := base + Vector2(0, -82 - (_added.size() - 1) * step - 22)
		var k := Game.spring(done * 1.4)
		draw_circle(top + Vector2(0, -10), 11 * k, Color("e03131"))
		draw_line(top + Vector2(0, -20), top + Vector2(8, -34), Color("2f9e44"), 3.0)


func _draw_friend(done: float) -> void:
	var fs := 1.7
	var fsz := Vector2(96, 96) * fs
	var last_dt: float = t - _added[-1].at if not _added.is_empty() else 9.0
	var hop := Game.hops(last_dt, 18.0, 10.0, 4.0) + (Game.hops(done, 30.0, 8.0, 1.5) if done >= 0.0 else 0.0)
	var fpos := Vector2((size.x - fsz.x) / 2.0, size.y - fsz.y - 10 + hop)
	if _friend_tex:
		draw_texture_rect(_friend_tex, Rect2(fpos, fsz), false)
	# Letters in the mail: each flies in from the top and lands in a pile.
	var font := get_theme_default_font()
	for i in _added.size():
		var a: Dictionary = _added[i]
		var k := clampf((t - a.at) * 2.2, 0.0, 1.0)
		var land := Vector2(34 + (i % 4) * 48, size.y - fsz.y - 30 - int(i / 4) * 36)
		var from := Vector2(size.x / 2.0, 40)
		var p := from.lerp(land, k) + Vector2(0, -sin(k * PI) * 60.0)
		var r := Rect2(p - Vector2(21, 15), Vector2(42, 30))
		draw_rect(r, Color.WHITE)
		draw_rect(r, Color("adb5bd"), false, 1.5)
		draw_polyline(PackedVector2Array([r.position, r.get_center(), Vector2(r.end.x, r.position.y)]), Color("adb5bd"), 1.5)
		draw_string(font, r.position + Vector2(0, 25), a.ch, HORIZONTAL_ALIGNMENT_CENTER, 42, 22, Color("e64980"))
	if done >= 0.0:
		# The friend's gift: a balloon.
		var k := Game.spring(done * 1.2)
		var bp := fpos + Vector2(fsz.x * 0.75, -60.0 * k - 10) + Vector2(sin(t * 2.0) * 6.0, 0)
		draw_line(bp + Vector2(0, 30), fpos + Vector2(fsz.x * 0.7, fsz.y * 0.45), Color("868e96"), 2.0)
		draw_circle(bp, 30 * k, Color("ff6b9a"))
		draw_circle(bp + Vector2(-10, -10), 7 * k, Color(1, 1, 1, 0.6))


func _draw_carwash(done: float) -> void:
	var s := (size.x + 20.0) / _car_tex.get_width()
	var csz := _car_tex.get_size() * s
	var pos := Vector2((size.x - csz.x) / 2.0, size.y * 0.62 - csz.y)
	draw_texture_rect(_car_tex, Rect2(pos, csz), false)
	# Mud spots, one per letter; each letter scrubs one off (it pops into bubbles).
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in target:
		var sp := pos + Vector2(rng.randf_range(0.12, 0.88) * csz.x, rng.randf_range(0.45, 0.85) * csz.y)
		var r := rng.randf_range(9.0, 14.0)
		if i < _added.size():
			var dt: float = t - _added[i].at
			if dt < 0.6:
				draw_arc(sp, r + dt * 30.0, 0, TAU, 16, Color(0.7, 0.85, 1.0, 1.0 - dt / 0.6), 2.5)
			continue
		draw_circle(sp, r, Color("8d6e4f"))
		draw_circle(sp + Vector2(r * 0.6, r * 0.3), r * 0.55, Color("8d6e4f"))
	for b in _bubbles:
		draw_arc(b.p, b.r, 0, TAU, 14, Color(0.75, 0.9, 1.0, 1.0 - b.age / 2.2), 2.0)
	if done >= 0.0:
		for i in 6:
			var p := pos + Vector2(fposmod(i * 37.0 + done * 40.0, csz.x), csz.y * (0.2 + 0.12 * (i % 3)))
			Sticker.draw(self, "star", p, 6.0 + 3.0 * absf(sin(t * 5.0 + i)), 1.0)


func _draw_sticker(done: float) -> void:
	var c := Vector2(size.x / 2.0, size.y * 0.45)
	var full := 62.0
	# A dashed outline shows where the sticker goes.
	for i in 24:
		var a0 := i * TAU / 24.0
		draw_arc(c, full + 10, a0, a0 + TAU / 48.0, 4, Color("c5b8f0"), 3.0)
	var p := _progress()
	var last := _added.size() - 1
	var r := 0.0
	if last >= 0:
		var grow := Game.spring((t - _added[last].at) * 1.3)
		r = full * lerpf(float(last) / target, float(last + 1) / target, clampf(grow, 0.0, 1.25))
	if done >= 0.0:
		r = full * (1.0 + 0.15 * sin(done * 10.0) * exp(-done * 3.0))
	if r > 2.0:
		Sticker.draw(self, sticker, c, r * 0.8)
	var font := get_theme_default_font()
	draw_string(font, Vector2(0, c.y + full + 50), Sticker.NAMES.get(sticker, sticker), HORIZONTAL_ALIGNMENT_CENTER, size.x, 22, Color("7048e8") if p > 0 else Color("adb5bd"))

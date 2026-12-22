class_name Pump
extends Control
## The gas pump: one spelling word. Steps:
##   pick  - first time, when there's more than one helper: choose a favourite (by picture)
##   learn - see the word with the letters she missed highlighted, hear it and its helper
##   spell - build it from letter tiles
##   type  - (tests) type it on an A-Z keyboard, with no hints
##   oops  - (after a wrong spelling) look at it together, then build it again
## Modes: "learn" (tiles only accept the right next letter, so she never builds a wrong
## spelling), "recall" (from memory, checked at the end), "test" (practice test) and
## "warmup" (the first test of a new week, which finds the letters she misses).
##
## A helper is aimed at the spot she missed. Kinds:
##   catchphrase - "Surprise! There's an R there!"
##   silly       - say it the way it's spelled, in its own letters: "sur-PRISE"
##   hidden      - a real word hiding in the spelling: "gingerb-READ"

signal finished(right: bool, attempt: String)

const KEY_ROWS := ["abcdefghi", "jklmnopqr", "stuvwxyz"]

var w: Dictionary
var mode := "learn"
var phase := ""
var t := 0.0
var errorless := true
var missed := false
var biscuit := Biscuit.Mood.new()

var content: VBoxContainer
var slots: SlotsView
var tiles: Array = []   # Buttons
var placed: Array = []  # tile buttons in slot order
var word_view: WordView
var helper_view: WordView
var typed := ""
var typed_view: WordView
var _selected := -1
var _cards: Array = []
var _wrong_taps := 0
var kind := "gas"          # which stop this is (see StopView)
var friend := ""           # friend stops: the friend's picture
var sticker := "star"      # sticker stops: the sticker she's making
var stop: StopView


static func make(word: Dictionary, how: String) -> Pump:
	var p := Pump.new()
	p.w = word
	p.mode = how
	p.errorless = how == "learn"
	return p


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	content = VBoxContainer.new()
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 18)
	add_child(content)
	stop = StopView.make(kind, _target().length(), friend, sticker)
	add_child(stop)
	resized.connect(_layout)
	_layout()
	pivot_offset = size / 2.0
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2.ONE, 0.6).from(Vector2(0.82, 0.82)) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "modulate:a", 1.0, 0.15).from(0.0)
	var st := Game.word_state(w)
	if mode in ["test", "warmup"]:
		_type()
	elif st.pick < 0 and Game.helpers(w).size() > 1:
		_pick()
	elif mode == "learn":
		_learn()
	else:
		_spell()


func _panel_rect() -> Rect2:
	return Rect2(Vector2(24, 24), size - Vector2(48, 48))


func _layout() -> void:
	var r := _panel_rect()
	content.position = r.position + Vector2(230, 20)
	content.size = r.size - Vector2(250, 40)
	if stop:
		stop.position = r.position + Vector2(16, 16)
		stop.size = Vector2(210, r.size.y - 250)


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.15, 0.25, 0.35))
	var r := _panel_rect()
	draw_style_box(Game.style(Game.PAGE, 36, 6, Color(StopView.COLORS.get(kind, "8fd3f4")), 10), r)
	var m := biscuit.get_mood(t)
	Biscuit.draw(self, Vector2(r.position.x + 120, r.end.y - 20 + Biscuit.hop(m, t)), 1.6, t, m, Game.is_speaking())


func _clear() -> void:
	for c in content.get_children():
		c.queue_free()
	_cards.clear()
	word_view = null
	helper_view = null


## Pops each piece of a new screen in, one after another. Containers in `skip` stay put
## (their own children pop instead).
func _pop_children(skip: Array = []) -> void:
	var i := 0
	for c in content.get_children():
		if c in skip or c.is_queued_for_deletion():
			continue
		Game.pop_in(c, i * 0.07)
		i += 1


func _label(text: String, fs: int, col := Game.INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _row(sep := 20) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", sep)
	return h


func _button(text: String, col: Color, fs: int, width: float, height: float, call: Callable) -> Button:
	var b := Game.button(text, col, fs)
	b.custom_minimum_size = Vector2(width, height)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(call)
	return b


func _picture(i: int, side: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = Game.picture(w, i)
	tr.custom_minimum_size = Vector2(side, side)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return tr


## The word's letters with no spaces ("candy canes" -> "candycanes"): what the tiles spell.
func _target() -> String:
	return w.word.replace(" ", "")


## Letters in tile order, with the word's spaces put back.
func _with_spaces(letters: String) -> String:
	var out := ""
	var k := 0
	for ch in w.word:
		if ch == " ":
			out += " "
		elif k < letters.length():
			out += letters[k]
			k += 1
	return out


## Her chosen helper (or the only one), or {} when the word has none.
func _helper_index() -> int:
	var hs := Game.helpers(w)
	if hs.is_empty():
		return -1
	return clampi(Game.word_state(w).pick, 0, hs.size() - 1)


func _helper() -> Dictionary:
	var i := _helper_index()
	return {} if i < 0 else Game.helpers(w)[i]


## How a helper is shown: a catchphrase as words, a silly saying or hidden word in the
## word's own letters with the loud chunk highlighted.
func _helper_control(h: Dictionary, width: float, fs: int) -> Control:
	var m := Game.helper_marked(w.word, h.show) if h.get("kind", "") != "catchphrase" else ""
	if m == "":
		var l := _label(h.show, int(fs * 0.62), Game.TRICKY)
		l.custom_minimum_size = Vector2(width, 0)
		return l
	var v := WordView.make(m, _fit_size(m, width, fs))
	v.custom_minimum_size = Vector2(width, fs * 1.3)
	helper_view = v
	return v


func _word_view(width: float, fs: int) -> WordView:
	var v := WordView.make(Game.word_marked(w), _fit_size(w.word, width, fs))
	v.custom_minimum_size = Vector2(width, fs * 1.4)
	word_view = v
	return v


func _say_word() -> void:
	Game.say([w.word, w.sentence])


func _say_helper() -> void:
	var h := _helper()
	if h.is_empty():
		_say_word()
		return
	Game.say(h.say)
	_wobble()


func _wobble() -> void:
	if word_view:
		word_view.wobble(4.0)
	if helper_view:
		helper_view.wobble(4.0)


## A font size that fits `text` in `width` px (for long words like gingerbread).
func _fit_size(text: String, width: float, fs: int) -> int:
	var font := get_theme_default_font()
	var plain := text.replace("[", "").replace("]", "")
	while fs > 30:
		var wd := font.get_string_size(plain, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + plain.length() * fs * 0.16
		if wd <= width:
			break
		fs -= 4
	return fs


# ------------------------------------------------------------------ pick

func _pick() -> void:
	phase = "pick"
	_clear()
	content.add_child(_label("Pick your helper!", 40))
	var row := _row(22)
	content.add_child(row)
	var hs := Game.helpers(w)
	for i in hs.size():
		var card := Card.new()
		card.tex = Game.picture(w, i)
		card.custom_minimum_size = Vector2(240, 320)
		card.pressed.connect(_on_card.bind(i))
		var label := _helper_control(hs[i], 220, 34)
		label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		label.offset_top = -78
		label.offset_bottom = -8
		label.offset_left = 10
		label.offset_right = -10
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(label)
		row.add_child(card)
		_cards.append(card)
	helper_view = null
	var buttons := _row()
	content.add_child(buttons)
	buttons.add_child(_button("Hear the word", Game.BUTTON, 30, 240, 70, func(): Game.say(w.word)))
	var ok := _button("This one!", Game.GO, 30, 220, 70, _on_picked)
	ok.disabled = true
	ok.name = "ok"
	buttons.add_child(ok)
	Game.say([w.word, Game.line("pick")])
	biscuit.set_for("think", t, 2.5)
	_pop_children([row])
	for i in _cards.size():
		Game.pop_in(_cards[i], 0.1 + i * 0.1)


func _on_card(i: int) -> void:
	_selected = i
	for k in _cards.size():
		_cards[k].selected = k == i
	Game.say(Game.helpers(w)[i].say)
	content.find_child("ok", true, false).disabled = false


func _on_picked() -> void:
	Game.word_state(w).pick = _selected
	Game.save()
	biscuit.set_for("happy", t)
	Game.say(Game.line("picked"))
	await get_tree().create_timer(0.9).timeout
	_learn()


# ------------------------------------------------------------------ learn

func _learn() -> void:
	phase = "learn"
	_clear()
	var h := _helper()
	var top := _row(28)
	content.add_child(top)
	if not h.is_empty() and Game.picture(w, _helper_index()):
		top.add_child(_picture(_helper_index(), 280))
	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 12)
	right.custom_minimum_size = Vector2(440, 280)
	top.add_child(right)
	right.add_child(_word_view(440, 84))
	if not h.is_empty():
		right.add_child(_helper_control(h, 440, 48))
	var buttons := _row()
	content.add_child(buttons)
	buttons.add_child(_button("Hear it", Game.BUTTON, 32, 190, 76, _say_word))
	if not h.is_empty():
		buttons.add_child(_button("Helper!", Color("f08c3a"), 32, 190, 76, _say_helper))
	buttons.add_child(_button("Ready!", Game.GO, 32, 190, 76, _spell))
	var say := [w.word, w.sentence]
	if not h.is_empty():
		say.append(h.say)
	Game.say(say)
	_wobble()
	if word_view:
		word_view.wobble(7.0)
	_pop_children()


# ------------------------------------------------------------------ spell (tiles)

func _spell() -> void:
	phase = "spell"
	_clear()
	stop.reset()
	placed.clear()
	tiles.clear()
	var top := _row(18)
	content.add_child(top)
	var h := _helper()
	if not h.is_empty() and Game.picture(w, _helper_index()):
		top.add_child(_picture(_helper_index(), 150))
	top.add_child(_button("Hear it", Game.BUTTON, 28, 160, 66, _say_word))
	if not h.is_empty():
		top.add_child(_button("Helper!", Color("f08c3a"), 28, 160, 66, func(): Game.say(h.say)))

	slots = SlotsView.new()
	slots.word = w.word
	slots.mask = Game.tricky_mask(Game.word_marked(w)) if errorless else []
	slots.custom_minimum_size = Vector2(0, 110)
	slots.tapped.connect(_undo)
	content.add_child(slots)

	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", 12)
	flow.add_theme_constant_override("v_separation", 12)
	content.add_child(flow)
	var letters: Array = []
	for ch in _target():
		letters.append(ch)
	for d in w.get("decoys", []):
		letters.append(d)
	letters.shuffle()
	for ch in letters:
		var b := _tile(ch, 78)
		b.pressed.connect(_on_tile.bind(b))
		flow.add_child(b)
		tiles.append(b)

	if not errorless:
		var r := _row()
		r.add_child(_button("Undo", Color("9aa5b1"), 26, 150, 60, _undo))
		content.add_child(r)
	Game.say([w.word, Game.line("ready" if errorless else "recall")])
	_pop_children([flow])
	for k in tiles.size():
		Game.pop_in(tiles[k], 0.2 + k * 0.035)


func _tile(ch: String, side: float) -> Button:
	var b := Button.new()
	b.text = ch
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(side, side * 1.12)
	b.add_theme_font_size_override("font_size", int(side * 0.68))
	for s in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(s, Game.INK)
	b.add_theme_stylebox_override("normal", Game.style(Color.WHITE, 18, 3, Color("c9b79c"), 4))
	b.add_theme_stylebox_override("hover", Game.style(Color("fffdf6"), 18, 3, Color("c9b79c"), 4))
	b.add_theme_stylebox_override("pressed", Game.style(Color("f3ead8"), 18, 3, Color("c9b79c"), 1))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.set_meta("letter", ch)
	Game.springify(b)
	return b


func _on_tile(b: Button) -> void:
	if phase != "spell" or placed.size() >= _target().length():
		return
	var ch: String = b.get_meta("letter")
	if errorless and ch != _target()[placed.size()]:
		_wrong_taps += 1
		Game.jiggle(b)
		biscuit.set_for("encourage", t, 1.2)
		# Every other wrong tap, a hint: her helper again.
		if _wrong_taps % 2 == 1:
			var h := _helper()
			Game.say([Game.line("not_that"), h.say if not h.is_empty() else w.word])
		return
	placed.append(b)
	b.self_modulate.a = 0.0  # (not modulate: a pop-in may still be tweening that)
	b.disabled = true
	slots.letters = placed.map(func(x): return x.get_meta("letter"))
	stop.add(ch)
	if placed.size() == _target().length():
		_check(_with_spaces("".join(slots.letters)))


func _undo() -> void:
	if errorless or placed.is_empty() or phase != "spell":
		return
	var b: Button = placed.pop_back()
	b.self_modulate.a = 1.0
	b.disabled = false
	slots.letters = placed.map(func(x): return x.get_meta("letter"))
	stop.remove()


# ------------------------------------------------------------------ type (tests)

func _type() -> void:
	phase = "type"
	_clear()
	stop.reset()
	typed = ""
	var top := _row(18)
	content.add_child(top)
	var ask := _label("Listen, then spell it.", 32)
	ask.autowrap_mode = TextServer.AUTOWRAP_OFF
	top.add_child(ask)
	top.add_child(_button("Hear it again", Game.BUTTON, 26, 210, 60, func(): Game.say([w.word, w.sentence, w.word])))
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Game.style(Color.WHITE, 18, 3, Color("c9b79c"), 0))
	box.custom_minimum_size = Vector2(0, 104)
	content.add_child(box)
	typed_view = WordView.make("", 64)
	typed_view.custom_minimum_size = Vector2(0, 96)
	box.add_child(typed_view)
	var keys := VBoxContainer.new()
	keys.add_theme_constant_override("separation", 8)
	content.add_child(keys)
	for row_letters in KEY_ROWS:
		var r := _row(8)
		keys.add_child(r)
		for ch in row_letters:
			var b := _tile(ch, 66)
			b.pressed.connect(_on_key.bind(ch))
			r.add_child(b)
	var r2 := _row(16)
	keys.add_child(r2)
	r2.add_child(_button("Back", Color("9aa5b1"), 26, 150, 62, _on_back))
	r2.add_child(_button("space", Color("c9b79c"), 26, 220, 62, _on_key.bind(" ")))
	var done := _button("Done", Game.GO, 30, 200, 62, _on_done)
	done.name = "done"
	done.disabled = true
	r2.add_child(done)
	Game.say([w.word, w.sentence, w.word])
	_pop_children([keys])
	var k := 0
	for r in keys.get_children():
		for b in r.get_children():
			Game.pop_in(b, 0.15 + k * 0.012)
			k += 1


func _on_key(ch: String) -> void:
	if phase != "type" or typed.length() >= 20 or (ch == " " and (typed == "" or typed.ends_with(" "))):
		return
	typed += ch
	if ch != " ":
		stop.add(ch)
	_typed_changed()
	typed_view.pop_last()


func _on_back() -> void:
	if phase == "type" and typed != "":
		if not typed.ends_with(" "):
			stop.remove()
		typed = typed.substr(0, typed.length() - 1)
		_typed_changed()


func _typed_changed() -> void:
	typed_view.marked = typed
	typed_view.font_size = _fit_size(typed, typed_view.size.x - 20, 64)
	content.find_child("done", true, false).disabled = typed.strip_edges() == ""


func _on_done() -> void:
	typed = typed.strip_edges()
	if phase != "type" or typed == "":
		return
	phase = "check"
	stop.finish()
	await get_tree().create_timer(1.2).timeout
	finished.emit(typed.to_lower() == w.word.to_lower(), typed)


# ------------------------------------------------------------------ check / oops

func _check(attempt: String) -> void:
	phase = "check"
	await get_tree().create_timer(0.35).timeout
	if attempt == w.word:
		slots.good = true
		stop.finish()
		biscuit.set_for("cheer", t, 2.0)
		Game.say(Game.line("great"))
		await get_tree().create_timer(1.6).timeout
		finished.emit(not missed, attempt)
	else:
		missed = true
		_oops()


func _oops() -> void:
	phase = "oops"
	_clear()
	biscuit.set_for("encourage", t, 2.0)
	content.add_child(_label("Let's look at it together!", 36))
	var h := _helper()
	var top := _row(28)
	content.add_child(top)
	if not h.is_empty() and Game.picture(w, _helper_index()):
		top.add_child(_picture(_helper_index(), 220))
	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.custom_minimum_size = Vector2(440, 220)
	top.add_child(right)
	right.add_child(_word_view(440, 84))
	if not h.is_empty():
		right.add_child(_helper_control(h, 440, 48))
	var r := _row()
	content.add_child(r)
	r.add_child(_button("Build it again", Game.GO, 32, 280, 76, func():
		errorless = true
		_spell()))
	var say := [Game.line("oops"), w.word]
	if not h.is_empty():
		say.append(h.say)
	Game.say(say)
	_wobble()
	_pop_children()


# ------------------------------------------------------------------ pieces

## One helper to pick: its picture, with how it goes shown underneath (a child control).
class Card extends Control:
	signal pressed
	var tex: Texture2D
	var selected := false

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			if e.pressed:
				Game.squish(self)
			else:
				Game.spring_back(self)
				pressed.emit()

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var border := Game.TRICKY if selected else Color("d9ccb8")
		draw_style_box(Game.style(Color.WHITE, 22, 6 if selected else 3, border, 6 if selected else 3), r)
		if tex:
			var side := size.x - 28
			draw_texture_rect(tex, Rect2(Vector2(14, 14), Vector2(side, side)), false)


## The empty boxes she fills, one per letter. While learning, the boxes for the letters
## she missed have an orange edge.
class SlotsView extends Control:
	signal tapped
	var word := ""
	var letters: Array = []
	var mask: Array = []
	var good := false
	var t := 0.0
	var _pop_t := {}      # box index -> when its letter landed
	var _good_t := -1.0
	var _shown := 0

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			accept_event()
			tapped.emit()

	func _process(d: float) -> void:
		t += d
		if letters.size() > _shown:
			_pop_t[letters.size() - 1] = t
		_shown = letters.size()
		if good and _good_t < 0.0:
			_good_t = t
		queue_redraw()

	func _draw() -> void:
		var n := word.replace(" ", "").length()
		var spaces := word.length() - n
		var gap := 8.0
		var box := minf(76.0, (size.x - gap * (n - 1)) / (n + spaces * 0.6))
		var x0 := (size.x - (box * (n + spaces * 0.6) + gap * (n - 1))) / 2.0
		var font := get_theme_default_font()
		var fs := int(box * 0.72)
		var x := x0
		var i := -1
		for wi in word.length():
			if word[wi] == " ":
				x += box * 0.6
				continue
			i += 1
			var r := Rect2(x, (size.y - box * 1.15) / 2.0, box, box * 1.15)
			x += box + gap
			if _good_t >= 0.0:
				# Spelled it! The boxes do a wave.
				r.position.y += Game.hops(t - _good_t - i * 0.06, 22.0)
			var edge := Color("c9b79c")
			if wi < mask.size() and mask[wi]:
				edge = Game.TRICKY
			if good:
				edge = Game.GO
			var fill := Color("fffdf6") if i < letters.size() else Color(1, 1, 1, 0.5)
			draw_style_box(Game.style(fill, 14, 4 if i == letters.size() else 3, edge, 0), r)
			if i < letters.size():
				# Each letter lands with a boing.
				var sc := Game.spring(t - _pop_t.get(i, -9.0))
				var c := r.get_center()
				draw_set_transform(c, 0.0, Vector2(sc, sc))
				draw_string(font, Vector2(-r.size.x / 2, r.size.y * 0.22), letters[i],
					HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Game.INK)
				draw_set_transform(Vector2.ZERO)

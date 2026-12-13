class_name Pump
extends Control
## The gas pump: one spelling word. Steps:
##   pick  - first time only: choose a favourite of the 3 silly versions (by picture)
##   learn - see the word with its tricky letters, hear it the normal and silly way
##   spell - build it from letter tiles
##   oops  - (after a wrong spelling) look at it together, then build it again
## Modes: "learn" (tiles only accept the right next letter, so she never builds a wrong
## spelling), "recall" (from memory, checked at the end) and "test" (practice test: hear
## it, spell it, no help and no feedback until the end).

signal finished(right: bool, attempt: String)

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
var _selected := -1
var _cards: Array = []
var _wrong_taps := 0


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
	resized.connect(_layout)
	_layout()
	var st := Game.word_state(w)
	if mode == "test":
		_spell()
	elif st.pick < 0 and w.silly.size() > 1:
		_pick()
	elif mode == "learn":
		_learn()
	else:
		_spell()


func _panel_rect() -> Rect2:
	return Rect2(Vector2(24, 24), size - Vector2(48, 48))


func _layout() -> void:
	var r := _panel_rect()
	content.position = r.position + Vector2(190, 20)
	content.size = r.size - Vector2(210, 40)


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.15, 0.25, 0.35))
	var r := _panel_rect()
	draw_style_box(Game.style(Game.PAGE, 36, 6, Color("8fd3f4"), 10), r)
	# Biscuit by the pump, bottom left.
	var px := 1.6
	Biscuit.draw(self, Vector2(r.position.x + 105, r.end.y - 20), px, t, biscuit.get_mood(t), Game.is_speaking())


func _clear() -> void:
	for c in content.get_children():
		c.queue_free()
	_cards.clear()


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


func _picture(i: int, side: float) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = Game.picture(w, i)
	tr.custom_minimum_size = Vector2(side, side)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return tr


func _silly() -> Dictionary:
	if w.silly.is_empty():
		return {"show": w.word, "say": w.word}
	var st := Game.word_state(w)
	return w.silly[clampi(st.pick, 0, w.silly.size() - 1)]


func _say_word() -> void:
	Game.say([w.word, w.sentence])


func _say_silly() -> void:
	Game.say([Game.line("silly_way"), _silly().say])
	if word_view:
		word_view.wobble(4.0)


# ------------------------------------------------------------------ pick

func _pick() -> void:
	phase = "pick"
	_clear()
	content.add_child(_label("Pick your silly word!", 40))
	var row := _row(22)
	content.add_child(row)
	for i in w.silly.size():
		var card := Card.new()
		card.tex = Game.picture(w, i)
		card.text = w.silly[i].show
		card.custom_minimum_size = Vector2(240, 300)
		card.pressed.connect(_on_card.bind(i))
		row.add_child(card)
		_cards.append(card)
	var buttons := _row()
	content.add_child(buttons)
	var hear := Game.button("Hear the word", Game.BUTTON)
	hear.custom_minimum_size = Vector2(240, 70)
	hear.pressed.connect(func(): Game.say(w.word))
	buttons.add_child(hear)
	var ok := Game.button("This one!", Game.GO)
	ok.custom_minimum_size = Vector2(220, 70)
	ok.disabled = true
	ok.name = "ok"
	ok.pressed.connect(_on_picked)
	buttons.add_child(ok)
	Game.say([w.word, Game.line("pick")])
	biscuit.set_for("think", t, 2.5)


func _on_card(i: int) -> void:
	_selected = i
	for k in _cards.size():
		_cards[k].selected = k == i
	Game.say(w.silly[i].say)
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
	var top := _row(28)
	content.add_child(top)
	top.add_child(_picture(maxi(Game.word_state(w).pick, 0), 300))
	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 10)
	right.custom_minimum_size = Vector2(420, 300)
	top.add_child(right)
	word_view = WordView.make(w.marked, _fit_size(w.word, 420, 84))
	word_view.custom_minimum_size = Vector2(420, 120)
	right.add_child(word_view)
	right.add_child(_label(_silly().show, 40, Game.TRICKY))
	if w.get("mnemonic", "") != "":
		right.add_child(_label(w.mnemonic, 22, Game.SOFT_INK))
	var buttons := _row()
	content.add_child(buttons)
	for b in [["Hear it", Game.BUTTON, _say_word], ["Silly!", Color("f08c3a"), _say_silly],
			["Ready!", Game.GO, _spell]]:
		var btn := Game.button(b[0], b[1], 32)
		btn.custom_minimum_size = Vector2(190, 76)
		btn.pressed.connect(b[2])
		buttons.add_child(btn)
	var say := [w.word, w.sentence, Game.line("silly_way"), _silly().say]
	if w.get("mnemonic", "") != "":
		say.append(w.mnemonic)
	Game.say(say)
	word_view.wobble(7.0)


## A font size that fits `word` in `width` px (for long words like gingerbread).
func _fit_size(word: String, width: float, fs: int) -> int:
	var font := get_theme_default_font()
	while fs > 36:
		var wd := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + word.length() * fs * 0.16
		if wd <= width:
			break
		fs -= 4
	return fs


# ------------------------------------------------------------------ spell

func _spell() -> void:
	phase = "spell"
	word_view = null
	_clear()
	placed.clear()
	tiles.clear()
	if mode != "test":
		var top := _row(18)
		content.add_child(top)
		top.add_child(_picture(maxi(Game.word_state(w).pick, 0), 150))
		var hear := Game.button("Hear it", Game.BUTTON, 28)
		hear.custom_minimum_size = Vector2(160, 66)
		hear.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hear.pressed.connect(_say_word)
		top.add_child(hear)
		var silly := Game.button("Silly!", Color("f08c3a"), 28)
		silly.custom_minimum_size = Vector2(160, 66)
		silly.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		silly.pressed.connect(func(): Game.say(_silly().say))
		top.add_child(silly)
	else:
		content.add_child(_label("Listen, then spell the word.", 34))
		var hear := Game.button("Hear it again", Game.BUTTON, 28)
		hear.custom_minimum_size = Vector2(240, 66)
		hear.pressed.connect(func(): Game.say([w.word, w.sentence, w.word]))
		var r := _row()
		r.add_child(hear)
		content.add_child(r)

	slots = SlotsView.new()
	slots.word = w.word
	slots.mask = Game.tricky_mask(w.marked) if errorless else []
	slots.custom_minimum_size = Vector2(0, 110)
	slots.tapped.connect(_undo)
	content.add_child(slots)

	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", 12)
	flow.add_theme_constant_override("v_separation", 12)
	content.add_child(flow)
	var letters: Array = []
	for ch in w.word:
		letters.append(ch)
	for d in w.get("decoys", []):
		letters.append(d)
	letters.shuffle()
	for ch in letters:
		var b := _tile(ch)
		b.pressed.connect(_on_tile.bind(b))
		flow.add_child(b)
		tiles.append(b)

	if not errorless:
		var r := _row()
		var undo := Game.button("Undo", Color("9aa5b1"), 26)
		undo.custom_minimum_size = Vector2(150, 60)
		undo.pressed.connect(_undo)
		r.add_child(undo)
		content.add_child(r)

	if mode == "test":
		Game.say([w.word, w.sentence, w.word])
	elif errorless:
		Game.say([w.word, Game.line("ready")])
	else:
		Game.say([w.word, Game.line("recall")])


func _tile(ch: String) -> Button:
	var b := Button.new()
	b.text = ch
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(78, 88)
	b.add_theme_font_size_override("font_size", 54)
	for s in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(s, Game.INK)
	b.add_theme_stylebox_override("normal", Game.style(Color.WHITE, 18, 3, Color("c9b79c"), 4))
	b.add_theme_stylebox_override("hover", Game.style(Color("fffdf6"), 18, 3, Color("c9b79c"), 4))
	b.add_theme_stylebox_override("pressed", Game.style(Color("f3ead8"), 18, 3, Color("c9b79c"), 1))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.set_meta("letter", ch)
	return b


func _on_tile(b: Button) -> void:
	if phase != "spell" or placed.size() >= w.word.length():
		return
	var ch: String = b.get_meta("letter")
	if errorless and ch != w.word[placed.size()]:
		_wrong_taps += 1
		_shake(b)
		biscuit.set_for("encourage", t, 1.2)
		# Every other wrong tap, say the silly way again as a hint.
		if _wrong_taps % 2 == 1:
			Game.say([Game.line("not_that"), _silly().say] if mode != "test" else w.word)
		return
	placed.append(b)
	b.modulate.a = 0.0
	b.disabled = true
	slots.letters = placed.map(func(x): return x.get_meta("letter"))
	if placed.size() == w.word.length():
		_check()


func _undo() -> void:
	if errorless or placed.is_empty() or phase != "spell":
		return
	var b: Button = placed.pop_back()
	b.modulate.a = 1.0
	b.disabled = false
	slots.letters = placed.map(func(x): return x.get_meta("letter"))


func _shake(b: Button) -> void:
	var tw := create_tween()
	var x := b.position.x
	for k in 4:
		tw.tween_property(b, "position:x", x + (10 if k % 2 == 0 else -10), 0.05)
	tw.tween_property(b, "position:x", x, 0.05)


func _check() -> void:
	phase = "check"
	var attempt := "".join(slots.letters)
	await get_tree().create_timer(0.35).timeout
	var right: bool = attempt == w.word
	if mode == "test":
		finished.emit(right, attempt)
		return
	if right:
		slots.good = true
		biscuit.set_for("cheer", t, 2.0)
		Game.say(Game.line("great"))
		await get_tree().create_timer(1.6).timeout
		finished.emit(not missed, attempt)
	else:
		missed = true
		_oops(attempt)


# ------------------------------------------------------------------ oops

func _oops(_attempt: String) -> void:
	phase = "oops"
	_clear()
	biscuit.set_for("encourage", t, 2.0)
	content.add_child(_label("Let's look at it together!", 36))
	var top := _row(28)
	content.add_child(top)
	top.add_child(_picture(maxi(Game.word_state(w).pick, 0), 220))
	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.custom_minimum_size = Vector2(420, 220)
	top.add_child(right)
	word_view = WordView.make(w.marked, _fit_size(w.word, 420, 84))
	word_view.custom_minimum_size = Vector2(420, 120)
	right.add_child(word_view)
	right.add_child(_label(_silly().show, 40, Game.TRICKY))
	var r := _row()
	content.add_child(r)
	var again := Game.button("Build it again", Game.GO, 32)
	again.custom_minimum_size = Vector2(280, 76)
	again.pressed.connect(func():
		errorless = true
		_spell())
	r.add_child(again)
	Game.say([Game.line("oops"), w.word, Game.line("silly_way"), _silly().say])
	word_view.wobble(6.0)


# ------------------------------------------------------------------ pieces

## One silly version to pick: its picture and how it's said.
class Card extends Control:
	signal pressed
	var tex: Texture2D
	var text := ""
	var selected := false

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			accept_event()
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
		var font := get_theme_default_font()
		var fs := 30
		while fs > 18 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 20:
			fs -= 2
		draw_string(font, Vector2(10, size.y - 24), text, HORIZONTAL_ALIGNMENT_CENTER, size.x - 20, fs,
			Game.TRICKY if selected else Game.INK)


## The empty boxes she fills, one per letter. In learn mode the boxes for tricky letters
## have an orange edge.
class SlotsView extends Control:
	signal tapped
	var word := ""
	var letters: Array = []
	var mask: Array = []
	var good := false

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			accept_event()
			tapped.emit()

	func _process(_d: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var n := word.length()
		var gap := 8.0
		var box := minf(76.0, (size.x - gap * (n - 1)) / n)
		var x0 := (size.x - (box * n + gap * (n - 1))) / 2.0
		var font := get_theme_default_font()
		var fs := int(box * 0.72)
		for i in n:
			var r := Rect2(x0 + i * (box + gap), (size.y - box * 1.15) / 2.0, box, box * 1.15)
			var edge := Color("c9b79c")
			if i < mask.size() and mask[i]:
				edge = Game.TRICKY
			if good:
				edge = Game.GO
			var fill := Color("fffdf6") if i < letters.size() else Color(1, 1, 1, 0.5)
			draw_style_box(Game.style(fill, 14, 4 if i == letters.size() else 3, edge, 0), r)
			if i < letters.size():
				draw_string(font, Vector2(r.position.x, r.position.y + r.size.y * 0.72), letters[i],
					HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Game.INK)

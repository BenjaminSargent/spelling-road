extends Node
## Shared state for Biscuit's Road Trip: the week's words, the save file, Biscuit's voice
## and a few drawing helpers.

const SAVE_PATH := "user://save.json"
const VOICE_DIR := "res://assets/voice/"
const LINE_GAP := 0.35

# Easy-to-read colours: a cream page, dark (not black) letters, one warm colour for
# the tricky letters.
const PAGE := Color("fff7e6")
const INK := Color("2b2d42")
const TRICKY := Color("e8590c")
const SOFT_INK := Color("7a6a58")
const BUTTON := Color("3fa7d6")
const GO := Color("43b581")

var lines: Dictionary = {}
var weeks: Array = []        # [{id, title}] newest first
var week: Dictionary = {}    # the week being played
var data := {"weeks": {}, "settings": {"voice": true}, "week": ""}
var test_mode := false       # self-test: no sound, no saving

var _voice_player: AudioStreamPlayer
var _voice_queue: Array = []
var _voice_cache := {}


func _ready() -> void:
	lines = _read_json("res://data/lines.json")
	var index = _read_json("res://weeks/index.json")
	weeks = index.get("weeks", []) if index is Dictionary else []
	_voice_player = AudioStreamPlayer.new()
	add_child(_voice_player)
	_voice_player.finished.connect(_on_voice_finished)
	load_save()
	var want: String = data.get("week", "")
	if weeks.size() > 0:
		var ids := weeks.map(func(w): return w.id)
		load_week(want if want in ids else weeks[0].id)


static func _read_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("missing " + path)
		return {}
	var v = JSON.parse_string(f.get_as_text())
	return v if v != null else {}


func load_week(id: String) -> void:
	week = _read_json("res://weeks/%s/week.json" % id)
	week["id"] = id
	data.week = id
	if not data.weeks.has(id):
		data.weeks[id] = {"words": {}, "trips": 0, "tests": []}
	save()


func words() -> Array:
	return week.get("words", [])


func line(key: String) -> String:
	var v = lines.get(key, key)
	if v is Array:
		v = v.pick_random()
	return str(v).replace("{dest}", week.get("destination", "the end of the road"))


# ---- progress for each word

func word_state(w: Dictionary) -> Dictionary:
	var ws: Dictionary = data.weeks[week.id].words
	if not ws.has(w.word):
		ws[w.word] = {"pick": -1, "right": 0, "miss": 0, "streak": 0, "warmup": ""}
	return ws[w.word]


func week_state() -> Dictionary:
	return data.weeks[week.id]


static func picture_path(week_id: String, w: Dictionary, i: int) -> String:
	return "res://weeks/%s/%s_%d.png" % [week_id, w.word.to_lower().replace(" ", "_"), i]


func helpers(w: Dictionary) -> Array:
	return w.get("helpers", [])


## Her warm-up spelling of a word: from this iPad, or typed in by the weekly script
## (e.g. from a paper test). "" if she hasn't done it.
func warmup_of(w: Dictionary) -> String:
	var a: String = word_state(w).get("warmup", "")
	return a if a != "" else w.get("warmup", "")


## True once every word this week has a warm-up spelling.
func warmed_up() -> bool:
	for w in words():
		if warmup_of(w) == "":
			return false
	return true


## The warm-up results as text to send: one "word = what she wrote" line per word.
func warmup_report() -> String:
	var lines := ["Road Trip warm-up: %s  (version %s)" % [week.id, version()]]
	for w in words():
		var a := warmup_of(w)
		lines.append("%s = %s%s" % [w.word, a, "  (right)" if a.to_lower() == w.word.to_lower() else ""])
	return "\n".join(lines)


## Shares text from the iPad (the share sheet: Messages, Mail, AirDrop...), and copies it
## too in case sharing isn't available.
func share(text: String) -> void:
	DisplayServer.clipboard_set(text)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("if (navigator.share) { navigator.share({text: %s}).catch(function(){}); }" % JSON.stringify(text), true)


func picture(w: Dictionary, i: int) -> Texture2D:
	var p := picture_path(week.id, w, i)
	return load(p) if ResourceLoader.exists(p) else null


## "h[o]l[i]day" -> [{text: "h", tricky: false}, {text: "o", tricky: true}, ...]
static func segments(marked: String) -> Array:
	var out: Array = []
	var cur := ""
	var tricky := false
	for ch in marked:
		if ch == "[" or ch == "]":
			if cur != "":
				out.append({"text": cur, "tricky": tricky})
			cur = ""
			tricky = ch == "["
		else:
			cur += ch
	if cur != "":
		out.append({"text": cur, "tricky": tricky})
	return out


## Lines up her attempt with the real spelling (ignoring capitals) and returns one bool
## per letter of the real word: true where she missed it, wrote another letter, or added
## an extra letter right next to it. "surprise" vs "suprise" marks the first r.
static func error_mask(word: String, attempt: String) -> Array:
	var a := word.to_lower()
	var b := attempt.to_lower().strip_edges()
	var n := a.length()
	var m := b.length()
	var d: Array = []
	for i in n + 1:
		var row: Array = []
		row.resize(m + 1)
		d.append(row)
	for i in n + 1:
		d[i][0] = i
	for j in m + 1:
		d[0][j] = j
	for i in range(1, n + 1):
		for j in range(1, m + 1):
			var cost := 0 if a[i - 1] == b[j - 1] else 1
			d[i][j] = mini(mini(d[i - 1][j] + 1, d[i][j - 1] + 1), d[i - 1][j - 1] + cost)
	var mask: Array = []
	mask.resize(n)
	mask.fill(false)
	var i := n
	var j := m
	while i > 0 or j > 0:
		if i > 0 and j > 0 and d[i][j] == d[i - 1][j - 1] + (0 if a[i - 1] == b[j - 1] else 1):
			if a[i - 1] != b[j - 1]:
				mask[i - 1] = true
			i -= 1
			j -= 1
		elif i > 0 and d[i][j] == d[i - 1][j] + 1:
			mask[i - 1] = true   # she left this letter out
			i -= 1
		else:
			# She added a letter here: mark the letters on each side of it.
			if i > 0:
				mask[i - 1] = true
			if i < n:
				mask[i] = true
			j -= 1
	return mask


## The word with bracketed letters from a mask: ("surprise", [f,f,t,f...]) -> "su[r]prise".
static func mark_from_mask(word: String, mask: Array) -> String:
	var out := ""
	var open := false
	for i in word.length():
		var on: bool = i < mask.size() and mask[i]
		if on and not open:
			out += "["
		elif not on and open:
			out += "]"
		open = on
		out += word[i]
	return out + ("]" if open else "")


## How to show the word: the tricky spots from the weekly script, or else the spots she
## missed in her warm-up test, or else plain.
func word_marked(w: Dictionary) -> String:
	if w.get("marked", "") != "":
		return w.marked
	var a := warmup_of(w)
	if a != "" and a.to_lower() != w.word.to_lower():
		return mark_from_mask(w.word, error_mask(w.word, a))
	return w.word


## A silly saying or hidden word, written in the word's own letters: "sur-PRISE" for
## "surprise" -> "sur·[prise]" (chunks split by dots, the CAPITAL chunk highlighted, every
## letter in the word's own case). "" if its letters aren't exactly the word's.
static func helper_marked(word: String, show: String) -> String:
	var letters := ""
	for ch in show:
		if ch.to_lower() != ch.to_upper():
			letters += ch
	if letters.to_lower() != word.replace(" ", "").to_lower():
		return ""
	var out := ""
	var k := 0
	var spaced := word
	word = word.replace(" ", "")
	var chunks := show.split("-", false)
	for c in chunks.size():
		if c > 0:
			out += "·"
		# A space inside a chunk ("candy CANE") splits it too, but shows as a space.
		var parts: PackedStringArray = (chunks[c] as String).split(" ", false)
		for j in parts.size():
			var only := ""
			for ch in parts[j]:
				if ch.to_lower() != ch.to_upper():
					only += ch
			var loud := only.length() > 0 and only == only.to_upper() and only != word.substr(k, only.length())
			if j > 0:
				out += " "
			out += ("[" if loud else "") + word.substr(k, only.length()) + ("]" if loud else "")
			k += only.length()
	if spaced.contains(" "):
		out = _respace(spaced, out)
	return out


## Puts a phrase's spaces back into a marked spelling (spaces become chunk gaps).
static func _respace(spaced: String, marked: String) -> String:
	var out := ""
	var k := 0
	for ch in marked:
		if ch == " ":
			out += " "
			while k < spaced.length() and spaced[k] == " ":
				k += 1
			continue
		if ch in ["[", "]", "·"]:
			out += ch
			continue
		var gap := false
		while k < spaced.length() and spaced[k] == " ":
			gap = true
			k += 1
		# A space that falls on a chunk break is already shown by the dot.
		if gap and not out.ends_with("·") and not out.ends_with("·["):
			if out.ends_with("["):
				out = out.substr(0, out.length() - 1) + " ["
			else:
				out += " "
		out += ch
		k += 1
	return out


## Which letters of the word are tricky, one bool per letter.
static func tricky_mask(marked: String) -> Array:
	var mask: Array = []
	for s in segments(marked):
		for i in s.text.length():
			mask.append(s.tricky)
	return mask


# ---- saving

func load_save() -> void:
	if test_mode or not FileAccess.file_exists(SAVE_PATH):
		return
	var v = _read_json(SAVE_PATH)
	if v is Dictionary and v.has("weeks"):
		data.merge(v, true)


func save() -> void:
	if test_mode:
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


# ---- Biscuit's voice. Every line is a little OGG named by a hash of its text, made by
# tools/make_voice.py (which must hash the same way).

static func voice_key(text: String) -> String:
	var t := text.strip_edges().to_lower()
	while "  " in t:
		t = t.replace("  ", " ")
	return t.md5_text().substr(0, 16)


func _clip(text: String) -> AudioStream:
	var key := voice_key(text)
	if not _voice_cache.has(key):
		var p := VOICE_DIR + key + ".ogg"
		_voice_cache[key] = load(p) if ResourceLoader.exists(p) else null
		if _voice_cache[key] == null:
			print("no voice clip for: ", text)
	return _voice_cache[key]


## Says one line or a list of lines in order, interrupting whatever was playing.
func say(what: Variant) -> void:
	_voice_queue.clear()
	_voice_player.stop()
	if test_mode or not data.settings.voice:
		return
	for t in (what if what is Array else [what]):
		var c := _clip(str(t))
		if c:
			_voice_queue.append(c)
	_next()


func is_speaking() -> bool:
	return _voice_player.playing or not _voice_queue.is_empty()


func _next() -> void:
	if _voice_queue.is_empty() or _voice_player.playing:
		return
	_voice_player.stream = _voice_queue.pop_front()
	_voice_player.play()


func _on_voice_finished() -> void:
	if not _voice_queue.is_empty():
		await get_tree().create_timer(LINE_GAP).timeout
		_next()


# ---- drawing helpers

static func style(col: Color, radius := 24, border := 0, border_col := Color.WHITE, shadow := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_col
	s.shadow_size = shadow
	s.shadow_color = Color(0, 0, 0, 0.15)
	s.shadow_offset = Vector2(0, 3)
	s.anti_aliasing = true
	return s


## A big round friendly button.
## The game's version, e.g. "1.10" (set by tools/publish_web.sh).
static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "dev"))


static func button(text: String, col: Color, font_size := 30) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", style(col, 26))
	b.add_theme_stylebox_override("hover", style(col.lightened(0.08), 26))
	b.add_theme_stylebox_override("pressed", style(col.darkened(0.12), 26, 0, Color.WHITE, 2))
	b.add_theme_stylebox_override("disabled", style(col.lerp(Color(0.8, 0.8, 0.8), 0.7), 26, 0, Color.WHITE, 0))
	var pad := StyleBoxEmpty.new()
	b.add_theme_stylebox_override("focus", pad)
	springify(b)
	return b


# ---- Bouncy movement. Everything springs: buttons squish when pressed and wobble back,
# things pop in with a little overshoot, letters land with a boing.

## 0 at dt=0, overshoots past 1 (about 1.25), then settles at 1: a springy "pop".
static func spring(dt: float) -> float:
	if dt <= 0.0:
		return 0.0
	return 1.0 - exp(-7.0 * dt) * cos(16.0 * dt)


## A hop that fades out: 0 at the start, bounces a few times, then rests at 0.
static func hops(dt: float, height: float, rate := 9.0, fade := 3.0) -> float:
	if dt <= 0.0:
		return 0.0
	return -absf(sin(dt * rate)) * height * exp(-dt * fade)


## Squishy press: a button shrinks while held and springs back with a wobble.
static func springify(b: BaseButton) -> void:
	b.button_down.connect(func(): squish(b))
	b.button_up.connect(func(): spring_back(b))


static func squish(c: Control) -> void:
	c.pivot_offset = c.size / 2.0
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2(0.9, 0.84), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


static func spring_back(c: Control) -> void:
	c.pivot_offset = c.size / 2.0
	var tw := c.create_tween()
	tw.tween_property(c, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Pops a control in after `delay` seconds: grows from small with an overshoot.
static func pop_in(c: Control, delay := 0.0, from := 0.4) -> void:
	c.modulate.a = 0.0
	var tw := c.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_callback(func(): c.pivot_offset = c.size / 2.0)
	tw.tween_property(c, "modulate:a", 1.0, 0.1)
	tw.parallel().tween_property(c, "scale", Vector2.ONE, 0.55).from(Vector2(from, from)) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## A jelly wiggle (wrong tile): tips side to side and settles.
static func jiggle(c: Control) -> void:
	c.pivot_offset = c.size / 2.0
	var tw := c.create_tween()
	for a in [0.28, -0.22, 0.14, -0.08, 0.0]:
		tw.tween_property(c, "rotation", a, 0.06).set_trans(Tween.TRANS_SINE)

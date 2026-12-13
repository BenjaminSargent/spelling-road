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
		ws[w.word] = {"pick": -1, "right": 0, "miss": 0, "streak": 0}
	return ws[w.word]


func week_state() -> Dictionary:
	return data.weeks[week.id]


static func picture_path(week_id: String, w: Dictionary, i: int) -> String:
	return "res://weeks/%s/%s_%d.png" % [week_id, w.word.to_lower(), i]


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
	return b

class_name WordView
extends Control
## Draws a spelling word big and widely spaced, with its tricky letters in a warm colour
## and underlined. wobble() makes the tricky letters bounce (while the silly voice plays).

var marked := ""          # e.g. "h[o]l[i]day"
var font_size := 84
var spacing := 0.16       # extra space between letters, as a share of the font size
var show_tricky := true
var ink := Game.INK
var t := 0.0
var _wobble_until := 0.0
var _pop_at := -9.0


static func make(marked_word: String, fs := 84) -> WordView:
	var v := WordView.new()
	v.marked = marked_word
	v.font_size = fs
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return v


func wobble(secs := 2.5) -> void:
	_wobble_until = t + secs


## The last letter pops in (as she types it).
func pop_last() -> void:
	_pop_at = t


func _process(delta: float) -> void:
	t += delta
	queue_redraw()


func text_width() -> float:
	var font := get_theme_default_font()
	var w := 0.0
	for s in Game.segments(marked):
		for ch in s.text:
			w += _advance(font, ch) + spacing * font_size
	return w - spacing * font_size


## Width of one letter; a "·" is a gap between chunks of a silly saying.
func _advance(font: Font, ch: String) -> float:
	if ch == "·":
		return font_size * 0.32
	return font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func _draw() -> void:
	var font := get_theme_default_font()
	var x := (size.x - text_width()) / 2.0
	var base := size.y / 2.0 + font_size * 0.35
	var wob := t < _wobble_until
	var k := 0
	var count := 0
	for s in Game.segments(marked):
		count += s.text.replace("·", "").length()
	for s in Game.segments(marked):
		var tricky: bool = s.tricky and show_tricky
		var start_x := x
		for ch in s.text:
			var w := _advance(font, ch)
			if ch == "·":
				draw_circle(Vector2(x + w / 2, base - font_size * 0.28), maxf(2.5, font_size * 0.06), Game.SOFT_INK)
				x += w + spacing * font_size
				continue
			var lift := 0.0
			var grow := 1.0
			if tricky and wob:
				lift = -absf(sin(t * 9.0 + k * 0.9)) * font_size * 0.22
				grow = 1.0 + 0.12 * absf(sin(t * 9.0 + k * 0.9))
			if k == count - 1 and t - _pop_at < 1.0:
				grow = Game.spring(t - _pop_at)
			var col := Game.TRICKY if tricky else ink
			if not is_equal_approx(grow, 1.0):
				var c := Vector2(x + w / 2, base - font_size * 0.35 + lift)
				draw_set_transform(c, 0.0, Vector2(grow, grow))
				draw_string(font, Vector2(-w / 2, font_size * 0.35), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
				draw_set_transform(Vector2.ZERO)
			else:
				draw_string(font, Vector2(x, base + lift), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
			x += w + spacing * font_size
			k += 1
		if tricky:
			var y := base + font_size * 0.14
			draw_line(Vector2(start_x, y), Vector2(x - spacing * font_size, y), Game.TRICKY, maxf(3.0, font_size * 0.06), true)

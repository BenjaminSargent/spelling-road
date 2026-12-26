extends CanvasLayer
## The Pocket Change Games splash: a coin flips out of the pocket, then the game fades in.
## The loading picture (assets/brand/still.png, set as the boot splash in project.godot) is this
## animation's first frame, so loading runs straight into it. A tap or key skips it.
## Shared by the games: only assets/brand/ differs (each game's own coin).
##   await PocketSplash.play(self)     # before showing the title

const SHEET := "res://assets/brand/splash_sheet.png"
const CELL := Vector2(320, 224)
const COLS := 8
const FRAMES := 48
const FPS := 24.0
const HOLD := 0.45   # seconds the finished logo stays
const FADE := 0.3
const BG := Color("1b1826")

signal finished

var _t := 0.0
var _over := false
var _view: Control
var _sheet: Texture2D


## Waits until the splash is over. Runs with command-line options (tests, screenshots) skip it.
static func play(host: Node) -> void:
	if not OS.get_cmdline_user_args().is_empty() or not ResourceLoader.exists(SHEET):
		return
	var s: CanvasLayer = load("res://scripts/pocket_splash.gd").new()
	host.add_child(s)
	await s.finished


func _ready() -> void:
	layer = 120
	_sheet = load(SHEET)
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.draw.connect(_paint)
	add_child(_view)


func _process(delta: float) -> void:
	if _over:
		return
	_t += minf(delta, 0.05)   # a slow first frame must not swallow the start
	_view.queue_redraw()
	if _t >= FRAMES / FPS + HOLD:
		_finish()


func _paint() -> void:
	var k := minf(_view.size.x / CELL.x, _view.size.y / CELL.y)
	var f := mini(int(_t * FPS), FRAMES - 1)
	var pic := Rect2(((_view.size - CELL * k) / 2.0).round(), (CELL * k).round())
	# The background goes only around the picture: overlapping, the two would fade unevenly.
	var end := pic.end
	_view.draw_rect(Rect2(0, 0, _view.size.x, pic.position.y), BG)
	_view.draw_rect(Rect2(0, end.y, _view.size.x, _view.size.y - end.y), BG)
	_view.draw_rect(Rect2(0, pic.position.y, pic.position.x, pic.size.y), BG)
	_view.draw_rect(Rect2(end.x, pic.position.y, _view.size.x - end.x, pic.size.y), BG)
	_view.draw_texture_rect_region(_sheet, pic, Rect2(Vector2(f % COLS, f / COLS) * CELL, CELL))


func _input(event: InputEvent) -> void:
	if _over:
		return
	if event is InputEventMouse or event is InputEventScreenTouch or event is InputEventKey or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
		# On release, so the same tap can't also press something on the title.
		if not event is InputEventMouseMotion and not event.is_pressed():
			_finish()


## The game builds its title underneath, then the splash fades off it.
func _finish() -> void:
	_over = true
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	finished.emit()
	var tw := create_tween()
	tw.tween_property(_view, "modulate:a", 0.0, FADE)
	tw.tween_callback(queue_free)

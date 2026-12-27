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
const CLOUDS := [[46, 40, 1.0], [262, 30, 1.25], [292, 122, 0.8], [18, 128, 0.7]]   # x, y, size

signal finished

var _t := 0.0
var _over := false
var _bg: Color = ProjectSettings.get_setting("application/boot_splash/bg_color")   # the loading screen's
var _group: CanvasGroup   # flattens the splash into one picture, so it all fades evenly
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
	_view.size = get_viewport().get_visible_rect().size
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.draw.connect(_paint)
	_group = CanvasGroup.new()
	add_child(_group)
	_group.add_child(_view)


func _process(delta: float) -> void:
	_view.size = get_viewport().get_visible_rect().size
	if _over:
		return
	_t += minf(delta, 0.05)   # a slow first frame must not swallow the start
	_view.queue_redraw()
	if _t >= FRAMES / FPS + HOLD:
		_finish()


func _paint() -> void:
	var k := minf(_view.size.x / CELL.x, _view.size.y / CELL.y)
	_view.draw_rect(Rect2(Vector2.ZERO, _view.size), _bg)
	var f := mini(int(_t * FPS), FRAMES - 1)
	var at := ((_view.size - CELL * k) / 2.0).round()
	_clouds(at, k)
	_view.draw_texture_rect_region(_sheet, Rect2(at, CELL * k), Rect2(Vector2(f % COLS, f / COLS) * CELL, CELL))


## Soft clouds that appear just after loading and drift by.
func _clouds(at: Vector2, k: float) -> void:
	var col := _bg.lerp(Color.WHITE, 0.75 * minf(1.0, _t * 2.0))
	for c: Array in CLOUDS:
		var p := at + Vector2(c[0] + _t * 5.0 * c[2], c[1]) * k
		var r: float = c[2] * k
		for b: Array in [[-13, 1, 6], [-4, -4, 9], [8, -1, 7]]:
			_view.draw_circle(p + Vector2(b[0], b[1]) * r, b[2] * r, col)
		_view.draw_rect(Rect2(p + Vector2(-13, 0) * r, Vector2(21, 7) * r), col)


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
	tw.tween_property(_group, "self_modulate:a", 0.0, FADE)
	tw.tween_callback(queue_free)

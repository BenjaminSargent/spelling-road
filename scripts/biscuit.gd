class_name Biscuit
## Biscuit, the cat girl Penny designed for Math Garden, now driving. Pixel art from
## PixelLab (frames copied from ~/math-garden/assets/biscuit). Each frame is 152 px square
## with her feet at (75.5, 129).

const SIZE := 152
const FEET := Vector2(75.5, 129)
const FPS := {"idle": 7.0, "talk": 10.0, "wave": 10.0, "cheer": 11.0, "happy": 10.0,
	"encourage": 9.0, "think": 8.0}

static var _tex := {}


static func frames(anim: String) -> Array:
	if not _tex.has(anim):
		var list := []
		for n in 9:
			list.append(load("res://assets/biscuit/%s_%d.png" % [anim, n]))
		_tex[anim] = list
	return _tex[anim]


## Draws her with her feet at `feet`; px = screen pixels per sprite pixel.
## mood: idle, happy, cheer, wave, encourage, think. While the voice talks and she is
## idle she plays her talking clip.
static func draw(ci: CanvasItem, feet: Vector2, px: float, t: float, mood := "idle", talk := false) -> void:
	var anim := mood if FPS.has(mood) else "idle"
	if anim == "idle" and talk:
		anim = "talk"
	var list := frames(anim)
	var i := int(t * FPS[anim]) % list.size()
	ci.draw_texture_rect(list[i], Rect2(feet - FEET * px, Vector2(SIZE, SIZE) * px), false)


## How high she hops for a mood (a negative y offset): happy and cheering are bouncy.
static func hop(mood: String, t: float) -> float:
	match mood:
		"cheer":
			return -absf(sin(t * 10.0)) * 16.0
		"happy":
			return -absf(sin(t * 8.0)) * 9.0
		"wave":
			return -absf(sin(t * 6.0)) * 4.0
	return 0.0


## Mood that lasts a little while, then goes back to idle.
class Mood:
	var mood := "idle"
	var until := 0.0

	func set_for(m: String, now: float, secs := 1.6) -> void:
		mood = m
		until = now + secs

	func get_mood(now: float) -> String:
		return mood if now < until else "idle"

extends SceneTree
## Builds icon.png (512 x 512): Biscuit in her red car on the road, from the game's own
## pixel art. Square and opaque, because iPads round the corners themselves.
##   Godot --headless --path . --script tools/make_icon.gd

const N := 256          # drawn at 256, then doubled (crisp pixels)

func paste(dst: Image, src: Image, pos: Vector2, scale: float, region := Rect2i()) -> void:
	var r := region if region.size != Vector2i.ZERO else Rect2i(Vector2i.ZERO, src.get_size())
	var piece := src.get_region(r)
	piece.resize(int(r.size.x * scale), int(r.size.y * scale), Image.INTERPOLATE_NEAREST)
	dst.blend_rect(piece, Rect2i(Vector2i.ZERO, piece.get_size()), Vector2i(pos + Vector2(r.position) * scale))

func circle(img: Image, c: Vector2, rad: float, col: Color) -> void:
	for y in range(int(c.y - rad), int(c.y + rad) + 1):
		for x in range(int(c.x - rad), int(c.x + rad) + 1):
			if x >= 0 and y >= 0 and x < N and y < N and Vector2(x, y).distance_to(c) <= rad:
				img.set_pixel(x, y, col)

func _init():
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var top := Color("74c3ee")
	var bottom := Color("dff4ff")
	for y in N:
		var c := top.lerp(bottom, clampf(float(y) / 190.0, 0.0, 1.0))
		for x in N:
			img.set_pixel(x, y, c)
	# Sun and a puffy cloud.
	circle(img, Vector2(206, 46), 22, Color("ffd43b"))
	for p in [[Vector2(52, 58), 16], [Vector2(72, 50), 20], [Vector2(92, 58), 15], [Vector2(72, 62), 15]]:
		circle(img, p[0] + Vector2(0, 3), p[1], Color("e3edf3"))
	for p in [[Vector2(52, 58), 16], [Vector2(72, 50), 20], [Vector2(92, 58), 15], [Vector2(72, 62), 15]]:
		circle(img, p[0], p[1], Color.WHITE)
	# Snowy ground and the road.
	img.fill_rect(Rect2i(0, 168, N, 26), Color("eef6fb"))
	img.fill_rect(Rect2i(0, 194, N, 62), Color("6f737a"))
	img.fill_rect(Rect2i(0, 194, N, 4), Color("a3a8ae"))
	for x in range(-10, N, 56):
		img.fill_rect(Rect2i(x, 226, 30, 5), Color("f4d35e"))
	# The car, Biscuit in the driver's seat, then the car's door over her legs.
	var car := Image.load_from_file(ProjectSettings.globalize_path("res://assets/art/car.png"))
	var biscuit := Image.load_from_file(ProjectSettings.globalize_path("res://assets/biscuit/wave_3.png"))
	car.convert(Image.FORMAT_RGBA8)
	biscuit.convert(Image.FORMAT_RGBA8)
	var s := 1.25
	var csz := Vector2(car.get_size()) * s
	var pos := Vector2((N - csz.x) / 2.0, 222 - csz.y)
	paste(img, car, pos, s)
	var bs := s * 1.25 / 1.75 * 1.15
	var feet := pos + Vector2(0.45 * car.get_width(), 0.47 * car.get_height() + 29.7) * s
	paste(img, biscuit, feet - Vector2(75.5, 129) * bs, bs)
	var door := int(car.get_height() * 0.47)
	paste(img, car, pos, s, Rect2i(0, door, car.get_width(), car.get_height() - door))
	img.resize(512, 512, Image.INTERPOLATE_NEAREST)
	img.save_png(ProjectSettings.globalize_path("res://icon.png"))
	print("icon.png written")
	quit()

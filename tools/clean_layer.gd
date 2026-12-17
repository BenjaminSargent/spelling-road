extends SceneTree
## Cleans a scenery layer from PixelLab: if it came with a sky baked in, flood-fills that
## sky away from the top edge (colors within `tol` of the corner); then trims empty rows
## off the top so the layer's height is just its picture.
##   Godot --headless --script tools/clean_layer.gd -- file.png [tol]

func _init():
	var args := OS.get_cmdline_user_args()
	var path: String = args[0]
	var tol := float(args[1]) if args.size() > 1 else 0.06
	var im := Image.load_from_file(path)
	im.convert(Image.FORMAT_RGBA8)
	var w := im.get_width()
	var h := im.get_height()
	var sky := im.get_pixel(0, 0)
	if sky.a > 0.5:
		var seen := {}
		var stack: Array[Vector2i] = []
		for x in w:
			stack.append(Vector2i(x, 0))
		while not stack.is_empty():
			var p: Vector2i = stack.pop_back()
			if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h or seen.has(p):
				continue
			seen[p] = true
			var c := im.get_pixelv(p)
			if c.a < 0.5 or absf(c.r - sky.r) + absf(c.g - sky.g) + absf(c.b - sky.b) > tol * 3.0:
				continue
			im.set_pixelv(p, Color(0, 0, 0, 0))
			stack.append(p + Vector2i(1, 0))
			stack.append(p + Vector2i(-1, 0))
			stack.append(p + Vector2i(0, 1))
			stack.append(p + Vector2i(0, -1))
		print("keyed out sky: ", seen.size(), " px checked")
	var top := 0
	while top < h - 1:
		var empty := true
		for x in w:
			if im.get_pixel(x, top).a > 0.1:
				empty = false
				break
		if not empty:
			break
		top += 1
	if top > 0:
		im = im.get_region(Rect2i(0, top, w, h - top))
	im.save_png(path)
	print(path.get_file(), ": trimmed ", top, " rows, now ", im.get_size())
	quit()

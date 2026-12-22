class_name Sticker
## Stickers for the car, drawn in code: a white sticker edge, then the picture. She earns
## one at the sticker shop; they stay on the car (the save keeps the list).

const ALL := ["star", "heart", "rainbow", "flower", "bolt", "smiley", "moon", "note", "paw", "sun"]
const NAMES := {"star": "star", "heart": "heart", "rainbow": "rainbow", "flower": "flower",
	"bolt": "lightning bolt", "smiley": "smiley face", "moon": "moon", "note": "music note",
	"paw": "paw print", "sun": "sunshine"}


## The next sticker she doesn't have yet (or a random one once she has them all).
static func next_new() -> String:
	var have: Array = Game.data.get("stickers", [])
	for s in ALL:
		if not s in have:
			return s
	return ALL[randi() % ALL.size()]


static func _star_points(c: Vector2, r_out: float, r_in: float, n := 5, turn := -PI / 2.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n * 2:
		var r := r_out if i % 2 == 0 else r_in
		var a := turn + i * PI / n
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


## Draws sticker `kind` centred at `c`, `r` is its radius. `a` fades it.
static func draw(ci: CanvasItem, kind: String, c: Vector2, r: float, a := 1.0) -> void:
	var edge := Color(1, 1, 1, a)
	var ink := Color(0.18, 0.2, 0.26, a)
	var e := maxf(2.0, r * 0.16)   # white border width
	match kind:
		"star":
			ci.draw_colored_polygon(_star_points(c, r + e, (r + e) * 0.5), edge)
			ci.draw_colored_polygon(_star_points(c, r, r * 0.48), Color(1.0, 0.82, 0.2, a))
		"heart":
			for pass_i in 2:
				var k := r + (e if pass_i == 0 else 0.0)
				var col := edge if pass_i == 0 else Color(1.0, 0.38, 0.55, a)
				ci.draw_circle(c + Vector2(-k * 0.45, -k * 0.2), k * 0.52, col)
				ci.draw_circle(c + Vector2(k * 0.45, -k * 0.2), k * 0.52, col)
				ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-k * 0.95, -k * 0.05), c + Vector2(k * 0.95, -k * 0.05), c + Vector2(0, k * 0.95)]), col)
		"rainbow":
			var half := PackedVector2Array()
			for i in 25:
				var ang := PI + i * PI / 24.0
				half.append(c + Vector2(0, r * 0.3) + Vector2(cos(ang), sin(ang)) * (r + e))
			half.append(c + Vector2(r + e, r * 0.3 + e))
			half.append(c + Vector2(-r - e, r * 0.3 + e))
			ci.draw_colored_polygon(half, edge)
			var cols := ["ff6b6b", "ffa94d", "ffd43b", "69db7c", "4dabf7", "9775fa"]
			for i in cols.size():
				ci.draw_arc(c + Vector2(0, r * 0.3), r * (0.95 - i * 0.12), PI, TAU, 24, Color(Color(cols[i]), a), r * 0.12, true)
		"flower":
			for pass_i in 2:
				var k := r + (e if pass_i == 0 else 0.0)
				for i in 5:
					var ang := i * TAU / 5.0 - PI / 2.0
					ci.draw_circle(c + Vector2(cos(ang), sin(ang)) * k * 0.5, k * 0.42, edge if pass_i == 0 else Color(1.0, 0.55, 0.78, a))
			ci.draw_circle(c, r * 0.32, Color(1.0, 0.84, 0.25, a))
		"bolt":
			var pts := PackedVector2Array([Vector2(0.15, -1), Vector2(-0.55, 0.12), Vector2(-0.05, 0.12), Vector2(-0.25, 1), Vector2(0.6, -0.2), Vector2(0.08, -0.2), Vector2(0.4, -1)])
			var big := PackedVector2Array()
			var small := PackedVector2Array()
			for p in pts:
				big.append(c + p * (r + e))
				small.append(c + p * r)
			ci.draw_colored_polygon(big, edge)
			ci.draw_colored_polygon(small, Color(1.0, 0.85, 0.15, a))
		"smiley", "sun":
			if kind == "sun":
				ci.draw_colored_polygon(_star_points(c, r + e, r * 0.75, 10), edge)
				ci.draw_colored_polygon(_star_points(c, r, r * 0.72, 10), Color(1.0, 0.66, 0.2, a))
				ci.draw_circle(c, r * 0.62, Color(1.0, 0.86, 0.25, a))
			else:
				ci.draw_circle(c, r + e, edge)
				ci.draw_circle(c, r, Color(1.0, 0.86, 0.25, a))
			var fr := r * (0.62 if kind == "sun" else 1.0)
			ci.draw_circle(c + Vector2(-fr * 0.33, -fr * 0.18), fr * 0.12, ink)
			ci.draw_circle(c + Vector2(fr * 0.33, -fr * 0.18), fr * 0.12, ink)
			ci.draw_arc(c + Vector2(0, fr * 0.05), fr * 0.45, 0.3, PI - 0.3, 12, ink, maxf(2.0, fr * 0.1), true)
		"moon":
			ci.draw_circle(c, r + e, edge)
			ci.draw_circle(c, r, Color(0.98, 0.9, 0.45, a))
			ci.draw_circle(c + Vector2(r * 0.42, -r * 0.25), r * 0.78, edge)
		"note":
			ci.draw_circle(c, r + e, edge)
			ci.draw_circle(c, r, Color(0.6, 0.45, 1.0, a))
			ci.draw_circle(c + Vector2(-r * 0.2, r * 0.35), r * 0.24, Color(1, 1, 1, a))
			ci.draw_line(c + Vector2(r * 0.02, r * 0.35), c + Vector2(r * 0.02, -r * 0.55), Color(1, 1, 1, a), maxf(2.0, r * 0.1))
			ci.draw_line(c + Vector2(r * 0.02, -r * 0.55), c + Vector2(r * 0.42, -r * 0.3), Color(1, 1, 1, a), maxf(2.0, r * 0.1))
		"paw":
			ci.draw_circle(c, r + e, edge)
			ci.draw_circle(c, r, Color(0.45, 0.75, 1.0, a))
			var pad := Color(1, 1, 1, a)
			ci.draw_circle(c + Vector2(0, r * 0.25), r * 0.32, pad)
			for p in [Vector2(-0.45, -0.2), Vector2(-0.16, -0.5), Vector2(0.16, -0.5), Vector2(0.45, -0.2)]:
				ci.draw_circle(c + p * r, r * 0.14, pad)
		_:
			ci.draw_circle(c, r + e, edge)
			ci.draw_circle(c, r, Color(0.5, 0.8, 0.5, a))

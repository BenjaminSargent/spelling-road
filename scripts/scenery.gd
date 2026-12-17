class_name Scenery
extends Control
## One scene's scenery, drawn in layers that slide at different speeds so the far ones
## feel far away: a sky colour, clouds, mountains, hills, trees, bushes. Each scene lives in
## assets/scenes/<id>/ with a scene.json:
##   name     - shown nowhere yet, for us
##   sky      - [top colour, bottom colour]
##   weather  - snow, leaves, petals, bubbles, sparkles or "" (little things drifting by)
##   layers   - back to front. {"clouds": "#colour", speed, drift} draws puffy clouds.
##              A picture layer: file, speed (1 = moves with the road),
##              bottom (px above the road's top edge), height (px on screen), drift (px a
##              second it slides even when parked, for clouds). Or a ground fill:
##              {"ground": "#colour", "height": px above the road}.
##   props    - the things by the road she can tap: file, action (hop, spin, wiggle, grow,
##              fly), burst (what pops out: snow, hearts, stars, notes, bubbles, leaves,
##              sparkles, letters), say (what Biscuit says), scale.
## While a new scene drives in, its Scenery is drawn over the old one with a soft edge that
## slides from right to left (`edge`, in screen widths).

const SOFT := 0.12
const MASK := """
shader_type canvas_item;
uniform float edge = 2.0;
uniform float soft = 0.12;
void fragment() {
	COLOR.a *= smoothstep(edge - soft, edge + soft, SCREEN_UV.x);
}
"""

static var _shader: Shader

var road: Road
var id := ""
var scene: Dictionary = {}
var _tex := {}


static func scene_ids() -> Array:
	var f := FileAccess.open("res://assets/scenes/index.json", FileAccess.READ)
	if f == null:
		return []
	return JSON.parse_string(f.get_as_text()).get("scenes", [])


static func load_scene(scene_id: String) -> Dictionary:
	var f := FileAccess.open("res://assets/scenes/%s/scene.json" % scene_id, FileAccess.READ)
	if f == null:
		return {}
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	d["id"] = scene_id
	return d


static func texture(scene_id: String, file: String) -> Texture2D:
	var p := "res://assets/scenes/%s/%s" % [scene_id, file]
	return load(p) if ResourceLoader.exists(p) else null


static func make(r: Road, scene_id: String) -> Scenery:
	var s := Scenery.new()
	s.road = r
	s.id = scene_id
	s.scene = load_scene(scene_id)
	s.show_behind_parent = true
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for l in s.scene.get("layers", []):
		if l.has("file"):
			var t := texture(scene_id, l.file)
			if t:
				s._tex[l.file] = Road._mirrored(t)
	return s


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


## Starts hidden behind a soft edge just off the right side of the screen.
func begin_reveal() -> void:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = MASK
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("soft", SOFT)
	material = m
	set_edge(1.0 + SOFT)


func set_edge(e: float) -> void:
	if material:
		(material as ShaderMaterial).set_shader_parameter("edge", e)


func end_reveal() -> void:
	material = null


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	var sky: Array = scene.get("sky", ["#9fd8f5", "#e4f6ff"])
	var top := Color(sky[0])
	var bottom := Color(sky[1])
	var road_top := road.road_top()
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, road_top), Vector2(0, road_top)]),
		PackedColorArray([top, top, bottom, bottom]))
	for l in scene.get("layers", []):
		if l.has("clouds"):
			_draw_clouds(l)
			continue
		if l.has("ground"):
			var h: float = l.get("height", 120)
			draw_rect(Rect2(0, road_top - h, size.x, h + 2), Color(l.ground))
			continue
		var t: Texture2D = _tex.get(l.get("file", ""))
		if t == null:
			continue
		var h: float = l.get("height", 120)
		var tw := t.get_width() * h / t.get_height()
		var off := fposmod(road.scroll * float(l.get("speed", 0.5)) + road.t * float(l.get("drift", 0.0)), tw)
		var y := road_top - float(l.get("bottom", 0)) - h
		var x := -off
		while x < size.x:
			draw_texture_rect(t, Rect2(x, y, tw + 1, h), false)
			x += tw


## Puffy clouds made of circles: a soft shadow underneath, then the white puffs.
func _draw_clouds(l: Dictionary) -> void:
	var col := Color(l.clouds)
	var shade := col.darkened(0.08)
	var span := 1400.0
	var off := fposmod(road.scroll * float(l.get("speed", 0.03)) + road.t * float(l.get("drift", 8.0)), span)
	var seed_rng := RandomNumberGenerator.new()
	seed_rng.seed = hash(id)
	var clouds := []
	for i in 6:
		clouds.append({"x": i * span / 6.0 + seed_rng.randf_range(-60, 60), "y": seed_rng.randf_range(130, 290),
			"w": seed_rng.randf_range(70, 120)})
	for c in clouds:
		for rep in 2:
			var cx: float = c.x - off + rep * span
			if cx < -250 or cx > size.x + 250:
				continue
			var w: float = c.w
			var y: float = c.y
			var puffs := [Vector2(-0.38, 0.05), Vector2(-0.12, -0.18), Vector2(0.16, -0.12), Vector2(0.38, 0.06), Vector2(0.0, 0.08)]
			var radii := [0.24, 0.32, 0.28, 0.22, 0.3]
			for k in puffs.size():
				draw_circle(Vector2(cx, y) + puffs[k] * w + Vector2(0, w * 0.06), radii[k] * w, shade)
			for k in puffs.size():
				draw_circle(Vector2(cx, y) + puffs[k] * w, radii[k] * w, col)

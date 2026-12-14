extends Control

const AnglerArt = preload("res://scripts/gameplay/angler_art.gd")
const FRAME_SIZE: Vector2 = Vector2(960.0, 540.0)
const HORIZON: float = 228.0
const SUN: Vector2 = Vector2(620.0, 177.0)
const ANGLER: Vector2 = Vector2(307.0, 404.0)
const FOAM: Color = Color("#f5d9ab")
const COAST: PackedVector2Array = [
	Vector2(-45.0, 274.0), Vector2(77.0, 296.0), Vector2(191.0, 334.0),
	Vector2(278.0, 375.0), Vector2(411.0, 412.0), Vector2(537.0, 481.0),
	Vector2(687.0, 559.0), Vector2(830.0, 611.0),
]

var _shore: PackedVector2Array
var _glints: PackedVector3Array
var _shells: PackedVector2Array
var _elapsed: float = 0.0
var _angler: AnglerArt


func _ready() -> void:
	var curve: Curve2D = Curve2D.new()
	curve.bake_interval = 5.0
	for index: int in COAST.size():
		var prior: Vector2 = COAST[maxi(0, index - 1)]
		var next: Vector2 = COAST[mini(COAST.size() - 1, index + 1)]
		var tangent: Vector2 = (next - prior) * 0.18
		curve.add_point(COAST[index], -tangent, tangent)
	_shore = curve.get_baked_points()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261130
	for index: int in 185:
		var depth: float = rng.randf()
		_glints.append(Vector3(rng.randf_range(0.0, FRAME_SIZE.x), HORIZON + 4.0 + pow(depth, 1.9) * 303.0, rng.randf()))
	for index: int in 35:
		var x: float = rng.randf_range(12.0, 600.0)
		_shells.append(Vector2(x, rng.randf_range(350.0 + x * 0.30, 550.0)))
	_angler = AnglerArt.new()
	add_child(_angler)
	move_child(_angler, 0)
	resized.connect(_place_angler)
	_place_angler()


func show_at(seconds: float) -> void:
	_elapsed = seconds
	_angler.look_out_to_sea(seconds)
	queue_redraw()


func _place_angler() -> void:
	var frame_scale: Vector2 = size / FRAME_SIZE
	_angler.position = ANGLER * frame_scale
	_angler.scale = Vector2.ONE * minf(frame_scale.x, frame_scale.y) * 3.45
	_angler.modulate = Color("#f2b4a4")
	queue_redraw()


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	draw_set_transform(Vector2.ZERO, 0.0, size / FRAME_SIZE)
	var evening: float = smoothstep(0.0, 12.0, _elapsed)
	var sun: Vector2 = SUN + Vector2(0.0, evening * 38.0)
	var upper_sky: Color = Color("#403262").lerp(Color("#222746"), evening)
	var mid_sky: Color = Color("#b15872").lerp(Color("#794773"), evening)
	var horizon_light: Color = Color("#ffcf84").lerp(Color("#ff9966"), evening)
	_gradient(0.0, 111.0, upper_sky, mid_sky)
	_gradient(111.0, HORIZON + 1.0, mid_sky, horizon_light)
	_glow(sun, Vector2(250, 208), Color("#ff9e45ac"))
	draw_circle(sun, 42.0, Color("#fff2b8"), true, -1.0, true)
	_draw_cloud(Vector2(109, 103), 1.12, 0.1)
	_draw_cloud(Vector2(406, 132), 0.64, 0.54)
	_draw_cloud(Vector2(834, 91), 0.81, 0.34)
	_draw_cloud(Vector2(751, 178), 0.57, 0.7)

	_gradient(HORIZON, 279.0, Color("#db8880"), Color("#666783"))
	_gradient(279.0, FRAME_SIZE.y, Color("#666783"), Color("#103747"))
	_draw_water(sun, evening)
	draw_colored_polygon([Vector2(-4, 231), Vector2(-4, 164), Vector2(52, 167), Vector2(124, 194),
		Vector2(168, 199), Vector2(216, 219), Vector2(293, 228), Vector2(307, 232)], Color("#58465e"))
	draw_colored_polygon([Vector2(-4, 243), Vector2(-4, 179), Vector2(41, 186), Vector2(105, 208),
		Vector2(149, 213), Vector2(186, 226), Vector2(252, 234), Vector2(284, 244)], Color("#374a58"))
	draw_colored_polygon([Vector2(824, 229), Vector2(864, 221), Vector2(895, 225), Vector2(929, 212),
		Vector2(960, 211), Vector2(960, 230)], Color("#67546b"))
	_draw_headland(evening)
	_draw_coast()
	_draw_shadow(sun)
	_draw_gull(Vector2(485, 126) + Vector2(_elapsed * 12.0, 4.0 * sin(_elapsed * 0.8)), 0.83, 0.0)
	_draw_gull(Vector2(444, 143) + Vector2(_elapsed * 11.0, 5.0 * sin(_elapsed * 0.5)), 0.55, 1.2)


func _gradient(top: float, bottom: float, upper: Color, lower: Color) -> void:
	draw_polygon([Vector2(0, top), Vector2(FRAME_SIZE.x, top), Vector2(FRAME_SIZE.x, bottom), Vector2(0, bottom)],
		[upper, upper, lower, lower])


func _draw_cloud(origin: Vector2, scale_factor: float, offset: float) -> void:
	var outline: PackedVector2Array = []
	for point: Vector2 in [Vector2(-95, 3), Vector2(-61, -4), Vector2(-31, -6), Vector2(-12, -17),
		Vector2(13, -20), Vector2(43, -8), Vector2(69, -6), Vector2(99, 4), Vector2(60, 9),
		Vector2(18, 12), Vector2(-50, 11)]:
		outline.append(origin + point * scale_factor + Vector2(_elapsed * (1.0 + offset), 0.0))
	draw_colored_polygon(outline, Color("#9f657d").lerp(Color("#e98f83"), offset))
	draw_polyline(outline.slice(7, 11), Color("#f1a1859c"), 2.0 * scale_factor, true)


func _glow(center: Vector2, radii: Vector2, tint: Color, lower_only: bool = false) -> void:
	var edge: Color = Color(tint, 0.0)
	for wedge: int in range(32 if lower_only else 64):
		var a: Vector2 = center + Vector2.from_angle(TAU * wedge / 64.0) * radii
		var b: Vector2 = center + Vector2.from_angle(TAU * (wedge + 1) / 64.0) * radii
		draw_polygon([center, a, b], [tint, edge, edge])


func _draw_water(sun: Vector2, evening: float) -> void:
	draw_line(Vector2(288, HORIZON), Vector2(830, HORIZON), Color("#ffc789"), 1.5, true)
	# A broad wash under the broken highlights keeps the path of light continuous.
	_glow(Vector2(sun.x, HORIZON), Vector2(180, 305), Color("#ffae579f"), true)
	for glint: Vector3 in _glints:
		var depth: float = (glint.y - HORIZON) / (FRAME_SIZE.y - HORIZON)
		var swell: float = sin(_elapsed * (1.4 + depth) + glint.x * 0.04 + glint.y * 0.07)
		var center: Vector2 = Vector2(glint.x + 7.0 * depth * swell, glint.y + 2.0 * swell * depth)
		var length: float = lerpf(5.0, 72.0, depth) * lerpf(0.5, 1.2, glint.z)
		var reflected: float = 1.0 - smoothstep(14.0, lerpf(48.0, 190.0, depth), absf(center.x - sun.x))
		var tint: Color = Color("#86a6a4").lerp(Color("#ffd293"), reflected)
		tint.a = (0.14 + 0.53 * reflected) * (0.72 + swell * 0.28)
		draw_line(center - Vector2(length * 0.5, 0.0), center + Vector2(length * 0.5, 0.0), tint, 1.0 + 1.8 * depth, true)
	for index: int in 48:
		var depth: float = float(index) / 48.0
		var x: float = sun.x + sin(index * 2.5 + _elapsed * 1.45) * lerpf(7.0, 59.0, depth)
		var y: float = HORIZON + 4.0 + depth * depth * 252.0 + depth * sin(_elapsed * 1.1 + index) * 2.2
		var width: float = lerpf(37.0, 94.0, depth) * (0.63 + 0.37 * sin(index * 4.31 + _elapsed * 0.7))
		var shine: Color = Color("#ffefaa")
		shine.a = (1.0 - depth * 0.82) * (0.93 - evening * 0.2)
		var crest: float = lerpf(1.1, 3.5, depth)
		var split: float = x + width * sin(index * 2.2 + _elapsed * 0.6) * 0.56
		draw_line(Vector2(x - width, y), Vector2(split, y), shine, crest, true)
		draw_line(Vector2(split + width * 0.22, y + crest), Vector2(x + width, y + crest), shine, crest * 0.65, true)


func _draw_headland(evening: float) -> void:
	# A few windows come on along the distant ridge as daylight recedes.
	for index: int in 23:
		var x: float = float(index * 8)
		var y: float = 196.0 + x * 0.21 + 4.0 * sin(index * 1.25)
		var height: float = 5.0 + 3.0 * cos(index * 2.9)
		draw_rect(Rect2(x, y - height, 8, height + 4.0), Color("#374a58"))
		var light: float = smoothstep(0.02 * index, 0.42 + 0.02 * index, evening)
		draw_rect(Rect2(x + 3, y + 1 - height, 2.5, 1.6), Color(FOAM, light * 0.76))


func _draw_shadow(sun: Vector2) -> void:
	var left: Vector2 = _angler.transform * _angler.heel_contact(true) * FRAME_SIZE / size
	var right: Vector2 = _angler.transform * _angler.heel_contact(false) * FRAME_SIZE / size
	var contact: Vector2 = (left + right) * 0.5
	var away: Vector2 = sun.direction_to(contact)
	var reach: Vector2 = away * 151.0
	var edge: Vector2 = Vector2(13, 0)
	var shade: Color = Color("#39243fc2")
	var fade: Color = Color("#39243f00")
	# One silhouette, with a notch of lit sand between the heels.
	draw_polygon([left - edge, left + edge, contact + away * 12.0, right - edge, right + edge,
		contact + reach + Vector2(56, 0), contact + reach - Vector2(56, 0)],
		[shade, shade, shade, shade, shade, fade, fade])


func _surge(x: float) -> float:
	return 6.5 * sin(_elapsed * 1.35 - x * 0.015) + 2.1 * sin(x * 0.048 + _elapsed)


func _draw_coast() -> void:
	_coast_band(-37.0, Color("#659ca763"), 0.45)
	_coast_band(-15.0, Color("#c0a3a283"), 0.8)
	_coast_band(0.0, Color("#b26f69"), 1.0)
	_coast_band(19.0, Color("#dd976f"), 0.15)
	_coast_band(58.0, Color("#a86159"))
	_coast_band(105.0, Color("#684559"))
	for index: int in range(0, _shore.size() - 1):
		var a: Vector2 = _shore[index]
		var b: Vector2 = _shore[index + 1]
		var light: float = 0.55 + 0.31 * sin(a.x * 0.073 + _elapsed * 1.4)
		a.y += _surge(a.x)
		b.y += _surge(b.x)
		draw_line(a, b, Color(FOAM, light), 1.0 + 2.8 * light, true)
		if light > 0.46:
			draw_line(a - Vector2(0, 7), b - Vector2(0, 7), Color(FOAM, light * 0.43), 1.4, true)
	for point: Vector2 in _shells:
		draw_line(point, point + Vector2(3.4, 0.9), Color("#edb7876e"), 1.6, true)
	for point: Vector2 in [Vector2(39, 454), Vector2(77, 487), Vector2(118, 440), Vector2(217, 483), Vector2(452, 530)]:
		_draw_grass(point)
	var tracks: PackedVector2Array = [Vector2(291, 477), Vector2(270, 479), Vector2(261, 498), Vector2(238, 501), Vector2(222, 521)]
	for track: Vector2 in tracks:
		draw_line(track, track + Vector2(8, -7), Color("#422d4785"), 6.0, true)


func _coast_band(offset: float, tint: Color, swell: float = 0.0) -> void:
	var points: PackedVector2Array = []
	for point: Vector2 in _shore:
		points.append(point + Vector2(0, offset + _surge(point.x) * swell))
	points.append(Vector2(835, 800))
	points.append(Vector2(-45, 800))
	draw_colored_polygon(points, tint)


func _draw_grass(base: Vector2) -> void:
	for blade: int in 5:
		var direction: float = blade - 2.0
		var sway: float = sin(_elapsed * 2.8 + base.x * 0.05) * 2.0
		draw_polyline([base, base + Vector2(direction * 3.2, -7.0),
			base + Vector2(direction * 6.0 + sway, -14.0 + absf(direction) * 2.8)], Color("#4d514e"), 1.65, true)


func _draw_gull(center: Vector2, scale_factor: float, offset: float) -> void:
	var flap: float = sin(_elapsed * 2.4 + offset) * 2.1
	draw_polyline([center + Vector2(-12, 1 + flap) * scale_factor,
		center + Vector2(-5, -2) * scale_factor, center + Vector2(0, 1) * scale_factor,
		center + Vector2(5, -2) * scale_factor, center + Vector2(11, flap) * scale_factor],
		Color("#514250"), 1.4, true)

extends Control

const START_ANGLE: float = -PI * 0.5
const RADIUS: float = 44.0
const CREAM: Color = Color("#fff2ce")
const INK: Color = Color("#102f36")
const MISS: Color = Color("#ff916c")
const SUCCESS: Color = Color("#50df8d")
const GOLD: Color = Color("#ffcd64")
const ICE: Color = Color("#99e6ff")

var _progress: float
var _zone: Vector2
var _showing_result: bool
var _secured: bool
var _stage: int
var _checks: int
var _retry: bool
var _age: float
var _accent: Color

@onready var _title: Label = $Title
@onready var _cue: Label = $Cue
@onready var _guard: Label = $Guard


func update_timing(rod: FishingRod, guard_used: bool) -> void:
	_progress = rod.fish_timing_progress()
	_zone = rod.fish_timing_zone()
	if not visible or _showing_result or _stage != rod.fish_timing_stage or _retry != guard_used:
		_age = 0.0
		_showing_result = false
		_stage = rod.fish_timing_stage
		_checks = rod.fish_timing_checks
		_retry = guard_used
		_accent = GOLD if _checks == 3 else (ICE if _checks == 2 else CREAM)
		_title.text = "%d/%d" % [_stage, _checks] if _checks > 1 else "Fish on!"
		_title.add_theme_color_override("font_color", _accent if _stage == _checks else CREAM)
		_cue.text = "Click or press Space in the green arc"
		_guard.visible = guard_used or rod.fish_timing_saves_left > 0
		_guard.text = "Slip guard used · try again" if guard_used else "Slip guard ready"
	queue_redraw()


func show_result(secured: bool) -> void:
	_showing_result = true
	_secured = secured
	_age = 0.0
	_title.text = "Fish secured" if secured else "Fish slipped away"
	_title.add_theme_color_override("font_color", CREAM)
	_cue.text = "Click to reel in" if secured else "Cast again"
	_guard.hide()
	show()
	queue_redraw()


func _process(delta: float) -> void:
	if visible and _age < 0.65:
		_age += delta
		queue_redraw()


func _draw() -> void:
	var center: Vector2 = Vector2(size.x * 0.5, 57.0)
	if _showing_result:
		_draw_result(center)
		return
	# Only the outer trim moves. The playable track is full size from frame one.
	_burst(center, _accent, 6 + _stage * 4, 58.0, 0.34)
	draw_circle(center, 58.0, INK, true, -1.0, true)
	for i: int in _checks:
		var start: float = START_ANGLE + TAU * i / _checks
		var gap: float = 0.045 if _checks > 1 else 0.0
		var color: Color = _accent if i < _stage else Color("#486369")
		draw_arc(center, 56.0, start + gap, start + TAU / _checks - gap, 72, color, 2.5, true)
	draw_arc(center, RADIUS, 0.0, TAU, 80, Color("#99464a"), 9.0, true)
	var from: float = START_ANGLE + _zone.x * TAU
	var to: float = START_ANGLE + _zone.y * TAU
	draw_arc(center, RADIUS, from, to, 32, SUCCESS, 13.0, true)
	for angle: float in [from, to]:
		var direction: Vector2 = Vector2.from_angle(angle)
		draw_line(center + direction * 35.0, center + direction * 53.0, CREAM, 2.0, true)
	if _checks == 3:
		_crown(center + Vector2(0, -17))
		for i: int in _stage:
			draw_circle(center + Vector2((i - 0.5 * (_stage - 1)) * 9, 17), 2.4, GOLD, true, -1.0, true)
	var marker: Vector2 = center + Vector2.from_angle(START_ANGLE + _progress * TAU) * RADIUS
	draw_circle(marker, 8.5, INK, true, -1.0, true)
	draw_circle(marker, 5.5, Color.WHITE, true, -1.0, true)


func _crown(at: Vector2) -> void:
	draw_set_transform(at)
	draw_colored_polygon([Vector2(-10,-5), Vector2(-4,0), Vector2(0,-7), Vector2(4,0),
		Vector2(10,-5), Vector2(8,4), Vector2(-8,4)], GOLD)
	draw_line(Vector2(-7,6), Vector2(7,6), CREAM, 1.4, true)
	draw_set_transform(Vector2.ZERO)


func _burst(center: Vector2, color: Color, rays: int, radius: float, duration: float) -> void:
	var t: float = minf(_age / duration, 1.0)
	if t >= 1.0:
		return
	for i: int in rays:
		var dir: Vector2 = Vector2.from_angle(TAU * (i + 0.5) / rays)
		var reach: float = 16.0 if i % 2 else 29.0
		var start: Vector2 = center + dir * (radius + reach * t)
		draw_line(start, start + dir * reach * 0.55 * (1.0 - t), Color(color, 1.0 - t), 2.5, true)


func _draw_result(center: Vector2) -> void:
	var trophy: bool = _secured and _checks == 3
	var color: Color = GOLD if trophy else (SUCCESS if _secured else MISS)
	var t: float = minf(_age / 0.32, 1.0)
	var badge: Vector2 = center - Vector2(0, 32)
	badge.y += sin(t * PI) * (-7.0 if _secured else 6.0)
	if _secured:
		_burst(badge, color, 24 if trophy else 12, 21.0, 0.64 if trophy else 0.36)
	var extent: Vector2 = Vector2(100, 17)
	draw_rect(Rect2(center - extent, extent * 2), INK)
	draw_line(center + Vector2(-99, 17), center + Vector2(99, 17), color, 3.0, true)
	draw_circle(badge, 21.0, INK, true, -1.0, true)
	draw_circle(badge, 18.0, color, false, 2.0, true)
	if trophy:
		_crown(badge)
	elif _secured:
		draw_polyline([badge + Vector2(-9,0), badge + Vector2(-2,7), badge + Vector2(10,-7)], color, 4.0, true)
	else:
		for x: int in [-7, 7]:
			draw_line(badge - Vector2(x,7), badge + Vector2(x,7), color, 3.5, true)

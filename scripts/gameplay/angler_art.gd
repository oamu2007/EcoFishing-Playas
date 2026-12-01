extends Node2D

const INK: Color = Color("#29363b")
const BOOT: Color = Color("#553b36")
const SOLE: Color = Color("#b16d4d")
const DENIM: Color = Color("#245967")
const DENIM_LIGHT: Color = Color("#40808b")
const JACKET: Color = Color("#dc8050")
const JACKET_LIGHT: Color = Color("#ffb274")
const JACKET_SHADE: Color = Color("#aa533d")
const SCARF: Color = Color("#fae3ac")
const SKIN: Color = Color("#bd7651")
const SKIN_LIGHT: Color = Color("#e6a77c")
const CAP: Color = Color("#e7ba5e")
const CAP_LIGHT: Color = Color("#ffda82")
const STRIDE: float = 52.0

var _facing: Vector2 = Vector2.RIGHT
var _grip: Vector2 = Vector2(8, -8)
var _motion_time: float = 0.0
var _stride_phase: float = 0.0
var _stride_amount: float = 0.0
var _effort: float = 0.0
var _with_rod: bool = false
var _looking_away: bool = false


func follow_player(delta: float, movement: Vector2, aim: Vector2, grip: Vector2, state: FishingRod.State) -> void:
	_motion_time += delta
	_stride_phase += movement.length() * TAU / STRIDE
	_stride_amount = move_toward(_stride_amount, 0.0 if movement.is_zero_approx() else 1.0, delta * 10.0)
	_facing = movement.normalized() if not movement.is_zero_approx() else aim
	_grip = grip
	_with_rod = true
	var pulling: bool = state == FishingRod.State.CASTING or state == FishingRod.State.RETRIEVING
	var effort: float = 0.0
	if pulling:
		effort = 1.0
	elif state == FishingRod.State.TIMING:
		effort = 0.45 + 0.22 * sin(_motion_time * 15.0)
	_effort = move_toward(_effort, effort, delta * 8.0)
	queue_redraw()


func look_out_to_sea(elapsed: float) -> void:
	_motion_time = elapsed
	_facing = Vector2.RIGHT
	_with_rod = false
	_looking_away = true
	queue_redraw()


func _draw() -> void:
	var side: float = -1.0 if _facing.x < -0.2 else 1.0
	var back: bool = _looking_away or _facing.y < -0.62
	var step: float = sin(_stride_phase) * _stride_amount
	var bob: float = -absf(cos(_stride_phase)) * _stride_amount * 2.2 + sin(_motion_time * 2.4) * 0.45
	var lean: float = side * (-_effort * 3.4 + _stride_amount * 1.4)
	var hip: Vector2 = Vector2(lean * 0.5, 3.0 + bob)
	var chest: Vector2 = Vector2(lean, bob)
	draw_set_transform(Vector2(0, 13), 0.0, Vector2(1.0, 0.31))
	draw_circle(Vector2.ZERO, 16.0, Color(0.19, 0.17, 0.15, 0.25), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	_draw_boot(hip + Vector2(-5, 1), Vector2(-5 + _facing.x * step * 6.0, 13.0 + _facing.y * step * 3.0 - maxf(0.0, step) * 3.0), side)
	_draw_boot(hip + Vector2(5, 1), Vector2(5 - _facing.x * step * 6.0, 13.0 - _facing.y * step * 3.0 - maxf(0.0, -step) * 3.0), side)

	var shoulder: Vector2 = chest + Vector2(-side * 8.0, -11.0)
	var free_hand: Vector2 = chest + Vector2(-side * 13.0 + step * 4.0, 0.0)
	var free_elbow: Vector2 = free_hand + Vector2(side * 2.0, -5.0)
	if _looking_away:
		free_hand = chest + Vector2(-9.0, 2.0)
		free_elbow = chest + Vector2(-15.0, -3.0)
	_draw_sleeve(shoulder, free_elbow, free_hand, JACKET_SHADE)

	draw_set_transform(chest, 0.0, Vector2(side, 1.0))
	_outline([Vector2(-11, -11), Vector2(-6, -16), Vector2(5, -16), Vector2(11, -11), Vector2(10, 4), Vector2(6, 7), Vector2(-8, 6), Vector2(-11, 2)], JACKET)
	draw_colored_polygon([Vector2(-10, -10), Vector2(-5, -13), Vector2(-4, 5), Vector2(-8, 4)], JACKET_SHADE)
	draw_line(Vector2(-7, 3), Vector2(8, 3), JACKET_LIGHT, 1.3, true)
	if back:
		_outline([Vector2(-5, -11), Vector2(5, -11), Vector2(7, -4), Vector2(4, 2), Vector2(-5, 2), Vector2(-8, -4)], DENIM)
		draw_line(Vector2(-5, -6), Vector2(5, -6), DENIM_LIGHT, 2.0, true)
		draw_circle(Vector2(0, -5), 1.2, SCARF, true, -1.0, true)
	else:
		draw_line(Vector2(2, -12), Vector2(1, 3), JACKET_SHADE, 1.4, true)
		draw_line(Vector2(-7, -3), Vector2(-3, -3), JACKET_LIGHT, 2.0, true)
	draw_line(Vector2(-6, -14), Vector2(5, -13), SCARF, 3.6, true)
	var flutter: float = sin(_motion_time * 4.0) * 1.4
	draw_colored_polygon([Vector2(-5, -14), Vector2(-7, -11), Vector2(-14, -9 + flutter), Vector2(-12, -14 + flutter)], SCARF)
	_draw_head(back)
	draw_set_transform(Vector2.ZERO)

	shoulder = chest + Vector2(side * 7.0, -10.0)
	var hand: Vector2 = _grip if _with_rod else chest + Vector2(side * 11.0, 1.0)
	var elbow: Vector2 = shoulder.lerp(hand, 0.45) + Vector2(side * (4.0 + _effort * 3.0), 5.0)
	if _looking_away:
		hand = chest + Vector2(10.0, 2.0)
		elbow = chest + Vector2(15.5, -3.0)
	_draw_sleeve(shoulder, elbow, hand, JACKET_LIGHT)


func _draw_boot(hip: Vector2, ankle: Vector2, side: float) -> void:
	draw_line(hip, ankle, INK, 8.0, true)
	draw_line(hip, ankle, DENIM, 5.5, true)
	draw_line(hip, hip.lerp(ankle, 0.55), DENIM_LIGHT, 2.5, true)
	var toe: Vector2 = ankle + Vector2(side * 3.3, 1.0)
	draw_line(ankle, toe, INK, 6.4, true)
	draw_line(ankle, toe, BOOT, 4.5, true)
	draw_line(ankle + Vector2(0, 2), toe + Vector2(0, 2), SOLE, 1.3, true)


func _draw_sleeve(shoulder: Vector2, elbow: Vector2, hand: Vector2, sleeve: Color) -> void:
	var cuff: Vector2 = elbow.lerp(hand, 0.72)
	var arm: PackedVector2Array = [shoulder, elbow, cuff]
	draw_polyline(arm, INK, 8.0, true)
	draw_circle(elbow, 3.9, INK, true, -1.0, true)
	draw_polyline(arm, sleeve, 5.4, true)
	draw_circle(elbow, 2.6, sleeve, true, -1.0, true)
	draw_circle(hand, 3.2, INK, true, -1.0, true)
	draw_circle(hand, 2.35, SKIN_LIGHT, true, -1.0, true)


func _draw_head(back: bool) -> void:
	draw_circle(Vector2(-7, -19), 5.4, INK, true, -1.0, true)
	draw_circle(Vector2(-9, -16), 3.0, INK, true, -1.0, true)
	_outline([Vector2(-8, -26), Vector2(5, -27), Vector2(8, -22), Vector2(10, -19), Vector2(7, -18), Vector2(6, -15), Vector2(1, -13), Vector2(-5, -15), Vector2(-8, -20)], SKIN)
	if back:
		draw_colored_polygon([Vector2(-8, -24), Vector2(8, -25), Vector2(7, -19), Vector2(4, -16), Vector2(-1, -15), Vector2(-7, -18)], INK)
	else:
		draw_circle(Vector2(-4, -20), 2.4, SKIN_LIGHT, true, -1.0, true)
		draw_line(Vector2(2, -16), Vector2(5, -17), SKIN_LIGHT, 1.5, true)
		draw_circle(Vector2(5, -21), 1.0, INK, true, -1.0, true)
	_outline([Vector2(-11, -25), Vector2(-9, -31), Vector2(-4, -34), Vector2(3, -34), Vector2(8, -30), Vector2(9, -26), Vector2(14, -25), Vector2(12, -23), Vector2(5, -23), Vector2(-6, -25)], CAP)
	draw_line(Vector2(-7, -29), Vector2(-3, -32), CAP_LIGHT, 1.9, true)
	draw_line(Vector2(-9, -26), Vector2(8, -26), DENIM, 2.0, true)
	draw_line(Vector2(8, -24.5), Vector2(12, -24.5), CAP_LIGHT, 1.15, true)


func _outline(points: PackedVector2Array, color: Color) -> void:
	draw_colored_polygon(points, color)
	points.append(points[0])
	draw_polyline(points, INK, 1.6, true)

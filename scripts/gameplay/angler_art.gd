extends Node2D

signal boot_landed(left: bool, contact: Vector2, direction: Vector2)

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
const STEP: float = 26.0

var _facing: Vector2 = Vector2.RIGHT
var _travel: Vector2 = Vector2.RIGHT
var _aim: Vector2 = Vector2.RIGHT
var _grip: Vector2 = Vector2(12, -8)
var _motion_time: float = 0.0
var _distance: float = STEP - 17.0
var _stride_amount: float = 0.0
var _effort: float = 0.0
var _brace: float = 0.0
var _looking_away: bool = false
var _fingers: Node2D


func advance_step(travel: Vector2) -> void:
	_travel = travel.normalized()
	_distance += travel.length()
	if _distance >= STEP * 2.0:
		_distance -= STEP * 2.0
		_land(true, _distance)
	elif _distance >= STEP and _distance - travel.length() < STEP:
		_land(false, _distance - STEP)


func _contact_span() -> float:
	# The view foreshortens steps along the beach.
	return lerpf(16.0, 10.0, absf(_travel.y))


func _land(left: bool, overshoot: float) -> void:
	var foot: Vector2 = _stance(left) + _travel * (_contact_span() * 0.5 - overshoot)
	boot_landed.emit(left, to_global(foot + Vector2(0, 2)), _travel)


func follow_player(delta: float, velocity: Vector2, rod: FishingRod) -> void:
	if not _fingers:
		_fingers = Node2D.new()
		_fingers.z_index = rod.z_index + 1
		add_child(_fingers)
		_fingers.draw.connect(_draw_fingers)
	_motion_time += delta
	_aim = rod.get_aim_direction()
	_grip = to_local(rod.get_grip_position())
	_fingers.position = _grip
	_fingers.rotation = _aim.angle()
	_fingers.queue_redraw()
	var moving: bool = not velocity.is_zero_approx()
	_stride_amount = move_toward(_stride_amount, 1.0 if moving else 0.0, delta * 14.0)
	var target: Vector2 = _travel if moving else rod.get_cast_direction()
	_facing = Vector2.from_angle(rotate_toward(_facing.angle(), target.angle(), delta * 21.0))
	_brace = move_toward(_brace, 1.0 if rod.is_active() else 0.0, delta * 10.0)
	var load_amount: float = 0.36 if rod.fish_secured else 0.0
	match rod.state:
		FishingRod.State.CASTING:
			load_amount = clampf(_aim.angle_to(target) * 1.6, -0.5, 1.0)
		FishingRod.State.TIMING:
			load_amount = 0.56 + 0.23 * sin(_motion_time * 15.0)
		FishingRod.State.RETRIEVING:
			load_amount = 0.8 + 0.18 * sin(_motion_time * 19.0)
	_effort = move_toward(_effort, load_amount, delta * 9.0)
	queue_redraw()


func look_out_to_sea(elapsed: float) -> void:
	_motion_time = elapsed
	_facing = Vector2.UP
	_travel = Vector2.UP
	_looking_away = true
	queue_redraw()


func _draw() -> void:
	var side: float = -1.0 if _facing.x < 0.0 else 1.0
	var back: bool = _facing.y < -0.62
	var phase: float = PI * _distance / STEP
	var bob: float = -absf(sin(phase)) * _stride_amount * 2.1 + sin(_motion_time * 2.4) * 0.45
	var lean: float = _travel.x * _stride_amount * 1.4 - _effort * 2.7
	if _looking_away:
		lean = 1.4 * smoothstep(1.2, 4.6, _motion_time)
		bob = sin(_motion_time * 1.65) * 0.38 + 0.9 * smoothstep(1.2, 4.6, _motion_time)
	var chest: Vector2 = Vector2(lean, bob)
	if not _looking_away:
		chest = chest.round()
	if not _looking_away:
		draw_set_transform(Vector2(0, 14), 0.0, Vector2(1.0, 0.26))
		draw_circle(Vector2.ZERO, 16.0, Color(0.19, 0.17, 0.15, 0.25))
		draw_set_transform(Vector2.ZERO)
	var left: Vector2 = _foot(true)
	var right: Vector2 = _foot(false)
	var left_far: bool = left.y < right.y if absf(_travel.y) > 0.5 else _travel.x >= 0.0
	_draw_boot(chest, left if left_far else right, left_far, true)
	_draw_boot(chest, right if left_far else left, not left_far, false)

	# The right shoulder turns with the chest, independently of the wrist.
	var arm_side: float = -_facing.y
	var across: Vector2 = Vector2(arm_side * 9.0, _facing.x * 2.0)
	var swing: float = sin(phase + 0.6) * _stride_amount
	var shoulder: Vector2 = chest + Vector2(0, -10) - across
	var hand: Vector2 = chest + Vector2(-arm_side * 13.0 - _facing.x * 9.0 + swing * 4.0, 1.5 - absf(swing))
	hand = hand.lerp(_grip - _aim * 7.0, _brace)
	var elbow: Vector2 = shoulder.lerp(hand, 0.55) + Vector2(-arm_side * 2.5, 4.0 * _brace)
	if back or _brace < 0.01:
		_draw_sleeve(shoulder, elbow, hand, JACKET_SHADE)

	var wrist: Vector2 = chest + Vector2(13, 1.5) if _looking_away else _grip
	var hidden_arm: bool = back and not _looking_away and wrist.x < chest.x + 5.0
	if hidden_arm:
		var far_shoulder: Vector2 = chest + Vector2(9, -10)
		_draw_sleeve(far_shoulder, far_shoulder.lerp(wrist, 0.5) + Vector2(4, 6), wrist, JACKET_SHADE)
	draw_set_transform(chest)
	_outline([Vector2(-11, -11), Vector2(-6, -16), Vector2(5, -16), Vector2(11, -11), Vector2(10, 4), Vector2(6, 7), Vector2(-8, 6), Vector2(-11, 2)], JACKET)
	draw_colored_polygon([Vector2(-10, -10), Vector2(-5, -13), Vector2(-4, 5), Vector2(-8, 4)], JACKET_SHADE)
	draw_line(Vector2(-7, 3), Vector2(8, 3), JACKET_LIGHT, 1.3, false)
	if back:
		_outline([Vector2(-5, -11), Vector2(5, -11), Vector2(7, -4), Vector2(4, 2), Vector2(-5, 2), Vector2(-8, -4)], DENIM)
		draw_line(Vector2(-5, -6), Vector2(5, -6), DENIM_LIGHT, 2.0, false)
		draw_colored_polygon([Vector2(-6,-8), Vector2(6,-8), Vector2(5,-5), Vector2(0,-3), Vector2(-6,-5)], DENIM_LIGHT)
		draw_line(Vector2(-4,0), Vector2(4,0), INK, 1.0)
		for x: float in [-4.0, 4.0]:
			draw_line(Vector2(x,-8), Vector2(x,-2), BOOT, 1.65)
			draw_rect(Rect2(x-0.85,-5,1.7,1.4), CAP_LIGHT)
		if _looking_away:
			draw_polyline([Vector2(-6,-8),Vector2(-4,-10),Vector2(4,-10),Vector2(6,-8)], Color("#84b5a8"), 0.6, false)
			draw_line(Vector2(-7,3), Vector2(7,3), JACKET_SHADE, 1.0)
			draw_polyline([Vector2(-6,-13),Vector2(-2,-11),Vector2(5,-12)], SCARF, 2.2, false)
	else:
		draw_line(Vector2(_facing.x * 5, -12), Vector2(_facing.x * 5, 3), JACKET_SHADE, 1.4, false)
		draw_line(Vector2(-7, -3), Vector2(-3, -3), JACKET_LIGHT, 2.0, false)
	draw_line(Vector2(-6, -14), Vector2(5, -13), SCARF, 3.6, false)
	draw_line(Vector2(-10,-12), Vector2(-6,-10), SCARF, 2.5)
	var flutter: float = sin(_motion_time * 3.0) * 1.25
	draw_colored_polygon([Vector2(-5, -14), Vector2(-7, -11), Vector2(-14, -9 + flutter), Vector2(-12, -14 + flutter)], SCARF)
	if _looking_away:
		draw_colored_polygon([Vector2(-6, -14), Vector2(-12, -13), Vector2(-21,-15 + flutter),
			Vector2(-18,-12 + flutter), Vector2(-20,-10 + flutter), Vector2(-11, -10), Vector2(-6, -12)], SCARF)
		draw_polyline([Vector2(-19,-14 + flutter), Vector2(-12,-12 + flutter), Vector2(-6,-13)], CAP_LIGHT, 0.85, false)
		draw_set_transform(chest + Vector2(1.7 * smoothstep(1.0, 4.0, _motion_time), 0), 0.045)
	elif absf(_facing.y) <= 0.62:
		draw_set_transform(chest, 0.0, Vector2(side, 1.0))
	_draw_head(back)
	draw_set_transform(Vector2.ZERO)

	if not back and _brace >= 0.01:
		_draw_sleeve(shoulder, elbow, hand, JACKET)
	shoulder = chest + Vector2(0, -10) + across
	hand = wrist
	elbow = shoulder.lerp(hand, 0.52) + Vector2(arm_side * 2.8 - _facing.x * 2.0, 6.7 - _brace)
	if _looking_away:
		shoulder = chest + Vector2(10, -10)
		elbow = chest + Vector2(13.5, -5)
	if not hidden_arm:
		_draw_sleeve(shoulder, elbow, hand, JACKET_LIGHT)
	if _looking_away:
		var rim: Color = Color("#fff2a6")
		draw_polyline([shoulder + Vector2(0, -3), elbow + Vector2(3, -1), hand + Vector2(3, 0)], rim, 0.85, false)
		draw_line(chest + Vector2(6, -12), chest + Vector2(10, -13), rim, 1.0, false)


func _stance(left: bool) -> Vector2:
	var lateral: Vector2 = Vector2(-_travel.y * 5.0, _travel.x * 1.8)
	return Vector2(0, 13 + absf(_travel.y)) + lateral * (-1.0 if left else 1.0)


func _foot(left: bool) -> Vector2:
	var t: float = fposmod(_distance + (0.0 if left else STEP), STEP * 2.0)
	var span: float = _contact_span()
	var swing: float = maxf(0.0, (t - span) / (STEP * 2.0 - span))
	# A constant world contact during stance, then a lifted recovery past the other boot.
	var reach: float = span * 0.5 - t
	if t > span:
		reach = span * (smoothstep(0.0, 1.0, swing) - 0.5)
	var rest: Vector2 = Vector2(-5 if left else 5, 13)
	if _travel.y > 0.5:
		rest.x *= -1.0
	var boot: Vector2 = _stance(left) + _travel * reach - Vector2(0, lerpf(4.2, 1.4, absf(_travel.y)) * sin(PI * swing))
	return rest.lerp(boot, _stride_amount)


func _draw_boot(chest: Vector2, ankle: Vector2, left: bool, far: bool) -> void:
	var side: float = -1.0 if left else 1.0
	var hip: Vector2 = chest + Vector2(lerpf(side * (-5.0 if _travel.y > 0.5 else 5.0), _stance(left).x, _stride_amount), 3)
	var planted: Vector2 = Vector2(_travel.x * 0.55 + signf(ankle.x) * 0.24, _travel.y * 0.85 + 0.12)
	var facing: Vector2 = planted.lerp(_travel, _stride_amount)
	var knee: Vector2 = hip.lerp(ankle, 0.5) + Vector2(facing.x * 2.8, facing.y * 1.3)
	var cloth: Color = DENIM.darkened(0.22) if far else DENIM_LIGHT
	_joint(hip, knee, ankle, cloth, 3.8)
	if _looking_away:
		_draw_rear_boot(ankle)
		return
	var toe: Vector2 = ankle + Vector2(facing.x * 4.3 + side * 0.85, 0.6 + facing.y * 2.1)
	_segment(ankle, toe, INK, 3.55)
	_segment(ankle, toe, BOOT, 2.45)
	if absf(facing.y) > 0.62:
		var heel: Vector2 = ankle + Vector2(0, 1.85 + maxf(facing.y, 0.0) * 2.6)
		draw_line(heel - Vector2(2.1, 0), heel + Vector2(2.1, 0), SOLE, 1.2, false)
	else:
		draw_line(ankle + Vector2(0, 2), toe + Vector2(0, 2), SOLE, 1.3, false)


func heel_contact(left: bool) -> Vector2:
	return _foot(left) + Vector2(0, 3.5)


func _draw_rear_boot(ankle: Vector2) -> void:
	# Only the knees follow the settling torso. Both heel blocks stay level.
	draw_set_transform(ankle)
	_outline([Vector2(-3.5, -3.6), Vector2(3.5, -3.6), Vector2(3.9, 1.4),
		Vector2(3.1, 3.2), Vector2(-3.1, 3.2), Vector2(-3.9, 1.4)], BOOT)
	draw_line(Vector2(-3.1, -2.9), Vector2(3.1, -2.9), SOLE, 1.0, false)
	draw_rect(Rect2(-0.8, -4.3, 1.6, 3.4), JACKET_SHADE)
	draw_line(Vector2(-3.3, 1.1), Vector2(3.3, 1.1), INK, 1.25, false)
	draw_line(Vector2(-3.1, 2.2), Vector2(3.1, 2.2), SOLE, 1.15, false)
	draw_line(Vector2(3.1, -2.5), Vector2(3.3, 0.3), JACKET_LIGHT, 0.65, false)
	draw_set_transform(Vector2.ZERO)


func _segment(a: Vector2, b: Vector2, tint: Color, radius: float) -> void:
	draw_line(a, b, tint, radius * 2.0, not _looking_away)
	draw_circle(a, radius, tint, true, -1.0, not _looking_away)
	draw_circle(b, radius, tint, true, -1.0, not _looking_away)


func _joint(a: Vector2, joint: Vector2, b: Vector2, tint: Color, radius: float) -> void:
	# Round caps keep acute bends from forming long miter spikes.
	for inset: float in [0.0, 1.15]:
		var color: Color = INK if inset == 0.0 else tint
		_segment(a, joint, color, radius - inset)
		_segment(joint, b, color, radius - inset)


func _draw_sleeve(shoulder: Vector2, elbow: Vector2, hand: Vector2, sleeve: Color) -> void:
	var axis: Vector2 = elbow.direction_to(hand)
	var cuff: Vector2 = hand - axis * minf(4.3, elbow.distance_to(hand) * 0.72)
	# One continuous ink edge around both bends, then a rolled canvas cuff.
	_joint(shoulder, elbow, cuff, sleeve, 4.35)
	_segment(shoulder + Vector2(0, -1), elbow, sleeve.lightened(0.14), 1.65)
	draw_set_transform(cuff, axis.angle())
	draw_rect(Rect2(-1.6, -3.7, 3.5, 7.4), INK)
	draw_rect(Rect2(-1.1, -2.85, 2.35, 5.7), SCARF)
	draw_set_transform(Vector2.ZERO)
	draw_circle(hand, 3.4, INK, true, -1.0, not _looking_away)
	draw_circle(hand, 2.35, SKIN_LIGHT, true, -1.0, not _looking_away)
	if _looking_away:
		draw_line(hand + Vector2(-1,1), hand + Vector2(1,0), SKIN, 0.7, false)
		draw_line(elbow + Vector2(-2,0), elbow + Vector2(0,-1), JACKET_SHADE, 0.75, false)


func _draw_fingers() -> void:
	_fingers.draw_circle(Vector2.ZERO, 3.85, INK, true, -1.0, not _looking_away)
	_fingers.draw_circle(Vector2.ZERO, 2.85, SKIN_LIGHT)
	_fingers.draw_line(Vector2(-1, 0), Vector2(1, 1), SKIN, 1.1, false)
	if _brace > 0.85:
		_fingers.draw_circle(Vector2(-7, 0), 2.5, SKIN_LIGHT)


func _draw_head(back: bool) -> void:
	if back or _facing.y > 0.62:
		_draw_centered_head(back)
		return
	draw_circle(Vector2(-7, -19), 5.4, INK)
	draw_circle(Vector2(-9, -16), 3.0, INK)
	_outline([Vector2(-8, -26), Vector2(5, -27), Vector2(8, -22), Vector2(10, -19), Vector2(7, -18), Vector2(6, -15), Vector2(1, -13), Vector2(-5, -15), Vector2(-8, -20)], SKIN)
	if back:
		draw_colored_polygon([Vector2(-8, -24), Vector2(8, -25), Vector2(7, -19), Vector2(4, -16), Vector2(-1, -15), Vector2(-7, -18)], INK)
	else:
		draw_circle(Vector2(-4, -20), 2.4, SKIN_LIGHT)
		draw_line(Vector2(2, -16), Vector2(5, -17), SKIN_LIGHT, 1.5, false)
		draw_circle(Vector2(5, -21), 1.0, INK)
	_outline([Vector2(-11, -25), Vector2(-9, -31), Vector2(-4, -34), Vector2(3, -34), Vector2(8, -30), Vector2(9, -26), Vector2(14, -25), Vector2(12, -23), Vector2(5, -23), Vector2(-6, -25)], CAP)
	draw_colored_polygon([Vector2(-10,-27), Vector2(-8,-31), Vector2(-3,-33), Vector2(-5,-27)], Color("#c08440"))
	draw_polyline([Vector2(-2,-33), Vector2(3,-33), Vector2(7,-30), Vector2(8,-27)], CAP_LIGHT, 1.8)
	draw_line(Vector2(1,-32), Vector2(3,-27), Color("#b37a40"), 1.0)
	draw_line(Vector2(-6,-23), Vector2(-6,-19), INK, 3.0)
	draw_line(Vector2(1,-18), Vector2(6,-19), SKIN_LIGHT, 1.6)
	draw_line(Vector2(-9, -26), Vector2(8, -26), DENIM, 2.0, false)
	draw_line(Vector2(8, -24.5), Vector2(12, -24.5), CAP_LIGHT, 1.15, false)


func _outline(points: PackedVector2Array, color: Color) -> void:
	draw_colored_polygon(points, color)
	points.append(points[0])
	draw_polyline(points, INK, 1.45, not _looking_away)


func _draw_centered_head(back: bool) -> void:
	_segment(Vector2(-4, -21), Vector2(4, -21), INK, 6.9)
	_segment(Vector2(-7, -19), Vector2(7, -19), SKIN, 2.1)
	if back:
		_segment(Vector2(-3, -21), Vector2(3, -21), INK, 6.2)
		draw_colored_polygon([Vector2(-9,-21),Vector2(-5,-18),Vector2(4,-17),Vector2(9,-21),
			Vector2(7,-15),Vector2(4,-16),Vector2(2,-13),Vector2(-4,-14),Vector2(-7,-16)], INK)
		if _looking_away:
			draw_colored_polygon([Vector2(-8,-22), Vector2(-4,-22), Vector2(-3,-19), Vector2(-4,-16), Vector2(-5,-19), Vector2(-6,-17)], Color("#43383e"))
			draw_colored_polygon([Vector2(2,-22),Vector2(8,-22),Vector2(7,-19),Vector2(5,-16),Vector2(6,-20),Vector2(3,-18)], Color("#513b40"))
			draw_polyline([Vector2(9,-22),Vector2(9,-19),Vector2(7,-16)], CAP_LIGHT, 0.75, false)
	else:
		draw_circle(Vector2(0, -20), 7.0, SKIN)
		for x: int in [-3, 3]:
			draw_circle(Vector2(x, -19), 1.1, INK)
		var mouth: Vector2 = Vector2(_facing.x * 4.0, -16)
		draw_line(mouth - Vector2(1.5, 0), mouth + Vector2(1.5, -0.5), SKIN_LIGHT, 1.3, false)
	_outline([Vector2(-10, -24), Vector2(-9, -30), Vector2(-4, -34), Vector2(4, -34),
		Vector2(9, -30), Vector2(10, -24), Vector2(0, -23)], CAP)
	draw_line(Vector2(4, -33), Vector2(8, -29), CAP_LIGHT, 1.7, false)
	_segment(Vector2(-9, -25), Vector2(9, -25), DENIM, 1.25)
	if back:
		draw_colored_polygon([Vector2(-9,-26), Vector2(-8,-30),Vector2(-4,-33),Vector2(-1,-33),Vector2(-4,-30),Vector2(-5,-26)], Color("#bd8046"))
		draw_line(Vector2(0, -33), Vector2(1, -26), Color("#bb823d"), 0.55, false)
		draw_polyline([Vector2(-2, -33.5), Vector2(4, -33.5), Vector2(8.6, -29.7), Vector2(9.3, -26)], Color("#fff1ae"), 1.25, false)
	if back:
		_segment(Vector2(-2, -25), Vector2(2, -25), SCARF, 0.95)
	else:
		_outline([Vector2(-9, -25), Vector2(9, -25), Vector2(7, -22), Vector2(-7, -22)], CAP_LIGHT)

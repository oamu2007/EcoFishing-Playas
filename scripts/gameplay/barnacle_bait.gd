extends Node2D

signal deployed
signal expired

const SaveData = preload("res://scripts/systems/save_data.gd")

@export_range(5.0, 120.0) var duration: float = 45.0
@export_range(1.0, 200.0) var sheephead_weight: float = 25.0

var remaining: float = 0.0
var _rod: FishingRod
var _shop: ShackShop


func initialize(rod: FishingRod, shop: ShackShop) -> void:
	_rod = rod
	_shop = shop
	hide()
	set_physics_process(false)


func throw_at(point: Vector2) -> bool:
	if not can_process() or remaining > 0.0 or _rod.input_locked or _rod.is_active():
		return false
	if not point.is_finite() or not _rod.invalid_target_reason(point).is_empty() or not _shop.spend_bait():
		return false
	_activate(point, duration)
	deployed.emit()
	return true


func _activate(point: Vector2, seconds: float) -> void:
	global_position = point
	remaining = seconds
	show()
	set_physics_process(true)
	queue_redraw()


func _physics_process(delta: float) -> void:
	remaining = maxf(0.0, remaining - delta)
	if remaining <= 0.0:
		hide()
		set_physics_process(false)
		expired.emit()
	else:
		queue_redraw()


func _draw() -> void:
	var elapsed: float = duration - remaining
	var pulse: float = fmod(elapsed, 1.8) / 1.8
	draw_arc(Vector2.ZERO, 11.0 + pulse * 18.0, 0.0, TAU, 40, Color(1.0, 0.85, 0.5, 0.7 * (1.0 - pulse)), 1.5, true)
	draw_arc(Vector2.ZERO, 12.0, -PI / 2, TAU * remaining / duration - PI / 2, 40, Color("#ffdc80"), 2.0, true)
	for index: int in 3:
		var shell: Vector2 = Vector2.from_angle(index * TAU / 3.0 + elapsed * 0.35) * 4.0
		draw_circle(shell, 4.7, Color("#493045"))
		draw_circle(shell, 3.6, Color("#ffaf77"))
		draw_circle(shell + Vector2.UP, 2.6, Color("#fff1c4"))
		draw_circle(shell + Vector2.UP, 1.4, Color("#803e46"))


func capture_state() -> Dictionary:
	return {"point": global_position, "remaining": remaining} if remaining > 0.0 else {}


func can_restore_state(data: Variant, installed: bool) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	return installed and SaveData.has_types(data, {"point": TYPE_VECTOR2, "remaining": TYPE_FLOAT}) and \
		SaveData.point_in(data.point, _rod.water_bounds) and data.remaining > 0.0 and \
		SaveData.number_in(data.remaining, 0.0, duration)


func restore_state(data: Dictionary) -> void:
	if not data.is_empty():
		_activate(data.point, data.remaining)

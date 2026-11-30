class_name TrashManager
extends Node2D

signal trash_arrived(item_id: int, pollution_points: int)
signal trash_spawned(item: OceanTrash)
signal trash_collected(item_id: int)
signal trash_intercepted(item: OceanTrash, sale_value: int)

const TRASH_SCENE: PackedScene = preload("res://scenes/gameplay/trash.tscn")
const SaveData = preload("res://scripts/systems/save_data.gd")

@export_range(0, 100) var initial_item_count: int = 6
@export_range(0, 100) var maximum_active_items: int = 12
@export var spawn_seed: int = 2026
@export var arrivals_enabled: bool = true
@export_range(0.1, 60.0) var arrival_interval: float = 8.0
@export_range(5.0, 150.0) var arrival_speed: float = 44.0
@export var offscreen_margin: float = 100.0
@export var starter_band: Vector2 = Vector2(110.0, 205.0)
@export_range(1.0, 20.0) var arrival_edge_clearance: float = 4.0
@export var minimum_spacing: float = 72.0
@export_range(8.0, 60.0) var item_catch_radius: float = 24.0
@export_range(1, 30) var pollution_per_item: int = 5
@export_range(1, 30) var trash_sale_value: int = 3

var items: Array[OceanTrash] = []
var _rod: FishingRod
var _shore_x: float
var _drift_limits: Vector2
var _safe_water: Rect2
var _stop_band: Vector2
var _net_x: float = -INF
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _arrival_fractions: Dictionary[OceanTrash, float] = {}
var _clock: float = 0.0
var _spawned_count: int = 0


func initialize(rod: FishingRod, shore_start: Vector2, shore_end: Vector2, spawn_initial: bool = true) -> void:
	if _rod != null:
		return
	_rod = rod
	_rng.seed = spawn_seed
	_shore_x = shore_start.x
	var margin: float = item_catch_radius + 8.0
	_safe_water = _rod.water_bounds.grow(-margin)
	_stop_band = _reachable_stop_band()
	var initial_band: Vector2 = Vector2(
		maxf(_stop_band.x, _shore_x + starter_band.x),
		minf(_stop_band.y, _shore_x + starter_band.y)
	)
	_drift_limits = Vector2(maxf(_safe_water.position.y, shore_start.y), minf(_safe_water.end.y, shore_end.y))
	if spawn_initial:
		for index: int in range(mini(initial_item_count, maximum_active_items)):
			_spawn(initial_band, false)


func _physics_process(delta: float) -> void:
	if _rod == null:
		return
	_update_arrival_stops()
	if not arrivals_enabled:
		return
	_clock += delta
	if _clock < arrival_interval:
		return
	_clock = fmod(_clock, arrival_interval)
	if is_finite(_net_x):
		# Reserve one transit slot even if settled debris fills the fishing area.
		if items.size() <= maximum_active_items:
			_add_item(Vector2(_net_x, _rng.randf_range(_drift_limits.x, _drift_limits.y)), true)
	else:
		_spawn(_stop_band, true)


func install_net(world_x: float) -> Vector2:
	_net_x = world_x
	for item: OceanTrash in items:
		if item.is_arriving and not item.hooked and item.global_position.x >= _net_x:
			_aim_at_net(item)
	return _drift_limits


func _reachable_stop_band() -> Vector2:
	return Vector2(
		maxf(_safe_water.position.x, _shore_x + _rod.minimum_cast_range),
		minf(_safe_water.end.x, _shore_x + _rod.maximum_cast_range - arrival_edge_clearance)
	)


func _update_arrival_stops() -> void:
	var next_band: Vector2 = _reachable_stop_band()
	var reach_changed: bool = next_band != _stop_band
	_stop_band = next_band
	for item: OceanTrash in _arrival_fractions.keys():
		if not item.is_arriving:
			_arrival_fractions.erase(item)
		elif reach_changed:
			var stop: Vector2 = item.drift_stop_position()
			var preferred_x: float = lerpf(next_band.x, next_band.y, _arrival_fractions[item])
			# Keep moving inward if the new preferred point is already behind the piece.
			stop.x = minf(preferred_x, item.global_position.x - arrival_edge_clearance)
			if stop.x >= next_band.x and _stop_is_clear(stop, item):
				item.retarget_arrival(stop.x)


func _spawn(band: Vector2, incoming: bool) -> void:
	if items.size() >= maximum_active_items or band.x > band.y or _drift_limits.x >= _drift_limits.y:
		return
	for attempt: int in range(40):
		var point: Vector2 = Vector2(_rng.randf_range(band.x, band.y), _rng.randf_range(_drift_limits.x, _drift_limits.y))
		if _stop_is_clear(point):
			_add_item(point, incoming)
			return


func _stop_is_clear(point: Vector2, moving_item: OceanTrash = null) -> bool:
	var spacing: float = maxf(minimum_spacing, item_catch_radius * 2.0 + 4.0)
	for item: OceanTrash in items:
		if item != moving_item and not item.hooked and point.distance_to(item.drift_stop_position()) < spacing:
			return false
	return true


func _add_item(point: Vector2, incoming: bool) -> void:
	var kind: OceanTrash.Kind = (_spawned_count % OceanTrash.Kind.size()) as OceanTrash.Kind
	var item: OceanTrash = _create_item(kind, pollution_per_item, trash_sale_value, _rng.randf_range(0.0, TAU))
	_spawned_count += 1
	var speed: float = _rng.randf_range(4.0, 8.0)
	if incoming:
		var entry_x: float = _rod.water_bounds.end.x + offscreen_margin
		var phase: float = PI if point.y < (_drift_limits.x + _drift_limits.y) * 0.5 else 0.0
		item.entered_water.connect(_on_item_arrived.bind(item))
		_arrival_fractions[item] = inverse_lerp(_stop_band.x, _stop_band.y, point.x) if _stop_band.x < _stop_band.y else 0.0
		item.configure_arrival(entry_x, point, arrival_speed, _rod.water_bounds.end.x, _drift_limits, speed, phase)
		if is_finite(_net_x):
			_aim_at_net(item)
	else:
		item.global_position = point
		item.configure_drift(_drift_limits, speed, _rng.randf_range(0.0, TAU))
		_on_item_arrived(item)
	trash_spawned.emit(item)


func _create_item(kind: OceanTrash.Kind, points: int, quote: int, bob_phase: float) -> OceanTrash:
	var item: OceanTrash = TRASH_SCENE.instantiate()
	item.kind = kind
	item.pollution_value = points
	item.sale_value = quote
	item.bob_phase = bob_phase
	item.catch_radius = item_catch_radius
	item.landed.connect(_on_item_landed)
	add_child(item)
	items.append(item)
	return item


func _on_item_arrived(item: OceanTrash) -> void:
	trash_arrived.emit(item.get_instance_id(), item.pollution_value)


func _on_item_landed(target: FishingTarget) -> void:
	_remove_item(target as OceanTrash)


func _aim_at_net(item: OceanTrash) -> void:
	_arrival_fractions.erase(item)
	item.set_interception_line(_net_x)
	item.interception_reached.connect(_on_interception_reached.bind(item), CONNECT_ONE_SHOT)


func _on_interception_reached(item: OceanTrash) -> void:
	if item.finish_interception():
		_remove_item(item)
		trash_intercepted.emit(item, item.sale_price())


func _remove_item(item: OceanTrash) -> void:
	items.erase(item)
	_arrival_fractions.erase(item)
	trash_collected.emit(item.get_instance_id())


func capture_state() -> Dictionary:
	var records: Array[Dictionary] = []
	for item: OceanTrash in items:
		var record: Dictionary = item.capture_state()
		record.fraction = _arrival_fractions.get(item, 0.0)
		records.append(record)
	return {"clock": _clock, "rng": _rng.state, "count": _spawned_count, "band": _stop_band, "items": records}


func can_restore_state(data: Dictionary, net_installed: bool, net_x: float) -> bool:
	if not SaveData.has_types(data, {
		"clock": TYPE_FLOAT, "rng": TYPE_INT, "count": TYPE_INT, "band": TYPE_VECTOR2, "items": TYPE_ARRAY,
	}):
		return false
	if not SaveData.number_in(data.clock, 0.0, arrival_interval) or not SaveData.integer_in(data.count, data.items.size(), 0x7FFFFFFF):
		return false
	if data.items.size() > maximum_active_items + int(net_installed):
		return false
	var water: Rect2 = _rod.water_bounds.grow(1.0)
	var arrival_bounds: Rect2 = water
	arrival_bounds.size.x += offscreen_margin
	var band: Vector2 = data.band
	if not band.is_finite() or band.x < water.position.x or band.x > band.y or band.y > water.end.x:
		return false
	for item: Variant in data.items:
		if not item is Dictionary or not SaveData.has_types(item, {
			"id": TYPE_STRING_NAME, "position": TYPE_VECTOR2, "stop": TYPE_VECTOR2,
			"in_water": TYPE_BOOL, "arriving": TYPE_BOOL, "intercept": TYPE_BOOL,
			"points": TYPE_INT, "quote": TYPE_INT, "bob": TYPE_FLOAT, "elapsed": TYPE_FLOAT,
			"speed": TYPE_FLOAT, "center": TYPE_FLOAT, "amplitude": TYPE_FLOAT, "phase": TYPE_FLOAT,
			"fraction": TYPE_FLOAT,
		}):
			return false
		var point: Vector2 = item.position
		if not OceanTrash.KIND_IDS.has(item.id) or not SaveData.point_in(point, arrival_bounds):
			return false
		if not SaveData.integer_in(item.points, 1, PollutionSystem.MAX_FLOATING_POINTS) or not SaveData.integer_in(item.quote, 0, 100):
			return false
		if not SaveData.number_in(item.bob, 0.0, TAU + 0.001) or not SaveData.number_in(item.elapsed, 0.0, TAU + 0.001) or not SaveData.number_in(item.phase, 0.0, TAU + 0.001):
			return false
		if not SaveData.number_in(item.speed, 0.0, 20.0) or not SaveData.number_in(item.amplitude, 0.0, 80.0) or not SaveData.number_in(item.center, water.position.y, water.end.y):
			return false
		if not SaveData.number_in(item.fraction, -0.001, 1.001) or not Vector2(item.stop).is_finite():
			return false
		if item.in_water != (point.x <= _rod.water_bounds.end.x):
			return false
		if item.arriving:
			var stop: Vector2 = item.stop
			if not SaveData.point_in(stop, water) or not is_equal_approx(stop.y, point.y) or (not item.intercept and point.x < stop.x):
				return false
			if item.intercept != (net_installed and point.x >= net_x):
				return false
		elif not item.in_water or item.intercept:
			return false
	return true


func restore_state(data: Dictionary, net_x: float) -> Vector2:
	_clock = data.clock
	_rng.state = data.rng
	_spawned_count = data.count
	_stop_band = data.band
	_net_x = net_x
	for record: Dictionary in data.items:
		var kind: OceanTrash.Kind = OceanTrash.KIND_IDS.find(record.id) as OceanTrash.Kind
		var item: OceanTrash = _create_item(kind, record.points, record.quote, record.bob)
		item.restore_motion(record, _drift_limits, arrival_speed, _rod.water_bounds.end.x)
		if item.in_water:
			_on_item_arrived(item)
		else:
			item.entered_water.connect(_on_item_arrived.bind(item))
		if record.intercept:
			_aim_at_net(item)
		elif item.is_arriving:
			_arrival_fractions[item] = record.fraction
		trash_spawned.emit(item)
	return _drift_limits

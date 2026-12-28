extends Node2D

signal stepped(left_foot: bool)

# Huellas en la arena: aparecen al caminar y se desvanecen con el tiempo.

const LIFETIME: float = 8.0
const MAX_PRINTS: int = 80
const PRINT_COLOR: Color = Color(0.55, 0.45, 0.28)
const FOOT_SHAPE: Array[Vector2] = [
	Vector2(-5, 0), Vector2(-3, -2.5), Vector2(3, -2.5),
	Vector2(5, 0), Vector2(3, 2.5), Vector2(-3, 2.5),
]

var _prints: Array[Dictionary] = []


func _process(delta: float) -> void:
	for i: int in range(_prints.size() - 1, -1, -1):
		_prints[i]["age"] += delta
		if _prints[i]["age"] >= LIFETIME:
			_prints.remove_at(i)
	queue_redraw()


func place_print(left: bool, contact: Vector2, direction: Vector2) -> void:
	stepped.emit(left)
	_prints.append({
		"position": to_local(contact),
		"angle": direction.angle(),
		"age": 0.0,
	})
	if _prints.size() > MAX_PRINTS:
		_prints.remove_at(0)


func _draw() -> void:
	var shape: PackedVector2Array = PackedVector2Array(FOOT_SHAPE)
	for footprint: Dictionary in _prints:
		var age: float = footprint["age"]
		var color: Color = PRINT_COLOR
		color.a = 0.45 * (1.0 - age / LIFETIME)
		var print_position: Vector2 = footprint["position"]
		var print_angle: float = footprint["angle"]
		draw_set_transform(print_position, print_angle, Vector2.ONE)
		draw_colored_polygon(shape, color)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

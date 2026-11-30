extends RefCounted


static func has_types(data: Dictionary, fields: Dictionary) -> bool:
	for key: String in fields:
		if typeof(data.get(key)) != fields[key]:
			return false
	return true


static func number_in(value: float, minimum: float, maximum: float) -> bool:
	return is_finite(value) and value >= minimum and value <= maximum


static func integer_in(value: int, minimum: int, maximum: int) -> bool:
	return value >= minimum and value <= maximum


static func point_in(value: Vector2, bounds: Rect2) -> bool:
	return value.is_finite() and bounds.has_point(value)

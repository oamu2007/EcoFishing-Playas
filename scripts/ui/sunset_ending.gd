extends CanvasLayer

signal return_requested

const ShoreScript = preload("res://scripts/ui/sunset_shore.gd")

var _elapsed: float = 0.0

@onready var _shore: ShoreScript = %Shore
@onready var _shade: ColorRect = %Fade
@onready var _title: Label = %Title
@onready var _return: Button = %ReturnToPlay


func _ready() -> void:
	_return.pressed.connect(return_requested.emit)
	set_process(false)


func open() -> void:
	_elapsed = 0.0
	_shore.show_at(_elapsed)
	_shade.color.a = 1.0
	_title.modulate.a = 0.0
	_return.modulate.a = 0.0
	show()
	set_process(true)
	_return.grab_focus()


func dismiss() -> void:
	hide()
	set_process(false)


func _process(delta: float) -> void:
	_elapsed += delta
	_shore.show_at(_elapsed)
	_shade.color.a = 1.0 - smoothstep(0.0, 1.45, _elapsed)
	_title.modulate.a = smoothstep(1.3, 2.8, _elapsed) * (1.0 - smoothstep(5.0, 7.0, _elapsed))
	_return.modulate.a = smoothstep(0.4, 1.6, _elapsed)

extends CanvasLayer

signal slot_requested(slot: int)
signal back_requested

const SaveSlots = preload("res://scripts/systems/save_slots.gd")

var _saving: bool
var _confirm_load: bool
var _selected: int = -1
var _records: Array[Dictionary] = []
var _buttons: Array[Button] = []

@onready var _heading: Label = %Heading
@onready var _list: VBoxContainer = %Slots
@onready var _confirmation: Control = %Confirmation
@onready var _prompt: Label = %Prompt
@onready var _confirm: Button = %Confirm
@onready var _cancel: Button = %Cancel
@onready var _back: Button = %Back
@onready var _message: Label = %Message


func _ready() -> void:
	for slot: int in SaveSlots.SLOT_COUNT:
		var button: Button = Button.new()
		button.name = "Slot%d" % (slot + 1)
		button.custom_minimum_size.y = 63.0
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(_select_slot.bind(slot))
		_list.add_child(button)
		_buttons.append(button)
	_confirm.pressed.connect(_confirm_selection)
	_cancel.pressed.connect(_cancel_selection)
	_back.pressed.connect(back_requested.emit)


func open(records: Array[Dictionary], saving: bool, confirm_load: bool) -> void:
	_records = records
	_saving = saving
	_confirm_load = confirm_load
	_selected = -1
	_heading.text = "Save game" if saving else "Load game"
	_list.show()
	_confirmation.hide()
	_back.show()
	_message.hide()
	_refresh_slots()
	show()
	for button: Button in _buttons:
		if not button.disabled:
			button.grab_focus()
			return
	_back.grab_focus()


func go_back() -> void:
	if _selected >= 0:
		_cancel_selection()
	else:
		back_requested.emit()


func show_error(message: String) -> void:
	if _selected >= 0:
		_cancel_selection()
	_message.text = message
	_message.show()


func show_saved(slot: int, record: Dictionary) -> void:
	if _selected >= 0:
		_cancel_selection()
	_records[slot] = record
	_refresh_slots()
	_message.text = "Saved to slot %d." % (slot + 1)
	_message.show()
	_back.grab_focus()


func refresh_failed_slot(slot: int, record: Dictionary) -> void:
	_records[slot] = record
	_refresh_slots()
	show_error("Could not read slot %d. Choose another slot." % (slot + 1))
	_back.grab_focus()


func _refresh_slots() -> void:
	for slot: int in _buttons.size():
		var button: Button = _buttons[slot]
		var record: Dictionary = _records[slot]
		button.disabled = not _saving and record.status != SaveSlots.Status.OCCUPIED
		match record.status:
			SaveSlots.Status.OCCUPIED:
				var world: Dictionary = record.snapshot.world
				var cleanup: String = "Offshore net installed" if world.shop.net else "%d cleanup projects" % world.shop.projects.size()
				var summary: String = "%d gold  ·  %d in Sack  ·  %s" % [world.shop.coins, world.sack.size(), cleanup]
				button.text = "Slot %d  ·  %s\n%s" % [slot + 1, record.timestamp.substr(0, 16), summary]
			SaveSlots.Status.UNREADABLE:
				button.text = "Slot %d  ·  Unreadable" % (slot + 1)
			_:
				button.text = "Slot %d  ·  Empty" % (slot + 1)


func _select_slot(slot: int) -> void:
	if _buttons[slot].disabled:
		return
	var replacing: bool = _saving and _records[slot].status != SaveSlots.Status.EMPTY
	if not replacing and not _confirm_load:
		slot_requested.emit(slot)
		return
	_selected = slot
	_prompt.text = "Replace the save in slot %d?" % (slot + 1) if replacing else "Load slot %d? Unsaved progress in this playthrough will be lost." % (slot + 1)
	_confirm.text = "Overwrite" if replacing else "Load game"
	_list.hide()
	_back.hide()
	_message.hide()
	_confirmation.show()
	_cancel.grab_focus()


func _confirm_selection() -> void:
	if _selected >= 0:
		slot_requested.emit(_selected)


func _cancel_selection() -> void:
	var button: Button = _buttons[_selected]
	_selected = -1
	_confirmation.hide()
	_list.show()
	_back.show()
	button.grab_focus()

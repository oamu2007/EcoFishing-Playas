extends Node

const SESSION_SCENE: PackedScene = preload("res://scenes/gameplay/session.tscn")
const SessionScript = preload("res://scripts/gameplay/session.gd")
const MenuScript = preload("res://scripts/ui/session_menu.gd")
const PauseScript = preload("res://scripts/ui/pause_menu.gd")
const CompendiumScript = preload("res://scripts/ui/compendium.gd")
const AudioScript = preload("res://scripts/gameplay/game_audio.gd")
const SlotPickerScript = preload("res://scripts/ui/save_slot_picker.gd")
const SaveSlots = preload("res://scripts/systems/save_slots.gd")
const EndingScript = preload("res://scripts/ui/sunset_ending.gd")

var _session: SessionScript
var _starting_session: bool = false
var _closing_game: bool = false
var _saves: SaveSlots = SaveSlots.new()
var _save_picker_open: bool = false
var _last_saved_state: Dictionary = {}

@onready var _menu: MenuScript = $SessionMenu
@onready var _pause: PauseScript = $PauseMenu
@onready var _compendium: CompendiumScript = $Compendium
@onready var _slot_picker: SlotPickerScript = $SaveSlotPicker
@onready var _ending: EndingScript = $SunsetEnding
@onready var _audio: AudioScript = $GameAudio


func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	_menu.start_requested.connect(_request_start)
	_menu.load_requested.connect(_open_slot_picker.bind(false))
	_pause.resume_requested.connect(_resume)
	_pause.restart_requested.connect(_request_start)
	_pause.title_requested.connect(_request_title)
	_pause.discard_cancelled.connect(_audio.play_cue.bind(AudioScript.Cue.CANCEL))
	_pause.compendium_requested.connect(_open_compendium)
	_pause.save_requested.connect(_open_slot_picker.bind(true))
	_pause.load_requested.connect(_open_slot_picker.bind(false))
	_compendium.back_requested.connect(_close_compendium)
	_compendium.ending_requested.connect(_open_ending)
	_ending.return_requested.connect(_close_ending)
	_slot_picker.slot_requested.connect(_select_save_slot)
	_slot_picker.back_requested.connect(_close_slot_picker)
	_menu.open()


func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or _closing_game:
		return
	_closing_game = true
	await _audio.prepare_shutdown()
	get_tree().quit()


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _ending.visible:
		get_viewport().set_input_as_handled()
		_close_ending()
	elif _slot_picker.visible:
		get_viewport().set_input_as_handled()
		if not _starting_session:
			_slot_picker.go_back()
	elif _compendium.visible:
		get_viewport().set_input_as_handled()
		_close_compendium()
	elif _pause.visible:
		get_viewport().set_input_as_handled()
		_pause.cancel_or_resume()


func _request_start() -> void:
	if _starting_session or _slot_picker.visible or not (_menu.visible or _pause.visible):
		return
	_starting_session = true
	_audio.play_cue(AudioScript.Cue.CONFIRM)
	if _menu.visible:
		_menu.set_transition_pending()
	_start_session.call_deferred()


func _start_session() -> void:
	_drop_session()
	_session = SESSION_SCENE.instantiate()
	_session.menu_requested.connect(_open_pause)
	add_child(_session)
	_session.bind_audio(_audio)
	_last_saved_state = _session.capture_state()
	_menu.dismiss()
	_pause.hide()
	_audio.set_music_ducked(false)
	_starting_session = false


func _request_title() -> void:
	if _starting_session or not _pause.visible:
		return
	_starting_session = true
	_audio.play_cue(AudioScript.Cue.CONFIRM)
	_return_to_title.call_deferred()


func _return_to_title() -> void:
	_drop_session()
	_pause.hide()
	_audio.set_music_ducked(false)
	_menu.open()
	_last_saved_state.clear()
	_starting_session = false


func _drop_session() -> void:
	if _session != null:
		remove_child(_session)
		_session.queue_free()
		_session = null


func _open_pause() -> void:
	if _pause.visible or _starting_session:
		return
	_session.process_mode = Node.PROCESS_MODE_DISABLED
	_session.set_hud_visible(false)
	_pause.open(_session.can_save())
	_audio.set_music_ducked(true)


func _resume() -> void:
	if _starting_session or not _pause.visible or _session == null:
		return
	_pause.hide()
	_continue_play()


func _continue_play() -> void:
	_audio.play_cue(AudioScript.Cue.CANCEL)
	_audio.set_music_ducked(false)
	_session.process_mode = Node.PROCESS_MODE_INHERIT
	_session.set_hud_visible(true)


func _open_compendium() -> void:
	_pause.hide()
	_compendium.open(_session)


func _close_compendium() -> void:
	_compendium.hide()
	_pause.return_from_compendium()


func _open_ending() -> void:
	if not _compendium.visible or _session == null or not _session.can_view_ending():
		return
	_compendium.hide()
	_ending.open()


func _close_ending() -> void:
	_ending.dismiss()
	_continue_play()


func _open_slot_picker(saving: bool) -> void:
	if _starting_session or _slot_picker.visible or (saving and (_session == null or not _session.can_save())):
		return
	_save_picker_open = saving
	var records: Array[Dictionary] = []
	var validator: SessionScript = _session if _session != null else _new_restore_candidate()
	for slot: int in SaveSlots.SLOT_COUNT:
		records.append(_saves.read_slot(slot, validator.can_restore_state))
	if _session == null:
		validator.free()
		_menu.set_slot_picker_open(true)
	else:
		_pause.hide()
	var confirm_load: bool = not saving and _session != null and \
		(not _session.can_save() or _session.capture_state() != _last_saved_state)
	_slot_picker.open(records, saving, confirm_load)


func _close_slot_picker() -> void:
	if _starting_session:
		return
	_slot_picker.hide()
	if _session == null:
		_menu.set_slot_picker_open(false)
	else:
		_pause.return_from_slot_picker(_save_picker_open)


func _select_save_slot(slot: int) -> void:
	if _starting_session or not _slot_picker.visible:
		return
	if _save_picker_open:
		if _session == null or not _session.can_save():
			_slot_picker.show_error("Finish fishing before saving.")
			return
		var snapshot: Dictionary = _session.capture_state()
		var error: Error = _saves.write_slot(slot, snapshot, _session.can_restore_state)
		if error != OK:
			_slot_picker.show_error("Could not save to slot %d. %s." % [slot + 1, error_string(error)])
			return
		_last_saved_state = snapshot
		_slot_picker.show_saved(slot, _saves.read_slot(slot, _session.can_restore_state))
	else:
		_starting_session = true
		_finish_load.call_deferred(slot)


func _new_restore_candidate() -> SessionScript:
	var candidate: SessionScript = SESSION_SCENE.instantiate()
	candidate.name = "RestoringSession"
	candidate.prepare_restore()
	add_child(candidate)
	return candidate


func _finish_load(slot: int) -> void:
	var candidate: SessionScript = _new_restore_candidate()
	var record: Dictionary = _saves.read_slot(slot, candidate.can_restore_state)
	if record.status != SaveSlots.Status.OCCUPIED or not candidate.restore_state(record.snapshot):
		candidate.free()
		_starting_session = false
		_slot_picker.refresh_failed_slot(slot, {"status": SaveSlots.Status.UNREADABLE} if record.status == SaveSlots.Status.OCCUPIED else record)
		return
	_drop_session()
	candidate.name = "Session"
	_session = candidate
	_session.menu_requested.connect(_open_pause)
	_session.bind_audio(_audio)
	_last_saved_state = _session.capture_state()
	_slot_picker.hide()
	_menu.dismiss()
	_pause.hide()
	_session.activate_restored_session()
	_audio.set_music_ducked(false)
	_starting_session = false

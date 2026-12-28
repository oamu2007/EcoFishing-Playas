extends SceneTree

const MainScene: PackedScene = preload("res://scenes/gameplay/main.tscn")
const MainScript = preload("res://scripts/gameplay/main.gd")
const SessionScript = preload("res://scripts/gameplay/session.gd")
const LevelScript = preload("res://scripts/gameplay/playas_vertical_slice.gd")
const EndingScript = preload("res://scripts/ui/sunset_ending.gd")

var _main: MainScript
var _session: SessionScript
var _world: LevelScript
var _pause: CanvasLayer
var _compendium: CanvasLayer
var _ending: EndingScript
var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path():
		push_error("Supply a fresh absolute test save directory after --.")
		quit(1)
		return
	_main = MainScene.instantiate()
	_main._saves.directory = args[0]
	root.add_child(_main)
	_pause = _main.get_node("PauseMenu")
	_compendium = _main.get_node("Compendium")
	_ending = _main.get_node("SunsetEnding")
	await _start()
	root.size = Vector2i(1280, 720)
	var regular: Array[FishSpecies] = _regular_species()
	for species: FishSpecies in regular:
		_land(species)
	_save_slot(2)
	await _load_slot(2)
	await _check_ending_locked("All regular fish, no net")
	_install_net()
	await _verify_playback(true)
	await _save_and_restart()

	root.size = Vector2i(800, 450)
	regular = _regular_species()
	_install_net()
	for index: int in regular.size() - 1:
		_land(regular[index])
	_save_slot(3)
	await _load_slot(3)
	await _check_ending_locked("Net and a missing regular fish")
	_land(regular.back())
	await _verify_playback(true)
	await _load_completed_slot()
	await _verify_playback(false)
	await _main.get_node("GameAudio").prepare_shutdown()
	_main.free()
	print("Sunset ending smoke test: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _start() -> void:
	_main.get_node("SessionMenu").get_node("%StartSession").pressed.emit()
	await process_frame
	_bind_world()


func _bind_world() -> void:
	_session = _main.get_node("Session")
	_world = _session.get_node("World")
	_world.get_node("Player").global_position = Vector2(_world.shore_start.x - 14.0, 450.0)


func _regular_species() -> Array[FishSpecies]:
	return _session.fish_catalog().filter(func(species: FishSpecies) -> bool: return species.rarity != FishSpecies.Rarity.TROPHY)


func _land(species: FishSpecies) -> void:
	var manager: CatchableFishManager = _world.catchable_fish
	var start: Vector2 = manager._spawn_bounds().get_center()
	var fish: CatchableFish = manager._add_fish(start, species)
	var rod: FishingRod = _world.rod
	rod._start_cast(fish.global_position)
	rod._process(rod.equipped_cast_duration())
	while rod.state == FishingRod.State.TIMING:
		var zone: Vector2 = rod.fish_timing_zone()
		rod._process(rod.fish_timing_duration * (zone.x + zone.y) * 0.5)
		_key(KEY_SPACE)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	rod._unhandled_input(click)
	rod._process(rod.equipped_retrieval_duration())
	_check(_session.has_landed_fish(species.species_id), "Failed to land %s" % species.title)
	_key(KEY_ENTER)
	_world.shop.sell_all()


func _install_net() -> void:
	_world.shop.coins += 1000
	for index: int in _world.shop.cleanup_projects.size():
		_check(_world.shop.buy_cleanup(index), "Could not fund cleanup for ending fixture")
	for item: OceanTrash in _world.trash_manager.items.duplicate():
		item.attach_to(_world, Vector2.ZERO)
		item.finish_collection()
	_check(_world.shop.buy_offshore_net(), "Could not install net for ending fixture")


func _open_compendium() -> void:
	_key(KEY_ESCAPE)
	_pause.get_node("%Compendium").pressed.emit()


func _check_ending_locked(case_name: String) -> void:
	_open_compendium()
	_check(_compendium.visible and not _compendium.get_node("%ViewEnding").visible and not _session.can_view_ending(), case_name + " unexpectedly unlocked playback")
	_compendium.get_node("%ViewEnding").pressed.emit()
	_check(not _ending.visible, case_name + " accepted locked playback")
	_key(KEY_ESCAPE)
	_key(KEY_ESCAPE)
	await process_frame


func _verify_playback(capture: bool) -> void:
	_check(_session.can_view_ending() and not _session.has_landed_fish(&"california_sheephead"), "Eligibility required the trophy")
	_check(_world.sack.fish_count == 0, "Fixture still held fish when testing historical catches")
	_open_compendium()
	await process_frame
	var view: Button = _compendium.get_node("%ViewEnding")
	var back: Button = _ending.get_node("%ReturnToPlay")
	_check(view.visible and root.get_visible_rect().encloses(view.get_global_rect()), "View Ending was missing or clipped")
	view.pressed.emit()
	var settled: Dictionary = _session.capture_state()
	var cast_number: int = _world.rod.cast_number
	_check(_ending.visible and back.has_focus() and not _session.can_process(), "Ending did not take focus and suspend gameplay")
	_check(_ending.layer > _session.get_node("CoinBalance").layer, "Gameplay wallet drew over the sunset")
	Input.action_press("move_up")
	_key(KEY_E)
	for frame: int in range(72):
		await physics_frame
	Input.action_release("move_up")
	_check(_session.capture_state() == settled and _world.rod.cast_number == cast_number
		and not _session.get_node("ShackPanel").visible, "Ending advanced the world, net payouts, or gameplay input")
	if capture and DisplayServer.get_name() != "headless":
		for frame: int in 100:
			await process_frame
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://.godot/sunset_captures")
		root.get_texture().get_image().save_png("res://.godot/sunset_captures/sunset-%d.png" % root.size.x)
	back.pressed.emit()
	_check(not _ending.visible and _session.can_process() and _session.capture_state() == settled, "Return changed the playthrough")
	_open_compendium()
	view.pressed.emit()
	_check(_ending.visible and is_zero_approx(_ending._elapsed), "Replay did not restart the animation")
	_key(KEY_ESCAPE)
	_check(not _ending.visible and _session.can_process() and _session.can_view_ending(), "Escape lost progression or playback eligibility")


func _save_and_restart() -> void:
	_save_slot(1)
	_pause.get_node("%Restart").pressed.emit()
	_pause.get_node("%ConfirmDiscard").pressed.emit()
	await process_frame
	_bind_world()


func _save_slot(slot: int) -> void:
	_key(KEY_ESCAPE)
	_pause.get_node("%Save").pressed.emit()
	var picker: CanvasLayer = _main.get_node("SaveSlotPicker")
	picker.get_node("%Slots").get_node("Slot%d" % slot).pressed.emit()
	_check(picker.get_node("%Message").text == "Saved to slot %d." % slot, "Could not save the ending fixture")
	_key(KEY_ESCAPE)


func _load_completed_slot() -> void:
	_key(KEY_ESCAPE)
	await _load_slot(1)
	_check(_session.can_view_ending(), "Saved history did not restore ending eligibility")


func _load_slot(slot: int) -> void:
	_pause.get_node("%Load").pressed.emit()
	var picker: CanvasLayer = _main.get_node("SaveSlotPicker")
	picker.get_node("%Slots").get_node("Slot%d" % slot).pressed.emit()
	if picker.get_node("%Confirmation").is_visible_in_tree():
		picker.get_node("%Confirm").pressed.emit()
	await process_frame
	_bind_world()
	_check(not picker.visible, "Ending fixture could not load its slot")


func _key(code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	for pressed: bool in [true, false]:
		event.pressed = pressed
		root.push_input(event, true)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)

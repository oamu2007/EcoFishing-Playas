extends SceneTree

const MainScene: PackedScene = preload("res://scenes/gameplay/main.tscn")
const MainScript = preload("res://scripts/gameplay/main.gd")
const SessionScript = preload("res://scripts/gameplay/session.gd")
const LevelScript = preload("res://scripts/gameplay/playas_vertical_slice.gd")
const SaveSlots = preload("res://scripts/systems/save_slots.gd")

var _main: MainScript
var _menu: CanvasLayer
var _pause: CanvasLayer
var _picker: CanvasLayer
var _failures: int = 0
var _directory: String


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 2 or not args[0] in ["write", "read"] or not args[1].is_absolute_path():
		push_error("Use -- write <fresh absolute test directory>, then run again with -- read <same directory>.")
		quit(1)
		return
	_directory = args[1]
	root.size = Vector2i(1280, 720) if args[0] == "write" else Vector2i(800, 450)
	_main = MainScene.instantiate()
	_main._saves.directory = _directory
	root.add_child(_main)
	_menu = _main.get_node("SessionMenu")
	_pause = _main.get_node("PauseMenu")
	_picker = _main.get_node("SaveSlotPicker")
	if args[0] == "write":
		await _write_slots()
	else:
		await _read_slots()
	await _main.get_node("GameAudio").prepare_shutdown()
	_main.free()
	print("Save slots %s phase: %d failures" % [args[0], _failures])
	quit(0 if _failures == 0 else 1)


func _write_slots() -> void:
	_menu.get_node("%Load").pressed.emit()
	_check(_picker.visible and _picker.get_node("%Back").has_focus(), "Empty load picker did not focus Back")
	for slot: int in SaveSlots.SLOT_COUNT:
		_check(_slot(slot).disabled and _slot(slot).text.contains("Empty"), "Missing save was loadable")
	_escape()
	_menu.get_node("%StartSession").pressed.emit()
	await process_frame
	var expected: Array[Dictionary] = []
	for slot: int in SaveSlots.SLOT_COUNT:
		var session: SessionScript = _main.get_node("Session")
		var world: LevelScript = session.get_node("World")
		var player: CharacterBody2D = world.get_node("Player")
		player.global_position = Vector2(world.shore_start.x - 75, 445 + 35 * slot)
		if slot == 1:
			world.shop.coins = 250
			_check(world.shop.buy_rod_add_on(0) and world.shop.buy_rod(0) and world.shop.buy_sack(0)
				and world.shop.buy_rod_add_on(1) and world.shop.buy_cleanup(0), "Could not set up starter and upgraded gear")
			_land_fish(world, world.catchable_fish.species_catalog[0])
			_escape()
			world.shop.sell_all()
			_land_fish(world, world.catchable_fish.species_catalog[1])
			_escape()
			_land_trash(world)
		if slot == 2:
			world.shop.coins = 1600
			_check(world.shop.buy_rod(1) and world.shop.buy_sack(1) and world.shop.buy_rod_add_on(0), "Could not fit offshore gear")
			for index: int in world.shop.cleanup_projects.size():
				if not world.shop.is_cleanup_complete(index):
					_check(world.shop.buy_cleanup(index), "Could not fund final cleanup")
			for item: OceanTrash in world.trash_manager.items.duplicate():
				item.attach_to(world, Vector2.ZERO)
				item.finish_collection()
			_check(world.pollution.current_pollution == 0 and world.shop.buy_offshore_net(), "Could not install net")
			_check(world.shop.buy_bait() and world.shop.buy_bait(), "Failed to stock two doses")
			_check(world.bait.throw_at(world.rod.global_position + Vector2(180, 0)), "Could not deploy saved dose")
			world.bait._physics_process(7.0)
			for index: int in world.sack.free_slots:
				_land_trash(world)
			_check(world.sack.free_slots == 0, "Fixture did not fill the final Sack")
			var ocean_edge: float = world.rod.water_bounds.end.x
			var net_x: float = world.get_node("OffshoreNet").global_position.x
			world.trash_manager._add_item(Vector2(net_x, 500.0), true)
			var inbound: OceanTrash = world.trash_manager.items.back()
			inbound._physics_process((inbound.global_position.x - ocean_edge + 10.0) / world.trash_manager.arrival_speed)
			_check(inbound.in_water and inbound.is_arriving, "Fixture net arrival did not enter the water")
			world.catchable_fish._add_fish(world.catchable_fish._spawn_bounds().get_center(), world.catchable_fish.species_catalog[2])
		_escape()
		_check(_pause.visible and not _pause.get_node("%Save").disabled, "Settled play did not enable Save")
		var snapshot: Dictionary = session.capture_state()
		_check(session.can_restore_state(snapshot), "Game rejected the state from slot %d" % (slot + 1))
		expected.append(snapshot)
		_pause.get_node("%Save").pressed.emit()
		await process_frame
		_check(root.get_visible_rect().encloses(_slot(slot).get_global_rect()), "Slot button overflowed the window")
		_slot(slot).pressed.emit()
		_check(_picker.get_node("%Message").text == "Saved to slot %d." % (slot + 1), "Save picker did not confirm the write")
		_escape()
		if slot < SaveSlots.SLOT_COUNT - 1:
			_escape()
	if _failures > 0:
		return
	await _verify_overwrite(expected)
	var file: FileAccess = FileAccess.open(_directory.path_join("expected.bin"), FileAccess.WRITE)
	_check(file != null, "Could not write independent expected fixture")
	if file != null:
		file.store_var(expected)
		file.close()


func _verify_overwrite(expected: Array[Dictionary]) -> void:
	var session: SessionScript = _main.get_node("Session")
	_pause.get_node("%Save").pressed.emit()
	_slot(0).pressed.emit()
	_check(_picker.get_node("%Cancel").has_focus(), "Occupied slot did not default to Cancel")
	_escape()
	var original: Dictionary = _main._saves.read_slot(0, session.can_restore_state)
	_check(original.snapshot == expected[0], "Cancelled overwrite changed the first save")
	# A directory at the inactive filename forces a write error without touching the valid copy.
	var inactive: String = _main._saves._path(0, 1 - original.copy)
	DirAccess.make_dir_absolute(inactive)
	_slot(0).pressed.emit()
	_picker.get_node("%Confirm").pressed.emit()
	_check(_picker.get_node("%Message").text.contains("Could not save"), "A failed write did not report an error")
	_check(_main._saves.read_slot(0, session.can_restore_state).snapshot == expected[0], "Failed write damaged the previous save")
	DirAccess.remove_absolute(inactive)
	_slot(0).pressed.emit()
	_picker.get_node("%Confirm").pressed.emit()
	_check(_main._saves.read_slot(0, session.can_restore_state).snapshot == expected[2], "Confirmed overwrite did not save the new generation")
	var torn: FileAccess = FileAccess.open(inactive, FileAccess.WRITE)
	torn.store_8(0)
	torn.close()
	_check(_main._saves.read_slot(0, session.can_restore_state).snapshot == expected[0], "Interrupted overwrite did not recover the older generation")


func _read_slots() -> void:
	var file: FileAccess = FileAccess.open(_directory.path_join("expected.bin"), FileAccess.READ)
	if file == null:
		_check(false, "Run and exit the write phase first")
		return
	var expected: Array = file.get_var(false)
	file.close()
	for slot: int in SaveSlots.SLOT_COUNT:
		_menu.get_node("%Load").pressed.emit()
		await process_frame
		if not _check(not _slot(slot).disabled and _slot(slot).text.contains("gold"), "Relaunched slot %d was unavailable" % (slot + 1)):
			return
		_check(root.get_visible_rect().encloses(_slot(slot).get_global_rect()), "Small-window Load control overflowed")
		_slot(slot).pressed.emit()
		await process_frame
		var session: SessionScript = _main.get_node_or_null("Session")
		if not _check(session != null and not _picker.visible, "Title did not load the slot"):
			return
		_verify_restored(session, expected[slot])
		if slot == 1:
			_verify_loaded_compendium(session)
		if slot == 2:
			_verify_interception(session)
			await _verify_load_confirmation(session)
		_go_to_title()
		await process_frame
	var damaged_path: String = _main._saves._path(2, 0)
	var damaged: FileAccess = FileAccess.open(damaged_path, FileAccess.WRITE)
	damaged.store_8(0)
	damaged.close()
	_menu.get_node("%Load").pressed.emit()
	_check(_slot(2).disabled and _slot(2).text.contains("Unreadable"), "Malformed slot remained loadable")
	_escape()
	_menu.get_node("%StartSession").pressed.emit()
	await process_frame
	var fresh: SessionScript = _main.get_node("Session")
	_check(fresh.regular_fish_landed() == 0 and not fresh.has_offshore_net(), "New Game used existing slot progress")
	_check(_main._saves.read_slot(1, fresh.can_restore_state).snapshot == expected[1], "New Game altered an occupied slot")


func _verify_restored(session: SessionScript, expected: Dictionary) -> void:
	var actual: Dictionary = session.capture_state()
	var world: LevelScript = session.get_node("World")
	_check(actual.fish_ids == expected.fish_ids and actual.trash_ids == expected.trash_ids and actual.help == expected.help,
		"Personal fish or trash history changed after relaunch")
	if not expected.world.shop.has("bait_stock"):
		expected = expected.duplicate(true)
		expected.world.shop.bait_stock = 0
	var dose: Dictionary = expected.world.get("bait", {})
	if dose.is_empty():
		_check(not world.bait.visible, "Load invented bait")
	else:
		_check(world.bait.visible and world.bait.global_position == dose.point and absf(world.bait.remaining - dose.remaining) < 0.1, "Load changed active dose")
	_check(actual.world.shop == expected.world.shop and actual.world.sack == expected.world.sack and actual.world.removed == expected.world.removed,
		"Wallet, Sack quotes, gear, projects, net, or pollution counters changed after relaunch")
	var position: Vector2 = actual.world.position
	_check(position.is_equal_approx(expected.world.position), "Player position changed after relaunch")
	_check(actual.world.trash.rng == expected.world.trash.rng and actual.world.fish.rng == expected.world.fish.rng,
		"Spawner RNG state changed after relaunch")
	_check(actual.world.trash.items.size() == expected.world.trash.items.size() and actual.world.fish.visitors.size() == expected.world.fish.visitors.size(),
		"Live trash or fish were lost")
	var permanent: int = PollutionSystem.MAX_PERMANENT_POINTS
	for index: int in world.shop.cleanup_projects.size():
		var project: CleanupProject = world.shop.cleanup_projects[index]
		_check(world.cleanup_work.site_for_project(project).is_complete == world.shop.is_cleanup_complete(index),
			"Loaded cleanup visual disagreed with the purchase")
		if expected.world.shop.projects.has(project.site_id):
			permanent -= project.pollution_reduction
	var floating: int = 0
	for item: Dictionary in expected.world.trash.items:
		if item.in_water:
			floating += item.points
	if expected.world.shop.net:
		floating = 0
	_check(world.pollution.current_pollution == permanent + mini(floating, PollutionSystem.MAX_FLOATING_POINTS),
		"Live pollution did not match restored debris and cleanup projects")
	_check(not session.get_node("FishReveal").visible, "Loading replayed a discovery reveal")


func _verify_loaded_compendium(session: SessionScript) -> void:
	_escape()
	_pause.get_node("%Compendium").pressed.emit()
	var compendium: CanvasLayer = _main.get_node("Compendium")
	var fish: HBoxContainer = compendium.get_node("%Fish")
	var sold: TextureRect = fish.get_node("topsmelt").find_child("Art", true, false)
	_check(compendium.visible and sold.self_modulate == Color.WHITE and session.has_landed_fish(&"topsmelt"),
		"Compendium did not show the sold fish after relaunch")
	_escape()
	_escape()


func _verify_interception(session: SessionScript) -> void:
	var world: LevelScript = session.get_node("World")
	var net: Node2D = world.get_node("OffshoreNet")
	var water: WaterVisuals = world.get_node("Environment/Water")
	_check(world.pollution.current_pollution == 0 and water.displayed_pollution == 0.0 and net.modulate.a == 1.0,
		"Reloaded net did not begin with clean water and completed mesh")
	var item: OceanTrash = world.trash_manager.items.back()
	var before: int = world.shop.coins
	var quote: int = item.sale_price()
	item._physics_process(60.0)
	item._physics_process(1.0)
	_check(world.pollution.current_pollution == 0 and world.shop.coins == before + quote and not world.trash_manager.items.has(item),
		"First interception after load did not credit once at stable 0%%")


func _verify_load_confirmation(session: SessionScript) -> void:
	_escape()
	_pause.get_node("%Load").pressed.emit()
	_slot(0).pressed.emit()
	_check(_picker.get_node("%Cancel").has_focus(), "Load over unsaved play did not require confirmation")
	_escape()
	_check(_picker.visible and _main.get_node("Session") == session, "Cancelled load replaced play")
	var slot_path: String = _main._saves._path(2, 0)
	var hidden_path: String = slot_path + ".unavailable"
	_check(DirAccess.rename_absolute(slot_path, hidden_path) == OK, "Could not stage an unreadable live slot")
	_slot(2).pressed.emit()
	_picker.get_node("%Confirm").pressed.emit()
	await process_frame
	_check(_picker.visible and _slot(2).disabled and _main.get_node("Session") == session
		and _picker.get_node("%Message").text.contains("Could not read"), "Failed load replaced play or stayed selectable")
	_check(DirAccess.rename_absolute(hidden_path, slot_path) == OK, "Could not restore the temporarily missing slot")
	_slot(0).pressed.emit()
	_picker.get_node("%Confirm").pressed.emit()
	await process_frame
	_check(not _picker.visible and _main.get_node("Session") != session, "Confirmed load failed to replace play")


func _go_to_title() -> void:
	_escape()
	_pause.get_node("%QuitToTitle").pressed.emit()
	_pause.get_node("%ConfirmDiscard").pressed.emit()


func _land_fish(world: LevelScript, species: FishSpecies) -> void:
	var rod: FishingRod = world.rod
	var target: Vector2 = world.catchable_fish._spawn_bounds().get_center()
	var fish: CatchableFish = world.catchable_fish._add_fish(target, species, species.minimum_length_cm)
	rod._start_cast(fish.global_position)
	rod._process(rod.equipped_cast_duration())
	while rod.state == FishingRod.State.TIMING:
		var zone: Vector2 = rod.fish_timing_zone()
		rod._process(rod.fish_timing_duration * (zone.x + zone.y) * 0.5)
		rod._press_fish_timing()
	_reel(rod)


func _land_trash(world: LevelScript) -> void:
	var rod: FishingRod = world.rod
	# Place the fixture inside the configured nearshore meter-scale reach.
	var point: Vector2 = Vector2(world.rod.water_bounds.position.x + 48.0, rod.global_position.y)
	world.trash_manager._add_item(point, false)
	rod._start_cast(point)
	rod._process(rod.equipped_cast_duration())
	_reel(rod)


func _reel(rod: FishingRod) -> void:
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	rod._unhandled_input(click)
	rod._process(rod.equipped_retrieval_duration())


func _slot(slot: int) -> Button:
	return _picker.get_node("%Slots").get_node("Slot%d" % (slot + 1))


func _escape() -> void:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.pressed = true
	root.push_input(key, true)
	key.pressed = false
	root.push_input(key, true)


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failures += 1
		push_error(message)
	return condition

extends SceneTree

const WORLD: PackedScene = preload("res://scenes/levels/playas_vertical_slice.tscn")
const Level = preload("res://scripts/gameplay/playas_vertical_slice.gd")

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		_failures += 1


func _run() -> void:
	var world: Level = WORLD.instantiate()
	world.start_with_trash = false
	root.add_child(world)
	var shop: ShackShop = world.shop
	var rod: FishingRod = world.rod
	var manager: CatchableFishManager = world.catchable_fish
	var point: Vector2 = world.shore_start + Vector2(150, 400)
	world.get_node("Player").global_position = world.shore_start + Vector2(-25, 400)
	shop.coins = 1000
	_check(not shop.buy_bait(), "Bait unlocked before net")
	for i: int in shop.cleanup_projects.size():
		_check(shop.buy_cleanup(i), "Cleanup fixture failed")
	_check(shop.buy_offshore_net(), "Net fixture failed")
	shop.coins = 96
	_check(shop.buy_bait() and shop.coins == 48 and shop.buy_bait() and not shop.buy_bait(), "Incorrect stock price")
	_check(shop.coins == 0 and shop.bait_stock == 2, "Incorrect stock")
	var baseline: int = _sample(manager)
	rod.input_locked = true
	_check(not world.bait.throw_at(point), "Locked throw succeeded")
	rod.input_locked = false
	_check(not world.bait.throw_at(Vector2.ZERO) and not world.bait.throw_at(point + Vector2(500, 0)), "Invalid throw succeeded")
	_check(world.bait.throw_at(point) and world.bait.visible, "Valid bait was not deployed")
	var boosted: int = _sample(manager)
	_check(baseline > 0 and baseline < 100 and boosted > 1800 and boosted < 2200, "Unexpected seeded odds")
	print("Sheephead per 10000 visits: %d plain, %d baited" % [baseline, boosted])
	world.bait._physics_process(5.0)
	_check(not world.bait.throw_at(point) and shop.bait_stock == 1 and world.bait.remaining == 40.0, "Overlap spent stock or reset timer")
	world.process_mode = Node.PROCESS_MODE_DISABLED
	await physics_frame
	await physics_frame
	_check(world.bait.remaining == 40.0 and not world.bait.throw_at(point), "Pause changed dose")
	world.process_mode = Node.PROCESS_MODE_INHERIT
	var snapshot: Dictionary = world.capture_state()
	var catalog: Dictionary[StringName, FishSpecies] = manager.species_by_id()
	_check(world.can_restore_state(snapshot, catalog), "Bait snapshot rejected")
	for invalid: Variant in [-1.0, INF, 46.0, "45"]:
		var broken: Dictionary = snapshot.duplicate(true)
		broken.bait.remaining = invalid
		_check(not world.can_restore_state(broken, catalog), "Invalid timer accepted")
	var misplaced: Dictionary = snapshot.duplicate(true)
	misplaced.bait.point = Vector2.ZERO
	_check(not world.can_restore_state(misplaced, catalog), "Land deployment accepted")
	var bad_stock: Dictionary = snapshot.duplicate(true)
	bad_stock.shop.bait_stock = -1
	_check(not world.can_restore_state(bad_stock, catalog), "Negative stock accepted")
	_check(not world.bait.can_restore_state(snapshot.bait, false), "Boost without net accepted")
	world.bait._physics_process(40.0)
	_check(not world.bait.visible and _sample(manager) == baseline, "Expiry retained bonus")
	_check(world.bait.throw_at(point) and shop.bait_stock == 0, "Second throw did not use final stock")
	world.bait._physics_process(45.0)
	_check(not world.bait.throw_at(point), "Empty throw succeeded")
	world.free()
	world = WORLD.instantiate()
	root.add_child(world)
	_check(world.shop.bait_stock == 0 and not world.bait.visible, "New game retained bait")
	world.free()
	print("Barnacle bait smoke test: %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _sample(manager: CatchableFishManager) -> int:
	manager._rng.seed = 83021
	var count: int = 0
	for i: int in 10000:
		if manager._roll_species().species_id == &"california_sheephead":
			count += 1
	return count

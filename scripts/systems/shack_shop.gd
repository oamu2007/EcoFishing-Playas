class_name ShackShop
extends Node

signal purchases_changed
signal cleanup_funded(project: CleanupProject)
signal net_conditions_changed
signal offshore_net_purchased
signal sale_completed
signal net_credited
signal purchase_completed

const SaveData = preload("res://scripts/systems/save_data.gd")

@export var rod_upgrades: Array[RodUpgrade] = []
@export var rod_add_ons: Array[RodAddOn] = []
@export var sack_upgrades: Array[SackUpgrade] = []
@export var cleanup_projects: Array[CleanupProject] = []
@export_range(1, 500) var bait_cost: int = 48
@export_range(0, 500) var offshore_net_cost: int = 0

var bait_stock: int = 0
var coins: int = 0
var rod_tier: int = 0
var sack_tier: int = 0
var offshore_net_installed: bool = false
var _sack: Sack
var _rod: FishingRod
var _pollution: PollutionSystem
var _starter_capacity: int
var _completed_projects: Dictionary[int, bool] = {}
var _owned_rod_add_ons: Dictionary[Vector2i, bool] = {}


func initialize(sack: Sack, rod: FishingRod, pollution: PollutionSystem) -> void:
	_sack = sack
	_rod = rod
	_pollution = pollution
	_pollution.pollution_changed.connect(net_conditions_changed.emit.unbind(1))
	_starter_capacity = sack.capacity


func sell_all() -> int:
	return sell_selected(_sack.entries())


func sell_selected(selection: Array[Sack.Entry]) -> int:
	if selection.is_empty():
		return 0
	var earned: int = _sack.sale_quote(selection)
	if earned < 0:
		return 0
	coins += earned
	_sack.remove_entries(selection)
	purchases_changed.emit()
	if earned > 0:
		sale_completed.emit()
	return earned


func buy_rod(index: int) -> bool:
	if index != rod_tier or index < 0 or index >= rod_upgrades.size() or _rod.is_active():
		return false
	var upgrade: RodUpgrade = rod_upgrades[index]
	if coins < upgrade.cost:
		return false
	coins -= upgrade.cost
	rod_tier += 1
	_equip_rod(upgrade)
	purchases_changed.emit()
	purchase_completed.emit()
	return true


func _equip_rod(upgrade: RodUpgrade) -> void:
	_rod.maximum_cast_range = upgrade.cast_range
	_rod.cast_duration = upgrade.cast_time
	_rod.retrieval_duration = upgrade.retrieval_time
	_rod.trash_per_cast = upgrade.trash_limit
	_rod.set_rod_art(upgrade.art)
	_apply_rod_add_ons()


func rod_title(tier: int) -> String:
	return "Starter rod" if tier == 0 else rod_upgrades[tier - 1].title


func owns_rod_add_on(tier: int, index: int) -> bool:
	return _owned_rod_add_ons.has(Vector2i(tier, index))


func can_buy_rod_add_on(index: int) -> bool:
	return index >= 0 and index < rod_add_ons.size() and not _rod.is_active() and not owns_rod_add_on(rod_tier, index) and coins >= rod_add_ons[index].cost


func buy_rod_add_on(index: int) -> bool:
	if not can_buy_rod_add_on(index):
		return false
	coins -= rod_add_ons[index].cost
	_owned_rod_add_ons[Vector2i(rod_tier, index)] = true
	_apply_rod_add_ons()
	purchases_changed.emit()
	purchase_completed.emit()
	return true


func _apply_rod_add_ons() -> void:
	var forgiveness: int = 0
	var discount: float = 0.0
	for index: int in rod_add_ons.size():
		if owns_rod_add_on(rod_tier, index):
			forgiveness = maxi(forgiveness, rod_add_ons[index].forgiven_misses)
			discount = maxf(discount, rod_add_ons[index].duration_discount)
	_rod.configure_add_ons(forgiveness, discount)


func buy_sack(index: int) -> bool:
	if index != sack_tier or index < 0 or index >= sack_upgrades.size():
		return false
	var upgrade: SackUpgrade = sack_upgrades[index]
	if coins < upgrade.cost or upgrade.capacity <= _sack.capacity:
		return false
	coins -= upgrade.cost
	sack_tier += 1
	_sack.expand(upgrade.capacity)
	purchases_changed.emit()
	purchase_completed.emit()
	return true


func is_cleanup_complete(index: int) -> bool:
	return _completed_projects.has(index)


func can_buy_cleanup(index: int) -> bool:
	if index < 0 or index >= cleanup_projects.size() or is_cleanup_complete(index):
		return false
	var project: CleanupProject = cleanup_projects[index]
	return coins >= project.cost and _pollution.permanent_points >= project.pollution_reduction


func buy_cleanup(index: int) -> bool:
	if not can_buy_cleanup(index):
		return false
	var project: CleanupProject = cleanup_projects[index]
	coins -= project.cost
	_completed_projects[index] = true
	_pollution.remove_permanent(project.pollution_reduction)
	purchases_changed.emit()
	purchase_completed.emit()
	cleanup_funded.emit(project)
	return true


func is_offshore_net_unlocked() -> bool:
	return offshore_net_cost > 0 and _completed_projects.size() == cleanup_projects.size()


func net_water_ready() -> bool:
	return _pollution.current_pollution < 10


func can_buy_offshore_net() -> bool:
	return is_offshore_net_unlocked() and not offshore_net_installed and coins >= offshore_net_cost and net_water_ready()


func buy_offshore_net() -> bool:
	if not can_buy_offshore_net():
		return false
	coins -= offshore_net_cost
	offshore_net_installed = true
	_pollution.disable_floating_pollution()
	offshore_net_purchased.emit()
	purchases_changed.emit()
	purchase_completed.emit()
	return true


func buy_bait() -> bool:
	if not offshore_net_installed or coins < bait_cost:
		return false
	coins -= bait_cost
	bait_stock += 1
	purchases_changed.emit()
	purchase_completed.emit()
	return true


func spend_bait() -> bool:
	if not offshore_net_installed or bait_stock <= 0:
		return false
	bait_stock -= 1
	purchases_changed.emit()
	return true


func credit_intercepted_trash(value: int) -> void:
	if value <= 0:
		return
	coins += value
	purchases_changed.emit()
	net_credited.emit()


func capture_state() -> Dictionary:
	var project_ids: Array[StringName] = []
	for index: int in cleanup_projects.size():
		if is_cleanup_complete(index):
			project_ids.append(cleanup_projects[index].site_id)
	return {
		"coins": coins, "bait_stock": bait_stock, "rod": rod_tier, "sack": sack_tier,
		"add_ons": _owned_rod_add_ons.keys(), "projects": project_ids, "net": offshore_net_installed,
	}


func can_restore_state(data: Dictionary) -> bool:
	if not SaveData.has_types(data, {
		"coins": TYPE_INT, "rod": TYPE_INT, "sack": TYPE_INT, "add_ons": TYPE_ARRAY,
		"projects": TYPE_ARRAY, "net": TYPE_BOOL,
	}):
		return false
	if not SaveData.integer_in(data.coins, 0, 0x7FFFFFFF) or not SaveData.integer_in(data.rod, 0, rod_upgrades.size()) or not SaveData.integer_in(data.sack, 0, sack_upgrades.size()):
		return false
	var stock: Variant = data.get("bait_stock", 0)
	if not stock is int or not SaveData.integer_in(stock, 0, 0x7FFFFFFF) or (stock > 0 and not data.net):
		return false
	if data.projects.size() > cleanup_projects.size() or data.add_ons.size() > (data.rod + 1) * rod_add_ons.size():
		return false
	if data.net and (data.projects.size() != cleanup_projects.size() or offshore_net_cost <= 0):
		return false
	var seen_projects: Dictionary[StringName, bool] = {}
	for id: Variant in data.projects:
		if not id is StringName or seen_projects.has(id):
			return false
		var known: bool = cleanup_projects.any(func(project: CleanupProject) -> bool: return project.site_id == id)
		if not known:
			return false
		seen_projects[id] = true
	var seen_add_ons: Dictionary[Vector2i, bool] = {}
	for pair: Variant in data.add_ons:
		if not pair is Vector2i or seen_add_ons.has(pair):
			return false
		if not SaveData.integer_in(pair.x, 0, data.rod) or not SaveData.integer_in(pair.y, 0, rod_add_ons.size() - 1):
			return false
		seen_add_ons[pair] = true
	return true


func capacity_for_tier(tier: int) -> int:
	return _starter_capacity if tier == 0 else sack_upgrades[tier - 1].capacity


func restore_state(data: Dictionary) -> void:
	bait_stock = data.get("bait_stock", 0)
	coins = data.coins
	rod_tier = data.rod
	sack_tier = data.sack
	offshore_net_installed = data.net
	_owned_rod_add_ons.clear()
	for pair: Vector2i in data.add_ons:
		_owned_rod_add_ons[pair] = true
	_completed_projects.clear()
	for index: int in cleanup_projects.size():
		var project: CleanupProject = cleanup_projects[index]
		if data.projects.has(project.site_id):
			_completed_projects[index] = true
			_pollution.remove_permanent(project.pollution_reduction)
	if offshore_net_installed:
		_pollution.disable_floating_pollution()
	if rod_tier > 0:
		_equip_rod(rod_upgrades[rod_tier - 1])
	else:
		_apply_rod_add_ons()
	_sack.expand(capacity_for_tier(sack_tier))
	purchases_changed.emit()

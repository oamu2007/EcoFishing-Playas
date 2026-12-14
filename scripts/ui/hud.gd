extends CanvasLayer

signal menu_requested
signal help_visibility_changed(enabled: bool)
signal sack_full_warned

const BaitScript = preload("res://scripts/gameplay/barnacle_bait.gd")
const CatchResolverScript = preload("res://scripts/systems/catch_resolver.gd")
const TimingDialScript = preload("res://scripts/ui/fish_timing_dial.gd")

var _bait: BaitScript
var _expiry_notice: float = 0.0
var _notification_remaining: float = 0.0
var _hooked_count: int = 0
var _sack: Sack
var _shop: ShackShop
var _pollution: PollutionSystem
var _rod: FishingRod
var _fish_threshold: float
var _guard_used: bool = false
var _fish_result_remaining: float = 0.0

@onready var _badge: PanelContainer = $BaitBadge
@onready var _stock: Label = $BaitBadge/Stock
@onready var _progress: Label = $ProgressPanel/Margin/Readouts/Progress
@onready var _notification: Label = $Notification
@onready var _help: PanelContainer = $ControlsPanel
@onready var _hint: Label = $Hint
@onready var _pollution_bar: ProgressBar = $ProgressPanel/Margin/Readouts/PollutionBar
@onready var _inventory: Label = $ProgressPanel/Margin/Readouts/Inventory
@onready var _sack_full: Label = $SackFull
@onready var _sack_full_timer: Timer = $SackFullTimer
@onready var _gear: Label = $ProgressPanel/Margin/Readouts/Gear
@onready var _menu_button: Button = $MenuButton
@onready var _help_button: Button = $HelpKey
@onready var _timing_dial: TimingDialScript = $FishTiming


func _ready() -> void:
	_menu_button.pressed.connect(menu_requested.emit)
	_help_button.pressed.connect(_toggle_help)
	_sack_full_timer.timeout.connect(_sack_full.hide)


func bind_session(pollution: PollutionSystem, catches: CatchResolverScript, rod: FishingRod, sack: Sack, shop: ShackShop, fish_threshold: float) -> void:
	_sack = sack
	_shop = shop
	_pollution = pollution
	_rod = rod
	_fish_threshold = fish_threshold
	sack.contents_changed.connect(_update_inventory)
	shop.purchases_changed.connect(_update_inventory)
	_update_inventory()
	pollution.pollution_changed.connect(_on_pollution_changed)
	catches.catch_hooked.connect(_on_catch_hooked)
	catches.catches_returned.connect(_on_catches_returned)
	rod.state_changed.connect(_on_rod_state_changed)
	rod.cast_rejected.connect(_on_cast_rejected)
	rod.fish_timing_finished.connect(_on_fish_timing_finished)
	rod.fish_timing_advanced.connect(_on_fish_timing_advanced)
	rod.fish_timing_saved.connect(_on_fish_timing_saved)
	_on_pollution_changed(pollution.normalized_pollution)
	_hint.text = _guidance()


func bind_bait(bait: BaitScript) -> void:
	_bait = bait
	_bait.expired.connect(_on_bait_expired)


func _on_bait_expired() -> void:
	_expiry_notice = 3.0


func _update_bait() -> void:
	_badge.visible = _shop.offshore_net_installed
	if not _badge.visible:
		return
	var message: String = "Buy at the shack"
	if _bait.remaining > 0.0:
		message = "Sheephead boost  %d s" % ceili(_bait.remaining)
	elif _expiry_notice > 0.0:
		message = "Sheephead boost ended"
	elif _shop.bait_stock > 0:
		message = "Right-click water to throw"
	_stock.text = "Bait ×%d   •   %s" % [_shop.bait_stock, message]


func _process(delta: float) -> void:
	if _bait != null:
		_expiry_notice = maxf(0.0, _expiry_notice - delta)
		_update_bait()
	_notification_remaining = maxf(0.0, _notification_remaining - delta)
	if _rod != null:
		if _rod.state == FishingRod.State.TIMING:
			_timing_dial.update_timing(_rod, _guard_used)
		if _fish_result_remaining > 0.0:
			_fish_result_remaining = maxf(0.0, _fish_result_remaining - delta)
			if _fish_result_remaining == 0.0:
				_timing_dial.hide()
		var message: String = _guidance()
		if _hint.text != message:
			_hint.text = message
	_update_help_layers()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("toggle_help") and not event.is_echo():
		_toggle_help()
		get_viewport().set_input_as_handled()


func _toggle_help() -> void:
	set_help_enabled(not _help.visible)


func set_help_enabled(value: bool) -> void:
	_help.visible = value
	_help_button.button_pressed = _help.visible
	_update_help_layers()
	help_visibility_changed.emit(_help.visible)


func is_help_enabled() -> bool:
	return _help.visible


func _update_help_layers() -> void:
	_hint.visible = _help.visible and not _hint.text.is_empty()
	_notification.visible = _help.visible and _notification_remaining > 0.0


func announce_cleanup(message: String) -> void:
	_notify(message)


func _guidance() -> String:
	match _rod.state:
		FishingRod.State.CASTING:
			return "Wait for the hook to land."
		FishingRod.State.WAITING:
			return "Left click again to reel in."
		FishingRod.State.RETRIEVING:
			return "Reeling in your line…"
		FishingRod.State.TIMING:
			return ""
	if _sack.free_slots == 0:
		return "Head inland to the fishing shack and press E."
	if _sack.fish_count > 0:
		return "Sell your fish at the fishing shack. Press E at the door."
	if _shop.rod_tier == 0 and _shop.sack_tier == 0:
		var price: int = _first_upgrade_cost()
		if price > 0 and _shop.coins >= price:
			return "Buy your first upgrade at the shack. Press E at the door."
		if _sack.item_count > 0:
			return "Catch %d more for a full load, then sell it at the fishing shack." % _sack.free_slots
		if price > _shop.coins and _shop.coins > 0:
			return "Catch and sell more trash. Your first upgrade needs %d more gold." % (price - _shop.coins)
	if not _rod.is_near_shore(_rod.global_position):
		return "Move right to the shoreline with WASD or the arrow keys."
	if _shop.offshore_net_installed:
		return "The offshore net sells incoming trash and keeps the water at 0%."
	if _shop.is_offshore_net_unlocked():
		if not _shop.net_water_ready():
			return "Clear floating trash to get below 10% for the offshore net."
		return "Below 10%%! Buy the offshore net at the shack for %d gold." % _shop.offshore_net_cost
	if _pollution.normalized_pollution <= _fish_threshold:
		return "Cast at white-ringed fish and time the catch."
	if _pollution.trash_collected == 0:
		return "Aim at floating trash. Left click when the marker is green."
	return "Sell trash at the shack to fund cleanup. Fish return at %d%%." % roundi(_fish_threshold * 100.0)


func _first_upgrade_cost() -> int:
	var rod_cost: int = _shop.rod_upgrades[0].cost if not _shop.rod_upgrades.is_empty() else 0
	var sack_cost: int = _shop.sack_upgrades[0].cost if not _shop.sack_upgrades.is_empty() else 0
	return mini(rod_cost, sack_cost) if rod_cost > 0 and sack_cost > 0 else maxi(rod_cost, sack_cost)


func _update_inventory() -> void:
	_inventory.text = "SACK  %d/%d" % [_sack.item_count, _sack.capacity]
	_gear.text = "Rod %d  •  Sack tier %d" % [_shop.rod_tier + 1, _shop.sack_tier + 1]
	if _sack.free_slots > 0:
		_sack_full_timer.stop()
		_sack_full.hide()


func _on_pollution_changed(normalized: float) -> void:
	_progress.text = "POLLUTION  %d%%" % roundi(normalized * 100.0)
	_pollution_bar.value = normalized * 100.0


func _on_rod_state_changed(state: FishingRod.State) -> void:
	_fish_result_remaining = 0.0
	_timing_dial.hide()
	if state == FishingRod.State.TIMING:
		_guard_used = false
		_timing_dial.update_timing(_rod, false)
		_timing_dial.show()
	elif state == FishingRod.State.WAITING and _rod.fish_secured:
		_timing_dial.show_result(true)
	if state == FishingRod.State.CASTING:
		_hooked_count = 0
		_notification_remaining = 0.0
		_notification.hide()
		_show_full_sack_feedback()


func _on_cast_rejected(reason: String) -> void:
	_notify(reason)
	_show_full_sack_feedback()


func _show_full_sack_feedback() -> void:
	if _sack.free_slots == 0:
		_sack_full.show()
		_sack_full_timer.start()
		sack_full_warned.emit()


func _on_fish_timing_finished(succeeded: bool) -> void:
	if not succeeded:
		_timing_dial.show_result(false)
		_fish_result_remaining = 1.2


func _on_fish_timing_saved() -> void:
	_guard_used = true
	_timing_dial.update_timing(_rod, _guard_used)


func _on_fish_timing_advanced() -> void:
	_timing_dial.update_timing(_rod, _guard_used)


func _on_catch_hooked(type_name: String) -> void:
	_hooked_count += 1
	_notify("Hooked %s" % type_name if _hooked_count == 1 else "Hooked %d items" % _hooked_count)


func _on_catches_returned(count: int, type_name: String) -> void:
	if _sack.free_slots == 0:
		var catch_message: String = ""
		if count == 1:
			catch_message = "Collected %s. " % type_name
		elif count > 1:
			catch_message = "Collected %d items. " % count
		_notify(catch_message + "Sack full. Sell your catch at the shack.")
		return
	match count:
		0: _notify("Nothing caught. Aim at trash or a marked fish.")
		1: _notify("Collected %s" % type_name)
		_: _notify("Collected %d items" % count)


func _notify(message: String) -> void:
	_notification.text = message
	_notification_remaining = 3.0
	_update_help_layers()

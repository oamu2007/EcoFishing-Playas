extends Node

signal menu_requested
signal drag_cancelled

const LevelScript = preload("res://scripts/gameplay/playas_vertical_slice.gd")
const HudScript = preload("res://scripts/ui/hud.gd")
const ShackPanelScript = preload("res://scripts/ui/shack_panel.gd")
const CoinBalanceScript = preload("res://scripts/ui/coin_balance.gd")
const FishRevealScript = preload("res://scripts/ui/fish_reveal.gd")
const AudioScript = preload("res://scripts/gameplay/game_audio.gd")
const SaveData = preload("res://scripts/systems/save_data.gd")

var _discovered_fish: Dictionary[StringName, bool] = {}
var _discovered_trash: Dictionary[StringName, bool] = {}
var _audio: AudioScript

@onready var _world: LevelScript = $World
@onready var _hud: HudScript = $HUD
@onready var _shack_panel: ShackPanelScript = $ShackPanel
@onready var _coin_balance: CoinBalanceScript = $CoinBalance
@onready var _fish_reveal: FishRevealScript = $FishReveal


func _ready() -> void:
	_hud.bind_session(_world.pollution, _world.catches, _world.rod, _world.sack, _world.shop, _world.catchable_fish.pollution_threshold)
	_hud.bind_bait(_world.bait)
	_hud.menu_requested.connect(menu_requested.emit)
	_hud.help_visibility_changed.connect(_world.rod.set_help_visible)
	_world.cleanup_work.work_started.connect(_hud.announce_cleanup)
	_world.catches.fish_landed.connect(_on_fish_landed)
	_world.catches.trash_landed.connect(_on_trash_landed)
	_fish_reveal.dismissed.connect(_close_fish_reveal)
	_shack_panel.bind_shop(_world.shop, _world.sack, _world.rod, _world.bait.duration)
	_coin_balance.bind_shop(_world.shop)
	_shack_panel.close_requested.connect(_close_shop)


func bind_audio(audio: AudioScript) -> void:
	_audio = audio
	_world.bind_audio(audio)
	_hud.sack_full_warned.connect(audio.play_cue.bind(AudioScript.Cue.SACK_FULL))
	_shack_panel.inventory_picked_up.connect(audio.play_cue.bind(AudioScript.Cue.PICKUP))
	_shack_panel.inventory_dropped.connect(audio.play_cue.bind(AudioScript.Cue.DROP))
	_shack_panel.cancelled.connect(audio.play_cue.bind(AudioScript.Cue.CANCEL))
	drag_cancelled.connect(audio.play_cue.bind(AudioScript.Cue.CANCEL))


func _input(event: InputEvent) -> void:
	if _fish_reveal.visible:
		if event is InputEventKey or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
			if not event.is_echo() and (event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel")):
				_fish_reveal.dismiss()
		return
	if _shack_panel.visible and (_shack_panel.handle_back(event) or _shack_panel.handle_sell_all(event)):
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		var viewport: Viewport = get_viewport()
		viewport.set_input_as_handled()
		if viewport.gui_is_dragging():
			viewport.gui_cancel_drag()
			drag_cancelled.emit()
		elif _shack_panel.visible:
			_shack_panel.cancel_page()
		else:
			menu_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if _fish_reveal.visible:
		get_viewport().set_input_as_handled()
		return
	if event.is_echo():
		return
	if _shack_panel.visible:
		if event.is_action_pressed("open_shack"):
			get_viewport().set_input_as_handled()
			_close_shop()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		var point: Vector2 = _world.get_canvas_transform().affine_inverse() * event.position
		if _world.bait.throw_at(point):
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("open_shack") and _world.can_open_shack():
		get_viewport().set_input_as_handled()
		_world.set_shop_open(true)
		set_hud_visible(false)
		_shack_panel.open()


func _on_fish_landed(species: FishSpecies, length_cm: int, sale_value: int) -> void:
	if _discovered_fish.has(species.species_id):
		return
	_discovered_fish[species.species_id] = true
	_world.process_mode = Node.PROCESS_MODE_DISABLED
	set_hud_visible(false)
	_fish_reveal.present(species, length_cm, sale_value)
	if _audio != null:
		# Let the landing sound lead into the illustration's entrance.
		var cue: AudioScript.Cue = AudioScript.Cue.TROPHY_DISCOVERY if species.rarity == FishSpecies.Rarity.TROPHY else AudioScript.Cue.FISH_DISCOVERY
		var reveal_sound: Tween = create_tween()
		reveal_sound.tween_interval(0.23)
		reveal_sound.tween_callback(_audio.play_cue.bind(cue))
		_fish_reveal.dismissed.connect(reveal_sound.kill, CONNECT_ONE_SHOT)


func _on_trash_landed(kind_id: StringName) -> void:
	_discovered_trash[kind_id] = true


func fish_catalog() -> Array[FishSpecies]:
	return _world.catchable_fish.species_catalog


func has_landed_fish(id: StringName) -> bool:
	return _discovered_fish.has(id)


func has_landed_trash(id: StringName) -> bool:
	return _discovered_trash.has(id)


func regular_fish_total() -> int:
	var total: int = 0
	for species: FishSpecies in fish_catalog():
		if species.rarity != FishSpecies.Rarity.TROPHY:
			total += 1
	return total


func regular_fish_landed() -> int:
	var total: int = 0
	for species: FishSpecies in fish_catalog():
		if species.rarity != FishSpecies.Rarity.TROPHY and has_landed_fish(species.species_id):
			total += 1
	return total


func has_offshore_net() -> bool:
	return _world.shop.offshore_net_installed


func can_view_ending() -> bool:
	var total: int = regular_fish_total()
	return has_offshore_net() and total > 0 and regular_fish_landed() == total


func prepare_restore() -> void:
	var world: LevelScript = $World
	world.start_with_trash = false
	world.hide()
	$World/Player/Camera2D.enabled = false
	$HUD.hide()
	$CoinBalance.hide()
	process_mode = Node.PROCESS_MODE_DISABLED


func activate_restored_session() -> void:
	var camera: Camera2D = $World/Player/Camera2D
	camera.enabled = true
	camera.make_current()
	camera.reset_smoothing()
	_world.show()
	_coin_balance.show()
	process_mode = Node.PROCESS_MODE_INHERIT
	set_hud_visible(true)


func can_save() -> bool:
	return not _world.rod.is_active() and not _world.catches.has_held_catch() and \
		not _fish_reveal.visible and not _shack_panel.visible and not get_viewport().gui_is_dragging()


func capture_state() -> Dictionary:
	return {
		"world": _world.capture_state(), "fish_ids": _discovered_fish.keys(),
		"trash_ids": _discovered_trash.keys(), "help": _hud.is_help_enabled(),
	}


func can_restore_state(data: Dictionary) -> bool:
	if not SaveData.has_types(data, {
		"world": TYPE_DICTIONARY, "fish_ids": TYPE_ARRAY, "trash_ids": TYPE_ARRAY, "help": TYPE_BOOL,
	}):
		return false
	var catalog: Dictionary[StringName, FishSpecies] = _world.catchable_fish.species_by_id()
	if not _valid_ids(data.fish_ids, catalog.keys()) or not _valid_ids(data.trash_ids, OceanTrash.KIND_IDS):
		return false
	if not _world.can_restore_state(data.world, catalog):
		return false
	for entry: Dictionary in data.world.sack:
		var discoveries: Array = data.fish_ids if entry.fish else data.trash_ids
		if not discoveries.has(entry.id):
			return false
	return true


func _valid_ids(ids: Array, catalog: Array) -> bool:
	if ids.size() > catalog.size():
		return false
	var seen: Dictionary[StringName, bool] = {}
	for id: Variant in ids:
		if not id is StringName or not catalog.has(id) or seen.has(id):
			return false
		seen[id] = true
	return true


func restore_state(data: Dictionary) -> bool:
	if not can_restore_state(data):
		return false
	for id: StringName in data.fish_ids:
		_discovered_fish[id] = true
	for id: StringName in data.trash_ids:
		_discovered_trash[id] = true
	_world.restore_state(data.world, _world.catchable_fish.species_by_id())
	_hud.set_help_enabled(data.help)
	return true


func _close_fish_reveal() -> void:
	_world.process_mode = Node.PROCESS_MODE_INHERIT
	set_hud_visible(true)


func _close_shop() -> void:
	_shack_panel.close()
	_world.set_shop_open(false)
	set_hud_visible(true)


func set_hud_visible(value: bool) -> void:
	_hud.visible = value
	_world.rod.set_help_visible(value and _hud.is_help_enabled())

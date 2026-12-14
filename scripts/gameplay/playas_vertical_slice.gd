extends Node2D

const BaitScript = preload("res://scripts/gameplay/barnacle_bait.gd")
const AmbientFishScript = preload("res://scripts/gameplay/ambient_fish.gd")
const WaterSplashScript = preload("res://scripts/gameplay/water_splash.gd")
var _splash: Node2D
const FootprintsScript = preload("res://scripts/gameplay/footprints.gd")
const AudioScript = preload("res://scripts/gameplay/game_audio.gd")
var _footprints: FootprintsScript
const SandDetailsScript = preload("res://scripts/gameplay/sand_details.gd")
const PlayerScript = preload("res://scripts/gameplay/player.gd")
const CatchResolverScript = preload("res://scripts/systems/catch_resolver.gd")
const CleanupWorkScript = preload("res://scripts/gameplay/cleanup_work.gd")
const OffshoreNetScript = preload("res://scripts/gameplay/offshore_net.gd")
const SandShader: Shader = preload("res://shaders/sand.gdshader")
const SaveData = preload("res://scripts/systems/save_data.gd")

var start_with_trash: bool = true
var shore_start: Vector2
var shore_end: Vector2
var _walkable_bounds: Rect2

@onready var bait: BaitScript = $BarnacleBait
@onready var pollution: PollutionSystem = $PollutionSystem
@onready var trash_manager: TrashManager = $TrashManager
@onready var _ocean: Polygon2D = $Environment/Ocean
@onready var rod: FishingRod = $Player/FishingRod
@onready var shop: ShackShop = $ShackShop
@onready var sack: Sack = $ShackShop/Sack
@onready var catches: CatchResolverScript = $CatchResolver
@onready var cleanup_work: CleanupWorkScript = $CleanupWork
@onready var catchable_fish: CatchableFishManager = $CatchableFishManager
@onready var _shack: FishingShack = $FishingShack
@onready var _beach: Polygon2D = $Environment/Beach
@onready var _player: PlayerScript = $Player
@onready var _water: WaterVisuals = $Environment/Water
@onready var _fish: AmbientFishScript = $Environment/AmbientFish
@onready var _offshore_net: OffshoreNetScript = $OffshoreNet


func _ready() -> void:
	# Derive world-space fishing bounds from the authored rectangular ocean.
	var bounds: Rect2 = Rect2(_ocean.to_global(_ocean.polygon[0]), Vector2.ZERO)
	for point: Vector2 in _ocean.polygon:
		bounds = bounds.expand(_ocean.to_global(point))
	rod.water_bounds = bounds
	# Account for the capsule, boundary thickness, and rod offset, rather than
	# assuming the fisherman can stand on the visible water edge.
	var body: Rect2 = _shape_bounds($Player/CollisionShape2D)
	var barrier: Rect2 = _shape_bounds($WorldBounds/OceanBarrier)
	var top: Rect2 = _shape_bounds($WorldBounds/Top)
	var bottom: Rect2 = _shape_bounds($WorldBounds/Bottom)
	var rod_offset: Vector2 = rod.global_position - _player.global_position
	var left: Rect2 = _shape_bounds($WorldBounds/Left)
	var walkable_min: Vector2 = Vector2(left.end.x, top.end.y) - (body.position - _player.global_position)
	var walkable_max: Vector2 = Vector2(barrier.position.x, bottom.position.y) - (body.end - _player.global_position)
	_walkable_bounds = Rect2(walkable_min, walkable_max - walkable_min).grow(1.0)
	var shore_x: float = barrier.position.x - (body.end.x - _player.global_position.x) - 2.0 + rod_offset.x
	shore_start = Vector2(shore_x, top.end.y - (body.position.y - _player.global_position.y) + 2.0 + rod_offset.y)
	shore_end = Vector2(shore_x, bottom.position.y - (body.end.y - _player.global_position.y) - 2.0 + rod_offset.y)
	trash_manager.trash_collected.connect(pollution.collect)
	trash_manager.trash_arrived.connect(pollution.register_trash)
	_player.sack = sack
	shop.initialize(sack, rod, pollution)
	shop.offshore_net_purchased.connect(_install_offshore_net)
	cleanup_work.bind_shop(shop)
	catches.initialize(rod, sack)
	trash_manager.trash_spawned.connect(catches.register_target)
	trash_manager.trash_intercepted.connect(_on_trash_intercepted)
	trash_manager.initialize(rod, shore_start, shore_end, start_with_trash)
	catchable_fish.fish_spawned.connect(catches.register_target)
	catchable_fish.fish_departed.connect(catches.unregister_target)
	bait.initialize(rod, shop)
	catchable_fish.bait = bait
	catchable_fish.initialize(pollution, rod, shore_start, shore_end)
	_water.global_position = bounds.position
	_water.configure_size(bounds.size)
	_water.bind_pollution(pollution)
	_fish.configure(bounds, _water)
	_splash = WaterSplashScript.new()
	_splash.z_index = 3
	add_child(_splash)
	rod.hook_landed.connect(_on_hook_landed)
	_footprints = FootprintsScript.new()
	add_child(_footprints)
	move_child(_footprints, $Environment.get_index() + 1)
	_player.boot_landed.connect(_footprints.place_print)
	_add_sand_details()


func _process(_delta: float) -> void:
	var near_shack: bool = can_open_shack()
	_shack.set_prompt_visible(near_shack)
	rod.show_idle_status = not near_shack


func can_open_shack() -> bool:
	return not rod.is_active() and not rod.input_locked and _shack.is_near(_player.global_position)


func bind_audio(audio: AudioScript) -> void:
	_footprints.stepped.connect(audio.on_footstep)
	rod.state_changed.connect(audio.on_rod_state_changed)
	bait.deployed.connect(audio.play_cue.bind(AudioScript.Cue.SPLASH))
	rod.hook_landed.connect(audio.play_cue.bind(AudioScript.Cue.SPLASH).unbind(1))
	rod.cast_rejected.connect(_on_cast_rejected.bind(audio))
	rod.fish_timing_advanced.connect(audio.on_timing_advanced.bind(rod))
	rod.fish_timing_saved.connect(audio.play_cue.bind(AudioScript.Cue.TIMING_FAILURE))
	rod.fish_timing_finished.connect(audio.on_fish_timing_finished.bind(rod))
	catches.catches_returned.connect(audio.on_catches_returned)
	cleanup_work.work_started.connect(audio.play_cue.bind(AudioScript.Cue.CLEANUP).unbind(1))
	shop.sale_completed.connect(audio.play_cue.bind(AudioScript.Cue.SALE))
	shop.net_credited.connect(audio.play_cue.bind(AudioScript.Cue.NET_CREDIT, 0.9))
	shop.purchase_completed.connect(audio.play_cue.bind(AudioScript.Cue.PURCHASE))


func _on_cast_rejected(_reason: String, audio: AudioScript) -> void:
	if sack.free_slots > 0:
		audio.play_cue(AudioScript.Cue.MISS)


func _install_offshore_net() -> void:
	_offshore_net.deploy(trash_manager.install_net(_offshore_net.global_position.x))


func _on_trash_intercepted(item: OceanTrash, sale_value: int) -> void:
	catches.unregister_target(item)
	shop.credit_intercepted_trash(sale_value)
	_offshore_net.show_sale(item.global_position, sale_value)


func set_shop_open(value: bool) -> void:
	_player.input_locked = value
	rod.input_locked = value
	cleanup_work.set_trader_open(value)


func capture_state() -> Dictionary:
	return {
		"position": _player.global_position, "shop": shop.capture_state(), "sack": sack.capture_state(),
		"trash": trash_manager.capture_state(), "fish": catchable_fish.capture_state(),
		"bait": bait.capture_state(), "removed": pollution.trash_collected,
	}


func can_restore_state(data: Dictionary, catalog: Dictionary[StringName, FishSpecies]) -> bool:
	if not SaveData.has_types(data, {
		"position": TYPE_VECTOR2, "shop": TYPE_DICTIONARY, "sack": TYPE_ARRAY,
		"trash": TYPE_DICTIONARY, "fish": TYPE_DICTIONARY, "removed": TYPE_INT,
	}):
		return false
	if not SaveData.point_in(data.position, _walkable_bounds) or data.removed < 0 or not shop.can_restore_state(data.shop):
		return false
	if not bait.can_restore_state(data.get("bait", {}), data.shop.net):
		return false
	for id: StringName in data.shop.projects:
		if not cleanup_work.has_site(id):
			return false
	return sack.can_restore_state(data.sack, shop.capacity_for_tier(data.shop.sack), catalog) and \
		trash_manager.can_restore_state(data.trash, data.shop.net, _offshore_net.global_position.x) and \
		data.removed <= data.trash.count - data.trash.items.size() and \
		catchable_fish.can_restore_state(data.fish, catalog)


func restore_state(data: Dictionary, catalog: Dictionary[StringName, FishSpecies]) -> void:
	_player.global_position = data.position
	shop.restore_state(data.shop)
	bait.restore_state(data.get("bait", {}))
	sack.restore_state(data.sack, catalog)
	cleanup_work.restore_completed(data.shop.projects)
	var net_x: float = _offshore_net.global_position.x if shop.offshore_net_installed else -INF
	var span: Vector2 = trash_manager.restore_state(data.trash, net_x)
	if shop.offshore_net_installed:
		_offshore_net.deploy(span, true)
	catchable_fish.restore_state(data.fish, catalog)
	pollution.trash_collected = data.removed
	_water.set_visual_target(pollution.normalized_pollution, true)


func _shape_bounds(collider: CollisionShape2D) -> Rect2:
	return collider.global_transform * collider.shape.get_rect()


func _on_hook_landed(point: Vector2) -> void:
	_splash.play_at(point, pollution.normalized_pollution)


func _add_sand_details() -> void:
	var beach_area: Rect2 = Rect2(_beach.position + _beach.polygon[0], Vector2.ZERO)
	for point: Vector2 in _beach.polygon:
		beach_area = beach_area.expand(_beach.position + point)
	var grain: ColorRect = ColorRect.new()
	grain.position = beach_area.position
	grain.size = beach_area.size
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sand_material: ShaderMaterial = ShaderMaterial.new()
	sand_material.shader = SandShader
	grain.material = sand_material
	$Environment.add_child(grain)
	var sand_details: SandDetailsScript = SandDetailsScript.new()
	sand_details.area = beach_area.grow(-20.0)
	sand_details.area.size.x -= 60.0
	$Environment.add_child(sand_details)

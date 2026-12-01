extends CanvasLayer

signal back_requested
signal ending_requested

const SessionScript = preload("res://scripts/gameplay/session.gd")

var _card_backdrop: StyleBoxFlat = StyleBoxFlat.new()

@onready var _fish: HBoxContainer = %Fish
@onready var _trash: HBoxContainer = %Trash
@onready var _progress: Label = %Progress
@onready var _back: Button = %Back
@onready var _view_ending: Button = %ViewEnding


func _ready() -> void:
	_card_backdrop.bg_color = Color("#e2dec2")
	_card_backdrop.border_color = Color("#b2b99f")
	_card_backdrop.set_border_width_all(1)
	_card_backdrop.set_corner_radius_all(8)
	_back.pressed.connect(back_requested.emit)
	_view_ending.pressed.connect(ending_requested.emit)


func open(session: SessionScript) -> void:
	_clear_cards(_fish)
	_clear_cards(_trash)
	for species: FishSpecies in session.fish_catalog():
		var details: String = "%d–%d cm" % [species.minimum_length_cm, species.maximum_length_cm]
		if species.rarity == FishSpecies.Rarity.TROPHY:
			details += " · Trophy"
		_add_card(_fish, species.species_id, species.art, species.title, details,
			session.has_landed_fish(species.species_id))
	for index: int in OceanTrash.KIND_IDS.size():
		var id: StringName = OceanTrash.KIND_IDS[index]
		_add_card(_trash, id, OceanTrash.KIND_ART[index], OceanTrash.KIND_NAMES[index], "",
			session.has_landed_trash(id))
	var net_status: String = "Installed" if session.has_offshore_net() else "Still needed"
	_progress.text = "Offshore net · %s     |     Regular fish landed · %d/%d" % [
		net_status, session.regular_fish_landed(), session.regular_fish_total(),
	]
	_view_ending.visible = session.can_view_ending()
	show()
	_back.grab_focus()


func _clear_cards(row: HBoxContainer) -> void:
	for child: Node in row.get_children():
		row.remove_child(child)
		child.queue_free()


func _add_card(row: HBoxContainer, id: StringName, art: Texture2D, title: String, details: String, discovered: bool) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = id
	panel.custom_minimum_size.x = 160.0
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _card_backdrop)
	var padding: MarginContainer = MarginContainer.new()
	padding.add_theme_constant_override("margin_left", 6)
	padding.add_theme_constant_override("margin_right", 6)
	padding.add_theme_constant_override("margin_top", 6)
	padding.add_theme_constant_override("margin_bottom", 6)
	var stack: VBoxContainer = VBoxContainer.new()
	stack.add_theme_constant_override("separation", 4)
	var icon: TextureRect = TextureRect.new()
	icon.name = "Art"
	icon.custom_minimum_size.y = 48.0
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture = art
	icon.self_modulate = Color.WHITE if discovered else Color.BLACK
	var caption: Label = Label.new()
	caption.name = "Caption"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", 16)
	caption.text = title if discovered else "Undiscovered"
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	stack.add_child(icon)
	stack.add_child(caption)
	if not details.is_empty():
		var note: Label = Label.new()
		note.name = "Details"
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		note.add_theme_color_override("font_color", Color("#4a5a51"))
		note.add_theme_font_size_override("font_size", 14)
		note.text = details if discovered else ""
		stack.add_child(note)
	padding.add_child(stack)
	panel.add_child(padding)
	row.add_child(panel)

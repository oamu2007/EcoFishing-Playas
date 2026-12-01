class_name Sack
extends Node

signal contents_changed

const SaveData = preload("res://scripts/systems/save_data.gd")

class Entry extends RefCounted:
	var label: String
	var value: int
	var is_fish: bool
	var art: Texture2D
	var catch_id: StringName
	var length_cm: int

	func _init(catch_label: String, sale_value: int, caught_fish: bool, catch_art: Texture2D, id: StringName, length: int) -> void:
		label = catch_label
		value = sale_value
		is_fish = caught_fish
		art = catch_art
		catch_id = id
		length_cm = length

@export_range(1, 20) var capacity: int = 3
@export_range(0.0, 0.5) var full_slowdown: float = 0.12

var _items: Array[Entry] = []

var item_count: int:
	get:
		return _items.size()
var fish_count: int:
	get:
		var count: int = 0
		for item: Entry in _items:
			if item.is_fish:
				count += 1
		return count
var free_slots: int:
	get:
		return capacity - item_count
var movement_multiplier: float:
	get:
		return 1.0 - full_slowdown * float(item_count) / capacity


func store(label: String, sale_value: int, is_fish: bool, art: Texture2D = null, catch_id: StringName = &"", length_cm: int = 0) -> bool:
	if free_slots <= 0:
		return false
	_items.append(Entry.new(label, maxi(sale_value, 0), is_fish, art, catch_id, length_cm))
	contents_changed.emit()
	return true


func sale_total() -> int:
	var total: int = 0
	for item: Entry in _items:
		total += item.value
	return total


func entries() -> Array[Entry]:
	return _items.duplicate()


func has_entry(entry: Entry) -> bool:
	return _items.has(entry)


func sale_quote(selection: Array[Entry]) -> int:
	var total: int = 0
	var seen: Dictionary[Entry, bool] = {}
	for entry: Entry in selection:
		if not _items.has(entry) or seen.has(entry):
			return -1
		seen[entry] = true
		total += entry.value
	return total


func remove_entries(selection: Array[Entry]) -> void:
	_items = _items.filter(func(entry: Entry) -> bool: return not selection.has(entry))
	contents_changed.emit()


func expand(new_capacity: int) -> void:
	if new_capacity > capacity:
		capacity = new_capacity
		contents_changed.emit()


func capture_state() -> Array[Dictionary]:
	var records: Array[Dictionary] = []
	for entry: Entry in _items:
		records.append({"id": entry.catch_id, "value": entry.value, "fish": entry.is_fish, "length": entry.length_cm})
	return records


func can_restore_state(records: Array, saved_capacity: int, species_by_id: Dictionary[StringName, FishSpecies]) -> bool:
	if records.size() > saved_capacity:
		return false
	for record: Variant in records:
		if not record is Dictionary or not SaveData.has_types(record, {
			"id": TYPE_STRING_NAME, "value": TYPE_INT, "fish": TYPE_BOOL, "length": TYPE_INT,
		}):
			return false
		if not SaveData.integer_in(record.value, 0, 1000):
			return false
		if record.fish:
			var species: FishSpecies = species_by_id.get(record.id)
			if species == null or not SaveData.integer_in(record.length, species.minimum_length_cm, species.maximum_length_cm):
				return false
		elif not OceanTrash.KIND_IDS.has(record.id) or record.length != 0:
			return false
	return true


func restore_state(records: Array, species_by_id: Dictionary[StringName, FishSpecies]) -> void:
	_items.clear()
	for record: Dictionary in records:
		var id: StringName = record.id
		var length: int = record.length
		if record.fish:
			var species: FishSpecies = species_by_id[id]
			_items.append(Entry.new("%s (%d cm)" % [species.title, length], record.value, true, species.art, id, length))
		else:
			var kind: int = OceanTrash.KIND_IDS.find(id)
			_items.append(Entry.new(OceanTrash.KIND_NAMES[kind], record.value, false, OceanTrash.KIND_ART[kind], id, 0))
	contents_changed.emit()

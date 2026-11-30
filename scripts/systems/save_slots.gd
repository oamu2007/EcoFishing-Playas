extends RefCounted

enum Status { EMPTY, OCCUPIED, UNREADABLE }

const SLOT_COUNT: int = 3
const VERSION: int = 1
const DIGEST_SIZE: int = 32
const MAX_FILE_BYTES: int = 128 * 1024
const SaveData = preload("res://scripts/systems/save_data.gd")

var directory: String = "user://saves"


func read_slot(slot: int, validate: Callable) -> Dictionary:
	var result: Dictionary = {"status": Status.EMPTY}
	for copy: int in 2:
		var path: String = _path(slot, copy)
		if not FileAccess.file_exists(path):
			continue
		if result.status == Status.EMPTY:
			result.status = Status.UNREADABLE
		var record: Dictionary = _read_copy(path, validate)
		if not record.is_empty() and (result.status != Status.OCCUPIED or record.generation > result.generation):
			result = record
			result.status = Status.OCCUPIED
			result.copy = copy
	return result


func write_slot(slot: int, snapshot: Dictionary, validate: Callable) -> Error:
	if slot < 0 or slot >= SLOT_COUNT or not validate.call(snapshot):
		return ERR_INVALID_DATA
	var previous: Dictionary = read_slot(slot, validate)
	var copy: int = 1 - previous.copy if previous.status == Status.OCCUPIED else 0
	var generation: int = previous.get("generation", 0) + 1
	var bytes: PackedByteArray = var_to_bytes({
		"version": VERSION,
		"generation": generation,
		"timestamp": Time.get_datetime_string_from_system(false, true),
		"snapshot": snapshot,
	})
	if bytes.size() + DIGEST_SIZE > MAX_FILE_BYTES:
		return ERR_INVALID_DATA
	var dir_error: Error = DirAccess.make_dir_recursive_absolute(directory)
	if dir_error != OK:
		return dir_error
	var path: String = _path(slot, copy)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(_digest(bytes))
	file.store_buffer(bytes)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if write_error != OK:
		return write_error
	return OK if _read_copy(path, validate).get("generation", 0) == generation else ERR_FILE_CORRUPT


func _read_copy(path: String, validate: Callable) -> Dictionary:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() <= DIGEST_SIZE or file.get_length() > MAX_FILE_BYTES:
		return {}
	var checksum: PackedByteArray = file.get_buffer(DIGEST_SIZE)
	var bytes: PackedByteArray = file.get_buffer(file.get_length() - DIGEST_SIZE)
	if _digest(bytes) != checksum:
		return {}
	var decoded: Variant = bytes_to_var(bytes)
	if not decoded is Dictionary:
		return {}
	var record: Dictionary = decoded
	if not SaveData.has_types(record, {
		"version": TYPE_INT, "generation": TYPE_INT, "timestamp": TYPE_STRING, "snapshot": TYPE_DICTIONARY,
	}):
		return {}
	if record.version != VERSION or record.generation <= 0 or record.generation == 0x7FFFFFFFFFFFFFFF:
		return {}
	if record.timestamp.length() != 19 or not validate.call(record.snapshot):
		return {}
	return record


func _path(slot: int, copy: int) -> String:
	return directory.path_join("slot-%d-%d.save" % [slot + 1, copy])


func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var hash: HashingContext = HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish()

extends Node

var stages: Dictionary = {}
var entities: Dictionary = {}

func _ready() -> void:
	_load_stage_table()
	_load_entity_table()

func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("JSON file not found: " + path)
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Failed to open JSON file: " + path)
		return {}
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid JSON root in: " + path)
		return {}
	return parsed

func _load_stage_table() -> void:
	var data := _load_json("res://data/stage_table.json")
	stages.clear()
	for s in data.get("stages", []):
		var rid := int(s.get("room_id", 0))
		if rid > 0:
			stages[rid] = s

func _load_entity_table() -> void:
	var data := _load_json("res://data/entity_table.json")
	entities.clear()
	for e in data.get("entities", []):
		var eid := str(e.get("entity_id", ""))
		if eid != "":
			entities[eid] = e

func get_stage_meta(room_id: int) -> Dictionary:
	return stages.get(room_id, {
		"room_id": room_id,
		"sector_name": "UNKNOWN CHAMBER",
		"sector_theme": "DREAM_BRICK",
		"default_bombs": 3,
		"time_limit_sec": 0.0,
		"release": true
	})

func get_entity_meta(entity_id: String) -> Dictionary:
	return entities.get(entity_id, {})

func load_room_data(room_id: int) -> Dictionary:
	var path := "res://data/rooms/room_%02d.json" % room_id
	return _load_json(path)

func get_max_room_id() -> int:
	var max_id := 1
	for k in stages.keys():
		if int(k) > max_id:
			max_id = int(k)
	return max_id

func save_room_data(room_id: int, data: Dictionary) -> bool:
	var path := "res://data/rooms/room_%02d.json" % room_id
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		# Fallback to user:// if res:// is read-only (e.g. exported build)
		path = "user://room_%02d.json" % room_id
		file = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Failed to save room data for room %d" % room_id)
		return false
	file.store_string(JSON.stringify(data, "  "))
	return true

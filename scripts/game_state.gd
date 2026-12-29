extends Node

const SAVE_PATH := "user://save_data.json"
const CURRENT_SAVE_VER := 1

enum BombType {
	STANDARD = 0,
	MEGA = 1,
	CLUSTER = 2,
	DRILL = 3
}

var current_room_id: int = 1
var clear_max_room: int = 0
var total_gems: int = 0
var room_start_gems: int = 0

var bomb_counts: Dictionary = {
	BombType.STANDARD: 3,
	BombType.MEGA: 0,
	BombType.CLUSTER: 0,
	BombType.DRILL: 0
}
var selected_bomb_type: int = BombType.STANDARD
var portal_opened: bool = false

func _ready() -> void:
	load_save()

func load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		save_progress()
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	if int(parsed.get("save_ver", 0)) != CURRENT_SAVE_VER:
		save_progress()
		return
	clear_max_room = int(parsed.get("clear_max_room", 0))
	total_gems = int(parsed.get("total_gems", 0))
	current_room_id = maxi(1, int(parsed.get("last_room_id", 1)))

func save_progress() -> void:
	var data := {
		"save_ver": CURRENT_SAVE_VER,
		"last_room_id": current_room_id,
		"clear_max_room": clear_max_room,
		"total_gems": total_gems
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(data, "\t"))

func init_room_inventory(room_data: Dictionary, stage_meta: Dictionary) -> void:
	portal_opened = false
	room_start_gems = total_gems
	var inv: Dictionary = room_data.get("initial_bombs", {})
	bomb_counts[BombType.STANDARD] = int(inv.get("STANDARD", stage_meta.get("default_bombs", 3)))
	bomb_counts[BombType.MEGA] = int(inv.get("MEGA", 0))
	bomb_counts[BombType.CLUSTER] = int(inv.get("CLUSTER", 0))
	bomb_counts[BombType.DRILL] = int(inv.get("DRILL", 0))
	# Select first available bomb type
	selected_bomb_type = BombType.STANDARD
	for t in [BombType.STANDARD, BombType.MEGA, BombType.CLUSTER, BombType.DRILL]:
		if int(bomb_counts.get(t, 0)) > 0:
			selected_bomb_type = t
			break

func rollback_room_gems() -> void:
	total_gems = room_start_gems

func get_total_bombs() -> int:
	var sum := 0
	for k in bomb_counts.keys():
		sum += int(bomb_counts[k])
	return sum

func get_bomb_name(btype: int) -> String:
	match btype:
		BombType.STANDARD: return "STD"
		BombType.MEGA: return "MEGA"
		BombType.CLUSTER: return "CLST"
		BombType.DRILL: return "DRILL"
	return "STD"

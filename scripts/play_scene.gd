extends Node2D

const TILE_SIZE := 32
const BOARD_OFFSET := Vector2.ZERO
const MAX_ACTIVE_BOMBS := 3
const MIN_GRID_W := 12
const MAX_GRID_W := 44
const MIN_GRID_H := 8
const MAX_GRID_H := 26

const PlayerScript := preload("res://scripts/player.gd")
const BombScript := preload("res://scripts/bomb.gd")

var grid_w: int = 22
var grid_h: int = 13

# Tile grid: 2D array of dictionaries { "type": String, "body": StaticBody2D }
var grid: Array = []
var active_bombs: Array = []
var pickups: Array = []
var traps: Array = []
var arrows: Array = []
var eyes: Array = []
var kegs: Array = []
var particles: Array = []
var explosions: Array = []

var player: CharacterBody2D = null
var camera: Camera2D = null

var shake_timer: float = 0.0
var shake_strength: float = 0.0
var hitstop_timer: float = 0.0
var flash_timer: float = 0.0
var flash_color: Color = Color.WHITE
var transition_timer: float = 0.0
var is_transitioning: bool = false
var demo_completed: bool = false

# Editor & Test Play state
var editor_mode: bool = false
var draft_room_data: Dictionary = {}
var selected_brush: String = "B"
var hover_grid: Vector2i = Vector2i(-1, -1)
var preview_blast: bool = true

# HUD / Editor UI nodes
var lbl_room: Label
var lbl_bombs: Label
var lbl_gems: Label
var lbl_portal: Label
var lbl_types: Label
var lbl_banner: Label
var btn_toggle_mode: Button

var editor_panel: PanelContainer
var spin_room_id: SpinBox
var spin_grid_w: SpinBox
var spin_grid_h: SpinBox
var spin_std: SpinBox
var spin_mega: SpinBox
var spin_clst: SpinBox
var spin_drill: SpinBox
var lbl_editor_stats: Label
var lbl_editor_toast: Label
var brush_buttons: Dictionary = {}

const BRUSH_DEFS := [
	{"char": "#", "name": "Solid Wall"},
	{"char": "B", "name": "Soft Brick"},
	{"char": "C", "name": "Cracked Exit"},
	{"char": "H", "name": "Floor Hatch"},
	{"char": "K", "name": "Powder Keg"},
	{"char": "T", "name": "Arrow Trap"},
	{"char": "E", "name": "Watch Eye"},
	{"char": "^", "name": "Spikes"},
	{"char": "G", "name": "Gem"},
	{"char": "P", "name": "Bomb +1"},
	{"char": "S", "name": "Spawn"},
	{"char": ".", "name": "Eraser"}
]

func _ready() -> void:
	camera = Camera2D.new()
	add_child(camera)
	_build_hud()
	_build_editor_panel()
	load_room(GameState.current_room_id)

func _build_hud() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)

	# Top bar background (1280 x 56)
	var top_bg := ColorRect.new()
	top_bg.position = Vector2(0, 0)
	top_bg.size = Vector2(1280, 56)
	top_bg.color = Color("#12151E")
	ui.add_child(top_bg)

	lbl_room = Label.new()
	lbl_room.position = Vector2(20, 8)
	lbl_room.add_theme_color_override("font_color", Color("#E8DEC8"))
	lbl_room.add_theme_font_size_override("font_size", 18)
	ui.add_child(lbl_room)

	lbl_types = Label.new()
	lbl_types.position = Vector2(20, 32)
	lbl_types.add_theme_color_override("font_color", Color("#FF7A1A"))
	lbl_types.add_theme_font_size_override("font_size", 13)
	ui.add_child(lbl_types)

	btn_toggle_mode = Button.new()
	btn_toggle_mode.position = Vector2(980, 12)
	btn_toggle_mode.size = Vector2(170, 32)
	btn_toggle_mode.text = "EDITOR MODE (F1)"
	btn_toggle_mode.pressed.connect(_on_toggle_editor_pressed)
	ui.add_child(btn_toggle_mode)

	var lbl_reset_hint := Label.new()
	lbl_reset_hint.position = Vector2(1165, 18)
	lbl_reset_hint.text = "[R] RESET"
	lbl_reset_hint.add_theme_color_override("font_color", Color("#8C857B"))
	lbl_reset_hint.add_theme_font_size_override("font_size", 14)
	ui.add_child(lbl_reset_hint)

	# Bottom bar background (y = 660..720)
	var bot_bg := ColorRect.new()
	bot_bg.position = Vector2(0, 660)
	bot_bg.size = Vector2(1280, 60)
	bot_bg.color = Color("#12151E")
	ui.add_child(bot_bg)

	lbl_bombs = Label.new()
	lbl_bombs.position = Vector2(24, 668)
	lbl_bombs.add_theme_color_override("font_color", Color("#E8DEC8"))
	lbl_bombs.add_theme_font_size_override("font_size", 16)
	ui.add_child(lbl_bombs)

	lbl_gems = Label.new()
	lbl_gems.position = Vector2(190, 668)
	lbl_gems.add_theme_color_override("font_color", Color("#FFD166"))
	lbl_gems.add_theme_font_size_override("font_size", 16)
	ui.add_child(lbl_gems)

	lbl_portal = Label.new()
	lbl_portal.position = Vector2(340, 668)
	lbl_portal.add_theme_color_override("font_color", Color("#8C857B"))
	lbl_portal.add_theme_font_size_override("font_size", 16)
	ui.add_child(lbl_portal)

	var lbl_controls := Label.new()
	lbl_controls.position = Vector2(24, 694)
	lbl_controls.text = "A/D:Move  W:Jump  Space:Plant  E:Pick/Throw  F:Remote  Q/1-4:Bomb Type  F1:Editor/Test  R:Reset"
	lbl_controls.add_theme_color_override("font_color", Color("#8C857B"))
	lbl_controls.add_theme_font_size_override("font_size", 12)
	ui.add_child(lbl_controls)

	lbl_banner = Label.new()
	lbl_banner.position = Vector2(340, 310)
	lbl_banner.size = Vector2(600, 80)
	lbl_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_banner.add_theme_color_override("font_color", Color("#FF7A1A"))
	lbl_banner.add_theme_font_size_override("font_size", 24)
	lbl_banner.visible = false
	ui.add_child(lbl_banner)

	# Attach editor panel to the same CanvasLayer
	editor_panel = PanelContainer.new()
	editor_panel.position = Vector2(996, 60)
	editor_panel.size = Vector2(276, 596)
	editor_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#12151E")
	sb.border_color = Color("#252A38")
	sb.set_border_width_all(2)
	sb.set_content_margin_all(10)
	editor_panel.add_theme_stylebox_override("panel", sb)
	ui.add_child(editor_panel)

func _build_editor_panel() -> void:
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	editor_panel.add_child(vbox)

	var title := Label.new()
	title.text = "LEVEL EDITOR & SIMULATOR"
	title.add_theme_color_override("font_color", Color("#FF7A1A"))
	title.add_theme_font_size_override("font_size", 14)
	vbox.add_child(title)

	# Room ID + Load/Save row
	var row_file := HBoxContainer.new()
	vbox.add_child(row_file)
	var l_id := Label.new()
	l_id.text = "Room:"
	row_file.add_child(l_id)
	spin_room_id = SpinBox.new()
	spin_room_id.min_value = 1
	spin_room_id.max_value = 99
	spin_room_id.value = 1
	row_file.add_child(spin_room_id)
	var btn_load := Button.new()
	btn_load.text = "Load"
	btn_load.pressed.connect(_on_editor_load_pressed)
	row_file.add_child(btn_load)
	var btn_save := Button.new()
	btn_save.text = "Save"
	btn_save.pressed.connect(_on_editor_save_pressed)
	row_file.add_child(btn_save)

	# Flexible Grid W x H row
	var row_size := HBoxContainer.new()
	vbox.add_child(row_size)
	var l_w := Label.new()
	l_w.text = "W:"
	row_size.add_child(l_w)
	spin_grid_w = SpinBox.new()
	spin_grid_w.min_value = MIN_GRID_W
	spin_grid_w.max_value = MAX_GRID_W
	spin_grid_w.value = 22
	row_size.add_child(spin_grid_w)
	var l_h := Label.new()
	l_h.text = "H:"
	row_size.add_child(l_h)
	spin_grid_h = SpinBox.new()
	spin_grid_h.min_value = MIN_GRID_H
	spin_grid_h.max_value = MAX_GRID_H
	spin_grid_h.value = 13
	row_size.add_child(spin_grid_h)

	var row_size_btns := HBoxContainer.new()
	vbox.add_child(row_size_btns)
	var btn_resize := Button.new()
	btn_resize.text = "Apply Size"
	btn_resize.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_resize.pressed.connect(_on_editor_resize_pressed)
	row_size_btns.add_child(btn_resize)
	var btn_gen := Button.new()
	btn_gen.text = "Board Gen"
	btn_gen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_gen.pressed.connect(_on_editor_board_gen_pressed)
	row_size_btns.add_child(btn_gen)

	# Initial Bombs configuration
	var l_bombs := Label.new()
	l_bombs.text = "Initial Bombs:"
	l_bombs.add_theme_color_override("font_color", Color("#E8DEC8"))
	vbox.add_child(l_bombs)

	var bomb_grid := GridContainer.new()
	bomb_grid.columns = 2
	vbox.add_child(bomb_grid)
	spin_std = _add_bomb_spin(bomb_grid, "STD:")
	spin_mega = _add_bomb_spin(bomb_grid, "MEGA:")
	spin_clst = _add_bomb_spin(bomb_grid, "CLST:")
	spin_drill = _add_bomb_spin(bomb_grid, "DRILL:")

	# Brush Palette
	var l_brush := Label.new()
	l_brush.text = "Palette (L-Click:Paint / R-Click:Erase):"
	l_brush.add_theme_color_override("font_color", Color("#E8DEC8"))
	l_brush.add_theme_font_size_override("font_size", 11)
	vbox.add_child(l_brush)

	var pal_grid := GridContainer.new()
	pal_grid.columns = 2
	pal_grid.add_theme_constant_override("h_separation", 4)
	pal_grid.add_theme_constant_override("v_separation", 4)
	vbox.add_child(pal_grid)

	for bdef in BRUSH_DEFS:
		var ch: String = bdef["char"]
		var btn := Button.new()
		btn.text = "%s %s" % [ch, bdef["name"]]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(func(): _select_brush(ch))
		pal_grid.add_child(btn)
		brush_buttons[ch] = btn
	_select_brush("B")

	# Stats & Test Play button
	lbl_editor_stats = Label.new()
	lbl_editor_stats.add_theme_color_override("font_color", Color("#8C857B"))
	lbl_editor_stats.add_theme_font_size_override("font_size", 11)
	vbox.add_child(lbl_editor_stats)

	var btn_test := Button.new()
	btn_test.text = "▶ TEST PLAY (F1)"
	btn_test.pressed.connect(_on_toggle_editor_pressed)
	vbox.add_child(btn_test)

	lbl_editor_toast = Label.new()
	lbl_editor_toast.add_theme_color_override("font_color", Color("#FFD166"))
	lbl_editor_toast.add_theme_font_size_override("font_size", 11)
	lbl_editor_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(lbl_editor_toast)

func _add_bomb_spin(parent: Control, label_text: String) -> SpinBox:
	var h := HBoxContainer.new()
	parent.add_child(h)
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(44, 0)
	l.add_theme_font_size_override("font_size", 11)
	h.add_child(l)
	var sp := SpinBox.new()
	sp.min_value = 0
	sp.max_value = 20
	sp.value = 0
	sp.value_changed.connect(func(_v): _sync_bombs_from_ui())
	h.add_child(sp)
	return sp

func _select_brush(ch: String) -> void:
	selected_brush = ch
	for k in brush_buttons.keys():
		var b: Button = brush_buttons[k]
		if k == ch:
			b.modulate = Color("#FF7A1A")
		else:
			b.modulate = Color.WHITE

func _on_toggle_editor_pressed() -> void:
	editor_mode = not editor_mode
	editor_panel.visible = editor_mode
	if editor_mode:
		btn_toggle_mode.text = "▶ TEST PLAY (F1)"
		_sync_ui_from_draft()
		_build_board_from_data(draft_room_data, false)
	else:
		btn_toggle_mode.text = "EDITOR MODE (F1)"
		_sync_bombs_from_ui()
		_build_board_from_data(draft_room_data, true)
	_update_camera_fit()

func _sync_ui_from_draft() -> void:
	if draft_room_data.is_empty():
		return
	spin_room_id.value = int(draft_room_data.get("room_id", GameState.current_room_id))
	spin_grid_w.value = int(draft_room_data.get("grid_w", grid_w))
	spin_grid_h.value = int(draft_room_data.get("grid_h", grid_h))
	var inv: Dictionary = draft_room_data.get("initial_bombs", {})
	spin_std.value = int(inv.get("STANDARD", 3))
	spin_mega.value = int(inv.get("MEGA", 0))
	spin_clst.value = int(inv.get("CLUSTER", 0))
	spin_drill.value = int(inv.get("DRILL", 0))
	_update_editor_stats()

func _sync_bombs_from_ui() -> void:
	if draft_room_data.is_empty():
		return
	draft_room_data["initial_bombs"] = {
		"STANDARD": int(spin_std.value),
		"MEGA": int(spin_mega.value),
		"CLUSTER": int(spin_clst.value),
		"DRILL": int(spin_drill.value)
	}

func _on_editor_load_pressed() -> void:
	var rid := int(spin_room_id.value)
	var data := DataManager.load_room_data(rid)
	if data.is_empty():
		lbl_editor_toast.text = "Room %02d not found. Use Board Gen to create." % rid
		return
	GameState.current_room_id = rid
	draft_room_data = data.duplicate(true)
	_sync_ui_from_draft()
	_build_board_from_data(draft_room_data, false)
	_update_camera_fit()
	lbl_editor_toast.text = "Loaded room_%02d.json" % rid

func _on_editor_save_pressed() -> void:
	_sync_bombs_from_ui()
	var stats := _compute_room_stats()
	if stats["exits"] <= 0:
		lbl_editor_toast.text = "Warning: Need at least 1 Exit (C or H)!"
		return
	if not stats["has_spawn"]:
		lbl_editor_toast.text = "Warning: Need 1 Spawn (S)!"
		return
	var rid := int(spin_room_id.value)
	draft_room_data["room_id"] = rid
	if DataManager.save_room_data(rid, draft_room_data):
		lbl_editor_toast.text = "Saved data/rooms/room_%02d.json!" % rid
	else:
		lbl_editor_toast.text = "Error saving room_%02d.json" % rid

func _on_editor_resize_pressed() -> void:
	var new_w := clampi(int(spin_grid_w.value), MIN_GRID_W, MAX_GRID_W)
	var new_h := clampi(int(spin_grid_h.value), MIN_GRID_H, MAX_GRID_H)
	var old_rows: Array = draft_room_data.get("grid", [])
	var new_rows: Array = []
	for y in range(new_h):
		var row_chars := ""
		for x in range(new_w):
			if x == 0 or x == new_w - 1 or y == 0 or y == new_h - 1:
				row_chars += "#"
			elif y < old_rows.size() and x < str(old_rows[y]).length() and y < old_rows.size() - 1 and x < str(old_rows[y]).length() - 1:
				row_chars += str(old_rows[y])[x]
			else:
				row_chars += "."
		new_rows.append(row_chars)
	draft_room_data["grid_w"] = new_w
	draft_room_data["grid_h"] = new_h
	draft_room_data["grid"] = new_rows
	_build_board_from_data(draft_room_data, false)
	_update_camera_fit()
	_update_editor_stats()
	lbl_editor_toast.text = "Resized board to %dx%d" % [new_w, new_h]

func _on_editor_board_gen_pressed() -> void:
	var new_w := clampi(int(spin_grid_w.value), MIN_GRID_W, MAX_GRID_W)
	var new_h := clampi(int(spin_grid_h.value), MIN_GRID_H, MAX_GRID_H)
	var new_rows: Array = []
	for y in range(new_h):
		var row_chars := ""
		for x in range(new_w):
			if x == 0 or x == new_w - 1 or y == 0 or y == new_h - 1:
				row_chars += "#"
			elif x == 1 and y == new_h - 2:
				row_chars += "S"
			elif x == new_w - 2 and y == new_h - 2:
				row_chars += "C"
			else:
				row_chars += "."
		new_rows.append(row_chars)
	draft_room_data["room_id"] = int(spin_room_id.value)
	draft_room_data["grid_w"] = new_w
	draft_room_data["grid_h"] = new_h
	draft_room_data["grid"] = new_rows
	_sync_bombs_from_ui()
	_build_board_from_data(draft_room_data, false)
	_update_camera_fit()
	_update_editor_stats()
	lbl_editor_toast.text = "Generated %dx%d border!" % [new_w, new_h]

func load_room(room_id: int) -> void:
	GameState.current_room_id = room_id
	var room_data := DataManager.load_room_data(room_id)
	if room_data.is_empty():
		_clear_room()
		demo_completed = true
		lbl_banner.text = "ALL ROOMS CLEARED!\nPress [R] to Replay or [F1] to Edit"
		lbl_banner.visible = true
		return
	draft_room_data = room_data.duplicate(true)
	_build_board_from_data(draft_room_data, not editor_mode)
	_update_camera_fit()

func _build_board_from_data(room_data: Dictionary, spawn_player: bool) -> void:
	_clear_room()
	demo_completed = false
	is_transitioning = false
	lbl_banner.visible = false

	var rows: Array = room_data.get("grid", [])
	grid_h = int(room_data.get("grid_h", maxi(8, rows.size())))
	grid_w = int(room_data.get("grid_w", str(rows[0]).length() if rows.size() > 0 else 22))

	var stage_meta := DataManager.get_stage_meta(GameState.current_room_id)
	GameState.init_room_inventory(room_data, stage_meta)

	grid.resize(grid_h)
	var spawn_grid := Vector2i(1, maxi(1, grid_h - 2))

	for y in range(grid_h):
		var row_arr: Array = []
		row_arr.resize(grid_w)
		var row_str: String = str(rows[y]) if y < rows.size() else ""
		for x in range(grid_w):
			var ch := row_str[x] if x < row_str.length() else "#"
			var cell := {"type": "empty", "body": null}
			match ch:
				"#":
					cell["type"] = "solid_wall"
					cell["body"] = _create_tile_body(x, y)
				"B":
					cell["type"] = "soft_brick"
					cell["body"] = _create_tile_body(x, y)
				"C":
					cell["type"] = "cracked_wall"
					cell["body"] = _create_tile_body(x, y)
				"H":
					cell["type"] = "hazard_hatch"
					cell["body"] = _create_tile_body(x, y)
				"K":
					cell["type"] = "powder_keg"
					cell["body"] = _create_tile_body(x, y)
					kegs.append({"gx": x, "gy": y, "fuse": -1.0})
				"T":
					cell["type"] = "arrow_trap"
					cell["body"] = _create_tile_body(x, y)
					traps.append({"gx": x, "gy": y, "timer": 1.2, "dir": -1})
				"^":
					cell["type"] = "spikes"
				"G":
					pickups.append({"type": "gem", "pos": _grid_to_world(x, y)})
				"P":
					pickups.append({"type": "bomb", "pos": _grid_to_world(x, y)})
				"E":
					eyes.append({"pos": _grid_to_world(x, y), "stun": 0.0})
				"S":
					spawn_grid = Vector2i(x, y)
			row_arr[x] = cell
		grid[y] = row_arr

	if spawn_player:
		player = PlayerScript.new()
		player.position = _grid_to_world(spawn_grid.x, spawn_grid.y)
		player.request_plant_bomb.connect(_on_player_plant_bomb)
		player.request_pickup_bomb.connect(_on_player_pickup_bomb)
		player.request_throw_bomb.connect(_on_player_throw_bomb)
		player.died.connect(_on_player_died)
		add_child(player)

	_update_hud()
	_update_editor_stats()
	queue_redraw()

func _update_camera_fit() -> void:
	if camera == null:
		return
	var board_w := float(grid_w * TILE_SIZE)
	var board_h := float(grid_h * TILE_SIZE)
	var avail_w := 972.0 if editor_mode else 1240.0
	var avail_h := 584.0
	var z := minf(avail_w / board_w, avail_h / board_h)
	z = clampf(z, 0.5, 2.2)
	camera.zoom = Vector2(z, z)
	# Shift camera center so the board sits centered in the available viewport
	var view_center_x := 498.0 if editor_mode else 640.0
	var screen_offset_x := (640.0 - view_center_x) / z
	var screen_offset_y := (360.0 - 358.0) / z
	camera.position = Vector2(board_w * 0.5 + screen_offset_x, board_h * 0.5 + screen_offset_y)

func _clear_room() -> void:
	for child in get_children():
		if child != camera and not (child is CanvasLayer):
			child.queue_free()
	grid.clear()
	active_bombs.clear()
	pickups.clear()
	traps.clear()
	arrows.clear()
	eyes.clear()
	kegs.clear()
	particles.clear()
	explosions.clear()
	player = null

func _create_tile_body(gx: int, gy: int) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = _grid_to_world(gx, gy)
	body.collision_layer = 1
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(TILE_SIZE, TILE_SIZE)
	col.shape = shape
	body.add_child(col)
	add_child(body)
	return body

func _grid_to_world(gx: int, gy: int) -> Vector2:
	return BOARD_OFFSET + Vector2(gx * TILE_SIZE + TILE_SIZE * 0.5, gy * TILE_SIZE + TILE_SIZE * 0.5)

func _world_to_grid(pos: Vector2) -> Vector2i:
	var local := pos - BOARD_OFFSET
	return Vector2i(clampi(int(floor(local.x / TILE_SIZE)), 0, grid_w - 1), clampi(int(floor(local.y / TILE_SIZE)), 0, grid_h - 1))

func _process(delta: float) -> void:
	if Input.is_action_just_pressed("toggle_editor"):
		_on_toggle_editor_pressed()
		return

	if editor_mode:
		_handle_bomb_selection_input()
		_process_editor_input()
		_update_hud()
		queue_redraw()
		return

	if hitstop_timer > 0.0:
		hitstop_timer -= delta
		return

	if Input.is_action_just_pressed("reset_room"):
		if demo_completed:
			load_room(1)
		else:
			_trigger_reset(false)
		return

	if demo_completed or is_transitioning:
		if is_transitioning:
			transition_timer -= delta
			if transition_timer <= 0.0:
				load_room(GameState.current_room_id + 1)
		return

	_handle_bomb_selection_input()

	if Input.is_action_just_pressed("remote_detonate"):
		_trigger_remote_detonation()

	if shake_timer > 0.0:
		shake_timer -= delta
		camera.offset = Vector2(randf_range(-shake_strength, shake_strength), randf_range(-shake_strength, shake_strength))
	else:
		camera.offset = Vector2.ZERO

	if flash_timer > 0.0:
		flash_timer -= delta

	_update_kegs(delta)
	_update_traps_and_arrows(delta)
	_update_eyes(delta)
	_update_pickups()
	_update_spikes_and_portal()
	_update_vfx(delta)
	_update_hud()
	queue_redraw()

func _process_editor_input() -> void:
	var vp_mouse := get_viewport().get_mouse_position()
	# Ignore clicks over HUD or right editor panel
	if vp_mouse.y < 56.0 or vp_mouse.y > 660.0 or vp_mouse.x >= 996.0:
		hover_grid = Vector2i(-1, -1)
		return

	var world_m := get_global_mouse_position()
	var gx := int(floor(world_m.x / TILE_SIZE))
	var gy := int(floor(world_m.y / TILE_SIZE))
	if gx < 0 or gx >= grid_w or gy < 0 or gy >= grid_h:
		hover_grid = Vector2i(-1, -1)
		return
	hover_grid = Vector2i(gx, gy)

	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_paint_cell(gx, gy, selected_brush)
	elif Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_paint_cell(gx, gy, ".")

func _paint_cell(gx: int, gy: int, ch: String) -> void:
	var rows: Array = draft_room_data.get("grid", [])
	if gy >= rows.size():
		return
	var row_str: String = str(rows[gy])
	if gx >= row_str.length() or row_str[gx] == ch:
		return

	# Ensure single spawn point
	if ch == "S":
		for y in range(rows.size()):
			rows[y] = str(rows[y]).replace("S", ".")
		row_str = str(rows[gy])

	rows[gy] = row_str.substr(0, gx) + ch + row_str.substr(gx + 1)
	_build_board_from_data(draft_room_data, false)

func _compute_room_stats() -> Dictionary:
	var rows: Array = draft_room_data.get("grid", [])
	var exits := 0
	var bricks := 0
	var keg_cnt := 0
	var hazards := 0
	var gems := 0
	var has_spawn := false
	for r in rows:
		var s := str(r)
		for i in range(s.length()):
			match s[i]:
				"C", "H": exits += 1
				"B": bricks += 1
				"K": keg_cnt += 1
				"T", "E", "^": hazards += 1
				"G": gems += 1
				"S": has_spawn = true
	return {
		"exits": exits,
		"bricks": bricks,
		"kegs": keg_cnt,
		"hazards": hazards,
		"gems": gems,
		"has_spawn": has_spawn
	}

func _update_editor_stats() -> void:
	if lbl_editor_stats == null:
		return
	var st := _compute_room_stats()
	lbl_editor_stats.text = "Size:%dx%d  Exits:%d  Bricks:%d  Kegs:%d\nHazards:%d  Gems:%d  Spawn:%s" % [
		grid_w, grid_h, st["exits"], st["bricks"], st["kegs"], st["hazards"], st["gems"], "OK" if st["has_spawn"] else "MISSING"
	]

func _handle_bomb_selection_input() -> void:
	if Input.is_action_just_pressed("bomb_cycle"):
		GameState.selected_bomb_type = (GameState.selected_bomb_type + 1) % 4
	elif Input.is_key_pressed(KEY_1):
		GameState.selected_bomb_type = GameState.BombType.STANDARD
	elif Input.is_key_pressed(KEY_2):
		GameState.selected_bomb_type = GameState.BombType.MEGA
	elif Input.is_key_pressed(KEY_3):
		GameState.selected_bomb_type = GameState.BombType.CLUSTER
	elif Input.is_key_pressed(KEY_4):
		GameState.selected_bomb_type = GameState.BombType.DRILL

func _on_player_plant_bomb(world_pos: Vector2, facing: int) -> void:
	if active_bombs.size() >= MAX_ACTIVE_BOMBS:
		return
	var btype := GameState.selected_bomb_type
	if int(GameState.bomb_counts.get(btype, 0)) <= 0:
		var found := -1
		for t in [0, 1, 2, 3]:
			if int(GameState.bomb_counts.get(t, 0)) > 0:
				found = t
				break
		if found == -1:
			flash_timer = 0.2
			flash_color = Color(1.0, 0.2, 0.2, 0.35)
			return
		btype = found
		GameState.selected_bomb_type = found

	GameState.bomb_counts[btype] = int(GameState.bomb_counts[btype]) - 1
	var g := _world_to_grid(world_pos)
	var bomb := BombScript.new()
	bomb.position = _grid_to_world(g.x, g.y)
	bomb.setup(btype, facing, 1.8, false)
	bomb.detonated.connect(_on_bomb_detonated)
	add_child(bomb)
	active_bombs.append(bomb)

func _on_player_pickup_bomb(p: Node2D) -> void:
	for b in active_bombs:
		if is_instance_valid(b) and not b.exploded and not b.is_carried:
			if b.global_position.distance_to(p.global_position) < 38.0:
				b.is_carried = true
				b.carrier = p
				p.carried_bomb = b
				return

func _on_player_throw_bomb(b: Node2D, vel: Vector2) -> void:
	if is_instance_valid(b) and not b.exploded:
		b.is_carried = false
		b.carrier = null
		b.velocity = vel

func _trigger_remote_detonation() -> void:
	var idx := 0
	for b in active_bombs:
		if is_instance_valid(b) and not b.exploded:
			b.trigger_chain_fuse(0.05 + idx * 0.18)
			idx += 1

func _on_bomb_detonated(bomb_node: Node2D, world_pos: Vector2, bomb_type: int, facing_dir: int, is_mini: bool) -> void:
	active_bombs.erase(bomb_node)
	var center := _world_to_grid(world_pos)
	var cells := _get_blast_cells(center, GameState.BombType.STANDARD if is_mini else bomb_type, facing_dir)

	if not is_mini and bomb_type == GameState.BombType.MEGA:
		hitstop_timer = 0.06
	elif not is_mini and bomb_type == GameState.BombType.CLUSTER:
		for dir_x in [-1, 1]:
			var mini := BombScript.new()
			mini.position = world_pos + Vector2(0, -6)
			mini.setup(GameState.BombType.STANDARD, dir_x, 0.45, true)
			mini.velocity = Vector2(dir_x * 165.0, -200.0)
			mini.detonated.connect(_on_bomb_detonated)
			add_child(mini)
			active_bombs.append(mini)

	_resolve_explosion_cells(cells, not is_mini and bomb_type == GameState.BombType.MEGA)

func _get_blast_cells(center: Vector2i, bomb_type: int, facing_dir: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if bomb_type == GameState.BombType.STANDARD or bomb_type == GameState.BombType.CLUSTER:
		cells = [center, center + Vector2i(1, 0), center + Vector2i(-1, 0), center + Vector2i(0, 1), center + Vector2i(0, -1)]
	elif bomb_type == GameState.BombType.MEGA:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				cells.append(center + Vector2i(dx, dy))
	elif bomb_type == GameState.BombType.DRILL:
		cells.append(center)
		for step in range(1, 5):
			var target := center + Vector2i(facing_dir * step, 0)
			if target.x < 0 or target.x >= grid_w:
				break
			cells.append(target)
			if grid[target.y][target.x]["type"] == "solid_wall":
				break
	return cells

func _resolve_explosion_cells(cells: Array[Vector2i], is_mega: bool) -> void:
	shake_timer = 0.28 if is_mega else 0.18
	shake_strength = 6.0 if is_mega else 3.5

	for c in cells:
		if c.x < 0 or c.x >= grid_w or c.y < 0 or c.y >= grid_h:
			continue
		var cell_pos := _grid_to_world(c.x, c.y)
		explosions.append({"pos": cell_pos, "timer": 0.22})

		var tile: Dictionary = grid[c.y][c.x]
		var ttype: String = tile["type"]
		if ttype == "soft_brick" or ttype == "arrow_trap":
			_destroy_tile(c.x, c.y)
			_spawn_debris(cell_pos, Color("#6B3A2E"))
			if ttype == "arrow_trap":
				for i in range(traps.size() - 1, -1, -1):
					if traps[i]["gx"] == c.x and traps[i]["gy"] == c.y:
						traps.remove_at(i)
		elif ttype == "cracked_wall" or ttype == "hazard_hatch":
			_open_portal_at(c.x, c.y)
			_spawn_debris(cell_pos, Color("#FF7A1A"))
		elif ttype == "powder_keg":
			for k in kegs:
				if k["gx"] == c.x and k["gy"] == c.y and k["fuse"] < 0.0:
					k["fuse"] = 0.28

		for b in active_bombs:
			if is_instance_valid(b) and not b.exploded:
				if b.global_position.distance_to(cell_pos) < 34.0:
					b.trigger_chain_fuse(0.20)

		for e in eyes:
			if e["pos"].distance_to(cell_pos) < 76.0:
				e["stun"] = 4.0

		if player != null and not player.is_dead:
			if player.global_position.distance_to(cell_pos) < 22.0:
				player.die()

func _destroy_tile(gx: int, gy: int) -> void:
	var tile: Dictionary = grid[gy][gx]
	if tile["body"] != null and is_instance_valid(tile["body"]):
		tile["body"].queue_free()
	tile["body"] = null
	tile["type"] = "empty"

func _open_portal_at(gx: int, gy: int) -> void:
	_destroy_tile(gx, gy)
	grid[gy][gx]["type"] = "open_portal"
	GameState.portal_opened = true

func _spawn_debris(pos: Vector2, col: Color) -> void:
	for i in range(6):
		particles.append({
			"pos": pos,
			"vel": Vector2(randf_range(-120, 120), randf_range(-180, -30)),
			"color": col,
			"timer": 0.45
		})

func _update_kegs(delta: float) -> void:
	for i in range(kegs.size() - 1, -1, -1):
		var k: Dictionary = kegs[i]
		if k["fuse"] >= 0.0:
			k["fuse"] -= delta
			if k["fuse"] <= 0.0:
				var gx: int = k["gx"]
				var gy: int = k["gy"]
				kegs.remove_at(i)
				_destroy_tile(gx, gy)
				var mega_cells: Array[Vector2i] = []
				for dy in range(-1, 2):
					for dx in range(-1, 2):
						mega_cells.append(Vector2i(gx + dx, gy + dy))
				hitstop_timer = 0.06
				_resolve_explosion_cells(mega_cells, true)

func _update_traps_and_arrows(delta: float) -> void:
	for t in traps:
		t["timer"] -= delta
		if t["timer"] <= 0.0:
			t["timer"] = 2.4
			var pos := _grid_to_world(t["gx"], t["gy"]) + Vector2(t["dir"] * 18.0, 0)
			arrows.append({"pos": pos, "vel": Vector2(t["dir"] * 170.0, 0)})

	for i in range(arrows.size() - 1, -1, -1):
		var a: Dictionary = arrows[i]
		a["pos"] += a["vel"] * delta
		var g := _world_to_grid(a["pos"])
		var ttype: String = grid[g.y][g.x]["type"]
		if ttype in ["solid_wall", "soft_brick", "cracked_wall", "powder_keg"]:
			arrows.remove_at(i)
			continue
		if player != null and not player.is_dead and a["pos"].distance_to(player.global_position) < 16.0:
			arrows.remove_at(i)
			player.die()

func _update_eyes(delta: float) -> void:
	for e in eyes:
		if e["stun"] > 0.0:
			e["stun"] = maxf(0.0, e["stun"] - delta)

func _update_pickups() -> void:
	if player == null or player.is_dead:
		return
	for i in range(pickups.size() - 1, -1, -1):
		var p: Dictionary = pickups[i]
		if p["pos"].distance_to(player.global_position) < 22.0:
			if p["type"] == "gem":
				GameState.total_gems += 1
			elif p["type"] == "bomb":
				GameState.bomb_counts[GameState.BombType.STANDARD] = int(GameState.bomb_counts[GameState.BombType.STANDARD]) + 1
			pickups.remove_at(i)

func _update_spikes_and_portal() -> void:
	if player == null or player.is_dead:
		return
	var g := _world_to_grid(player.global_position + Vector2(0, 8))
	var ttype: String = grid[g.y][g.x]["type"]
	if ttype == "spikes":
		player.die()
		return
	var gc := _world_to_grid(player.global_position)
	if grid[gc.y][gc.x]["type"] == "open_portal" or ttype == "open_portal":
		is_transitioning = true
		transition_timer = 0.4
		GameState.clear_max_room = maxi(GameState.clear_max_room, GameState.current_room_id)
		GameState.save_progress()

func _on_player_died() -> void:
	_trigger_reset(true)

func _trigger_reset(rollback_gems: bool) -> void:
	if rollback_gems:
		GameState.rollback_room_gems()
	flash_timer = 0.15
	flash_color = Color(1, 1, 1, 0.5)
	_build_board_from_data(draft_room_data, true)

func _update_vfx(delta: float) -> void:
	for i in range(explosions.size() - 1, -1, -1):
		explosions[i]["timer"] -= delta
		if explosions[i]["timer"] <= 0.0:
			explosions.remove_at(i)
	for i in range(particles.size() - 1, -1, -1):
		particles[i]["timer"] -= delta
		particles[i]["vel"].y += 450.0 * delta
		particles[i]["pos"] += particles[i]["vel"] * delta
		if particles[i]["timer"] <= 0.0:
			particles.remove_at(i)

func _update_hud() -> void:
	var meta := DataManager.get_stage_meta(GameState.current_room_id)
	var mode_tag := " [EDITOR]" if editor_mode else ""
	lbl_room.text = "ROOM %02d (%dx%d)  -  %s%s" % [GameState.current_room_id, grid_w, grid_h, str(meta.get("sector_name", "")), mode_tag]
	lbl_bombs.text = "BOMBS: %02d" % GameState.get_total_bombs()
	lbl_gems.text = "GEMS: %02d" % GameState.total_gems

	if GameState.portal_opened:
		lbl_portal.text = "PORTAL: OPEN!"
		lbl_portal.add_theme_color_override("font_color", Color("#FF7A1A"))
	else:
		lbl_portal.text = "PORTAL: LOCKED"
		lbl_portal.add_theme_color_override("font_color", Color("#8C857B"))

	var s_parts: Array[String] = []
	for t in [0, 1, 2, 3]:
		var nm := GameState.get_bomb_name(t)
		var cnt := int(GameState.bomb_counts.get(t, 0))
		if t == GameState.selected_bomb_type:
			s_parts.append("[%d:%s(%d)]" % [t + 1, nm, cnt])
		else:
			s_parts.append("%d:%s(%d)" % [t + 1, nm, cnt])
	lbl_types.text = "  ".join(s_parts)

func _draw() -> void:
	if grid.is_empty():
		return

	# Metal frame around flexible board
	draw_rect(Rect2(BOARD_OFFSET - Vector2(4, 4), Vector2(grid_w * TILE_SIZE + 8, grid_h * TILE_SIZE + 8)), Color("#252A38"), false, 4.0)

	# Subtle grid lines in editor mode
	if editor_mode:
		for x in range(1, grid_w):
			draw_line(Vector2(x * TILE_SIZE, 0), Vector2(x * TILE_SIZE, grid_h * TILE_SIZE), Color(1, 1, 1, 0.06), 1.0)
		for y in range(1, grid_h):
			draw_line(Vector2(0, y * TILE_SIZE), Vector2(grid_w * TILE_SIZE, y * TILE_SIZE), Color(1, 1, 1, 0.06), 1.0)

	for y in range(grid_h):
		for x in range(grid_w):
			var ttype: String = grid[y][x]["type"]
			if ttype == "empty":
				continue
			var r := Rect2(BOARD_OFFSET + Vector2(x * TILE_SIZE, y * TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE))
			match ttype:
				"solid_wall":
					draw_rect(r, Color("#8C857B"))
					draw_rect(r.grow(-2), Color("#5D5852"), false, 2.0)
				"soft_brick":
					draw_rect(r, Color("#6B3A2E"))
					draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(12, 12)), Color("#82483A"))
					draw_rect(Rect2(r.position + Vector2(18, 18), Vector2(12, 12)), Color("#82483A"))
				"cracked_wall":
					draw_rect(r, Color("#6B3A2E"))
					draw_line(r.position + Vector2(6, 4), r.position + Vector2(18, 16), Color("#FF7A1A"), 3.0)
					draw_line(r.position + Vector2(18, 16), r.position + Vector2(12, 28), Color("#FF7A1A"), 3.0)
				"hazard_hatch":
					draw_rect(r, Color("#2B3040"))
					draw_rect(r.grow(-4), Color("#FF7A1A"), false, 3.0)
					draw_line(r.position + Vector2(6, 6), r.position + Vector2(26, 26), Color("#FFD166"), 2.0)
				"open_portal":
					draw_rect(r, Color("#0C0E14"))
					draw_rect(r.grow(-3), Color("#FF7A1A"), false, 3.0)
					draw_rect(r.grow(-10), Color("#FF7A1A"))
				"powder_keg":
					draw_rect(r.grow(-3), Color("#A63A24"))
					draw_rect(Rect2(r.position + Vector2(4, 12), Vector2(24, 6)), Color("#FF7A1A"))
				"arrow_trap":
					draw_rect(r, Color("#494D5C"))
					draw_rect(Rect2(r.position + Vector2(4, 12), Vector2(8, 8)), Color("#FF7A1A"))
				"spikes":
					for s in range(3):
						var sx := r.position.x + s * 10 + 2
						var sy := r.position.y + 32
						draw_colored_polygon(PackedVector2Array([Vector2(sx, sy), Vector2(sx + 5, sy - 14), Vector2(sx + 10, sy)]), Color("#E8DEC8"))

	# Draw Spawn marker in editor mode
	if editor_mode:
		var rows: Array = draft_room_data.get("grid", [])
		for y in range(rows.size()):
			var s := str(rows[y])
			var sx := s.find("S")
			if sx != -1:
				var sr := Rect2(Vector2(sx * TILE_SIZE, y * TILE_SIZE), Vector2(TILE_SIZE, TILE_SIZE))
				draw_rect(sr.grow(-4), Color(0.3, 0.9, 0.5, 0.45))

	for e in eyes:
		var ep: Vector2 = e["pos"]
		draw_circle(ep, 13.0, Color("#E8DEC8"))
		if e["stun"] > 0.0:
			draw_line(ep - Vector2(6, 6), ep + Vector2(6, 6), Color("#FF7A1A"), 2.5)
			draw_line(ep + Vector2(-6, 6), ep + Vector2(6, -6), Color("#FF7A1A"), 2.5)
		else:
			var look := Vector2.ZERO
			if player != null:
				look = (player.global_position - ep).normalized() * 5.0
			draw_circle(ep + look, 5.0, Color("#FF7A1A"))
			draw_circle(ep + look, 2.0, Color("#1A1E29"))

	for p in pickups:
		var pp: Vector2 = p["pos"]
		if p["type"] == "gem":
			draw_colored_polygon(PackedVector2Array([pp + Vector2(0, -9), pp + Vector2(8, 0), pp + Vector2(0, 9), pp + Vector2(-8, 0)]), Color("#FFD166"))
		else:
			draw_rect(Rect2(pp - Vector2(7, 7), Vector2(14, 14)), Color("#FF7A1A"))
			draw_rect(Rect2(pp - Vector2(3, 3), Vector2(6, 6)), Color("#E8DEC8"))

	for a in arrows:
		var ap: Vector2 = a["pos"]
		draw_rect(Rect2(ap - Vector2(8, 2), Vector2(16, 4)), Color("#E8DEC8"))

	for ex in explosions:
		var alpha := clampf(ex["timer"] / 0.22, 0.0, 1.0)
		draw_rect(Rect2(ex["pos"] - Vector2(16, 16), Vector2(32, 32)), Color(1.0, 0.48, 0.1, alpha))
	for pt in particles:
		draw_rect(Rect2(pt["pos"] - Vector2(3, 3), Vector2(6, 6)), pt["color"])

	# Editor hover cursor & blast radius preview
	if editor_mode and hover_grid.x >= 0 and hover_grid.y >= 0:
		if preview_blast:
			var preview_cells := _get_blast_cells(hover_grid, GameState.selected_bomb_type, 1)
			for pc in preview_cells:
				if pc.x >= 0 and pc.x < grid_w and pc.y >= 0 and pc.y < grid_h:
					draw_rect(Rect2(pc.x * TILE_SIZE, pc.y * TILE_SIZE, TILE_SIZE, TILE_SIZE), Color(1.0, 0.48, 0.1, 0.22))
		draw_rect(Rect2(hover_grid.x * TILE_SIZE, hover_grid.y * TILE_SIZE, TILE_SIZE, TILE_SIZE), Color("#E8DEC8"), false, 2.0)

	if flash_timer > 0.0:
		draw_rect(Rect2(-500, -500, 3000, 2000), flash_color)

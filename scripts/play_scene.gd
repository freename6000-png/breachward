extends Node2D

const TILE_SIZE := 32
const GRID_W := 16
const GRID_H := 11
const BOARD_OFFSET := Vector2(64, 68)
const MAX_ACTIVE_BOMBS := 3

const PlayerScript := preload("res://scripts/player.gd")
const BombScript := preload("res://scripts/bomb.gd")

# Tile grid: 2D array of dictionaries { "type": String, "node": Node2D }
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

# HUD labels
var lbl_room: Label
var lbl_bombs: Label
var lbl_gems: Label
var lbl_portal: Label
var lbl_types: Label
var lbl_banner: Label

func _ready() -> void:
	_build_hud()
	camera = Camera2D.new()
	camera.position = Vector2(320, 240)
	add_child(camera)
	load_room(GameState.current_room_id)

func _build_hud() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)

	# Top bar background
	var top_bg := ColorRect.new()
	top_bg.position = Vector2(0, 0)
	top_bg.size = Vector2(640, 60)
	top_bg.color = Color("#12151E")
	ui.add_child(top_bg)

	lbl_room = Label.new()
	lbl_room.position = Vector2(16, 10)
	lbl_room.add_theme_color_override("font_color", Color("#E8DEC8"))
	lbl_room.add_theme_font_size_override("font_size", 16)
	ui.add_child(lbl_room)

	lbl_types = Label.new()
	lbl_types.position = Vector2(16, 34)
	lbl_types.add_theme_color_override("font_color", Color("#FF7A1A"))
	lbl_types.add_theme_font_size_override("font_size", 12)
	ui.add_child(lbl_types)

	var lbl_reset_hint := Label.new()
	lbl_reset_hint.position = Vector2(540, 14)
	lbl_reset_hint.text = "[R] RESET"
	lbl_reset_hint.add_theme_color_override("font_color", Color("#8C857B"))
	lbl_reset_hint.add_theme_font_size_override("font_size", 13)
	ui.add_child(lbl_reset_hint)

	# Bottom bar background
	var bot_bg := ColorRect.new()
	bot_bg.position = Vector2(0, 424)
	bot_bg.size = Vector2(640, 56)
	bot_bg.color = Color("#12151E")
	ui.add_child(bot_bg)

	lbl_bombs = Label.new()
	lbl_bombs.position = Vector2(24, 430)
	lbl_bombs.add_theme_color_override("font_color", Color("#E8DEC8"))
	lbl_bombs.add_theme_font_size_override("font_size", 15)
	ui.add_child(lbl_bombs)

	lbl_gems = Label.new()
	lbl_gems.position = Vector2(170, 430)
	lbl_gems.add_theme_color_override("font_color", Color("#FFD166"))
	lbl_gems.add_theme_font_size_override("font_size", 15)
	ui.add_child(lbl_gems)

	lbl_portal = Label.new()
	lbl_portal.position = Vector2(310, 430)
	lbl_portal.add_theme_color_override("font_color", Color("#8C857B"))
	lbl_portal.add_theme_font_size_override("font_size", 15)
	ui.add_child(lbl_portal)

	var lbl_controls := Label.new()
	lbl_controls.position = Vector2(24, 456)
	lbl_controls.text = "A/D:Move  W:Jump  Space:Plant  E:Pick/Throw  F:Remote  Q/1-4:Type  R:Reset"
	lbl_controls.add_theme_color_override("font_color", Color("#8C857B"))
	lbl_controls.add_theme_font_size_override("font_size", 11)
	ui.add_child(lbl_controls)

	lbl_banner = Label.new()
	lbl_banner.position = Vector2(120, 210)
	lbl_banner.size = Vector2(400, 60)
	lbl_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_banner.add_theme_color_override("font_color", Color("#FF7A1A"))
	lbl_banner.add_theme_font_size_override("font_size", 22)
	lbl_banner.visible = false
	ui.add_child(lbl_banner)

func load_room(room_id: int) -> void:
	_clear_room()
	demo_completed = false
	is_transitioning = false
	lbl_banner.visible = false

	GameState.current_room_id = room_id
	var stage_meta := DataManager.get_stage_meta(room_id)
	var room_data := DataManager.load_room_data(room_id)
	if room_data.is_empty():
		demo_completed = true
		lbl_banner.text = "ALL PROTOTYPE ROOMS CLEARED!\nPress [R] to Replay"
		lbl_banner.visible = true
		return

	GameState.init_room_inventory(room_data, stage_meta)

	# Initialize 16x11 grid
	grid.resize(GRID_H)
	var rows: Array = room_data.get("grid", [])
	var spawn_grid := Vector2i(1, 6)

	for y in range(GRID_H):
		var row_arr: Array = []
		row_arr.resize(GRID_W)
		var row_str: String = str(rows[y]) if y < rows.size() else "################"
		for x in range(GRID_W):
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

	# Spawn player
	player = PlayerScript.new()
	player.position = _grid_to_world(spawn_grid.x, spawn_grid.y)
	player.request_plant_bomb.connect(_on_player_plant_bomb)
	player.request_pickup_bomb.connect(_on_player_pickup_bomb)
	player.request_throw_bomb.connect(_on_player_throw_bomb)
	player.died.connect(_on_player_died)
	add_child(player)

	_update_hud()
	queue_redraw()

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
	return Vector2i(clampi(int(floor(local.x / TILE_SIZE)), 0, GRID_W - 1), clampi(int(floor(local.y / TILE_SIZE)), 0, GRID_H - 1))

func _process(delta: float) -> void:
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

	# Camera shake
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
		# Fallback to any available bomb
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
	var cells: Array[Vector2i] = []

	if is_mini or bomb_type == GameState.BombType.STANDARD:
		cells = [center, center + Vector2i(1, 0), center + Vector2i(-1, 0), center + Vector2i(0, 1), center + Vector2i(0, -1)]
	elif bomb_type == GameState.BombType.MEGA:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				cells.append(center + Vector2i(dx, dy))
		hitstop_timer = 0.06
	elif bomb_type == GameState.BombType.CLUSTER:
		cells = [center, center + Vector2i(1, 0), center + Vector2i(-1, 0), center + Vector2i(0, 1), center + Vector2i(0, -1)]
		# Spawn 2 staggered mini cluster bombs flying left & right
		for dir_x in [-1, 1]:
			var mini := BombScript.new()
			mini.position = world_pos + Vector2(0, -6)
			mini.setup(GameState.BombType.STANDARD, dir_x, 0.45, true)
			mini.velocity = Vector2(dir_x * 165.0, -200.0)
			mini.detonated.connect(_on_bomb_detonated)
			add_child(mini)
			active_bombs.append(mini)
	elif bomb_type == GameState.BombType.DRILL:
		cells.append(center)
		for step in range(1, 5):
			var target := center + Vector2i(facing_dir * step, 0)
			if target.x < 0 or target.x >= GRID_W:
				break
			cells.append(target)
			if grid[target.y][target.x]["type"] == "solid_wall":
				break

	_resolve_explosion_cells(cells, bomb_type == GameState.BombType.MEGA)

func _resolve_explosion_cells(cells: Array[Vector2i], is_mega: bool) -> void:
	shake_timer = 0.28 if is_mega else 0.18
	shake_strength = 6.0 if is_mega else 3.5

	for c in cells:
		if c.x < 0 or c.x >= GRID_W or c.y < 0 or c.y >= GRID_H:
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

		# Chain-trigger nearby active bombs
		for b in active_bombs:
			if is_instance_valid(b) and not b.exploded:
				if b.global_position.distance_to(cell_pos) < 34.0:
					b.trigger_chain_fuse(0.20)

		# Stun watching eyes near blast
		for e in eyes:
			if e["pos"].distance_to(cell_pos) < 76.0:
				e["stun"] = 4.0

		# Self-damage check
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
	# Check portal overlap (center or feet)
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
	load_room(GameState.current_room_id)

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
	lbl_room.text = "ROOM %02d  -  %s" % [GameState.current_room_id, str(meta.get("sector_name", ""))]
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

	# Metal frame around 16x11 board
	draw_rect(Rect2(BOARD_OFFSET - Vector2(4, 4), Vector2(GRID_W * TILE_SIZE + 8, GRID_H * TILE_SIZE + 8)), Color("#252A38"), false, 4.0)

	# Draw tiles
	for y in range(GRID_H):
		for x in range(GRID_W):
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

	# Draw watching eyes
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

	# Draw pickups
	for p in pickups:
		var pp: Vector2 = p["pos"]
		if p["type"] == "gem":
			draw_colored_polygon(PackedVector2Array([pp + Vector2(0, -9), pp + Vector2(8, 0), pp + Vector2(0, 9), pp + Vector2(-8, 0)]), Color("#FFD166"))
		else:
			draw_rect(Rect2(pp - Vector2(7, 7), Vector2(14, 14)), Color("#FF7A1A"))
			draw_rect(Rect2(pp - Vector2(3, 3), Vector2(6, 6)), Color("#E8DEC8"))

	# Draw arrows
	for a in arrows:
		var ap: Vector2 = a["pos"]
		draw_rect(Rect2(ap - Vector2(8, 2), Vector2(16, 4)), Color("#E8DEC8"))

	# Draw explosions & particles
	for ex in explosions:
		var alpha := clampf(ex["timer"] / 0.22, 0.0, 1.0)
		draw_rect(Rect2(ex["pos"] - Vector2(16, 16), Vector2(32, 32)), Color(1.0, 0.48, 0.1, alpha))
	for pt in particles:
		draw_rect(Rect2(pt["pos"] - Vector2(3, 3), Vector2(6, 6)), pt["color"])

	# Flash overlay
	if flash_timer > 0.0:
		draw_rect(Rect2(0, 0, 640, 480), flash_color)

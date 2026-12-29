extends CharacterBody2D

signal detonated(bomb_node: Node2D, world_pos: Vector2, bomb_type: int, facing_dir: int, is_mini: bool)

const GRAVITY := 900.0

var bomb_type: int = 0
var facing_dir: int = 1
var fuse_timer: float = 1.8
var max_fuse: float = 1.8
var is_carried: bool = false
var carrier: Node2D = null
var is_mini_cluster: bool = false
var exploded: bool = false

func _ready() -> void:
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	var sz := 14.0 if is_mini_cluster else 20.0
	shape.size = Vector2(sz, sz)
	col.shape = shape
	add_child(col)
	collision_layer = 4
	collision_mask = 1

func setup(btype: int, dir: int, fuse: float = 1.8, mini: bool = false) -> void:
	bomb_type = btype
	facing_dir = dir
	fuse_timer = fuse
	max_fuse = fuse
	is_mini_cluster = mini

func push(vx: float) -> void:
	if not is_carried and not exploded:
		velocity.x = vx

func trigger_chain_fuse(delay: float = 0.2) -> void:
	if not exploded and fuse_timer > delay:
		fuse_timer = delay

func _physics_process(delta: float) -> void:
	if exploded:
		return

	fuse_timer -= delta
	if fuse_timer <= 0.0:
		detonate()
		return

	if is_carried and carrier != null and is_instance_valid(carrier):
		global_position = carrier.global_position + Vector2(0, -24)
		velocity = Vector2.ZERO
	else:
		if not is_on_floor():
			velocity.y += GRAVITY * delta
		else:
			velocity.x = move_toward(velocity.x, 0.0, 420.0 * delta)

		var prev_vx := velocity.x
		move_and_slide()
		# Slight bounce on wall impact when thrown
		if is_on_wall() and absf(prev_vx) > 40.0:
			velocity.x = -prev_vx * 0.4

	queue_redraw()

func detonate() -> void:
	if exploded:
		return
	exploded = true
	detonated.emit(self, global_position, bomb_type, facing_dir, is_mini_cluster)
	queue_free()

func _draw() -> void:
	var r := 7.0 if is_mini_cluster else 10.0
	var body_col := Color("#2B3040")
	var band_col := Color("#E8DEC8")
	match bomb_type:
		1: band_col = Color("#FF7A1A") # MEGA
		2: band_col = Color("#FFD166") # CLUSTER
		3: band_col = Color("#5BC0EB") # DRILL

	# Blink warning when about to explode
	if fuse_timer < 0.5 and int(fuse_timer * 20.0) % 2 == 0:
		body_col = Color("#FF7A1A")

	draw_rect(Rect2(-r, -r, r * 2.0, r * 2.0), body_col)
	draw_rect(Rect2(-r, -2, r * 2.0, 4), band_col)
	# Fuse spark
	var spark_col := Color("#FF7A1A") if int(fuse_timer * 15.0) % 2 == 0 else Color("#FFD166")
	draw_rect(Rect2(-2, -r - 4, 4, 4), spark_col)
	# Directional arrow hint for DRILL bomb
	if bomb_type == 3 and not is_mini_cluster:
		var ax := 4.0 if facing_dir > 0 else -8.0
		draw_rect(Rect2(ax, -2, 4, 4), Color("#E8DEC8"))

extends CharacterBody2D

signal request_plant_bomb(world_pos: Vector2, facing: int)
signal request_pickup_bomb(player_node: Node2D)
signal request_throw_bomb(bomb_node: Node2D, velocity: Vector2)
signal died

const MOVE_SPEED := 175.0
const JUMP_VELOCITY := -360.0
const GRAVITY := 980.0
const COYOTE_TIME := 0.10
const JUMP_BUFFER_TIME := 0.10

var facing_dir: int = 1
var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var carried_bomb: Node2D = null
var is_dead: bool = false
var anim_timer: float = 0.0

func _ready() -> void:
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(20, 26)
	col.shape = shape
	add_child(col)
	collision_layer = 2
	collision_mask = 1

func _physics_process(delta: float) -> void:
	if is_dead:
		return

	anim_timer += delta

	# Coyote time
	if is_on_floor():
		coyote_timer = COYOTE_TIME
	else:
		coyote_timer = maxf(0.0, coyote_timer - delta)

	# Jump buffer
	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = JUMP_BUFFER_TIME
	else:
		jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)

	# Gravity
	if not is_on_floor():
		velocity.y += GRAVITY * delta

	# Jump execution
	if jump_buffer_timer > 0.0 and coyote_timer > 0.0:
		velocity.y = JUMP_VELOCITY
		coyote_timer = 0.0
		jump_buffer_timer = 0.0

	# Variable jump height
	if Input.is_action_just_released("jump") and velocity.y < -120.0:
		velocity.y *= 0.55

	# Horizontal movement
	var dir := Input.get_axis("move_left", "move_right")
	if absf(dir) > 0.1:
		facing_dir = 1 if dir > 0.0 else -1
		velocity.x = dir * MOVE_SPEED
	else:
		velocity.x = move_toward(velocity.x, 0.0, MOVE_SPEED * 12.0 * delta)

	move_and_slide()

	# Push grounded bombs gently
	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var collider := col.get_collider()
		if collider and collider.has_method("push"):
			if absf(col.get_normal().x) > 0.5:
				collider.push(facing_dir * 120.0)

	# Bomb actions: E (pickup/throw) or Space/X/B (plant or throw if carrying)
	if Input.is_action_just_pressed("pickup_throw"):
		if carried_bomb != null and is_instance_valid(carried_bomb):
			_throw_carried_bomb()
		else:
			request_pickup_bomb.emit(self)
	elif Input.is_action_just_pressed("bomb_action"):
		if carried_bomb != null and is_instance_valid(carried_bomb):
			_throw_carried_bomb()
		elif is_on_floor():
			request_plant_bomb.emit(global_position, facing_dir)

	queue_redraw()

func _throw_carried_bomb() -> void:
	var b := carried_bomb
	carried_bomb = null
	var throw_vel := Vector2(facing_dir * 230.0, -210.0)
	request_throw_bomb.emit(b, throw_vel)

func die() -> void:
	if is_dead:
		return
	is_dead = true
	if carried_bomb != null and is_instance_valid(carried_bomb):
		carried_bomb.is_carried = false
		carried_bomb = null
	velocity = Vector2.ZERO
	queue_redraw()
	died.emit()

func _draw() -> void:
	if is_dead:
		draw_rect(Rect2(-10, -13, 20, 26), Color("#FF7A1A"))
		return
	# Retro 16-bit adventurer silhouette
	# Hood / Cloak (#6B3A2E / #E8DEC8 trim)
	draw_rect(Rect2(-9, -13, 18, 12), Color("#E8DEC8")) # Head/hood
	draw_rect(Rect2(-7, -9, 14, 7), Color("#1A1E29"))  # Visor shadow
	# Eyes
	var eye_x := 2 if facing_dir > 0 else -5
	draw_rect(Rect2(eye_x, -7, 3, 3), Color("#FF7A1A"))
	# Body
	draw_rect(Rect2(-8, -1, 16, 10), Color("#6B3A2E"))
	draw_rect(Rect2(-8, -1, 16, 2), Color("#8C857B"))
	# Legs (simple walk bob)
	var leg_offset := 0
	if absf(velocity.x) > 10.0 and is_on_floor():
		leg_offset = int(sin(anim_timer * 18.0) * 2.0)
	draw_rect(Rect2(-6, 9, 4, 4 + leg_offset), Color("#E8DEC8"))
	draw_rect(Rect2(2, 9, 4, 4 - leg_offset), Color("#E8DEC8"))

extends CharacterBody3D
# First-person on-foot controller when dismounted from the bike.

const WALK_SPEED := 5.5
const SPRINT_SPEED := 9.5
const JUMP_VELOCITY := 5.0
const MOUSE_SENSITIVITY := 0.0025

var camera: Camera3D
var collision_shape: CollisionShape3D
var active := false

func _ready() -> void:
	floor_snap_length = 0.3
	collision_shape = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	collision_shape.shape = capsule
	add_child(collision_shape)

	camera = Camera3D.new()
	camera.position = Vector3(0, 0.65, 0)
	camera.fov = 62.0
	add_child(camera)

	deactivate()

func activate(spawn_pos: Vector3, yaw: float) -> void:
	global_position = spawn_pos
	rotation = Vector3(0, yaw, 0)
	camera.rotation = Vector3.ZERO
	velocity = Vector3.ZERO
	active = true
	visible = true
	collision_shape.disabled = false
	set_physics_process(true)
	camera.current = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func deactivate() -> void:
	active = false
	visible = false
	collision_shape.disabled = true
	set_physics_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		camera.rotation.x = clampf(camera.rotation.x - event.relative.y * MOUSE_SENSITIVITY, -1.4, 1.4)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _physics_process(delta: float) -> void:
	var forward_input := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	var strafe_input := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var turn_input := float(Input.is_physical_key_pressed(KEY_LEFT)) - float(Input.is_physical_key_pressed(KEY_RIGHT))
	rotate_y(turn_input * 2.2 * delta)

	var move_dir := (-global_transform.basis.z * forward_input + global_transform.basis.x * strafe_input)
	move_dir.y = 0.0
	if move_dir.length_squared() > 0.001:
		move_dir = move_dir.normalized()

	var current_speed := SPRINT_SPEED if Input.is_physical_key_pressed(KEY_SHIFT) else WALK_SPEED
	velocity.x = move_dir.x * current_speed
	velocity.z = move_dir.z * current_speed

	if is_on_floor():
		if Input.is_physical_key_pressed(KEY_SPACE):
			velocity.y = JUMP_VELOCITY
	else:
		velocity.y -= 9.8 * delta

	move_and_slide()

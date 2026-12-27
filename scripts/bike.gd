extends CharacterBody3D
# Arcade bike. W/S = throttle/brake, A/D = steer, R = reset.
# Tune the numbers below until it feels right.

const BIKES := [
	{"name": "Interceptor 650", "path": "res://models/interceptor.glb", "yaw": 90.0, "scale": 1.85, "y_offset": 0.0, "cockpit": true, "cam_pos": Vector3(0, 0.93, 0.25), "cam_pitch": -16.0},
	{"name": "Meteor 350 Fireball", "path": "res://models/royal-enfield-meteor-350-fireball/source/model.glb", "yaw": -90.0, "scale": 1.09, "y_offset": 0.575, "cockpit": false, "cam_pos": Vector3(0, 0.88, 0.25), "cam_pitch": -14.0},
	{"name": "Black & Gold", "path": "res://models/royal_enfield_black_n_gold.glb", "yaw": 90.0, "scale": 1.82, "y_offset": 0.0, "cockpit": false, "cam_pos": Vector3(0, 0.88, 0.25), "cam_pitch": -14.0},
]
const RIDER_SCRIPT := preload("res://scripts/rider.gd")
const MOUNT_DISTANCE := 3.5

var max_speed := 33.0      # m/s (about 120 km/h)
var acceleration := 7.0
var braking := 16.0
var drag := 2.0
var turn_rate := 1.4       # radians per second
var max_lean := 0.5        # radians

var speed := 0.0
var lean := 0.0
var smooth_steer := 0.0
var start_position := Vector3.ZERO
var rig: Node3D
var model_holder: Node3D
var cockpit_rig: Node3D
var camera_rig: Node3D
var bike_camera: Camera3D
var speedo_needle: Node3D
var brake_lever_pivot: Node3D
var speed_label: Label
var prompt_label: Label
var bike_label: Label
var rider: CharacterBody3D
var is_mounted := true
var was_f_pressed := false
var was_b_pressed := false
var current_bike_idx := 0

func _ready() -> void:
	start_position = position
	floor_snap_length = 0.4
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.55, 1.0, 0.9)
	shape.shape = box
	add_child(shape)

	rig = Node3D.new()   # everything visible leans together
	add_child(rig)

	model_holder = Node3D.new()
	rig.add_child(model_holder)

	cockpit_rig = Node3D.new()
	rig.add_child(cockpit_rig)

	camera_rig = Node3D.new()
	add_child(camera_rig)

	bike_camera = Camera3D.new()
	bike_camera.position = Vector3(0, 0.93, 0.25)
	bike_camera.rotation_degrees.x = -16.0
	bike_camera.fov = 62.0
	bike_camera.far = 450.0
	bike_camera.current = true
	camera_rig.add_child(bike_camera)

	speedo_needle = _build_gauge(Vector3(0.0, 0.502, -0.588))
	brake_lever_pivot = _build_brake_lever(Vector3(0.25, 0.55, -0.35))

	_load_bike(0)

	rider = RIDER_SCRIPT.new()
	get_parent().add_child.call_deferred(rider)

	var layer := CanvasLayer.new()
	add_child(layer)
	speed_label = Label.new()
	speed_label.position = Vector2(24, 20)
	speed_label.add_theme_font_size_override("font_size", 32)
	layer.add_child(speed_label)

	prompt_label = Label.new()
	prompt_label.position = Vector2(24, 62)
	prompt_label.add_theme_font_size_override("font_size", 18)
	layer.add_child(prompt_label)

	bike_label = Label.new()
	bike_label.position = Vector2(24, 88)
	bike_label.add_theme_font_size_override("font_size", 16)
	layer.add_child(bike_label)

func _physics_process(delta: float) -> void:
	var f_pressed := Input.is_physical_key_pressed(KEY_F)
	if f_pressed and not was_f_pressed:
		if is_mounted:
			_dismount()
		elif rider and rider.global_position.distance_to(global_position) <= MOUNT_DISTANCE:
			_mount()
	was_f_pressed = f_pressed

	var b_pressed := Input.is_physical_key_pressed(KEY_B)
	if b_pressed and not was_b_pressed:
		_load_bike((current_bike_idx + 1) % BIKES.size())
	was_b_pressed = b_pressed

	for k_idx in range(BIKES.size()):
		if Input.is_physical_key_pressed(KEY_1 + k_idx) and current_bike_idx != k_idx:
			_load_bike(k_idx)

	var throttle := 1.0 if (is_mounted and Input.is_physical_key_pressed(KEY_W)) else 0.0
	var brake := 1.0 if (is_mounted and Input.is_physical_key_pressed(KEY_S)) else 0.0
	var steer := (float(Input.is_physical_key_pressed(KEY_A)) - float(Input.is_physical_key_pressed(KEY_D))) if is_mounted else 0.0

	if throttle > 0.0:
		speed += acceleration * (1.0 - speed / max_speed) * delta
	else:
		speed -= drag * delta
	speed = clampf(speed - brake * braking * delta, 0.0, max_speed)

	# Smooth steering and lean for natural corner entry/exit.
	smooth_steer = lerpf(smooth_steer, steer, 1.0 - exp(-7.5 * delta))
	var grip := clampf(speed / 6.0, 0.0, 1.0) * lerpf(1.0, 0.45, speed / max_speed)
	rotate_y(smooth_steer * turn_rate * grip * delta)

	var speed_factor := clampf(speed / 15.0, 0.0, 1.0)
	lean = lerpf(lean, smooth_steer * max_lean * speed_factor, 1.0 - exp(-6.0 * delta))
	rig.rotation.z = lean

	var forward := -global_transform.basis.z
	var target_pitch := -asin(clampf(get_floor_normal().dot(forward), -0.7, 0.7)) if is_on_floor() else 0.0
	rig.rotation.x = lerpf(rig.rotation.x, target_pitch, 1.0 - exp(-10.0 * delta))

	# Camera rolls partially with the bike, looks slightly into the turn, and follows hill pitch smoothly.
	camera_rig.rotation.z = lean * 0.35
	camera_rig.rotation.y = lerpf(camera_rig.rotation.y, smooth_steer * 0.14 * speed_factor, 1.0 - exp(-5.0 * delta))
	camera_rig.rotation.x = lerpf(camera_rig.rotation.x, target_pitch, 1.0 - exp(-6.0 * delta))
	camera_rig.position.x = lerpf(camera_rig.position.x, -smooth_steer * 0.12 * speed_factor, 1.0 - exp(-5.0 * delta))
	bike_camera.fov = lerpf(62.0, 68.0, speed / max_speed)

	velocity.x = forward.x * speed
	velocity.z = forward.z * speed
	velocity.y -= 9.8 * delta
	move_and_slide()

	if Input.is_physical_key_pressed(KEY_R):
		position = start_position
		rotation = Vector3.ZERO
		velocity = Vector3.ZERO
		speed = 0.0
		lean = 0.0
		smooth_steer = 0.0
		rig.rotation = Vector3.ZERO
		camera_rig.rotation = Vector3.ZERO
		camera_rig.position = Vector3.ZERO
		if not is_mounted:
			_mount()

	speed_label.text = "%d km/h" % roundi(speed * 3.6) if is_mounted else "On foot"
	_update_gauges(brake, delta)
	if is_mounted:
		prompt_label.text = "F: Get off bike"
	elif rider and rider.global_position.distance_to(global_position) <= MOUNT_DISTANCE:
		prompt_label.text = "F: Get back on bike"
	else:
		prompt_label.text = "Walk closer to the bike to get back on"
	bike_label.text = "Bike: %s (1-3 / B: Switch)" % BIKES[current_bike_idx]["name"]

func _load_bike(idx: int) -> void:
	current_bike_idx = idx
	for child in model_holder.get_children():
		child.queue_free()

	var info: Dictionary = BIKES[idx]
	cockpit_rig.visible = info["cockpit"]
	bike_camera.position = info["cam_pos"]
	bike_camera.rotation_degrees.x = info["cam_pitch"]

	var scene := load(info["path"]) as PackedScene
	if not scene:
		return
	var bike_model := scene.instantiate() as Node3D
	if not bike_model:
		return

	var pivot := Node3D.new()
	pivot.position = Vector3(0, -0.54, 0)
	pivot.rotation_degrees.y = info["yaw"]
	pivot.scale = Vector3.ONE * float(info["scale"])
	model_holder.add_child(pivot)

	bike_model.position = Vector3(0, info["y_offset"], 0)
	pivot.add_child(bike_model)

	if idx == 0:
		_hide_handlebar_clamp(bike_model)

func _dismount() -> void:
	if not rider:
		return
	is_mounted = false
	var spawn_pos := global_position - global_transform.basis.x * 1.1 + Vector3(0, 0.5, 0)
	rider.call("activate", spawn_pos, rotation.y)

func _mount() -> void:
	if not rider:
		return
	is_mounted = true
	rider.call("deactivate")
	bike_camera.current = true

func _hide_handlebar_clamp(node: Node) -> void:
	var mi := _find_mesh_instance(node)
	if not mi or not mi.mesh:
		return
	var orig := mi.mesh.surface_get_material(0) as StandardMaterial3D
	if not orig:
		return

	var shader := Shader.new()
	shader.code = """
shader_type spatial;
uniform sampler2D tex_albedo : source_color;
uniform sampler2D tex_orm;
uniform sampler2D tex_normal : hint_normal;
uniform float metallic_val = 1.0;
uniform float roughness_val = 1.0;
varying vec3 model_pos;

void vertex() {
	model_pos = VERTEX;
}

void fragment() {
	if (model_pos.x > 0.22 && model_pos.x < 0.298 && model_pos.y > 0.565 && abs(model_pos.z) < 0.035) {
		discard;
	}
	ALBEDO = texture(tex_albedo, UV).rgb;
	vec3 orm = texture(tex_orm, UV).rgb;
	ROUGHNESS = orm.g * roughness_val;
	METALLIC = orm.b * metallic_val;
	NORMAL_MAP = texture(tex_normal, UV).rgb;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = shader
	if orig.albedo_texture:
		smat.set_shader_parameter("tex_albedo", orig.albedo_texture)
	if orig.roughness_texture:
		smat.set_shader_parameter("tex_orm", orig.roughness_texture)
	elif orig.metallic_texture:
		smat.set_shader_parameter("tex_orm", orig.metallic_texture)
	if orig.normal_texture:
		smat.set_shader_parameter("tex_normal", orig.normal_texture)
	smat.set_shader_parameter("metallic_val", orig.metallic)
	smat.set_shader_parameter("roughness_val", orig.roughness)
	mi.set_surface_override_material(0, smat)

func _find_mesh_instance(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh_instance(child)
		if found:
			return found
	return null

func _build_gauge(pos: Vector3) -> Node3D:
	var pod := Node3D.new()
	pod.position = pos
	pod.rotation_degrees.x = 46.0
	cockpit_rig.add_child(pod)

	var face := MeshInstance3D.new()
	var face_mesh := CylinderMesh.new()
	face_mesh.top_radius = 0.036
	face_mesh.bottom_radius = 0.036
	face_mesh.height = 0.003
	var face_mat := StandardMaterial3D.new()
	face_mat.albedo_color = Color(0.05, 0.05, 0.06)
	face_mat.roughness = 0.6
	face_mesh.material = face_mat
	face.mesh = face_mesh
	pod.add_child(face)

	var white_mat := StandardMaterial3D.new()
	white_mat.albedo_color = Color(0.92, 0.92, 0.88)
	white_mat.emission_enabled = true
	white_mat.emission = Color(0.45, 0.45, 0.4)

	for i in range(11):
		var t := float(i) / 10.0
		var angle := lerpf(deg_to_rad(130.0), deg_to_rad(-130.0), t)
		var tick := MeshInstance3D.new()
		var tick_mesh := BoxMesh.new()
		tick_mesh.size = Vector3(0.002, 0.002, 0.006)
		tick_mesh.material = white_mat
		tick.mesh = tick_mesh
		tick.position = Vector3(-sin(angle) * 0.028, 0.0025, -cos(angle) * 0.028)
		tick.rotation.y = angle
		pod.add_child(tick)

	var pivot := Node3D.new()
	pivot.position.y = 0.0045
	pivot.rotation.y = deg_to_rad(130.0)
	pod.add_child(pivot)

	var cap := MeshInstance3D.new()
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = 0.0045
	cap_mesh.bottom_radius = 0.0045
	cap_mesh.height = 0.004
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.2, 0.2, 0.22)
	cap_mat.metallic = 0.8
	cap_mesh.material = cap_mat
	cap.mesh = cap_mesh
	pivot.add_child(cap)

	var needle := MeshInstance3D.new()
	var needle_mesh := BoxMesh.new()
	needle_mesh.size = Vector3(0.0022, 0.002, 0.026)
	var needle_color := Color(1.0, 0.35, 0.15)
	var needle_mat := StandardMaterial3D.new()
	needle_mat.albedo_color = needle_color
	needle_mat.emission_enabled = true
	needle_mat.emission = needle_color * 0.7
	needle_mesh.material = needle_mat
	needle.mesh = needle_mesh
	needle.position.z = -0.011
	pivot.add_child(needle)

	return pivot

func _build_brake_lever(pos: Vector3) -> Node3D:
	var mount := Node3D.new()
	mount.position = pos
	cockpit_rig.add_child(mount)

	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.75, 0.77, 0.8)
	metal_mat.metallic = 0.9
	metal_mat.roughness = 0.2

	var perch := MeshInstance3D.new()
	var perch_mesh := BoxMesh.new()
	perch_mesh.size = Vector3(0.024, 0.02, 0.026)
	var perch_mat := StandardMaterial3D.new()
	perch_mat.albedo_color = Color(0.12, 0.12, 0.13)
	perch_mat.roughness = 0.5
	perch_mesh.material = perch_mat
	perch.mesh = perch_mesh
	mount.add_child(perch)

	var pivot := Node3D.new()
	pivot.position = Vector3(0.008, 0.0, -0.012)
	pivot.rotation.y = deg_to_rad(14.0)
	mount.add_child(pivot)

	var blade := MeshInstance3D.new()
	var blade_mesh := BoxMesh.new()
	blade_mesh.size = Vector3(0.13, 0.014, 0.008)
	blade_mesh.material = metal_mat
	blade.mesh = blade_mesh
	blade.position = Vector3(0.065, 0.0, 0.0)
	pivot.add_child(blade)

	var ball_end := MeshInstance3D.new()
	var ball_mesh := SphereMesh.new()
	ball_mesh.radius = 0.008
	ball_mesh.height = 0.016
	ball_mesh.material = metal_mat
	ball_end.mesh = ball_mesh
	ball_end.position = Vector3(0.13, 0.0, 0.0)
	pivot.add_child(ball_end)

	return pivot

func _update_gauges(brake: float, delta: float) -> void:
	var target_lever_angle := lerpf(deg_to_rad(14.0), deg_to_rad(-8.0), brake)
	brake_lever_pivot.rotation.y = lerpf(brake_lever_pivot.rotation.y, target_lever_angle, 1.0 - exp(-18.0 * delta))
	var speed_ratio := clampf(speed / max_speed, 0.0, 1.0)
	var target_speed_angle := lerpf(deg_to_rad(130.0), deg_to_rad(-130.0), speed_ratio)
	speedo_needle.rotation.y = lerpf(speedo_needle.rotation.y, target_speed_angle, 1.0 - exp(-12.0 * delta))

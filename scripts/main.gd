extends Node3D
# Procedurally streams the endless curvy, hilly road, terrain, and swaying nature around the bike.

const CHUNK_LENGTH := 240.0
const CHUNKS_AHEAD := 3
const CHUNKS_BEHIND := 1

const Nature := preload("res://scripts/nature.gd")
const RoadMath := preload("res://scripts/road_math.gd")

var bike: CharacterBody3D
var nature_builder: Nature
var terrain_mat: StandardMaterial3D
var trim_mat: StandardMaterial3D
var dash_mesh: Mesh
var post_mesh: Mesh
var active_chunks: Dictionary = {}

func _ready() -> void:
	RoadMath.randomize_world()
	_add_sky()
	_add_sun()
	_init_shared_materials()
	nature_builder = Nature.new()

	bike = preload("res://scripts/bike.gd").new()
	bike.position = Vector3(2.0, 1.0, 0.0)
	add_child(bike)

	_update_chunks(false)

func _process(_delta: float) -> void:
	_update_chunks(true)

func _update_chunks(limit_one_per_frame: bool) -> void:
	if not bike:
		return
	var current_idx := int(floorf(-bike.global_position.z / CHUNK_LENGTH))
	var min_idx := current_idx - CHUNKS_BEHIND
	var max_idx := current_idx + CHUNKS_AHEAD

	for idx in active_chunks.keys():
		if idx < min_idx - 1 or idx > max_idx + 1:
			var old_chunk: Node3D = active_chunks[idx]
			old_chunk.queue_free()
			active_chunks.erase(idx)

	for idx in range(min_idx, max_idx + 1):
		if not active_chunks.has(idx):
			active_chunks[idx] = _build_chunk(idx)
			if limit_one_per_frame:
				return

func _build_chunk(idx: int) -> Node3D:
	var chunk := Node3D.new()
	chunk.name = "Chunk_%d" % idx
	add_child(chunk)

	var z_start := -float(idx) * CHUNK_LENGTH
	var z_end := z_start - CHUNK_LENGTH

	_build_terrain_chunk(chunk, z_start, z_end)
	_build_road_chunk(chunk, z_start, z_end)
	nature_builder.populate_chunk(chunk, z_start, z_end, idx)
	return chunk

func _init_shared_materials() -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.055
	noise.fractal_octaves = 4

	var grad := Gradient.new()
	grad.set_color(0, Color(0.75, 0.79, 0.71))
	grad.set_color(1, Color(1.0, 1.0, 1.0))

	var albedo_tex := NoiseTexture2D.new()
	albedo_tex.width = 256
	albedo_tex.height = 256
	albedo_tex.seamless = true
	albedo_tex.noise = noise
	albedo_tex.color_ramp = grad

	var normal_tex := NoiseTexture2D.new()
	normal_tex.width = 256
	normal_tex.height = 256
	normal_tex.seamless = true
	normal_tex.as_normal_map = true
	normal_tex.bump_strength = 4.5
	normal_tex.noise = noise

	var rough_grad := Gradient.new()
	rough_grad.set_color(0, Color(0.78, 0.78, 0.78))
	rough_grad.set_color(1, Color(0.98, 0.98, 0.98))
	var rough_tex := NoiseTexture2D.new()
	rough_tex.width = 256
	rough_tex.height = 256
	rough_tex.seamless = true
	rough_tex.noise = noise
	rough_tex.color_ramp = rough_grad

	var ao_grad := Gradient.new()
	ao_grad.set_color(0, Color(0.55, 0.55, 0.55))
	ao_grad.set_color(1, Color(1.0, 1.0, 1.0))
	var ao_tex := NoiseTexture2D.new()
	ao_tex.width = 256
	ao_tex.height = 256
	ao_tex.seamless = true
	ao_tex.noise = noise
	ao_tex.color_ramp = ao_grad

	terrain_mat = StandardMaterial3D.new()
	terrain_mat.vertex_color_use_as_albedo = true
	terrain_mat.albedo_texture = albedo_tex
	terrain_mat.normal_enabled = true
	terrain_mat.normal_texture = normal_tex
	terrain_mat.normal_scale = 0.65
	terrain_mat.roughness_texture = rough_tex
	terrain_mat.ao_enabled = true
	terrain_mat.ao_texture = ao_tex
	terrain_mat.ao_light_affect = 0.45
	terrain_mat.roughness = 1.0

	trim_mat = _create_road_trim_material()
	dash_mesh = _create_trim_box(Vector3(0.18, 0.02, 4.0), Rect2(0.54, 0.04, 0.42, 0.42), trim_mat)
	post_mesh = _create_trim_box(Vector3(0.15, 1.1, 0.15), Rect2(0.04, 0.54, 0.42, 0.42), trim_mat)

func _build_terrain_chunk(parent: Node3D, z_start: float, z_end: float) -> void:
	var offsets: Array[float] = [-180.0, -120.0, -75.0, -45.0, -25.0, -15.0, -9.5, -6.5, 0.0, 6.5, 9.5, 15.0, 25.0, 45.0, 75.0, 120.0, 180.0]
	const STEP_Z := 6.0
	var rows := int(ceilf((z_start - z_end) / STEP_Z))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in range(rows):
		var z0 := z_start - r * STEP_Z
		var z1 := maxf(z0 - STEP_Z, z_end)
		var rx0 := RoadMath.road_x(z0)
		var rx1 := RoadMath.road_x(z1)
		var ry0 := RoadMath.road_y(z0)
		var ry1 := RoadMath.road_y(z1)
		for c in range(offsets.size() - 1):
			var off0 := offsets[c]
			var off1 := offsets[c + 1]
			var x00 := rx0 + off0
			var x01 := rx0 + off1
			var x10 := rx1 + off0
			var x11 := rx1 + off1
			_terrain_vertex(st, x00, z0, off0, ry0)
			_terrain_vertex(st, x10, z1, off0, ry1)
			_terrain_vertex(st, x11, z1, off1, ry1)
			_terrain_vertex(st, x00, z0, off0, ry0)
			_terrain_vertex(st, x11, z1, off1, ry1)
			_terrain_vertex(st, x01, z0, off1, ry0)
	st.index()
	st.generate_normals()
	st.generate_tangents()
	var mesh := st.commit(null, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	mesh.surface_set_material(0, terrain_mat)

	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	parent.add_child(instance)

	var arrays := mesh.surface_get_arrays(0)
	if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null:
		var occluder := ArrayOccluder3D.new()
		occluder.set_arrays(arrays[Mesh.ARRAY_VERTEX], arrays[Mesh.ARRAY_INDEX])
		var occ_instance := OccluderInstance3D.new()
		occ_instance.occluder = occluder
		parent.add_child(occ_instance)

	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	body.add_child(shape)
	parent.add_child(body)

func _build_road_chunk(parent: Node3D, z_start: float, z_end: float) -> void:
	const STEP_Z := 6.0
	const HALF_WIDTH := 4.5
	var segments := int(ceilf((z_start - z_end) / STEP_Z))

	var col_st := SurfaceTool.new()
	col_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vis_st := SurfaceTool.new()
	vis_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	for i in range(segments):
		var z0 := z_start - i * STEP_Z
		var z1 := maxf(z0 - STEP_Z, z_end)
		var c0 := Vector3(RoadMath.road_x(z0), RoadMath.road_y(z0), z0)
		var c1 := Vector3(RoadMath.road_x(z1), RoadMath.road_y(z1), z1)
		var r0 := RoadMath.road_right(z0)
		var r1 := RoadMath.road_right(z1)

		var v00 := c0 - r0 * HALF_WIDTH
		var v01 := c0 + r0 * HALF_WIDTH
		var v10 := c1 - r1 * HALF_WIDTH
		var v11 := c1 + r1 * HALF_WIDTH
		_add_quad_uv(col_st, v00, v10, v11, v01, Vector2(0.02, 0.02), Vector2(0.46, 0.46))
		_add_quad_uv(vis_st, v00, v10, v11, v01, Vector2(0.02, 0.02), Vector2(0.46, 0.46))

		for side: float in [-4.15, 4.15]:
			var e00 := c0 + r0 * (side - 0.08) + Vector3(0, 0.015, 0)
			var e01 := c0 + r0 * (side + 0.08) + Vector3(0, 0.015, 0)
			var e10 := c1 + r1 * (side - 0.08) + Vector3(0, 0.015, 0)
			var e11 := c1 + r1 * (side + 0.08) + Vector3(0, 0.015, 0)
			_add_quad_uv(vis_st, e00, e10, e11, e01, Vector2(0.54, 0.04), Vector2(0.96, 0.46))

	col_st.index()
	var col_mesh := col_st.commit(null, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	var road_body := StaticBody3D.new()
	var road_shape := CollisionShape3D.new()
	road_shape.shape = col_mesh.create_trimesh_shape()
	road_body.add_child(road_shape)
	parent.add_child(road_body)

	vis_st.index()
	vis_st.generate_normals()
	var road_mesh := vis_st.commit(null, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	road_mesh.surface_set_material(0, trim_mat)
	var road_instance := MeshInstance3D.new()
	road_instance.mesh = road_mesh
	parent.add_child(road_instance)

	var dash_xforms: Array[Transform3D] = []
	var dz := z_start
	while dz > z_end:
		var pos := Vector3(RoadMath.road_x(dz), RoadMath.road_y(dz) + 0.02, dz)
		var fwd := RoadMath.road_forward(dz)
		dash_xforms.append(Transform3D(Basis.looking_at(fwd, Vector3.UP), pos))
		dz -= 10.0
	_add_multimesh_batch(parent, dash_mesh, dash_xforms)

	var post_xforms: Array[Transform3D] = []
	var pz := z_start
	while pz > z_end:
		var center := Vector3(RoadMath.road_x(pz), RoadMath.road_y(pz), pz)
		var right := RoadMath.road_right(pz)
		for side: float in [-6.0, 6.0]:
			post_xforms.append(Transform3D(Basis.IDENTITY, center + right * side + Vector3(0, 0.55, 0)))
		pz -= 25.0
	_add_multimesh_batch(parent, post_mesh, post_xforms)

func _add_sky() -> void:
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.22, 0.44, 0.72)
	sky_material.sky_horizon_color = Color(0.98, 0.74, 0.48)
	sky_material.ground_horizon_color = Color(0.75, 0.6, 0.42)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.fog_enabled = true
	env.fog_light_color = Color(0.92, 0.75, 0.58)
	env.fog_density = 0.0016
	env.fog_sky_affect = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.4
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.15
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

func _add_sun() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-14.0, 150.0, 0.0)
	sun.light_color = Color(1.0, 0.82, 0.6)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 160.0
	add_child(sun)

func _terrain_vertex(st: SurfaceTool, x: float, z: float, off: float, ry: float) -> void:
	var dip := 0.25 if absf(off) < 0.1 else (0.12 if absf(off) <= 6.5 else 0.0)
	var y := RoadMath.terrain_y(x, z) - dip
	var abs_off := absf(off)
	var shoulder_blend := clampf((abs_off - 6.5) / 5.0, 0.0, 1.0)
	var height_t := clampf(((y - ry) + 6.0) / 14.0, 0.0, 1.0)

	var dirt_color := Color(0.35, 0.28, 0.19)
	var valley_grass := Color(0.28, 0.34, 0.14)
	var ridge_grass := Color(0.48, 0.45, 0.18)
	var grass_color := valley_grass.lerp(ridge_grass, height_t)
	var color := dirt_color.lerp(grass_color, shoulder_blend)

	st.set_color(color)
	st.set_uv(Vector2(x * 0.06, z * 0.06))
	st.add_vertex(Vector3(x, y, z))

func _create_road_trim_material() -> StandardMaterial3D:
	const SIZE := 256
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var rough_img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var norm_img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.16
	noise.fractal_octaves = 3
	for y in range(SIZE):
		for x in range(SIZE):
			var n := noise.get_noise_2d(float(x), float(y))
			var nx := (noise.get_noise_2d(float(x) + 1.0, float(y)) - noise.get_noise_2d(float(x) - 1.0, float(y))) * 1.5
			var ny := (noise.get_noise_2d(float(x), float(y) + 1.0) - noise.get_noise_2d(float(x), float(y) - 1.0)) * 1.5
			var c: Color
			var r_val: float
			var n_scale: float
			if x < 128 and y < 128:
				c = Color(0.15 + n * 0.03, 0.15 + n * 0.03, 0.17 + n * 0.03)
				r_val = clampf(0.84 + n * 0.12, 0.72, 0.95)
				n_scale = 1.0
			elif x >= 128 and y < 128:
				c = Color(0.90 + n * 0.015, 0.87 + n * 0.015, 0.78 + n * 0.015)
				r_val = clampf(0.48 + n * 0.08, 0.38, 0.62)
				n_scale = 0.25
			else:
				c = Color(0.84 + n * 0.02, 0.81 + n * 0.02, 0.74 + n * 0.02)
				r_val = clampf(0.88 + n * 0.08, 0.78, 0.96)
				n_scale = 0.6
			img.set_pixel(x, y, c)
			rough_img.set_pixel(x, y, Color(r_val, r_val, r_val))
			var normal_vec := Vector3(-nx * n_scale, -ny * n_scale, 1.0).normalized()
			norm_img.set_pixel(x, y, Color(normal_vec.x * 0.5 + 0.5, normal_vec.y * 0.5 + 0.5, normal_vec.z * 0.5 + 0.5))
	img.generate_mipmaps()
	rough_img.generate_mipmaps()
	norm_img.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness_texture = ImageTexture.create_from_image(rough_img)
	mat.roughness = 1.0
	mat.normal_enabled = true
	mat.normal_texture = ImageTexture.create_from_image(norm_img)
	mat.normal_scale = 0.7
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return mat

func _add_quad_uv(st: SurfaceTool, v00: Vector3, v10: Vector3, v11: Vector3, v01: Vector3, uv_min: Vector2, uv_max: Vector2) -> void:
	st.set_uv(uv_min)
	st.add_vertex(v00)
	st.set_uv(Vector2(uv_min.x, uv_max.y))
	st.add_vertex(v10)
	st.set_uv(uv_max)
	st.add_vertex(v11)
	st.set_uv(uv_min)
	st.add_vertex(v00)
	st.set_uv(uv_max)
	st.add_vertex(v11)
	st.set_uv(Vector2(uv_max.x, uv_min.y))
	st.add_vertex(v01)

func _create_trim_box(size: Vector3, uv_rect: Rect2, mat: StandardMaterial3D) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size * 0.5
	var uv0 := uv_rect.position
	var uv1 := uv_rect.position + uv_rect.size
	var corners := [
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
	]
	_add_quad_uv(st, corners[3], corners[7], corners[6], corners[2], uv0, uv1)
	_add_quad_uv(st, corners[0], corners[3], corners[2], corners[1], uv0, uv1)
	_add_quad_uv(st, corners[5], corners[6], corners[7], corners[4], uv0, uv1)
	_add_quad_uv(st, corners[4], corners[7], corners[3], corners[0], uv0, uv1)
	_add_quad_uv(st, corners[1], corners[2], corners[6], corners[5], uv0, uv1)
	st.index()
	st.generate_normals()
	var mesh := st.commit(null, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	mesh.surface_set_material(0, mat)
	return mesh

func _add_multimesh_batch(parent: Node3D, mesh: Mesh, xforms: Array[Transform3D]) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	parent.add_child(mmi)

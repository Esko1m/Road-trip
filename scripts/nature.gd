extends RefCounted
# Procedurally populates chunks with batched MultiMesh Ultimate Stylized Nature assets and wind sway.

const GLTF_PATH := "res://models/ultimate stylised/glTF/"
const FBX_PATH := "res://models/ultimate stylised/FBX/"
const TEX_PATH := "res://models/ultimate stylised/Textures/"
const FREEPACK_GRASS_FBX := "res://models/Free+Pack+-+Stylized+Grass.fbx"
const FREEPACK_GRASS_COLOR := "res://models/textures/Texture_Grass_Color.png"
const FREEPACK_GRASS_ALPHA := "res://models/textures/Texture_Grass_Alpha.png"
const RoadMath := preload("res://scripts/road_math.gd")
const CHUNK_LEN := 240.0

const FBX_TEX_MAP := {
	"NormalTree_Bark": ["NormalTree_Bark.png", "NormalTree_Bark_Normal.png", false],
	"NormalTree_Leaves": ["NormalTree_Leaves.png", "", true],
	"PineTree_Bark": ["PineTree_Bark.png", "PineTree_Bark_Normal.png", false],
	"PineTree_Leaves": ["PineTree_Leaves.png", "", true],
	"Rock": ["Rocks.png", "", false],
	"Flowers": ["Flowers.png", "", true],
}

const TREE_FILES := [
	GLTF_PATH + "BirchTree_1.gltf", GLTF_PATH + "BirchTree_2.gltf", GLTF_PATH + "BirchTree_3.gltf", GLTF_PATH + "BirchTree_4.gltf", GLTF_PATH + "BirchTree_5.gltf",
	GLTF_PATH + "MapleTree_1.gltf", GLTF_PATH + "MapleTree_2.gltf", GLTF_PATH + "MapleTree_3.gltf", GLTF_PATH + "MapleTree_4.gltf", GLTF_PATH + "MapleTree_5.gltf",
	FBX_PATH + "NormalTree_1.fbx", FBX_PATH + "NormalTree_2.fbx", FBX_PATH + "NormalTree_3.fbx", FBX_PATH + "NormalTree_4.fbx", FBX_PATH + "NormalTree_5.fbx",
	FBX_PATH + "PineTree_1.fbx", FBX_PATH + "PineTree_2.fbx", FBX_PATH + "PineTree_3.fbx", FBX_PATH + "PineTree_4.fbx", FBX_PATH + "PineTree_5.fbx",
	GLTF_PATH + "DeadTree_1.gltf", GLTF_PATH + "DeadTree_2.gltf",
]

const BUSH_FILES := [
	GLTF_PATH + "Bush.gltf", GLTF_PATH + "Bush_Flowers.gltf",
	GLTF_PATH + "Bush_Large.gltf", GLTF_PATH + "Bush_Large_Flowers.gltf",
	GLTF_PATH + "Bush_Small.gltf", GLTF_PATH + "Bush_Small_Flowers.gltf",
	FBX_PATH + "Plant_1.fbx", FBX_PATH + "Plant_2.fbx", FBX_PATH + "Plant_Flowers.fbx",
]

const ROCK_FILES := [
	FBX_PATH + "Rock_1.fbx", FBX_PATH + "Rock_2.fbx", FBX_PATH + "Rock_3.fbx",
	FBX_PATH + "Rock_4.fbx", FBX_PATH + "Rock_5.fbx",
]

const GRASS_FILES := [
	GLTF_PATH + "Grass_Large.gltf",
	GLTF_PATH + "Grass_Large_Extruded.gltf",
	GLTF_PATH + "Grass_Small.gltf",
]

const FLOWER_FILES := [
	GLTF_PATH + "Flower_1_Clump.gltf", GLTF_PATH + "Flower_2_Clump.gltf",
	GLTF_PATH + "Flower_3_Clump.gltf", GLTF_PATH + "Flower_4_Clump.gltf",
	GLTF_PATH + "Flower_5_Clump.gltf",
]

var trees: Array = []
var bushes: Array = []
var rocks: Array = []
var grass: Array = []
var flowers: Array = []
var wind_shader_opaque: Shader
var wind_shader_cutout: Shader

func _init() -> void:
	wind_shader_opaque = _create_wind_shader(false)
	wind_shader_cutout = _create_wind_shader(true)
	trees = _extract_variants(TREE_FILES, 0.14, 0.5, 4.5)
	bushes = _extract_variants(BUSH_FILES, 0.08, 0.1, 1.0)
	rocks = _extract_variants(ROCK_FILES, 0.0, 0.0, 1.0)
	grass = _extract_freepack_grass()
	if grass.is_empty():
		grass = _extract_variants(GRASS_FILES, 0.10, 0.03, 0.5)
	flowers = _extract_variants(FLOWER_FILES, 0.06, 0.03, 0.45)

func populate_chunk(chunk_root: Node3D, chunk_z_start: float, chunk_z_end: float, chunk_idx: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(RoadMath.world_seed + chunk_idx * 7919)

	var tree_batches := _new_batches(trees)
	var far_tree_batches := _new_batches(trees)
	var bush_batches := _new_batches(bushes)
	var rock_batches := _new_batches(rocks)
	var grass_batches := _new_batches(grass)
	var flower_batches := _new_batches(flowers)

	var z := chunk_z_start
	while z > chunk_z_end:
		for side: float in [-1.0, 1.0]:
			# Near-road trees (shadow-casting + trunk collider)
			for t_i in range(2):
				if t_i == 0 or rng.randf() < 0.75:
					var tz := z + rng.randf_range(-5.5, 5.5)
					var x := RoadMath.road_x(tz) + side * rng.randf_range(10.0, 28.0)
					var y := RoadMath.terrain_y(x, tz)
					var s := rng.randf_range(1.0, 1.65)
					_add_to_batch(trees, tree_batches, rng, _make_xform(Vector3(x, y, tz), rng.randf_range(0.0, TAU), s), _rand_tint(rng, 0.88, 1.12))
					_add_cylinder_collider(chunk_root, Vector3(x, y, tz), 0.45 * s, 4.0 * s)

			# Deeper forest trees (no shadow casting, distance culled)
			for f_i in range(3):
				var tz := z + rng.randf_range(-6.5, 6.5)
				var x := RoadMath.road_x(tz) + side * rng.randf_range(28.0, 110.0)
				var s := rng.randf_range(1.2, 2.2)
				_add_to_batch(trees, far_tree_batches, rng, _make_xform(Vector3(x, RoadMath.terrain_y(x, tz), tz), rng.randf_range(0.0, TAU), s), _rand_tint(rng, 0.84, 1.14))

			# Bushes & plants
			if rng.randf() < 0.8:
				var bz := z + rng.randf_range(-5.0, 5.0)
				var x := RoadMath.road_x(bz) + side * rng.randf_range(7.2, 26.0)
				var s := rng.randf_range(1.2, 2.1)
				_add_to_batch(bushes, bush_batches, rng, _make_xform(Vector3(x, RoadMath.terrain_y(x, bz), bz), rng.randf_range(0.0, TAU), s), _rand_tint(rng, 0.86, 1.12))

			# Stylized boulders (with collider when near the road)
			if rng.randf() < 0.45:
				var rz := z + rng.randf_range(-5.0, 5.0)
				var offset := side * rng.randf_range(8.5, 34.0)
				var x := RoadMath.road_x(rz) + offset
				var y := RoadMath.terrain_y(x, rz)
				var s := rng.randf_range(1.4, 2.8)
				_add_to_batch(rocks, rock_batches, rng, _make_xform(Vector3(x, y, rz), rng.randf_range(0.0, TAU), s), Color.WHITE)
				if absf(offset) < 25.0:
					_add_sphere_collider(chunk_root, Vector3(x, y, rz), 0.55 * s)

			# Wildflower clumps along shoulders
			if rng.randf() < 0.75:
				var fz := z + rng.randf_range(-4.5, 4.5)
				var x := RoadMath.road_x(fz) + side * rng.randf_range(5.2, 18.0)
				_add_to_batch(flowers, flower_batches, rng, _make_xform(Vector3(x, RoadMath.terrain_y(x, fz), fz), rng.randf_range(0.0, TAU), rng.randf_range(1.1, 1.9)), _rand_tint(rng, 0.9, 1.12))

			# Dense yellow grass across shoulders & hillsides
			for i in range(12):
				var gz := z + rng.randf_range(-6.0, 6.0)
				var gx := RoadMath.road_x(gz) + side * rng.randf_range(4.8, 24.0)
				_add_to_batch(grass, grass_batches, rng, _make_xform(Vector3(gx, RoadMath.terrain_y(gx, gz), gz), rng.randf_range(0.0, TAU), rng.randf_range(0.85, 1.65)), _rand_grass_tint(rng))

			for i in range(12):
				var gz := z + rng.randf_range(-6.0, 6.0)
				var gx := RoadMath.road_x(gz) + side * rng.randf_range(24.0, 95.0)
				_add_to_batch(grass, grass_batches, rng, _make_xform(Vector3(gx, RoadMath.terrain_y(gx, gz), gz), rng.randf_range(0.0, TAU), rng.randf_range(1.1, 2.1)), _rand_grass_tint(rng))

		z -= 14.0

	_commit_batches(chunk_root, trees, tree_batches, true, 320.0)
	_commit_batches(chunk_root, trees, far_tree_batches, false, 360.0)
	_commit_batches(chunk_root, bushes, bush_batches, false, 200.0)
	_commit_batches(chunk_root, rocks, rock_batches, true, 280.0)
	_commit_batches(chunk_root, grass, grass_batches, false, 170.0)
	_commit_batches(chunk_root, flowers, flower_batches, false, 140.0)

func _extract_freepack_grass() -> Array:
	var variants := []
	var scene := load(FREEPACK_GRASS_FBX) as PackedScene
	if not scene:
		return variants
	var col_tex := load(FREEPACK_GRASS_COLOR) as Texture2D
	var alpha_tex := load(FREEPACK_GRASS_ALPHA) as Texture2D
	var temp := scene.instantiate() as Node3D
	if not temp:
		return variants

	var meshes: Array[MeshInstance3D] = []
	_find_all_meshes(temp, meshes)
	for mi in meshes:
		if not mi.mesh:
			continue
		var aabb := mi.mesh.get_aabb()
		if aabb.size.y < 0.001:
			continue
		var mesh_copy := mi.mesh.duplicate() as Mesh
		var norm_scale := 0.75 / aabb.size.y
		var center_xz := Vector3(aabb.position.x + aabb.size.x * 0.5, aabb.position.y, aabb.position.z + aabb.size.z * 0.5)
		var norm_xform := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * norm_scale), -center_xz * norm_scale)
		var sway_amp := 0.09 / norm_scale

		for s_idx in range(mesh_copy.get_surface_count()):
			var smat := ShaderMaterial.new()
			smat.shader = wind_shader_cutout
			smat.set_shader_parameter("base_color", Color(1.15, 0.96, 0.42))
			smat.set_shader_parameter("roughness_val", 0.85)
			smat.set_shader_parameter("use_alpha_scissor", alpha_tex != null)
			smat.set_shader_parameter("sway_amp", sway_amp)
			smat.set_shader_parameter("sway_y0", aabb.position.y)
			smat.set_shader_parameter("sway_y1", aabb.position.y + aabb.size.y)
			if col_tex:
				smat.set_shader_parameter("has_albedo", true)
				smat.set_shader_parameter("tex_albedo", col_tex)
			if alpha_tex:
				smat.set_shader_parameter("has_alpha", true)
				smat.set_shader_parameter("tex_alpha", alpha_tex)
			mesh_copy.surface_set_material(s_idx, smat)

		variants.append([{"mesh": mesh_copy, "xform": norm_xform}])

	temp.free()
	return variants

func _find_all_meshes(node: Node, out_list: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out_list.append(node as MeshInstance3D)
	for child in node.get_children():
		_find_all_meshes(child, out_list)

func _extract_variants(file_paths: Array, sway_strength: float, sway_min_y: float, sway_max_y: float) -> Array:
	var variants := []
	for path in file_paths:
		var scene := load(path) as PackedScene
		if not scene:
			continue
		var temp := scene.instantiate() as Node3D
		if not temp:
			continue
		var parts := []
		_collect_meshes(temp, Transform3D.IDENTITY, parts, sway_strength, sway_min_y, sway_max_y)
		if not parts.is_empty():
			variants.append(parts)
		temp.free()
	return variants

func _collect_meshes(node: Node, xform: Transform3D, out_parts: Array, sway_strength: float, sway_min_y: float, sway_max_y: float) -> void:
	var cur := xform * (node as Node3D).transform if node is Node3D else xform
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh:
			var mesh_copy := mi.mesh.duplicate() as Mesh
			_apply_nature_materials(mesh_copy, sway_strength, sway_min_y, sway_max_y)
			out_parts.append({"mesh": mesh_copy, "xform": cur})
	for child in node.get_children():
		_collect_meshes(child, cur, out_parts, sway_strength, sway_min_y, sway_max_y)

func _create_wind_shader(is_cutout: bool) -> Shader:
	var shader := Shader.new()
	var cull_line := "render_mode cull_disabled;" if is_cutout else ""
	shader.code = """
shader_type spatial;
%s
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_alpha : filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tex_roughness : filter_linear_mipmap, repeat_enable;
uniform bool has_albedo = false;
uniform bool has_alpha = false;
uniform bool has_normal = false;
uniform bool has_roughness = false;
uniform vec4 base_color = vec4(1.0);
uniform float roughness_val = 0.85;
uniform float metallic_val = 0.0;
uniform bool use_alpha_scissor = false;
uniform float sway_amp = 0.12;
uniform float sway_y0 = 0.2;
uniform float sway_y1 = 4.0;

varying vec4 inst_color;

void vertex() {
	inst_color = COLOR;
	float h = clamp((VERTEX.y - sway_y0) / max(sway_y1 - sway_y0, 0.01), 0.0, 1.0);
	vec3 inst_pos = MODEL_MATRIX[3].xyz;
	float phase = inst_pos.x * 0.37 + inst_pos.z * 0.29;
	float gust = sin(TIME * 1.9 + phase) + 0.45 * sin(TIME * 3.7 + phase * 1.7);
	VERTEX.x += gust * sway_amp * h * h;
	VERTEX.z += cos(TIME * 1.5 + phase) * sway_amp * 0.6 * h * h;
}

void fragment() {
	vec4 col = base_color * inst_color;
	if (has_albedo) {
		col *= texture(tex_albedo, UV);
	}
	if (has_alpha) {
		col.a = texture(tex_alpha, UV).r;
	}
	if (use_alpha_scissor && col.a < 0.45) {
		discard;
	}
	ALBEDO = col.rgb;
	ROUGHNESS = has_roughness ? texture(tex_roughness, UV).g * roughness_val : roughness_val;
	METALLIC = metallic_val;
	if (has_normal) {
		NORMAL_MAP = texture(tex_normal, UV).rgb;
	}
}
""" % cull_line
	return shader

func _apply_nature_materials(mesh: Mesh, sway_strength: float, sway_min_y: float, sway_max_y: float) -> void:
	for s_idx in range(mesh.get_surface_count()):
		var orig := mesh.surface_get_material(s_idx) as StandardMaterial3D
		if not orig:
			continue
		var alb_tex: Texture2D = orig.albedo_texture
		var norm_tex: Texture2D = orig.normal_texture
		var is_cutout := (orig.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or orig.cull_mode == BaseMaterial3D.CULL_DISABLED)

		if not alb_tex and FBX_TEX_MAP.has(orig.resource_name):
			var info: Array = FBX_TEX_MAP[orig.resource_name]
			alb_tex = load(TEX_PATH + info[0]) as Texture2D
			if info[1] != "":
				norm_tex = load(TEX_PATH + info[1]) as Texture2D
			is_cutout = info[2]

		if sway_strength <= 0.0:
			if alb_tex and not orig.albedo_texture:
				var mat_copy := orig.duplicate() as StandardMaterial3D
				mat_copy.albedo_texture = alb_tex
				mat_copy.albedo_color = Color.WHITE
				if norm_tex:
					mat_copy.normal_enabled = true
					mat_copy.normal_texture = norm_tex
				mesh.surface_set_material(s_idx, mat_copy)
			continue

		var smat := ShaderMaterial.new()
		smat.shader = wind_shader_cutout if is_cutout else wind_shader_opaque
		smat.set_shader_parameter("base_color", Color.WHITE if alb_tex else orig.albedo_color)
		smat.set_shader_parameter("roughness_val", orig.roughness)
		smat.set_shader_parameter("metallic_val", orig.metallic)
		smat.set_shader_parameter("use_alpha_scissor", is_cutout)
		smat.set_shader_parameter("sway_amp", sway_strength)
		smat.set_shader_parameter("sway_y0", sway_min_y)
		smat.set_shader_parameter("sway_y1", sway_max_y)
		if alb_tex:
			smat.set_shader_parameter("has_albedo", true)
			smat.set_shader_parameter("tex_albedo", alb_tex)
		if orig.roughness_texture:
			smat.set_shader_parameter("has_roughness", true)
			smat.set_shader_parameter("tex_roughness", orig.roughness_texture)
		if norm_tex:
			smat.set_shader_parameter("has_normal", true)
			smat.set_shader_parameter("tex_normal", norm_tex)
		mesh.surface_set_material(s_idx, smat)

static func _new_batches(variants: Array) -> Array:
	var batches := []
	for parts in variants:
		var part_lists := []
		for _p in parts:
			part_lists.append({"xforms": [], "colors": []})
		batches.append(part_lists)
	return batches

static func _make_xform(pos: Vector3, yaw: float, s: float) -> Transform3D:
	return Transform3D(Basis().rotated(Vector3.UP, yaw).scaled(Vector3.ONE * s), pos)

static func _rand_tint(rng: RandomNumberGenerator, lo: float, hi: float) -> Color:
	var v := rng.randf_range(lo, hi)
	return Color(v * rng.randf_range(0.95, 1.05), v * rng.randf_range(0.95, 1.05), v * rng.randf_range(0.92, 1.02))

static func _rand_grass_tint(rng: RandomNumberGenerator) -> Color:
	return Color(rng.randf_range(0.90, 1.12), rng.randf_range(0.84, 1.08), rng.randf_range(0.75, 1.05))

static func _add_to_batch(variants: Array, batches: Array, rng: RandomNumberGenerator, xf: Transform3D, tint: Color) -> void:
	if variants.is_empty():
		return
	var v_idx := rng.randi_range(0, variants.size() - 1)
	var parts: Array = variants[v_idx]
	var part_lists: Array = batches[v_idx]
	for p_idx in range(parts.size()):
		part_lists[p_idx]["xforms"].append(xf * (parts[p_idx]["xform"] as Transform3D))
		part_lists[p_idx]["colors"].append(tint)

static func _commit_batches(parent: Node3D, variants: Array, batches: Array, cast_shadows: bool, vis_range: float) -> void:
	for v_idx in range(variants.size()):
		var parts: Array = variants[v_idx]
		var part_lists: Array = batches[v_idx]
		for p_idx in range(parts.size()):
			var xforms: Array = part_lists[p_idx]["xforms"]
			var colors: Array = part_lists[p_idx]["colors"]
			if xforms.is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = parts[p_idx]["mesh"] as Mesh
			mm.instance_count = xforms.size()
			for i in range(xforms.size()):
				mm.set_instance_transform(i, xforms[i])
				mm.set_instance_color(i, colors[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			if not cast_shadows:
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if vis_range > 0.0:
				mmi.visibility_range_end = vis_range
			parent.add_child(mmi)

static func _add_cylinder_collider(parent: Node3D, pos: Vector3, radius: float, height: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	shape.shape = cyl
	shape.position.y = height * 0.5
	body.add_child(shape)
	parent.add_child(body)

static func _add_sphere_collider(parent: Node3D, pos: Vector3, radius: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	shape.shape = sphere
	shape.position.y = radius * 0.5
	body.add_child(shape)
	parent.add_child(body)

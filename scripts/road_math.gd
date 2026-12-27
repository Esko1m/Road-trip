extends RefCounted
# Procedural curve and elevation functions for the road, terrain, and nature props.

static var phase_x1 := 0.0
static var phase_x2 := 0.0
static var phase_y1 := 0.0
static var phase_y2 := 0.0
static var world_seed := 6502026

static func randomize_world() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	world_seed = rng.randi()
	phase_x1 = rng.randf_range(0.0, TAU)
	phase_x2 = rng.randf_range(0.0, TAU)
	phase_y1 = rng.randf_range(0.0, TAU)
	phase_y2 = rng.randf_range(0.0, TAU)

static func road_x(z: float) -> float:
	var t := -z
	return 28.0 * (sin(t * 0.008 + phase_x1) - sin(phase_x1)) + 14.0 * (sin(t * 0.019 + phase_x2) - sin(phase_x2))

static func road_y(z: float) -> float:
	var t := -z
	return 9.0 * (cos(phase_y1) - cos(t * 0.011 + phase_y1)) + 4.5 * (sin(t * 0.023 + phase_y2) - sin(phase_y2))

static func road_forward(z: float) -> Vector3:
	const EPS := 0.25
	var dx := (road_x(z - EPS) - road_x(z + EPS)) / (2.0 * EPS)
	var dy := (road_y(z - EPS) - road_y(z + EPS)) / (2.0 * EPS)
	return Vector3(dx, dy, -1.0).normalized()

static func road_right(z: float) -> Vector3:
	const EPS := 0.25
	var dx := (road_x(z - EPS) - road_x(z + EPS)) / (2.0 * EPS)
	return Vector3(1.0, 0.0, dx).normalized()

static func terrain_y(x: float, z: float) -> float:
	var rx := road_x(z)
	var ry := road_y(z)
	var dist_from_shoulder := maxf(absf(x - rx) - 6.5, 0.0)
	var blend := clampf(dist_from_shoulder / 18.0, 0.0, 1.0)
	var hill := 7.0 * sin(x * 0.032 + z * 0.018 + phase_y1) + 4.5 * cos(x * 0.021 - z * 0.029 + phase_x1) + 2.2 * sin(x * 0.065 - z * 0.045)
	return ry + hill * blend

class_name Wind
extends RefCounted
## Wind = fixed base field (shaped by the relief, computed at generation)
##      + a smooth time-varying perturbation of direction and strength.
##
## Sampling is cheap, so seeds and particles can query it at any position.

var _world: WorldData
var _noise_angle := FastNoiseLite.new()
var _noise_strength := FastNoiseLite.new()
var _angle_amp: float
var _strength_amp: float
var _spatial: float
var _time_scale: float


func _init(world: WorldData) -> void:
	_world = world
	_angle_amp = deg_to_rad(Config.get_float("wind.variation_angle_deg", 35.0))
	_strength_amp = Config.get_float("wind.variation_strength", 0.5)
	_spatial = Config.get_float("wind.variation_spatial_scale", 0.02)
	_time_scale = Config.get_float("wind.variation_time_scale", 0.15)
	for n in [_noise_angle, _noise_strength]:
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.frequency = 1.0
		n.fractal_octaves = 2
	_noise_angle.seed = world.world_seed + 303
	_noise_strength.seed = world.world_seed + 404


## Base (average) wind at a tile index.
func base_at(i: int) -> Vector2:
	return Vector2(_world.wind_base_x[i], _world.wind_base_y[i])


## Current wind at a position in tiles, at simulated time [param t] seconds.
func sample(pos: Vector2, t: float) -> Vector2:
	var base := base_at(_world.index_at(pos))
	var sx := pos.x * _spatial
	var sy := pos.y * _spatial
	var st := t * _time_scale
	var angle := _noise_angle.get_noise_3d(sx, sy, st) * _angle_amp
	var strength := 1.0 + _noise_strength.get_noise_3d(sx, sy, st) * _strength_amp
	return base.rotated(angle) * maxf(strength, 0.0)

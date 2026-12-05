class_name WorldGenerator
extends RefCounted
## Procedural world generation.
##
## Pipeline (every step reads its parameters from the config):
##   1. Altitude: fractal noise + falloff towards the map edges (island).
##   2. Priority-flood: fills depressions and gives every tile a drainage
##      direction towards the sea.
##   3. Base wind field: prevailing wind deflected and slowed by the relief.
##   4. Precipitation: moisture carried from the sea by the wind, with more
##      rain on windward slopes and rain shadow behind mountains.
##   5. Flow accumulation: rivers where enough rain water gathers; lakes in
##      filled depressions.
##   6. Distance to water.
##   7. Temperature: latitude + altitude lapse rate + a little noise.
##   8. Humidity: precipitation + proximity to water.
##   9. Biome classification from altitude, temperature and humidity.

const NEIGHBORS_8 := [
	Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
	Vector2i(-1, 0), Vector2i(1, 0),
	Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1),
]
const NEIGHBORS_4 := [
	Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1),
]

var _w: int
var _h: int
var _world: WorldData
# Intermediate results.
var _filled := PackedFloat64Array()
var _receiver := PackedInt32Array()
var _flood_order := PackedInt32Array()
var _is_river := PackedByteArray()
var _is_lake := PackedByteArray()
# Working copies of the world fields (written in place, handed over at the end).
var _alt := PackedFloat32Array()
var _temp := PackedFloat32Array()
var _hum := PackedFloat32Array()
var _precip := PackedFloat32Array()
var _biome := PackedByteArray()
var _water_dist := PackedInt32Array()
var _wind_x := PackedFloat32Array()
var _wind_y := PackedFloat32Array()
var _flow := PackedFloat32Array()


## Generates a complete world. Pass [param world_seed] to override the config.
func generate(world_seed: int = -1) -> WorldData:
	var t0 := Time.get_ticks_msec()
	_w = Config.get_int("world.width", 256)
	_h = Config.get_int("world.height", 256)
	if world_seed < 0:
		world_seed = Config.get_int("world.seed", 12345)
	_world = WorldData.new(_w, _h, world_seed)
	_world.sea_level = Config.get_float("world.terrain.sea_level", 0.38)
	var n := _w * _h
	_alt.resize(n)
	_temp.resize(n)
	_hum.resize(n)
	_precip.resize(n)
	_biome.resize(n)
	_water_dist.resize(n)

	_generate_altitude()
	_priority_flood()
	_generate_wind()
	_generate_precipitation()
	_generate_rivers()
	_compute_water_distance()
	_generate_temperature()
	_generate_humidity()
	_classify_biomes()

	_world.altitude = _alt
	_world.temperature = _temp
	_world.humidity = _hum
	_world.precipitation = _precip
	_world.biome = _biome
	_world.water_distance = _water_dist
	_world.wind_base_x = _wind_x
	_world.wind_base_y = _wind_y
	_world.flow = _flow

	print("WorldGenerator: %dx%d world (seed %d) generated in %d ms" % [_w, _h, world_seed, Time.get_ticks_msec() - t0])
	return _world


# --- 1. Altitude ------------------------------------------------------------

func _generate_altitude() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = _world.world_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = Config.get_float("world.terrain.noise_frequency", 0.008)
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = Config.get_int("world.terrain.noise_octaves", 5)
	noise.fractal_lacunarity = Config.get_float("world.terrain.noise_lacunarity", 2.0)
	noise.fractal_gain = Config.get_float("world.terrain.noise_gain", 0.5)

	var exponent := Config.get_float("world.terrain.height_exponent", 1.25)
	var falloff_width := Config.get_float("world.terrain.edge_falloff_width", 0.22)
	var falloff_strength := Config.get_float("world.terrain.edge_falloff_strength", 0.75)
	var half_min := minf(_w, _h) * 0.5

	# Raw noise and its actual range, so the result always spans 0..1.
	var raw := PackedFloat32Array()
	raw.resize(_w * _h)
	var lo := INF
	var hi := -INF
	for y in _h:
		for x in _w:
			var v := noise.get_noise_2d(x, y)
			raw[y * _w + x] = v
			lo = minf(lo, v)
			hi = maxf(hi, v)
	var span := maxf(hi - lo, 0.0001)

	for y in _h:
		for x in _w:
			var i := y * _w + x
			var a := pow((raw[i] - lo) / span, exponent)
			# Falloff near the borders so the world is surrounded by sea.
			var edge := minf(minf(x, _w - 1 - x), minf(y, _h - 1 - y)) / half_min
			var f := 1.0 - clampf(edge / falloff_width, 0.0, 1.0)
			a -= falloff_strength * f * f
			_alt[i] = clampf(a, 0.0, 1.0)


# --- 2. Priority flood --------------------------------------------------------

## Priority-flood with epsilon (Barnes et al. 2014). Produces:
## - _filled: altitude with depressions filled (slightly sloped).
## - _receiver: the tile each tile drains into (-1 for the map border).
## - _flood_order: tiles from lowest to highest along the drainage network.
func _priority_flood() -> void:
	var n := _w * _h
	_filled.resize(n)
	_receiver.resize(n)
	_receiver.fill(-1)
	_flood_order.resize(0)
	var closed := PackedByteArray()
	closed.resize(n)
	var heap := MinHeap.new()
	const EPS := 0.000001

	for y in _h:
		for x in _w:
			if x == 0 or y == 0 or x == _w - 1 or y == _h - 1:
				var i := y * _w + x
				_filled[i] = _alt[i]
				closed[i] = 1
				heap.push(_filled[i], i)

	while not heap.is_empty():
		var c := heap.pop()
		_flood_order.append(c)
		var cx := c % _w
		var cy := c / _w
		for off: Vector2i in NEIGHBORS_8:
			var nx := cx + off.x
			var ny := cy + off.y
			if nx < 0 or ny < 0 or nx >= _w or ny >= _h:
				continue
			var nb := ny * _w + nx
			if closed[nb] == 1:
				continue
			closed[nb] = 1
			_filled[nb] = maxf(_alt[nb], _filled[c] + EPS)
			_receiver[nb] = c
			heap.push(_filled[nb], nb)


# --- 3. Wind ------------------------------------------------------------------

func _generate_wind() -> void:
	var sea := _world.sea_level
	var dir_deg := Config.get_float("wind.prevailing_direction_deg", 200.0)
	var base_speed := Config.get_float("wind.base_speed", 1.0)
	var deflection := Config.get_float("wind.terrain_deflection", 18.0)
	var uphill_slow := Config.get_float("wind.uphill_slowdown", 12.0)
	var alt_speedup := Config.get_float("wind.altitude_speedup", 0.8)
	var passes := Config.get_int("wind.smoothing_passes", 3)
	var prevailing := Vector2.from_angle(deg_to_rad(dir_deg))

	var wx := PackedFloat32Array()
	var wy := PackedFloat32Array()
	wx.resize(_w * _h)
	wy.resize(_w * _h)
	for y in _h:
		for x in _w:
			var i := y * _w + x
			var g := _gradient(x, y)
			var w := prevailing - g * deflection
			if w.length_squared() < 0.0001:
				w = prevailing
			var above := maxf(_alt[i] - sea, 0.0)
			var speed := base_speed * clampf(1.0 - maxf(prevailing.dot(g), 0.0) * uphill_slow + above * alt_speedup, 0.2, 2.5)
			w = w.normalized() * speed
			wx[i] = w.x
			wy[i] = w.y

	for _pass in passes:
		wx = _box_blur(wx)
		wy = _box_blur(wy)
	_wind_x = wx
	_wind_y = wy


## Altitude gradient (central differences). Water counts as flat sea level.
func _gradient(x: int, y: int) -> Vector2:
	var sea := _world.sea_level
	var xl := maxi(x - 1, 0)
	var xr := mini(x + 1, _w - 1)
	var yu := maxi(y - 1, 0)
	var yd := mini(y + 1, _h - 1)
	var gx := maxf(_alt[y * _w + xr], sea) - maxf(_alt[y * _w + xl], sea)
	var gy := maxf(_alt[yd * _w + x], sea) - maxf(_alt[yu * _w + x], sea)
	return Vector2(gx / maxf(xr - xl, 1), gy / maxf(yd - yu, 1))


func _box_blur(src: PackedFloat32Array) -> PackedFloat32Array:
	var dst := PackedFloat32Array()
	dst.resize(src.size())
	for y in _h:
		for x in _w:
			var sum := 0.0
			var count := 0
			for dy in range(-1, 2):
				var yy := y + dy
				if yy < 0 or yy >= _h:
					continue
				for dx in range(-1, 2):
					var xx := x + dx
					if xx < 0 or xx >= _w:
						continue
					sum += src[yy * _w + xx]
					count += 1
			dst[y * _w + x] = sum / count
	return dst


# --- 4. Precipitation -----------------------------------------------------------

func _generate_precipitation() -> void:
	var sea := _world.sea_level
	var steps := Config.get_int("world.climate.precipitation_trace_steps", 16)
	var step_len := Config.get_float("world.climate.precipitation_trace_step_tiles", 2.0)
	var base := Config.get_float("world.climate.precipitation_base", 0.25)
	var ocean_w := Config.get_float("world.climate.precipitation_ocean_weight", 0.55)
	var noise_w := Config.get_float("world.climate.precipitation_noise_weight", 0.2)
	var upslope_w := Config.get_float("world.climate.precipitation_upslope_weight", 6.0)
	var shadow_w := Config.get_float("world.climate.rain_shadow_weight", 2.5)

	var noise := FastNoiseLite.new()
	noise.seed = _world.world_seed + 101
	noise.frequency = 0.015
	noise.fractal_octaves = 3

	for y in _h:
		for x in _w:
			var i := y * _w + x
			var alt := _alt[i]
			if alt < sea:
				_precip[i] = 1.0
				continue
			var wind := Vector2(_wind_x[i], _wind_y[i])
			var dir := wind.normalized() if wind.length_squared() > 0.0 else Vector2.RIGHT
			# Walk upwind looking for the sea and for mountains in the way.
			var oceanity := 0.0
			var max_alt := alt
			for k in range(1, steps + 1):
				var px := int(round(x - dir.x * k * step_len))
				var py := int(round(y - dir.y * k * step_len))
				if px < 0 or py < 0 or px >= _w or py >= _h:
					oceanity = 1.0 - float(k - 1) / steps
					break
				var a := _alt[py * _w + px]
				if a < sea:
					oceanity = 1.0 - float(k - 1) / steps
					break
				max_alt = maxf(max_alt, a)
			var shadow := maxf(max_alt - alt, 0.0)
			var upslope := maxf(dir.dot(_gradient(x, y)), 0.0)
			var p := base + oceanity * ocean_w + noise.get_noise_2d(x, y) * noise_w \
					+ upslope * upslope_w - shadow * shadow_w
			_precip[i] = clampf(p, 0.0, 1.0)


# --- 5. Rivers and lakes ----------------------------------------------------------

func _generate_rivers() -> void:
	var sea := _world.sea_level
	var n := _w * _h
	var threshold := Config.get_float("world.rivers.flow_threshold", 60.0)
	var lake_depth := Config.get_float("world.rivers.lake_min_depth", 0.008)
	_is_river.resize(n)
	_is_river.fill(0)
	_is_lake.resize(n)
	_is_lake.fill(0)

	var acc := PackedFloat32Array()
	acc.resize(n)
	# From the highest tile down to the lowest, pass water downstream.
	for k in range(_flood_order.size() - 1, -1, -1):
		var c := _flood_order[k]
		if _alt[c] < sea:
			continue
		acc[c] += _precip[c]
		var r := _receiver[c]
		if r >= 0:
			acc[r] += acc[c]
	_flow = acc

	for i in n:
		if _alt[i] < sea:
			continue
		if _filled[i] - _alt[i] > lake_depth:
			_is_lake[i] = 1
		elif acc[i] >= threshold:
			_is_river[i] = 1

	# Rivers follow 8-directional drainage; where a step is diagonal, also
	# mark an orthogonal tile so the river looks continuous in pixel art.
	var extra := _is_river.duplicate()
	for i in n:
		if _is_river[i] == 0:
			continue
		var r := _receiver[i]
		if r < 0:
			continue
		var cx := i % _w
		var cy := i / _w
		var dx := r % _w - cx
		var dy := r / _w - cy
		if dx != 0 and dy != 0:
			var j := cy * _w + cx + dx
			if _alt[j] >= sea and _is_lake[j] == 0:
				extra[j] = 1
	_is_river = extra


# --- 6. Distance to water ---------------------------------------------------------

func _compute_water_distance() -> void:
	var n := _w * _h
	var sea := _world.sea_level
	var dist := _water_dist
	dist.fill(-1)
	var queue := PackedInt32Array()
	for i in n:
		if _alt[i] < sea or _is_river[i] == 1 or _is_lake[i] == 1:
			dist[i] = 0
			queue.append(i)
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		var cx := c % _w
		var cy := c / _w
		for off: Vector2i in NEIGHBORS_4:
			var nx := cx + off.x
			var ny := cy + off.y
			if nx < 0 or ny < 0 or nx >= _w or ny >= _h:
				continue
			var nb := ny * _w + nx
			if dist[nb] == -1:
				dist[nb] = dist[c] + 1
				queue.append(nb)
	_water_dist = dist


# --- 7. Temperature -----------------------------------------------------------------

func _generate_temperature() -> void:
	var sea := _world.sea_level
	var lat_n := Config.get_float("world.climate.latitude_north", 55.0)
	var lat_s := Config.get_float("world.climate.latitude_south", 5.0)
	var t_eq := Config.get_float("world.climate.equator_temperature_c", 30.0)
	var t_pole := Config.get_float("world.climate.pole_temperature_c", -20.0)
	var lapse := Config.get_float("world.climate.lapse_rate_c_per_km", 6.5)
	var noise_c := Config.get_float("world.climate.temperature_noise_c", 3.0)
	var max_elev := Config.get_float("world.terrain.max_elevation_m", 4500.0)

	var noise := FastNoiseLite.new()
	noise.seed = _world.world_seed + 202
	noise.frequency = 0.02
	noise.fractal_octaves = 2

	for y in _h:
		var lat := lerpf(lat_n, lat_s, float(y) / maxf(_h - 1, 1))
		var t_sea := t_eq - (t_eq - t_pole) * absf(lat) / 90.0
		for x in _w:
			var i := y * _w + x
			var elev_m := maxf(_alt[i] - sea, 0.0) / (1.0 - sea) * max_elev
			_temp[i] = t_sea - lapse * elev_m / 1000.0 + noise.get_noise_2d(x, y) * noise_c


# --- 8. Humidity ----------------------------------------------------------------------

func _generate_humidity() -> void:
	var spread := Config.get_float("world.climate.humidity_water_spread", 6.0)
	var water_w := Config.get_float("world.climate.humidity_water_weight", 0.45)
	var precip_w := Config.get_float("world.climate.humidity_precipitation_weight", 0.75)
	for i in _w * _h:
		var proximity := exp(-float(_water_dist[i]) / spread)
		_hum[i] = clampf(_precip[i] * precip_w + proximity * water_w, 0.0, 1.0)


# --- 9. Biomes --------------------------------------------------------------------------

func _classify_biomes() -> void:
	var sea := _world.sea_level
	var shallow_band := Config.get_float("world.terrain.shallow_water_band", 0.05)
	var beach_band := Config.get_float("world.terrain.beach_band", 0.02)
	var mountain := Config.get_float("world.terrain.mountain_level", 0.78)
	var r: Dictionary = Config.get_dict("world.biome_rules")
	var snow_t := float(r.get("snow_temperature_c", -6.0))
	var tundra_t := float(r.get("tundra_temperature_c", 1.0))
	var hot_t := float(r.get("hot_temperature_c", 21.0))
	var desert_hot := float(r.get("desert_humidity_hot", 0.28))
	var desert_temp := float(r.get("desert_humidity_temperate", 0.18))
	var jungle_h := float(r.get("jungle_humidity", 0.62))
	var forest_h := float(r.get("forest_humidity", 0.45))
	var swamp_h := float(r.get("swamp_humidity", 0.82))
	var swamp_t := float(r.get("swamp_min_temperature_c", 4.0))
	var swamp_max := float(r.get("swamp_max_height_above_sea", 0.06))

	for y in _h:
		for x in _w:
			var i := y * _w + x
			var alt := _alt[i]
			var t := _temp[i]
			var hum := _hum[i]
			var b := Biomes.GRASSLAND
			if alt < sea:
				b = Biomes.DEEP_WATER if alt < sea - shallow_band else Biomes.SHALLOW_WATER
			elif _is_lake[i] == 1:
				b = Biomes.SHALLOW_WATER
			elif _is_river[i] == 1:
				b = Biomes.RIVER
			elif alt >= mountain:
				b = Biomes.SNOW if t < snow_t else Biomes.ROCK
			elif t < snow_t:
				b = Biomes.SNOW
			elif t < tundra_t:
				b = Biomes.TUNDRA
			elif alt - sea < beach_band and _touches_sea(x, y):
				b = Biomes.BEACH
			elif hum >= swamp_h and t >= swamp_t and alt - sea < swamp_max:
				b = Biomes.SWAMP
			elif t >= hot_t:
				if hum < desert_hot:
					b = Biomes.DESERT
				elif hum >= jungle_h:
					b = Biomes.JUNGLE
				else:
					b = Biomes.GRASSLAND
			else:
				if hum < desert_temp:
					b = Biomes.DESERT
				elif hum >= forest_h:
					b = Biomes.FOREST
				else:
					b = Biomes.GRASSLAND
			_biome[i] = b


func _touches_sea(x: int, y: int) -> bool:
	var sea := _world.sea_level
	for off: Vector2i in NEIGHBORS_8:
		var nx := x + off.x
		var ny := y + off.y
		if nx < 0 or ny < 0 or nx >= _w or ny >= _h:
			return true
		if _alt[ny * _w + nx] < sea:
			return true
	return false

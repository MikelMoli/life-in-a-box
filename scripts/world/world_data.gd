class_name WorldData
extends RefCounted
## All per-tile data of the world, stored as flat packed arrays
## (index = y * width + x) for speed in GDScript.
##
## These fields are computed once by [WorldGenerator] (the environment is
## fixed in v1). Dynamic state (grass, creatures...) lives in the simulation
## systems, which own and write their own arrays.
##
## Performance note: never write [code]world.some_array[i] = v[/code] from
## another object in a loop. Packed arrays are copy-on-write, so that pattern
## may copy the whole array on every write. Build a local array and assign it
## once instead.

var width: int
var height: int
var world_seed: int
var sea_level: float

## Normalized altitude, 0..1. Values below [member sea_level] are under water.
var altitude := PackedFloat32Array()
## Temperature in degrees Celsius.
var temperature := PackedFloat32Array()
## Humidity, 0..1.
var humidity := PackedFloat32Array()
## Precipitation before water proximity is applied, 0..1 (kept for debugging).
var precipitation := PackedFloat32Array()
## Biome id per tile (see [Biomes]).
var biome := PackedByteArray()
## Distance in tiles to the nearest drinkable/open water tile.
var water_distance := PackedInt32Array()
## Base wind field (fixed). Direction * speed, in tiles per second-ish units.
var wind_base_x := PackedFloat32Array()
var wind_base_y := PackedFloat32Array()
## Accumulated river flow (debug / future use).
var flow := PackedFloat32Array()


func _init(w: int, h: int, s: int) -> void:
	width = w
	height = h
	world_seed = s
	var n := w * h
	altitude.resize(n)
	temperature.resize(n)
	humidity.resize(n)
	precipitation.resize(n)
	biome.resize(n)
	water_distance.resize(n)
	wind_base_x.resize(n)
	wind_base_y.resize(n)
	flow.resize(n)


func size() -> int:
	return width * height


func index(x: int, y: int) -> int:
	return y * width + x


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height


## Index of the tile under a world position in tiles (clamped to the map).
func index_at(pos: Vector2) -> int:
	var x := clampi(int(pos.x), 0, width - 1)
	var y := clampi(int(pos.y), 0, height - 1)
	return y * width + x

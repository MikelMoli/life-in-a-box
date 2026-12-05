class_name OverlayRenderer
extends Node2D
## Semi-transparent data layers drawn on top of the terrain
## (one pixel per tile, scaled up). Lives on its own CanvasLayer so the
## day/night tint does not affect readability.

enum Mode { NONE, TEMPERATURE, HUMIDITY, ALTITUDE, VEGETATION, WIND, PLANT_TOXICITY, PLANT_SEED_WEIGHT }

const MODE_NAMES := ["None", "Temperature", "Humidity", "Altitude", "Vegetation", "Wind", "Plant toxicity", "Plant seed weight"]

## Seconds between refreshes of layers that change over time.
const DYNAMIC_REFRESH := 0.5

var mode: Mode = Mode.NONE

var _world: WorldData
var _vegetation: Vegetation
var _plants: Plants
var _sprite: Sprite2D
var _image: Image
var _texture: ImageTexture
var _refresh_timer := 0.0

var _temp_gradient := Gradient.new()
var _hum_gradient := Gradient.new()


func _ready() -> void:
	_temp_gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	_temp_gradient.colors = PackedColorArray([
		Color("#2c3e9e"), Color("#4fc3f7"), Color("#8bc34a"), Color("#ffca28"), Color("#d84315"),
	])
	_hum_gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	_hum_gradient.colors = PackedColorArray([Color("#8d5524"), Color("#f1f1e6"), Color("#1565c0")])


func setup(world: WorldData, vegetation: Vegetation, plants: Plants, tile_size: int) -> void:
	_world = world
	_vegetation = vegetation
	_plants = plants
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.centered = false
		add_child(_sprite)
	_sprite.scale = Vector2(tile_size, tile_size)
	_sprite.modulate.a = Config.get_float("rendering.overlay_opacity", 0.7)
	_image = Image.create_empty(world.width, world.height, false, Image.FORMAT_RGBA8)
	_texture = ImageTexture.create_from_image(_image)
	_sprite.texture = _texture
	set_mode(mode)


func set_mode(m: Mode) -> void:
	mode = m
	if _world == null:
		return
	# Wind is drawn as arrows by WindOverlay; nothing to paint here.
	_sprite.visible = mode != Mode.NONE and mode != Mode.WIND
	if _sprite.visible:
		_repaint()


func _process(delta: float) -> void:
	var dynamic := mode == Mode.VEGETATION or mode == Mode.PLANT_TOXICITY or mode == Mode.PLANT_SEED_WEIGHT
	if dynamic and _sprite and _sprite.visible:
		_refresh_timer -= delta
		if _refresh_timer <= 0.0:
			_refresh_timer = DYNAMIC_REFRESH
			_repaint()


func _repaint() -> void:
	var w := _world.width
	var sea := _world.sea_level
	var tile_plant := _plants.tile_plant
	var plant_genes := _plants.genes
	for y in _world.height:
		for x in w:
			var i := y * w + x
			var c := Color.TRANSPARENT
			match mode:
				Mode.TEMPERATURE:
					c = _temp_gradient.sample(inverse_lerp(-20.0, 35.0, _world.temperature[i]))
				Mode.HUMIDITY:
					c = _hum_gradient.sample(_world.humidity[i])
				Mode.ALTITUDE:
					var a := _world.altitude[i]
					if a < sea:
						c = Color(0.05, 0.1, 0.25).lerp(Color(0.2, 0.35, 0.6), a / maxf(sea, 0.001))
					else:
						var t := (a - sea) / maxf(1.0 - sea, 0.001)
						c = Color(0.2, 0.2, 0.2).lerp(Color.WHITE, t)
						# Contour lines every 10% of land height.
						if fmod(t * 10.0, 1.0) < 0.08:
							c = c.darkened(0.4)
				Mode.VEGETATION:
					var g := _vegetation.grass[i]
					c = Color(0.1, 0.1, 0.1, 0.6).lerp(Color(0.2, 0.95, 0.2, 1.0), g)
				Mode.PLANT_TOXICITY, Mode.PLANT_SEED_WEIGHT:
					var p := tile_plant[i]
					if p >= 0:
						var gene := PlantGenome.TOXICITY if mode == Mode.PLANT_TOXICITY else PlantGenome.SEED_WEIGHT
						var v := plant_genes[p * Plants.G + gene]
						c = _temp_gradient.sample(v)
			_image.set_pixel(x, y, c)
	_texture.update(_image)

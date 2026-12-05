class_name TileArt
extends RefCounted
## Builds the terrain tile atlas.
##
## Every biome gets [code]art.tile_variants[/code] procedurally drawn pixel-art
## variants. Any biome can be replaced by hand-drawn art: put a PNG named
## [code]<biome_key>.png[/code] (e.g. [code]forest.png[/code]) in a
## [code]tiles/[/code] folder inside one of the [code]art.override_dirs[/code].
## The PNG is a horizontal strip of tile-sized variants (one or more).
##
## Atlas layout: row = biome id, column = variant.

var tile_size: int
var variants: int
var atlas: Image


func _init(biomes: Biomes) -> void:
	tile_size = Config.get_int("world.tile_size", 16)
	variants = maxi(Config.get_int("art.tile_variants", 4), 1)
	atlas = Image.create_empty(tile_size * variants, tile_size * Biomes.COUNT, false, Image.FORMAT_RGBA8)
	for id in Biomes.COUNT:
		var override := _load_override(Biomes.KEYS[id])
		for v in variants:
			var origin := Vector2i(v * tile_size, id * tile_size)
			if override != null:
				var count := maxi(override.get_width() / tile_size, 1)
				var src_rect := Rect2i((v % count) * tile_size, 0, tile_size, tile_size)
				atlas.blit_rect(override, src_rect, origin)
			else:
				var rng := RandomNumberGenerator.new()
				rng.seed = hash(Vector2i(id, v))
				_draw_tile(id, origin, biomes.colors[id], rng)


func _load_override(key: String) -> Image:
	for dir in Config.get_array("art.override_dirs"):
		var path := "%s/tiles/%s.png" % [str(dir), key]
		var img: Image = null
		if path.begins_with("res://"):
			if ResourceLoader.exists(path):
				var tex := load(path) as Texture2D
				if tex:
					img = tex.get_image()
		elif FileAccess.file_exists(path):
			img = Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and img.get_height() >= tile_size:
			img.convert(Image.FORMAT_RGBA8)
			print("TileArt: using override ", path)
			return img
	return null


# --- Procedural drawing ---------------------------------------------------------

func _draw_tile(id: int, o: Vector2i, base: Color, rng: RandomNumberGenerator) -> void:
	var s := tile_size
	# Base fill with subtle per-pixel noise.
	for y in s:
		for x in s:
			_px(o, x, y, base.lightened(rng.randf_range(0.0, 0.05)).darkened(rng.randf_range(0.0, 0.05)))

	match id:
		Biomes.DEEP_WATER:
			_waves(o, base.lightened(0.15), rng, 2)
		Biomes.SHALLOW_WATER, Biomes.RIVER:
			_waves(o, base.lightened(0.3), rng, 3)
		Biomes.BEACH:
			_specks(o, base.darkened(0.15), rng, s / 2)
			_specks(o, base.lightened(0.2), rng, s / 3)
		Biomes.GRASSLAND:
			_tufts(o, base.darkened(0.25), rng, s / 3)
			_specks(o, base.lightened(0.2), rng, s / 4)
			if rng.randf() < 0.35:
				_px(o, rng.randi_range(1, s - 2), rng.randi_range(1, s - 2), Color("#f2e35b"))
		Biomes.FOREST:
			_tufts(o, base.darkened(0.2), rng, s / 4)
			_tree(o, rng.randi_range(4, s - 5), rng.randi_range(4, s - 5), maxi(s / 4, 2), base.darkened(0.35), base.lightened(0.15))
		Biomes.JUNGLE:
			for _k in 3:
				_tree(o, rng.randi_range(3, s - 4), rng.randi_range(3, s - 4), maxi(s / 5, 2), base.darkened(0.3), base.lightened(0.25))
		Biomes.DESERT:
			_dunes(o, base.darkened(0.12), rng)
			_specks(o, base.lightened(0.15), rng, s / 4)
		Biomes.SWAMP:
			_puddle(o, rng.randi_range(3, s - 4), rng.randi_range(3, s - 4), maxi(s / 5, 2), Color("#3a5a55"))
			_tufts(o, base.darkened(0.3), rng, s / 3)
		Biomes.ROCK:
			_cracks(o, base.darkened(0.3), rng)
			_specks(o, base.lightened(0.25), rng, s / 3)
		Biomes.TUNDRA:
			_specks(o, base.lightened(0.2), rng, s / 2)
			_tufts(o, base.darkened(0.2), rng, s / 6)
		Biomes.SNOW:
			_specks(o, Color("#cfdbe6"), rng, s / 2)
			_specks(o, Color.WHITE, rng, s / 4)


func _px(o: Vector2i, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < tile_size and y < tile_size:
		atlas.set_pixel(o.x + x, o.y + y, c)


func _specks(o: Vector2i, c: Color, rng: RandomNumberGenerator, count: int) -> void:
	for _k in count:
		_px(o, rng.randi_range(0, tile_size - 1), rng.randi_range(0, tile_size - 1), c)


func _tufts(o: Vector2i, c: Color, rng: RandomNumberGenerator, count: int) -> void:
	for _k in count:
		var x := rng.randi_range(0, tile_size - 1)
		var y := rng.randi_range(1, tile_size - 1)
		_px(o, x, y, c)
		_px(o, x, y - 1, c)


func _waves(o: Vector2i, c: Color, rng: RandomNumberGenerator, count: int) -> void:
	for _k in count:
		var x := rng.randi_range(0, tile_size - 4)
		var y := rng.randi_range(1, tile_size - 2)
		_px(o, x, y, c)
		_px(o, x + 1, y - 1, c)
		_px(o, x + 2, y - 1, c)
		_px(o, x + 3, y, c)


func _tree(o: Vector2i, cx: int, cy: int, r: int, dark: Color, light: Color) -> void:
	_px(o, cx, cy + r, Color("#5b3b22"))
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			if x * x + y * y <= r * r:
				var c := light if (x < 0 and y < 0) else dark
				_px(o, cx + x, cy + y, c)


func _puddle(o: Vector2i, cx: int, cy: int, r: int, c: Color) -> void:
	for y in range(-r, r + 1):
		for x in range(-r - 1, r + 2):
			if x * x * 0.6 + y * y <= r * r:
				_px(o, cx + x, cy + y, c)


func _dunes(o: Vector2i, c: Color, rng: RandomNumberGenerator) -> void:
	var y0 := rng.randi_range(3, tile_size - 4)
	var phase := rng.randf() * TAU
	for x in tile_size:
		var y := y0 + int(round(sin(phase + x * 0.5) * 1.5))
		_px(o, x, y, c)


func _cracks(o: Vector2i, c: Color, rng: RandomNumberGenerator) -> void:
	var x := rng.randi_range(2, tile_size - 3)
	var y := 0
	while y < tile_size:
		_px(o, x, y, c)
		y += 1
		x += rng.randi_range(-1, 1)

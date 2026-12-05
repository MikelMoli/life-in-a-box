class_name TerrainRenderer
extends Node2D
## Draws the terrain with two levels of detail:
## - Near: a TileMapLayer using the pixel-art atlas from [TileArt].
## - Far: a single texture with one pixel per tile (biome colour), which is
##   cheaper and easier to read when zoomed out.

var tile_size: int
var _tilemap: TileMapLayer
var _far_sprite: Sprite2D
var _far_threshold: float


func setup(world: WorldData, biomes: Biomes) -> void:
	for child in get_children():
		child.queue_free()
	_far_threshold = Config.get_float("rendering.far_zoom_threshold", 0.35)

	var art := TileArt.new(biomes)
	tile_size = art.tile_size

	# --- Near: tile map ---
	var tileset := TileSet.new()
	tileset.tile_size = Vector2i(tile_size, tile_size)
	var source := TileSetAtlasSource.new()
	source.texture = ImageTexture.create_from_image(art.atlas)
	source.texture_region_size = Vector2i(tile_size, tile_size)
	tileset.add_source(source, 0)
	for id in Biomes.COUNT:
		for v in art.variants:
			source.create_tile(Vector2i(v, id))

	_tilemap = TileMapLayer.new()
	_tilemap.name = "Tiles"
	_tilemap.tile_set = tileset
	add_child(_tilemap)
	var biome_arr := world.biome
	var rng := RandomNumberGenerator.new()
	rng.seed = world.world_seed
	for y in world.height:
		for x in world.width:
			var id := biome_arr[y * world.width + x]
			_tilemap.set_cell(Vector2i(x, y), 0, Vector2i(rng.randi() % art.variants, id))

	# --- Far: one pixel per tile ---
	var img := Image.create_empty(world.width, world.height, false, Image.FORMAT_RGBA8)
	for y in world.height:
		for x in world.width:
			img.set_pixel(x, y, biomes.colors[biome_arr[y * world.width + x]])
	_far_sprite = Sprite2D.new()
	_far_sprite.name = "FarView"
	_far_sprite.texture = ImageTexture.create_from_image(img)
	_far_sprite.centered = false
	_far_sprite.scale = Vector2(tile_size, tile_size)
	_far_sprite.visible = false
	add_child(_far_sprite)


## Switches between near and far detail depending on the camera zoom.
func update_lod(zoom: float) -> void:
	if _tilemap == null:
		return
	var far := zoom < _far_threshold
	_tilemap.visible = not far
	_far_sprite.visible = far


func is_far() -> bool:
	return _far_sprite != null and _far_sprite.visible

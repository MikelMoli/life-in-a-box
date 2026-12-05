class_name WindOverlay
extends Node2D
## Draws wind arrows over the visible part of the map in real time.

var active := false
var _world: WorldData
var _wind: Wind
var _clock: SimClock
var _tile_size: int
var _spacing: int


func setup(world: WorldData, wind: Wind, clock: SimClock, tile_size: int) -> void:
	_world = world
	_wind = wind
	_clock = clock
	_tile_size = tile_size
	_spacing = maxi(Config.get_int("rendering.wind_arrow_spacing_tiles", 6), 1)


func _process(_delta: float) -> void:
	if active:
		queue_redraw()


func set_active(value: bool) -> void:
	active = value
	queue_redraw()


func _draw() -> void:
	if not active or _world == null:
		return
	# Visible area in world pixels.
	var inv := get_viewport().get_canvas_transform().affine_inverse()
	var view := inv * get_viewport_rect()
	var ts := float(_tile_size)
	var zoom := get_viewport().get_canvas_transform().get_scale().x
	# Fewer arrows when zoomed out so the screen stays readable.
	var spacing := _spacing * maxi(1, int(round(0.5 / maxf(zoom, 0.01))))
	var x0 := maxi(int(view.position.x / ts) / spacing * spacing, 0)
	var y0 := maxi(int(view.position.y / ts) / spacing * spacing, 0)
	var x1 := mini(int(view.end.x / ts) + 1, _world.width)
	var y1 := mini(int(view.end.y / ts) + 1, _world.height)
	var t := _clock.elapsed_seconds()
	var line_w := maxf(1.0 / zoom, 1.0)
	for ty in range(y0, y1, spacing):
		for tx in range(x0, x1, spacing):
			var pos := Vector2(tx + 0.5, ty + 0.5)
			var w := _wind.sample(pos, t)
			var length := clampf(w.length(), 0.0, 2.5) * spacing * ts * 0.35
			if length < 0.5:
				continue
			var from := pos * ts
			var dir := w.normalized()
			var to := from + dir * length
			var col := Color(1, 1, 1, 0.8)
			draw_line(from, to, col, line_w)
			var head := length * 0.3
			draw_line(to, to - dir.rotated(0.5) * head, col, line_w)
			draw_line(to, to - dir.rotated(-0.5) * head, col, line_w)

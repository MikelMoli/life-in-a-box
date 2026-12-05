class_name CameraController
extends Camera2D
## Free camera: pan with WASD / arrow keys or by dragging with the middle or
## right mouse button, zoom with the mouse wheel (towards the cursor).
## Can follow a target (e.g. a selected creature) via [member follow_target].

signal zoom_changed(zoom: float)

## Pan speed in screen pixels per second.
@export var pan_speed := 900.0
@export var zoom_step := 1.15

var min_zoom := 0.08
var max_zoom := 6.0
var world_size_px := Vector2(4096, 4096)

## Callable returning a Vector2 world position to follow, or an invalid
## Callable to stop following.
var follow_target: Callable = Callable()

var _dragging := false


func _ready() -> void:
	min_zoom = Config.get_float("rendering.min_zoom", 0.08)
	max_zoom = Config.get_float("rendering.max_zoom", 6.0)


func configure(size_px: Vector2) -> void:
	world_size_px = size_px
	position = size_px * 0.5
	# Start zoomed out enough to see most of the map.
	var vp := get_viewport_rect().size
	var fit := minf(vp.x / size_px.x, vp.y / size_px.y)
	_set_zoom(clampf(fit * 1.6, min_zoom, max_zoom))


func _process(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1
	if dir != Vector2.ZERO:
		follow_target = Callable()
		position += dir.normalized() * pan_speed * delta / zoom.x
	elif follow_target.is_valid():
		position = follow_target.call()
	_clamp_position()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(zoom.x * zoom_step, mb.position)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(zoom.x / zoom_step, mb.position)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = mb.pressed
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		follow_target = Callable()
		position -= mm.relative / zoom.x
		_clamp_position()


func _zoom_at(new_zoom: float, screen_pos: Vector2) -> void:
	new_zoom = clampf(new_zoom, min_zoom, max_zoom)
	# Keep the point under the cursor fixed while zooming.
	var vp_center := get_viewport_rect().size * 0.5
	var before := position + (screen_pos - vp_center) / zoom.x
	_set_zoom(new_zoom)
	var after := position + (screen_pos - vp_center) / new_zoom
	if not follow_target.is_valid():
		position += before - after
	_clamp_position()


func _set_zoom(z: float) -> void:
	zoom = Vector2(z, z)
	zoom_changed.emit(z)


func _clamp_position() -> void:
	position = position.clamp(Vector2.ZERO, world_size_px)

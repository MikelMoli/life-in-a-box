class_name Hud
extends CanvasLayer
## On-screen interface: time controls, overlay selector, info about the
## tile under the cursor, and performance stats. Built in code so the
## whole UI is easy to read and tweak from one file.

signal pause_toggled
signal step_requested
signal speed_selected(speed: float)
signal max_speed_toggled(enabled: bool)
signal overlay_selected(mode: int)
signal new_world_requested

var _time_label: Label
var _speed_label: Label
var _perf_label: Label
var _tile_label: Label
var _pause_button: Button
var _max_button: Button
var _overlay_option: OptionButton
var _loading_label: Label
var _stats_label: Label


func _ready() -> void:
	layer = 10

	# --- Top bar ---
	var top := PanelContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	add_child(top)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	top.add_child(bar)

	_pause_button = _button(bar, "Pause", "Space", func(): pause_toggled.emit())
	_button(bar, "Step", "Period (.)", func(): step_requested.emit())
	var speeds: Array = Config.get_array("time.speeds")
	for k in speeds.size():
		var s := float(speeds[k])
		_button(bar, "x%s" % _fmt_speed(s), "Key %d" % (k + 1), func(): speed_selected.emit(s))
	_max_button = _button(bar, "Max", "M: run as fast as possible", func(): max_speed_toggled.emit(_max_button.button_pressed))
	_max_button.toggle_mode = true

	bar.add_child(VSeparator.new())
	_time_label = _label(bar, "Day 1  00:00")
	_speed_label = _label(bar, "x1")

	bar.add_child(VSeparator.new())
	_label(bar, "Layer:")
	_overlay_option = OptionButton.new()
	for k in OverlayRenderer.MODE_NAMES.size():
		_overlay_option.add_item(OverlayRenderer.MODE_NAMES[k], k)
	_overlay_option.tooltip_text = "Data layer (L to cycle)"
	_overlay_option.focus_mode = Control.FOCUS_NONE
	_overlay_option.item_selected.connect(func(idx: int): overlay_selected.emit(idx))
	bar.add_child(_overlay_option)

	bar.add_child(VSeparator.new())
	_button(bar, "New world", "Generate a new world with a random seed (N)", func(): new_world_requested.emit())

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	_perf_label = _label(bar, "")

	# --- Bottom-left: tile info ---
	var info := PanelContainer.new()
	info.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	info.grow_vertical = Control.GROW_DIRECTION_BEGIN
	info.position.y -= 8
	add_child(info)
	_tile_label = Label.new()
	_tile_label.custom_minimum_size = Vector2(260, 0)
	info.add_child(_tile_label)

	# --- Bottom-right: population stats ---
	var stats := PanelContainer.new()
	stats.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	stats.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	stats.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(stats)
	_stats_label = Label.new()
	stats.add_child(_stats_label)

	# --- Centre: loading message ---
	_loading_label = Label.new()
	_loading_label.text = "Generating world..."
	_loading_label.add_theme_font_size_override("font_size", 32)
	_loading_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_loading_label.visible = false
	add_child(_loading_label)


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_SPACE:
			pause_toggled.emit()
		KEY_PERIOD:
			step_requested.emit()
		KEY_M:
			_max_button.button_pressed = not _max_button.button_pressed
			max_speed_toggled.emit(_max_button.button_pressed)
		KEY_L:
			var next := (_overlay_option.selected + 1) % _overlay_option.item_count
			_overlay_option.select(next)
			overlay_selected.emit(next)
		KEY_N:
			new_world_requested.emit()
		_:
			var speeds: Array = Config.get_array("time.speeds")
			var k := key.keycode - KEY_1
			if k >= 0 and k < speeds.size():
				speed_selected.emit(float(speeds[k]))


func show_loading(value: bool) -> void:
	_loading_label.visible = value


func update_status(clock: SimClock, ticks_this_frame: int) -> void:
	_time_label.text = clock.format_time()
	_pause_button.text = "Play" if clock.paused else "Pause"
	if clock.paused:
		_speed_label.text = "Paused"
	elif clock.max_speed:
		_speed_label.text = "MAX (%d ticks/frame)" % ticks_this_frame
	else:
		_speed_label.text = "x%s" % _fmt_speed(clock.speed)
	_perf_label.text = "%d FPS" % Engine.get_frames_per_second()


func set_stats(text: String) -> void:
	_stats_label.text = text


func set_tile_info(text: String) -> void:
	_tile_label.text = text


func _button(parent: Control, text: String, tooltip: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(on_press)
	parent.add_child(b)
	return b


func _label(parent: Control, text: String) -> Label:
	var l := Label.new()
	l.text = text
	parent.add_child(l)
	return l


func _fmt_speed(s: float) -> String:
	return str(int(s)) if is_equal_approx(s, round(s)) else str(s)

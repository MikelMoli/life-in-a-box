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
var _creature_label: Label
var _tile_panel: PanelContainer
var _creature_panel: PanelContainer
var _stats_panel: PanelContainer
var _panel_buttons: Array[Button] = []

## Space kept free at the bottom for the panel toggle buttons.
const TOGGLE_BAR_HEIGHT := 40.0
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
		_button(bar, "x%s" % _fmt_speed(s), "Key %d" % (k + 1), func(): _select_speed(s))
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

	# --- Bottom-left: info about the tile, and the animal or plant, under the cursor ---
	var left := HBoxContainer.new()
	left.alignment = BoxContainer.ALIGNMENT_BEGIN
	left.add_theme_constant_override("separation", 4)
	left.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	left.grow_vertical = Control.GROW_DIRECTION_BEGIN
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.offset_bottom = -TOGGLE_BAR_HEIGHT
	add_child(left)
	_tile_panel = PanelContainer.new()
	_tile_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	left.add_child(_tile_panel)
	_tile_label = Label.new()
	_tile_label.custom_minimum_size = Vector2(220, 0)
	_tile_panel.add_child(_tile_label)
	_creature_panel = PanelContainer.new()
	_creature_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	left.add_child(_creature_panel)
	_creature_label = Label.new()
	_creature_label.custom_minimum_size = Vector2(240, 0)
	_creature_panel.add_child(_creature_label)

	# --- Bottom-right: population stats ---
	_stats_panel = PanelContainer.new()
	_stats_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_stats_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_stats_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_stats_panel.offset_bottom = -TOGGLE_BAR_HEIGHT
	add_child(_stats_panel)
	_stats_label = Label.new()
	_stats_panel.add_child(_stats_label)

	# --- Bottom-centre: buttons to show/hide each panel ---
	var toggle_bar := PanelContainer.new()
	toggle_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	toggle_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toggle_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(toggle_bar)
	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 4)
	toggle_bar.add_child(toggles)
	_panel_toggle(toggles, "Terrain", "Show/hide the tile info (T)", _tile_panel, "ui.show_terrain_panel")
	_panel_toggle(toggles, "Creature", "Show/hide the animal/plant info (C)", _creature_panel, "ui.show_creature_panel")
	_panel_toggle(toggles, "Stats", "Show/hide the population stats (P)", _stats_panel, "ui.show_stats_panel")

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
		KEY_T:
			_panel_buttons[0].button_pressed = not _panel_buttons[0].button_pressed
		KEY_C:
			_panel_buttons[1].button_pressed = not _panel_buttons[1].button_pressed
		KEY_P:
			_panel_buttons[2].button_pressed = not _panel_buttons[2].button_pressed
		_:
			var speeds: Array = Config.get_array("time.speeds")
			var k := key.keycode - KEY_1
			if k >= 0 and k < speeds.size():
				_select_speed(float(speeds[k]))


## A fixed speed also turns max speed off.
func _select_speed(s: float) -> void:
	_max_button.set_pressed_no_signal(false)
	speed_selected.emit(s)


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
	# An empty panel is hidden, but keeps its on/off state.
	_tile_panel.self_modulate.a = 1.0 if text != "" else 0.0


func set_creature_info(text: String) -> void:
	_creature_label.text = text
	_creature_panel.self_modulate.a = 1.0 if text != "" else 0.0


## A toggle button that shows or hides [param panel] (initial state from config).
func _panel_toggle(parent: Control, text: String, tooltip: String, panel: Control, key: String) -> void:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = true
	b.toggled.connect(func(on: bool): panel.visible = on)
	b.button_pressed = Config.get_bool(key, true)
	panel.visible = b.button_pressed
	parent.add_child(b)
	_panel_buttons.append(b)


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

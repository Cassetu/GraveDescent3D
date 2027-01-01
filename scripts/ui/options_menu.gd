class_name OptionsMenu
extends CanvasLayer

const TEXT := Color(0.784, 0.722, 0.604)
const DIM := Color(0.478, 0.38, 0.271)

static func open(from: Node) -> void:
	from.add_child(OptionsMenu.new())

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS

	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.94)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 28)
	center.add_child(column)

	var title := _label("OPTIONS", 96)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	_slider(column, "Sensitivity", 0.2, 3.0, 0.05, Settings.sensitivity,
		func(v: float): Settings.sensitivity = v,
		func(v: float): return "%.2f" % v)
	_slider(column, "Volume", 0.0, 1.0, 0.05, Settings.volume,
		func(v: float):
			Settings.volume = v
			Settings.apply_volume(),
		func(v: float): return "%d%%" % roundi(v * 100.0))
	_slider(column, "Field of View", 60.0, 110.0, 1.0, Settings.fov,
		func(v: float): Settings.fov = v,
		func(v: float): return "%d" % roundi(v))

	var row := HBoxContainer.new()
	column.add_child(row)
	var name_label := _label("Fullscreen", 40)
	name_label.custom_minimum_size.x = 360
	row.add_child(name_label)
	var toggle := CheckButton.new()
	toggle.button_pressed = Settings.fullscreen
	toggle.toggled.connect(func(on: bool):
		Settings.fullscreen = on
		Settings.apply_window())
	row.add_child(toggle)

	var back := Button.new()
	back.text = "Back"
	back.flat = true
	back.add_theme_font_size_override("font_size", 48)
	back.add_theme_color_override("font_color", DIM)
	back.add_theme_color_override("font_hover_color", TEXT)
	back.pressed.connect(_close)
	column.add_child(back)

func _label(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", TEXT)
	return label

func _slider(column: VBoxContainer, text: String, low: float, high: float, step: float, value: float, store: Callable, format: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	column.add_child(row)

	var name_label := _label(text, 40)
	name_label.custom_minimum_size.x = 336
	row.add_child(name_label)

	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(480, 40)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)

	var readout := _label(format.call(value), 40)
	readout.custom_minimum_size.x = 140
	readout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(readout)

	slider.value_changed.connect(func(v: float):
		store.call(v)
		readout.text = format.call(v))

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()

func _close() -> void:
	Settings.save_file()
	get_tree().call_group("player", "apply_settings")
	queue_free()

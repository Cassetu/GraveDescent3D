extends CanvasLayer

const BONE := Color(0.87, 0.82, 0.73)
const DIM := Color(0.55, 0.49, 0.41)
const OFF := Color(0.27, 0.24, 0.21)
const EMBER := Color(0.95, 0.52, 0.18)
const TITLE_FONT := preload("res://assets/font/CinzelDecorative-Bold.ttf")
const BODY_FONT := preload("res://assets/font/CinzelDecorative-Regular.ttf")
const CAMERA_HOME := Vector3(-0.9, 2.2, 4.6)
const CAMERA_TARGET := Vector3(-1.5, 2.7, -9.0)

var _camera: Camera3D
var _time := 0.0
var _confirm: Control = null
var _first: Button = null

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_build_world()
	_build_shade()
	_build_title()
	_build_buttons()
	_fade_in()

func _build_world() -> void:
	var level: Node3D = load("res://scenes/levels/boss_2.tscn").instantiate()
	add_child(level)
	level.set_process(false)
	level.set_physics_process(false)

	var boss: Node3D = level.get_node("BossSkeleton")
	boss.set_physics_process(false)
	boss.visible = true
	boss.position = Vector3(1.4, 0.0, -7.5)
	boss.rotation.y = PI - 0.25
	var players := boss.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		var anim: AnimationPlayer = players[0]
		var clip := "TillagemonBoss01_Abnormal_Stun"
		var play := func():
			anim.stop()
			anim.play(clip, -1.0, 0.45)
		anim.animation_finished.connect(func(_name): play.call())
		play.call()

	_light(level, Vector3(2.6, 3.8, -10.5), Color(1.0, 0.25, 0.12), 8.0, 10.0)
	_light(level, Vector3(-1.5, 3.0, -4.0), Color(1.0, 0.65, 0.35), 2.6, 9.0)
	_light(level, Vector3(3.2, 1.2, -5.2), Color(1.0, 0.55, 0.25), 2.2, 5.0)
	_embers(level)

	_camera = Camera3D.new()
	_camera.fov = 62.0
	add_child(_camera)
	_camera.look_at_from_position(CAMERA_HOME, CAMERA_TARGET)
	_camera.make_current()

func _light(parent: Node3D, pos: Vector3, colour: Color, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = colour
	light.light_energy = energy
	light.omni_range = reach
	parent.add_child(light)

func _embers(parent: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	var quad := QuadMesh.new()
	quad.size = Vector2(0.025, 0.025)
	quad.material = mat
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.7, 0.25))
	ramp.set_color(1, Color(0.5, 0.08, 0.02))

	var embers := CPUParticles3D.new()
	embers.mesh = quad
	embers.amount = 110
	embers.lifetime = 7.0
	embers.preprocess = 7.0
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	embers.emission_box_extents = Vector3(4.0, 0.3, 6.0)
	embers.direction = Vector3.UP
	embers.spread = 35.0
	embers.gravity = Vector3(0.05, 0.08, 0.0)
	embers.initial_velocity_min = 0.15
	embers.initial_velocity_max = 0.6
	embers.scale_amount_min = 0.4
	embers.scale_amount_max = 1.4
	embers.color_ramp = ramp
	embers.position = Vector3(0, 0.4, -4.0)
	parent.add_child(embers)

func _gradient(colours: Array, offsets: Array, radial: bool) -> TextureRect:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array(offsets)
	gradient.colors = PackedColorArray(colours)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 512
	texture.height = 512
	if radial:
		texture.fill = GradientTexture2D.FILL_RADIAL
		texture.fill_from = Vector2(0.5, 0.5)
		texture.fill_to = Vector2(1.05, 1.05)
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(rect)
	return rect

func _build_shade() -> void:
	_gradient([Color(0, 0, 0, 0.94), Color(0, 0, 0, 0.6), Color(0, 0, 0, 0.0)], [0.0, 0.3, 0.6], false)
	_gradient([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.75)], [0.0, 0.45, 1.0], true)

func _label(text: String, font: Font, size: int, colour: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", colour)
	return label

func _build_title() -> void:
	var title := _label("DUNMERE", TITLE_FONT, 128, BONE)
	title.position = Vector2(132, 90)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	title.add_theme_constant_override("shadow_offset_y", 8)
	add_child(title)

	var line := ColorRect.new()
	line.color = EMBER
	line.position = Vector2(142, 258)
	line.size = Vector2(0, 2)
	add_child(line)
	create_tween().tween_property(line, "size:x", 150.0, 1.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.4)

	var spaced := FontVariation.new()
	spaced.base_font = BODY_FONT
	spaced.spacing_glyph = 12
	var subtitle := _label("GRAVE DESCENT", spaced, 34, DIM)
	subtitle.position = Vector2(140, 274)
	add_child(subtitle)

func _build_buttons() -> void:
	var column := VBoxContainer.new()
	column.anchor_top = 1.0
	column.anchor_bottom = 1.0
	column.offset_left = 140
	column.offset_top = -470
	column.offset_right = 700
	column.offset_bottom = -110
	column.grow_vertical = Control.GROW_DIRECTION_BEGIN
	column.add_theme_constant_override("separation", 10)
	add_child(column)

	var has_save := FileAccess.file_exists("user://save.json")
	var cont := _entry(column, "Continue", _on_continue)
	var new_run := _entry(column, "New Run", _on_new_run)
	_entry(column, "Options", func(): OptionsMenu.open(self))
	_entry(column, "Quit", func(): get_tree().quit())
	cont.disabled = not has_save
	if not has_save:
		cont.focus_mode = Control.FOCUS_NONE
	_first = cont if has_save else new_run
	_first.grab_focus.call_deferred()

func _entry(column: VBoxContainer, text: String, action: Callable) -> Button:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(560, 74)
	column.add_child(holder)

	var mark := ColorRect.new()
	mark.color = EMBER
	mark.position = Vector2(0, 38)
	mark.size = Vector2(0, 3)
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(mark)

	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.size = Vector2(500, 74)
	button.add_theme_font_override("font", BODY_FONT)
	button.add_theme_font_size_override("font_size", 48)
	for style in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
		button.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", DIM)
	button.add_theme_color_override("font_focus_color", BONE)
	button.add_theme_color_override("font_hover_color", BONE)
	button.add_theme_color_override("font_pressed_color", EMBER)
	button.add_theme_color_override("font_hover_pressed_color", EMBER)
	button.add_theme_color_override("font_disabled_color", OFF)
	holder.add_child(button)

	var slide := func(on: bool):
		if button.disabled:
			return
		var tween := button.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(button, "position:x", 64.0 if on else 0.0, 0.22)
		tween.tween_property(mark, "size:x", 42.0 if on else 0.0, 0.22)
	button.mouse_entered.connect(func():
		if not button.disabled:
			button.grab_focus())
	button.focus_entered.connect(slide.bind(true))
	button.focus_exited.connect(slide.bind(false))
	button.pressed.connect(action)
	return button

func _fade_in() -> void:
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(black)
	var tween := create_tween()
	tween.tween_property(black, "color:a", 0.0, 1.4).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(black.queue_free)

func _process(delta: float) -> void:
	_time += delta
	var view := get_viewport().get_visible_rect().size
	var mouse := (get_viewport().get_mouse_position() / view - Vector2(0.5, 0.5)).clampf(-0.5, 0.5)
	var drift := Vector3(sin(_time * 0.17) * 0.25 + mouse.x * 0.4, sin(_time * 0.29) * 0.08 - mouse.y * 0.2, sin(_time * 0.11) * 0.35)
	var goal := CAMERA_HOME + drift
	_camera.look_at_from_position(_camera.position.lerp(goal, min(delta * 2.0, 1.0)), CAMERA_TARGET)

func _input(event: InputEvent) -> void:
	if _confirm and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_confirm()

func _on_continue() -> void:
	if GameManager.in_dungeon_run:
		get_tree().change_scene_to_file("res://scenes/levels/dungeon_runner.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/base.tscn")

func _on_new_run() -> void:
	if FileAccess.file_exists("user://save.json"):
		_open_confirm()
	else:
		_start_new_run()

func _open_confirm() -> void:
	_confirm = ColorRect.new()
	_confirm.color = Color(0, 0, 0, 0.9)
	_confirm.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_confirm)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm.add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 40)
	center.add_child(column)
	column.add_child(_label("Starting a new run will overwrite your current save. Continue?", BODY_FONT, 36, BONE))

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 96)
	column.add_child(row)
	var no: Button
	for choice in [["Yes", _start_new_run], ["No", _close_confirm]]:
		var button := Button.new()
		button.text = choice[0]
		button.flat = true
		button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		button.add_theme_font_override("font", BODY_FONT)
		button.add_theme_font_size_override("font_size", 48)
		button.add_theme_color_override("font_color", DIM)
		button.add_theme_color_override("font_hover_color", BONE)
		button.add_theme_color_override("font_focus_color", EMBER)
		button.pressed.connect(choice[1])
		row.add_child(button)
		no = button
	no.grab_focus.call_deferred()

func _close_confirm() -> void:
	_confirm.queue_free()
	_confirm = null
	_first.grab_focus()

func _start_new_run() -> void:
	GameManager.reset_save()
	GameManager.save()
	get_tree().change_scene_to_file("res://scenes/base.tscn")

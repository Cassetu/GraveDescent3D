extends Control

const MENU := "res://scenes/ui/main_menu.tscn"
const FIRST_PAUSE := 0.5
const STROKE_TIME := 0.5
const STROKE_GAP := 0.1
const TEXT_TIME := 0.9
const HOLD := 1.3
const FADE_OUT := 1.0

var _leaving := false

func _ready() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	$Cover/Title.modulate.a = 0.0
	await get_tree().create_timer(FIRST_PAUSE).timeout
	for i in $Cover/Star.strokes.size():
		await $Cover/Star.draw_stroke(i, STROKE_TIME * randf_range(0.9, 1.15))
		await get_tree().create_timer(STROKE_GAP).timeout
	var title := create_tween().set_parallel(true)
	title.tween_property($Cover/Title, "modulate:a", 1.0, TEXT_TIME)
	title.tween_property($Cover/Title, "offset_top", 150.0, TEXT_TIME).from(166.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await title.finished
	await get_tree().create_timer(HOLD).timeout
	_leave(FADE_OUT)

func _input(event: InputEvent) -> void:
	if (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) and event.pressed:
		_leave(0.25)

func _leave(seconds: float) -> void:
	if _leaving:
		return
	_leaving = true
	var out := create_tween()
	out.tween_property($Cover, "modulate:a", 0.0, seconds).set_trans(Tween.TRANS_SINE)
	await out.finished
	get_tree().change_scene_to_file(MENU)

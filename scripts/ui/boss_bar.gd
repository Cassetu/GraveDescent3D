class_name BossBar
extends CanvasLayer

var boss: Enemy = null
var title: String = ""

var _root: VBoxContainer
var _red: ProgressBar
var _white: ProgressBar
var _delay: float = 0.0
var _last_hp: int = 0

static func attach(target: Enemy, boss_name: String) -> BossBar:
	var bar := BossBar.new()
	bar.boss = target
	bar.title = boss_name
	target.add_child(bar)
	return bar

func _ready() -> void:
	layer = 5
	_root = VBoxContainer.new()
	_root.anchor_left = 0.25
	_root.anchor_right = 0.75
	_root.offset_top = 40.0
	add_child(_root)

	var label := Label.new()
	label.text = title
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 34)
	label.add_theme_color_override("font_color", Color("#ede0c8"))
	_root.add_child(label)

	var holder := Control.new()
	holder.custom_minimum_size = Vector2(0, 16)
	_root.add_child(holder)

	_white = _make_bar(holder, Color("#d8d0c0"), Color(0, 0, 0, 0.7))
	_red = _make_bar(holder, Color("#8e1b1b"), Color(0, 0, 0, 0))
	_last_hp = boss.hp

func _make_bar(holder: Control, fill: Color, back: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = boss.max_hp
	bar.value = boss.hp
	bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	var fill_box := StyleBoxFlat.new()
	fill_box.bg_color = fill
	var back_box := StyleBoxFlat.new()
	back_box.bg_color = back
	bar.add_theme_stylebox_override("fill", fill_box)
	bar.add_theme_stylebox_override("background", back_box)
	holder.add_child(bar)
	return bar

func _process(delta: float) -> void:
	if not is_instance_valid(boss):
		queue_free()
		return
	if boss.hp != _last_hp:
		_last_hp = boss.hp
		_delay = 0.6
	_red.value = boss.hp
	if _delay > 0.0:
		_delay -= delta
	else:
		_white.value = move_toward(_white.value, _red.value, boss.max_hp * 0.4 * delta)
	if boss.hp <= 0:
		set_process(false)
		var tween := create_tween()
		tween.tween_interval(1.5)
		tween.tween_property(_root, "modulate:a", 0.0, 1.0)
		tween.tween_callback(queue_free)

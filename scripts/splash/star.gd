extends Control

const GOLD := Color(0.93, 0.75, 0.26)
const RADIUS := 150.0
const POINTS := 14
const WIDTH := 7.0
const ORDER := [0, 2, 4, 1, 3, 0]

var strokes: Array[PackedVector2Array] = []
var progress: Array[float] = []
var alpha: Array[float] = []


func _ready() -> void:
	for i in ORDER.size() - 1:
		strokes.append(_stroke(_corner(ORDER[i]), _corner(ORDER[i + 1])))
		progress.append(0.0)
		alpha.append(0.0)


func _corner(index: int) -> Vector2:
	var angle := -PI / 2.0 + TAU * index / 5.0
	return Vector2(cos(angle), sin(angle)) * RADIUS + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0))


func _stroke(from: Vector2, to: Vector2) -> PackedVector2Array:
	var line := PackedVector2Array()
	var side := (to - from).orthogonal().normalized()
	var bow := randf_range(-5.0, 5.0)
	var shake := randf_range(0.0, TAU)
	for i in POINTS + 1:
		var u := float(i) / POINTS
		var drift := sin(u * PI) * bow + sin(u * 9.0 + shake) * 1.2
		line.append(from.lerp(to, u) + side * drift)
	return line


func draw_stroke(index: int, seconds: float) -> void:
	var tween := create_tween().set_parallel(true)
	tween.tween_method(_set_progress.bind(index), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(_set_alpha.bind(index), 0.0, 1.0, seconds * 0.8)
	await tween.finished


func _set_progress(value: float, index: int) -> void:
	progress[index] = value
	queue_redraw()


func _set_alpha(value: float, index: int) -> void:
	alpha[index] = value
	queue_redraw()


func _draw() -> void:
	var center := size / 2.0 + Vector2(0.0, -40.0)
	for i in strokes.size():
		if progress[i] <= 0.0:
			continue
		var line := strokes[i]
		var reach := progress[i] * POINTS
		var whole := int(reach)
		var part := PackedVector2Array()
		for j in whole + 1:
			part.append(line[j] + center)
		if whole < POINTS:
			part.append(line[whole].lerp(line[whole + 1], reach - whole) + center)
		var tint := Color(GOLD, alpha[i])
		draw_polyline(part, tint, WIDTH, true)
		draw_circle(part[0], WIDTH / 2.0, tint)
		draw_circle(part[part.size() - 1], WIDTH / 2.0, tint)

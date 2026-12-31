class_name Sfx

const DIR := "res://assets/audio/sfx/%s.mp3"

static func play(source: Node3D, file: String, volume_db: float = 0.0, pitch_range: float = 0.0) -> AudioStreamPlayer3D:
	var path := DIR % file
	if not ResourceLoader.exists(path):
		return null
	var player := AudioStreamPlayer3D.new()
	player.stream = load(path)
	player.volume_db = volume_db
	player.pitch_scale = 1.0 + randf_range(-pitch_range, pitch_range)
	source.add_child(player)
	player.finished.connect(player.queue_free)
	player.play()
	return player

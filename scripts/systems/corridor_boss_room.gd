class_name CorridorBossRoom
extends DungeonRoom

signal boss_defeated

@export var boss_name: String = "SKELETON"
@export var chunk_count: int = 30
@export var chunk_material: Material
@export var wall_size: Vector3 = Vector3(8.0, 5.0, 0.6)
@export var burst_force: float = 9.0

@onready var trigger: Area3D = $Trigger
@onready var break_wall: Node3D = $BreakWall
@onready var boss: BossSkeleton = $BossSkeleton
@onready var exit_gate: Node3D = $ExitGate

var _started: bool = false

func _ready() -> void:
	super._ready()
	_set_exits(false)
	boss.visible = false
	trigger.body_entered.connect(_on_trigger)
	boss_defeated.connect(_on_boss_defeated)

func _on_trigger(body: Node3D) -> void:
	if _started or not body is Player:
		return
	_started = true
	_smash_wall()
	boss.visible = true
	boss.start()
	BossBar.attach(boss, boss_name)

func _smash_wall() -> void:
	var origin := break_wall.global_transform
	var forward := -boss.global_basis.z.normalized()
	break_wall.queue_free()
	(trigger.get_tree().get_first_node_in_group("player") as Player).apply_shake(0.12, 2.0)

	for i in chunk_count:
		var size := Vector3(randf_range(0.3, 0.9), randf_range(0.25, 0.7), randf_range(0.2, 0.6))
		var chunk := RigidBody3D.new()
		chunk.collision_layer = 0
		chunk.collision_mask = 1

		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = size
		box.material = chunk_material
		mesh.mesh = box
		chunk.add_child(mesh)

		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		shape.shape = box_shape
		chunk.add_child(shape)

		add_child(chunk)
		var offset := Vector3(randf_range(-0.5, 0.5) * wall_size.x, randf_range(-0.5, 0.5) * wall_size.y, 0.0)
		chunk.global_position = origin * offset
		chunk.linear_velocity = forward * randf_range(0.4, 1.0) * burst_force + Vector3(0.0, randf_range(0.0, 3.0), 0.0)
		chunk.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
		get_tree().create_timer(8.0).timeout.connect(chunk.queue_free)

func _on_boss_defeated() -> void:
	await get_tree().create_timer(2.5).timeout
	var tween := create_tween()
	tween.tween_property(exit_gate, "position:y", exit_gate.position.y + 4.0, 1.2)\
		.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	await tween.finished
	_set_exits(true)

func _set_exits(on: bool) -> void:
	for exit in find_children("*", "Area3D"):
		if exit.is_in_group("room_exit"):
			exit.monitoring = on

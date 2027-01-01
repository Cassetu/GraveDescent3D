class_name Monstrocity
extends Enemy

const ATTACK_REACH := 3.5
const POISE := 110
const STAGGER_TIME := 0.7
const STEP_INTERVAL := 0.5

var anim_controller: MonstrocityAnim = null
var soul_drop = 25
var shard_drop = 100

var _ability_timer: float = 1.0
var _poise: int = POISE
var _step_timer: float = 0.0
var _last_anim_pos: float = 0.0

@onready var flesh_sfx: AudioStreamPlayer3D = $FleshSFX
@onready var roar_sfx: AudioStreamPlayer3D = $RoarSFX
@onready var walk_sfx: AudioStreamPlayer3D = $WalkSFX
@onready var claw_sfx: AudioStreamPlayer3D = $ClawSFX
@onready var blood_particles: GPUParticles3D = $BloodParticles

func _ready() -> void:
	max_hp = 600
	move_speed = 5.0
	attack_damage = 15
	counts_for_flanking = false
	super._ready()
	await get_tree().process_frame
	_player = get_tree().get_first_node_in_group("player") as Player
	anim_controller = _find_anim_controller(self)
	if anim_controller:
		anim_controller.idle()

func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return

	_process_hit_timings()

	if not is_on_floor():
		velocity.y -= gravity * delta

	match state:
		State.IDLE:
			velocity.x = 0.0
			velocity.z = 0.0
			if _can_see_player() or (_player and global_position.distance_to(_player.global_position) < 8.0):
				_aggro()
			_handle_locomotion_animations()

		State.CHASE:
			_tick_hunt(delta)

		State.ATTACK:
			velocity.x = move_toward(velocity.x, 0.0, delta * 10.0)
			velocity.z = move_toward(velocity.z, 0.0, delta * 10.0)

		State.STAGGERED:
			velocity.x = move_toward(velocity.x, 0.0, delta * 20.0)
			velocity.z = move_toward(velocity.z, 0.0, delta * 20.0)
			_stagger_timer -= delta
			if _stagger_timer <= 0.0:
				state = State.CHASE

	move_and_slide()

func _aggro() -> void:
	if state == State.CHASE:
		return
	state = State.CHASE
	roar_sfx.pitch_scale = randf_range(0.65, 0.75)
	roar_sfx.play()

func _tick_hunt(delta: float) -> void:
	if not _player:
		return
	_ability_timer -= delta

	var to_player := _player.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()

	if _ability_timer <= 0.0 and dist <= ATTACK_REACH:
		_face(to_player, 1.0)
		_choose_attack()
		return

	var go := Vector3.ZERO
	if dist > 2.2:
		nav_agent.target_position = _player.global_position
		var step := nav_agent.get_next_path_position() - global_position
		step.y = 0.0
		go = step.normalized() if step.length() > 0.1 else to_player.normalized()

	velocity.x = go.x * move_speed
	velocity.z = go.z * move_speed
	_face(go if go != Vector3.ZERO else to_player, delta * 6.0)
	_handle_locomotion_animations()

	if go != Vector3.ZERO:
		_step_timer -= delta
		if _step_timer <= 0.0:
			_step_timer = STEP_INTERVAL
			walk_sfx.pitch_scale = randf_range(0.65, 0.8)
			walk_sfx.play()

func _face(dir: Vector3, weight: float) -> void:
	if dir.length() < 0.1:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), clamp(weight, 0.0, 1.0))

func _handle_locomotion_animations() -> void:
	if not anim_controller:
		return

	var horizontal_speed := Vector2(velocity.x, velocity.z).length()

	if horizontal_speed > 3.5:
		if anim_controller._current != "run_battle_1":
			anim_controller.run()
	elif horizontal_speed > 0.1:
		if anim_controller._current != "walk_normal_1":
			anim_controller.walk()
	else:
		if anim_controller._current != "idle_battle_1":
			anim_controller.idle()

func _process_hit_timings() -> void:
	if state != State.ATTACK or not anim_controller:
		return
	if not anim_controller.anim_player or not anim_controller.anim_player.is_playing():
		return

	var pos := anim_controller.anim_player.current_animation_position

	if anim_controller._current == "att_battle_1_01":
		if _crossed(pos, 6.5):
			_perform_hit_check(ATTACK_REACH, 0.5, 1.0)
		if _crossed(pos, 7.65):
			_perform_hit_check(ATTACK_REACH, 0.5, 0.5)
	elif anim_controller._current == "att_battle_6_01":
		if _crossed(pos, 29.0):
			_perform_hit_check(ATTACK_REACH, 0.5, 1.1)

	_last_anim_pos = pos

func _crossed(pos: float, mark: float) -> bool:
	return _last_anim_pos < mark and pos >= mark

func _choose_attack() -> void:
	if not anim_controller:
		return
	state = State.ATTACK
	_last_anim_pos = 0.0
	claw_sfx.pitch_scale = randf_range(1.5, 1.8)
	claw_sfx.play()
	if randf() < 0.5:
		anim_controller.claw(func(): _on_attack_complete())
	else:
		anim_controller.claw_2(func(): _on_attack_complete())

func _on_attack_complete() -> void:
	_ability_timer = randf_range(1.0, 2.2)
	state = State.CHASE

func _perform_hit_check(reach: float, arc_dot: float, dmg_mult: float) -> void:
	if not _player:
		return
	var to_p := _player.global_position - global_position
	to_p.y = 0.0
	if to_p.length() > reach:
		return
	var forward := -global_transform.basis.z.normalized()
	if forward.dot(to_p.normalized()) >= arc_dot:
		_player.take_damage(int(attack_damage * dmg_mult), to_p.normalized())

func take_hit(amount: int, _knockback_dir: Vector3 = Vector3.ZERO, _knockback_force: float = 0.0) -> void:
	if state == State.DEAD:
		return
	hp = max(hp - amount, 0)
	blood_particles.restart()
	flesh_sfx.pitch_scale = randf_range(0.8, 0.9)
	flesh_sfx.play()
	if hp == 0:
		_die()
		return
	if state == State.IDLE:
		_aggro()
	_poise -= amount
	if _poise <= 0:
		_poise = POISE
		_stagger_timer = STAGGER_TIME
		state = State.STAGGERED
		roar_sfx.pitch_scale = randf_range(0.8, 0.9)
		roar_sfx.play()
		if anim_controller:
			anim_controller.idle()

func _die() -> void:
	state = State.DEAD
	$CollisionShape3D.set_deferred("disabled", true)
	velocity = Vector3.ZERO
	roar_sfx.pitch_scale = 0.5
	roar_sfx.play()
	if anim_controller:
		anim_controller.death()

	GameManager.add_souls(soul_drop)
	GameManager.add_shards(shard_drop)

	await get_tree().create_timer(10.0).timeout
	queue_free()

func _find_anim_controller(node: Node) -> MonstrocityAnim:
	for child in node.get_children():
		if child is MonstrocityAnim:
			return child
		var found := _find_anim_controller(child)
		if found:
			return found
	return null

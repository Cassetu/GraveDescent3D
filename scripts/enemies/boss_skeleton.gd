class_name BossSkeleton
extends Enemy

enum Mode { WAITING, BURST, CHASE, ATTACK, TIRED, DEAD }

const PREFIX := "TillagemonBoss01_"
const RUN := "TillagemonBoss0_Battle_Run"

const STARTS := {
	"TillagemonBoss01_Abnormal_Stun": 0.0,
	"TillagemonBoss01_Attack_Base_01": 2.37,
	"TillagemonBoss01_Attack_Base_02": 4.07,
	"TillagemonBoss01_Attack_Base_03": 5.77,
	"TillagemonBoss01_Attack_Base_05": 11.77,
	"TillagemonBoss01_Damage_Die": 30.77,
	"TillagemonBoss0_Battle_Run": 34.13,
}

@export var soul_drop: int = 30
@export var shard_drop: int = 120
@export var chase_time: float = 6.0
@export var tired_time: float = 4.0
@export var hit_reach: float = 5.0
@export var lunge_speed: float = 6.0
@export var catch_up_speed: float = 6.5
@export var catch_up_distance: float = 10.0
@export var armored_damage_mult: float = 0.25
@export_range(0.0, 1.0) var hit_point: float = 0.5

var mode: Mode = Mode.WAITING
var _timer: float = 0.0
var _swings_left: int = 0
var _has_hit: bool = false
var _anim: AnimationPlayer = null
var _clip: String = ""
var _step_timer: float = 0.0
var _has_swung: bool = false
var _breath: AudioStreamPlayer3D = null

func _ready() -> void:
	max_hp = 900
	move_speed = 4.2
	attack_damage = 22
	counts_for_flanking = false
	can_patrol = false
	super._ready()
	var players := find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		push_error("BossSkeleton: no AnimationPlayer")
		return
	_anim = players[0]
	_play(PREFIX + "Abnormal_Stun")
	_anim.pause()

func start() -> void:
	mode = Mode.BURST
	_has_hit = true
	Sfx.play(self, "boss_roar", 4.0)
	_play(PREFIX + "Attack_Base_05")

func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta

	velocity.x = 0.0
	velocity.z = 0.0

	match mode:
		Mode.BURST:
			velocity.x = clamp(-global_position.x * 2.5, -5.0, 5.0)
			if _clip_done():
				_start_chase()
		Mode.CHASE:
			_tick_boss_chase(delta)
		Mode.ATTACK:
			_tick_boss_attack(delta)
		Mode.TIRED:
			_tick_tired(delta)

	move_and_slide()

func _start_chase() -> void:
	_stop_breath()
	mode = Mode.CHASE
	_timer = chase_time
	_play(RUN)

func _tick_boss_chase(delta: float) -> void:
	if not _player:
		return
	_timer -= delta
	var to_player := _flat_to_player()
	_face(to_player, delta)

	if _clip_done():
		_play(RUN)

	var dist := to_player.length()
	if dist <= hit_reach * 0.8 or (_timer <= 0.0 and dist <= catch_up_distance):
		_swings_left = randi_range(1, 3)
		_start_swing()
		return

	var dir := to_player.normalized()
	var speed := catch_up_speed if dist > catch_up_distance else move_speed
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed

	_step_timer -= delta
	if _step_timer <= 0.0:
		_step_timer = 0.4 if speed == catch_up_speed else 0.55
		Sfx.play(self, "boss_step", 0.0, 0.08)

func _start_swing() -> void:
	mode = Mode.ATTACK
	_has_hit = false
	_has_swung = false
	_swings_left -= 1
	_play(PREFIX + "Attack_Base_0%d" % randi_range(1, 3))

func _tick_boss_attack(delta: float) -> void:
	if not _player:
		return
	var to_player := _flat_to_player()
	var progress := _clip_progress()

	if progress < hit_point * 0.7:
		_face(to_player, delta)
		if to_player.length() > hit_reach * 0.7:
			var dir := to_player.normalized()
			velocity.x = dir.x * lunge_speed
			velocity.z = dir.z * lunge_speed

	if not _has_swung and progress >= hit_point - 0.12:
		_has_swung = true
		Sfx.play(self, "boss_swing", 0.0, 0.08)

	if not _has_hit and progress >= hit_point:
		_has_hit = true
		var forward := -global_basis.z
		forward.y = 0.0
		if to_player.length() <= hit_reach and forward.normalized().dot(to_player.normalized()) > 0.5:
			_player.take_damage(attack_damage, to_player.normalized(), 14.0)
		_player.apply_shake(0.05)

	if _clip_done():
		if _swings_left > 0:
			_start_swing()
		else:
			_start_tired()

func _start_tired() -> void:
	mode = Mode.TIRED
	_timer = tired_time
	_breath = Sfx.play(self, "boss_breath")
	_play(PREFIX + "Abnormal_Stun")

func _tick_tired(delta: float) -> void:
	_timer -= delta
	if _clip_done():
		_play(PREFIX + "Abnormal_Stun")
	if _timer <= 0.0:
		_start_chase()

func take_hit(damage: int, _knockback_dir: Vector3, _knockback_force: float = 6.0) -> void:
	if mode == Mode.DEAD or mode == Mode.WAITING or mode == Mode.BURST:
		return
	if mode != Mode.TIRED:
		damage = int(damage * armored_damage_mult)
	hp = max(hp - damage, 0)
	if hp == 0:
		_die()

func _die() -> void:
	mode = Mode.DEAD
	_stop_breath()
	Sfx.play(self, "boss_death", 4.0)
	state = State.DEAD
	velocity = Vector3.ZERO
	set_physics_process(false)
	$CollisionShape3D.set_deferred("disabled", true)
	_play(PREFIX + "Damage_Die")
	GameManager.add_souls(soul_drop)
	GameManager.add_shards(shard_drop)
	get_parent().emit_signal("boss_defeated")

func _stop_breath() -> void:
	if is_instance_valid(_breath):
		_breath.stop()
		_breath.queue_free()
	_breath = null

func _play(clip: String) -> void:
	if not _anim:
		return
	_clip = clip
	_anim.get_animation(clip).loop_mode = Animation.LOOP_NONE
	_anim.stop()
	_anim.play(clip)
	_anim.seek(STARTS[clip], true)

func _clip_done() -> bool:
	return not _anim or not _anim.is_playing()

func _clip_progress() -> float:
	if _clip_done():
		return 1.0
	var start_time: float = STARTS[_clip]
	var length := _anim.current_animation_length - start_time
	return (_anim.current_animation_position - start_time) / length

func _flat_to_player() -> Vector3:
	var to_player := _player.global_position - global_position
	to_player.y = 0.0
	return to_player

func _face(dir: Vector3, delta: float) -> void:
	if dir.length() < 0.1:
		return
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), delta * 5.0)

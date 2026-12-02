class_name Boss
extends Zombie
## Jefe de las rondas 10, 20, 30...: modelo 3D grande (no sprite) con habilidades:
##   - onda expansiva: un anillo que crece por el suelo; se esquiva SALTANDO
##   - salto aplastante sobre el jugador más lejano
##   - lava bajo los pies de los jugadores
##   - invoca esbirros
## Por red viaja el índice de la animación (ZombieType.ANIMS); `clips` dice qué animación del modelo 3D usa cada una.

@export var lava_scene: PackedScene
## Animación del juego -> animación del modelo 3D.
@export var clips := {"idle": "Zombie_Idle", "walk": "Zombie_Walk_Fwd", "run": "Jog_Fwd", "attack": "Zombie_Scratch", "hit": "Hit_Chest",
	"death": "Death01", "tear": "Zombie_Scratch", "slam": "Sword_Heavy_Combo", "roar": "Spell_Simple_Enter", "charge": "Sprint", "sprint": "Sprint"}
@export var wave_speed := 11.0
@export var wave_radius := 18.0
@export var wave_damage := 45.0
@export var leap_damage := 60.0
@export var leap_radius := 4.5
@export var summon_count := 5

@onready var model: Avatar3D = $Model

var _wave_radius := -1.0
var _wave_center := Vector3.ZERO
var _wave_hit := {}
var _leap_from := Vector3.ZERO
var _leap_to := Vector3.ZERO
var _shown_anim := -1
var _summon_timer := 15.0


func _process(_delta: float) -> void:
	model.rotation.y = yaw
	if anim != _shown_anim:
		_shown_anim = anim
		model.play(clips.get(String(ZombieType.ANIMS[anim]), "Idle"), _anim_speed if ZombieType.ANIMS[anim] != &"death" else 1.0)


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not multiplayer.is_server() or state == State.DEAD:
		return
	_summon_timer -= delta
	if _summon_timer <= 0.0:
		_summon_timer = 20.0
		director.summon(global_position, summon_count)
	if _wave_radius >= 0.0:
		_wave_radius += wave_speed * delta
		for player: Player in get_tree().get_nodes_in_group(&"players"):
			var d := Vector2(player.global_position.x - _wave_center.x, player.global_position.z - _wave_center.z).length()
			if player.is_alive() and not _wave_hit.has(player) and absf(d - _wave_radius) < 0.8:
				_wave_hit[player] = true
				_damage_player(player, wave_damage * director.zombie_damage_scale(), false)
		if _wave_radius > wave_radius:
			_wave_radius = -1.0


func _try_special(distance: float, to: Vector3) -> bool:
	_ability_cooldown = randf_range(type.ability_cooldown.x, type.ability_cooldown.y)
	var roll := randf()
	if distance > 11.0 or roll < 0.25:
		_start_special("leap", to)
		_leap_from = global_position
		_leap_to = target.global_position
		director.telegraph.rpc(0, _leap_to, Vector3.ZERO, leap_radius, 1.1)
	elif roll < 0.65:
		_start_special("wave", to)
		director.telegraph.rpc(0, global_position, Vector3.ZERO, 3.0, 1.0)
	else:
		_start_special("lava", to)
		for player: Player in get_tree().get_nodes_in_group(&"players"):
			if player.is_alive():
				director.telegraph.rpc(0, player.global_position, Vector3.ZERO, 2.5, 1.2)
				_lava_at.append(player.global_position)
	return true


var _lava_at: Array[Vector3] = []


func _do_special(delta: float) -> Vector3:
	match _special:
		"wave":
			_set_anim(&"slam")
			if not _hit_done and _state_time > 1.0:
				_hit_done = true
				_wave_radius = 0.0
				_wave_center = global_position
				_wave_hit = {}
				director.shockwave_fx.rpc(global_position, wave_radius)
			if _state_time > 1.6:
				_enter(State.CHASE)
		"leap":
			_set_anim(&"roar")
			if _state_time > 0.5:
				var t := minf(1.0, (_state_time - 0.5) / 0.7)
				global_position = _leap_from.lerp(_leap_to, t) + Vector3(0, sin(t * PI) * 5.0, 0)
				if t >= 1.0 and not _hit_done:
					_hit_done = true
					director.shockwave_fx.rpc(global_position, leap_radius)
					for player: Player in get_tree().get_nodes_in_group(&"players"):
						if player.is_alive() and player.global_position.distance_to(global_position) < leap_radius:
							_damage_player(player, leap_damage * director.zombie_damage_scale(), false)
				if t >= 1.0 and _state_time > 1.5:
					_enter(State.CHASE)
				return Vector3.ZERO
		"lava":
			_set_anim(&"roar")
			if not _hit_done and _state_time > 1.2:
				_hit_done = true
				for at in _lava_at:
					_spawn_lava.rpc(at)
				_lava_at.clear()
			if _state_time > 1.6:
				_enter(State.CHASE)
	return super._do_special(delta) if _special in ["slam", "charge", "roar"] else Vector3.ZERO


@rpc("authority", "call_local", "reliable")
func _spawn_lava(at: Vector3) -> void:
	var lava := lava_scene.instantiate() as Node3D
	Game.current.fx_root.add_child(lava)
	lava.global_position = at + Vector3(0, 0.02, 0)


@rpc("authority", "call_local", "reliable")
func die(dir: Vector3, gib: bool) -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	_set_anim(&"death")
	$Collision.set_deferred(&"disabled", true)
	Game.current.gore.spray(global_position + Vector3(0, 3, 0), dir + Vector3.UP, 80, 30)
	Game.current.gore.pool(global_position, 3.0)
	Events.camera_shake_requested.emit(0.8, 0.8)
	Events.announce.emit(type.display_name.to_upper() + " HA CAÍDO", Color(0.85, 0.65, 0.2))
	director.forget(self)
	var sink := create_tween()
	sink.tween_interval(4.0)
	sink.tween_property(model, ^"position:y", -4.0, 2.0)
	sink.tween_callback(queue_free)

class_name Zombie
extends CharacterBody3D
## Un zombi. Lo crea el RoundDirector en todos los peers con el mismo nombre ("Z<id>").
##
## RED: solo el host simula (IA, vida, ataques). Los demás reciben posición, giro y animación por paquetes del
## director (`RoundDirector._sync_zombies`, todos los zombis en un mensaje) y solo dibujan.
## Golpes: quien dispara llama a `request_hit()`; si no es el host, se reenvía al host por RPC.
##
## No tiene malla propia: lo dibuja el ZombieRenderer (modelo 3D con la animación en texturas, VAT: todos los
## zombis de un tipo en una llamada de dibujo).
## El jefe (Boss) sí tiene modelo 3D.

const HIT_BULLET := 1
const HIT_MELEE := 2
const HIT_EXPLOSION := 4
const HIT_CRIT := 8
const HIT_FIRE := 16

enum State { RISING, TO_BARRICADE, TEARING, CLIMBING, CHASE, ATTACK, SPECIAL, STAGGER, DEAD }

## Giro máximo (grados por segundo): no pueden darse la vuelta en seco, así se les puede "entrenar" en círculos.
@export var turn_rate := 240.0
## Cerca del jugador aceleran (arrancada final) para que no baste con andar hacia atrás.
@export var lunge_distance := 3.0
@export var lunge_multiplier := 1.3
## Segundos lejos y sin ver a nadie antes de reaparecer más cerca (mapas grandes).
@export var lost_time := 8.0
## Cada cuánto piensa (s). Lejos de los jugadores, el triple. 0 = cada frame (jefe).
@export var think_interval := 0.1
## Segundos para arrancar cada tabla.
@export var tear_time := 1.1
## Segundos saliendo del suelo.
@export var rise_time := 1.3
## Cada cuánto recalcula el camino (s).
@export var repath_time := 0.7
@export var corpse_time := 2.5

var zid := 0
var type: ZombieType
var type_index := 0
var director: RoundDirector
var health := 100.0
var max_health := 100.0
var speed := 1.3
var state := State.CHASE
## Animación (índice en ZombieType.ANIMS) y tiempo dentro de ella; los lee el ZombieRenderer.
var anim := 1
var anim_time := 0.0
## La animación de antes y cuánto lleva la mezcla con la nueva (transición suave).
var prev_anim := 1
var prev_time := 0.0
var blend := 1.0
var flash := 0.0
var alpha := 1.0
## 1 = enterrado, 0 = en la superficie.
var rise := 0.0
var yaw := 0.0
var target: Player
var barricade: Barricade

var _path := PackedVector3Array()
var _path_index := 0
var _repath := 0.0
## Empujón de separación con los zombis de alrededor (lo calcula el director).
var push := Vector3.ZERO
## Segundos que le quedan ardiendo (se ve en todos; el daño lo hace el host).
var burning := 0.0
var _burn_dps := 0.0
var _burn_killer := ""
var _heading := Vector3.ZERO
var _move_scale := 1.0
var _crumb := -1
var _crumb_player: Player
var _lost := 0.0
var _direct := true
var _think_left := 0.0
var _think_time := 0.0
var _move := Vector3.ZERO
var _retarget := 0.0
var _state_time := 0.0
var _hit_done := false
var _knock := Vector3.ZERO
var _haste := 0.0
var _ability_cooldown := 4.0
var _special := ""
var _special_dir := Vector3.ZERO
var _roared := false
var _climb_from := Vector3.ZERO
var _net_position := Vector3.ZERO
var _net_ready := false
var _anim_speed := 1.0
var _hit_players := {}


func setup(new_director: RoundDirector, new_type: ZombieType, new_type_index: int, new_health: float,
		new_speed: float, new_barricade: Barricade, from_ground: bool) -> void:
	director = new_director
	type = new_type
	type_index = new_type_index
	max_health = new_health
	health = new_health
	speed = new_speed
	barricade = new_barricade
	if barricade:
		state = State.TO_BARRICADE
	elif from_ground:
		state = State.RISING
		rise = 1.0
	_ability_cooldown = randf_range(type.ability_cooldown.x, type.ability_cooldown.y)
	_think_left = randf() * think_interval
	($Collision.shape as CapsuleShape3D).radius = type.radius * type.scale
	($Collision.shape as CapsuleShape3D).height = 1.8 * type.scale
	$Collision.position.y = 0.9 * type.scale


func _ready() -> void:
	# cada zombi necesita su propia forma (el radio cambia por tipo)
	$Collision.shape = $Collision.shape.duplicate()


func is_alive() -> bool:
	return state != State.DEAD


func is_elite() -> bool:
	return type.elite


# --- Golpes ---------------------------------------------------------------

## Golpe desde cualquier peer (normalmente desde el dueño del jugador que dispara).
func request_hit(amount: float, killer: String, dir: Vector3, knockback: float, flags: int) -> void:
	if state == State.DEAD:
		return
	if multiplayer.is_server():
		_apply_hit(amount, killer, dir, knockback, flags)
	else:
		_hit_remote.rpc_id(1, amount, killer, dir, knockback, flags)
		flash = 1.0 # se ve al momento en quien dispara


@rpc("any_peer", "call_remote", "reliable")
func _hit_remote(amount: float, killer: String, dir: Vector3, knockback: float, flags: int) -> void:
	if multiplayer.is_server():
		_apply_hit(amount, killer, dir, knockback, flags)


func _apply_hit(amount: float, killer: String, dir: Vector3, knockback: float, flags: int) -> void:
	if state == State.DEAD:
		return
	if director.insta_kill > 0.0 and not is_elite():
		amount = health
	health -= amount
	if flags & HIT_FIRE:
		_burn_dps = maxf(_burn_dps, amount * 0.4)
		_burn_killer = killer
	_knock += dir * knockback * (0.3 if is_elite() else 1.0) * 3.0
	_hit_fx.rpc(dir, flags)
	if health <= 0.0:
		var overkill := amount > max_health * 0.9 and flags & HIT_BULLET
		director.zombie_killed(self, killer, flags, overkill)
		return
	if flags & (HIT_BULLET | HIT_MELEE) and killer != "":
		director.award(killer, 10, false)
	if not is_elite() and state == State.CHASE and amount > max_health * 0.35:
		_enter(State.STAGGER)


@rpc("authority", "call_local", "unreliable")
func _hit_fx(dir: Vector3, flags: int) -> void:
	flash = 1.0
	if flags & HIT_FIRE:
		burning = 3.0
	var at := global_position + Vector3(0, 1.1 * type.scale, 0)
	Game.current.gore.spray(at, dir + Vector3.UP * 0.3, 14 if flags & HIT_CRIT else 7, 0)


## En todos: desaparece sin morir (reciclado: el director lo vuelve a sacar más cerca).
@rpc("authority", "call_local", "reliable")
func vanish() -> void:
	state = State.DEAD
	alpha = 0.0
	director.forget(self)
	queue_free()


## En todos: muere. `gib` = revienta en trozos (explosión, escopeta a bocajarro...).
@rpc("authority", "call_local", "reliable")
func die(dir: Vector3, gib: bool) -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	_set_anim(&"death")
	$Collision.set_deferred(&"disabled", true)
	velocity = Vector3.ZERO
	var at := global_position + Vector3(0, 1.0 * type.scale, 0)
	Game.current.gore.spray(at, dir + Vector3.UP * 0.5, 30 if gib else 14, 10 if gib else 2)
	Game.current.gore.pool(global_position, 1.0 * type.scale)
	if gib:
		alpha = 0.0
	director.forget(self)
	var fade := create_tween()
	fade.tween_interval(0.05 if gib else corpse_time)
	fade.tween_property(self, ^"alpha", 0.0, 0.6)
	fade.tween_callback(queue_free)


# --- Simulación (host) ----------------------------------------------------

func _physics_process(delta: float) -> void:
	flash = maxf(0.0, flash - delta * 6.0)
	anim_time += delta * _anim_speed
	prev_time += delta * _anim_speed
	blend += delta
	if state == State.DEAD:
		return
	if burning > 0.0:
		burning -= delta
		if Engine.get_physics_frames() % 6 == zid % 6:
			Game.current.gore.embers(global_position + Vector3(0, 0.8 * type.scale, 0), 1)
		if multiplayer.is_server() and _burn_dps > 0.0:
			health -= _burn_dps * delta
			if burning <= 0.0:
				_burn_dps = 0.0
			if health <= 0.0:
				director.zombie_killed(self, _burn_killer, HIT_FIRE, false)
				return
	if not multiplayer.is_server():
		_follow_net(delta)
		return
	_state_time += delta
	_haste = maxf(0.0, _haste - delta)
	_ability_cooldown -= delta
	if state == State.RISING:
		rise = maxf(0.0, 1.0 - _state_time / rise_time)
	elif state == State.CLIMBING:
		var t := minf(1.0, _state_time / 0.9)
		global_position = _climb_from.lerp(barricade.inside.global_position, t) + Vector3(0, sin(t * PI) * 0.6, 0)
		if t >= 1.0:
			global_position.y = barricade.inside.global_position.y
			barricade = null
			_enter(State.CHASE)
		return
	# pensar (estados, objetivo, camino, animación) no hace falta a cada frame: cada `think_interval`, repartido
	_think_left -= delta
	_think_time += delta
	if _think_left <= 0.0:
		var far := target == null or not is_instance_valid(target) or target.global_position.distance_squared_to(global_position) > 900.0
		_think_left = think_interval * (3.0 if far else 1.0)
		_move = _think(_think_time)
		_move_scale = _move.length()
		_think_time = 0.0
	var move := _steer(delta)
	var wanted := move * speed * (1.35 if _haste > 0.0 else 1.0)
	velocity = Vector3(wanted.x + _knock.x + push.x, 0.0, wanted.z + _knock.z + push.z)
	_knock = _knock.move_toward(Vector3.ZERO, delta * 14.0)
	_slide(delta)


## Gira el rumbo hacia donde quiere ir sin pasar de `turn_rate` (inercia: los trenes de zombis).
func _steer(delta: float) -> Vector3:
	if _move == Vector3.ZERO or think_interval <= 0.0:
		_heading = _move
		return _move
	if _heading == Vector3.ZERO:
		_heading = _move.normalized()
	else:
		var from := atan2(_heading.x, _heading.z)
		var to := atan2(_move.x, _move.z)
		var step := clampf(wrapf(to - from, -PI, PI), -deg_to_rad(turn_rate) * delta, deg_to_rad(turn_rate) * delta)
		_heading = Vector3(sin(from + step), 0.0, cos(from + step))
	if state in [State.CHASE, State.TO_BARRICADE]:
		yaw = atan2(_heading.x, _heading.z)
	return _heading * _move_scale


## Movimiento barato (sin move_and_slide): avanza por la rejilla de caminos del director; si choca con una celda
## bloqueada (pared, valla, puerta cerrada) resbala por el eje que quede libre. Los zombis no se atraviesan entre
## ellos gracias a `push` (separación del director). Con cientos de zombis esto es varias veces más barato.
func _slide(delta: float) -> void:
	var step := velocity * delta
	if step.length_squared() < 0.000001:
		return
	var nav := director.nav
	var here := global_position
	if not nav.is_free(here) or nav.is_free(here + step):
		global_position = here + step
	elif nav.is_free(here + Vector3(step.x, 0, 0)):
		global_position.x += step.x
	elif nav.is_free(here + Vector3(0, 0, step.z)):
		global_position.z += step.z


## Máquina de estados (cada `think_interval`). Devuelve hacia dónde andar.
func _think(delta: float) -> Vector3:
	var move := Vector3.ZERO
	match state:
		State.RISING:
			_set_anim(&"idle")
			if rise <= 0.0:
				_enter(State.CHASE)
		State.TO_BARRICADE:
			move = _toward(barricade.outside.global_position)
			_set_anim(&"walk", clampf(speed / type.stride(ZombieType.anim_index(&"walk")), 0.3, 3.0))
			if _flat_distance(barricade.outside.global_position) < 0.5:
				_enter(State.TEARING)
		State.TEARING:
			_face(barricade.inside.global_position - global_position)
			_set_anim(&"tear")
			if barricade.planks <= 0:
				_climb_from = global_position
				_set_anim(&"walk")
				_enter(State.CLIMBING)
			elif _state_time > tear_time:
				_state_time = 0.0
				barricade.tear()
		State.CHASE:
			move = _chase(delta)
		State.ATTACK:
			_attack()
		State.SPECIAL:
			move = _do_special(delta)
		State.STAGGER:
			_set_anim(&"hit")
			if _state_time > 0.35:
				_enter(State.CHASE)
	return move


func _enter(new_state: State) -> void:
	state = new_state
	_state_time = 0.0
	_hit_done = false
	_think_left = 0.0


func _set_anim(anim_name: StringName, anim_speed: float = 1.0) -> void:
	var index := ZombieType.anim_index(anim_name)
	_anim_speed = anim_speed
	if index != anim:
		_switch_anim(index)


func _switch_anim(index: int) -> void:
	prev_anim = anim
	prev_time = anim_time
	blend = 0.0
	anim = index
	anim_time = 0.0


func _flat_distance(to: Vector3) -> float:
	return Vector2(to.x - global_position.x, to.z - global_position.z).length()


func _face(dir: Vector3) -> void:
	if Vector2(dir.x, dir.z).length() > 0.01:
		yaw = lerp_angle(yaw, atan2(dir.x, dir.z), 0.6)


func _toward(point: Vector3) -> Vector3:
	var dir := point - global_position
	dir.y = 0.0
	if dir.length() < 0.05:
		return Vector3.ZERO
	_face(dir)
	return dir.normalized()


func _pick_target() -> void:
	var best: Player = null
	var best_distance := INF
	for player: Player in get_tree().get_nodes_in_group(&"players"):
		if not player.is_alive():
			continue
		var distance := player.global_position.distance_squared_to(global_position)
		if distance < best_distance:
			best_distance = distance
			best = player
	target = best


func _chase(delta: float) -> Vector3:
	_retarget -= delta
	if _retarget <= 0.0 or target == null or not is_instance_valid(target) or not target.is_alive():
		_retarget = randf_range(0.4, 0.8)
		_pick_target()
	if target == null:
		_set_anim(&"idle")
		return Vector3.ZERO
	var to := target.global_position - global_position
	to.y = 0.0
	var distance := to.length()
	if type.elite and _ability_cooldown <= 0.0 and _try_special(distance, to):
		return Vector3.ZERO
	if distance < type.attack_range * type.scale:
		_face(to)
		_enter(State.ATTACK)
		return Vector3.ZERO
	_set_anim(_move_anim(), _move_anim_speed())
	var lunge := lunge_multiplier if distance < lunge_distance else 1.0
	# camino: directo si no hay nada en medio; si no, por la rejilla del director. Se decide cada `repath_time`
	# (no a cada frame: con cientos de zombis es lo que más cuesta)
	_repath -= delta
	if _repath <= 0.0:
		_repath = repath_time * randf_range(0.8, 1.3)
		_direct = distance < 2.5 or director.nav.clear_line(global_position, target.global_position)
		_crumb = -1 if _direct else director.visible_crumb(target, global_position)
		_crumb_player = target
		_path = PackedVector3Array() if _direct or _crumb >= 0 else director.nav.find_path(global_position, target.global_position)
		_path_index = mini(1, _path.size())
		# camino parcial (el jugador está detrás de algo cerrado): no buscar otra vez hasta dentro de un rato
		if not _direct and _crumb < 0 and (_path.is_empty() or _path[_path.size() - 1].distance_to(target.global_position) > 3.0):
			_repath = 3.0
		# perdido lejos: reaparece más cerca (con mapas grandes no se quedan atascados en la otra punta)
		_lost = _lost + repath_time if distance > 38.0 and not _direct else 0.0
		if _lost > lost_time and not type.elite and director.recycle(self):
			return Vector3.ZERO
	if _direct:
		return _toward(target.global_position) * lunge
	if _crumb >= 0:
		# sigue el rastro del jugador (como los demás zombis): así se forman los trenes
		var trail := director.trail(_crumb_player)
		_crumb = mini(_crumb, trail.size() - 1)
		while _crumb < trail.size() - 1 and _flat_distance(trail[_crumb]) < 0.9:
			_crumb += 1
		if _crumb >= 0 and _crumb < trail.size():
			return _toward(trail[_crumb])
	if _path.is_empty():
		return _toward(target.global_position)
	while _path_index < _path.size() and _flat_distance(_path[_path_index]) < 0.6:
		_path_index += 1
	if _path_index < _path.size():
		return _toward(_path[_path_index])
	return _toward(target.global_position)


func _move_anim() -> StringName:
	if speed > 4.5:
		return &"sprint"
	return &"run" if speed > 2.4 else &"walk"


## La animación avanza a la misma velocidad que el zombi (sin patinar). Con el rugido del élite van más rápido.
func _move_anim_speed() -> float:
	var real := speed * (1.35 if _haste > 0.0 else 1.0)
	return clampf(real / type.stride(ZombieType.anim_index(_move_anim())), 0.3, 3.0)


func _attack() -> void:
	_set_anim(&"attack", type.anim_length(ZombieType.anim_index(&"attack")) / type.attack_time)
	var t := _state_time / type.attack_time
	if not _hit_done and t >= type.attack_hit:
		_hit_done = true
		if target and is_instance_valid(target) and target.is_alive():
			var to := target.global_position - global_position
			to.y = 0.0
			if to.length() < type.attack_range * type.scale + 0.5:
				_damage_player(target, type.damage * director.zombie_damage_scale(), false)
	if t >= 1.0:
		_enter(State.CHASE)


func _damage_player(player: Player, amount: float, explosive: bool) -> void:
	player.take_damage.rpc_id(player.get_multiplayer_authority(), amount, global_position, explosive)


# --- Habilidades del élite (carga, golpe en área, rugido) -----------------

func _try_special(distance: float, to: Vector3) -> bool:
	_ability_cooldown = randf_range(type.ability_cooldown.x, type.ability_cooldown.y)
	if type.can_roar and not _roared and health < max_health * 0.5:
		_start_special("roar", to)
	elif type.can_slam and distance < type.slam_radius * 0.8:
		_start_special("slam", to)
	elif type.can_charge and distance > 5.0 and distance < 16.0 and director.nav.clear_line(global_position, target.global_position):
		_start_special("charge", to)
	else:
		return false
	return true


func _start_special(kind: String, to: Vector3) -> void:
	_special = kind
	_special_dir = to.normalized()
	_hit_players = {}
	_face(to)
	_enter(State.SPECIAL)
	match kind:
		"slam":
			director.telegraph.rpc(0, global_position, Vector3.ZERO, type.slam_radius, 0.9)
		"charge":
			director.telegraph.rpc(1, global_position, _special_dir, 14.0, 0.7)
		"roar":
			_roared = true


func _do_special(_delta: float) -> Vector3:
	match _special:
		"slam":
			_set_anim(&"slam")
			if not _hit_done and _state_time > 0.9:
				_hit_done = true
				Events.camera_shake_requested.emit(0.4, 0.3)
				director.shockwave_fx.rpc(global_position, type.slam_radius)
				for player: Player in get_tree().get_nodes_in_group(&"players"):
					if player.is_alive() and player.global_position.distance_to(global_position) < type.slam_radius:
						_damage_player(player, type.slam_damage * director.zombie_damage_scale(), false)
			if _state_time > 1.4:
				_enter(State.CHASE)
		"charge":
			if _state_time < 0.7:
				_set_anim(&"roar")
				return Vector3.ZERO
			_set_anim(&"charge")
			for player: Player in get_tree().get_nodes_in_group(&"players"):
				if player.is_alive() and not _hit_players.has(player) and player.global_position.distance_to(global_position) < 1.4 * type.scale:
					_hit_players[player] = true
					_damage_player(player, type.damage * 1.3 * director.zombie_damage_scale(), false)
			if _state_time > 1.8:
				_enter(State.CHASE)
			return _special_dir * (11.0 / maxf(speed, 0.1))
		"roar":
			_set_anim(&"roar")
			if not _hit_done and _state_time > 0.4:
				_hit_done = true
				director.roar(global_position, 14.0)
			if _state_time > 1.0:
				_enter(State.CHASE)
	return Vector3.ZERO


## Le contagia la prisa (rugido del élite).
func hasten(seconds: float) -> void:
	_haste = maxf(_haste, seconds)


# --- Copias (clientes) ----------------------------------------------------

## Estado que manda el director (host -> clientes).
func net_update(at: Vector3, new_yaw: float, new_anim: int, new_rise: float, anim_speed: float) -> void:
	_net_position = at
	if not _net_ready:
		_net_ready = true
		global_position = at
	yaw = new_yaw
	rise = new_rise
	_anim_speed = anim_speed
	if new_anim != anim:
		_switch_anim(new_anim)


func _follow_net(delta: float) -> void:
	if _net_ready:
		global_position = global_position.lerp(_net_position, minf(1.0, delta * 12.0))

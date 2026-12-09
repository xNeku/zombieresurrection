class_name RoundDirector
extends Node
## Las rondas. Solo el HOST decide (cuántos zombis, dónde salen, potenciadores, fin de ronda, votos) y lo avisa a
## todos por RPC. Los clientes guardan una copia de los zombis (`zombies`) que mueven con los paquetes de
## `_sync_zombies` (todos los zombis en un solo mensaje, 10 veces por segundo).
##
## Cada ronda: los jugadores eligen un bufo propio (3 al azar). Cada 5 rondas: votación de un bufo para todo el
## grupo, y ese día sale un élite. Cada 10: el jefe.

enum Phase { WAITING, INTERMISSION, ACTIVE, GAME_OVER }

## Claves extra de los bufos de grupo (además de las de Player.STAT_KEYS, que se suman a todos los jugadores).
const TEAM_KEYS := {"zombie_health": "Vida de los zombis (%)", "zombie_speed": "Velocidad de los zombis (%)",
		"zombie_damage": "Daño de los zombis (%)", "drop_chance": "Potenciadores (%)", "box_discount": "Caja (puntos menos)"}

@export var zombie_scene: PackedScene
@export var boss_scene: PackedScene
## Normales (al azar), élite (rondas 5, 15...) y jefe (10, 20...).
@export var zombie_types: Array[ZombieType] = []
@export var elite_type: ZombieType
@export var boss_type: ZombieType
@export var difficulty: DifficultyData
@export var buff_pool: Array[BuffData] = []
## Bufos míticos: se eligen tras las rondas del jefe (10, 20...).
@export var mythic_buff_pool: Array[BuffData] = []
@export var team_buff_pool: Array[BuffData] = []
@export var power_ups: Array[PowerUpData] = []
@export var power_up_scene: PackedScene
@export var telegraph_scene: PackedScene
@export var shockwave_scene: PackedScene
## Dónde se crean zombis y potenciadores (dentro del mundo 3D).
@export var zombie_root: Node3D
## Los zombis normales (miles, sin nodos). Los élites y jefes van como nodos en `zombie_root`.
@export var horde: ZombieHorde
@export var power_up_root: Node3D

@export_group("Ritmo")
@export var first_delay := 5.0
@export var intermission := 9.0
@export var vote_time := 15.0
@export var max_power_ups_per_round := 4
@export var sync_interval := 0.1

var phase := Phase.WAITING
var round_number := 0
var power_on := false
var insta_kill := 0.0
var double_points := 0.0
var fire_sale := 0.0
var team_buffs: Array[BuffData] = []
var zombies := {} # id -> Zombie (en todos los peers)
var nav := ZombieNav.new()
## Votación de grupo en curso (ids de los 3 bufos) y votos (jugador -> índice).
var vote_options: Array[BuffData] = []
var votes := {}
var vote_left := 0.0

var _alive: Array[Zombie] = []
var _zones := {"plaza": true}
var _timer := 0.0
var _to_spawn := 0
var _spawned := 0
var _special_pending := 0
var _next_id := 1
var _drops := 0
var _sync_timer := 0.0
var _check_over := false
var _next_power_up := 1
var _all_types: Array[ZombieType] = []


func _ready() -> void:
	_all_types.assign(zombie_types)
	_all_types.append(elite_type)
	_all_types.append(boss_type)


## Host: empieza la partida (cuando el mapa y los jugadores están listos).
func start(map: GameMap) -> void:
	nav.build(map.get_world_3d().direct_space_state, map.nav_rect)
	phase = Phase.INTERMISSION
	_timer = first_delay


## Zombis vivos en total (horda + élites y jefes).
func alive_count() -> int:
	return _alive.size() + horde.count


## Élites y jefes vivos (nodos). Los normales están en `horde`.
func alive_zombies() -> Array[Zombie]:
	return _alive


func players() -> Array[Player]:
	var list: Array[Player] = []
	list.assign(get_tree().get_nodes_in_group(&"players"))
	return list


func team_stat(key: String) -> float:
	var total := 0.0
	for buff in team_buffs:
		total += float(buff.stats.get(key, 0.0))
	return total


func zombie_damage_scale() -> float:
	return difficulty.damage_multiplier(round_number) * (1.0 + team_stat("zombie_damage"))


# --- Bucle ----------------------------------------------------------------

func _process(delta: float) -> void:
	# los temporizadores de los potenciadores corren en todos (se corrigen con _set_effects)
	var before := insta_kill > 0.0 or double_points > 0.0 or fire_sale > 0.0
	insta_kill = maxf(0.0, insta_kill - delta)
	double_points = maxf(0.0, double_points - delta)
	fire_sale = maxf(0.0, fire_sale - delta)
	if before and insta_kill <= 0.0 and double_points <= 0.0 and fire_sale <= 0.0:
		Events.team_effects_changed.emit()
	if vote_left > 0.0:
		vote_left -= delta
	if not multiplayer.is_server():
		return
	if _check_over:
		_check_over = false
		_check_game_over()
	match phase:
		Phase.INTERMISSION:
			if vote_left > 0.0 and votes.size() < players().size():
				return
			if not vote_options.is_empty():
				_resolve_vote()
			_timer -= delta
			if _timer <= 0.0:
				_begin_round()
		Phase.ACTIVE:
			_spawn_tick(delta)
			if _to_spawn <= 0 and _special_pending <= 0 and _alive.is_empty() and horde.count == 0:
				_end_round()
	_sync_timer -= delta
	if _sync_timer <= 0.0 and phase != Phase.GAME_OVER:
		_sync_timer = sync_interval
		_send_sync()
	_check_power_ups()


# --- Separación entre zombis (host) --------------------------------------
## Cada frame de física se calcula el empujón de un tercio de los zombis con una rejilla espacial: así no se
## amontonan en el mismo punto ni atraviesan a los jugadores, sin física entre ellos.

const SEPARATION_CELL := 1.5
var _separation_turn := 0


func _physics_process(_delta: float) -> void:
	if not multiplayer.is_server():
		return
	_update_trails()
	if _alive.is_empty():
		return
	var grid := {}
	for zombie in _alive:
		var key := Vector2i(floori(zombie.global_position.x / SEPARATION_CELL), floori(zombie.global_position.z / SEPARATION_CELL))
		if grid.has(key):
			(grid[key] as Array).append(zombie)
		else:
			grid[key] = [zombie]
	var list := players()
	_separation_turn = (_separation_turn + 1) % 3
	for i in range(_separation_turn, _alive.size(), 3):
		var zombie := _alive[i]
		var p := zombie.global_position
		var key := Vector2i(floori(p.x / SEPARATION_CELL), floori(p.z / SEPARATION_CELL))
		var push := Vector3.ZERO
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var cell: Array = grid.get(key + Vector2i(dx, dz), [])
				for other: Zombie in cell:
					if other == zombie:
						continue
					var d := p - other.global_position
					d.y = 0.0
					var reach := (zombie.type.radius * zombie.type.scale + other.type.radius * other.type.scale) * 1.1
					var length := d.length()
					if length < reach and length > 0.001:
						push += d / length * (reach - length)
		for player in list:
			var d := p - player.global_position
			d.y = 0.0
			var length := d.length()
			var reach := zombie.type.radius * zombie.type.scale + 0.4
			if length < reach and length > 0.001:
				push += d / length * (reach - length) * 2.0
		zombie.push = push * 5.0


# --- Rastro de los jugadores (para que los zombis hagan "trenes") --------
## Cada jugador deja migas cada metro; un zombi que no le ve va a la miga más reciente que sí ve y sigue el rastro.

const CRUMB_SPACING := 1.0
const MAX_CRUMBS := 40
var _trails := {}


func _update_trails() -> void:
	for player in players():
		if not player.is_alive():
			continue
		var trail: PackedVector3Array = _trails.get(player, PackedVector3Array())
		var p := player.global_position
		if trail.is_empty() or trail[trail.size() - 1].distance_to(p) > CRUMB_SPACING:
			trail.append(Vector3(p.x, 0.0, p.z))
			if trail.size() > MAX_CRUMBS:
				trail.remove_at(0)
			_trails[player] = trail


func trail(player: Player) -> PackedVector3Array:
	return _trails.get(player, PackedVector3Array())


## Índice de la miga más reciente del rastro que se ve desde `from` (o -1).
func visible_crumb(player: Player, from: Vector3) -> int:
	var crumbs := trail(player)
	var i := crumbs.size() - 1
	var checks := 0
	while i >= 0 and checks < 10:
		if nav.clear_line(from, crumbs[i]):
			return i
		i -= 3
		checks += 1
	return -1


## Host: un zombi perdido lejos vuelve a la cola para salir más cerca.
func recycle(zombie: Zombie) -> bool:
	if phase != Phase.ACTIVE:
		return false
	_to_spawn += 1
	zombie.vanish.rpc()
	return true


# --- Rondas ---------------------------------------------------------------

func round_health(r: int) -> float:
	return difficulty.health(r)


func _zombie_count(r: int) -> int:
	return difficulty.count(r, players().size())


func _begin_round() -> void:
	round_number += 1
	phase = Phase.ACTIVE
	_to_spawn = _zombie_count(round_number)
	_spawned = 0
	_drops = 0
	_special_pending = 0
	if round_number % 10 == 0:
		_special_pending = 1
	elif round_number % 5 == 0:
		_special_pending = 1 + round_number / 15
	_timer = 2.0
	for player in players():
		if player.state == Player.State.DEAD:
			player.respawn.rpc_id(player.get_multiplayer_authority(), _respawn_point())
	_round_started.rpc(round_number)


@rpc("authority", "call_local", "reliable")
func _round_started(r: int) -> void:
	round_number = r
	for player in players():
		if player.is_local():
			player.new_round()
	Events.round_started.emit(r)
	if r % 10 == 0:
		Events.announce.emit("RONDA %d · SE ACERCA ALGO GRANDE" % r, Color(0.85, 0.12, 0.05))
	elif r % 5 == 0:
		Events.announce.emit("RONDA %d · UN ÉLITE CAMINA ENTRE ELLOS" % r, Color(0.9, 0.5, 0.1))
	elif difficulty.is_tide(r):
		Events.announce.emit("RONDA %d · LA MAREA" % r, Color(0.75, 0.05, 0.05))


func _end_round() -> void:
	phase = Phase.INTERMISSION
	_timer = intermission
	var bonus := difficulty.bonus(round_number)
	if bonus > 0:
		for player in players():
			player.add_points.rpc_id(player.get_multiplayer_authority(), bonus)
		_bonus_fx.rpc(bonus)
	var team_vote := round_number % 5 == 0
	if team_vote:
		var picks := _pick_buffs(team_buff_pool, team_buffs, 3)
		var ids := PackedStringArray()
		for buff in picks:
			ids.append(String(buff.id))
		_start_vote.rpc(ids)
	_round_ended.rpc(round_number, team_vote)


@rpc("authority", "call_local", "reliable")
func _round_ended(r: int, team_vote: bool) -> void:
	Events.round_ended.emit(r)
	if not team_vote:
		_offer_local_buffs()


@rpc("authority", "call_local", "reliable")
func _bonus_fx(bonus: int) -> void:
	Events.announce.emit("BOTÍN DE LA RONDA  +%d" % bonus, Color(1.0, 0.85, 0.35))


func _offer_local_buffs() -> void:
	# tras el jefe (rondas 10, 20...), bufos míticos
	var pool := mythic_buff_pool if round_number % 10 == 0 and not mythic_buff_pool.is_empty() else buff_pool
	for player in players():
		if player.is_local() and player.state != Player.State.DEAD:
			player.offer_buffs(_pick_buffs(pool, player.buffs, 3))


func _pick_buffs(pool: Array[BuffData], owned: Array[BuffData], count: int) -> Array[BuffData]:
	var candidates: Array[BuffData] = []
	for buff in pool:
		if buff.max_stacks == 0 or owned.count(buff) < buff.max_stacks:
			candidates.append(buff)
	var picks: Array[BuffData] = []
	while picks.size() < count and not candidates.is_empty():
		var total := 0.0
		for buff in candidates:
			total += buff.weight()
		var roll := randf() * total
		for buff in candidates:
			roll -= buff.weight()
			if roll <= 0.0:
				picks.append(buff)
				candidates.erase(buff)
				break
	return picks


# --- Votación de grupo ----------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _start_vote(ids: PackedStringArray) -> void:
	vote_options = []
	for id in ids:
		for buff in team_buff_pool:
			if String(buff.id) == id:
				vote_options.append(buff)
	votes = {}
	vote_left = vote_time
	Events.team_effects_changed.emit()


func is_voting() -> bool:
	return not vote_options.is_empty()


## Un jugador local vota (lo llama Player con las teclas de bufo mientras hay votación).
func cast_vote(player: Player, index: int) -> void:
	if index < vote_options.size():
		_vote.rpc(String(player.name), index)


@rpc("any_peer", "call_local", "reliable")
func _vote(player_name: String, index: int) -> void:
	votes[player_name] = index
	Events.team_effects_changed.emit()


func _resolve_vote() -> void:
	var tally := [0, 0, 0]
	for index: int in votes.values():
		tally[index] += 1
	var best := 0
	for i in vote_options.size():
		if tally[i] > tally[best] or (tally[i] == tally[best] and randf() < 0.5):
			best = i
	_vote_result.rpc(best)


@rpc("authority", "call_local", "reliable")
func _vote_result(index: int) -> void:
	var buff := vote_options[index]
	team_buffs.append(buff)
	vote_options = []
	votes = {}
	vote_left = 0.0
	Events.announce.emit("PACTO DEL GRUPO: " + buff.display_name.to_upper(), Color(0.85, 0.65, 0.2))
	for player in players():
		if player.is_local():
			player.refresh_stats()
	_offer_local_buffs()
	Events.team_effects_changed.emit()


# --- Crear zombis ---------------------------------------------------------

func _spawn_tick(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0:
		return
	var player_count := players().size()
	_timer = difficulty.interval(round_number, player_count)
	var max_alive := difficulty.max_alive(round_number, player_count)
	if alive_count() >= max_alive:
		return
	var total := _zombie_count(round_number)
	if _special_pending > 0 and (round_number % 10 == 0 or _spawned >= total / 4):
		_special_pending -= 1
		_spawn_one(boss_type if round_number % 10 == 0 else elite_type)
		return
	for i in mini(difficulty.batch(round_number), max_alive - alive_count()):
		if _to_spawn <= 0:
			break
		_to_spawn -= 1
		_spawned += 1
		_spawn_one(zombie_types[randi() % zombie_types.size()])


func _spawn_one(type: ZombieType) -> void:
	var boss := type == boss_type
	var spawn := _choose_spawn(boss)
	if spawn == null:
		return
	var health := round_health(round_number) * type.health_multiplier * (1.0 + team_stat("zombie_health"))
	health += type.health_per_player * round_number * players().size()
	var speed := randf_range(type.walk_speed.x, type.walk_speed.y)
	var roll := randf()
	if roll < difficulty.sprint_chance(round_number):
		speed = randf_range(type.sprint_speed.x, type.sprint_speed.y)
	elif roll < difficulty.run_chance(round_number):
		speed = randf_range(type.run_speed.x, type.run_speed.y)
	speed *= difficulty.speed_multiplier(round_number) * (1.0 + team_stat("zombie_speed"))
	var barricade_path := NodePath()
	if spawn.barricade and not boss and not type.elite:
		barricade_path = spawn.barricade.get_path()
	var at := spawn.global_position
	if spawn.barricade == null:
		at += Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
	if not boss and not type.elite:
		var bar := horde._barricades.find(spawn.barricade) if spawn.barricade else -1
		horde.spawn(zombie_types.find(type), at, health, speed, bar)
		return
	_spawn_zombie.rpc(_next_id, _all_types.find(type), at, health, speed, barricade_path)
	_next_id += 1


func _choose_spawn(boss: bool) -> ZombieSpawn:
	var near: Array[ZombieSpawn] = []
	var open: Array[ZombieSpawn] = []
	for node in get_tree().get_nodes_in_group(&"zombie_spawns"):
		var spawn := node as ZombieSpawn
		if not _zones.has(spawn.zone) or (boss and spawn.barricade != null):
			continue
		open.append(spawn)
		var closest := INF
		for player in players():
			if player.state != Player.State.DEAD:
				closest = minf(closest, player.global_position.distance_to(spawn.global_position))
		if closest > 7.0 and closest < 34.0:
			near.append(spawn)
	var list := near if not near.is_empty() else open
	return list[randi() % list.size()] if not list.is_empty() else null


@rpc("authority", "call_local", "reliable")
func _spawn_zombie(id: int, type_index: int, at: Vector3, health: float, speed: float, barricade_path: NodePath) -> void:
	var type := _all_types[type_index]
	var zombie := (boss_scene if type == boss_type else zombie_scene).instantiate() as Zombie
	zombie.name = "Z%d" % id
	zombie.zid = id
	var barricade := get_node_or_null(barricade_path) as Barricade if not barricade_path.is_empty() else null
	zombie.setup(self, type, type_index, health, speed, barricade, true)
	zombie_root.add_child(zombie, true)
	zombie.global_position = barricade.outside.global_position if barricade else Vector3(at.x, 0.0, at.z)
	zombie.yaw = randf() * TAU
	zombies[id] = zombie
	_alive.append(zombie)
	if barricade == null and Game.current:
		Game.current.gore.dirt(at, 12)
	if type == boss_type:
		Events.announce.emit("¡" + type.display_name.to_upper() + "!", Color(0.9, 0.1, 0.05))


## En todos: el zombi ya no cuenta como vivo (ha muerto).
func forget(zombie: Zombie) -> void:
	_alive.erase(zombie)
	zombie.tree_exited.connect(func() -> void: zombies.erase(zombie.zid))


## Host: un zombi ha muerto. Puntos, potenciadores y efectos de los bufos.
func zombie_killed(zombie: Zombie, killer: String, flags: int, overkill: bool) -> void:
	var gib := bool(flags & Zombie.HIT_EXPLOSION) or overkill
	var points := zombie.type.points_kill
	if flags & Zombie.HIT_MELEE:
		points = 130
	if killer != "":
		award(killer, points, true, zombie.global_position, bool(flags & Zombie.HIT_MELEE))
	zombie.die.rpc(Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized(), gib)
	var chance := zombie.type.drop_chance * (1.0 + team_stat("drop_chance"))
	if zombie.type.elite:
		chance = 1.0
	if _drops < max_power_ups_per_round and randf() < chance and not power_ups.is_empty():
		_drops += 1
		_spawn_power_up(zombie.global_position)


## Host: un zombi de la horda ha muerto (puntos y potenciadores).
func horde_killed(at: Vector3, type: ZombieType, killer: String, flags: int) -> void:
	if killer != "":
		award(killer, 130 if flags & Zombie.HIT_MELEE else type.points_kill, true, at, bool(flags & Zombie.HIT_MELEE))
	var chance := type.drop_chance * (1.0 + team_stat("drop_chance"))
	if _drops < max_power_ups_per_round and randf() < chance and not power_ups.is_empty():
		_drops += 1
		_spawn_power_up(at)


## Host: da puntos a un jugador (por su nombre de nodo).
func award(player_name: String, points: int, is_kill: bool, at: Vector3 = Vector3.ZERO, melee: bool = false) -> void:
	var player := Game.current.find_player(player_name)
	if player == null:
		return
	if double_points > 0.0:
		points *= 2
	player.add_points.rpc_id(player.get_multiplayer_authority(), points, is_kill, at, melee)


## Rugido del élite: los zombis cercanos van más rápido un rato.
func roar(at: Vector3, radius: float) -> void:
	for zombie in _alive:
		if zombie.global_position.distance_to(at) < radius:
			zombie.hasten(8.0)
	horde.hasten(at, radius, 8.0)
	roar_fx.rpc(at)


func _respawn_point() -> Vector3:
	for player in players():
		if player.is_alive():
			return player.global_position + Vector3(randf_range(-2, 2), 0.5, randf_range(-2, 2))
	return Vector3(0, 1, 0)


# --- Sincronización de zombis (host -> clientes) --------------------------

func _send_sync() -> void:
	if multiplayer.get_peers().is_empty() or _alive.is_empty():
		return
	var ids := PackedInt32Array()
	var data := PackedFloat32Array()
	for zombie in _alive:
		ids.append(zombie.zid)
		var p := zombie.global_position
		data.append_array([p.x, p.y, p.z, zombie.yaw, zombie.anim, zombie.rise, zombie._anim_speed, zombie.health])
	_sync_zombies.rpc(ids, data)


@rpc("authority", "call_remote", "unreliable_ordered")
func _sync_zombies(ids: PackedInt32Array, data: PackedFloat32Array) -> void:
	for i in ids.size():
		var zombie: Zombie = zombies.get(ids[i])
		if zombie and zombie.is_alive():
			var o := i * 8
			zombie.net_update(Vector3(data[o], data[o + 1], data[o + 2]), data[o + 3], int(data[o + 4]), data[o + 5], data[o + 6])
			zombie.health = data[o + 7]


# --- Fin de partida -------------------------------------------------------

## Un jugador ha caído, se ha levantado o ha muerto: el host mira si queda alguien en pie.
@rpc("any_peer", "call_local", "reliable")
func report_player_state() -> void:
	if multiplayer.is_server():
		_check_over = true


func _check_game_over() -> void:
	if phase == Phase.GAME_OVER or players().is_empty():
		return
	for player in players():
		if player.is_alive():
			return
	phase = Phase.GAME_OVER
	_game_over.rpc(round_number)


@rpc("authority", "call_local", "reliable")
func _game_over(r: int) -> void:
	phase = Phase.GAME_OVER
	Game.current.show_game_over(r)


# --- Corriente y potenciadores --------------------------------------------

@rpc("authority", "call_local", "reliable")
func set_power(on: bool) -> void:
	power_on = on
	Events.power_changed.emit(on)
	if on:
		Events.announce.emit("LA CORRIENTE HA VUELTO", Color(0.85, 0.75, 0.4))


func _spawn_power_up(at: Vector3) -> void:
	var total := 0.0
	for data in power_ups:
		total += data.weight
	var roll := randf() * total
	var index := 0
	for i in power_ups.size():
		roll -= power_ups[i].weight
		if roll <= 0.0:
			index = i
			break
	_create_power_up.rpc(_next_power_up, index, at + Vector3(0, 0.9, 0))
	_next_power_up += 1


@rpc("authority", "call_local", "reliable")
func _create_power_up(id: int, index: int, at: Vector3) -> void:
	var node := power_up_scene.instantiate() as PowerUp
	node.name = "P%d" % id
	node.data = power_ups[index]
	power_up_root.add_child(node, true)
	node.global_position = at


func _check_power_ups() -> void:
	for node in power_up_root.get_children():
		var power_up := node as PowerUp
		if power_up == null or power_up.taken:
			continue
		for player in players():
			if player.is_alive() and player.global_position.distance_to(power_up.global_position) < 1.4:
				power_up.taken = true
				_take_power_up.rpc(String(power_up.name), String(player.name))
				break


@rpc("authority", "call_local", "reliable")
func _take_power_up(node_name: String, player_name: String) -> void:
	var power_up := power_up_root.get_node_or_null(node_name) as PowerUp
	if power_up == null:
		return
	var data := power_up.data
	power_up.queue_free()
	Events.announce.emit(data.display_name.to_upper(), data.color)
	match data.kind:
		PowerUpData.Kind.MAX_AMMO:
			for player in players():
				if player.is_local():
					player.refill_all_ammo()
		PowerUpData.Kind.INSTA_KILL:
			insta_kill = data.duration
		PowerUpData.Kind.DOUBLE_POINTS:
			double_points = data.duration
		PowerUpData.Kind.FIRE_SALE:
			fire_sale = data.duration
		PowerUpData.Kind.NUKE:
			Events.camera_shake_requested.emit(0.6, 0.6)
			Game.current.flash_screen(Color(1, 0.7, 0.4))
			if multiplayer.is_server():
				horde.kill_all()
				for player in players():
					player.add_points.rpc_id(player.get_multiplayer_authority(), 400)
		PowerUpData.Kind.CARPENTER:
			if multiplayer.is_server():
				for barricade in get_tree().get_nodes_in_group(&"barricades"):
					(barricade as Barricade).repair_all()
				for player in players():
					player.add_points.rpc_id(player.get_multiplayer_authority(), 200)
	Events.team_effects_changed.emit()


# --- Avisos y efectos para todos ------------------------------------------

## Marca en el suelo de un ataque que viene (0 = círculo, 1 = línea).
@rpc("authority", "call_local", "reliable")
func telegraph(kind: int, at: Vector3, dir: Vector3, size: float, duration: float) -> void:
	var node := telegraph_scene.instantiate() as Telegraph
	Game.current.fx_root.add_child(node)
	node.show_warning(kind, at, dir, size, duration)


@rpc("authority", "call_local", "unreliable")
func shockwave_fx(at: Vector3, radius: float) -> void:
	var node := shockwave_scene.instantiate() as Shockwave
	Game.current.fx_root.add_child(node)
	node.play(at, radius)
	Game.current.gore.dust(at, 24)


@rpc("authority", "call_local", "unreliable")
func explosion_fx(at: Vector3, radius: float) -> void:
	Game.current.explode(at, radius)


@rpc("authority", "call_local", "unreliable")
func roar_fx(at: Vector3) -> void:
	Events.camera_shake_requested.emit(0.3, 0.5)
	Game.current.gore.dust(at, 10)


## Host: el jefe llama a sus esbirros.
func summon(at: Vector3, count: int) -> void:
	for i in count:
		var offset := Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
		var type_i := randi() % zombie_types.size()
		var type := zombie_types[type_i]
		horde.spawn(type_i, at + offset, round_health(round_number) * 0.7, randf_range(type.run_speed.x, type.run_speed.y), -1)


func open_zones(zones: PackedStringArray) -> void:
	for zone in zones:
		_zones[zone] = true

class_name ZombieHorde
extends Node
## La horda: TODOS los zombis normales (hasta miles) sin un nodo por zombi. Cada zombi es una fila en unas tablas
## (posición, vida, estado, animación...) y este nodo los actualiza en un solo bucle. Los élites y el jefe siguen
## siendo nodos (Zombie/Boss): son pocos y tienen habilidades.
##
## - Caminos: el campo de rumbos de ZombieNav (uno para todos), y directo en los últimos metros.
## - Separación: rejilla espacial (listas enlazadas en arrays), cada zombi al pensar.
## - Balas: `raycast()` recorre la rejilla (sin cuerpos de física). Área: `query_circle()`.
## - Dibujo: ZombieRenderer lee las tablas directamente.
##
## RED: el host simula. Altas, muertes y golpes viajan en lotes por frame (`_spawn_batch`, `_death_batch`,
## `_hit_batch`); las posiciones en paquetes comprimidos de 11 bytes por zombi (`_sync_batch`). Cada hueco lleva una
## "generación" para que un golpe que llega tarde no le dé al zombi que ha ocupado ese hueco después.

enum State { FREE, RISING, TO_BARRICADE, TEARING, CLIMBING, CHASE, ATTACK, STAGGER, DYING }

@export var director: RoundDirector
@export var capacity := 2600
## Cada cuánto piensa cada zombi (objetivo, rumbo, separación). Repartido entre frames.
@export var think_interval := 0.2
## Giro máximo (grados/s): no se dan la vuelta en seco, así se forman trenes y se les puede "entrenar".
@export var turn_rate := 260.0
## En los últimos metros van directos al jugador y aceleran.
@export var direct_distance := 5.0
@export var lunge_distance := 3.0
@export var lunge_multiplier := 1.3
@export var tear_time := 1.1
@export var rise_time := 1.3
@export var corpse_time := 2.0
@export var climb_time := 0.9
## Celdas del campo de rumbos que se calculan por frame (más = se actualiza antes, cuesta más).
@export var flow_budget := 900
## Zombis por paquete de posiciones (cada uno ~11 bytes).
@export var sync_chunk := 110
@export var sync_interval := 0.1

# --- Tablas (una entrada por hueco) ---
var state := PackedByteArray()
var type_index := PackedByteArray()
var gen := PackedInt32Array()
var px := PackedFloat32Array()
var py := PackedFloat32Array()
var pz := PackedFloat32Array()
var yaw := PackedFloat32Array()
var hx := PackedFloat32Array() ## rumbo actual (con giro limitado)
var hz := PackedFloat32Array()
var speed := PackedFloat32Array()
var move_scale := PackedFloat32Array()
var health := PackedFloat32Array()
var push_x := PackedFloat32Array()
var push_z := PackedFloat32Array()
var knock_x := PackedFloat32Array()
var knock_z := PackedFloat32Array()
var anim := PackedByteArray()
var anim_t0 := PackedFloat32Array() ## el tiempo de la animación es (ahora - t0) * anim_speed
var anim_speed := PackedFloat32Array()
var prev_anim := PackedByteArray()
var prev_t0 := PackedFloat32Array()
var prev_speed := PackedFloat32Array()
var switch_t := PackedFloat32Array()
var state_t0 := PackedFloat32Array()
var think_at := PackedFloat32Array()
var flash_until := PackedFloat32Array()
var burn_until := PackedFloat32Array()
var burn_dps := PackedFloat32Array()
var haste_until := PackedFloat32Array()
var dead_at := PackedFloat32Array()
var barricade := PackedInt32Array()
var aux_x := PackedFloat32Array() ## desde dónde salta la ventana
var aux_z := PackedFloat32Array()
var hit_done := PackedByteArray()
var net_x := PackedFloat32Array() ## clientes: posición recibida
var net_z := PackedFloat32Array()
var burn_killer: Array[String] = []

## Huecos ocupados (vivos y cadáveres) y dónde está cada uno en esa lista.
var active := PackedInt32Array()
var _slot_pos := PackedInt32Array()
var _free := PackedInt32Array()
## Vivos (los cadáveres no cuentan).
var count := 0
## Tiempo de juego (s): las animaciones y temporizadores se calculan con él (sin escribir cada frame).
var now := 0.0

var _types: Array[ZombieType] = []
var _barricades: Array[Barricade] = []
var _anim_walk := 0
var _anim_run := 0
var _anim_sprint := 0
var _anim_idle := 0
var _anim_attack := 0
var _anim_tear := 0
var _anim_hit := 0
var _anim_death := 0
var _sync_timer := 0.0
var _sync_cursor := 0
var _spawn_out := {}
var _death_out := {}
var _hit_out := {}
# rejilla espacial (listas enlazadas)
var _grid_head := PackedInt32Array()
var _grid_next := PackedInt32Array()
var _grid_w := 0
var _grid_h := 0
var _grid_origin := Vector2.ZERO
const GRID := 1.5


func _ready() -> void:
	_resize(capacity)
	_anim_walk = ZombieType.anim_index(&"walk")
	_anim_run = ZombieType.anim_index(&"run")
	_anim_sprint = ZombieType.anim_index(&"sprint")
	_anim_idle = ZombieType.anim_index(&"idle")
	_anim_attack = ZombieType.anim_index(&"attack")
	_anim_tear = ZombieType.anim_index(&"tear")
	_anim_hit = ZombieType.anim_index(&"hit")
	_anim_death = ZombieType.anim_index(&"death")
	_clear_outbox()


func _resize(n: int) -> void:
	for name: StringName in [&"state", &"type_index", &"anim", &"prev_anim", &"hit_done"]:
		var a: PackedByteArray = get(name)
		a.resize(n)
		a.fill(0)
		set(name, a)
	for name: StringName in [&"gen", &"barricade", &"_slot_pos"]:
		var a: PackedInt32Array = get(name)
		a.resize(n)
		a.fill(0)
		set(name, a)
	for name: StringName in [&"px", &"py", &"pz", &"yaw", &"hx", &"hz", &"speed", &"move_scale", &"health", &"push_x", &"push_z",
			&"knock_x", &"knock_z", &"anim_t0", &"anim_speed", &"prev_t0", &"prev_speed", &"switch_t", &"state_t0", &"think_at",
			&"flash_until", &"burn_until", &"burn_dps", &"haste_until", &"dead_at", &"aux_x", &"aux_z", &"net_x", &"net_z"]:
		var a: PackedFloat32Array = get(name)
		a.resize(n)
		a.fill(0.0)
		set(name, a)
	burn_killer.resize(n)
	burn_killer.fill("")
	_free.clear()
	for i in range(n - 1, -1, -1):
		_free.append(i)
	active.clear()
	_grid_next.resize(n)


## Tipos de zombi (el índice viaja por red) y barricadas (por orden de ruta, igual en todos los peers).
func setup(types: Array[ZombieType], map: GameMap) -> void:
	_types = types
	_barricades.clear()
	var list := get_tree().get_nodes_in_group(&"barricades")
	list.sort_custom(func(a: Node, b: Node) -> bool: return String(a.get_path()) < String(b.get_path()))
	for b in list:
		_barricades.append(b as Barricade)
	var rect := map.nav_rect
	_grid_origin = rect.position
	_grid_w = ceili(rect.size.x / GRID)
	_grid_h = ceili(rect.size.y / GRID)
	_grid_head.resize(_grid_w * _grid_h)


func type_of(i: int) -> ZombieType:
	return _types[type_index[i]]


func is_alive(i: int) -> bool:
	return state[i] != State.FREE and state[i] != State.DYING


func position_of(i: int) -> Vector3:
	return Vector3(px[i], py[i], pz[i])


func anim_time(i: int) -> float:
	return (now - anim_t0[i]) * anim_speed[i]


func prev_time(i: int) -> float:
	return (now - prev_t0[i]) * prev_speed[i]


# --- Altas (host decide, todos crean) -------------------------------------

## Host: saca un zombi. `barricade_index` = índice en las barricadas (-1 = sale del suelo).
func spawn(type_i: int, at: Vector3, hp: float, spd: float, barricade_index: int) -> void:
	if _free.is_empty():
		return
	var slot := _free[_free.size() - 1]
	var g := gen[slot] + 1
	# (guardados en una variable con tipo se modifican en su sitio; con `as` se modificaría una copia)
	var o_slot: PackedInt32Array = _spawn_out.slot
	var o_gen: PackedInt32Array = _spawn_out.gen
	var o_type: PackedByteArray = _spawn_out.type
	var o_x: PackedFloat32Array = _spawn_out.x
	var o_z: PackedFloat32Array = _spawn_out.z
	var o_hp: PackedFloat32Array = _spawn_out.hp
	var o_speed: PackedFloat32Array = _spawn_out.speed
	var o_bar: PackedInt32Array = _spawn_out.bar
	o_slot.append(slot)
	o_gen.append(g)
	o_type.append(type_i)
	o_x.append(at.x)
	o_z.append(at.z)
	o_hp.append(hp)
	o_speed.append(spd)
	o_bar.append(barricade_index)
	_create(slot, g, type_i, at.x, at.z, hp, spd, barricade_index)


func _create(slot: int, g: int, type_i: int, x: float, z: float, hp: float, spd: float, barricade_index: int) -> void:
	if state[slot] != State.FREE:
		_release(slot)
	var free_at := _free.rfind(slot)
	if free_at >= 0:
		_free.remove_at(free_at)
	gen[slot] = g
	type_index[slot] = type_i
	barricade[slot] = barricade_index
	if barricade_index >= 0 and barricade_index < _barricades.size():
		var outside := _barricades[barricade_index].outside.global_position
		x = outside.x
		z = outside.z
		_set_state(slot, State.TO_BARRICADE)
	else:
		_set_state(slot, State.RISING)
		if Game.current:
			Game.current.gore.dirt(Vector3(x, 0.0, z), 6)
	px[slot] = x
	py[slot] = 0.0
	pz[slot] = z
	net_x[slot] = x
	net_z[slot] = z
	var a := randf() * TAU
	yaw[slot] = a
	hx[slot] = sin(a)
	hz[slot] = cos(a)
	speed[slot] = spd
	move_scale[slot] = 0.0
	health[slot] = hp
	push_x[slot] = 0.0
	push_z[slot] = 0.0
	knock_x[slot] = 0.0
	knock_z[slot] = 0.0
	flash_until[slot] = 0.0
	burn_until[slot] = 0.0
	burn_dps[slot] = 0.0
	haste_until[slot] = 0.0
	think_at[slot] = now + randf() * think_interval
	anim[slot] = _anim_idle
	anim_t0[slot] = now
	anim_speed[slot] = 1.0
	prev_anim[slot] = _anim_idle
	prev_t0[slot] = now
	prev_speed[slot] = 1.0
	switch_t[slot] = now - 1.0
	_slot_pos[slot] = active.size()
	active.append(slot)
	count += 1


func _release(slot: int) -> void:
	if state[slot] != State.FREE and state[slot] != State.DYING:
		count -= 1
	state[slot] = State.FREE
	var at := _slot_pos[slot]
	var last := active[active.size() - 1]
	active[at] = last
	_slot_pos[last] = at
	active.remove_at(active.size() - 1)
	_free.append(slot)


func _set_state(i: int, s: State) -> void:
	state[i] = s
	state_t0[i] = now
	hit_done[i] = 0


func _set_anim(i: int, a: int, spd: float) -> void:
	if anim[i] == a:
		if absf(anim_speed[i] - spd) > 0.05:
			# cambia la velocidad sin saltar de fotograma
			var t := anim_time(i)
			anim_speed[i] = spd
			anim_t0[i] = now - t / maxf(spd, 0.001)
		return
	prev_anim[i] = anim[i]
	prev_t0[i] = anim_t0[i]
	prev_speed[i] = anim_speed[i]
	switch_t[i] = now
	anim[i] = a
	anim_t0[i] = now
	anim_speed[i] = spd


# --- Simulación -------------------------------------------------------------

func _physics_process(delta: float) -> void:
	now += delta
	if multiplayer.is_server():
		_simulate(delta)
		_flush_outbox()
		_sync_timer -= delta
		if _sync_timer <= 0.0:
			_sync_timer = sync_interval
			_send_sync()
	else:
		_follow_net(delta)
		_build_grid() # los clientes también la usan para sus disparos
	_cleanup_corpses()


func _cleanup_corpses() -> void:
	var k := active.size() - 1
	while k >= 0:
		var i := active[k]
		if state[i] == State.DYING and now - dead_at[i] > corpse_time + 0.6:
			_release(i)
		k -= 1


func _simulate(delta: float) -> void:
	var players := director.players()
	var targets: Array[Vector3] = []
	for p in players:
		if p.is_alive():
			targets.append(p.global_position)
	var nav := director.nav
	if nav.flow_step(flow_budget):
		nav.flow_start(targets)
	_build_grid()
	var turn := deg_to_rad(turn_rate)
	for k in active.size():
		var i := active[k]
		var st := state[i]
		if st == State.DYING:
			continue
		if burn_until[i] > now and burn_dps[i] > 0.0:
			health[i] -= burn_dps[i] * delta
			if health[i] <= 0.0:
				_kill(i, burn_killer[i], Zombie.HIT_FIRE, false, Vector3.UP)
				continue
		if now >= think_at[i]:
			think_at[i] = now + think_interval
			_think(i, players, targets)
			st = state[i]
		match st:
			State.CHASE, State.TO_BARRICADE:
				_move(i, delta, turn, nav)
			State.CLIMBING:
				var t := minf(1.0, (now - state_t0[i]) / climb_time)
				var inside := _barricades[barricade[i]].inside.global_position
				px[i] = lerpf(aux_x[i], inside.x, t)
				pz[i] = lerpf(aux_z[i], inside.z, t)
				py[i] = sin(t * PI) * 0.6
				if t >= 1.0:
					py[i] = 0.0
					barricade[i] = -1
					_set_state(i, State.CHASE)
			State.ATTACK:
				_attack_tick(i, players)
			_:
				# empujones y separación aunque esté quieto
				_slide(i, (knock_x[i] + push_x[i]) * delta, (knock_z[i] + push_z[i]) * delta, nav)
		knock_x[i] *= 0.8
		knock_z[i] *= 0.8


## Pensar (cada `think_interval`): estado, objetivo, rumbo, separación y animación.
func _think(i: int, players: Array[Player], targets: Array[Vector3]) -> void:
	var type := _types[type_index[i]]
	var st := state[i]
	var t := now - state_t0[i]
	match st:
		State.RISING:
			_set_anim(i, _anim_idle, 1.0)
			if t >= rise_time:
				_set_state(i, State.CHASE)
			return
		State.TO_BARRICADE:
			var outside := _barricades[barricade[i]].outside.global_position
			var dx := outside.x - px[i]
			var dz := outside.z - pz[i]
			var d := sqrt(dx * dx + dz * dz)
			if d < 0.5:
				_set_state(i, State.TEARING)
				return
			_aim(i, dx / d, dz / d, 1.0)
			_set_anim(i, _anim_walk, _stride_speed(i, _anim_walk, speed[i]))
			return
		State.TEARING:
			var b := _barricades[barricade[i]]
			var inside := b.inside.global_position
			yaw[i] = atan2(inside.x - px[i], inside.z - pz[i])
			_set_anim(i, _anim_tear, 1.0)
			if b.planks <= 0:
				aux_x[i] = px[i]
				aux_z[i] = pz[i]
				_set_anim(i, _anim_walk, 1.0)
				_set_state(i, State.CLIMBING)
			elif t > tear_time:
				state_t0[i] = now
				b.tear()
			return
		State.STAGGER:
			if t > 0.35:
				_set_state(i, State.CHASE)
			return
		State.ATTACK:
			return
	# perseguir: jugador vivo más cercano
	var best := -1
	var best_d := INF
	for j in targets.size():
		var d := Vector2(targets[j].x - px[i], targets[j].z - pz[i]).length_squared()
		if d < best_d:
			best_d = d
			best = j
	if best < 0:
		move_scale[i] = 0.0
		_set_anim(i, _anim_idle, 1.0)
		return
	var dist := sqrt(best_d)
	var to := targets[best]
	if dist < type.attack_range * type.scale:
		yaw[i] = atan2(to.x - px[i], to.z - pz[i])
		_set_state(i, State.ATTACK)
		_set_anim(i, _anim_attack, type.anim_length(_anim_attack) / type.attack_time)
		return
	var dir := Vector2.ZERO
	if dist < direct_distance:
		dir = Vector2(to.x - px[i], to.z - pz[i]) / dist
	else:
		dir = director.nav.flow_dir(px[i], pz[i])
		if dir == Vector2.ZERO:
			dir = Vector2(to.x - px[i], to.z - pz[i]) / dist
	var lunge := lunge_multiplier if dist < lunge_distance else 1.0
	_aim(i, dir.x, dir.y, lunge)
	_separate(i, players)
	var real := speed[i] * lunge * (1.35 if haste_until[i] > now else 1.0)
	var a := _anim_sprint if speed[i] > 4.5 else (_anim_run if speed[i] > 2.4 else _anim_walk)
	_set_anim(i, a, _stride_speed(i, a, real))


func _stride_speed(i: int, a: int, real: float) -> float:
	return clampf(real / _types[type_index[i]].stride(a), 0.3, 3.0)


## Quiere ir en la dirección (dx, dz); el rumbo real gira hacia ella poco a poco (en _move).
func _aim(i: int, dx: float, dz: float, scale: float) -> void:
	aux_x[i] = dx
	aux_z[i] = dz
	move_scale[i] = scale


func _move(i: int, delta: float, turn: float, nav: ZombieNav) -> void:
	# girar el rumbo hacia el deseado sin pasar de turn_rate
	var want := atan2(aux_x[i], aux_z[i])
	var have := atan2(hx[i], hz[i])
	var step := clampf(wrapf(want - have, -PI, PI), -turn * delta, turn * delta)
	have += step
	var sx := sin(have)
	var sz := cos(have)
	hx[i] = sx
	hz[i] = sz
	yaw[i] = have
	var v := speed[i] * move_scale[i] * (1.35 if haste_until[i] > now else 1.0)
	_slide(i, (sx * v + push_x[i] + knock_x[i]) * delta, (sz * v + push_z[i] + knock_z[i]) * delta, nav)


## Avanza sobre la rejilla de caminos: si choca con una casilla bloqueada, resbala por el eje libre.
func _slide(i: int, dx: float, dz: float, nav: ZombieNav) -> void:
	if dx == 0.0 and dz == 0.0:
		return
	var x := px[i]
	var z := pz[i]
	if nav.is_free(Vector3(x + dx, 0, z + dz)) or not nav.is_free(Vector3(x, 0, z)):
		px[i] = x + dx
		pz[i] = z + dz
	elif nav.is_free(Vector3(x + dx, 0, z)):
		px[i] = x + dx
	elif nav.is_free(Vector3(x, 0, z + dz)):
		pz[i] = z + dz


func _attack_tick(i: int, players: Array[Player]) -> void:
	var type := _types[type_index[i]]
	var t := (now - state_t0[i]) / type.attack_time
	if hit_done[i] == 0 and t >= type.attack_hit:
		hit_done[i] = 1
		var reach := type.attack_range * type.scale + 0.5
		for p in players:
			if p.is_alive() and Vector2(p.global_position.x - px[i], p.global_position.z - pz[i]).length() < reach:
				p.take_damage.rpc_id(p.get_multiplayer_authority(), type.damage * director.zombie_damage_scale(), position_of(i), false)
				break
	if t >= 1.0:
		_set_state(i, State.CHASE)
		think_at[i] = now


# --- Separación (rejilla espacial) ------------------------------------------

func _build_grid() -> void:
	_grid_head.fill(-1)
	for k in active.size():
		var i := active[k]
		if state[i] == State.DYING:
			continue
		var c := _cell_of(px[i], pz[i])
		if c >= 0:
			_grid_next[i] = _grid_head[c]
			_grid_head[c] = i


func _cell_of(x: float, z: float) -> int:
	var cx := floori((x - _grid_origin.x) / GRID)
	var cz := floori((z - _grid_origin.y) / GRID)
	if cx < 0 or cz < 0 or cx >= _grid_w or cz >= _grid_h:
		return -1
	return cz * _grid_w + cx


func _separate(i: int, players: Array[Player]) -> void:
	var x := px[i]
	var z := pz[i]
	var r := _types[type_index[i]].radius * _types[type_index[i]].scale
	var sx := 0.0
	var sz := 0.0
	var cx := floori((x - _grid_origin.x) / GRID)
	var cz := floori((z - _grid_origin.y) / GRID)
	for gz in range(maxi(0, cz - 1), mini(_grid_h, cz + 2)):
		for gx in range(maxi(0, cx - 1), mini(_grid_w, cx + 2)):
			var j := _grid_head[gz * _grid_w + gx]
			while j >= 0:
				if j != i:
					var dx := x - px[j]
					var dz := z - pz[j]
					var d2 := dx * dx + dz * dz
					var reach := (r + 0.35) * 1.1
					if d2 < reach * reach and d2 > 0.0001:
						var d := sqrt(d2)
						sx += dx / d * (reach - d)
						sz += dz / d * (reach - d)
				j = _grid_next[j]
	for p in players:
		var dx := x - p.global_position.x
		var dz := z - p.global_position.z
		var d2 := dx * dx + dz * dz
		var reach := r + 0.4
		if d2 < reach * reach and d2 > 0.0001:
			var d := sqrt(d2)
			sx += dx / d * (reach - d) * 2.0
			sz += dz / d * (reach - d) * 2.0
	push_x[i] = sx * 5.0
	push_z[i] = sz * 5.0


# --- Consultas (balas, cuchillo, explosiones) -------------------------------

## Zombis vivos dentro de un círculo (en el suelo).
func query_circle(center: Vector3, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var c0x := floori((center.x - radius - _grid_origin.x) / GRID)
	var c1x := floori((center.x + radius - _grid_origin.x) / GRID)
	var c0z := floori((center.z - radius - _grid_origin.y) / GRID)
	var c1z := floori((center.z + radius - _grid_origin.y) / GRID)
	for gz in range(maxi(0, c0z), mini(_grid_h, c1z + 1)):
		for gx in range(maxi(0, c0x), mini(_grid_w, c1x + 1)):
			var j := _grid_head[gz * _grid_w + gx]
			while j >= 0:
				if is_alive(j) and Vector2(px[j] - center.x, pz[j] - center.z).length() < radius + _types[type_index[j]].radius:
					out.append(j)
				j = _grid_next[j]
	return out


## La bala desde `origin` en dirección `dir` (horizontal) hasta `max_dist`: el zombi más cercano que toca
## (sin contar `skip`). Devuelve [hueco, distancia] o [-1, max_dist].
func raycast(origin: Vector3, dir: Vector3, max_dist: float, skip: PackedInt32Array) -> Array:
	var best := -1
	var best_t := max_dist
	var ox := origin.x
	var oz := origin.z
	var d := Vector2(dir.x, dir.z).normalized()
	# solo los zombis de las celdas cercanas a la línea
	var candidates := query_circle(origin + Vector3(d.x, 0, d.y) * max_dist * 0.5, max_dist * 0.5 + 1.0)
	for i in candidates:
		if skip.has(i):
			continue
		var type := _types[type_index[i]]
		var r := type.radius * type.scale + 0.1
		var rx := px[i] - ox
		var rz := pz[i] - oz
		var t := rx * d.x + rz * d.y
		if t < 0.0 or t > best_t:
			continue
		var cx := rx - d.x * t
		var cz := rz - d.y * t
		if cx * cx + cz * cz < r * r and origin.y < py[i] + 2.0 * type.scale:
			best_t = t
			best = i
	return [best, best_t]


# --- Golpes y muertes ---------------------------------------------------------

## Golpe desde cualquier peer (el que dispara). Se aplica en el host.
func request_hit(i: int, amount: float, killer: String, dir: Vector3, knockback: float, flags: int) -> void:
	if not is_alive(i):
		return
	if multiplayer.is_server():
		_apply_hit(i, gen[i], amount, killer, dir, knockback, flags)
	else:
		flash_until[i] = now + 0.12
		_hit_remote.rpc_id(1, i, gen[i], amount, killer, dir, knockback, flags)


@rpc("any_peer", "call_remote", "reliable")
func _hit_remote(i: int, g: int, amount: float, killer: String, dir: Vector3, knockback: float, flags: int) -> void:
	if multiplayer.is_server():
		_apply_hit(i, g, amount, killer, dir, knockback, flags)


func _apply_hit(i: int, g: int, amount: float, killer: String, dir: Vector3, knockback: float, flags: int) -> void:
	if gen[i] != g or not is_alive(i):
		return
	if director.insta_kill > 0.0:
		amount = health[i]
	health[i] -= amount
	if flags & Zombie.HIT_FIRE:
		burn_until[i] = now + 3.0
		burn_dps[i] = maxf(burn_dps[i], amount * 0.4)
		burn_killer[i] = killer
	knock_x[i] += dir.x * knockback * 3.0
	knock_z[i] += dir.z * knockback * 3.0
	_queue_hit(i, dir, flags)
	if health[i] <= 0.0:
		_kill(i, killer, flags, amount > _types[type_index[i]].health_multiplier * director.round_health(director.round_number) * 0.9 and flags & Zombie.HIT_BULLET, dir)
		return
	if flags & (Zombie.HIT_BULLET | Zombie.HIT_MELEE) and killer != "":
		director.award(killer, 10, false)
	if state[i] == State.CHASE and amount > health[i] * 0.6:
		_set_state(i, State.STAGGER)
		_set_anim(i, _anim_hit, 1.0)


func _kill(i: int, killer: String, flags: int, overkill: bool, dir: Vector3) -> void:
	var gib := bool(flags & Zombie.HIT_EXPLOSION) or overkill
	director.horde_killed(position_of(i), _types[type_index[i]], killer, flags)
	_queue_death(i, gib, dir)


## Host: mata a todos (Purga). Sin puntos por cada uno.
func kill_all() -> void:
	for k in range(active.size() - 1, -1, -1):
		var i := active[k]
		if is_alive(i):
			_queue_death(i, false, Vector3.UP)


## Host: los zombis cerca de `at` van más rápido un rato (rugido del élite).
func hasten(at: Vector3, radius: float, seconds: float) -> void:
	for i in query_circle(at, radius):
		haste_until[i] = now + seconds


# --- Lotes de red -------------------------------------------------------------

func _clear_outbox() -> void:
	_spawn_out = {"slot": PackedInt32Array(), "gen": PackedInt32Array(), "type": PackedByteArray(), "x": PackedFloat32Array(),
		"z": PackedFloat32Array(), "hp": PackedFloat32Array(), "speed": PackedFloat32Array(), "bar": PackedInt32Array()}
	_death_out = {"slot": PackedInt32Array(), "gib": PackedByteArray(), "dir": PackedFloat32Array()}
	_hit_out = {"slot": PackedInt32Array(), "dir": PackedFloat32Array(), "flags": PackedByteArray()}


func _queue_death(i: int, gib: bool, dir: Vector3) -> void:
	var d_slot: PackedInt32Array = _death_out.slot
	var d_gib: PackedByteArray = _death_out.gib
	var d_dir: PackedFloat32Array = _death_out.dir
	d_slot.append(i)
	d_gib.append(1 if gib else 0)
	d_dir.append_array([dir.x, dir.z])
	_die(i, gib, dir.x, dir.z)


func _queue_hit(i: int, dir: Vector3, flags: int) -> void:
	var h_slot: PackedInt32Array = _hit_out.slot
	var h_dir: PackedFloat32Array = _hit_out.dir
	var h_flags: PackedByteArray = _hit_out.flags
	h_slot.append(i)
	h_dir.append_array([dir.x, dir.z])
	h_flags.append(flags & 255)
	_hit_fx(i, dir.x, dir.z, flags)


func _flush_outbox() -> void:
	var peers := not multiplayer.get_peers().is_empty()
	var s: Dictionary = _spawn_out
	if peers and not (s.slot as PackedInt32Array).is_empty():
		_spawn_batch.rpc(s.slot, s.gen, s.type, s.x, s.z, s.hp, s.speed, s.bar)
	var d: Dictionary = _death_out
	if peers and not (d.slot as PackedInt32Array).is_empty():
		_death_batch.rpc(d.slot, d.gib, d.dir)
	var h: Dictionary = _hit_out
	if peers and not (h.slot as PackedInt32Array).is_empty():
		_hit_batch.rpc(h.slot, h.dir, h.flags)
	_clear_outbox()


@rpc("authority", "call_remote", "reliable")
func _spawn_batch(slots: PackedInt32Array, gens: PackedInt32Array, types: PackedByteArray, xs: PackedFloat32Array,
		zs: PackedFloat32Array, hps: PackedFloat32Array, speeds: PackedFloat32Array, bars: PackedInt32Array) -> void:
	for n in slots.size():
		_create(slots[n], gens[n], types[n], xs[n], zs[n], hps[n], speeds[n], bars[n])


@rpc("authority", "call_remote", "reliable")
func _death_batch(slots: PackedInt32Array, gibs: PackedByteArray, dirs: PackedFloat32Array) -> void:
	for n in slots.size():
		if is_alive(slots[n]):
			_die(slots[n], gibs[n] == 1, dirs[n * 2], dirs[n * 2 + 1])


@rpc("authority", "call_remote", "unreliable")
func _hit_batch(slots: PackedInt32Array, dirs: PackedFloat32Array, flags: PackedByteArray) -> void:
	for n in slots.size():
		if is_alive(slots[n]):
			_hit_fx(slots[n], dirs[n * 2], dirs[n * 2 + 1], flags[n])


## En todos: efectos de un golpe.
func _hit_fx(i: int, dx: float, dz: float, flags: int) -> void:
	flash_until[i] = now + 0.12
	if flags & Zombie.HIT_FIRE:
		burn_until[i] = now + 3.0
	var type := _types[type_index[i]]
	Game.current.gore.spray(Vector3(px[i], py[i] + 1.1 * type.scale, pz[i]), Vector3(dx, 0.3, dz), 14 if flags & Zombie.HIT_CRIT else 6, 0)


## En todos: muere (cadáver unos segundos y se deshace).
func _die(i: int, gib: bool, dx: float, dz: float) -> void:
	count -= 1
	state[i] = State.DYING
	dead_at[i] = now - (corpse_time if gib else 0.0)
	_set_anim(i, _anim_death, 1.0)
	var type := _types[type_index[i]]
	var at := Vector3(px[i], py[i] + 1.0 * type.scale, pz[i])
	Game.current.gore.spray(at, Vector3(dx, 0.5, dz), 26 if gib else 12, 8 if gib else 1)
	Game.current.gore.pool(Vector3(px[i], py[i], pz[i]), 1.0 * type.scale)


## Opacidad para dibujar (los cadáveres se deshacen al final).
func alpha_of(i: int) -> float:
	if state[i] != State.DYING:
		return 1.0
	return clampf(1.0 - (now - dead_at[i] - corpse_time) / 0.6, 0.0, 1.0)


func rise_of(i: int) -> float:
	return clampf(1.0 - (now - state_t0[i]) / rise_time, 0.0, 1.0) if state[i] == State.RISING else 0.0


# --- Posiciones (host -> clientes) --------------------------------------------
## 11 bytes por zombi: hueco (2), x (2), z (2), giro (1), animación (1), velocidad de animación (1), hundido (1),
## arde (1). En paquetes de `sync_chunk` zombis.

func _send_sync() -> void:
	if multiplayer.get_peers().is_empty() or active.is_empty():
		return
	var n := 0
	var data := PackedByteArray()
	for k in active.size():
		var i := active[k]
		if not is_alive(i):
			continue
		var o := data.size()
		data.resize(o + 11)
		data.encode_u16(o, i)
		data.encode_s16(o + 2, clampi(roundi(px[i] * 200.0), -32767, 32767))
		data.encode_s16(o + 4, clampi(roundi(pz[i] * 200.0), -32767, 32767))
		data.encode_u8(o + 6, roundi(fposmod(yaw[i], TAU) / TAU * 255.0))
		data.encode_u8(o + 7, anim[i])
		data.encode_u8(o + 8, clampi(roundi(anim_speed[i] * 40.0), 0, 255))
		data.encode_u8(o + 9, roundi(rise_of(i) * 255.0))
		data.encode_u8(o + 10, 1 if burn_until[i] > now else 0)
		n += 1
		if n >= sync_chunk:
			_sync_batch.rpc(data)
			data = PackedByteArray()
			n = 0
	if n > 0:
		_sync_batch.rpc(data)


@rpc("authority", "call_remote", "unreliable_ordered")
func _sync_batch(data: PackedByteArray) -> void:
	for o in range(0, data.size(), 11):
		var i := data.decode_u16(o)
		if not is_alive(i):
			continue
		net_x[i] = data.decode_s16(o + 2) / 200.0
		net_z[i] = data.decode_s16(o + 4) / 200.0
		yaw[i] = data.decode_u8(o + 6) / 255.0 * TAU
		_set_anim(i, data.decode_u8(o + 7), data.decode_u8(o + 8) / 40.0)
		var rise := data.decode_u8(o + 9) / 255.0
		if rise > 0.0:
			state_t0[i] = now - (1.0 - rise) * rise_time
			state[i] = State.RISING
		elif state[i] == State.RISING:
			state[i] = State.CHASE
		if data.decode_u8(o + 10) == 1:
			burn_until[i] = now + 0.3


func _follow_net(delta: float) -> void:
	var w := minf(1.0, delta * 12.0)
	for k in active.size():
		var i := active[k]
		if is_alive(i):
			px[i] = lerpf(px[i], net_x[i], w)
			pz[i] = lerpf(pz[i], net_z[i], w)

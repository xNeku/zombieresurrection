class_name Player
extends CharacterBody3D
## Superviviente controlado por una persona. Twin-stick isométrico: WASD/stick izquierdo mueve, ratón/stick derecho
## apunta, clic/gatillo dispara.
##
## RED: cada jugador manda sobre su nodo (authority = su peer). Varios jugadores del mismo ordenador (coop local)
## comparten peer y se distinguen por `local_index` (nombre del nodo "peer_índice"). Solo el dueño simula
## (`is_local()`); por `Sync` viajan posición, giro, animación (`net_anim`), vida, estado, puntos, arma y bebidas.
## Los daños de zombis llegan por `take_damage` (lo manda el host); los puntos por `add_points`.
##
## Estadísticas: base del inspector + bebidas (PerkData.stats) + bufos (BuffData.stats). Claves en STAT_KEYS.

signal changed ## algo del HUD ha cambiado (armas, munición, bebidas, bufos, vida...)
signal prompt_changed(text: String, progress: float)

enum State { ALIVE, DOWNED, DEAD }

## Estadísticas que entienden bebidas y bufos (los % van como 0.25 = +25 %).
const STAT_KEYS := {
	"max_health": "Vida máxima (+)", "move_speed": "Velocidad (%)", "sprint_speed": "Carrera (%)",
	"stamina": "Aguante (%)", "reload_speed": "Recarga (%)", "fire_rate": "Cadencia (%)", "damage": "Daño (%)",
	"melee_damage": "Cuchillo (%)", "mag_size": "Cargador (%)", "crit_chance": "Crítico (prob.)",
	"pierce": "Atraviesa (+)", "dash_charges": "Esquivas (+)", "dash_cooldown": "Recarga de esquiva (%)",
	"points": "Puntos (%)", "heal_on_kill": "Vida al matar (+)", "regen": "Regeneración (%)",
	"explosion_immunity": "Inmune a explosiones y lava", "revive_speed": "Revivir (%)",
	"weapon_slots": "Huecos de arma (+)", "explode_on_kill": "Explotan al morir (prob.)",
	"grenades": "Granadas (+)", "jump": "Salto (%)", "max_perks": "Bebidas (+)", "self_revives": "Autorrevivir (+)",
	"ammo_regen": "Munición sola (balas/s)",
}

@export var looks: Array[PackedScene] = []
@export var starting_weapon: WeaponData
@export var gamepad_bindings: GamepadBindings
@export var grenade_scene: PackedScene

@export_group("Movimiento")
## Velocidad andando (m/s). Al principio se va lento: los bufos la suben.
@export var walk_speed := 3.9
@export var sprint_multiplier := 1.45
## Mientras apuntas (clic derecho) vas más lento.
@export var aim_multiplier := 0.7
## Tumbado (caído) te arrastras.
@export var downed_multiplier := 0.25
@export var acceleration := 28.0
@export var jump_velocity := 6.2
@export var gravity := 19.0
## Segundos de carrera.
@export var stamina := 3.0
@export var dash_speed := 13.0
@export var dash_time := 0.2
@export var dash_cooldown := 4.5
@export var dash_charges := 1

@export_group("Vida")
@export var max_health := 100.0
## Segundos sin recibir daño antes de regenerar, y vida por segundo.
@export var regen_delay := 3.5
@export var regen_rate := 45.0
## Invulnerable tras un golpe (s).
@export var hit_invulnerability := 0.35
## Segundos tumbado antes de morir si nadie te levanta.
@export var bleedout := 30.0
@export var revive_time := 4.0
@export var max_perks := 4

@export_group("Combate")
@export var melee_damage := 150.0
@export var melee_range := 1.9
@export_range(0.0, 180.0) var melee_arc_degrees := 120.0
@export var melee_cooldown := 0.55
@export var grenades_per_round := 2
@export var max_grenades := 4
@export var throw_range := 11.0
## Ayuda al apuntar con mando (grados del cono en el que se "pega" al zombi más cercano).
@export var aim_assist_degrees := 9.0
@export var start_points := 500

# --- Sincronizado (Sync) -------------------------------------------------
@export var yaw := 0.0
@export var net_anim := ""
@export var health := 100.0
@export var health_max := 100.0
@export var state := State.ALIVE
@export var points := 0
@export var weapon_key := ""
@export var perk_ids := ""
@export var kills := 0
@export var downs := 0
@export var look_index := 0
@export var player_number := 1
@export var bleed_left := 0.0

var local_index := 0
var device := PlayerInput.KEYBOARD
var input: PlayerInput
var avatar: Survivor
var weapons: Array[WeaponSlot] = []
var current := 0
var perks: Array[PerkData] = []
var buffs: Array[BuffData] = []
var stats := {}
## 3 bufos a elegir (vacío = nada pendiente).
var offer: Array[BuffData] = []
var grenades := 0
var stamina_left := 3.0
var aim_dir := Vector3.FORWARD
var aiming := false
var sprinting := false
var interact_target: Interactable

var _fire_cooldown := 0.0
var _burst_left := 0
var _reload_left := 0.0
var _melee_cooldown := 0.0
var _action_left := 0.0 ## animación de tronco que no se corta (cuchillo, granada, beber)
var _dash_left := 0.0
var _dash_dir := Vector3.ZERO
var _dash_charges_left := 1
var _dash_recharge := 0.0
var _since_damage := 99.0
var _invulnerable := 0.0
var _hold_time := 0.0
var _anim_counter := 0
var _last_anim_counter := -1
var _shown_weapon := ""
var _weapon_model: Node3D
var _self_revives := 0
var _ammo_regen_acc := 0.0
var _semi_released := true
var _floor_y := 0.0
var _frenzy := 0
var _frenzy_time := 0.0
var _air_jumps := 0
var _phoenix := 0
var _upper_clip := "Pistol_Idle"
var _upper_speed := 1.0

@onready var avatar_holder: Node3D = $AvatarHolder
@onready var lantern: OmniLight3D = $Lantern
@onready var muzzle_light: OmniLight3D = $AvatarHolder/MuzzleLight
@onready var muzzle_flash: MeshInstance3D = $AvatarHolder/MuzzleFlash
@onready var interact_area: Area3D = $InteractArea
@onready var feet: Area3D = $Feet
@onready var revive_spot: ReviveSpot = $ReviveSpot
@onready var collision: CollisionShape3D = $Collision


func _ready() -> void:
	avatar = looks[look_index % looks.size()].instantiate() as Survivor
	avatar_holder.add_child(avatar)
	add_to_group(&"players")
	if is_local():
		input = PlayerInput.new(device, gamepad_bindings)
		_recompute_stats()
		points = start_points
		give_weapon(starting_weapon)
		health = health_max
		grenades = grenades_per_round
		stamina_left = stamina
		Events.local_player_added.emit(self)
	_update_weapon_model()


func _exit_tree() -> void:
	if is_local():
		Events.local_player_removed.emit(self)


func is_local() -> bool:
	return is_multiplayer_authority()


func is_alive() -> bool:
	return state == State.ALIVE


func stat(key: String) -> float:
	return stats.get(key, 0.0)


func current_weapon() -> WeaponSlot:
	return weapons[current] if current < weapons.size() else null


func key_label(action: StringName) -> String:
	return input.label(action) if input else "?"


# --- Bucle ----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not is_local():
		_apply_remote()
		return
	input.update()
	_timers(delta)
	match state:
		State.ALIVE, State.DOWNED:
			_aim()
			_move(delta)
			if state == State.ALIVE:
				_actions()
			_weapon_input()
			_check_interact(delta)
			_check_lava(delta)
		State.DEAD:
			velocity = Vector3.ZERO
	_animate()


func _timers(delta: float) -> void:
	_fire_cooldown -= delta
	_melee_cooldown -= delta
	if _frenzy > 0:
		_frenzy_time -= delta
		if _frenzy_time <= 0.0:
			_frenzy = 0
	_action_left -= delta
	_invulnerable -= delta
	_since_damage += delta
	if _reload_left > 0.0:
		_reload_left -= delta
		if _reload_left <= 0.0:
			_finish_reload()
	if _dash_charges_left < dash_charges + int(stat("dash_charges")):
		_dash_recharge -= delta
		if _dash_recharge <= 0.0:
			_dash_charges_left += 1
			_dash_recharge = dash_cooldown * (1.0 - stat("dash_cooldown"))
			changed.emit()
	if state == State.ALIVE and health < health_max and _since_damage > regen_delay * (1.0 - stat("regen") * 0.5):
		health = minf(health_max, health + regen_rate * (1.0 + stat("regen")) * delta)
	if state == State.DOWNED:
		bleed_left -= delta
		if _self_revives > 0 and bleed_left < bleedout - 3.5:
			_self_revives -= 1
			revive()
		elif bleed_left <= 0.0:
			_die()
	if stat("ammo_regen") > 0.0 and current_weapon():
		_ammo_regen_acc += stat("ammo_regen") * delta
		if _ammo_regen_acc >= 1.0:
			var slot := current_weapon()
			slot.reserve = mini(slot.max_reserve(), slot.reserve + int(_ammo_regen_acc))
			_ammo_regen_acc = fmod(_ammo_regen_acc, 1.0)


# --- Movimiento -----------------------------------------------------------

func _camera_yaw() -> float:
	var cam := Game.current.camera if Game.current else null
	return deg_to_rad(cam.yaw_degrees) if cam else deg_to_rad(45.0)


func _aim() -> void:
	var stick := input.aim_stick()
	var dir := Vector3.ZERO
	if input.is_keyboard():
		var point: Variant = Game.current.mouse_on_plane(global_position.y + 1.1) if Game.current else null
		if point != null:
			dir = (point as Vector3) - global_position
	elif stick != Vector2.ZERO:
		dir = Vector3(stick.x, 0, stick.y).rotated(Vector3.UP, _camera_yaw())
		dir = _assist(dir)
	elif velocity.length() > 0.5:
		dir = velocity
	dir.y = 0.0
	if dir.length() > 0.05:
		aim_dir = dir.normalized()
	yaw = atan2(aim_dir.x, aim_dir.z)
	aiming = input.pressed(&"aim")


## Ayuda de mando: si hay un zombi casi en la línea de tiro, apunta a él.
func _assist(dir: Vector3) -> Vector3:
	var best := dir.normalized()
	var best_angle := deg_to_rad(aim_assist_degrees)
	var points := PackedVector3Array()
	var horde := Game.current.horde
	for i in horde.query_circle(global_position, 22.0):
		points.append(horde.position_of(i))
	for zombie in Game.current.director.alive_zombies():
		points.append(zombie.global_position)
	for p in points:
		var to := p - global_position
		to.y = 0.0
		if to.length() > 22.0 or to.length() < 0.1:
			continue
		var angle := to.normalized().angle_to(dir.normalized())
		if angle < best_angle:
			best_angle = angle
			best = to.normalized()
	return best


func _move(delta: float) -> void:
	var raw := input.move()
	var wish := Vector3(raw.x, 0, raw.y).rotated(Vector3.UP, _camera_yaw())
	var speed := walk_speed * (1.0 + stat("move_speed"))
	sprinting = false
	if state == State.DOWNED:
		speed *= downed_multiplier
	else:
		if input.pressed(&"sprint") and wish.length() > 0.3 and stamina_left > 0.0 and not aiming:
			sprinting = true
			speed *= sprint_multiplier * (1.0 + stat("sprint_speed"))
			stamina_left -= delta
		else:
			stamina_left = minf(stamina * (1.0 + stat("stamina")), stamina_left + delta * 0.8)
		if aiming:
			speed *= aim_multiplier
	if Game.current:
		wish = Game.current.camera.leash(self, wish)
	var target := wish * speed
	if _dash_left > 0.0:
		_dash_left -= delta
		target = _dash_dir * dash_speed
		velocity.x = target.x
		velocity.z = target.z
	else:
		var horizontal := Vector3(velocity.x, 0, velocity.z).move_toward(target, acceleration * delta)
		velocity.x = horizontal.x
		velocity.z = horizontal.z
	if not is_on_floor():
		velocity.y -= gravity * delta
		if state == State.ALIVE and input.just_pressed(&"jump"):
			if stat("wall_jump") > 0.0 and is_on_wall():
				# rebote en la pared: sale despedido hacia fuera y hacia arriba
				var away := get_wall_normal()
				away.y = 0.0
				velocity = away.normalized() * 7.5 + Vector3.UP * jump_velocity * (1.0 + stat("jump"))
				_play_upper("Jump_Start", 1.2, true)
				Game.current.gore.dust(global_position + Vector3.UP, 6)
			elif _air_jumps > 0:
				_air_jumps -= 1
				velocity.y = jump_velocity * 0.9 * (1.0 + stat("jump"))
				_play_upper("Jump_Start", 1.2, true)
				Game.current.gore.dust(global_position, 4)
	elif state == State.ALIVE and input.just_pressed(&"jump"):
		velocity.y = jump_velocity * (1.0 + stat("jump"))
		_air_jumps = int(stat("double_jump"))
		_play_upper("Jump_Start", 1.0, true)
	move_and_slide()
	if is_on_floor():
		_floor_y = global_position.y


func _actions() -> void:
	if input.just_pressed(&"dash") and _dash_charges_left > 0 and _dash_left <= 0.0:
		var raw := input.move()
		_dash_dir = Vector3(raw.x, 0, raw.y).rotated(Vector3.UP, _camera_yaw()).normalized() if raw.length() > 0.2 else aim_dir
		_dash_left = dash_time
		_dash_charges_left -= 1
		_dash_recharge = dash_cooldown * (1.0 - stat("dash_cooldown"))
		_invulnerable = maxf(_invulnerable, dash_time)
		Game.current.gore.dust(global_position, 6)
		changed.emit()
	if input.just_pressed(&"melee") and _melee_cooldown <= 0.0:
		_melee()
	if input.just_pressed(&"grenade") and grenades > 0 and _action_left <= 0.0:
		_throw_grenade()
	if input.just_pressed(&"switch_weapon") or input.just_pressed(&"weapon_next") or input.just_pressed(&"weapon_prev"):
		switch_weapon(1 if not input.just_pressed(&"weapon_prev") else -1)
	for i in 3:
		if input.just_pressed(StringName("buff_%d" % (i + 1))):
			if Game.current.director.is_voting() and not Game.current.director.votes.has(String(name)):
				Game.current.director.cast_vote(self, i)
			else:
				choose_buff(i)


func _check_lava(delta: float) -> void:
	if not is_on_floor() or stat("explosion_immunity") > 0.0:
		return
	for area in feet.get_overlapping_areas():
		if area is Lava:
			_hurt((area as Lava).damage_per_second * delta, global_position, true)
			if randf() < delta * 6.0:
				Game.current.gore.embers(global_position, 2)
			return


# --- Armas ----------------------------------------------------------------

func _weapon_input() -> void:
	var slot := current_weapon()
	if slot == null:
		return
	if input.just_pressed(&"reload") and interact_target == null:
		start_reload()
	if _action_left > 0.0 or _reload_left > 0.0 or (sprinting and not aiming):
		if not input.pressed(&"fire"):
			_semi_released = true
		return
	var wants := input.pressed(&"fire") and not (input.is_keyboard() and Game.current.hud.pointer_over_ui())
	if not wants:
		_semi_released = true
		_burst_left = 0
		return
	if _fire_cooldown > 0.0:
		return
	if slot.data.fire_mode != WeaponData.FireMode.AUTO and not _semi_released and _burst_left <= 0:
		return
	if slot.mag <= 0:
		start_reload()
		return
	if slot.data.fire_mode == WeaponData.FireMode.BURST and _burst_left <= 0:
		_burst_left = slot.data.burst_count
	_semi_released = false
	_shoot(slot)
	if _burst_left > 0:
		_burst_left -= 1
	var interval := 60.0 / (slot.data.rounds_per_minute * (1.0 + stat("fire_rate")))
	if slot.data.fire_mode == WeaponData.FireMode.BURST and _burst_left <= 0:
		interval *= 3.0
	_fire_cooldown = interval


func _muzzle() -> Vector3:
	return global_position + Vector3(0, 1.2, 0) + aim_dir * 0.55


func _shoot(slot: WeaponSlot) -> void:
	slot.mag -= 1
	sprinting = false
	var origin := _muzzle()
	var spread := deg_to_rad(slot.data.spread_degrees * (slot.data.aim_spread_multiplier if aiming else 1.0))
	var color := slot.data.upgrade_tracer_color if slot.upgraded else slot.data.tracer_color
	_play_upper(_hold_clip("shoot"), 1.5, true)
	_flash_muzzle()
	Events.camera_shake_requested.emit(slot.data.kick, 0.08)
	if slot.data.explosive:
		var dir := aim_dir.rotated(Vector3.UP, randf_range(-spread, spread))
		_launch(origin, dir * slot.data.projectile_speed, slot.data.explosion_damage * (slot.data.upgrade_damage if slot.upgraded else 1.0),
				slot.data.explosion_radius, true)
		_fire_fx.rpc(origin, PackedVector3Array(), color, slot.data.tracer_width)
		changed.emit()
		return
	var ends := PackedVector3Array()
	var space := get_world_3d().direct_space_state
	var pierce := slot.data.pierce + int(stat("pierce"))
	var bullets := slot.data.pellets + int(stat("extra_bullets")) * (1 if slot.data.pellets == 1 else 3)
	var any_crit := false
	for i in bullets:
		# las balas extra salen un poco abiertas (doble bala)
		var extra_spread := (i - (bullets - 1) * 0.5) * 0.05 if slot.data.pellets == 1 else 0.0
		var dir := aim_dir.rotated(Vector3.UP, randf_range(-spread, spread) + extra_spread)
		var to := origin + dir * slot.data.max_range
		var exclude: Array[RID] = [get_rid()]
		var skip := PackedInt32Array()
		var damage := slot.damage() * (1.0 + stat("damage")) * (1.0 + stat("frenzy") * _frenzy)
		var end := to
		var horde := Game.current.horde
		for hit_index in pierce + 1:
			# pared o élite/jefe (física) y, antes que eso, el zombi de la horda más cercano en la línea
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, to, 1 | 4, exclude))
			var wall := origin.distance_to(hit.position) if not hit.is_empty() else slot.data.max_range
			var in_horde: Array = horde.raycast(origin, dir, wall, skip)
			var crit := randf() < 0.05 + stat("crit_chance")
			var flags := Zombie.HIT_BULLET | (Zombie.HIT_CRIT if crit else 0) | (Zombie.HIT_FIRE if randf() < stat("burn") else 0)
			var at := Vector3.ZERO
			var slot_hit: int = in_horde[0]
			if slot_hit >= 0:
				at = origin + dir * float(in_horde[1])
				horde.request_hit(slot_hit, damage * (2.0 if crit else 1.0), name, dir, slot.data.knockback, flags)
				skip.append(slot_hit)
			elif not hit.is_empty() and hit.collider is Zombie:
				at = hit.position
				(hit.collider as Zombie).request_hit(damage * (2.0 if crit else 1.0), name, dir, slot.data.knockback, flags)
				exclude.append((hit.collider as Zombie).get_rid())
			else:
				if not hit.is_empty():
					end = hit.position
					Game.current.gore.sparks(hit.position, hit.normal)
				break
			end = at
			any_crit = any_crit or crit
			if crit and stat("crit_explode") > 0.0:
				blast(at, 2.2, damage * 1.5, false)
			if randf() < stat("ricochet"):
				var bounce := _ricochet(at, slot_hit, damage * 0.7)
				if bounce != Vector3.INF:
					ends.append(bounce)
					Game.current.bullets.add(at, PackedVector3Array([bounce]), color, slot.data.tracer_width)
			damage *= 0.75
		ends.append(end)
	if any_crit:
		Events.camera_shake_requested.emit(slot.data.kick * 2.5 + 0.08, 0.1)
		Events.hitstop_requested.emit(0.015)
	Game.current.bullets.add(origin, ends, color, slot.data.tracer_width)
	_fire_fx.rpc(origin, ends, color, slot.data.tracer_width)
	changed.emit()


## Rebote: la bala salta al zombi más cercano (que no sea el golpeado). Devuelve dónde acaba o INF.
func _ricochet(from: Vector3, skip: int, damage: float) -> Vector3:
	var horde := Game.current.horde
	var best := -1
	var best_distance := 81.0
	for i in horde.query_circle(from, 9.0):
		var d := horde.position_of(i).distance_squared_to(from)
		if i != skip and d < best_distance and d > 0.04:
			best_distance = d
			best = i
	if best < 0:
		return Vector3.INF
	var to := horde.position_of(best) + Vector3(0, 1.1, 0)
	horde.request_hit(best, damage, name, (to - from).normalized(), 0.3, Zombie.HIT_BULLET)
	return to


## Disparo que ven los demás (las balas ya se han calculado en el dueño).
@rpc("authority", "call_remote", "unreliable")
func _fire_fx(origin: Vector3, ends: PackedVector3Array, color: Color, width: float) -> void:
	if not ends.is_empty():
		Game.current.bullets.add(origin, ends, color, width)
	_flash_muzzle()


func _flash_muzzle() -> void:
	muzzle_light.visible = true
	muzzle_flash.visible = true
	muzzle_flash.rotation.z = randf() * TAU
	get_tree().create_timer(0.05).timeout.connect(func() -> void:
		muzzle_light.visible = false
		muzzle_flash.visible = false)


func start_reload() -> void:
	var slot := current_weapon()
	if slot == null or _reload_left > 0.0 or slot.mag >= slot.max_mag(stat("mag_size")) or slot.reserve <= 0:
		return
	_reload_left = slot.data.reload_time / (1.0 + stat("reload_speed"))
	_play_upper(_hold_clip("reload"), avatar.clip_length(_hold_clip("reload")) / _reload_left, true)
	changed.emit()


func _finish_reload() -> void:
	var slot := current_weapon()
	if slot == null:
		return
	var need := slot.max_mag(stat("mag_size")) - slot.mag
	var take := mini(need, slot.reserve)
	slot.mag += take
	slot.reserve -= take
	changed.emit()


func switch_weapon(step: int) -> void:
	if weapons.size() < 2:
		return
	current = posmod(current + step, weapons.size())
	_reload_left = 0.0
	_fire_cooldown = 0.25
	_update_weapon_key()


func max_weapons() -> int:
	return 2 + int(stat("weapon_slots"))


func has_weapon(data: WeaponData) -> WeaponSlot:
	for slot in weapons:
		if slot.data == data:
			return slot
	return null


## Da un arma (comprada en la pared o sacada de la caja). Si ya la tienes, rellena munición.
func give_weapon(data: WeaponData, upgraded: bool = false) -> void:
	var owned := has_weapon(data)
	if owned:
		owned.refill()
		owned.upgraded = owned.upgraded or upgraded
	elif weapons.size() < max_weapons():
		weapons.append(WeaponSlot.new(data, upgraded))
		current = weapons.size() - 1
	else:
		weapons[current] = WeaponSlot.new(data, upgraded)
	_update_weapon_key()


## Quita el arma de la mano (la Forja se la queda un rato). Devuelve la que era.
func take_current_weapon() -> WeaponSlot:
	var slot := current_weapon()
	weapons.erase(slot)
	current = clampi(current, 0, maxi(0, weapons.size() - 1))
	_update_weapon_key()
	return slot


func refill_all_ammo() -> void:
	for slot in weapons:
		slot.reserve = slot.max_reserve()
	grenades = max_grenades + int(stat("grenades"))
	changed.emit()


func _update_weapon_key() -> void:
	var slot := current_weapon()
	weapon_key = slot.key() if slot else ""
	_update_weapon_model()
	changed.emit()


func _update_weapon_model() -> void:
	if weapon_key == _shown_weapon or avatar == null:
		return
	_shown_weapon = weapon_key
	if _weapon_model:
		_weapon_model.queue_free()
		_weapon_model = null
	var data := WeaponCatalog.find(weapon_key.trim_suffix("+"))
	if data and data.model:
		_weapon_model = data.model.instantiate() as Node3D
		avatar.get_node("Model/Armature/GeneralSkeleton/HandR/GripR").add_child(_weapon_model)
		if weapon_key.ends_with("+"):
			for mesh in _weapon_model.find_children("*", "MeshInstance3D", true, false):
				(mesh as MeshInstance3D).material_overlay = WeaponCatalog.upgraded_overlay


func _hold_clip(what: String) -> String:
	var slot := current_weapon()
	var rifle := slot != null and slot.data.hold == WeaponData.Hold.RIFLE
	match what:
		"idle":
			return "2H_Ranged_Aiming" if rifle else "Pistol_Aim_Neutral"
		"shoot":
			return "2H_Ranged_Shoot" if rifle else "Pistol_Shoot"
		"reload":
			return "2H_Ranged_Reload" if rifle else "Pistol_Reload"
	return "Pistol_Idle"


# --- Cuchillo y granadas --------------------------------------------------

func _melee() -> void:
	_melee_cooldown = melee_cooldown
	_action_left = 0.35
	_reload_left = 0.0
	_play_upper("1H_Melee_Attack_Stab", 1.8, true)
	var damage := melee_damage * (1.0 + stat("melee_damage"))
	var hits := 0
	var arc := deg_to_rad(melee_arc_degrees * 0.5)
	var horde := Game.current.horde
	for i in horde.query_circle(global_position, melee_range + 0.5):
		var to := horde.position_of(i) - global_position
		to.y = 0.0
		if to.length() > 0.05 and to.normalized().angle_to(aim_dir) > arc:
			continue
		horde.request_hit(i, damage, name, to.normalized(), 1.2, Zombie.HIT_MELEE)
		hits += 1
		if hits >= 3:
			break
	for zombie in Game.current.director.alive_zombies():
		var to := zombie.global_position - global_position
		to.y = 0.0
		if hits >= 3 or to.length() > melee_range + zombie.type.radius * zombie.type.scale or to.normalized().angle_to(aim_dir) > arc:
			continue
		zombie.request_hit(damage, name, to.normalized(), 1.2, Zombie.HIT_MELEE)
		hits += 1
	if hits > 0:
		Events.hitstop_requested.emit(0.04)
		Events.camera_shake_requested.emit(0.12, 0.1)


func _throw_grenade() -> void:
	grenades -= 1
	_action_left = 0.4
	_play_upper("Throw", 1.6, true)
	var target_point := global_position + aim_dir * throw_range
	if input.is_keyboard():
		var point: Variant = Game.current.mouse_on_plane(global_position.y)
		if point != null:
			var offset := (point as Vector3) - global_position
			offset.y = 0.0
			target_point = global_position + offset.limit_length(throw_range)
	var origin := global_position + Vector3(0, 1.5, 0)
	var flat := target_point - origin
	flat.y = 0.0
	var time := 0.9
	var launch := flat / time
	launch.y = (target_point.y - origin.y) / time + 0.5 * Grenade.GRAVITY * time
	_launch(origin, launch, 260.0 * (1.0 + stat("damage") * 0.5), 4.0 * (1.0 + stat("grenade_radius")), false)
	changed.emit()


## Explosión de este jugador (granadas, lanzagranadas, bufos): daña a los zombis cercanos y se ve en todos.
func blast(at: Vector3, radius: float, damage: float, hurts_self: bool) -> void:
	var horde := Game.current.horde
	for i in horde.query_circle(at, radius):
		var to := horde.position_of(i) - at
		to.y = 0.0
		var falloff := 1.0 - 0.5 * clampf(to.length() / radius, 0.0, 1.0)
		horde.request_hit(i, damage * falloff * (1.0 + stat("damage")), name, to.normalized(), 3.0, Zombie.HIT_EXPLOSION)
	for zombie: Zombie in Game.current.director.alive_zombies().duplicate():
		var to := zombie.global_position - at
		to.y = 0.0
		if to.length() < radius + zombie.type.radius:
			var falloff := 1.0 - 0.5 * clampf(to.length() / radius, 0.0, 1.0)
			zombie.request_hit(damage * falloff * (1.0 + stat("damage")), name, to.normalized(), 3.0, Zombie.HIT_EXPLOSION)
	if hurts_self and state == State.ALIVE and global_position.distance_to(at) < radius * 0.8 and stat("explosion_immunity") <= 0.0:
		_hurt(30.0, at, false)
	_blast_fx.rpc(at, radius)


@rpc("authority", "call_local", "unreliable")
func _blast_fx(at: Vector3, radius: float) -> void:
	Game.current.explode(at, radius)


## Lanza una granada o un proyectil explosivo: el dueño calcula el daño, los demás lo ven.
func _launch(origin: Vector3, launch_velocity: Vector3, damage: float, radius: float, impact: bool) -> void:
	var grenade := grenade_scene.instantiate() as Grenade
	grenade.setup(self, origin, launch_velocity, damage, radius, impact, false)
	Game.current.fx_root.add_child(grenade)
	_launch_fx.rpc(origin, launch_velocity, radius, impact)


@rpc("authority", "call_remote", "reliable")
func _launch_fx(origin: Vector3, launch_velocity: Vector3, radius: float, impact: bool) -> void:
	var grenade := grenade_scene.instantiate() as Grenade
	grenade.setup(self, origin, launch_velocity, 0.0, radius, impact, true)
	Game.current.fx_root.add_child(grenade)


# --- Interactuar (comprar, reparar, revivir) ------------------------------

func _check_interact(delta: float) -> void:
	var best: Interactable = null
	var best_distance := INF
	for area in interact_area.get_overlapping_areas():
		var candidate := area as Interactable
		if candidate == null or candidate == revive_spot or not candidate.is_available(self):
			continue
		var distance := candidate.global_position.distance_to(global_position)
		if distance < best_distance:
			best_distance = distance
			best = candidate
	if state == State.DOWNED:
		best = null
	if best != interact_target:
		interact_target = best
		_hold_time = 0.0
	if interact_target == null:
		prompt_changed.emit("", 0.0)
		return
	var holding := input.pressed(&"interact")
	var progress := 0.0
	if interact_target.hold_time > 0.0:
		if holding:
			_hold_time += delta * ((1.0 + stat("revive_speed")) if interact_target is ReviveSpot else 1.0)
			if _hold_time >= interact_target.hold_time:
				interact_target.interact(self)
				_hold_time = 0.0 if interact_target.repeat else -INF
		else:
			_hold_time = 0.0
		progress = clampf(_hold_time / interact_target.hold_time, 0.0, 1.0)
	elif input.just_pressed(&"interact"):
		interact_target.interact(self)
	prompt_changed.emit(interact_target.get_prompt(self), progress)


func spend(amount: int) -> bool:
	if points < amount:
		return false
	points -= amount
	changed.emit()
	return true


## Puntos que da el host (golpes, muertes, reparar...). Se multiplican por los bufos.
@rpc("any_peer", "call_local", "reliable")
func add_points(amount: int, is_kill: bool = false, at: Vector3 = Vector3.ZERO, melee: bool = false) -> void:
	if not is_local():
		return
	points += roundi(amount * (1.0 + stat("points")))
	if is_kill:
		kills += 1
		Events.camera_shake_requested.emit(0.05, 0.06)
		if stat("frenzy") > 0.0:
			_frenzy = mini(10, _frenzy + 1)
			_frenzy_time = 3.0
		if melee and stat("reaper") > 0.0 and current_weapon():
			current_weapon().mag = current_weapon().max_mag(stat("mag_size"))
		if stat("heal_on_kill") > 0.0 and state == State.ALIVE:
			health = minf(health_max, health + stat("heal_on_kill"))
		if randf() < stat("explode_on_kill"):
			blast(at + Vector3.UP * 0.5, 3.0, Game.current.director.round_health(Game.current.director.round_number) * 0.6, false)
	changed.emit()


# --- Vida, caer y revivir -------------------------------------------------

## Daño de un zombi (lo manda el host al dueño).
@rpc("any_peer", "call_local", "reliable")
func take_damage(amount: float, from: Vector3, explosive: bool = false) -> void:
	if not is_local() or state != State.ALIVE or _invulnerable > 0.0:
		return
	if explosive and stat("explosion_immunity") > 0.0:
		return
	if global_position.y > 0.9 + _ground_y():
		return # saltando por encima de un zarpazo
	_invulnerable = hit_invulnerability
	_hurt(amount, from, false)


func _ground_y() -> float:
	return _floor_y


func _hurt(amount: float, from: Vector3, quiet: bool) -> void:
	if state != State.ALIVE:
		return
	health -= amount
	_since_damage = 0.0
	if not quiet:
		Events.camera_shake_requested.emit(0.25, 0.15)
		var push := global_position - from
		push.y = 0.0
		velocity += push.normalized() * 3.0
		_hurt_fx.rpc()
	if health <= 0.0:
		_go_down()
	changed.emit()


@rpc("authority", "call_local", "unreliable")
func _hurt_fx() -> void:
	Game.current.gore.spray(global_position + Vector3(0, 1.2, 0), Vector3.UP, 10, 0)


func _go_down() -> void:
	health = 0.0
	downs += 1
	_self_revives = int(stat("self_revives")) + _phoenix
	_phoenix = 0
	for perk in perks:
		_self_revives += int(perk.stats.get("self_revives", 0.0))
	state = State.DOWNED
	bleed_left = bleedout
	perks.clear()
	_recompute_stats()
	_reload_left = 0.0
	Game.current.director.report_player_state.rpc_id(1)
	Events.announce.emit("%s HA CAÍDO" % display_name(), Color(0.8, 0.1, 0.05))
	changed.emit()


## Te levanta un compañero (o tu autorrevivir).
@rpc("any_peer", "call_local", "reliable")
func revive() -> void:
	if not is_local() or state != State.DOWNED:
		return
	state = State.ALIVE
	health = health_max * 0.5
	_invulnerable = 1.5
	Game.current.director.report_player_state.rpc_id(1)
	changed.emit()


func _die() -> void:
	state = State.DEAD
	health = 0.0
	weapons.clear()
	_update_weapon_key()
	collision.set_deferred(&"disabled", true)
	avatar.visible = false
	Game.current.director.report_player_state.rpc_id(1)
	changed.emit()


## Vuelve al empezar la ronda (lo manda el host a los muertos).
@rpc("any_peer", "call_local", "reliable")
func respawn(at: Vector3) -> void:
	if not is_local():
		return
	global_position = at
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	if state == State.DEAD:
		give_weapon(starting_weapon)
		points = maxi(points, start_points)
	state = State.ALIVE
	health = health_max
	collision.set_deferred(&"disabled", false)
	avatar.visible = true
	changed.emit()


func display_name() -> String:
	return "JUGADOR %d" % player_number


# --- Bebidas y bufos ------------------------------------------------------

func has_perk(perk: PerkData) -> bool:
	return perk in perks


func perk_slots() -> int:
	return max_perks + int(stat("max_perks"))


func add_perk(perk: PerkData) -> void:
	if has_perk(perk):
		return
	perks.append(perk)
	_recompute_stats()
	health = health_max
	_action_left = 1.0
	_play_upper("Use_Item", 1.0, true)
	changed.emit()


## Le ofrece 3 bufos al acabar la ronda (si había otros sin elegir, se coge uno al azar).
func offer_buffs(options: Array[BuffData]) -> void:
	if not offer.is_empty():
		choose_buff(randi() % offer.size())
	offer = options
	changed.emit()


func choose_buff(index: int) -> void:
	if index < 0 or index >= offer.size():
		return
	buffs.append(offer[index])
	offer = []
	_recompute_stats()
	changed.emit()


func buff_stacks(buff: BuffData) -> int:
	return buffs.count(buff)


func _recompute_stats() -> void:
	var previous_max := health_max
	stats = {}
	for source: Array in [perks, buffs, Game.current.director.team_buffs if Game.current else []]:
		for item: Resource in source:
			var item_stats: Dictionary = item.get("stats")
			for key: String in item_stats:
				stats[key] = stats.get(key, 0.0) + float(item_stats[key])
	health_max = max_health + stat("max_health")
	if health_max > previous_max:
		health += health_max - previous_max
	health = minf(health, health_max)
	var names := PackedStringArray()
	for perk in perks:
		names.append(String(perk.id))
	perk_ids = ",".join(names)


## Bufos de grupo nuevos: hay que recalcular.
func refresh_stats() -> void:
	_recompute_stats()
	changed.emit()


func new_round() -> void:
	_phoenix = int(stat("phoenix"))
	grenades = mini(max_grenades + int(stat("grenades")), grenades + grenades_per_round + int(stat("grenades")))
	changed.emit()


# --- Animación ------------------------------------------------------------

func _play_upper(clip: String, speed: float, restart: bool) -> void:
	if restart:
		_anim_counter += 1
	_upper_clip = clip
	_upper_speed = speed



func _animate() -> void:
	avatar_holder.rotation.y = yaw
	var local_velocity := Vector3(velocity.x, 0, velocity.z).rotated(Vector3.UP, -yaw)
	var speed := local_velocity.length()
	var legs := "Idle"
	var legs_speed := 1.0
	var full := false
	match state:
		State.DOWNED:
			legs = "Crouch_Fwd" if speed > 0.2 else "Crouch_Idle"
			legs_speed = clampf(speed / avatar.stride("Crouch_Fwd"), 0.4, 2.0) if speed > 0.2 else 1.0
		State.DEAD:
			legs = "Death01"
			full = true
		State.ALIVE:
			if not is_on_floor():
				legs = "Jump"
				full = true
			elif _dash_left > 0.0:
				legs = "Roll"
				full = true
			elif speed > 0.4:
				var backwards := false
				if absf(local_velocity.x) > absf(local_velocity.z) * 1.2:
					legs = "Running_Strafe_Right" if local_velocity.x < 0.0 else "Running_Strafe_Left"
				elif local_velocity.z < -0.2:
					legs = "Jog_Fwd" # hacia atrás: la carrera al revés (la de andar hacia atrás es demasiado lenta)
					backwards = true
				elif sprinting:
					legs = "Sprint"
				else:
					legs = "Jog_Fwd"
				# la animación avanza a la velocidad real del personaje: los pies no patinan
				legs_speed = clampf(speed / avatar.stride(legs), 0.45, 2.2) * (-1.0 if backwards else 1.0)
				if state == State.DOWNED:
					legs_speed = 1.0
	if _action_left <= 0.0 and _reload_left <= 0.0 and _fire_cooldown < -0.15 and not _upper_clip.begins_with("Jump"):
		_upper_clip = _hold_clip("idle")
		_upper_speed = 1.0
	if sprinting and _action_left <= 0.0 and _reload_left <= 0.0:
		full = true
	net_anim = "%s|%s|%d|%d|%.2f|%.2f" % [legs, _upper_clip, _anim_counter, int(full), legs_speed, _upper_speed]
	_apply_anim(net_anim)


func _apply_remote() -> void:
	_apply_anim(net_anim)
	avatar_holder.rotation.y = lerp_angle(avatar_holder.rotation.y, yaw, 0.4)
	_update_weapon_model()
	revive_spot.monitorable = state == State.DOWNED
	avatar.visible = state != State.DEAD
	collision.disabled = state == State.DEAD


func _apply_anim(text: String) -> void:
	var parts := text.split("|")
	if parts.size() < 6 or avatar == null:
		return
	var counter := int(parts[2])
	avatar.set_full_body(parts[3] == "1")
	avatar.set_legs(parts[0], float(parts[4]))
	avatar.set_upper(parts[1], float(parts[5]), counter != _last_anim_counter)
	_last_anim_counter = counter
	if is_local():
		revive_spot.monitorable = state == State.DOWNED

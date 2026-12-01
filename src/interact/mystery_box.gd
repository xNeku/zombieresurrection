class_name MysteryBox
extends Interactable
## La caja: por 950 puntos sale un arma al azar. Al usarla varias veces puede salir la calavera: la caja huye a
## otro sitio (otra MysteryBox del mapa, grupo "box_spots") y te devuelve el dinero.
## Solo una está activa. Lo decide el host (`_request_roll`) y lo ven todos (`_start_roll`).

enum Phase { IDLE, ROLLING, OFFER, FLEEING, SKULL }

## Si la caja empieza aquí.
@export var start_here := false
@export var display: Node3D
@export var animation_player: AnimationPlayer
@export var roll_time := 3.5
@export var offer_time := 9.0
## A partir de cuántos usos puede huir, y probabilidad.
@export var safe_uses := 4
@export var flee_chance := 0.2

var active := false
var phase := Phase.IDLE
var buyer := ""
var result: WeaponData
var uses := 0
var _timer := 0.0
var _cycle := 0.0
var _shown: Node3D


func _ready() -> void:
	add_to_group(&"box_spots")
	cost = 950
	_set_active(start_here)


func _set_active(on: bool) -> void:
	active = on
	visible = on
	monitorable = on
	set_process(on)


func current_cost(_player: Player) -> int:
	if phase == Phase.OFFER:
		return 0
	return 10 if Game.current and Game.current.director.fire_sale > 0.0 else cost


func is_available(player: Player) -> bool:
	return active and (phase == Phase.IDLE or (phase == Phase.OFFER and buyer == String(player.name)))


func get_prompt(player: Player) -> String:
	prompt = "Coger " + result.display_name if phase == Phase.OFFER else "Caja de armas"
	return super.get_prompt(player)


func interact(player: Player) -> void:
	if phase == Phase.OFFER:
		player.give_weapon(result)
		ask_host(&"_request_take")
		return
	super.interact(player)


func _used(player: Player) -> void:
	ask_host(&"_request_roll", [String(player.name)])


@rpc("any_peer", "call_remote", "reliable")
func _request_roll(player_name: String) -> void:
	if not multiplayer.is_server() or phase != Phase.IDLE:
		return
	uses += 1
	var flee := uses > safe_uses and randf() < flee_chance and get_tree().get_nodes_in_group(&"box_spots").size() > 1
	var weapon := WeaponCatalog.roll_box()
	_start_roll.rpc(player_name, String(weapon.id), flee)


@rpc("authority", "call_local", "reliable")
func _start_roll(player_name: String, weapon_id: String, flee: bool) -> void:
	buyer = player_name
	result = WeaponCatalog.find(weapon_id)
	phase = Phase.FLEEING if flee else Phase.ROLLING
	_timer = roll_time
	if animation_player:
		animation_player.play(&"open")


@rpc("any_peer", "call_remote", "reliable")
func _request_take() -> void:
	if multiplayer.is_server() and phase == Phase.OFFER:
		_close.rpc()


@rpc("authority", "call_local", "reliable")
func _close() -> void:
	phase = Phase.IDLE
	buyer = ""
	_show(null)
	if animation_player:
		animation_player.play(&"close")


@rpc("authority", "call_local", "reliable")
func _move_to(spot_name: String) -> void:
	_close()
	_set_active(false)
	uses = 0
	for spot in get_tree().get_nodes_in_group(&"box_spots"):
		if String(spot.name) == spot_name:
			(spot as MysteryBox)._set_active(true)
	Events.announce.emit("LA CAJA HA HUIDO", Color(0.7, 0.6, 0.4))


func _process(delta: float) -> void:
	if phase == Phase.IDLE:
		return
	_timer -= delta
	if display:
		display.rotation.y += delta * 2.0
	if phase in [Phase.ROLLING, Phase.FLEEING] and _timer > 0.0:
		_cycle -= delta
		if _cycle <= 0.0:
			_cycle = lerpf(0.25, 0.07, _timer / roll_time)
			var pool := WeaponCatalog.box_pool()
			_show(pool[randi() % pool.size()].model)
		display.position.y = lerpf(1.3, 0.6, _timer / roll_time)
		return
	if phase == Phase.ROLLING:
		phase = Phase.OFFER
		_timer = offer_time
		_show(result.model)
	elif phase == Phase.FLEEING:
		phase = Phase.SKULL
		_show(preload("res://src/interact/box_skull.tscn"))
		if multiplayer.is_server():
			var refund := Game.current.find_player(buyer)
			if refund:
				refund.add_points.rpc_id(refund.get_multiplayer_authority(), cost)
			get_tree().create_timer(2.5).timeout.connect(_flee)
	elif phase == Phase.OFFER and _timer <= 0.0 and multiplayer.is_server():
		_close.rpc()


func _flee() -> void:
	var spots: Array = get_tree().get_nodes_in_group(&"box_spots").filter(func(s: Node) -> bool: return s != self)
	_move_to.rpc(String(spots[randi() % spots.size()].name))


func _show(scene: PackedScene) -> void:
	if _shown:
		_shown.queue_free()
		_shown = null
	if scene and display:
		_shown = scene.instantiate() as Node3D
		display.add_child(_shown)

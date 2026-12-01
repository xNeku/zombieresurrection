class_name Barricade
extends Interactable
## Ventana tapiada con tablas. Los zombis que salen detrás (ZombieSpawn con esta barricada) arrancan las tablas
## una a una y luego saltan dentro. Los jugadores las reponen manteniendo la tecla (10 puntos por tabla).
## Lo manda el host: tablas por `_set_planks` a todos.

## Tablas (sus hijos, en orden): se ven tantas como `planks`.
@export var planks_root: Node3D
## Dónde esperan los zombis fuera y dónde caen dentro.
@export var outside: Marker3D
@export var inside: Marker3D
@export var points_per_plank := 10

var planks := 0
var max_planks := 0


func _ready() -> void:
	max_planks = planks_root.get_child_count()
	planks = max_planks
	prompt = "Reparar"
	hold_time = 0.7
	repeat = true
	add_to_group(&"barricades")


func is_available(_player: Player) -> bool:
	return planks < max_planks


func _used(player: Player) -> void:
	ask_host(&"_request_repair", [String(player.name)])


@rpc("any_peer", "call_remote", "reliable")
func _request_repair(player_name: String) -> void:
	if not multiplayer.is_server() or planks >= max_planks:
		return
	_set_planks.rpc(planks + 1)
	var player := Game.current.find_player(player_name)
	if player:
		player.add_points.rpc_id(player.get_multiplayer_authority(), points_per_plank)


## Host: un zombi arranca una tabla. Devuelve si quedaba alguna.
func tear() -> bool:
	if planks <= 0:
		return false
	_set_planks.rpc(planks - 1)
	return true


## Host: todas las tablas puestas (potenciador Carpintero).
func repair_all() -> void:
	_set_planks.rpc(max_planks)


@rpc("authority", "call_local", "reliable")
func _set_planks(count: int) -> void:
	var torn := count < planks
	planks = count
	for i in max_planks:
		var plank := planks_root.get_child(i) as Node3D
		var show := i < planks
		if plank.visible and not show and torn and Game.current:
			Game.current.gore.splinters(plank.global_position, (outside.global_position - plank.global_position).normalized())
		plank.visible = show

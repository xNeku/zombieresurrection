class_name BuyDoor
extends Interactable
## Escombros o puerta que se compran para abrir una zona del mapa (sus zombis empiezan a salir).
## Al abrir, la animación "open" del AnimationPlayer de la escena (si hay) y se quita la colisión del `Blocker`.

## Zonas que se abren (las de los ZombieSpawn).
@export var opens_zones: PackedStringArray = []
@export var blocker: CollisionObject3D
@export var animation_player: AnimationPlayer

var is_open := false


func is_available(_player: Player) -> bool:
	return not is_open


func _used(_player: Player) -> void:
	ask_host(&"_request_open")


@rpc("any_peer", "call_remote", "reliable")
func _request_open() -> void:
	if multiplayer.is_server() and not is_open:
		_open.rpc()


@rpc("authority", "call_local", "reliable")
func _open() -> void:
	is_open = true
	monitorable = false
	if blocker:
		blocker.collision_layer = 0
	if animation_player and animation_player.has_animation(&"open"):
		animation_player.play(&"open")
	else:
		visible = false
	if multiplayer.is_server():
		Game.current.director.open_zones(opens_zones)
		if blocker:
			Game.current.director.nav.refresh_area(blocker)

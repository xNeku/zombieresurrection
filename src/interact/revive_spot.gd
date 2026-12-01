class_name ReviveSpot
extends Interactable
## Zona alrededor de un jugador caído: un compañero mantiene la tecla para levantarlo.

@export var player: Player


func is_available(other: Player) -> bool:
	return player.state == Player.State.DOWNED and other != player and other.is_alive()


func get_prompt(other: Player) -> String:
	prompt = "Levantar a " + player.display_name()
	return super.get_prompt(other)


func _ready() -> void:
	hold_time = player.revive_time
	monitorable = false


func _used(other: Player) -> void:
	player.revive.rpc_id(player.get_multiplayer_authority())
	other.add_points(50)

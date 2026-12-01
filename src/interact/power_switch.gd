class_name PowerSwitch
extends Interactable
## Palanca de la corriente: enciende las máquinas de bebidas y la Forja para todos.

@export var animation_player: AnimationPlayer


func is_available(_player: Player) -> bool:
	return Game.current != null and not Game.current.director.power_on


func _used(_player: Player) -> void:
	ask_host(&"_request_power")


@rpc("any_peer", "call_remote", "reliable")
func _request_power() -> void:
	if multiplayer.is_server():
		Game.current.director.set_power.rpc(true)
		_pull.rpc()


@rpc("authority", "call_local", "reliable")
func _pull() -> void:
	if animation_player and animation_player.has_animation(&"pull"):
		animation_player.play(&"pull")

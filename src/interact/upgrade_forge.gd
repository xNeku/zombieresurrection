class_name UpgradeForge
extends Interactable
## Forja: mejora el arma que llevas en la mano (más daño, cargador y munición, balas rojas). Necesita corriente.

@export var effect_scene: PackedScene


func is_available(player: Player) -> bool:
	var slot := player.current_weapon()
	return slot != null and not slot.upgraded


func get_prompt(player: Player) -> String:
	if Game.current and not Game.current.director.power_on:
		return "La Forja necesita corriente"
	prompt = "Forjar " + player.current_weapon().data.display_name
	return super.get_prompt(player)


func interact(player: Player) -> void:
	if Game.current and not Game.current.director.power_on:
		return
	super.interact(player)


func _used(player: Player) -> void:
	var slot := player.current_weapon()
	slot.upgraded = true
	slot.refill()
	player.give_weapon(slot.data, true)
	_forge_fx.rpc()


@rpc("any_peer", "call_local", "unreliable")
func _forge_fx() -> void:
	if effect_scene:
		var fx := effect_scene.instantiate() as Node3D
		Game.current.fx_root.add_child(fx)
		fx.global_position = global_position + Vector3(0, 1, 0)

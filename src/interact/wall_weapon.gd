class_name WallWeapon
extends Interactable
## Arma colgada en la pared: se compra; si ya la tienes, compras munición (más cara si está mejorada).

@export var weapon: WeaponData
## Dónde se cuelga el modelo del arma.
@export var display: Node3D
@export var label: Label3D


func _ready() -> void:
	if weapon and weapon.model and display:
		display.add_child(weapon.model.instantiate())
	cost = weapon.wall_cost if weapon else 0
	if label and weapon:
		label.text = "%s\n%d" % [weapon.display_name, weapon.wall_cost]


func current_cost(player: Player) -> int:
	var owned := player.has_weapon(weapon)
	if owned:
		return 2500 if owned.upgraded else weapon.ammo_cost()
	return weapon.wall_cost


func get_prompt(player: Player) -> String:
	prompt = ("Munición de " if player.has_weapon(weapon) else "Comprar ") + weapon.display_name
	return super.get_prompt(player)


func _used(player: Player) -> void:
	player.give_weapon(weapon)

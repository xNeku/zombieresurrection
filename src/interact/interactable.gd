class_name Interactable
extends Area3D
## Algo que se usa con la tecla de interactuar (E / X): puertas, armas de pared, caja, bebidas, barricadas...
## El jugador busca el más cercano en su InteractArea (capa 8, "interactables") y enseña `get_prompt()`.
## `interact()` corre en el ordenador del jugador que lo usa; si cambia algo del mundo, pide al host por RPC y el
## host lo avisa a todos (así todos ven la puerta abierta, la caja girando...).

@export var prompt := "Usar"
@export var cost := 0
## > 0: hay que mantener pulsado estos segundos (reparar, revivir, forjar).
@export var hold_time := 0.0
## Al mantener, se repite cada `hold_time` (reparar tablas).
@export var repeat := false


func _init() -> void:
	collision_layer = 128
	collision_mask = 0
	monitoring = false


## Si aparece el aviso para este jugador.
func is_available(_player: Player) -> bool:
	return true


func current_cost(_player: Player) -> int:
	return cost


func get_prompt(player: Player) -> String:
	var price := current_cost(player)
	var key := "[%s] " % player.key_label(&"interact")
	if hold_time > 0.0:
		key = "Mantén %s" % key
	if price <= 0:
		return key + prompt
	var color := "#d8c48a" if player.points >= price else "#a03020"
	return "%s%s  [color=%s]%d[/color]" % [key, prompt, color, price]


## Lo usa `player` (en su ordenador). Por defecto cobra y llama a `_used()`.
func interact(player: Player) -> void:
	var price := current_cost(player)
	if price > 0 and not player.spend(price):
		return
	_used(player)


func _used(_player: Player) -> void:
	pass


## Ayuda: ejecuta `method` en el host (directamente si ya somos el host).
func ask_host(method: StringName, args: Array = []) -> void:
	if multiplayer.is_server():
		callv(method, args)
	else:
		rpc_id.callv([1, method] + args)

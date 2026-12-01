class_name RoofHider
extends Area3D
## Tejado que se oculta cuando un jugador de este ordenador está dentro del edificio (vista isométrica).

@export var roof: Node3D

var _inside := 0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	body_entered.connect(func(body: Node3D) -> void: _count(body, 1))
	body_exited.connect(func(body: Node3D) -> void: _count(body, -1))


func _count(body: Node3D, delta: int) -> void:
	if body is Player and (body as Player).is_local():
		_inside = maxi(0, _inside + delta)
		roof.visible = _inside == 0

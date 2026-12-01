class_name Lava
extends Area3D
## Lava: quema a quien la pisa (lo mira el propio jugador con su Area "Feet"). Se salta.
## Con `lifetime` > 0 desaparece sola (la del jefe).

@export var damage_per_second := 35.0
@export var lifetime := 0.0


func _ready() -> void:
	if lifetime > 0.0:
		var fade := create_tween()
		fade.tween_interval(lifetime)
		fade.tween_property(self, ^"scale", Vector3(0.01, 1, 0.01), 0.6)
		fade.tween_callback(queue_free)

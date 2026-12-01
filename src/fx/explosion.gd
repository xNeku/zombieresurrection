class_name Explosion
extends Node3D
## Explosión (solo visual): bola de fuego, luz, onda y metralla. La animación está en su AnimationPlayer ("boom").

@onready var animation_player: AnimationPlayer = $AnimationPlayer


func play(radius: float) -> void:
	scale = Vector3.ONE * (radius / 3.5)
	animation_player.play(&"boom")
	animation_player.animation_finished.connect(func(_n: StringName) -> void: queue_free())

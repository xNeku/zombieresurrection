@tool
class_name ZombieSpawn
extends Marker3D
## Punto de salida de zombis. Solo se usa cuando su `zone` está abierta (las zonas se abren comprando puertas).
## Con `barricade`, el zombi sale fuera de la ventana y tiene que arrancar las tablas; sin ella sale del suelo.

@export var zone := "plaza"
@export var barricade: Barricade
## Para el jefe de las rondas 10, 20...
@export var boss_spawn := false


func _ready() -> void:
	add_to_group(&"zombie_spawns")
	if Engine.is_editor_hint():
		gizmo_extents = 0.6

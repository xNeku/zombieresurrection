class_name SpriteAnim
extends Resource
## Una animación de la hoja de sprites de los zombis: de qué animación 3D sale, cuántos fotogramas y a qué ritmo.
## La usa el horneador (tools/sprite_baker) para crear la hoja y el juego para leerla: un solo sitio para los dos.

@export var name: StringName
## Animación del modelo 3D (Universal Animation Library / KayKit).
@export var clip := ""
@export var frames := 8
@export var fps := 10.0
@export var loop := true
## Trozo de la animación 3D a hornear (0..1).
@export_range(0.0, 1.0) var clip_start := 0.0
@export_range(0.0, 1.0) var clip_end := 1.0
## Cuánto se encorva y levanta los brazos (ZombiePoser) en esta animación.
@export_range(0.0, 1.5) var zombie_pose := 1.0


func length() -> float:
	return frames / fps

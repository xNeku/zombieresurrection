class_name PowerUpData
extends Resource
## Potenciador que sueltan los zombis al morir (munición máxima, muerte instantánea...).

enum Kind { MAX_AMMO, INSTA_KILL, DOUBLE_POINTS, NUKE, CARPENTER, FIRE_SALE }

@export var kind := Kind.MAX_AMMO
@export var display_name := ""
## Runa que se ve flotando.
@export var glyph := "M"
@export var color := Color(1, 0.8, 0.3)
## Segundos que dura (los que duran).
@export var duration := 30.0
## Probabilidad relativa de salir.
@export var weight := 1.0

class_name PerkData
extends Resource
## Una bebida (perk) de las máquinas: se compra, dura hasta que te tumban.
## Lo que hace va en `stats` (mismas claves que los bufos: ver Player.STAT_KEYS).

@export var id: StringName
@export var display_name := ""
@export_multiline var description := ""
@export var cost := 2000
## Color de la máquina, de su luz y de su icono en el HUD.
@export var color := Color(0.7, 0.1, 0.1)
## Letra (runa) del icono en el HUD.
@export var glyph := "S"
## Si la máquina necesita la corriente encendida.
@export var needs_power := true
## Estadística -> cantidad que suma (porcentajes como 0.25 = +25 %).
@export var stats := {}

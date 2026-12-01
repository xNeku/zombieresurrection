class_name BuffData
extends Resource
## Bufo de roguelike: uno a elegir por jugador al acabar cada ronda; cada 5 rondas, uno para todo el grupo (votado).
## Lo que hace va en `stats` (ver Player.STAT_KEYS; los de grupo también usan las claves de RoundDirector.TEAM_KEYS).

enum Rarity { COMMON, RARE, LEGENDARY }

@export var id: StringName
@export var display_name := ""
@export_multiline var description := ""
@export var rarity := Rarity.COMMON
## Para todo el grupo (se vota cada 5 rondas) en vez de para un jugador.
@export var team := false
## Cuántas veces se puede coger (0 = sin límite).
@export var max_stacks := 0
@export var stats := {}


func weight() -> float:
	return [1.0, 0.35, 0.1][rarity]


func rarity_color() -> Color:
	return [Color(0.78, 0.74, 0.62), Color(1.0, 0.85, 0.3), Color(0.85, 0.45, 0.1)][rarity]

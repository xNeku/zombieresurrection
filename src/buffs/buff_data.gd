class_name BuffData
extends Resource
## Bufo de roguelike (como una bebida, pero se gana al acabar la ronda): uno a elegir entre 3 por jugador cada
## ronda; los MÍTICOS solo tras matar al jefe (rondas 10, 20...); cada 5 rondas uno para todo el grupo (votado).
## Lo que hace va en `stats` (claves de Player.STAT_KEYS; los de grupo también RoundDirector.TEAM_KEYS).
## Colores de rareza como los objetos de Diablo 2.

enum Rarity { COMMON, MAGIC, RARE, LEGENDARY, MYTHIC }

const RARITY_NAMES := ["Común", "Mágico", "Raro", "Legendario", "Mítico"]
const RARITY_COLORS := [Color(0.86, 0.84, 0.8), Color(0.45, 0.45, 1.0), Color(1.0, 1.0, 0.39), Color(0.78, 0.66, 0.42), Color(1.0, 0.42, 0.12)]
const RARITY_WEIGHTS := [1.0, 0.6, 0.3, 0.1, 1.0]

@export var id: StringName
@export var display_name := ""
## Frase corta de ambiente (se ve en dorado debajo de las estadísticas).
@export_multiline var description := ""
@export var rarity := Rarity.COMMON
## Para todo el grupo (se vota cada 5 rondas) en vez de para un jugador.
@export var team := false
## Cuántas veces se puede coger (0 = sin límite).
@export var max_stacks := 0
@export var stats := {}


func weight() -> float:
	return RARITY_WEIGHTS[rarity]


func rarity_color() -> Color:
	return RARITY_COLORS[rarity]


func rarity_name() -> String:
	return RARITY_NAMES[rarity]


## Líneas de estadística como en Diablo 2 ("+80 Vida máxima", "+35 % Recarga").
func stat_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	for key: String in stats:
		lines.append(describe(key, float(stats[key])))
	return lines


static func describe(key: String, value: float) -> String:
	var info: Array = STAT_TEXT.get(key, ["%+g " + key, 1.0])
	var text: String = info[0]
	if not "%" in text.replace("%%", ""):
		return text
	var shown := value * float(info[1])
	return text % (roundi(shown) if absf(shown - roundf(shown)) < 0.01 else shown)


## Clave -> [formato, multiplicador para mostrar]. Los % se guardan como 0.25.
const STAT_TEXT := {
	"max_health": ["%+d Vida máxima", 1.0], "move_speed": ["%+d %% Velocidad", 100.0], "sprint_speed": ["%+d %% Velocidad al correr", 100.0],
	"stamina": ["%+d %% Aguante", 100.0], "reload_speed": ["%+d %% Velocidad de recarga", 100.0], "fire_rate": ["%+d %% Cadencia", 100.0],
	"damage": ["%+d %% Daño", 100.0], "melee_damage": ["%+d %% Daño del cuchillo", 100.0], "mag_size": ["%+d %% Cargador", 100.0],
	"crit_chance": ["%+d %% Golpe crítico", 100.0], "pierce": ["Las balas atraviesan %+d zombi", 1.0], "dash_charges": ["%+d Esquiva", 1.0],
	"dash_cooldown": ["Esquiva un %d %% antes", 100.0], "points": ["%+d %% Puntos", 100.0], "heal_on_kill": ["%+d Vida al matar", 1.0],
	"regen": ["%+d %% Regeneración", 100.0], "explosion_immunity": ["Inmune a explosiones y lava", 0.0], "revive_speed": ["%+d %% Velocidad al levantar", 100.0],
	"weapon_slots": ["%+d Arma", 1.0], "explode_on_kill": ["%d %% de que estallen al morir", 100.0], "grenades": ["%+d Granada por ronda", 1.0],
	"grenade_radius": ["%+d %% Radio de las granadas", 100.0], "jump": ["%+d %% Altura de salto", 100.0], "max_perks": ["%+d Bebida", 1.0],
	"self_revives": ["Te levantas solo %d vez", 1.0], "ammo_regen": ["%+d Balas por segundo", 1.0], "extra_bullets": ["%+d Bala por disparo", 1.0],
	"wall_jump": ["Salta rebotando en las paredes", 0.0], "double_jump": ["%+d Salto en el aire", 1.0], "ricochet": ["%d %% de que la bala rebote", 100.0],
	"crit_explode": ["Los críticos explotan", 0.0], "burn": ["%d %% de prender fuego", 100.0], "phoenix": ["Te levantas solo %d vez por ronda", 1.0],
	"reaper": ["Matar con cuchillo llena el cargador", 0.0], "frenzy": ["Cada muerte seguida: %+d %% daño (hasta x10)", 100.0],
	"zombie_health": ["%+d %% Vida de los zombis", 100.0], "zombie_speed": ["%+d %% Velocidad de los zombis", 100.0],
	"zombie_damage": ["%+d %% Daño de los zombis", 100.0], "drop_chance": ["%+d %% Potenciadores", 100.0],
}

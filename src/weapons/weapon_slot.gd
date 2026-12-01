class_name WeaponSlot
extends RefCounted
## Un arma que lleva un jugador: sus datos, si está mejorada y la munición que le queda.

var data: WeaponData
var upgraded := false
var mag := 0
var reserve := 0


func _init(weapon: WeaponData, is_upgraded: bool = false) -> void:
	data = weapon
	upgraded = is_upgraded
	refill()


func refill() -> void:
	mag = max_mag()
	reserve = max_reserve()


func max_mag(extra: float = 0.0) -> int:
	return maxi(1, roundi(data.mag_size * (data.upgrade_mag if upgraded else 1.0) * (1.0 + extra)))


func max_reserve() -> int:
	return roundi(data.reserve * (data.upgrade_reserve if upgraded else 1.0))


func damage() -> float:
	return data.damage * (data.upgrade_damage if upgraded else 1.0)


## Texto para la red: "id" o "id+" si está mejorada.
func key() -> String:
	return String(data.id) + ("+" if upgraded else "")

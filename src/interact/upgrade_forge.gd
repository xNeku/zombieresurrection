class_name UpgradeForge
extends Interactable
## La Forja (mejora de armas): dejas el arma que llevas, el martillo la golpea (animación "forge" de su
## AnimationPlayer, con chispas en cada golpe) y sale con otro nombre, el doble de daño, más balas y una skin de
## lava. Tienes `take_time` segundos para recogerla o se pierde. Necesita corriente.
## Lo decide el host (`_request_forge`) y lo ven todos (`_start`).

enum Phase { IDLE, FORGING, READY }

@export var animation_player: AnimationPlayer
## Dónde se ve el arma mientras se forja.
@export var display: Node3D
@export var anvil_light: OmniLight3D
@export var take_time := 12.0

var phase := Phase.IDLE
var owner_name := ""
var weapon_id := ""
var _model: Node3D
var _timer := 0.0


func _ready() -> void:
	cost = 5000
	animation_player.animation_finished.connect(func(_n: StringName) -> void: _finish_forge())


func _powered() -> bool:
	return Game.current == null or Game.current.director.power_on


func is_available(player: Player) -> bool:
	match phase:
		Phase.IDLE:
			var slot := player.current_weapon()
			return slot != null and not slot.upgraded
		Phase.READY:
			return String(player.name) == owner_name
	return false


func current_cost(_player: Player) -> int:
	return cost if phase == Phase.IDLE else 0


func get_prompt(player: Player) -> String:
	if not _powered():
		return "La Forja necesita corriente"
	if phase == Phase.READY:
		prompt = "Coger " + WeaponCatalog.find(weapon_id).upgraded_name
	else:
		prompt = "Forjar " + player.current_weapon().data.display_name
	return super.get_prompt(player)


func interact(player: Player) -> void:
	if not _powered():
		return
	if phase == Phase.READY:
		player.give_weapon(WeaponCatalog.find(weapon_id), true)
		ask_host(&"_request_take")
		return
	super.interact(player)


func _used(player: Player) -> void:
	var slot := player.take_current_weapon()
	ask_host(&"_request_forge", [String(player.name), String(slot.data.id)])


@rpc("any_peer", "call_remote", "reliable")
func _request_forge(player_name: String, id: String) -> void:
	if multiplayer.is_server() and phase == Phase.IDLE:
		_start.rpc(player_name, id)


@rpc("authority", "call_local", "reliable")
func _start(player_name: String, id: String) -> void:
	phase = Phase.FORGING
	owner_name = player_name
	weapon_id = id
	_show(false)
	animation_player.play(&"forge")


## Golpe del martillo (pista de método de la animación "forge").
func _strike() -> void:
	if Game.current:
		Game.current.gore.sparks(display.global_position, Vector3.UP)
		Game.current.gore.sparks(display.global_position, Vector3(randf_range(-1, 1), 0.5, randf_range(-1, 1)))
		Game.current.gore.embers(display.global_position, 4)
	Events.camera_shake_requested.emit(0.06, 0.08)


func _finish_forge() -> void:
	if phase != Phase.FORGING:
		return
	phase = Phase.READY
	_timer = take_time
	_show(true)


func _process(delta: float) -> void:
	if phase == Phase.READY:
		_timer -= delta
		display.rotation.y += delta * 2.0
		anvil_light.light_energy = 2.5 + sin(Time.get_ticks_msec() * 0.01) * 0.8
		if _timer <= 0.0 and multiplayer.is_server():
			_reset.rpc()


@rpc("any_peer", "call_remote", "reliable")
func _request_take() -> void:
	if multiplayer.is_server() and phase == Phase.READY:
		_reset.rpc()


@rpc("authority", "call_local", "reliable")
func _reset() -> void:
	phase = Phase.IDLE
	owner_name = ""
	display.rotation = Vector3.ZERO
	anvil_light.light_energy = 1.0
	if _model:
		_model.queue_free()
		_model = null


func _show(upgraded: bool) -> void:
	if _model:
		_model.queue_free()
	var data := WeaponCatalog.find(weapon_id)
	_model = data.model.instantiate() as Node3D
	display.add_child(_model)
	if upgraded:
		for mesh in _model.find_children("*", "MeshInstance3D", true, false):
			(mesh as MeshInstance3D).material_overlay = WeaponCatalog.upgraded_overlay

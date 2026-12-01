class_name Grenade
extends Node3D
## Granada (o proyectil del lanzagranadas): vuela en parábola y explota por tiempo o al chocar (`impact`).
## Solo la copia del dueño (`visual_only = false`) hace daño (Player.blast); las demás solo se ven.

const GRAVITY := 14.0

@export var fuse := 1.6

var thrower: Player
var velocity := Vector3.ZERO
var damage := 0.0
var radius := 3.5
var impact := false
var visual_only := false
var _time := 0.0


func setup(owner_player: Player, origin: Vector3, launch: Vector3, blast_damage: float, blast_radius: float,
		explode_on_impact: bool, only_visual: bool) -> void:
	thrower = owner_player
	position = origin
	velocity = launch
	damage = blast_damage
	radius = blast_radius
	impact = explode_on_impact
	visual_only = only_visual


func _physics_process(delta: float) -> void:
	_time += delta
	if not impact:
		velocity.y -= GRAVITY * delta
	var next := global_position + velocity * delta
	var query := PhysicsRayQueryParameters3D.create(global_position, next, 1 | (4 if impact else 0))
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		if impact:
			global_position = hit.position
			_explode()
			return
		var n: Vector3 = hit.normal
		velocity = velocity.bounce(n) * 0.4
		next = hit.position + n * 0.05
	global_position = next
	rotation.x += delta * 8.0
	if _time >= (2.5 if impact else fuse):
		_explode()


func _explode() -> void:
	if not visual_only and is_instance_valid(thrower):
		thrower.blast(global_position, radius, damage, true)
	queue_free()

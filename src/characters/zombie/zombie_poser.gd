@tool
class_name ZombiePoser
extends SkeletonModifier3D
## Convierte cualquier animación humana en una de zombi: después de la animación, gira unos huesos un poco más
## (brazos hacia delante, espalda encorvada, cabeza caída) y añade un bamboleo. Va dentro del Skeleton3D.
## Lo usan el modelo 3D del jefe y el horneador de sprites (que cambia `strength` por animación).

## Hueso (nombre del humanoide) -> giro extra en grados (x, y, z, en los ejes del hueso).
@export var bone_offsets := {
	"Spine": Vector3(18, 0, 0),
	"Chest": Vector3(10, 0, 0),
	"Neck": Vector3(12, 0, 8),
	"Head": Vector3(10, 0, 12),
	"LeftUpperArm": Vector3(0, 0, 70),
	"RightUpperArm": Vector3(0, 0, -70),
}
@export_range(0.0, 1.5) var strength := 1.0
## Bamboleo de cabeza y tronco (grados y velocidad).
@export var sway_degrees := 6.0
@export var sway_speed := 2.2

var _time := 0.0


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or strength <= 0.0:
		return
	_time += delta
	var sway := sin(_time * sway_speed) * sway_degrees
	for bone_name: String in bone_offsets:
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		var degrees: Vector3 = bone_offsets[bone_name]
		if bone_name in ["Head", "Spine"]:
			degrees.z += sway
		var extra := Quaternion.from_euler(degrees * (deg_to_rad(1.0) * strength))
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone) * extra)

"""Genera la ropa de calle rota (y el cuerpo de zombi) a partir del cuerpo base de Quaternius.

Uso (Blender como módulo de Python, o `blender -b -P`):
    python tools/blender/make_clothes.py

Cada prenda sale de las caras del cuerpo base (mismo esqueleto y mismos pesos), se infla un poco hacia fuera,
se le hacen rotos y se pinta en colores por vértice:
    R = mugre, G = sangre, B = dibujo de cuadros (franela)
El shader `world_lit` usa esos canales (`use_wear_mask`): así una sola prenda vale para supervivientes (limpia)
y zombis (sangre), y el color de la tela se elige en el material (.tres), no aquí.
Salida: assets/models/survivors/*.glb
"""
import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Vector, noise

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BODY = os.path.join(ROOT, "assets/models/quaternius/Universal Base Characters[Standard]/Base Characters/Godot - UE/Superhero_Male_FullBody.gltf")
OUT = os.path.join(ROOT, "assets/models/survivors")

# Prendas: huesos que cubren, hasta dónde del hueso (0 = cabeza del hueso, 1 = cola), cuánto se inflan y
# cuánto se rompen.
GARMENTS = {
	"tshirt": {
		"bones": {"spine_01": (0, 1), "spine_02": (0, 1), "spine_03": (0, 1), "clavicle_l": (0, 1), "clavicle_r": (0, 1),
				"upperarm_l": (0, 0.45), "upperarm_r": (0, 0.45), "pelvis": (0.55, 1)},
		"offset": 0.012, "holes": 0.16, "fray": 0.45, "seed": 3,
	},
	"jacket": {
		"bones": {"spine_01": (0, 1), "spine_02": (0, 1), "spine_03": (0, 1), "clavicle_l": (0, 1), "clavicle_r": (0, 1),
				"upperarm_l": (0, 1), "upperarm_r": (0, 1), "lowerarm_l": (0, 0.85), "lowerarm_r": (0, 0.85),
				"pelvis": (0.25, 1)},
		"offset": 0.024, "holes": 0.12, "fray": 0.35, "seed": 7,
	},
	"pants": {
		"bones": {"pelvis": (-1, 0.6), "thigh_l": (0, 1), "thigh_r": (0, 1), "calf_l": (0, 0.9), "calf_r": (0, 0.9)},
		"offset": 0.011, "holes": 0.14, "fray": 0.4, "seed": 11,
	},
	"shoes": {
		"bones": {"calf_l": (0.86, 2), "calf_r": (0.86, 2), "foot_l": (-1, 2), "foot_r": (-1, 2), "ball_l": (-1, 2),
				"ball_r": (-1, 2), "ball_leaf_l": (-1, 2), "ball_leaf_r": (-1, 2)},
		"offset": 0.016, "holes": 0.0, "fray": 0.0, "seed": 13,
	},
}


def reset() -> None:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=BODY)


def bone_param(arm, bone_name: str, p: Vector) -> float:
	"""Dónde cae el punto a lo largo del hueso (0 = cabeza, 1 = cola), en el espacio del mundo."""
	bone = arm.data.bones[bone_name]
	head = arm.matrix_world @ bone.head_local
	tail = arm.matrix_world @ bone.tail_local
	axis = tail - head
	return (p - head).dot(axis) / max(axis.length_squared, 1e-6)


def dominant_bone(obj, vert) -> str:
	best, best_w = "", -1.0
	for g in vert.groups:
		if g.weight > best_w:
			best, best_w = obj.vertex_groups[g.group].name, g.weight
	return best


def paint(obj, seed: int, blood_spots: int, plaid: bool) -> None:
	"""Colores por vértice: R mugre, G sangre, B cuadros."""
	mesh = obj.data
	for old in list(mesh.color_attributes):
		mesh.color_attributes.remove(old)
	attr = mesh.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
	mesh.color_attributes.active_color_name = attr.name
	mesh.color_attributes.render_color_index = 0
	rng = random.Random(seed)
	verts = [obj.matrix_world @ v.co for v in mesh.vertices]
	min_z = min(v.z for v in verts)
	spots = [(Vector((rng.uniform(-0.2, 0.2), rng.uniform(-0.15, 0.15), rng.uniform(0.6, 1.6))), rng.uniform(0.06, 0.16))
			for _ in range(blood_spots)]
	for loop in mesh.loops:
		p = verts[loop.vertex_index]
		grime = 0.35 + 0.45 * noise.noise(p * 9.0 + Vector((seed, 0, 0)))
		grime += max(0.0, 0.5 - (p.z - min_z) * 1.2)  # más sucio abajo
		blood = 0.0
		for c, r in spots:
			d = (p - c).length
			blood = max(blood, 1.0 - d / r + 0.3 * noise.noise(p * 25.0))
		# chorreones: la sangre cae hacia abajo
		drip = noise.noise(Vector((p.x * 30.0, p.y * 30.0, seed))) * 0.5 + 0.5
		blood = max(blood, (drip - 0.78) * 4.0 * min(1.0, p.z))
		pattern = 0.0
		if plaid:
			a = math.sin(p.z * 70.0) > 0.4
			b = math.sin((p.x + p.y) * 70.0) > 0.4
			pattern = 1.0 if (a or b) else 0.0
			pattern = 0.5 * pattern + (0.5 if (a and b) else 0.0)
		attr.data[loop.index].color = (min(1, max(0, grime)), min(1, max(0, blood)), pattern, 1.0)


def make_garment(name: str, spec: dict) -> None:
	reset()
	arm = bpy.data.objects["Armature"]
	body = bpy.data.objects["SuperHero_Male"]
	for o in list(bpy.data.objects):
		if o not in (arm, body):
			bpy.data.objects.remove(o, do_unlink=True)
	body.name = name
	body.data.name = name
	rng = random.Random(spec["seed"])
	bm = bmesh.new()
	bm.from_mesh(body.data)
	bm.verts.ensure_lookup_table()
	deform = bm.verts.layers.deform.active
	mesh_verts = body.data.vertices

	def keep(face) -> bool:
		votes = 0
		for v in face.verts:
			bone = dominant_bone(body, mesh_verts[v.index])
			if bone not in spec["bones"]:
				continue
			lo, hi = spec["bones"][bone]
			t = bone_param(arm, bone, body.matrix_world @ v.co)
			if lo <= t <= hi:
				votes += 1
		return votes * 2 > len(face.verts)

	remove = [f for f in bm.faces if not keep(f)]
	bmesh.ops.delete(bm, geom=remove, context="FACES")
	# rotos: agujeros por ruido + bordes deshilachados
	if spec["holes"] > 0:
		holes = [f for f in bm.faces
				if noise.noise(f.calc_center_median() * 14.0 + Vector((spec["seed"], 0, 0))) > 1.0 - spec["holes"] * 3.0]
		bmesh.ops.delete(bm, geom=holes, context="FACES")
	for _ in range(2):
		edge = [f for f in bm.faces if any(e.is_boundary for e in f.edges) and rng.random() < spec["fray"]]
		bmesh.ops.delete(bm, geom=edge, context="FACES")
	loose = [v for v in bm.verts if not v.link_faces]
	bmesh.ops.delete(bm, geom=loose, context="VERTS")
	bm.normal_update()
	for v in bm.verts:
		v.co += v.normal * spec["offset"]
	bm.to_mesh(body.data)
	bm.free()
	paint(body, spec["seed"], 5, name in ("tshirt", "jacket"))
	mat = bpy.data.materials.new(name)
	body.data.materials.clear()
	body.data.materials.append(mat)
	export(name, [arm, body])


def make_zombie_body() -> None:
	"""El cuerpo base con heridas (sangre en G) para los zombis: el color de la piel lo pone su material."""
	reset()
	arm = bpy.data.objects["Armature"]
	body = bpy.data.objects["SuperHero_Male"]
	for o in list(bpy.data.objects):
		if o not in (arm, body):
			bpy.data.objects.remove(o, do_unlink=True)
	body.name = "ZombieBody"
	paint(body, 21, 9, False)
	# sin las texturas del glTF original (pesan megas): la piel la pone el material en Godot (mismo UV)
	mat = bpy.data.materials.new("ZombieSkin")
	body.data.materials.clear()
	body.data.materials.append(mat)
	export("body_zombie", [arm, body])


def export(name: str, objects: list) -> None:
	bpy.ops.object.select_all(action="DESELECT")
	for o in objects:
		o.select_set(True)
	os.makedirs(OUT, exist_ok=True)
	bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), use_selection=True, export_format="GLB",
			export_animations=False, export_skins=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
	print("OK", name)


if __name__ == "__main__":
	for garment_name, garment in GARMENTS.items():
		make_garment(garment_name, garment)
	make_zombie_body()
	sys.exit(0)

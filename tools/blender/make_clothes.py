"""Genera la ropa de calle rota, los cuerpos (normal, gordo, mujer, zombi) y los accesorios de los personajes a
partir del cuerpo base de Quaternius.

Uso (Blender como módulo de Python, o `blender -b -P`):
    python tools/blender/make_clothes.py [solo_estos ...]

- Cuerpos: el base deformado (barriga, pecho, cintura...) sin tocar el esqueleto ni los pesos, así le valen todas
  las animaciones. La piel (textura y color) la pone el material en Godot.
- Prendas: salen de las caras del cuerpo (mismo esqueleto y pesos), se inflan, se rompen y se pintan en los vértices:
      R = mugre, G = sangre, B = dibujo (cuadros, rayas, estampado, camuflaje)
  El shader `world_lit` (`use_wear_mask`) usa esos canales; el color de la tela va en el material (.tres).
- Accesorios (gafas, pendientes, mochila): mallas pesadas a un solo hueso, así quedan exactas sobre el personaje.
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
FRONT = Vector((0, -1, 0))  # el personaje mira hacia -Y

TORSO = {"spine_01": (0, 1), "spine_02": (0, 1), "spine_03": (0, 1)}
SHORT_SLEEVES = {"clavicle_l": (0, 1), "clavicle_r": (0, 1), "upperarm_l": (0, 0.45), "upperarm_r": (0, 0.45)}
LONG_SLEEVES = {"clavicle_l": (0, 1), "clavicle_r": (0, 1), "upperarm_l": (0, 1), "upperarm_r": (0, 1), "lowerarm_l": (0, 0.85), "lowerarm_r": (0, 0.85)}
FEET = {"foot_l": (-1, 2), "foot_r": (-1, 2), "ball_l": (-1, 2), "ball_r": (-1, 2), "ball_leaf_l": (-1, 2), "ball_leaf_r": (-1, 2)}
# Prendas: cuerpo, huesos que cubren (de dónde a dónde del hueso: 0 cabeza, 1 cola), inflado, rotos y dibujo.
GARMENTS = {
	"tshirt": {"body": "base", "bones": {**TORSO, **SHORT_SLEEVES, "pelvis": (0.55, 1)}, "offset": 0.012, "holes": 0.16, "fray": 0.45, "seed": 3, "pattern": "plaid"},
	"tshirt_print": {"body": "base", "bones": {**TORSO, **SHORT_SLEEVES, "pelvis": (0.55, 1)}, "offset": 0.012, "holes": 0.06, "fray": 0.25, "seed": 31, "pattern": "print"},
	"jacket": {"body": "base", "bones": {**TORSO, **LONG_SLEEVES, "pelvis": (0.25, 1)}, "offset": 0.024, "holes": 0.12, "fray": 0.35, "seed": 7, "pattern": "plaid"},
	"tanktop": {"body": "base", "bones": {**TORSO, "pelvis": (0.55, 1)}, "offset": 0.011, "holes": 0.08, "fray": 0.3, "seed": 17, "pattern": None, "max_z_front": 1.44},
	"pants": {"body": "base", "bones": {"pelvis": (-1, 0.6), "thigh_l": (0, 1), "thigh_r": (0, 1), "calf_l": (0, 0.9), "calf_r": (0, 0.9)},
		"offset": 0.011, "holes": 0.14, "fray": 0.4, "seed": 11, "pattern": None},
	"cargo": {"body": "base", "bones": {"pelvis": (-1, 0.6), "thigh_l": (0, 1), "thigh_r": (0, 1), "calf_l": (0, 0.78), "calf_r": (0, 0.78)},
		"offset": 0.016, "holes": 0.08, "fray": 0.3, "seed": 19, "pattern": "camo", "pockets": True},
	"shorts": {"body": "base", "bones": {"pelvis": (-1, 0.6), "thigh_l": (0, 0.6), "thigh_r": (0, 0.6)}, "offset": 0.014, "holes": 0.05, "fray": 0.5, "seed": 23, "pattern": None},
	"shoes": {"body": "base", "bones": {"calf_l": (0.86, 2), "calf_r": (0.86, 2), **FEET}, "offset": 0.016, "holes": 0.0, "fray": 0.0, "seed": 13, "pattern": None},
	"boots": {"body": "base", "bones": {"calf_l": (0.62, 2), "calf_r": (0.62, 2), **FEET}, "offset": 0.022, "holes": 0.0, "fray": 0.0, "seed": 29, "pattern": None},
	# gordo
	"tshirt_fat": {"body": "fat", "bones": {**TORSO, **SHORT_SLEEVES, "pelvis": (0.45, 1)}, "offset": 0.012, "holes": 0.1, "fray": 0.35, "seed": 41, "pattern": None},
	"cardigan_fat": {"body": "fat", "bones": {**TORSO, **LONG_SLEEVES, "pelvis": (0.1, 1)}, "offset": 0.028, "holes": 0.08, "fray": 0.3, "seed": 43,
		"pattern": "plaid", "open_front": 0.075},
	"pants_fat": {"body": "fat", "bones": {"pelvis": (-1, 0.5), "thigh_l": (0, 1), "thigh_r": (0, 1), "calf_l": (0, 0.9), "calf_r": (0, 0.9)},
		"offset": 0.013, "holes": 0.08, "fray": 0.3, "seed": 47, "pattern": None},
	# mujer
	"bra": {"body": "female", "bones": {"spine_03": (0, 0.6), "spine_02": (0.5, 1)}, "offset": 0.008, "holes": 0.0, "fray": 0.0, "seed": 53, "pattern": None,
		"band": (1.25, 1.43)},
	"trackpants": {"body": "female", "bones": {"pelvis": (-1, 0.6), "thigh_l": (0, 1), "thigh_r": (0, 1), "calf_l": (0, 0.92), "calf_r": (0, 0.92)},
		"offset": 0.014, "holes": 0.05, "fray": 0.25, "seed": 59, "pattern": "stripes"},
}


def reset() -> None:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=BODY)


def falloff(p: Vector, center: Vector, radius: Vector) -> float:
	"""1 en el centro de un elipsoide, 0 en su borde."""
	d = Vector(((p.x - center.x) / radius.x, (p.y - center.y) / radius.y, (p.z - center.z) / radius.z)).length
	return max(0.0, 1.0 - d) ** 1.5


def dominant_bone(obj, vert) -> str:
	best, best_w = "", -1.0
	for g in vert.groups:
		if g.weight > best_w:
			best, best_w = obj.vertex_groups[g.group].name, g.weight
	return best


def morph(body, kind: str) -> None:
	"""Deforma el cuerpo en reposo (los pesos no cambian: le valen todas las animaciones)."""
	if kind == "base":
		return
	mesh = body.data
	normals = [v.normal.copy() for v in mesh.vertices]
	for i, v in enumerate(mesh.vertices):
		p = body.matrix_world @ v.co
		n = normals[i]
		bone = dominant_bone(body, v)
		shift = Vector()
		if kind == "fat":
			belly = falloff(p, Vector((0, -0.04, 1.08)), Vector((0.34, 0.26, 0.34)))
			shift += FRONT * 0.24 * belly + Vector((math.copysign(0.08, p.x) if abs(p.x) > 0.01 else 0, 0, -0.03)) * belly
			if 0.86 < p.z < 1.48 and abs(p.x) < 0.3:
				w = max(0.0, 1.0 - abs(p.z - 1.15) / 0.33)
				shift.x += p.x * 0.28 * w
				if p.y > 0.02:
					shift.y += 0.03 * w
			for side in (-1, 1):
				shift += (n * 0.03 + FRONT * 0.015) * falloff(p, Vector((side * 0.09, -0.1, 1.33)), Vector((0.1, 0.1, 0.09)))
			if bone.startswith(("upperarm", "thigh", "calf", "neck")):
				shift += n * 0.02
			elif bone.startswith("lowerarm"):
				shift += n * 0.012
			if bone == "Head" and p.z < 1.68 and p.y < 0.03:
				shift += n * 0.008  # papada y mofletes
		elif kind == "female":
			for side in (-1, 1):
				breast = falloff(p, Vector((side * 0.085, -0.1, 1.32)), Vector((0.12, 0.12, 0.12)))
				shift += (n * 0.45 + FRONT * 0.55 + Vector((0, 0, 0.1))) * 0.13 * breast
			if 1.0 < p.z < 1.24 and abs(p.x) < 0.3:
				w = 1.0 - abs(p.z - 1.12) / 0.12
				shift.x -= p.x * 0.11 * w
				shift.y -= (p.y - 0.02) * 0.06 * w
			if 0.78 < p.z < 1.0 and abs(p.x) < 0.3:
				shift.x += p.x * 0.1 * (1.0 - abs(p.z - 0.89) / 0.11)
			if p.z > 1.38 and abs(p.x) > 0.12 and not bone.startswith(("upperarm", "lowerarm", "hand")):
				shift.x -= p.x * 0.1  # hombros más estrechos
			if bone.startswith(("upperarm", "lowerarm")):
				shift -= n * 0.016
				shift.x -= math.copysign(0.025, p.x)
			if bone.startswith("neck"):
				shift -= n * 0.012
			if 1.0 < p.z < 1.3 and p.y < -0.05 and abs(p.x) < 0.12:
				shift.y += 0.012  # menos abdominales
			if bone == "Head" and p.z < 1.67:
				shift.x -= p.x * 0.12  # mandíbula más fina
			if bone.startswith("thigh"):
				shift += n * 0.01
		v.co = body.matrix_world.inverted() @ (p + shift)
	mesh.update()


def bone_param(arm, bone_name: str, p: Vector) -> float:
	bone = arm.data.bones[bone_name]
	head = arm.matrix_world @ bone.head_local
	tail = arm.matrix_world @ bone.tail_local
	axis = tail - head
	return (p - head).dot(axis) / max(axis.length_squared, 1e-6)


def pattern_value(kind, p: Vector, n: Vector, seed: int) -> float:
	if kind == "plaid":
		a = math.sin(p.z * 70.0) > 0.4
		b = math.sin((p.x + p.y) * 70.0) > 0.4
		return 0.5 * float(a or b) + (0.5 if (a and b) else 0.0)
	if kind == "stripes":
		# dos rayas por el lado de fuera de cada pierna
		outer = abs(n.x) > 0.45 and (n.x > 0) == (p.x > 0)
		return 1.0 if outer and abs(p.y - 0.035) < 0.03 else 0.0
	if kind == "print":
		# estampado en el pecho: marco y un dibujo dentro
		if p.y < -0.05 and 1.2 < p.z < 1.38 and abs(p.x) < 0.09:
			inner = abs(p.x) < 0.075 and 1.215 < p.z < 1.365
			return 1.0 if not inner or noise.noise(Vector((p.x * 40, p.z * 40, seed))) > 0.15 else 0.0
		return 0.0
	if kind == "camo":
		return 1.0 if noise.noise(p * 9.0 + Vector((seed, 0, 0))) > 0.1 else (0.5 if noise.noise(p * 13.0) > 0.35 else 0.0)
	return 0.0


def paint(obj, seed: int, blood_spots: int, pattern) -> None:
	"""Colores por vértice: R mugre, G sangre, B dibujo."""
	mesh = obj.data
	for old in list(mesh.color_attributes):
		mesh.color_attributes.remove(old)
	attr = mesh.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
	mesh.color_attributes.active_color_name = attr.name
	mesh.color_attributes.render_color_index = 0
	rng = random.Random(seed)
	verts = [obj.matrix_world @ v.co for v in mesh.vertices]
	normals = [v.normal for v in mesh.vertices]
	min_z = min(v.z for v in verts)
	spots = [(Vector((rng.uniform(-0.2, 0.2), rng.uniform(-0.15, 0.15), rng.uniform(0.6, 1.6))), rng.uniform(0.06, 0.16)) for _ in range(blood_spots)]
	for loop in mesh.loops:
		p = verts[loop.vertex_index]
		grime = 0.35 + 0.45 * noise.noise(p * 9.0 + Vector((seed, 0, 0))) + max(0.0, 0.5 - (p.z - min_z) * 1.2)
		blood = 0.0
		for c, r in spots:
			blood = max(blood, 1.0 - (p - c).length / r + 0.3 * noise.noise(p * 25.0))
		drip = noise.noise(Vector((p.x * 30.0, p.y * 30.0, seed))) * 0.5 + 0.5
		blood = max(blood, (drip - 0.78) * 4.0 * min(1.0, p.z))
		attr.data[loop.index].color = (min(1, max(0, grime)), min(1, max(0, blood)), pattern_value(pattern, p, normals[loop.vertex_index], seed), 1.0)


def prepare(kind: str):
	reset()
	arm = bpy.data.objects["Armature"]
	body = bpy.data.objects["SuperHero_Male"]
	for o in list(bpy.data.objects):
		if o not in (arm, body):
			bpy.data.objects.remove(o, do_unlink=True)
	morph(body, kind)
	return arm, body


def make_garment(name: str, spec: dict) -> None:
	arm, body = prepare(spec["body"])
	body.name = name
	body.data.name = name
	rng = random.Random(spec["seed"])
	bm = bmesh.new()
	bm.from_mesh(body.data)
	mesh_verts = body.data.vertices

	def keep(face) -> bool:
		c = body.matrix_world @ face.calc_center_median()
		if "band" in spec and not (spec["band"][0] <= c.z <= spec["band"][1]):
			return False
		if "max_z_front" in spec and c.z > spec["max_z_front"] and c.y < 0.0:
			return False
		if "open_front" in spec and abs(c.x) < spec["open_front"] and c.y < -0.04 and c.z > 1.0:
			return False
		votes = 0
		for v in face.verts:
			bone = dominant_bone(body, mesh_verts[v.index])
			if bone in spec["bones"]:
				lo, hi = spec["bones"][bone]
				if lo <= bone_param(arm, bone, body.matrix_world @ v.co) <= hi:
					votes += 1
		return votes * 2 > len(face.verts)

	bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(f)], context="FACES")
	if spec["holes"] > 0:
		holes = [f for f in bm.faces if noise.noise(f.calc_center_median() * 14.0 + Vector((spec["seed"], 0, 0))) > 1.0 - spec["holes"] * 3.0]
		bmesh.ops.delete(bm, geom=holes, context="FACES")
	for _ in range(2):
		edge = [f for f in bm.faces if any(e.is_boundary for e in f.edges) and rng.random() < spec["fray"]]
		bmesh.ops.delete(bm, geom=edge, context="FACES")
	bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
	bm.normal_update()
	for v in bm.verts:
		v.co += v.normal * spec["offset"]
	if spec.get("pockets"):
		# bolsillos laterales de pantalón militar: el lado de fuera de cada muslo, más hinchado
		bm.normal_update()
		side = [f for f in bm.faces if abs(f.normal.x) > 0.7 and (f.normal.x > 0) == (f.calc_center_median().x > 0)
				and 0.62 < (body.matrix_world @ f.calc_center_median()).z < 0.82]
		dup = bmesh.ops.duplicate(bm, geom=side)
		for v in [e for e in dup["geom"] if isinstance(e, bmesh.types.BMVert)]:
			v.co += Vector((math.copysign(0.03, v.co.x), 0, 0))
	bm.to_mesh(body.data)
	bm.free()
	paint(body, spec["seed"], 5, spec["pattern"])
	_plain_material(body, name)
	export(name, [arm, body])


def make_body(name: str, kind: str, blood_spots: int) -> None:
	arm, body = prepare(kind)
	body.name = name
	paint(body, 21, blood_spots, None)
	_plain_material(body, name)  # la piel (textura y color) la pone el material en Godot (mismo UV)
	export(name, [arm, body])


def _plain_material(obj, name: str) -> None:
	mat = bpy.data.materials.new(name)
	obj.data.materials.clear()
	obj.data.materials.append(mat)


def _rigid(arm, name: str, bone: str, parts: list) -> None:
	"""Accesorio: cajas y esferas (centro, tamaño) pesadas al 100 % a un hueso."""
	bm = bmesh.new()
	for kind, center, size in parts:
		if kind == "box":
			geom = bmesh.ops.create_cube(bm, size=1.0)
			for v in geom["verts"]:
				v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2])) + Vector(center)
		else:
			geom = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=size[0])
			for v in geom["verts"]:
				v.co += Vector(center)
	mesh = bpy.data.meshes.new(name)
	bm.to_mesh(mesh)
	bm.free()
	obj = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(obj)
	obj.parent = arm
	group = obj.vertex_groups.new(name=bone)
	group.add(list(range(len(mesh.vertices))), 1.0, "REPLACE")
	obj.modifiers.new("Armature", "ARMATURE").object = arm
	paint(obj, 7, 0, None)
	_plain_material(obj, name)
	export(name, [arm, obj])


def make_accessories() -> None:
	arm, body = prepare("base")
	bpy.data.objects.remove(body, do_unlink=True)
	# gafas de pasta (delante de los ojos: z 1.70, y -0.085)
	_rigid(arm, "glasses", "Head", [
		("box", (-0.035, -0.097, 1.7), (0.042, 0.006, 0.03)), ("box", (0.035, -0.097, 1.7), (0.042, 0.006, 0.03)),
		("box", (0, -0.097, 1.705), (0.03, 0.006, 0.008)), ("box", (-0.062, -0.04, 1.705), (0.005, 0.11, 0.006)),
		("box", (0.062, -0.04, 1.705), (0.005, 0.11, 0.006))])
	# pendientes (lóbulos)
	_rigid(arm, "earrings", "Head", [("sphere", (-0.096, 0.02, 1.645), (0.013,)), ("sphere", (0.096, 0.02, 1.645), (0.013,))])
	# mochila (a la espalda: y > 0.16)
	_rigid(arm, "backpack", "spine_03", [("box", (0, 0.25, 1.3), (0.3, 0.16, 0.38)), ("box", (0, 0.34, 1.22), (0.22, 0.05, 0.16)),
		("box", (-0.11, 0.07, 1.36), (0.04, 0.2, 0.3)), ("box", (0.11, 0.07, 1.36), (0.04, 0.2, 0.3))])


def export(name: str, objects: list) -> None:
	bpy.ops.object.select_all(action="DESELECT")
	for o in objects:
		o.select_set(True)
	os.makedirs(OUT, exist_ok=True)
	bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), use_selection=True, export_format="GLB",
			export_animations=False, export_skins=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
	print("OK", name)


if __name__ == "__main__":
	only = sys.argv[1:]
	for garment_name, garment in GARMENTS.items():
		if not only or garment_name in only:
			make_garment(garment_name, garment)
	for body_name, kind, spots in [("body_zombie", "base", 9), ("body_fat", "fat", 0), ("body_female", "female", 0)]:
		if not only or body_name in only:
			make_body(body_name, kind, spots)
	if not only or "accessories" in only:
		make_accessories()
	sys.exit(0)

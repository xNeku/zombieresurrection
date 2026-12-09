"""Hornea los zombis 3D a VAT (vertex animation textures): cada zombi es UNA malla reducida y sus animaciones van
guardadas en texturas (posición de cada vértice en cada fotograma). En el juego la tarjeta gráfica mueve los vértices
sola (zombie_vat.gdshader) y todos los zombis de un tipo se dibujan de una vez (ZombieRenderer, MultiMesh).

Uso:  python tools/blender/bake_zombies.py          (Blender como módulo de Python, `bpy`)
Salida por variante en assets/models/zombies/:
  <v>.glb             malla en reposo; colores por vértice, UV.x = brillo propio (ojos), UV2.x = índice del vértice
  <v>_pos_hi.png      posición (16 bits por eje dentro de la caja `min`..`max`): byte alto
  <v>_pos_lo.png      byte bajo
  <v>_nrm.png         normal (0..1)
  <v>_vat.json        caja, fotogramas por animación y número de vértices (lo lee tools/zombie_types.py)
Una fila de textura = un fotograma; una columna = un vértice. Las animaciones en bucle llevan un fotograma extra
(igual al primero) para que el shader pueda interpolar al dar la vuelta.
"""
import json
import math
import os
import sys

import bpy
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
Q = os.path.join(ROOT, "assets/models/quaternius")
UAL1 = os.path.join(Q, "Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb")
UAL2 = os.path.join(Q, "Universal Animation Library 2[Standard]/Unreal-Godot/UAL2_Standard.glb")
FACE = os.path.join(Q, "Universal Base Characters[Standard]/Base Characters/Godot - UE/Superhero_Male_FullBody.gltf")
HAIR = os.path.join(Q, "Universal Base Characters[Standard]/Hairstyles/Rigged to Head Bone/glTF (Godot -Unreal)/")
CLOTHES = os.path.join(ROOT, "assets/models/survivors/")
OUT = os.path.join(ROOT, "assets/models/zombies/")
FPS = 15.0
TARGET_VERTS = 1800
## Versión ligera para los zombis lejanos o cuando hay muchos (LOD): mismas animaciones, muchos menos vértices.
LOD_VERTS = 500
SKIN_TEXTURE_AVG = (0.8, 0.6, 0.5)
BLOOD = (0.32, 0.02, 0.02)

# Animaciones del juego -> animación de origen (las de `src/zombies/zombie_anims.tres`, mismo orden de nombres).
# Se pueden cambiar con el Taller de animaciones; `speed` acelera la animación de origen; `stride` = lo que avanza la
# animación (m/s, medido siguiendo el pie apoyado; Zombie_Walk con su root motion): el juego la reproduce a
# velocidad_del_zombi / stride para que los pies no patinen.
CLIPS = [
	("idle", "Zombie_Idle_Loop", True, 1.0, 0.0), ("walk", "Zombie_Walk_Fwd_Loop", True, 1.0, 1.05), ("run", "Jog_Fwd_Loop", True, 1.0, 5.29),
	("attack", "Zombie_Scratch", False, 1.0, 0.0), ("hit", "Hit_Chest", False, 1.0, 0.0), ("death", "Death01", False, 1.0, 0.0),
	("tear", "Zombie_Scratch", True, 1.0, 0.0), ("slam", "Sword_Heavy_Combo", False, 1.0, 0.0), ("roar", "Spell_Simple_Enter", False, 1.0, 0.0),
	("charge", "Sprint_Loop", True, 1.0, 7.76), ("sprint", "Sprint_Loop", True, 1.0, 7.76),
]

# Variantes: piezas (archivo, color, sangre, mugre, dibujo) — los mismos colores que los .tres de los zombis 2D de antes.
VARIANTS = {
	"zombie_a": {"skin": (0.5, 0.66, 0.45), "skin_blood": 0.85, "hair": ("Hair_Buzzed.gltf", (0.12, 0.1, 0.09)), "beard": None,
		"clothes": [("tshirt", (0.6, 0.56, 0.48), 0.9, 0.6, None), ("pants", (0.17, 0.21, 0.3), 0.6, 0.6, None), ("shoes", (0.13, 0.11, 0.1), 0.4, 0.6, None)]},
	"zombie_b": {"skin": (0.75, 0.72, 0.66), "skin_blood": 0.7, "hair": ("Hair_Long.gltf", (0.45, 0.43, 0.4)), "beard": None,
		"clothes": [("jacket", (0.42, 0.07, 0.05), 0.8, 0.6, (0.07, 0.04, 0.03, 0.85)), ("pants", (0.27, 0.2, 0.13), 0.6, 0.6, None), ("shoes", (0.1, 0.08, 0.07), 0.4, 0.6, None)]},
	"zombie_c": {"skin": (0.5, 0.66, 0.45), "skin_blood": 0.85, "hair": ("Hair_SimpleParted.gltf", (0.12, 0.1, 0.09)), "beard": ("Hair_Beard.gltf", (0.45, 0.43, 0.4)),
		"clothes": [("pants", (0.45, 0.22, 0.07), 0.8, 0.6, None), ("shoes", (0.1, 0.08, 0.07), 0.5, 0.6, None)]},
}


def smoothstep(a: float, b: float, x: float) -> float:
	t = min(1.0, max(0.0, (x - a) / (b - a)))
	return t * t * (3 - 2 * t)


def wear_color(base, wear, blood_amount: float, grime: float, pattern) -> tuple:
	"""La misma cuenta que world_lit.gdshader (use_wear_mask): R mugre, G sangre, B dibujo."""
	r, g, b = base
	if pattern:
		r, g, b = (r + (pattern[0] - r) * wear[2] * pattern[3], g + (pattern[1] - g) * wear[2] * pattern[3], b + (pattern[2] - b) * wear[2] * pattern[3])
	k = 1.0 - wear[0] * grime * 0.6
	r, g, b = r * k, g * k, b * k
	blood = smoothstep(0.35, 0.55, wear[1] * blood_amount * 1.6)
	return (r + (BLOOD[0] - r) * blood, g + (BLOOD[1] - g) * blood, b + (BLOOD[2] - b) * blood)


def import_into(path: str, rig):
	"""Importa un glTF y deja solo sus mallas, pegadas a nuestro esqueleto."""
	before = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=path)
	meshes = []
	for o in set(bpy.data.objects) - before:
		if o.type == "MESH" and not o.name.startswith("Icosphere"):
			meshes.append(o)
	for o in set(bpy.data.objects) - before:
		if o not in meshes:
			bpy.data.objects.remove(o, do_unlink=True)
	for o in meshes:
		o.parent = rig
		o.matrix_parent_inverse.identity()
		if not any(m.type == "ARMATURE" for m in o.modifiers):
			o.modifiers.new("Armature", "ARMATURE")
		for m in o.modifiers:
			if m.type == "ARMATURE":
				m.object = rig
	return meshes


def set_colors(obj, func) -> None:
	"""Atributo "Col" (por esquina): func(color de desgaste o None) -> (r, g, b, a)."""
	mesh = obj.data
	wear = mesh.color_attributes.get("Color")
	values = [tuple(wear.data[i].color) if wear else None for i in range(len(mesh.loops))]
	for a in list(mesh.color_attributes):
		mesh.color_attributes.remove(a)
	col = mesh.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
	for i in range(len(mesh.loops)):
		col.data[i].color = func(values[i])


def build(name: str, spec: dict, rig, target: int):
	parts = []
	skin = tuple(spec["skin"][i] * SKIN_TEXTURE_AVG[i] for i in range(3))
	for o in import_into(CLOTHES + "body_zombie.glb", rig):
		set_colors(o, lambda w: (*wear_color(skin, w or (0.5, 0, 0, 1), spec["skin_blood"], 0.8, None), 0.0))
		parts.append(o)
	for o in import_into(FACE, rig):
		if o.name.startswith("Eyes"):
			set_colors(o, lambda w: (1.0, 0.75, 0.3, 1.0))  # ojos que brillan
			parts.append(o)
		else:
			bpy.data.objects.remove(o, do_unlink=True)
	for key in ("hair", "beard"):
		if spec[key]:
			for o in import_into(HAIR + spec[key][0], rig):
				if not o.vertex_groups.get("Head"):
					g = o.vertex_groups.new(name="Head")
					g.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
				set_colors(o, lambda w, c=spec[key][1]: (*c, 0.0))
				parts.append(o)
	for garment, color, blood, grime, pattern in spec["clothes"]:
		for o in import_into(CLOTHES + garment + ".glb", rig):
			set_colors(o, lambda w, c=color, b=blood, g=grime, p=pattern: (*wear_color(c, w or (0, 0, 0, 1), b, g, p), 0.0))
			parts.append(o)
	for o in parts:
		o.data.materials.clear()
		for uv in list(o.data.uv_layers):
			o.data.uv_layers.remove(uv)
	bpy.ops.object.select_all(action="DESELECT")
	for o in parts:
		o.select_set(True)
	bpy.context.view_layer.objects.active = parts[0]
	bpy.ops.object.join()
	obj = bpy.context.view_layer.objects.active
	obj.name = name
	verts = len(obj.data.vertices)
	dec = obj.modifiers.new("Decimate", "DECIMATE")
	dec.ratio = min(1.0, target / verts)
	while obj.modifiers[0] != dec:
		bpy.ops.object.modifier_move_up(modifier=dec.name)
	return obj


def evaluate(obj):
	dg = bpy.context.evaluated_depsgraph_get()
	ev = obj.evaluated_get(dg)
	me = ev.to_mesh()
	n = len(me.vertices)
	co = np.empty(n * 3, dtype=np.float32)
	no = np.empty(n * 3, dtype=np.float32)
	me.vertices.foreach_get("co", co)
	me.vertices.foreach_get("normal", no)
	ev.to_mesh_clear()
	return co.reshape(n, 3), no.reshape(n, 3)


def bake(name: str, spec: dict, rig, actions: dict, target: int) -> None:
	obj = build(name, spec, rig, target)
	scene = bpy.context.scene
	fps_scene = scene.render.fps / scene.render.fps_base
	rows_pos, rows_nrm, clips = [], [], {}
	for clip_name, source, loop, speed, stride in CLIPS:
		action = actions[source]
		rig.animation_data.action = action
		if hasattr(action, "slots") and len(action.slots) > 0:
			rig.animation_data.action_slot = action.slots[0]  # Blender 4.4+: la acción viene de otro esqueleto
		f0, f1 = action.frame_range
		duration = (f1 - f0) / fps_scene / speed
		frames = max(2, round(duration * FPS))
		start = len(rows_pos)
		for i in range(frames + (1 if loop else 0)):
			t = (i % frames) / frames if loop else i / (frames - 1)
			f = f0 + t * (f1 - f0)
			scene.frame_set(int(math.floor(f)), subframe=f - math.floor(f))
			co, no = evaluate(obj)
			rows_pos.append(co)
			rows_nrm.append(no)
		clips[clip_name] = [start, frames, FPS, loop, stride * speed]
	pos = np.stack(rows_pos)  # [filas, vértices, 3]
	nrm = np.stack(rows_nrm)
	lo, hi = pos.min(axis=(0, 1)), pos.max(axis=(0, 1))
	q = np.round((pos - lo) / np.maximum(hi - lo, 1e-6) * 65535).astype(np.uint32)
	write_png(OUT + name + "_pos_hi.png", (q >> 8).astype(np.float32) / 255.0)
	write_png(OUT + name + "_pos_lo.png", (q & 255).astype(np.float32) / 255.0)
	write_png(OUT + name + "_nrm.png", np.round((nrm * 0.5 + 0.5) * 255) / 255.0)
	rows, count = pos.shape[0], pos.shape[1]
	# malla en reposo: la misma topología (decimada, sin el esqueleto) + índice de vértice en UV2
	obj.modifiers["Armature"].show_viewport = False
	rig.animation_data.action = None
	dg = bpy.context.evaluated_depsgraph_get()
	mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
	rest = bpy.data.objects.new(name + "_mesh", mesh)
	bpy.context.scene.collection.objects.link(rest)
	uv0 = mesh.uv_layers.new(name="UV")
	vid = mesh.uv_layers.new(name="VertexId")
	col = mesh.color_attributes["Col"]
	for loop_i, loop in enumerate(mesh.loops):
		uv0.data[loop_i].uv = (col.data[loop_i].color[3], 0.0)  # UV.x = brillo propio (ojos)
		vid.data[loop_i].uv = ((loop.vertex_index + 0.5) / count, 0.5)
	mat = bpy.data.materials.new(name)
	mesh.materials.clear()
	mesh.materials.append(mat)
	mesh.color_attributes.active_color_name = "Col"
	mesh.color_attributes.render_color_index = 0
	bpy.ops.object.select_all(action="DESELECT")
	rest.select_set(True)
	bpy.ops.export_scene.gltf(filepath=OUT + name + ".glb", use_selection=True, export_format="GLB", export_skins=False,
			export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_texcoords=True)
	json.dump({"min": lo.tolist(), "max": hi.tolist(), "rows": rows, "vertices": count, "clips": clips},
			open(OUT + name + "_vat.json", "w"), indent=1)
	print("OK", name, "vertices", count, "rows", rows)
	bpy.data.objects.remove(rest, do_unlink=True)
	bpy.data.objects.remove(obj, do_unlink=True)


def write_png(path: str, data) -> None:
	"""data [filas, columnas, 3] en 0..1 -> PNG RGBA de 8 bits (fila 0 arriba)."""
	h, w = data.shape[0], data.shape[1]
	img = bpy.data.images.new(os.path.basename(path), width=w, height=h, alpha=True, float_buffer=False)
	img.colorspace_settings.name = "Non-Color"
	px = np.ones((h, w, 4), dtype=np.float32)
	px[:, :, :3] = data
	img.pixels.foreach_set(px[::-1].ravel())  # Blender guarda de abajo arriba
	img.filepath_raw = path
	img.file_format = "PNG"
	img.save()
	bpy.data.images.remove(img)


if __name__ == "__main__":
	os.makedirs(OUT, exist_ok=True)
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=UAL1)
	rig = [o for o in bpy.data.objects if o.type == "ARMATURE"][0]
	for o in [o for o in bpy.data.objects if o.type == "MESH"]:
		bpy.data.objects.remove(o, do_unlink=True)
	before = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=UAL2)
	for o in set(bpy.data.objects) - before:
		bpy.data.objects.remove(o, do_unlink=True)
	rig.animation_data_create()
	actions = {a.name: a for a in bpy.data.actions}
	only = sys.argv[1:]
	for variant, spec in VARIANTS.items():
		if not only or variant in only:
			bake(variant, spec, rig, actions, TARGET_VERTS)
			bake(variant + "_lod", spec, rig, actions, LOD_VERTS)
	sys.exit(0)

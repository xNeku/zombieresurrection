"""Convierte una maqueta de terraprinter.com (.glb) en un mapa del juego.

Uso (Blender como módulo de Python):
    /opt/bpyenv/bin/python tools/blender/import_city.py --in maqueta.glb --out assets/models/lugo/lugo.glb \
        --scale 3340 --spawn=-18,-18

Qué hace:
- Pasa la maqueta (unos centímetros) a metros reales (`--scale`: metros por unidad de la maqueta; Lugo: 3340, medido
  con el perímetro de la muralla, 2117 m).
- Aplana la cuesta: a cada vértice le resta la altura del terreno (suavizada) en ese punto. Los edificios y la
  muralla conservan su altura sobre la calle; el juego (rejilla de los zombis, horda) necesita el suelo plano.
- Quita el terreno (el suelo lo pone la escena de Godot) y deja parques, calles y plazas como superficies planas
  simplificadas, cada capa a una altura distinta para que no parpadeen.
- Corta la ciudad en trozos de `--tile` metros (Godot solo dibuja los que se ven). Los trozos de capas sólidas
  llevan el sufijo "-col": al importarlos, Godot les crea colisión.
- Cada capa lleva un material con su nombre ("lugo_buildings"...); en Godot se cambia por uno del juego en el
  .import (Importación avanzada → Materiales).
- Busca huecos libres cerca de `--spawn` (x, z de Godot) para los jugadores y alrededor para los zombis, y los
  guarda en un .json junto al .glb.
"""

import argparse
import json
import math
import sys
import time

import bpy
import numpy as np
from mathutils.bvhtree import BVHTree

# Capa de terraprinter -> (clave, tipo, altura). Tipos: flat (superficie plana a esa altura), solid (con colisión),
# deco (sin colisión), part (cada pieza suelta se apoya en el suelo: árboles).
LAYERS = {
	"Buildings": ("buildings", "solid", 0.0),
	"Roofs (terracotta) + Roofs (grey)": ("roofs", "deco", 0.0),
	"Windows and doors": ("windows", "deco", 0.0),
	"Old walls": ("old_walls", "solid", 0.0),
	"Monuments": ("monuments", "solid", 0.0),
	"Ruins": ("ruins", "solid", 0.0),
	"City gates and crosses": ("gates", "solid", 0.0),
	"Fences and walls": ("fences", "solid", 0.0),
	"Hedges + Trees": ("trees", "part", 0.0),
	"Parks": ("parks", "flat", 0.03),
	"Paved areas": ("paved", "flat", 0.05),
	"Trails": ("trails", "flat", 0.07),
	"Roads": ("roads", "flat", 0.09),
	"Sports fields": ("sports", "flat", 0.06),
	"Sports courts": ("sports", "flat", 0.06),
	"Dog parks and riding arenas": ("parks", "flat", 0.04),
	"Water": ("water", "flat", 0.02),
}


def parse_args() -> argparse.Namespace:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
	p = argparse.ArgumentParser()
	p.add_argument("--in", dest="src", required=True)
	p.add_argument("--out", required=True)
	p.add_argument("--scale", type=float, default=3340.0)
	p.add_argument("--tile", type=float, default=64.0)
	p.add_argument("--blur", type=float, default=12.0, help="suavizado del terreno (m) para que los tejados no se tuerzan")
	p.add_argument("--spawn", default="0,0", help="x,z (Godot) donde salen los jugadores")
	return p.parse_args(argv)


def tri_data(obj, scale):
	"""Vértices en metros (Blender, Z arriba) y triángulos de un objeto."""
	me = obj.data
	me.calc_loop_triangles()
	co = np.empty(len(me.vertices) * 3, np.float64)
	me.vertices.foreach_get("co", co)
	co = co.reshape(-1, 3)
	m = np.array(obj.matrix_world)
	co = (co @ m[:3, :3].T + m[:3, 3]) * scale
	tris = np.empty(len(me.loop_triangles) * 3, np.int64)
	me.loop_triangles.foreach_get("vertices", tris)
	return co, tris.reshape(-1, 3)


class Height:
	"""Altura del terreno (rejilla con interpolación bilineal)."""

	def __init__(self, co, cells, blur_cells):
		self.lo = co[:, :2].min(axis=0)
		self.size = (co[:, :2].max(axis=0) - self.lo).max()
		self.n = cells
		ij = np.clip(((co[:, :2] - self.lo) / self.size * cells).astype(int), 0, cells - 1)
		h = np.full((cells, cells), -1e9)
		np.maximum.at(h, (ij[:, 1], ij[:, 0]), co[:, 2])
		h[h < -1e8] = np.median(h[h > -1e8])
		for _ in range(max(1, int(blur_cells))): # desenfoque de caja repetido ~ gaussiano
			h = (np.roll(h, 1, 0) + np.roll(h, -1, 0) + np.roll(h, 1, 1) + np.roll(h, -1, 1) + h * 4) / 8
		self.h = h

	def at(self, xy):
		f = (xy - self.lo) / self.size * self.n - 0.5
		i0 = np.clip(np.floor(f).astype(int), 0, self.n - 2)
		t = np.clip(f - i0, 0, 1)
		h = self.h
		a = h[i0[:, 1], i0[:, 0]] * (1 - t[:, 0]) + h[i0[:, 1], i0[:, 0] + 1] * t[:, 0]
		b = h[i0[:, 1] + 1, i0[:, 0]] * (1 - t[:, 0]) + h[i0[:, 1] + 1, i0[:, 0] + 1] * t[:, 0]
		return a * (1 - t[:, 1]) + b * t[:, 1]


def simplify_flat(co, tris, z):
	"""Superficie plana: junta los triángulos de arriba en polígonos (shapely), simplifica el borde y la vuelve a
	triangular a la altura `z`. Con bmesh tardaba más de 10 minutos en los parques (600.000 triángulos)."""
	import shapely

	ring = co[tris][:, :, :2]
	ring = np.concatenate([ring, ring[:, :1]], axis=1)
	polys = shapely.polygons(ring)
	polys = polys[shapely.area(polys) > 1e-4]
	merged = shapely.union_all(polys, grid_size=0.01)
	merged = shapely.simplify(merged, 0.1, preserve_topology=True)
	parts = shapely.get_parts(shapely.constrained_delaunay_triangles(merged))
	t = shapely.get_coordinates(parts).reshape(-1, 4, 2)[:, :3]
	flip = (t[:, 1, 0] - t[:, 0, 0]) * (t[:, 2, 1] - t[:, 0, 1]) - (t[:, 1, 1] - t[:, 0, 1]) * (t[:, 2, 0] - t[:, 0, 0]) < 0
	t[flip] = t[flip][:, ::-1]
	out = np.column_stack([t.reshape(-1, 2), np.full(len(t) * 3, z)])
	return out, np.arange(len(out)).reshape(-1, 3)


def loose_parts(n_verts, tris):
	"""Índice de pieza suelta de cada vértice (unión de conjuntos)."""
	parent = np.arange(n_verts)

	def find(i):
		while parent[i] != i:
			parent[i] = parent[parent[i]]
			i = parent[i]
		return i

	for a, b, c in tris:
		ra, rb, rc = find(a), find(b), find(c)
		parent[rb] = ra
		parent[find(rc)] = ra
	return np.array([find(i) for i in range(n_verts)])


def make_object(name, co, tris, material):
	used, inv = np.unique(tris.ravel(), return_inverse=True)
	v = co[used]
	t = inv.reshape(-1, 3)
	me = bpy.data.meshes.new(name)
	me.vertices.add(len(v))
	me.vertices.foreach_set("co", v.astype(np.float32).ravel())
	me.loops.add(len(t) * 3)
	me.loops.foreach_set("vertex_index", t.astype(np.int32).ravel())
	me.polygons.add(len(t))
	me.polygons.foreach_set("loop_start", np.arange(0, len(t) * 3, 3, dtype=np.int32))
	me.polygons.foreach_set("loop_total", np.full(len(t), 3, dtype=np.int32))
	me.update(calc_edges=True)
	me.validate()
	me.materials.append(material)
	ob = bpy.data.objects.new(name, me)
	bpy.context.scene.collection.objects.link(ob)
	return ob


def main() -> None:
	args = parse_args()
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=args.src)
	src = {o.name: o for o in bpy.data.objects if o.type == "MESH"}

	terrain_co, _ = tri_data(src["Terrain"], args.scale)
	size = np.ptp(terrain_co[:, :2], axis=0).max()
	cells = int(size / 2.0)
	height = Height(terrain_co, cells, args.blur / 2.0)
	half = size / 2.0
	print(f"ciudad: {size:.0f} m de lado, desnivel {np.ptp(height.h):.0f} m")

	# Capas procesadas, juntas por clave: clave -> [co, tris, tipo]
	layers = {}
	for name, obj in src.items():
		if name not in LAYERS:
			continue
		key, kind, z = LAYERS[name]
		t0 = time.time()
		co, tris = tri_data(obj, args.scale)
		print(f"  {name}: {len(tris)} triángulos de entrada...", flush=True)
		if len(tris) == 0:
			continue
		ground = height.at(co[:, :2])
		rel = co[:, 2] - ground
		if kind == "flat":
			p = co[tris]
			n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
			up = n[:, 2] / np.maximum(np.linalg.norm(n, axis=1), 1e-9)
			top = up > 0.5
			top &= rel[tris].mean(axis=1) > -1.0
			co, tris = simplify_flat(co, tris[top], z)
		elif kind == "part":
			part = loose_parts(len(co), tris)
			base = {}
			for i, pid in enumerate(part):
				base[pid] = min(base.get(pid, 1e9), rel[i])
			co = co.copy()
			co[:, 2] = rel - np.array([base[pid] for pid in part])
		else:
			co = co.copy()
			co[:, 2] = np.maximum(rel, -0.5)
		print(f"  {name}: {len(tris)} triángulos ({time.time() - t0:.0f} s)", flush=True)
		if key in layers:
			c0, t0, _ = layers[key]
			layers[key] = [np.vstack([c0, co]), np.vstack([t0, tris + len(c0)]), kind]
		else:
			layers[key] = [co, tris, kind]

	for o in list(bpy.data.objects):
		bpy.data.objects.remove(o)

	# Trozos
	n_tiles = int(math.ceil(size / args.tile))
	total = 0
	for key, (co, tris, kind) in layers.items():
		mat = bpy.data.materials.new("lugo_" + key)
		centre = co[tris].mean(axis=1)
		ti = np.clip(((centre[:, :2] + half) / args.tile).astype(int), 0, n_tiles - 1)
		tile_id = ti[:, 0] * n_tiles + ti[:, 1]
		for tid in np.unique(tile_id):
			sel = tris[tile_id == tid]
			name = f"{key}_{tid // n_tiles:02d}_{tid % n_tiles:02d}" + ("-col" if kind == "solid" else "")
			make_object(name, co, sel, mat)
			total += len(sel)
	print(f"total: {total} triángulos en {len(bpy.data.objects)} trozos")

	# Huecos libres para jugadores y zombis (rayos desde arriba contra lo que bloquea)
	block_co, block_tris = [], []
	off = 0
	for key, (co, tris, kind) in layers.items():
		if kind in ("solid", "part"):
			block_co.append(co)
			block_tris.append(tris + off)
			off += len(co)
	bvh = BVHTree.FromPolygons(np.vstack(block_co).tolist(), np.vstack(block_tris).tolist())

	def free(x, z, r=1.2):
		for dx, dz in ((0, 0), (r, 0), (-r, 0), (0, r), (0, -r)):
			hit = bvh.ray_cast((x + dx, -(z + dz), 300.0), (0, 0, -1))
			if hit[0] is not None and hit[0].z > 0.3:
				return False
		return True

	sx, sz = (float(v) for v in args.spawn.split(","))
	players = []
	for r in np.arange(0, 60, 0.5):
		for a in np.linspace(0, math.tau, max(8, int(r * 4)), endpoint=False):
			x, z = sx + r * math.cos(a), sz + r * math.sin(a)
			if free(x, z) and all(math.dist((x, z), p) > 2.5 for p in players):
				players.append((x, z))
			if len(players) == 4:
				break
		if len(players) == 4:
			break
	zombies = []
	for a in np.linspace(0, math.tau, 10, endpoint=False):
		for r in np.arange(28, 60, 1.0):
			x, z = sx + r * math.cos(a), sz + r * math.sin(a)
			if free(x, z, 1.5):
				zombies.append((x, z))
				break
	info = {"size": size, "tile": args.tile, "players": players, "zombies": zombies}
	with open(args.out.rsplit(".", 1)[0] + ".json", "w") as f:
		json.dump(info, f, indent=1)
	print(json.dumps(info))

	bpy.ops.export_scene.gltf(filepath=args.out, export_format="GLB", export_yup=True, export_apply=True,
		export_animations=False, export_materials="EXPORT", export_normals=True)


if __name__ == "__main__":
	main()

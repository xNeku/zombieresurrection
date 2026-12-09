"""Copia en los ZombieType (.tres) los datos VAT que deja tools/blender/bake_zombies.py (caja y fotogramas).
Uso: python3 tools/zombie_types.py   (después de hornear)"""
import json, os, re
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
TYPES = {"civil": "zombie_a", "lenador": "zombie_b", "obrero": "zombie_c", "carnicero": "zombie_b"}
for type_name, variant in TYPES.items():
    path = os.path.join(ROOT, "src/zombies/types/%s.tres" % type_name)
    data = json.load(open(os.path.join(ROOT, "assets/models/zombies/%s_vat.json" % variant)))
    s = open(path).read()
    head, body = s.split("[resource]", 1)
    head = re.sub(r'\[ext_resource [^\n]*(zombie_layout|sprites/zombies|models/zombies)[^\n]*\n', "", head)
    lod = json.load(open(os.path.join(ROOT, "assets/models/zombies/%s_lod_vat.json" % variant)))
    base = "res://assets/models/zombies/" + variant
    head = head.rstrip() + "\n" + "".join('[ext_resource type="%s" path="%s" id="%s"]\n' % (t, p, i) for t, p, i in [
        ("PackedScene", base + ".glb", "10_vat"), ("Texture2D", base + "_pos_hi.png", "11_hi"), ("Texture2D", base + "_pos_lo.png", "12_lo"), ("Texture2D", base + "_nrm.png", "13_nrm"),
        ("PackedScene", base + "_lod.glb", "14_lod"), ("Texture2D", base + "_lod_pos_hi.png", "15_lhi"), ("Texture2D", base + "_lod_pos_lo.png", "16_llo"), ("Texture2D", base + "_lod_nrm.png", "17_lnrm")]) + "\n"
    body = "\n".join(l for l in body.split("\n") if not re.match(r"^(layout|sheet|vat_\w+) = ", l))
    clips = ", ".join('"%s": [%d, %d, %g, %s, %g]' % (k, v[0], v[1], v[2], "true" if v[3] else "false", v[4] if len(v) > 4 else 0) for k, v in data["clips"].items())
    body = body.rstrip() + '\nvat_scene = ExtResource("10_vat")\nvat_pos_hi = ExtResource("11_hi")\nvat_pos_lo = ExtResource("12_lo")\nvat_normals = ExtResource("13_nrm")\n'
    body += "vat_min = Vector3(%g, %g, %g)\nvat_max = Vector3(%g, %g, %g)\nvat_clips = {%s}\n" % (*data["min"], *data["max"], clips)
    body += 'vat_lod_scene = ExtResource("14_lod")\nvat_lod_pos_hi = ExtResource("15_lhi")\nvat_lod_pos_lo = ExtResource("16_llo")\nvat_lod_normals = ExtResource("17_lnrm")\n'
    body += "vat_lod_min = Vector3(%g, %g, %g)\nvat_lod_max = Vector3(%g, %g, %g)\n" % (*lod["min"], *lod["max"])
    open(path, "w").write(head + "[resource]" + body)
    print("ok", type_name)

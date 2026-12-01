# Depois do rig_modelo.py: prende armas (que vieram grudadas na mão) 100% no
# osso da mão. As armas são descritas no mesmo .json do rig, em "armas":
#   {"osso": "RightHand", "segmentos": [[a, b, raio]], "esferas": [[centro, raio]],
#    "caixas": [[mín, máx]]}
# (coordenadas como as "juntas": antes de centralizar no quadril).
# Uso: blender --background --factory-startup --python prender_armas.py -- <rig.glb> <saida.glb> <juntas.json>
import bpy, sys, json
import numpy as np
a = sys.argv[sys.argv.index("--") + 1:]
ENT, SAI, JS = a[0], a[1], a[2]
cfg = json.load(open(JS, encoding="utf-8"))
hips = np.array(cfg["juntas"]["Hips"])
desloca = np.array([-hips[0], -hips[1], 0.0])   # o rig_modelo centraliza o quadril em x/y
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ENT)
for o in list(bpy.data.objects):
    if o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o)
corpo = [o for o in bpy.data.objects if o.type == 'MESH'][0]
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
me = corpo.data
P = np.array([(corpo.matrix_world @ v.co)[:] for v in me.vertices])
# "membros_nitidos": o que está até "raio" do osso é 100% desse osso; o resto
# (ex.: a capa por cima do braço) perde o peso dele. Evita a pele "esticada".
J = {k: np.array(v) + desloca for k, v in cfg["juntas"].items()}
FILHO = {"Arm": "ForeArm", "ForeArm": "Hand", "Hand": "Hand_End", "UpLeg": "Leg", "Leg": "Foot"}
for grupo in cfg.get("membros_nitidos", []):
    ossos = grupo["ossos"]
    D = []
    for o_ in ossos:
        lado = "Left" if o_.startswith("Left") else "Right"
        A = J[o_]
        B = J[lado + FILHO[o_[len(lado):]]]
        ab = B - A
        t = np.clip(((P - A) @ ab) / (ab @ ab), 0, 1)
        D.append(np.linalg.norm(P - (A + t[:, None] * ab), axis=1))
    D = np.stack(D, axis=1)
    perto = D.min(axis=1) < grupo["raio"]
    grupos_o = [corpo.vertex_groups["mixamorig:" + o_] for o_ in ossos]
    for i in range(len(P)):
        if perto[i]:
            for vg in corpo.vertex_groups:
                vg.remove([i])
            grupos_o[int(np.argmin(D[i]))].add([i], 1.0, 'REPLACE')
        else:
            v = me.vertices[i]
            tem = [g for g in v.groups if corpo.vertex_groups[g.group].name in ["mixamorig:" + o_ for o_ in ossos]]
            if tem:
                for vg in grupos_o:
                    vg.remove([i])
                if not me.vertices[i].groups:
                    corpo.vertex_groups["mixamorig:Spine2"].add([i], 1.0, 'REPLACE')
    print("NITIDO", ossos, "vértices", int(perto.sum()))

# "fixos": partes que só devem seguir um osso do corpo (ex.: a capa grudada no braço)
for fixo in cfg.get("fixos", []):
    dentro = np.zeros(len(P), bool)
    for mn, mx in fixo.get("caixas", []):
        dentro |= np.all((P >= np.array(mn) + desloca) & (P <= np.array(mx) + desloca), axis=1)
    idx = [int(i) for i in np.where(dentro)[0]]
    for vg in corpo.vertex_groups:
        vg.remove(idx)
    corpo.vertex_groups.get("mixamorig:" + fixo["osso"]).add(idx, 1.0, 'REPLACE')
    print("FIXO", fixo["osso"], "vértices", len(idx))
for arma in cfg.get("armas", []):
    dentro = np.zeros(len(P), bool)
    for A, B, r in arma.get("segmentos", []):
        A = np.array(A) + desloca
        B = np.array(B) + desloca
        # Ajuste automático do cabo: pega os pontos perto da linha aproximada,
        # acha a linha que passa pelo meio deles (PCA) e o comprimento real.
        for _ in range(2):
            ab = B - A
            t = ((P - A) @ ab) / (ab @ ab)
            d = np.linalg.norm(P - (A + np.clip(t, 0, 1)[:, None] * ab), axis=1)
            perto = (d < r * 2.0) & (t > -0.25) & (t < 1.25)
            if perto.sum() < 30:
                break
            Q = P[perto]
            c = Q.mean(axis=0)
            eixo = np.linalg.svd(Q - c)[2][0]
            if eixo @ ab < 0:
                eixo = -eixo
            proj = (Q - c) @ eixo
            A, B = c + eixo * (proj.min() - 0.02), c + eixo * (proj.max() + 0.02)
        ab = B - A
        t = np.clip(((P - A) @ ab) / (ab @ ab), 0, 1)
        d = np.linalg.norm(P - (A + t[:, None] * ab), axis=1)
        dentro |= d < r * 1.5
        print("  cabo ajustado", (A - desloca).round(3), "->", (B - desloca).round(3))
    for mn, mx in arma.get("caixas", []):   # [[x,y,z mín], [x,y,z máx]]
        mn = np.array(mn) + desloca
        mx = np.array(mx) + desloca
        dentro |= np.all((P >= mn) & (P <= mx), axis=1)
    for C, r in arma.get("esferas", []):
        dentro |= np.linalg.norm(P - (np.array(C) + desloca), axis=1) < r
    nome = "mixamorig:" + arma["osso"]
    g = corpo.vertex_groups.get(nome)
    idx = [int(i) for i in np.where(dentro)[0]]
    for vg in corpo.vertex_groups:
        vg.remove(idx)
    g.add(idx, 1.0, 'REPLACE')
    print("ARMA", arma["osso"], "vértices", len(idx))
# Teias: faces que ligam o braço/arma ao corpo ou à capa LONGE do ombro
# esticam quando o braço mexe (o modelo veio todo grudado). Essas faces saem.
import bmesh
cadeias = []
for lado in ("Left", "Right"):
    idx_c = [corpo.vertex_groups["mixamorig:" + lado + n].index for n in ("Arm", "ForeArm", "Hand")
             if corpo.vertex_groups.get("mixamorig:" + lado + n)]
    cadeias.append((set(idx_c), J[lado + "Arm"]))
bm = bmesh.new()
bm.from_mesh(me)
dl = bm.verts.layers.deform.active
tirar = []
for f in bm.faces:
    for grupos_c, ombro in cadeias:
        ws = [sum(w for g_, w in v[dl].items() if g_ in grupos_c) for v in f.verts]
        if max(ws) > 0.99 and min(ws) < 0.5:
            centro = np.array(f.calc_center_median()[:])
            if np.linalg.norm(centro - ombro) > 0.18:
                tirar.append(f)
                break
bmesh.ops.delete(bm, geom=tirar, context='FACES_ONLY')
bm.to_mesh(me)
bm.free()
print("TEIAS tiradas:", len(tirar), "faces")
bpy.ops.object.select_all(action='DESELECT')
arm.select_set(True)
corpo.select_set(True)
bpy.ops.export_scene.gltf(filepath=SAI, export_format='GLB', use_selection=True,
                          export_animations=False, export_skins=True, export_yup=True,
                          export_materials='EXPORT', export_image_format='AUTO')
print("EXPORTADO", SAI)

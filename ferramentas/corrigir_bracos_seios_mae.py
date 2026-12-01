# Corrige o esqueleto dos braços e dos seios da mãe (mae_raposa.glb).
#
# Uso: blender --background --factory-startup --python corrigir_bracos_seios_mae.py -- <entrada.glb> <saida.glb>
#
# Problemas que ele resolve:
#  - Os ossos do braço ESQUERDO estavam uns 4 cm à frente do braço de verdade:
#    o braço quase não tinha peso e, ao acenar, puxava o quadril e o cabelo.
#  - A mão encosta (fundida) no quadril e o cabelo encosta no braço: os pesos
#    por proximidade "vazavam" para lá.
#  - Breast_L estava no meio do peito (cobria só metade do seio esquerdo).
#
# Como: reposiciona os ossos; acha a região do braço "andando" pela superfície
# a partir do antebraço, sem passar para longe do osso nem para o cabelo; só
# essa região recebe peso de braço. Seios ganham pesos novos em volta de cada
# seio. O resto da malha, texturas e ossos ficam como estavam.
import bpy, sys, heapq
import numpy as np
from mathutils import Vector, kdtree

args = sys.argv[sys.argv.index("--") + 1:]
ENTRADA, SAIDA = args[0], args[1]

# Posições medidas nas vistas com grade (metros, espaço do Blender: esquerda +X, frente -Y)
ARM = {
    "Left":  {"Arm": (0.085, 0.015, 0.696), "ForeArm": (0.108, 0.035, 0.575),
              "Hand": (0.112, 0.040, 0.470), "End": (0.115, 0.035, 0.390)},
    "Right": {"Arm": (-0.105, 0.000, 0.696), "ForeArm": (-0.122, 0.000, 0.575),
              "Hand": (-0.133, -0.015, 0.470), "End": (-0.135, -0.030, 0.390)},
}
RAIO = {"Arm": 0.042, "ForeArm": 0.033, "Hand": 0.05}
SEIO = {  # cabeça (na parede do peito) -> ponta, centro do volume
    "Breast_L": {"cab": (0.050, -0.055, 0.640), "ponta": (0.050, -0.110, 0.640), "lado": 1},
    "Breast_R": {"cab": (-0.045, -0.060, 0.636), "ponta": (-0.045, -0.115, 0.636), "lado": -1},
}
DIVISAO_SEIOS_X = 0.005   # vale entre os dois seios

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ENTRADA)
for o in list(bpy.data.objects):
    if o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o)
corpo = bpy.data.objects["Corpo"]
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
me = corpo.data

# ---------------- malha: posições, solda das emendas, vizinhos ----------------
mw = corpo.matrix_world
P = np.array([(mw @ v.co)[:] for v in me.vertices])
rot_n = mw.to_3x3()
N = np.array([(rot_n @ v.normal).normalized()[:] for v in me.vertices])
n = len(P)
kd = kdtree.KDTree(n)
for i, p in enumerate(P):
    kd.insert(p, i)
kd.balance()
rep = np.arange(n)
for i, p in enumerate(P):
    for (_, j, _) in kd.find_range(p, 1e-5):
        if j < rep[i]:
            rep[i] = j
viz = [[] for _ in range(n)]
for e in me.edges:
    a, b = rep[e.vertices[0]], rep[e.vertices[1]]
    if a != b:
        viz[a].append(b)
        viz[b].append(a)

nomes = [g.name for g in corpo.vertex_groups]
gi = {nm: g.index for nm, g in zip(nomes, corpo.vertex_groups)}
W = np.zeros((n, len(nomes)))
for v in me.vertices:
    for g in v.groups:
        W[v.index, g.group] = g.weight
def col(nm):
    return gi[nm if nm in gi else "mixamorig:" + nm]

cabelo = np.zeros(n)
for nm, k in gi.items():
    if nm.startswith(("Hair", "Tail", "Ear")):
        cabelo += W[:, k]
bloqueio = np.zeros(n, bool)
bloqueio[rep[cabelo > 0.25]] = True

# Cor da textura em cada vértice: o cabelo é preto e a pele é clara. Mechas
# de cabelo grudadas no braço não têm peso de cabelo, mas são escuras.
def cor_base():
    mat = me.materials[0]
    img = None
    for nd in mat.node_tree.nodes:
        if nd.type == 'BSDF_PRINCIPLED':
            ligs = nd.inputs['Base Color'].links
            if ligs and ligs[0].from_node.type == 'TEX_IMAGE':
                img = ligs[0].from_node.image
    if img is None:
        return None
    w_, h_ = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h_, w_, 4)
    lum = np.full(n, 1.0)
    uvd = me.uv_layers.active.data
    for poly in me.polygons:
        for li in poly.loop_indices:
            u, v = uvd[li].uv
            x = int((u % 1.0) * (w_ - 1))
            y = int((v % 1.0) * (h_ - 1))
            r, g, b, _ = px[y, x]
            lum[me.loops[li].vertex_index] = min(lum[me.loops[li].vertex_index], 0.3 * r + 0.59 * g + 0.11 * b)
    return lum
lum = cor_base()
escuro = np.zeros(n, bool)
if lum is not None:
    for i in np.where(lum < 0.4)[0]:
        escuro[rep[i]] = True
    print("vértices escuros (cabelo):", int(escuro.sum()))


def dseg(A, B):
    A, B = np.array(A), np.array(B)
    ab = B - A
    t = ((P - A) @ ab) / (ab @ ab)
    tc = np.clip(t, 0, 1)
    return np.linalg.norm(P - (A + tc[:, None] * ab), axis=1), t


def suave(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def virada_perna(J):
    """Quanto a pele está virada para fora do eixo da coxa do mesmo lado."""
    lado_ = "Left" if J["Hand"][0] > 0 else "Right"
    b = arm.data.bones["mixamorig:" + lado_ + "UpLeg"]
    A_ = np.array((arm.matrix_world @ b.head_local)[:])
    B_ = np.array((arm.matrix_world @ b.tail_local)[:])
    ab = B_ - A_
    t = np.clip(((P - A_) @ ab) / (ab @ ab), 0, 1)
    r = P - (A_ + t[:, None] * ab)
    r /= np.maximum(np.linalg.norm(r, axis=1, keepdims=True), 1e-9)
    return (N * r).sum(axis=1)


def regiao(J, com_normal):
    """Vértices do braço: perto da cadeia de ossos, ligados pela pele ao
    antebraço, sem passar pelo cabelo. Com com_normal, também não pega a
    pele virada PARA o eixo do braço (lateral do tronco, quadril sob a mão)."""
    segs = {"Arm": (J["Arm"], J["ForeArm"]), "ForeArm": (J["ForeArm"], J["Hand"]), "Hand": (J["Hand"], J["End"])}
    D, T = {}, {}
    for k, (a, b) in segs.items():
        D[k], T[k] = dseg(a, b)
    k_perto = np.argmin(np.stack([D[k] for k in segs], axis=1), axis=1)
    perto = np.zeros(n, bool)
    for j, (k, (a, b)) in enumerate(segs.items()):
        A_, B_ = np.array(a), np.array(b)
        tc = np.clip(T[k], 0, 1)
        radial = P - (A_ + tc[:, None] * (B_ - A_))
        radial /= np.maximum(np.linalg.norm(radial, axis=1, keepdims=True), 1e-9)
        virada = (N * radial).sum(axis=1)
        ok = (k_perto == j) & (D[k] < RAIO[k])
        if com_normal and k == "Hand":
            # A mão é achatada e encosta no quadril: vale uma "caixa" larga
            # para frente/trás (dedos) e estreita na direção do corpo.
            fora_x = (P[:, 0] - (A_[0] + tc * (B_[0] - A_[0]))) * (1 if A_[0] > 0 else -1)
            caixa = (fora_x > -0.014) & (fora_x < 0.035) & (T[k] > -0.1) & (T[k] < 1.15)
            ok = (k_perto == j) & caixa & ((virada > -0.2) | (virada_perna(J) < 0.0))
        if com_normal and k != "Hand":
            # babados da braçadeira: mais longe do osso, mas virados para fora
            ok |= (k_perto == j) & (D[k] < 0.068) & (virada > 0.35)
        perto |= ok
    dmin = np.minimum.reduce([D[k] for k in segs])
    meio = (np.array(J["ForeArm"]) + np.array(J["Hand"])) / 2
    dm = np.linalg.norm(P - meio, axis=1)
    sementes = [rep[i] for i in np.argsort(dm)[:25] if not bloqueio[rep[i]]]
    dist = {s_: 0.0 for s_ in sementes}
    fila = [(0.0, s_) for s_ in sementes]
    heapq.heapify(fila)
    while fila:
        g, x = heapq.heappop(fila)
        if g > dist.get(x, 9.0):
            continue
        for y in viz[x]:
            if not perto[y] or bloqueio[y] or (escuro[y] and dmin[y] > 0.02):
                continue
            ng = g + float(np.linalg.norm(P[x] - P[y]))
            if ng < dist.get(y, 9.0):
                dist[y] = ng
                heapq.heappush(fila, (ng, y))
    return np.array([rep[i] in dist for i in range(n)]), D, T


unicos = rep == np.arange(n)
regiao_bracos = np.zeros(n, bool)
por_lado = {}
for lado in ARM:
    J = ARM[lado]
    # acha o braço e centraliza os ossos no meio dele (2 passadas; cada
    # junta anda no máximo 1,5 cm do lugar medido nas fotos com grade)
    medido = dict(J)
    for _ in range(2):
        d0, _, _ = regiao(J, True)
        for k in ("ForeArm", "Hand", "End"):
            z = J[k][2]
            fatia = d0 & unicos & (np.abs(P[:, 2] - z) < 0.012)
            if fatia.sum() >= 12:
                c = np.array([P[fatia, 0].mean(), P[fatia, 1].mean()])
                m = np.array(medido[k][:2])
                if np.linalg.norm(c - m) > 0.015:
                    c = m + (c - m) / np.linalg.norm(c - m) * 0.015
                J[k] = (float(c[0]), float(c[1]), z)
    for k in ("ForeArm", "Hand", "End"):
        print("  ", lado, k, "eixo", tuple(round(c, 3) for c in medido[k]), "->", tuple(round(c, 3) for c in J[k]))
    dentro, D, T = regiao(J, True)
    print(lado, "braço: vértices", int(dentro.sum()))
    por_lado[lado] = [dentro, D, T]
    regiao_bracos |= dentro

# Babados do punho, pontas de cabelo grudadas etc. que só se ligam ao braço
# viram braço também (senão ficam soltos no ar quando o braço sobe).
fora = ~regiao_bracos
comp = np.full(n, -1)
tamanhos = []
for i0 in np.where(fora & unicos)[0]:
    if comp[i0] >= 0:
        continue
    c = len(tamanhos)
    pilha = [i0]
    comp[i0] = c
    k = 0
    while pilha:
        x = pilha.pop()
        k += 1
        for y in viz[x]:
            if fora[y] and comp[y] < 0:
                comp[y] = c
                pilha.append(y)
    tamanhos.append(k)
corpo_c = int(np.argmax(tamanhos))
for i in range(n):
    c = comp[rep[i]]
    if fora[i] and c >= 0 and c != corpo_c:
        lado = "Left" if P[i, 0] > 0 else "Right"
        por_lado[lado][0][i] = True
        regiao_bracos[i] = True
print("pedaços soltos juntados ao braço:", len(tamanhos) - 1, "vértices", int(sum(t for j, t in enumerate(tamanhos) if j != corpo_c)))

for lado in ARM:
    dentro, D, T = por_lado[lado]

    cols = [col(lado + k) for k in ("Arm", "ForeArm", "Hand")]
    # perto do ombro mistura com o que já havia (ombro/tronco)
    f_ombro = suave(-0.05, 0.25, T["Arm"])
    pesos_braco = np.stack([1.0 / np.power(D[k] + 0.012, 4) for k in ("Arm", "ForeArm", "Hand")], axis=1)
    pesos_braco /= pesos_braco.sum(axis=1, keepdims=True)
    for i in range(n):
        resto = W[i].copy()
        resto[cols] = 0.0
        if dentro[i]:
            f = f_ombro[i]
            s = resto.sum()
            if s < 1e-6:
                resto[col("Spine2")] = 1.0
                s = 1.0
            W[i] = resto / s * (1.0 - f)
            W[i, cols] += pesos_braco[i] * f
        elif W[i, cols].sum() > 0:
            s = resto.sum()
            if s < 1e-6:
                # só tinha braço: passa para o osso do corpo mais perto
                cand = ["Spine2", "Spine1", "Spine", "Hips", lado + "UpLeg"]
                dd = []
                for c in cand:
                    b = arm.data.bones["mixamorig:" + c]
                    dd.append(dseg((arm.matrix_world @ b.head_local)[:], (arm.matrix_world @ b.tail_local)[:])[0][i])
                resto[col(cand[int(np.argmin(dd))])] = 1.0
                s = 1.0
            W[i] = resto / s

# ---------------- ossos ----------------
inv = arm.matrix_world.inverted()
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='EDIT')
eb = arm.data.edit_bones
def pos(b, cab, cau):
    b.head = inv @ Vector(cab)
    b.tail = inv @ Vector(cau)
for lado, J in ARM.items():
    pos(eb["mixamorig:" + lado + "Arm"], J["Arm"], J["ForeArm"])
    pos(eb["mixamorig:" + lado + "ForeArm"], J["ForeArm"], J["Hand"])
    pos(eb["mixamorig:" + lado + "Hand"], J["Hand"], J["End"])
    eb["mixamorig:" + lado + "Shoulder"].tail = inv @ Vector(J["Arm"])
    for b in (lado + "Arm", lado + "ForeArm", lado + "Hand"):
        eb["mixamorig:" + b].roll = 0.0
for nome, s in SEIO.items():
    pos(eb[nome], s["cab"], s["ponta"])
    eb[nome].roll = 0.0
bpy.ops.object.mode_set(mode='OBJECT')

# ---------------- seios ----------------
for nome in SEIO:
    k = gi[nome]
    W[:, col("Spine2")] += W[:, k]   # o peso antigo volta para o peito
    W[:, k] = 0.0
for nome, s in SEIO.items():
    cx, cy, cz = s["cab"]
    lateral = np.sqrt((P[:, 0] - cx) ** 2 + (P[:, 2] - cz) ** 2)
    w = suave(0.068, 0.038, lateral) * suave(-0.050, -0.078, P[:, 1])
    w *= suave(DIVISAO_SEIOS_X - 0.008 * s["lado"], DIVISAO_SEIOS_X + 0.008 * s["lado"], P[:, 0])
    w[regiao_bracos] = 0.0
    w[cabelo > 0.15] = 0.0
    W *= (1.0 - w)[:, None]
    W[:, gi[nome]] += w
    print(nome, "vértices com peso >0.5:", int((w > 0.5).sum()))

# ---------------- grava: no máximo 4 ossos por vértice ----------------
for g in corpo.vertex_groups:
    g.remove(list(range(n)))
ordem = np.argsort(-W, axis=1)[:, :4]
for i in range(n):
    top = W[i, ordem[i]]
    s = top.sum()
    for kk, w in zip(ordem[i], top / max(s, 1e-9)):
        if w > 0.003:
            corpo.vertex_groups[int(kk)].add([i], float(w), 'REPLACE')
bpy.context.view_layer.objects.active = corpo
bpy.ops.object.mode_set(mode='WEIGHT_PAINT')
bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
bpy.ops.object.mode_set(mode='OBJECT')

# ---------------- solta o braço do corpo ----------------
# No modelo original a parte de dentro do braço (e a mão no quadril) está
# GRUDADA no corpo por faces. Ao levantar o braço essas faces esticavam como
# uma lona. Aqui cada face vira "do braço" ou "do corpo" e a malha é cortada
# na divisa: cada lado fica com sua própria pele.
import bmesh
bm = bmesh.new()
bm.from_mesh(me)
bm.verts.ensure_lookup_table()
dl = bm.verts.layers.deform.verify()
marca = bm.verts.layers.int.new("braco")
for v in bm.verts:
    v[marca] = 1 if regiao_bracos[v.index] else 0
# une as emendas de UV (a cor fica nos cantos das faces): a pele vira uma
# superfície contínua e os buracos do corte ficam com borda fechada
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
cols_braco = set(col(l + k) for l in ("Left", "Right") for k in ("Arm", "ForeArm", "Hand"))
classe = {}
for f in bm.faces:
    classe[f] = sum(1 for v in f.verts if v[marca]) * 2 >= len(f.verts)
divisa = [e for e in bm.edges if len(e.link_faces) == 2 and classe[e.link_faces[0]] != classe[e.link_faces[1]]]
def chave(e):
    a, b = (tuple(round(c, 6) for c in v.co) for v in e.verts)
    return (a, b) if a < b else (b, a)
chaves_divisa = set(chave(e) for e in divisa)
bmesh.ops.split_edges(bm, edges=divisa)
# Onde o braço estava grudado não existia pele por baixo: o corte deixa
# buracos no corpo e no braço. Cada buraco é fechado com um "leque" de
# triângulos até um ponto no meio, com a cor de pele lisa da barriga.
bordas = [e for e in bm.edges if e.is_boundary and chave(e) in chaves_divisa]
uv = bm.loops.layers.uv.active
barriga = Vector((0.0, -0.09, 0.53))
pele_uv = None
melhor = 9.0
for f in bm.faces:
    for l in f.loops:
        d = ((mw @ l.vert.co) - barriga).length
        if d < melhor:
            melhor, pele_uv = d, l[uv].uv.copy()
adj = {}
for e in bordas:
    for v in e.verts:
        adj.setdefault(v, []).append(e)
usadas = set()
aneis = []
for e0 in bordas:
    if e0 in usadas:
        continue
    usadas.add(e0)
    arestas = [e0]
    inicio = e0.verts[0]
    v = e0.verts[1]
    while v is not inicio:
        prox = [e for e in adj[v] if e not in usadas]
        if not prox:
            break
        usadas.add(prox[0])
        arestas.append(prox[0])
        v = prox[0].other_vert(v)
    if v is inicio and len(arestas) >= 3:
        aneis.append(arestas)
from mathutils.geometry import tessellate_polygon
import math


def eixo_em(lado, z):
    """Ponto do eixo do braço (cadeia de ossos) na altura z."""
    J = ARM[lado]
    pts = [Vector(J[k]) for k in ("Arm", "ForeArm", "Hand", "End")]
    for a_, b_ in zip(pts, pts[1:]):
        if b_.z <= z <= a_.z:
            t = (a_.z - z) / max(a_.z - b_.z, 1e-6)
            return a_.lerp(b_, t)
    return pts[0] if z > pts[0].z else pts[-1]


grupos_cabelo = set(k for nm, k in gi.items() if nm.startswith(("Hair", "Tail", "Ear")))


def eh_cabelo(v):
    return sum(w for g, w in v[dl].items() if g in grupos_cabelo) > 0.1


novas = []
for arestas in aneis:
    vizinhas = [e.link_faces[0] for e in arestas]
    lado_braco = sum(1 for f in vizinhas if classe.get(f, False)) * 2 > len(vizinhas)
    # vértices em ordem ao redor do buraco
    ordem = [arestas[0].verts[0], arestas[0].verts[1]]
    for e in arestas[1:-1]:
        ordem.append(e.other_vert(ordem[-1]))
    W3 = [mw @ v.co for v in ordem]
    xm = sum(p.x for p in W3) / len(W3)
    lado = "Left" if xm > 0 else "Right"
    # "desenrola" a pele em volta de um eixo vertical: o do braço (lado do
    # braço) ou o do tronco (lado do corpo) e triangula o buraco aberto
    centros = [eixo_em(lado, p.z) if lado_braco else Vector((0.0, -0.03, p.z)) for p in W3]
    if lado_braco and max((Vector((p.x - c.x, p.y - c.y, 0)).length for p, c in zip(W3, centros))) > 0.045:
        print("  buraco do braço fora do contorno: fica aberto", len(W3))
        continue
    angs = [math.atan2(p.y - c.y, p.x - c.x) for p, c in zip(W3, centros)]
    ref = math.atan2(sum(math.sin(t) for t in angs), sum(math.cos(t) for t in angs))
    r = 0.03 if lado_braco else 0.1
    plano = [Vector(((math.remainder(t - ref, math.tau)) * r, p.z, 0.0)) for t, p in zip(angs, W3)]
    tris = tessellate_polygon([plano])
    for tri in tris:
        vs = [ordem[i] for i in tri]
        if any(eh_cabelo(v) for v in vs):
            continue   # tampa nunca liga mecha de cabelo à pele
        try:
            f = bm.faces.new(vs)
        except ValueError:
            continue
        f.normal_update()
        perto = sum((g.normal for v in vs for g in v.link_faces if g is not f), Vector())
        if f.normal.dot(perto) < 0:
            f.normal_flip()
        f.smooth = True
        f.material_index = vizinhas[0].material_index
        for l in f.loops:
            l[uv].uv = pele_uv
        classe[f] = lado_braco
        novas.append(f)
print("BURACOS fechados:", len(aneis), "de", len(bordas), "arestas de borda; faces novas", len(novas))
bm.verts.ensure_lookup_table()
idx_braco = np.where(regiao_bracos)[0]
kd_b = kdtree.KDTree(len(idx_braco))
for k, i in enumerate(idx_braco):
    kd_b.insert(P[i], k)
kd_b.balance()
consertados = [0, 0]
for v in bm.verts:
    fs = list(v.link_faces)
    if not fs:
        continue
    eh_braco = sum(1 for f in fs if classe.get(f, False)) * 2 > len(fs)
    d = v[dl]
    tem_braco = sum(w for g, w in d.items() if g in cols_braco)
    if eh_braco and tem_braco < 0.5:
        # copia os pesos do vértice de braço mais perto
        _, k, _ = kd_b.find(tuple(mw @ v.co))
        orig = me.vertices[int(idx_braco[k])]
        d.clear()
        for g in orig.groups:
            d[g.group] = g.weight
        consertados[0] += 1
    elif not eh_braco and tem_braco > 0.0:
        resto = {g: w for g, w in d.items() if g not in cols_braco}
        s = sum(resto.values())
        d.clear()
        if s < 1e-6:
            d[col("Spine2")] = 1.0
        else:
            for g, w in resto.items():
                d[g] = w / s
        consertados[1] += 1
bm.to_mesh(me)
bm.free()
print("CORTE: arestas", len(divisa), "vértices ajustados braço/corpo", consertados)

bpy.ops.object.select_all(action='DESELECT')
arm.select_set(True)
corpo.select_set(True)
bpy.ops.export_scene.gltf(filepath=SAIDA, export_format='GLB', use_selection=True,
                          export_animations=False, export_skins=True, export_yup=True,
                          export_materials='EXPORT', export_image_format='AUTO')
print("EXPORTADO", SAIDA)

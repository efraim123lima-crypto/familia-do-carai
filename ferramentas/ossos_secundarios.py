# Adiciona ossos secundários (cauda, orelhas, cabelo e, só na mãe adulta,
# seios) ao esqueleto Mixamo dos modelos da família raposa, detectando as
# regiões da malha por geometria e pintando pesos por proximidade.
#
# Uso: blender --background --factory-startup --python ossos_secundarios.py --
#        <pasta_saida> <modo: teste|final> <nome> [<nome> ...]
import bpy, math, sys, heapq, os
from mathutils import Vector, Matrix
from mathutils.geometry import intersect_point_line

MODELOS = "C:/Godot/Familia-do-carai/assets/modelos/"
args = sys.argv[sys.argv.index("--") + 1:]
SAIDA, MODO, NOMES = args[0], args[1], args[2:]
os.makedirs(SAIDA, exist_ok=True)

# Seios só na personagem adulta (a mãe). Nunca em criança ou adolescente.
COM_SEIOS = {"mae_raposa"}


def smooth(a, b, x):
    if a == b:
        return 1.0 if x >= b else 0.0
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def dseg(p, a, b):
    _, t = intersect_point_line(p, a, b)
    t = max(0.0, min(1.0, t))
    return (p - (a + (b - a) * t)).length


def media(pts):
    s = Vector()
    for p in pts:
        s += p
    return s / max(1, len(pts))


def dijkstra(fontes, viz, pos, limite=1e9):
    dist = {}
    fila = [(0.0, f) for f in fontes]
    while fila:
        d, v = heapq.heappop(fila)
        if v in dist or d > limite:
            continue
        dist[v] = d
        for w in viz[v]:
            if w not in dist:
                heapq.heappush(fila, (d + (pos[v] - pos[w]).length, w))
    return dist


def processar(nome):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=MODELOS + nome + ".glb")
    for o in list(bpy.data.objects):
        if o.name.startswith("Icosphere"):  # forma de exibição criada pelo importador
            bpy.data.objects.remove(o)
    arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
    malha = [o for o in bpy.data.objects if o.type == 'MESH'][0]
    AW = arm.matrix_world
    ossos = {b.name.replace("mixamorig:", ""): b for b in arm.data.bones}
    J = lambda n: AW @ ossos[n].head_local
    H, S1, S2, N, Hd = J("Hips"), J("Spine1"), J("Spine2"), J("Neck"), J("Head")
    cx = Hd.x
    segs_todos = {n: (AW @ b.head_local, AW @ b.tail_local) for n, b in ossos.items() if b.use_deform}
    BRACO = ("Shoulder", "Arm", "ForeArm", "Hand")
    segs_braco = [s for n, s in segs_todos.items() if any(k in n for k in BRACO)]
    segs_corpo = [s for n, s in segs_todos.items() if n != "Head" and not any(k in n for k in BRACO)]

    # ---------- grafo da malha com os vértices de costura unidos ----------
    MW = malha.matrix_world
    me = malha.data
    chave = {}
    mapa = []          # vértice original -> vértice unido
    pos = []
    for v in me.vertices:
        p = MW @ v.co
        k = (round(p.x, 5), round(p.y, 5), round(p.z, 5))
        if k not in chave:
            chave[k] = len(pos)
            pos.append(p)
        mapa.append(chave[k])
    n = len(pos)
    viz = [set() for _ in range(n)]
    for e in me.edges:
        a, b = mapa[e.vertices[0]], mapa[e.vertices[1]]
        if a != b:
            viz[a].add(b); viz[b].add(a)
    d_todos = [min(dseg(p, a, b) for a, b in segs_todos.values()) for p in pos]
    d_corpo = [min(dseg(p, a, b) for a, b in segs_corpo) for p in pos]
    d_braco = [min(dseg(p, a, b) for a, b in segs_braco) for p in pos]
    altura = max(p.z for p in pos) - min(p.z for p in pos)

    regioes = {}   # nome -> (lista de pontos da cadeia, pai, {v: m}, {v: [(osso, w)]})
    usado = [0.0] * n

    # ================= CAUDA(S) =================
    # Até 3 caudas (Tail_*, TailB_*, TailC_*): acha a ponta mais longe do
    # esqueleto, marca essa cauda e procura a próxima no que sobrou.
    cauda = {}            # vértice -> u (0 = raiz, 1 = ponta), de todas as caudas
    L = 0.0
    caudas_achadas = 0
    for reg in ("Tail", "TailB", "TailC"):
        cand = [i for i in range(n) if pos[i].z < S1.z and i not in cauda]
        if not cand:
            break
        ponta = max(cand, key=lambda i: d_todos[i])
        if caudas_achadas > 0 and d_todos[ponta] < 0.2 * altura:
            break   # o que sobrou não é cauda (barra de saia etc.)
        g = dijkstra([ponta], viz, pos)
        raizes = [i for i in g if d_todos[i] < 0.075 and abs(pos[i].z - H.z) < 0.12 and pos[i].y > H.y and i not in cauda]
        if not raizes:
            break
        raiz = min(raizes, key=lambda i: g[i])
        Lc = g[raiz]
        if caudas_achadas > 0 and Lc < 0.2 * altura:
            break
        esta = {i: 1.0 - g[i] / Lc for i in g if g[i] < Lc and i not in cauda}
        faixa = lambda a, b: media([pos[i] for i, u in esta.items() if a <= u <= b])
        pts = [faixa(0.0, 0.06), faixa(0.30, 0.36), faixa(0.63, 0.70), faixa(0.94, 1.0)]
        m_c, w_c = {}, {}
        for i, u in esta.items():
            m = smooth(0.0, 0.25, u)
            k = min(2.5, max(0.5, u * 3.0))
            pesos = []
            for b in range(3):
                w = max(0.0, 1.0 - abs(k - (b + 0.5)))
                if w > 0:
                    pesos.append(("%s_%02d" % (reg, b + 1), w))
            m_c[i] = m
            w_c[i] = pesos
        regioes[reg] = (pts, "mixamorig:Hips", m_c, w_c)
        cauda.update(esta)
        if caudas_achadas == 0:
            L = Lc
        caudas_achadas += 1
    cauda_set = set(cauda)

    # ================= ORELHAS =================
    topo = [i for i in range(n) if pos[i].z > Hd.z]
    centro = [pos[i].z for i in topo if abs(pos[i].x - cx) < 0.02]
    centro.sort()
    z_cranio = centro[int(len(centro) * 0.9)] if centro else Hd.z + 0.1
    orelha_info = {}
    for lado, sinal in (("L", 1), ("R", -1)):
        lado_v = [i for i in topo if (pos[i].x - cx) * sinal > 0.015]
        tip = max(lado_v, key=lambda i: pos[i].z)
        comp = pos[tip].z - z_cranio
        comp = max(0.05 * altura, min(0.13 * altura, comp))
        base_z = pos[tip].z - comp
        go = dijkstra([tip], viz, pos, limite=comp * 1.8)
        sel = {i: (pos[i].z - base_z) / comp for i in go if pos[i].z > base_z - 0.01 * altura}
        anel = [pos[i] for i, u in sel.items() if u < 0.12]
        base = media(anel)
        m_o = {i: smooth(0.0, 0.45, u) for i, u in sel.items()}
        w_o = {i: [("Ear_" + lado, 1.0)] for i in sel}
        regioes["Ear_" + lado] = ([base, pos[tip]], "mixamorig:Head", m_o, w_o)
        orelha_info[lado] = (round(comp, 3), len(sel))

    # ================= SEIOS (só adulta) =================
    peito = set()
    if nome in COM_SEIOS:
        for lado, sinal in (("L", 1), ("R", -1)):
            c = [i for i in range(n) if S1.z - 0.02 < pos[i].z < N.z and 0.015 < (pos[i].x - cx) * sinal < 0.11 and d_braco[i] > 0.04]
            apice = min(c, key=lambda i: pos[i].y)
            prof = S2.y - pos[apice].y
            R = 0.42 * prof
            base = Vector((pos[apice].x, pos[apice].y + 0.65 * prof, pos[apice].z))
            m_s, w_s = {}, {}
            for i in range(n):
                p = pos[i]
                if (p.x - cx) * sinal < 0:
                    continue
                frente = (S2.y - p.y) / prof
                dl = math.hypot(p.x - pos[apice].x, p.z - pos[apice].z)
                m = smooth(0.5, 0.8, frente) * (1.0 - smooth(0.55 * R, R, dl))
                if m > 0.001:
                    m_s[i] = m; w_s[i] = [("Breast_" + lado, 1.0)]
                    peito.add(i)
            regioes["Breast_" + lado] = ([base, pos[apice]], "mixamorig:Spine2", m_s, w_s)

    # ================= CABELO =================
    # O cabelo começa a "cair" numa altura proporcional ao tamanho da cabeça
    # (a criança tem cabeça grande e o osso Head fica na altura do queixo).
    z_ini = max(Hd.z + 0.01 * altura, Hd.z + 0.35 * (z_cranio - Hd.z))
    # Com mais de uma cauda o cabelo para no quadril (senão "vaza" para as caudas)
    z_fim = H.z if caudas_achadas > 1 else H.z - 0.22 * altura
    seg_pescoco = segs_todos["Neck"]
    grupos = {"Back": [], "L": [], "R": []}
    cand_h = {}
    for i in range(n):
        p = pos[i]
        if p.z > z_ini or p.z < z_fim or i in cauda_set or i in peito:
            continue
        if d_braco[i] < 0.045:
            continue
        if p.z > N.z and p.y < Hd.y - 0.02:      # rosto
            continue
        if p.z < Hd.z and dseg(p, *seg_pescoco) < 0.085 and p.y < N.y + 0.03:   # gola
            continue
        frente_peito = p.y < S2.y and abs(p.x - cx) < 0.11 and p.z < N.z
        if frente_peito:
            continue
        bruto = smooth(0.065, 0.11, d_corpo[i])
        if bruto < 0.01:
            continue
        cand_h[i] = bruto
    # Só vale o que estiver ligado ao couro cabeludo por vértices de cabelo
    # (assim saia, babados e roupa não entram como cabelo).
    sementes = [i for i in cand_h if pos[i].z > z_ini - 0.06 * altura]
    ligado = set(sementes)
    pilha = list(sementes)
    while pilha:
        a = pilha.pop()
        for b in viz[a]:
            if b in cand_h and b not in ligado:
                ligado.add(b); pilha.append(b)
    m_h = {}
    for i in ligado:
        p = pos[i]
        m_h[i] = cand_h[i] * smooth(z_ini, z_ini - 0.07 * altura, p.z)
        if m_h[i] < 0.01:
            continue
        ang = math.degrees(math.atan2(p.x - cx, p.y - N.y))   # 0 = costas, +90 = esquerda
        if abs(ang) < 55:
            grupos["Back"].append(i)
        elif ang > 0:
            grupos["L"].append(i)
        else:
            grupos["R"].append(i)
    cabelo_info = {}
    for nome_g, vs in grupos.items():
        if len(vs) < 20:
            # Quase sem cabelo nesse lado: cadeia curta perto da cabeça, sem pesos.
            ox = {"Back": 0, "L": 0.06, "R": -0.06}[nome_g]
            oy = {"Back": 0.06, "L": 0, "R": 0}[nome_g]
            p0 = Hd + Vector((ox, oy, 0))
            pts = [p0, p0 + Vector((0, 0, -0.04)), p0 + Vector((0, 0, -0.08))]
            regioes["Hair_" + nome_g] = (pts, "mixamorig:Head", {}, {})
            cabelo_info[nome_g] = 0
            continue
        zs = sorted(pos[i].z for i in vs)
        z_baixo = zs[int(len(zs) * 0.03)]
        topo_c = media([pos[i] for i in vs if pos[i].z > z_ini - 0.08 * altura]) if any(pos[i].z > z_ini - 0.08 * altura for i in vs) else media([pos[i] for i in vs])
        meio_z = (z_ini + z_baixo) / 2
        meio = media([pos[i] for i in vs if abs(pos[i].z - meio_z) < 0.04 * altura] or [pos[i] for i in vs])
        fim = media([pos[i] for i in vs if pos[i].z < z_baixo + 0.05 * altura])
        p0 = Vector((topo_c.x, topo_c.y, z_ini))
        pts = [p0, Vector((meio.x, meio.y, meio_z)), Vector((fim.x, fim.y, z_baixo))]
        mm, ww = {}, {}
        for i in vs:
            u = (z_ini - pos[i].z) / max(1e-4, z_ini - z_baixo)
            w2 = smooth(0.3, 0.7, u)
            mm[i] = m_h[i]
            ww[i] = [("Hair_%s_01" % nome_g, 1 - w2), ("Hair_%s_02" % nome_g, w2)]
        regioes["Hair_" + nome_g] = (pts, "mixamorig:Head", mm, ww)
        cabelo_info[nome_g] = len(vs)

    # ---------- cria os ossos ----------
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm.data.edit_bones
    inv = AW.inverted()
    nomes_osso = {
        "Tail": ["Tail_01", "Tail_02", "Tail_03"],
        "TailB": ["TailB_01", "TailB_02", "TailB_03"],
        "TailC": ["TailC_01", "TailC_02", "TailC_03"],
        "Ear_L": ["Ear_L"], "Ear_R": ["Ear_R"],
        "Breast_L": ["Breast_L"], "Breast_R": ["Breast_R"],
        "Hair_L": ["Hair_L_01", "Hair_L_02"], "Hair_R": ["Hair_R_01", "Hair_R_02"],
        "Hair_Back": ["Hair_Back_01", "Hair_Back_02"],
    }
    for reg, (pts, pai, _, _) in regioes.items():
        anterior = eb[pai]
        for k, nb in enumerate(nomes_osso[reg]):
            b = eb.new(nb)
            b.head = inv @ pts[k]
            b.tail = inv @ pts[k + 1]
            if (b.tail - b.head).length < 0.005:
                b.tail = b.head + Vector((0, 0, 0.02))
            b.parent = anterior
            b.use_connect = k > 0
            b.use_deform = True
            anterior = b
    bpy.ops.object.mode_set(mode='OBJECT')

    # ---------- pesos ----------
    # Soma das máscaras limitada a 1 (cauda > orelhas > seios > cabelo).
    m_final = [dict() for _ in range(n)]
    restante = [1.0] * n
    for reg in ["Tail", "TailB", "TailC", "Ear_L", "Ear_R", "Breast_L", "Breast_R", "Hair_Back", "Hair_L", "Hair_R"]:
        if reg not in regioes:
            continue
        _, _, mm, ww = regioes[reg]
        for i, m in mm.items():
            m = min(m, restante[i])
            if m <= 0:
                continue
            restante[i] -= m
            tot = sum(w for _, w in ww[i]) or 1
            for ob, w in ww[i]:
                m_final[i][ob] = m_final[i].get(ob, 0) + m * w / tot
    grupos_vg = {vg.name: vg for vg in malha.vertex_groups}
    for nomes in nomes_osso.values():
        for nb in nomes:
            if nb in arm.data.bones and nb not in grupos_vg:
                grupos_vg[nb] = malha.vertex_groups.new(name=nb)
    hips = grupos_vg["mixamorig:Hips"]
    por_indice = {vg.index: vg for vg in malha.vertex_groups}
    for vi, v in enumerate(me.vertices):
        i = mapa[vi]
        novos = m_final[i]
        if not novos and i not in cauda_set:
            continue
        antigos = {g.group: g.weight for g in v.groups if g.weight > 0}
        s = sum(antigos.values()) or 1.0
        antigos = {k: w / s for k, w in antigos.items()}
        if i in cauda_set:
            # A base da cauda passa a seguir o quadril (antes seguia a perna).
            b = smooth(0.0, 0.1, cauda[i])
            antigos = {k: w * (1 - b) for k, w in antigos.items()}
            antigos[hips.index] = antigos.get(hips.index, 0) + b
        total_novo = sum(novos.values())
        for gi, w in antigos.items():
            por_indice[gi].add([vi], w * (1 - total_novo), 'REPLACE')
        for ob, w in novos.items():
            grupos_vg[ob].add([vi], w, 'REPLACE')

    # limita a 4 influências por vértice (padrão do glTF/Godot) e normaliza
    bpy.context.view_layer.objects.active = malha
    malha.select_set(True)
    bpy.ops.object.mode_set(mode='WEIGHT_PAINT')
    bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL', limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
    bpy.ops.object.mode_set(mode='OBJECT')

    print("RESUMO", nome, "caudas", caudas_achadas, "cauda_verts", len(cauda), "comp_cauda", round(L, 3),
          "orelhas", orelha_info, "cabelo", cabelo_info,
          "seios", {k: len(regioes[k][2]) for k in ("Breast_L", "Breast_R") if k in regioes},
          "ossos", len(arm.data.bones))
    return arm, malha, regioes, mapa


def cor_regioes(malha, arm):
    cores = {"Tail": (1, .2, .1), "Ear": (1, .9, .1), "Hair_L": (.2, 1, .3), "Hair_R": (.1, .9, 1),
             "Hair_Back": (.3, .4, 1), "Breast": (1, .3, 1)}
    me = malha.data
    attr = me.color_attributes.new("regioes", 'FLOAT_COLOR', 'POINT')
    idx = {vg.index: vg.name for vg in malha.vertex_groups}
    for v in me.vertices:
        c = Vector((.55, .55, .55))
        for g in v.groups:
            nm = idx[g.group]
            for k, cor in cores.items():
                if nm.startswith(k):
                    c = c.lerp(Vector(cor), min(1, g.weight * 1.3))
        attr.data[v.index].color = (*c, 1)


def renderizar(nome, sufixo, vistas=("frente", "costas", "lado", "lado2")):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_WORKBENCH'
    sc.display.shading.light = 'STUDIO'
    sc.display.shading.color_type = 'VERTEX'
    sc.render.resolution_x, sc.render.resolution_y = 420, 520
    cam = bpy.data.objects.get("cam") or bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    if cam.name not in sc.collection.objects:
        sc.collection.objects.link(cam)
    cam.data.type = 'ORTHO'; cam.data.ortho_scale = 1.15; sc.camera = cam
    defs = {"frente": (0, -3, .5, (90, 0, 0)), "costas": (0, 3, .5, (90, 0, 180)),
            "lado": (3, 0, .5, (90, 0, 90)), "lado2": (-3, 0, .5, (90, 0, -90))}
    for v in vistas:
        x, y, z, r = defs[v]
        cam.location = (x, y, z); cam.rotation_euler = [math.radians(a) for a in r]
        sc.render.filepath = f"{SAIDA}/{nome}_{sufixo}_{v}.png"
        bpy.ops.render.render(write_still=True)


def posar_teste(arm):
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='POSE')
    rot = {"Tail_01": (0, 0, 35), "Tail_02": (0, 0, 25), "TailB_01": (0, 0, -30), "TailC_01": (20, 0, 0), "Ear_L": (0, 0, 30), "Ear_R": (0, 0, -30),
           "Hair_Back_01": (25, 0, 0), "Hair_L_01": (0, 0, 25), "Hair_R_01": (0, 0, -25),
           "Breast_L": (20, 0, 0), "Breast_R": (20, 0, 0)}
    for nb, r in rot.items():
        pb = arm.pose.bones.get(nb)
        if pb:
            pb.rotation_mode = 'XYZ'
            pb.rotation_euler = [math.radians(a) for a in r]
    bpy.ops.object.mode_set(mode='OBJECT')


def exportar(nome, destino):
    bpy.ops.object.select_all(action='DESELECT')
    for o in bpy.data.objects:
        if o.name != "cam":
            o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=destino, export_format='GLB', use_selection=True,
                              export_animations=False, export_skins=True, export_yup=True,
                              export_materials='EXPORT', export_image_format='AUTO')


for nome in NOMES:
    arm, malha, regioes, mapa = processar(nome)
    if MODO == "teste":
        cor_regioes(malha, arm)
        renderizar(nome, "regioes")
        posar_teste(arm)
        renderizar(nome, "pose", ("frente", "costas", "lado"))
        bpy.ops.object.select_all(action='DESELECT')
        posar = None
    destino = os.path.join(SAIDA, nome + ".glb") if MODO == "teste" else MODELOS + nome + ".glb"
    if MODO == "teste":
        # volta para a pose de descanso antes de exportar a cópia de teste
        for pb in arm.pose.bones:
            pb.rotation_euler = (0, 0, 0); pb.rotation_quaternion = (1, 0, 0, 0)
    exportar(nome, destino)
    print("EXPORTADO", destino)

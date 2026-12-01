# Transforma a floresta da Poly Haven (polyhaven_pine_fir_forest.blend) em
# modelos LEVES para o jogo: pinheiros e abetos com poucos polígonos.
#
# Como funciona:
#   - As árvores do .blend são feitas por Geometry Nodes e têm MILHÕES de
#     polígonos (cada raminho de agulhas tem ~3.000). Aqui o último
#     "Realize Instances" de cada árvore é desligado: assim cada raminho vira
#     uma instância (posição + giro + tamanho) em vez de malha pesada.
#   - Cada TIPO de raminho é fotografado de cima (Cycles, fundo transparente)
#     num ATLAS 2048x2048 — e cada raminho da árvore vira um CARTÃO (um
#     quadrado com a foto do raminho), no mesmo lugar e no mesmo giro.
#   - Tronco e galhos (sem as agulhas) são reduzidos (Decimate) para ~3.500
#     faces, com materiais simples (cor + normal map, texturas em 1024).
#   - Também exporta plantas do chão: samambaias, pedras com musgo, tronco
#     caído, árvore morta caída e tapete de agulhas.
#
# Uso:
#   blender -b polyhaven_pine_fir_forest.blend --python pinheiros_jogo.py -- <saida.glb> <atlas.png>
import bpy, bmesh, sys, os, math
import numpy as np
from mathutils import Matrix, Vector

a = sys.argv[sys.argv.index("--") + 1:]
SAIDA, ATLAS = a[0], a[1]
TEX = 1024
FACES_TRONCO = 3500
ESCALA_CARTAO = 1.6     # cartão maior que o raminho = copa mais cheia

# nome no .blend -> nome no jogo
ARVORES = {
    "pine_01": "pinheiro_1", "pine_03": "pinheiro_2", "pine_05": "pinheiro_3",
    "silver_fir_01": "abeto_1", "silver_fir_03": "abeto_2", "silver_fir_05": "abeto_3",
    "pine_sapling_medium_a": "pinheiro_jovem_1", "pine_sapling_medium_c": "pinheiro_jovem_2",
    "fir_sapling_medium_b": "abeto_jovem_1",
}
# extras (objetos comuns): nome no .blend -> (nome no jogo, faces máximas)
EXTRAS = {
    "fern_02_a_lod1": ("samambaia_1", 400), "fern_02_b_lod1": ("samambaia_2", 400),
    "fern_02_c_lod1": ("samambaia_3", 400), "fern_02_d_lod1": ("samambaia_4", 400),
    "rock_moss_set_01_a_lod1": ("pedra_musgo_1", 900), "rock_moss_set_01_c_lod1": ("pedra_musgo_2", 900),
    "rock_moss_set_01_e_lod1": ("pedra_musgo_3", 900),
    "tree_trunk_lod1": ("tronco_caido", 1500), "dead_tree_lod1": ("arvore_caida", 2500),
}

sc = bpy.context.scene
# Para caber na memória (8 GB): tira da cena TUDO (terreno, ruínas, mato
# espalhado...) e põe só as árvores escolhidas numa coleção nova.
for c in list(sc.collection.children):
    sc.collection.children.unlink(c)
for o in list(sc.collection.objects):
    sc.collection.objects.unlink(o)
FONTE = bpy.data.collections.new("arvores_escolhidas")
sc.collection.children.link(FONTE)
for nome in ARVORES:
    FONTE.objects.link(bpy.data.objects[nome])

# 1) desliga o Realize Instances que vai direto para a saída de cada árvore
for o in bpy.data.objects:
    if o.name not in ARVORES:
        continue
    for m in o.modifiers:
        if m.type == 'NODES' and m.node_group:
            for n in m.node_group.nodes:
                if n.bl_idname == 'GeometryNodeRealizeInstances' and any(
                        l.to_node.bl_idname == 'NodeGroupOutput' for s in n.outputs for l in s.links):
                    n.mute = True
                    print("DESLIGADO", o.name, m.node_group.name, n.name)
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()


def extrair(ob):
    """Copia a malha (avaliada) para arrays: vértices, faces, UV, material."""
    me = ob.data
    nv, nl, npl = len(me.vertices), len(me.loops), len(me.polygons)
    co = np.empty(nv * 3, np.float32); me.vertices.foreach_get("co", co)
    lv = np.empty(nl, np.int32); me.loops.foreach_get("vertex_index", lv)
    ls = np.empty(npl, np.int32); me.polygons.foreach_get("loop_start", ls)
    lt = np.empty(npl, np.int32); me.polygons.foreach_get("loop_total", lt)
    mi = np.empty(npl, np.int32); me.polygons.foreach_get("material_index", mi)
    uv = np.zeros(nl * 2, np.float32)
    if me.uv_layers.active:
        me.uv_layers.active.data.foreach_get("uv", uv)
    mats = [s.material.name if s.material else "" for s in ob.material_slots] or [""]
    validos = [m for m in mats if m]
    mats = [m or (validos[0] if validos else "") for m in mats]
    return {"co": co.reshape(-1, 3), "lv": lv, "ls": ls, "lt": lt, "mi": mi, "uv": uv.reshape(-1, 2), "mats": mats}


def juntar(partes):
    """partes: [(dados, Matrix)] -> uma malha só (com a lista de materiais unida)."""
    co, lv, lt, mi, uv, mats = [], [], [], [], [], []
    base_v = 0
    for d, mat in partes:
        M = np.array(mat, np.float32)
        p = np.c_[d["co"], np.ones(len(d["co"]), np.float32)] @ M.T
        co.append(p[:, :3]); lv.append(d["lv"] + base_v); lt.append(d["lt"]); uv.append(d["uv"])
        mapa = []
        for nm in d["mats"]:
            if nm not in mats:
                mats.append(nm)
            mapa.append(mats.index(nm))
        mi.append(np.array(mapa, np.int32)[np.clip(d["mi"], 0, len(mapa) - 1)])
        base_v += len(d["co"])
    return np.concatenate(co), np.concatenate(lv), np.concatenate(lt), np.concatenate(mi), np.concatenate(uv), mats


def criar_malha(nome, co, lv, lt, mi, uv, materiais):
    me = bpy.data.meshes.new(nome)
    me.vertices.add(len(co)); me.vertices.foreach_set("co", co.astype(np.float32).ravel())
    me.loops.add(len(lv)); me.loops.foreach_set("vertex_index", lv.astype(np.int32))
    me.polygons.add(len(lt))
    ls = np.concatenate([[0], np.cumsum(lt)[:-1]]).astype(np.int32)
    me.polygons.foreach_set("loop_start", ls); me.polygons.foreach_set("loop_total", lt.astype(np.int32))
    me.polygons.foreach_set("material_index", mi.astype(np.int32))
    camada = me.uv_layers.new(name="UVMap"); camada.data.foreach_set("uv", uv.astype(np.float32).ravel())
    for m in materiais:
        me.materials.append(m)
    me.update(calc_edges=True); me.validate()
    return me


# ---------- materiais simples ----------
_imgs = {}


def imagem(caminho, alfa_de=None, dados=False):
    """Carrega e reduz para 1024. Com alfa_de: junta a cor com o alfa de outra imagem.
    dados=True: normal map (Non-Color) — trocar isso DEPOIS de reduzir recarrega do disco."""
    chave = (caminho, alfa_de)
    if chave in _imgs:
        return _imgs[chave]
    img = bpy.data.images.load(bpy.path.abspath(caminho), check_existing=False)
    if dados:
        img.colorspace_settings.name = "Non-Color"
    if img.size[0] > TEX:
        img.scale(TEX, max(1, TEX * img.size[1] // img.size[0]))
    if alfa_de:
        al = bpy.data.images.load(bpy.path.abspath(alfa_de), check_existing=True)
        al.scale(img.size[0], img.size[1])
        px = np.empty(img.size[0] * img.size[1] * 4, np.float32); img.pixels.foreach_get(px)
        pa = np.empty_like(px); al.pixels.foreach_get(pa)
        px = px.reshape(-1, 4); px[:, 3] = pa.reshape(-1, 4)[:, 0]
        nova = bpy.data.images.new(os.path.basename(caminho).replace("_diff", "_rgba").replace(".png", ""),
                                   img.size[0], img.size[1], alpha=True)
        nova.pixels.foreach_set(px.ravel()); nova.file_format = 'PNG'; nova.pack()
        img = nova
    _imgs[chave] = img
    return img


def principled(m):
    """O nó Principled do material (cria se o material novo vier vazio)."""
    nt = m.node_tree
    for n in nt.nodes:
        if n.bl_idname == 'ShaderNodeBsdfPrincipled':
            return n
    out = next((n for n in nt.nodes if n.bl_idname == 'ShaderNodeOutputMaterial'), None) or nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs[0], out.inputs["Surface"])
    return b


def mat_simples(nome, diff, nor=None, alfa=None, rough=0.9):
    m = bpy.data.materials.get("jogo_" + nome)
    if m:
        return m
    m = bpy.data.materials.new("jogo_" + nome)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = principled(m)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = 0.0
    t = nt.nodes.new("ShaderNodeTexImage"); t.image = imagem(diff, alfa)
    nt.links.new(t.outputs["Color"], bsdf.inputs["Base Color"])
    if alfa:
        nt.links.new(t.outputs["Alpha"], bsdf.inputs["Alpha"])
        m.use_backface_culling = False
        try:
            m.surface_render_method = 'DITHERED'
        except Exception:
            pass
    if nor:
        tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = imagem(nor, dados=True)
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nt.links.new(tn.outputs["Color"], nm.inputs["Color"]); nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def texturas_de(nome_mat):
    """Acha as imagens de cor / normal / alfa usadas por um material do .blend."""
    m = bpy.data.materials.get(nome_mat)
    achados = {}
    def varrer(nt):
        for n in nt.nodes:
            if n.bl_idname == 'ShaderNodeTexImage' and n.image:
                f = n.image.filepath.lower()
                for k in ("_diff.", "_nor_gl.", "_alpha.", "_diffuse.", "_mask."):
                    if k in f and k not in achados:
                        achados[k] = n.image.filepath
            if n.bl_idname == 'ShaderNodeGroup' and n.node_tree:
                varrer(n.node_tree)
    if m and m.node_tree:
        varrer(m.node_tree)
    return achados


def mat_de(nome_mat, com_alfa=False):
    t = texturas_de(nome_mat)
    diff = t.get("_diff.") or t.get("_diffuse.")
    if not diff:
        return bpy.data.materials.get(nome_mat)
    alfa = (t.get("_alpha.") or t.get("_mask.")) if com_alfa else None
    return mat_simples(nome_mat, diff, t.get("_nor_gl."), alfa)


def decimar(ob, alvo):
    n = len(ob.data.polygons)
    if n <= alvo:
        return
    md = ob.modifiers.new("dec", 'DECIMATE')
    md.ratio = alvo / n
    md.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = ob
    with bpy.context.temp_override(object=ob, active_object=ob):
        bpy.ops.object.modifier_apply(modifier=md.name)


# 2) junta as peças de cada árvore
COL = bpy.data.collections.new("jogo"); sc.collection.children.link(COL)
raminhos = {}      # nome da malha -> dados (para o atlas)
arvores = {}       # nome jogo -> {"tronco": [(dados, M)], "cartoes": [(chave, M)], "esp": "pine"/"fir"}
for inst in dg.object_instances:
    par = inst.parent.original.name if inst.parent else None
    if par not in ARVORES or inst.object.type != 'MESH':
        continue
    ob = inst.object
    pai = bpy.data.objects[par]
    rel = pai.matrix_world.inverted() @ inst.matrix_world
    mats = [s.material.name if s.material else "" for s in ob.material_slots]
    reg = arvores.setdefault(ARVORES[par], {"tronco": [], "cartoes": [], "esp": "fir" if "fir" in par else "pine"})
    validos = [m for m in mats if m]
    if any("dead_branches" in m for m in validos) and len(ob.data.polygons) < 400:
        continue   # galhos secos: cartões com alfa que ficariam pretos — fora
    if validos and all(m.endswith("_twig") for m in validos):
        chave = ob.data.name
        if chave not in raminhos:
            raminhos[chave] = extrair(ob)
        reg["cartoes"].append((chave, rel.copy()))
    else:
        reg["tronco"].append((extrair(ob), rel.copy()))
print("RAMINHOS", len(raminhos), {k: len(v["lt"]) for k, v in raminhos.items()}, flush=True)

# 3) atlas dos raminhos (foto de cima)
lado = math.ceil(math.sqrt(len(raminhos)))
cel = 1.0 / lado
cena_atlas = bpy.data.scenes.new("atlas")
cena_atlas.render.engine = 'CYCLES'
cena_atlas.cycles.samples = 24
cena_atlas.cycles.use_denoising = False
cena_atlas.render.film_transparent = True
cena_atlas.render.resolution_x = cena_atlas.render.resolution_y = 2048
cena_atlas.view_settings.view_transform = 'Standard'
cena_atlas.render.image_settings.file_format = 'PNG'
cena_atlas.render.image_settings.color_mode = 'RGBA'
cena_atlas.render.filepath = ATLAS
cena_atlas.world = bpy.data.worlds.new("atlas_mundo")
retangulos = {}    # chave -> (xmin, xmax, ymin, ymax, z, u0, u1, v0, v1)
mats_foto = {}
for i, (chave, d) in enumerate(sorted(raminhos.items())):
    co = d["co"]
    x0, y0, z0 = co.min(0); x1, y1, z1 = co.max(0)
    w, h = x1 - x0, y1 - y0
    s = cel * 0.96 / max(w, h)                          # cabe na célula
    cx, cy = (i % lado + 0.5) * cel, 1.0 - (i // lado + 0.5) * cel
    u0, u1 = cx - w * s / 2, cx + w * s / 2
    v0, v1 = cy - h * s / 2, cy + h * s / 2
    retangulos[chave] = (x0, x1, y0, y1, (z0 + z1) / 2, u0, u1, v0, v1)
    nome_mat = d["mats"][0]
    if nome_mat not in mats_foto:   # emissão = só a cor da textura (sem luz)
        t = texturas_de(nome_mat)
        mf = bpy.data.materials.new("foto_" + nome_mat); mf.use_nodes = True
        nt = mf.node_tree; nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        em = nt.nodes.new("ShaderNodeEmission")
        tr = nt.nodes.new("ShaderNodeBsdfTransparent")
        mix = nt.nodes.new("ShaderNodeMixShader")
        tc = nt.nodes.new("ShaderNodeTexImage"); tc.image = bpy.data.images.load(bpy.path.abspath(t["_diff."]), check_existing=True)
        ta = nt.nodes.new("ShaderNodeTexImage"); ta.image = bpy.data.images.load(bpy.path.abspath(t["_alpha."]), check_existing=True)
        ta.image.colorspace_settings.name = "Non-Color"
        nt.links.new(tc.outputs["Color"], em.inputs["Color"])
        nt.links.new(ta.outputs["Color"], mix.inputs[0])
        nt.links.new(tr.outputs[0], mix.inputs[1]); nt.links.new(em.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs["Surface"])
        mats_foto[nome_mat] = mf
    # coloca o raminho na sua célula (mundo do atlas: 0..1 em X e Y)
    M = Matrix.Translation(Vector((cx, cy, 0))) @ Matrix.Scale(s, 4) @ Matrix.Translation(Vector((-(x0 + x1) / 2, -(y0 + y1) / 2, -z1)))
    co_, lv_, lt_, mi_, uv_, _ = juntar([(d, M)])
    me = criar_malha("foto_" + chave, co_, lv_, lt_, np.zeros_like(mi_), uv_, [mats_foto[nome_mat]])
    ob = bpy.data.objects.new("foto_" + chave, me); cena_atlas.collection.objects.link(ob)
cam = bpy.data.cameras.new("cam_atlas"); cam.type = 'ORTHO'; cam.ortho_scale = 1.0
camo = bpy.data.objects.new("cam_atlas", cam); cena_atlas.collection.objects.link(camo)
camo.location = (0.5, 0.5, 5.0)
cena_atlas.camera = camo
with bpy.context.temp_override(scene=cena_atlas):
    bpy.ops.render.render(write_still=True, scene=cena_atlas.name)
print("ATLAS", ATLAS)
img_atlas = bpy.data.images.load(ATLAS)
img_atlas.pack()
mat_cartao = bpy.data.materials.new("agulhas_cartao")
mat_cartao.use_nodes = True
b = principled(mat_cartao)
b.inputs["Roughness"].default_value = 0.85
ta = mat_cartao.node_tree.nodes.new("ShaderNodeTexImage"); ta.image = img_atlas
mat_cartao.node_tree.links.new(ta.outputs["Color"], b.inputs["Base Color"])
mat_cartao.node_tree.links.new(ta.outputs["Alpha"], b.inputs["Alpha"])
mat_cartao.use_backface_culling = False

# 4) monta cada árvore: nó vazio + "tronco" (reduzido) + "agulhas" (cartões)
saida = []
for nome, reg in arvores.items():
    raiz = bpy.data.objects.new(nome, None); COL.objects.link(raiz); saida.append(raiz)
    co, lv, lt, mi, uv, mats = juntar(reg["tronco"])
    materiais = [mat_de(m) for m in mats]
    me = criar_malha(nome + "_tronco", co, lv, lt, mi, uv, materiais)
    tronco = bpy.data.objects.new(nome + "_tronco", me); COL.objects.link(tronco); tronco.parent = raiz
    decimar(tronco, FACES_TRONCO)
    saida.append(tronco)
    altura = float(co[:, 2].max())
    # cartões
    vs, uvs, nrm = [], [], []
    for chave, M in reg["cartoes"]:
        x0, x1, y0, y1, z, u0, u1, v0, v1 = retangulos[chave]
        # cartão um pouco maior que o raminho (copa mais cheia), a partir da base (y0)
        xc = (x0 + x1) / 2
        x0, x1 = xc + (x0 - xc) * ESCALA_CARTAO, xc + (x1 - xc) * ESCALA_CARTAO
        y1 = y0 + (y1 - y0) * ESCALA_CARTAO
        meia = (x1 - x0) / 2
        planos = [
            [Vector((x0, y0, z)), Vector((x1, y0, z)), Vector((x1, y1, z)), Vector((x0, y1, z))],
            # 2º cartão, cruzado (de pé), para a copa não sumir vista de lado
            [Vector((xc, y0, z - meia)), Vector((xc, y0, z + meia)), Vector((xc, y1, z + meia)), Vector((xc, y1, z - meia))],
        ]
        for cantos in planos:
            ps = [M @ c for c in cantos]
            centro = sum(ps, Vector()) / 4
            # normal "de copa": para fora do tronco e para cima (luz mais macia)
            n = Vector((centro.x, centro.y, 0)).normalized() * 0.8 + Vector((0, 0, 0.6))
            n.normalize()
            vs += ps; nrm += [n] * 4
            uvs += [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
    k = len(vs) // 4
    me = bpy.data.meshes.new(nome + "_agulhas")
    me.from_pydata([tuple(v) for v in vs], [], [(4 * i, 4 * i + 1, 4 * i + 2, 4 * i + 3) for i in range(k)])
    camada = me.uv_layers.new(name="UVMap")
    camada.data.foreach_set("uv", np.array([uvs[l.vertex_index] for l in me.loops], np.float32).ravel())
    me.materials.append(mat_cartao)
    me.normals_split_custom_set_from_vertices([tuple(n) for n in nrm])
    ag = bpy.data.objects.new(nome + "_agulhas", me); COL.objects.link(ag); ag.parent = raiz
    saida.append(ag)
    print("ARVORE", nome, "tronco", len(tronco.data.polygons), "faces | cartoes", k, "| altura", round(altura, 1), flush=True)

# 5) extras do chão
for nome_b, (nome, maxf) in EXTRAS.items():
    o = bpy.data.objects.get(nome_b)
    if o is None:
        print("NAO ACHEI", nome_b); continue
    oe = o   # objetos simples (fora da cena): a malha original basta
    d = extrair(oe)
    co = d["co"]
    base = np.array([(co[:, 0].min() + co[:, 0].max()) / 2, (co[:, 1].min() + co[:, 1].max()) / 2, co[:, 2].min()])
    co_, lv_, lt_, mi_, uv_, mats = juntar([(d, Matrix.Translation(Vector(-base)))])
    alfa = any(x in nome for x in ("samambaia", "tapete"))
    materiais = [mat_de(m, com_alfa=alfa) for m in mats]
    me = criar_malha(nome, co_, lv_, lt_, mi_, uv_, materiais)
    ob = bpy.data.objects.new(nome, me); COL.objects.link(ob)
    decimar(ob, maxf)
    saida.append(ob)
    dims = co.max(0) - co.min(0)
    print("EXTRA", nome, len(ob.data.polygons), "faces | tamanho", [round(float(x), 2) for x in dims])

# 6) exporta só o que foi montado
for o in bpy.context.view_layer.objects:
    o.select_set(False)
for o in saida:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=SAIDA, export_format='GLB', use_selection=True, export_yup=True,
                          export_materials='EXPORT', export_image_format='AUTO', export_apply=False)
print("EXPORTADO", SAIDA)

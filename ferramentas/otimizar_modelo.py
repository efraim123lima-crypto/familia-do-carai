# Otimiza um .glb com esqueleto: malha leve + normal map "assado" da malha original.
#
# Uso: blender --background --factory-startup --python otimizar_modelo.py -- <entrada.glb> <saida.glb> [vertices_alvo=27000] [tamanho_normal=2048]
#
# 1) Duplica a malha (a cópia de ALTA definição fica só como fonte do bake).
# 2) Reduz a malha com Decimate (COLLAPSE) até ~vertices_alvo. Os pesos dos
#    ossos (Armature, cauda, orelhas, cabelo...) e os UVs são mantidos; no
#    fim limita a 4 ossos por vértice e normaliza.
# 3) Bake do Normal Map (Cycles, "selecionado para ativo") da alta para a
#    leve — inclui o normal map original da alta — numa imagem nova.
# 4) Liga a imagem nova no lugar do normal map antigo (a cor/Base Color
#    continua a mesma) e exporta só a malha leve + esqueleto.
import bpy, sys, os
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
ENTRADA, SAIDA = args[0], args[1]
ALVO = int(args[2]) if len(args) > 2 else 27000
TAM = int(args[3]) if len(args) > 3 else 2048

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ENTRADA)
for o in list(bpy.data.objects):
    if o.name.startswith("Icosphere"):
        bpy.data.objects.remove(o)
arm = [o for o in bpy.data.objects if o.type == 'ARMATURE'][0]
malhas = [o for o in bpy.data.objects if o.type == 'MESH']

# junta as partes numa malha só (se vierem várias)
bpy.ops.object.select_all(action='DESELECT')
for o in malhas:
    o.select_set(True)
bpy.context.view_layer.objects.active = malhas[0]
if len(malhas) > 1:
    bpy.ops.object.join()
leve = bpy.context.active_object
leve.name = "Corpo"

# une as cópias de vértices das costuras (UV fica nos cantos: não se perde)
bpy.ops.object.mode_set(mode='EDIT')
bpy.ops.mesh.select_all(action='SELECT')
bpy.ops.mesh.remove_doubles(threshold=1e-5)
bpy.ops.object.mode_set(mode='OBJECT')
antes = len(leve.data.vertices)

# --- 1) cópia de ALTA definição (fonte do bake) ---
alta = leve.copy()
alta.data = leve.data.copy()
alta.name = "Corpo_alta"
bpy.context.collection.objects.link(alta)

# --- 2) reduz a leve (Decimate primeiro na pilha, antes do Armature) ---
dec = leve.modifiers.new("Reduzir", 'DECIMATE')
dec.decimate_type = 'COLLAPSE'
dec.ratio = min(1.0, ALVO / max(antes, 1))
bpy.context.view_layer.objects.active = leve
bpy.ops.object.modifier_move_to_index(modifier=dec.name, index=0)
bpy.ops.object.modifier_apply(modifier=dec.name)
depois = len(leve.data.vertices)
bpy.ops.object.select_all(action='DESELECT')
leve.select_set(True)
bpy.context.view_layer.objects.active = leve
bpy.ops.object.mode_set(mode='WEIGHT_PAINT')
bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL', limit=4)
bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
bpy.ops.object.mode_set(mode='OBJECT')
print("MALHA", antes, "->", depois, "vértices;", len(leve.vertex_groups), "grupos de ossos mantidos")

# --- 3) bake do normal map ---
# a leve ganha materiais próprios (cópias) com a imagem nova de destino
img = bpy.data.images.new(os.path.splitext(os.path.basename(SAIDA))[0] + "_normal_bake", TAM, TAM, alpha=False)
img.colorspace_settings.name = 'Non-Color'
for i, mat in enumerate(leve.data.materials):
    if mat is None:
        continue
    novo = mat.copy()
    leve.data.materials[i] = novo
    alvo = novo.node_tree.nodes.new("ShaderNodeTexImage")
    alvo.name = "BakeNormal"
    alvo.image = img
    alvo.interpolation = 'Linear'
    novo.node_tree.nodes.active = alvo

# armature desligado nas duas durante o bake (pose de descanso)
for o in (alta, leve):
    for m in o.modifiers:
        if m.type == 'ARMATURE':
            m.show_render = False
            m.show_viewport = False

cena = bpy.context.scene
cena.render.engine = 'CYCLES'
cena.cycles.device = 'CPU'
cena.cycles.samples = 4
altura = max(v.co.z for v in alta.data.vertices) - min(v.co.z for v in alta.data.vertices)
cena.render.bake.use_selected_to_active = True
cena.render.bake.cage_extrusion = 0.012 * altura
cena.render.bake.max_ray_distance = 0.03 * altura
cena.render.bake.margin = 8
bpy.ops.object.select_all(action='DESELECT')
alta.select_set(True)
leve.select_set(True)
bpy.context.view_layer.objects.active = leve
print("BAKE começando (%dx%d)..." % (TAM, TAM))
bpy.ops.object.bake(type='NORMAL', normal_space='TANGENT')
img.pack()
print("BAKE ok")

# --- 4) liga o normal novo no lugar do antigo (Base Color continua) ---
for mat in leve.data.materials:
    if mat is None:
        continue
    nt = mat.node_tree
    bsdf = next((n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if bsdf is None:
        continue
    for l in list(bsdf.inputs["Normal"].links):
        nt.links.remove(l)
    nmap = nt.nodes.new("ShaderNodeNormalMap")
    nmap.space = 'TANGENT'
    nt.links.new(nt.nodes["BakeNormal"].outputs["Color"], nmap.inputs["Color"])
    nt.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
for m in leve.modifiers:
    if m.type == 'ARMATURE':
        m.show_render = True
        m.show_viewport = True

# remove a cópia de alta definição e exporta
bpy.data.objects.remove(alta)
bpy.ops.object.select_all(action='DESELECT')
for o in bpy.data.objects:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=SAIDA, export_format='GLB', use_selection=True,
                          export_animations=False, export_skins=True, export_yup=True,
                          export_materials='EXPORT', export_image_format='AUTO')
print("EXPORTADO", SAIDA)

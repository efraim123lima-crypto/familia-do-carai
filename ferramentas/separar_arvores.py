# Tira árvores de um pacote .glb e salva TODAS num .glb só: cada árvore vira
# um nó com o nome pedido, com a base no ponto (0,0,0). As texturas ficam
# uma vez só no arquivo (e são reduzidas para 1024). Uso:
#   blender --background --factory-startup --python separar_arvores.py -- <pacote.glb> <saida.glb> <grupo=nome> [grupo=nome ...]
#   grupo = nome do objeto-pai no pacote (ex.: Medium_oak_tree__001_LOD1)
import bpy, sys, os
from mathutils import Vector, Matrix
a = sys.argv[sys.argv.index("--") + 1:]
ENT, SAIDA = a[0], a[1]
PEDIDOS = [x.split("=", 1) for x in a[2:]]
TEX = 1024
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ENT)
for img in bpy.data.images:
    if img.size[0] > TEX:
        img.scale(TEX, TEX * img.size[1] // img.size[0])
bpy.context.view_layer.update()
usados = []
for grupo, nome in PEDIDOS:
    ms = [o for o in bpy.data.objects if o.type == 'MESH' and o.parent and o.parent.name == grupo]
    if not ms:
        print("NAO ACHEI", grupo)
        continue
    pts = [o.matrix_world @ Vector(c) for o in ms for c in o.bound_box]
    base = Vector(((min(p.x for p in pts) + max(p.x for p in pts)) / 2,
                   (min(p.y for p in pts) + max(p.y for p in pts)) / 2,
                   min(p.z for p in pts)))
    raiz = bpy.data.objects.new(nome, None)   # nó da árvore
    bpy.context.collection.objects.link(raiz)
    for o in ms:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = Matrix.Translation(-base) @ mw
        o.parent = raiz
        usados.append(o)
    usados.append(raiz)
    print("ARVORE", nome, sum(len(o.data.vertices) for o in ms), "verts, altura", round(max(p.z for p in pts) - base.z, 2))
bpy.ops.object.select_all(action='DESELECT')
for o in usados:
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=SAIDA, export_format='GLB', use_selection=True, export_yup=True,
                          export_materials='EXPORT', export_image_format='AUTO')
print("EXPORTADO", SAIDA)

# Junta as partes de um .glb (Sketchfab/Tripo), une as emendas, simplifica,
# tira o "metal" exagerado, diminui as texturas e põe os pés em z = 0.
# Uso: blender --background --factory-startup --python preparar_modelo_leve.py -- <entrada.glb> <saida.glb> <faces> [textura_max] [metal]
import bpy, sys, bmesh
from mathutils import Vector, Matrix
a = sys.argv[sys.argv.index("--") + 1:]
ENT, SAI, FACES = a[0], a[1], int(a[2])
TEX = int(a[3]) if len(a) > 3 else 1024
METAL = float(a[4]) if len(a) > 4 else 0.0
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ENT)
ms = [o for o in bpy.data.objects if o.type == 'MESH']
bpy.ops.object.select_all(action='DESELECT')
for o in ms:
    o.select_set(True)
bpy.context.view_layer.objects.active = ms[0]
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
if len(ms) > 1:
    bpy.ops.object.join()
o = bpy.context.active_object
for x in list(bpy.data.objects):
    if x is not o:
        bpy.data.objects.remove(x)
bm = bmesh.new()
bm.from_mesh(o.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
bm.to_mesh(o.data)
bm.free()
mod = o.modifiers.new("dec", 'DECIMATE')
mod.ratio = min(1.0, FACES / max(len(o.data.polygons), 1))
bpy.context.view_layer.objects.active = o
bpy.ops.object.modifier_apply(modifier="dec")
ps = [v.co for v in o.data.vertices]
mn = Vector([min(p[i] for p in ps) for i in range(3)])
mx = Vector([max(p[i] for p in ps) for i in range(3)])
o.data.transform(Matrix.Translation(Vector((-(mn.x + mx.x) / 2, -(mn.y + mx.y) / 2, -mn.z))))
for m in o.data.materials:
    nt = m.node_tree
    for nd in nt.nodes:
        if nd.type == 'BSDF_PRINCIPLED':
            for l in list(nd.inputs["Metallic"].links):
                nt.links.remove(l)
            nd.inputs["Metallic"].default_value = METAL
        if nd.type == 'TEX_IMAGE' and nd.image and nd.image.size[0] > TEX:
            nd.image.scale(TEX, TEX)
    for nd in list(nt.nodes):
        if nd.type == 'TEX_IMAGE' and not nd.outputs[0].links:
            nt.nodes.remove(nd)
o.name = "Corpo"
print("FINAL verts", len(o.data.vertices), "faces", len(o.data.polygons), "altura", round(mx.z - mn.z, 3))
bpy.ops.export_scene.gltf(filepath=SAI, export_format='GLB', use_selection=False, export_yup=True,
                          export_materials='EXPORT', export_image_format='AUTO')
print("EXPORTADO")

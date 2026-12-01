# Separa a figura do meio da folha de referência, simplifica e exporta.
import bpy, sys, bmesh, math
from mathutils import Vector
a=sys.argv[sys.argv.index("--")+1:]; ENT, SAI, ALVO = a[0], a[1], int(a[2])
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ENT)
o=[x for x in bpy.data.objects if x.type=='MESH'][0]
bpy.context.view_layer.objects.active=o; o.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bm=bmesh.new(); bm.from_mesh(o.data)
# perfil de x para achar os vãos entre as 3 figuras
import numpy as np
xs=np.array([v.co.x for v in bm.verts])
h,ed=np.histogram(xs,bins=200,range=(-0.5,0.5))
vazios=[(ed[i]+ed[i+1])/2 for i in range(200) if h[i]==0]
esq=max([x for x in vazios if x<0], default=-0.17); dir_=min([x for x in vazios if x>0], default=0.17)
print("VAOS", round(esq,3), round(dir_,3))
tira=[v for v in bm.verts if v.co.x<esq or v.co.x>dir_]
bmesh.ops.delete(bm, geom=tira, context='VERTS')
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
bm.to_mesh(o.data); bm.free()
print("VERTS meio", len(o.data.vertices))
mod=o.modifiers.new("dec",'DECIMATE'); mod.ratio=ALVO/max(len(o.data.polygons),1)
bpy.ops.object.modifier_apply(modifier="dec")
# pés no chão e centrado
ps=[v.co for v in o.data.vertices]
mn=Vector([min(p[i] for p in ps) for i in range(3)]); mx=Vector([max(p[i] for p in ps) for i in range(3)])
o.data.transform(__import__("mathutils").Matrix.Translation(Vector((-(mn.x+mx.x)/2, -(mn.y+mx.y)/2, -mn.z))))
print("FINAL verts", len(o.data.vertices), "faces", len(o.data.polygons), "altura", round(mx.z-mn.z,3))
for x in list(bpy.data.objects):
    if x is not o: bpy.data.objects.remove(x)
o.name="Espirito"
# material: sem metal (Tripo vem metálico) e textura menor
for m in o.data.materials:
    nt=m.node_tree
    for nd in nt.nodes:
        if nd.type=='BSDF_PRINCIPLED':
            for nome,val in (("Metallic",0.0),("Roughness",0.75)):
                for l in list(nd.inputs[nome].links): nt.links.remove(l)
                nd.inputs[nome].default_value=val
        if nd.type=='TEX_IMAGE' and nd.image and nd.image.size[0]>1024:
            print("TEX", nd.image.name, nd.image.size[:])
            nd.image.scale(1024,1024)
    for nd in list(nt.nodes):
        if nd.type=='TEX_IMAGE' and not nd.outputs[0].links: nt.nodes.remove(nd)
bpy.ops.export_scene.gltf(filepath=SAI, export_format='GLB', use_selection=True, export_yup=True, export_materials='EXPORT', export_image_format='AUTO')
print("EXPORTADO")

# Diminui as texturas de um .glb que já tem esqueleto/animação, sem mexer
# no resto. Uso: blender --background --factory-startup --python diminuir_texturas.py -- <entrada.glb> <saida.glb> [tamanho] [tirar]
# [tirar]: tira as malhas cujo nome contém esse texto (ex.: "Floor", um chão que veio junto).
import bpy, sys
a = sys.argv[sys.argv.index("--") + 1:]
ENT, SAI = a[0], a[1]
TAM = int(a[2]) if len(a) > 2 else 1024
TIRAR = a[3] if len(a) > 3 else ""
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ENT)
for o in list(bpy.data.objects):
    if o.name == "Icosphere":          # forma de osso que o importador cria
        bpy.data.objects.remove(o)
for o in list(bpy.data.objects):
    if TIRAR and o.type == 'MESH' and TIRAR.lower() in o.name.lower():
        print("TIRADO", o.name)
        bpy.data.objects.remove(o)
for m in list(bpy.data.materials):   # materiais e imagens que ficaram sem uso
    if m.users == 0:
        bpy.data.materials.remove(m)
for img in list(bpy.data.images):
    if img.users == 0:
        bpy.data.images.remove(img)
for img in bpy.data.images:
    if img.size[0] > TAM or img.size[1] > TAM:
        print("TEX", img.name, img.size[:], "->", TAM)
        img.scale(TAM, TAM)
bpy.ops.export_scene.gltf(filepath=SAI, export_format='GLB', export_animations=True, export_skins=True,
                          export_yup=True, export_materials='EXPORT', export_image_format='AUTO')
print("EXPORTADO", SAI)

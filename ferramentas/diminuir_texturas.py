# Diminui as texturas de um .glb que já tem esqueleto/animação, sem mexer
# no resto. Uso: blender --background --factory-startup --python diminuir_texturas.py -- <entrada.glb> <saida.glb> [tamanho]
import bpy, sys
a = sys.argv[sys.argv.index("--") + 1:]
ENT, SAI = a[0], a[1]
TAM = int(a[2]) if len(a) > 2 else 1024
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ENT)
for o in list(bpy.data.objects):
    if o.name == "Icosphere":          # forma de osso que o importador cria
        bpy.data.objects.remove(o)
for img in bpy.data.images:
    if img.size[0] > TAM or img.size[1] > TAM:
        print("TEX", img.name, img.size[:], "->", TAM)
        img.scale(TAM, TAM)
bpy.ops.export_scene.gltf(filepath=SAI, export_format='GLB', export_animations=True, export_skins=True,
                          export_yup=True, export_materials='EXPORT', export_image_format='AUTO')
print("EXPORTADO", SAI)

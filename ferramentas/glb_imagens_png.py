# Regrava as imagens de dentro de um .glb como PNG (alguns JPEG exportados
# pelo Blender o Godot não consegue ler). Uso: python glb_imagens_png.py entrada.glb saida.glb
import sys, io
from pygltflib import GLTF2, BufferView
from PIL import Image

g = GLTF2().load(sys.argv[1])
blob = g.binary_blob()
partes = []
novo = bytearray()
def alinhar():
    while len(novo) % 4:
        novo.append(0)
mapa = {}
for i, im in enumerate(g.images):
    bv = g.bufferViews[im.bufferView]
    dados = blob[bv.byteOffset:bv.byteOffset + bv.byteLength]
    saida = io.BytesIO()
    img = Image.open(io.BytesIO(dados))
    # mantém a transparência (folhas recortadas precisam do canal alfa)
    img = img.convert("RGBA") if ("A" in img.getbands() or img.mode == "P") else img.convert("RGB")
    img.save(saida, "PNG", optimize=True)
    mapa[im.bufferView] = saida.getvalue()
    im.mimeType = "image/png"
# reconstrói o buffer: cada bufferView na ordem, trocando os de imagem
for k, bv in enumerate(g.bufferViews):
    dados = mapa.get(k, blob[bv.byteOffset:bv.byteOffset + bv.byteLength])
    alinhar()
    bv.byteOffset = len(novo)
    bv.byteLength = len(dados)
    novo.extend(dados)
alinhar()
g.buffers[0].byteLength = len(novo)
g.set_binary_blob(bytes(novo))
g.save_binary(sys.argv[2])
print("OK", len(g.images), "imagens em PNG")

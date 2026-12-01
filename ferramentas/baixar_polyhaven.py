# Baixa modelos 3D e texturas PBR do Poly Haven (polyhaven.com) — tudo CC0,
# sem login, pela API pública (api.polyhaven.com) — na resolução 1K.
#
#   python ferramentas/baixar_polyhaven.py
#
# Salva em:
#   assets/biomas/modelos/<id>/<id>_1k.gltf  (+ .bin e texturas que ele usa)
#   assets/biomas/texturas/<id>_diff.jpg / <id>_nor_gl.jpg   (cor + normal map)
# Já baixado? Pula (pode rodar de novo à vontade). Para trocar/adicionar
# assets, mude as listas MODELOS e TEXTURAS abaixo.
import json, os, sys, urllib.request

RAIZ = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "biomas")
RES = "1k"
UA = {"User-Agent": "GodotAssetFetcher/1.0"}

# id do Poly Haven -> para que serve no jogo (todos leves: poucos polígonos)
MODELOS = {
    # Floresta Densa / Planície
    # (árvores frondosas: os carvalhos de assets/modelos/natureza — as do
    #  Poly Haven, como jacaranda_tree, passam de 200 MB)
    "tree_stump_01": "toco com musgo",
    "tree_stump_02": "toco seco",
    "shrub_03": "arbusto (decoração)",
    "shrub_sorrel_01": "plantinha (decoração)",
    "fern_02": "samambaia (decoração)",
    "flower_empodium": "flor amarela (decoração)",
    # Deserto Árido
    "quiver_tree_02": "árvore do deserto (aloe gigante)",
    "dead_quiver_trunk": "tronco seco do deserto",
    "wild_rooibos_bush": "arbusto seco",
    # Rochas e penhascos
    "rock_07": "rocha",
    "rock_09": "rocha",
    "rock_face_01": "penhasco",
    "rock_face_02": "penhasco",
    "namaqualand_boulder_04": "pedregulho do deserto",
    # Ilhas Sombrias
    "moon_rock_01": "rocha escura das ilhas",
    "moon_rock_02": "rocha escura das ilhas",
}
# id -> nome usado no jogo
TEXTURAS = {
    "leafy_grass": "grama",
    "coast_sand_01": "areia",
    "rocky_terrain_02": "rocha",
    "snow_02": "neve",
    "wood_planks_dirt": "tabuas",
}


def baixar(url: str, destino: str) -> None:
    if os.path.exists(destino) and os.path.getsize(destino) > 0:
        return
    os.makedirs(os.path.dirname(destino), exist_ok=True)
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r:
        dados = r.read()
    with open(destino + ".parcial", "wb") as f:
        f.write(dados)
    os.replace(destino + ".parcial", destino)
    print("  baixado", os.path.relpath(destino, RAIZ), len(dados) // 1024, "KB")


def arquivos(asset_id: str) -> dict:
    with urllib.request.urlopen(urllib.request.Request("https://api.polyhaven.com/files/" + asset_id, headers=UA), timeout=60) as r:
        return json.load(r)


def baixar_modelo(asset_id: str) -> None:
    info = arquivos(asset_id)["gltf"][RES]["gltf"]
    pasta = os.path.join(RAIZ, "modelos", asset_id)
    baixar(info["url"], os.path.join(pasta, os.path.basename(info["url"])))
    for caminho, extra in info.get("include", {}).items():   # .bin e texturas
        baixar(extra["url"], os.path.join(pasta, caminho))


def baixar_textura(asset_id: str, nome: str) -> None:
    info = arquivos(asset_id)
    for mapa, sufixo in (("Diffuse", "cor"), ("nor_gl", "normal")):
        opcoes = info[mapa][RES]
        fmt = "jpg" if "jpg" in opcoes else "png"
        baixar(opcoes[fmt]["url"], os.path.join(RAIZ, "texturas", "%s_%s.%s" % (nome, sufixo, fmt)))


if __name__ == "__main__":
    erros = 0
    for asset_id, uso in MODELOS.items():
        print("modelo", asset_id, "-", uso)
        try:
            baixar_modelo(asset_id)
        except Exception as e:  # um asset com problema não para os outros
            erros += 1
            print("  ERRO", e)
    for asset_id, nome in TEXTURAS.items():
        print("textura", asset_id, "->", nome)
        try:
            baixar_textura(asset_id, nome)
        except Exception as e:
            erros += 1
            print("  ERRO", e)
    print("pronto," if erros == 0 else "terminou com %d erro(s)," % erros, "arquivos em", os.path.normpath(RAIZ))
    sys.exit(1 if erros else 0)

# Prepara as imagens geradas no ComfyUI para o jogo.
#
#   textura: python textura_seamless.py textura <entrada.png> <saida.png> [lado=1024]
#     - deixa SEM EMENDAS (a borda esquerda casa com a direita e a de cima
#       com a de baixo): mistura a imagem com uma cópia deslocada pela metade,
#       escondendo a "cruz" de emendas com uma máscara suave
#     - amplia para 1024x1024 (Lanczos) com um leve realce de nitidez
#     - gera o NORMAL MAP ao lado (<saida>_normal.png), a partir do brilho
#       (relevo aproximado), também sem emendas
#
#   icone:   python textura_seamless.py icone <entrada.png> <saida.png> [lado=256] [passo=9] [dist_fundo]
#     - deixa o fundo escuro TRANSPARENTE (com borda suave) e reduz para 256x256
import sys
import numpy as np
from PIL import Image, ImageFilter


def seamless(img: Image.Image) -> Image.Image:
    a = np.asarray(img.convert("RGB"), float)
    h, w, _ = a.shape
    b = np.roll(np.roll(a, h // 2, axis=0), w // 2, axis=1)   # emendas no meio
    # peso da imagem original: 1 no centro, 0 nas bordas (onde ela tem emenda ao repetir)
    y = np.abs(np.linspace(-1, 1, h))[:, None]
    x = np.abs(np.linspace(-1, 1, w))[None, :]
    borda = np.maximum(y, x)
    m = np.clip((1.0 - borda) / 0.45, 0.0, 1.0)
    m = m * m * (3 - 2 * m)
    c = a * m[..., None] + b * (1 - m[..., None])
    return Image.fromarray(np.clip(c, 0, 255).astype(np.uint8))


def normal_map(img: Image.Image, forca: float = 2.5) -> Image.Image:
    g = np.asarray(img.convert("L").filter(ImageFilter.GaussianBlur(1.2)), float) / 255.0
    dx = (np.roll(g, -1, axis=1) - np.roll(g, 1, axis=1)) * forca
    dy = (np.roll(g, -1, axis=0) - np.roll(g, 1, axis=0)) * forca
    n = np.dstack([-dx, dy, np.ones_like(g)])            # formato OpenGL (Godot)
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8))


def textura(ent: str, sai: str, lado: int) -> None:
    img = seamless(Image.open(ent))
    img = img.resize((lado, lado), Image.LANCZOS).filter(ImageFilter.UnsharpMask(radius=1.5, percent=60, threshold=2))
    img.save(sai)
    normal_map(img).save(sai.replace(".png", "_normal.png"))
    print("textura", sai, img.size)


def icone(ent: str, sai: str, lado: int, passo: float = 9.0, dist_fundo: float = 1e9) -> None:
    img = Image.open(ent).convert("RGB")
    a = np.asarray(img, float)
    h, w, _ = a.shape
    # "Balde de tinta" a partir das bordas: o fundo é tudo que se liga à borda
    # passando só por cores parecidas com a vizinha (aceita fundo em degradê).
    from collections import deque
    borda = np.concatenate([a[0], a[-1], a[:, 0], a[:, -1]])
    cor_fundo = np.median(borda, axis=0)
    perto_do_fundo = np.linalg.norm(a - cor_fundo, axis=2) < dist_fundo
    fundo = np.zeros((h, w), bool)
    fila = deque()
    for x in range(w):
        for y in (0, h - 1):
            fundo[y, x] = True
            fila.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            fundo[y, x] = True
            fila.append((y, x))
    while fila:
        y, x = fila.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and not fundo[ny, nx]:
                if np.abs(a[ny, nx] - a[y, x]).max() < passo and perto_do_fundo[ny, nx]:
                    fundo[ny, nx] = True
                    fila.append((ny, nx))
    alfa_img = Image.fromarray(((~fundo) * 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(1.2))
    rgba = img.convert("RGBA")
    rgba.putalpha(alfa_img)
    caixa = rgba.getbbox()                     # corta o vazio e centraliza
    if caixa:
        rgba = rgba.crop(caixa)
    lado_q = max(rgba.size)
    quad = Image.new("RGBA", (lado_q, lado_q), (0, 0, 0, 0))
    quad.paste(rgba, ((lado_q - rgba.size[0]) // 2, (lado_q - rgba.size[1]) // 2))
    margem = int(lado_q * 0.08)
    final = Image.new("RGBA", (lado_q + 2 * margem, lado_q + 2 * margem), (0, 0, 0, 0))
    final.paste(quad, (margem, margem))
    final.resize((lado, lado), Image.LANCZOS).save(sai)
    print("icone", sai)


if __name__ == "__main__":
    modo, ent, sai = sys.argv[1], sys.argv[2], sys.argv[3]
    lado = int(sys.argv[4]) if len(sys.argv) > 4 else (1024 if modo == "textura" else 256)
    if modo == "textura":
        textura(ent, sai, lado)
    else:   # icone: [passo entre vizinhos] [distância máxima da cor do fundo]
        passo = float(sys.argv[5]) if len(sys.argv) > 5 else 9.0
        dist = float(sys.argv[6]) if len(sys.argv) > 6 else 1e9
        icone(ent, sai, lado, passo, dist)

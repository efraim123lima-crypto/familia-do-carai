# Gera o mapa de relevo (heightmap) do mundo: 512x512, escala de cinza.
# Cobre 240 x 240 m (de -120 a +120 em X e Z). Preto = altura 0.
#   - vale central PLANO (onde ficam Clareira, Bosque e Terras Sombrias)
#   - colinas suaves em volta do vale
#   - montanhas nas bordas
# Uso: python gerar_relevo.py <saida.png>
import sys
import numpy as np
from PIL import Image

N = 512
TAM = 240.0
CENTRO = np.array([0.0, -22.0])   # meio do vale (x, z)
VALE = 84.0                        # raio plano (m)
rng = np.random.default_rng(2026)

eixo = (np.arange(N) + 0.5) / N * TAM - TAM / 2.0
X, Z = np.meshgrid(eixo, eixo)      # linha = z, coluna = x


def ruido(oitavas, base):
    total = np.zeros((N, N))
    amp, soma = 1.0, 0.0
    for o in range(oitavas):
        f = base * (2 ** o)
        grade = rng.random((f + 2, f + 2))
        img = Image.fromarray((grade * 255).astype(np.uint8)).resize((N, N), Image.BICUBIC)
        total += amp * (np.asarray(img, float) / 255.0)
        soma += amp
        amp *= 0.5
    return total / soma


d = np.hypot(X - CENTRO[0], Z - CENTRO[1])
# borda do vale levemente irregular
d = d + (ruido(3, 3) - 0.5) * 14.0
colina = np.clip((d - VALE) / 14.0, 0.0, 1.0)
colina = colina * colina * (3 - 2 * colina)                 # sobe suave
montanha = np.clip((d - VALE - 12.0) / 26.0, 0.0, 1.0) ** 1.6
detalhe = ruido(5, 4)
altura = colina * (0.12 + 0.08 * detalhe) + montanha * (0.55 + 0.45 * detalhe)
altura = np.clip(altura / altura.max(), 0.0, 1.0)
altura[d < VALE - 2.0] = 0.0                                # vale bem plano
Image.fromarray((altura * 255).round().astype(np.uint8), "L").save(sys.argv[1])
print("relevo salvo", sys.argv[1], "max", altura.max())

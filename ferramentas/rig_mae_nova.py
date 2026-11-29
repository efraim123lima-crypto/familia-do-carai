# Cria um esqueleto Mixamo (mixamorig:Hips, Spine, ... LeftUpLeg ...) para o
# modelo da mãe que veio SEM esqueleto, e pinta os pesos da pele.
#
# Uso: blender --background --factory-startup --python rig_mae_nova.py -- <entrada.glb> <saida.glb>
#
# - Gira o modelo para o padrão Mixamo (frente = -Y, esquerda = +X) e põe a
#   sola dos pés em z = 0 (pivô nos pés), centrado no quadril.
# - Junta as partes da malha num objeto só.
# - Juntas posicionadas a partir de vistas com grade e dos pés detectados na malha.
# - Pesos por proximidade aos ossos com regras: cada perna/braço só pega o
#   próprio lado e só perto do osso; o que estiver longe (caudas, cabelo)
#   fica com quadril/coluna/cabeça. Depois rode ossos_secundarios.py.
import bpy, math, sys
import numpy as np
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--") + 1:]
ENTRADA, SAIDA = args[0], args[1]

# Juntas no espaço já girado (esquerda +X, frente -Y, cima +Z), ANTES de subir
# os pés para z = 0 (o chão original fica em z = -0.491).
J = {
    "Hips":          (-0.005, -0.050,  0.010),
    "Spine":         (-0.008, -0.045,  0.065),
    "Spine1":        (-0.010, -0.040,  0.120),
    "Spine2":        (-0.012, -0.040,  0.170),
    "Neck":          (-0.015, -0.055,  0.235),
    "Head":          (-0.015, -0.060,  0.270),
    "HeadTop_End":   (-0.015, -0.060,  0.430),
    "LeftShoulder":  ( 0.010, -0.050,  0.215),
    "LeftArm":       ( 0.075, -0.050,  0.205),
    "LeftForeArm":   ( 0.100, -0.040,  0.090),
    "LeftHand":      ( 0.100, -0.060, -0.010),
    "LeftHand_End":  ( 0.100, -0.070, -0.060),
    "RightShoulder": (-0.035, -0.050,  0.215),
    "RightArm":      (-0.110, -0.050,  0.205),
    "RightForeArm":  (-0.125, -0.040,  0.090),
    "RightHand":     (-0.137, -0.060, -0.010),
    "RightHand_End": (-0.137, -0.070, -0.060),
    "LeftUpLeg":     ( 0.045, -0.050, -0.005),
    "LeftFoot":      ( 0.032,  0.040, -0.390),
    "LeftToeBase":   ( 0.051, -0.013, -0.472),
    "LeftToe_End":   ( 0.054, -0.035, -0.478),
    "RightUpLeg":    (-0.060, -0.050, -0.005),
    "RightFoot":     (-0.117, -0.046, -0.390),
    "RightToeBase":  (-0.107, -0.105, -0.472),
    "RightToe_End":  (-0.098, -0.125, -0.478),
}
# joelhos: na linha quadril -> tornozelo, um pouco para a frente
for lado in ("Left", "Right"):
    q, t = Vector(J[lado + "UpLeg"]), Vector(J[lado + "Foot"])
    k = (q.z - (-0.200)) / (q.z - t.z)
    joelho = q.lerp(t, k) + Vector((0, -0.015, 0))
    J[lado + "Leg"] = tuple(joelho)

# (nome, cabeça, cauda, pai, deforma)
OSSOS = [
    ("Hips", "Hips", "Spine", None, True),
    ("Spine", "Spine", "Spine1", "Hips", True),
    ("Spine1", "Spine1", "Spine2", "Spine", True),
    ("Spine2", "Spine2", "Neck", "Spine1", True),
    ("Neck", "Neck", "Head", "Spine2", True),
    ("Head", "Head", "HeadTop_End", "Neck", True),
]
for lado in ("Left", "Right"):
    OSSOS += [
        (lado + "Shoulder", lado + "Shoulder", lado + "Arm", "Spine2", True),
        (lado + "Arm", lado + "Arm", lado + "ForeArm", lado + "Shoulder", True),
        (lado + "ForeArm", lado + "ForeArm", lado + "Hand", lado + "Arm", True),
        (lado + "Hand", lado + "Hand", lado + "Hand_End", lado + "ForeArm", True),
        (lado + "UpLeg", lado + "UpLeg", lado + "Leg", "Hips", True),
        (lado + "Leg", lado + "Leg", lado + "Foot", lado + "UpLeg", True),
        (lado + "Foot", lado + "Foot", lado + "ToeBase", lado + "Leg", True),
        (lado + "ToeBase", lado + "ToeBase", lado + "Toe_End", lado + "Foot", True),
    ]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=ENTRADA)
malhas = [o for o in bpy.data.objects if o.type == 'MESH']

# --- gira, junta e põe os pés no chão ---
rot = Matrix.Rotation(math.radians(-90), 4, 'Z')
for o in malhas:
    mw = rot @ o.matrix_world
    o.parent = None
    o.matrix_world = mw
bpy.ops.object.select_all(action='DESELECT')
for o in malhas:
    o.select_set(True)
bpy.context.view_layer.objects.active = malhas[0]
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.join()
corpo = bpy.context.active_object
corpo.name = "Corpo"
for o in list(bpy.data.objects):
    if o.type == 'EMPTY':
        bpy.data.objects.remove(o)
# As partes vieram cortadas em pedaços (limite de 65 mil vértices): une os
# vértices repetidos nas emendas para a pele ficar contínua (UV fica nos cantos).
import bmesh
bm = bmesh.new()
bm.from_mesh(corpo.data)
antes = len(bm.verts)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
bm.to_mesh(corpo.data)
bm.free()
print("EMENDAS unidas:", antes, "->", len(corpo.data.vertices))
z0 = min(v.co.z for v in corpo.data.vertices)
deslocar = Vector((-J["Hips"][0], -J["Hips"][1], -z0))
corpo.data.transform(Matrix.Translation(deslocar))
J = {k: tuple(Vector(v) + deslocar) for k, v in J.items()}

# --- esqueleto ---
arm_data = bpy.data.armatures.new("Armature")
arm = bpy.data.objects.new("Armature", arm_data)
bpy.context.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode='EDIT')
eb = arm_data.edit_bones
for nome, cab, cau, pai, deforma in OSSOS:
    b = eb.new("mixamorig:" + nome)
    b.head = J[cab]
    b.tail = J[cau]
    b.roll = 0.0
    b.use_deform = deforma
for nome, cab, cau, pai, deforma in OSSOS:
    if pai:
        eb["mixamorig:" + nome].parent = eb["mixamorig:" + pai]
        eb["mixamorig:" + nome].use_connect = False
bpy.ops.object.mode_set(mode='OBJECT')

# --- pesos por proximidade ---
me = corpo.data
P = np.array([v.co[:] for v in me.vertices])            # (n, 3)
nomes = [o[0] for o in OSSOS]
segs = {n: (np.array(J[c]), np.array(J[t])) for n, c, t, _, _ in OSSOS}

def dist_seg(a, b):
    ab = b - a
    t = np.clip(((P - a) @ ab) / max(ab @ ab, 1e-9), 0.0, 1.0)
    return np.linalg.norm(P - (a + t[:, None] * ab), axis=1)

D = np.stack([dist_seg(*segs[n]) for n in nomes], axis=1)   # (n, ossos)
TRONCO = [nomes.index(n) for n in ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head")]
d_tronco = D[:, TRONCO].min(axis=1)


def suave(a, b, x):
    """0 em a, 1 em b, curva suave (aceita a > b)."""
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


# raio (dentro = 1, fora = 0) de cada parte dos membros
raio = {"Arm": (0.035, 0.06), "ForeArm": (0.03, 0.055), "Hand": (0.035, 0.06), "Shoulder": (0.05, 0.09),
        "UpLeg": (0.08, 0.13), "Leg": (0.05, 0.08), "Foot": (0.05, 0.08), "ToeBase": (0.04, 0.07)}
fator = np.ones_like(D)
for j, n in enumerate(nomes):
    lado = "Left" if n.startswith("Left") else ("Right" if n.startswith("Right") else "")
    if not lado:
        continue
    parte = n[len(lado):]
    # lado certo do corpo (esquerda = +X), com faixa de transição no meio
    fator[:, j] *= suave(-0.02, 0.02, P[:, 0]) if lado == "Left" else suave(0.02, -0.02, P[:, 0])
    # só perto do osso (caudas e cabelo longe dos membros ficam no quadril/coluna)
    r_dentro, r_fora = raio.get(parte, (0.04, 0.07))
    fator[:, j] *= suave(r_fora, r_dentro, D[:, j])
    if parte in ("Arm", "ForeArm", "Hand"):
        # braço colado no corpo: só pega o que está mais perto dele do que do tronco
        fator[:, j] *= suave(1.0, 0.7, D[:, j] / np.maximum(d_tronco, 1e-4))
W = fator / np.power(D + 0.012, 3)
ordem = np.argsort(-W, axis=1)[:, :4]
linhas = np.arange(len(P))[:, None]
Wtop = W[linhas, ordem]
Wtop = Wtop / np.maximum(Wtop.sum(axis=1, keepdims=True), 1e-12)
grupos = [corpo.vertex_groups.new(name="mixamorig:" + n) for n in nomes]
for i in range(len(P)):
    for k in range(4):
        w = float(Wtop[i, k])
        if w > 0.005:
            grupos[ordem[i, k]].add([i], w, 'REPLACE')

# suaviza pela malha, limita a 4 ossos por vértice e normaliza
bpy.ops.object.select_all(action='DESELECT')
corpo.select_set(True)
bpy.context.view_layer.objects.active = corpo
bpy.ops.object.mode_set(mode='WEIGHT_PAINT')
bpy.ops.object.vertex_group_smooth(group_select_mode='ALL', factor=0.5, repeat=40)
bpy.ops.object.vertex_group_limit_total(group_select_mode='ALL', limit=4)
bpy.ops.object.vertex_group_normalize_all(group_select_mode='ALL', lock_active=False)
bpy.ops.object.mode_set(mode='OBJECT')

mod = corpo.modifiers.new("Armature", 'ARMATURE')
mod.object = arm
corpo.parent = arm
print("RIG ok: verts", len(P), "ossos", len(OSSOS))
for n in ("LeftUpLeg", "RightUpLeg", "LeftArm", "Hips", "Head", "Spine2"):
    j = nomes.index(n)
    print("   peso", n, "principal em", int((ordem[:, 0] == j).sum()), "vértices")

bpy.ops.object.select_all(action='DESELECT')
arm.select_set(True)
corpo.select_set(True)
bpy.ops.export_scene.gltf(filepath=SAIDA, export_format='GLB', use_selection=True,
                          export_animations=False, export_skins=True, export_yup=True,
                          export_materials='EXPORT', export_image_format='AUTO')
print("EXPORTADO", SAIDA)

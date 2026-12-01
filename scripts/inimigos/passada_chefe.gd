# =====================================================================
# PassadaChefe.gd  —  Movimento por cima da animação "parado" do Cervo Sombrio
# ---------------------------------------------------------------------
# O modelo do chefe (cervo_sombrio.glb) veio com esqueleto próprio e uma
# animação de respiração ("Take 001"), mas sem caminhada nem ataque.
# Este SkeletonModifier3D roda DEPOIS do AnimationPlayer e SOMA:
#   - passada: pernas e braços balançando (opostos), corpo subindo/descendo
#   - golpear(): patada com as duas garras para a frente
#   - rugir: enquanto a Onda Sombria carrega, ergue o corpo e abre os braços
# O chefe_sombra.gd atualiza "velocidade" e "rugindo" todo quadro.
# =====================================================================
class_name PassadaChefe
extends SkeletonModifier3D

## Velocidade no chão (m/s), medida pelo chefe.
var velocidade := 0.0
## true enquanto a Onda Sombria está carregando.
var rugindo := false
## Metros por passada (no mundo).
var passada := 1.6

const OSSOS := {
	"quadril": "C_Hip_J_00", "coluna": "C_spine_01_J_018", "peito": "C_spine_04_J_021",
	"cabeca": "C_Head_J_023", "mandibula": "C_jaw__J_026",
	"coxa_e": "L_upper_leg_J_072", "coxa_d": "R_upper_leg_J_078",
	"joelho_e": "L_knee_J_073", "joelho_d": "R_knee_J_079",
	"ombro_e": "L_shoulder_J_034", "ombro_d": "R_shoulder_J_053",
	"cotovelo_e": "L_elbow_J_035", "cotovelo_d": "R_elbow_J_054",
}

var _b := {}
var _fase := 0.0
var _andar := 0.0          # 0..1 suavizado
var _golpe := -1.0         # -1 = sem golpe; 0..1 andamento do golpe
var _rugir := 0.0          # 0..1 suavizado


func golpear() -> void:
	_golpe = 0.0


func _ready() -> void:
	var esq := get_skeleton()
	for k in OSSOS:
		_b[k] = esq.find_bone(OSSOS[k]) if esq else -1


func _process_modification_with_delta(delta: float) -> void:
	var esq := get_skeleton()
	if esq == null or _b.get("quadril", -1) < 0 or delta <= 0.0:
		return
	# eixos do corpo no espaço do esqueleto
	var inv := esq.global_transform.basis.inverse()
	var cima := (inv * Vector3.UP).normalized()
	var peito := esq.get_bone_global_pose(_b["peito"]).origin
	var quadril := esq.get_bone_global_pose(_b["quadril"]).origin
	var frente := (peito - quadril)
	frente = (frente - cima * frente.dot(cima)).normalized()
	var lado := frente.cross(cima).normalized()      # direita do bicho
	var escala := esq.global_transform.basis.get_scale().x

	_andar = lerpf(_andar, clampf(velocidade / 2.0, 0.0, 1.0), 1.0 - exp(-8.0 * delta))
	_rugir = lerpf(_rugir, 1.0 if rugindo else 0.0, 1.0 - exp(-6.0 * delta))
	_fase = fposmod(_fase + delta * velocidade / maxf(passada, 0.1) * TAU, TAU)
	if _golpe >= 0.0:
		_golpe += delta / 0.75
		if _golpe >= 1.0:
			_golpe = -1.0

	var amp := deg_to_rad(28.0) * _andar
	var s := sin(_fase)
	# ---- pernas: coxas para frente/trás, joelho dobra na volta ----
	_girar(esq, _b["coxa_e"], lado, s * amp)
	_girar(esq, _b["coxa_d"], lado, -s * amp)
	_girar(esq, _b["joelho_e"], lado, -maxf(0.0, -cos(_fase)) * amp * 1.2)
	_girar(esq, _b["joelho_d"], lado, -maxf(0.0, cos(_fase)) * amp * 1.2)

	# ---- golpe: as garras sobem e descem para a frente ----
	var g := 0.0          # + = braço para cima/trás, - = golpe para a frente/baixo
	var tronco := 0.0
	if _golpe >= 0.0:
		var u := _golpe
		if u < 0.4:
			g = smoothstep(0.0, 0.4, u)                        # prepara (levanta)
		elif u < 0.6:
			g = lerpf(1.0, -0.9, smoothstep(0.4, 0.6, u))      # patada rápida
		else:
			g = lerpf(-0.9, 0.0, smoothstep(0.6, 1.0, u))      # volta
		tronco = g
	# ---- braços: balançam opostos às pernas + golpe + rugido ----
	var braco := -s * amp * 0.8
	_girar(esq, _b["ombro_e"], lado, -braco - g * deg_to_rad(70.0))
	_girar(esq, _b["ombro_d"], lado, braco - g * deg_to_rad(70.0))
	if _rugir > 0.01:
		_girar(esq, _b["ombro_e"], frente, -deg_to_rad(45.0) * _rugir)
		_girar(esq, _b["ombro_d"], frente, deg_to_rad(45.0) * _rugir)
	_girar(esq, _b["cotovelo_e"], lado, -absf(g) * deg_to_rad(25.0))
	_girar(esq, _b["cotovelo_d"], lado, -absf(g) * deg_to_rad(25.0))

	# ---- tronco: ergue no rugido, inclina no golpe ----
	_girar(esq, _b["coluna"], lado, deg_to_rad(35.0) * _rugir - tronco * deg_to_rad(12.0))
	_girar(esq, _b["cabeca"], lado, deg_to_rad(20.0) * _rugir)
	# ---- boca: abre no golpe e no rugido ----
	var boca := maxf(_rugir, absf(g)) * deg_to_rad(25.0)
	_girar(esq, _b["mandibula"], lado, boca)

	# ---- quadril sobe e desce na passada ----
	var b_q: int = _b["quadril"]
	var pai := esq.get_bone_parent(b_q)
	var base_pai := esq.get_bone_global_pose(pai).basis if pai >= 0 else Basis()
	var sobe := cima * absf(sin(_fase)) * 0.06 * _andar / maxf(escala, 0.0001)
	esq.set_bone_pose_position(b_q, esq.get_bone_pose_position(b_q) + base_pai.inverse() * sobe)


## Gira o osso em volta de um eixo do espaço do esqueleto, por cima da pose atual.
func _girar(esq: Skeleton3D, osso: int, eixo: Vector3, angulo: float) -> void:
	if osso < 0 or absf(angulo) < 0.0001:
		return
	var glob := esq.get_bone_global_pose(osso).basis
	var nova := Basis(eixo, angulo) * glob
	var pai := esq.get_bone_parent(osso)
	var base_pai := esq.get_bone_global_pose(pai).basis if pai >= 0 else Basis()
	esq.set_bone_pose_rotation(osso, (base_pai.inverse() * nova).get_rotation_quaternion())

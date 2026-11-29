# =====================================================================
# AnimacaoProcedural.gd  —  Tira os modelos Mixamo da Pose-T, sem arquivos de animação
# ---------------------------------------------------------------------
# É um SkeletonModifier3D: fica DENTRO do Skeleton3D do modelo e, a cada
# quadro, monta a pose dos ossos padrão do Mixamo:
#
#   - Parado: braços abaixados ao lado do corpo, cotovelos levemente
#     dobrados e respiração suave no tronco e na cabeça.
#   - Andando / correndo: coxas e joelhos dobram SÓ para a frente e para
#     trás (eixo X local de cada osso), braços balançam ao contrário das
#     pernas, o quadril desce quando as pernas abrem (o pé de apoio continua
#     no chão) e o tronco inclina ao correr.
#   - No ar (pulo / queda): pernas encolhidas e braços abertos.
#
# COMO A ROTAÇÃO É FEITA (para não torcer nem esticar a malha):
#   rotação final do osso = get_bone_rest(osso)  *  pequena rotação local
# aplicada com Skeleton3D.set_bone_pose_rotation(). Nada é lido da pose
# do quadro anterior; tudo parte do descanso.
#
# A velocidade é medida pelo próprio movimento do esqueleto no mundo, então
# funciona na mãe, nos filhotes e em qualquer modelo Mixamo sem mexer nos
# scripts deles. Ele vem ANTES do SpringBoneSimulator3D na lista de filhos
# do esqueleto: assim cauda, cabelo e orelhas balançam com o corpo.
#
# Eixos do ESQUELETO Mixamo: +Y = cima, +Z = frente do personagem,
# +X = lado ESQUERDO do personagem.
# =====================================================================
class_name AnimacaoProcedural
extends SkeletonModifier3D

## Quanto o braço abre para o lado quando abaixado (0 = colado no corpo).
@export_range(0.0, 1.0, 0.01) var abertura_bracos: float = 0.22
## Cotovelo dobrado parado (graus).
@export_range(0.0, 60.0, 1.0) var cotovelo_parado: float = 10.0
## Força da respiração (graus no tronco).
@export_range(0.0, 6.0, 0.1) var respiracao: float = 1.6
@export_range(0.05, 1.0, 0.01) var respiracoes_por_segundo: float = 0.28
## Quanto a coxa vai para a frente/trás ao andar e ao correr (graus).
@export_range(0.0, 60.0, 1.0) var passo_andando: float = 20.0
@export_range(0.0, 80.0, 1.0) var passo_correndo: float = 32.0
## Quanto o joelho dobra na perna que vai para a frente (graus).
@export_range(0.0, 90.0, 1.0) var joelho_andando: float = 25.0
@export_range(0.0, 120.0, 1.0) var joelho_correndo: float = 55.0
## Balanço dos braços ao andar e ao correr (graus).
@export_range(0.0, 60.0, 1.0) var braco_andando: float = 16.0
@export_range(0.0, 80.0, 1.0) var braco_correndo: float = 30.0
## Inclinação do tronco para a frente ao correr (graus).
@export_range(0.0, 30.0, 1.0) var inclinacao_correndo: float = 8.0
## Comprimento de um passo, em "pernas".
@export_range(0.5, 4.0, 0.05) var tamanho_do_passo: float = 1.4
## Máximo de passadas completas (esquerda + direita) por segundo.
@export_range(0.5, 4.0, 0.05) var passadas_max_por_segundo: float = 1.6

# --- ossos ---
var _hips := -1
var _spine := -1
var _spine1 := -1
var _spine2 := -1
var _neck := -1
var _head := -1
var _braco := [-1, -1]       # [esquerdo, direito]
var _antebraco := [-1, -1]
var _coxa := [-1, -1]
var _canela := [-1, -1]
var _pe := [-1, -1]
var _perna_modelo := 0.45     # comprimento da perna nas unidades do modelo
var _sinal_frente := {}       # osso -> +1/-1: sinal do giro em X local que leva a ponta para a frente
var _pronto := false

# --- movimento medido ---
var _pos_anterior := Vector3.ZERO
var _tem_pos := false
var _vel := Vector3.ZERO
var _fase_passo := 0.0
var _tempo := 0.0
var _andar := 0.0     # 0..1 suavizado
var _correr := 0.0
var _ar := 0.0


func _ready() -> void:
	var esq := get_skeleton()
	if esq:
		_preparar(esq)


func _preparar(esq: Skeleton3D) -> void:
	_hips = _osso(esq, "Hips")
	_spine = _osso(esq, "Spine")
	_spine1 = _osso(esq, "Spine1")
	_spine2 = _osso(esq, "Spine2")
	_neck = _osso(esq, "Neck")
	_head = _osso(esq, "Head")
	_braco = [_osso(esq, "LeftArm"), _osso(esq, "RightArm")]
	_antebraco = [_osso(esq, "LeftForeArm"), _osso(esq, "RightForeArm")]
	_coxa = [_osso(esq, "LeftUpLeg"), _osso(esq, "RightUpLeg")]
	_canela = [_osso(esq, "LeftLeg"), _osso(esq, "RightLeg")]
	var pe := [_osso(esq, "LeftFoot"), _osso(esq, "RightFoot")]
	_pe = pe
	var dedo := [_osso(esq, "LeftToeBase"), _osso(esq, "RightToeBase")]
	if _coxa[0] >= 0 and pe[0] >= 0:
		_perna_modelo = esq.get_bone_global_rest(_coxa[0]).origin.distance_to(esq.get_bone_global_rest(pe[0]).origin)
	# Para cada osso que gira em X local: qual sinal leva a "ponta" para a frente (+Z)?
	for lado in 2:
		_calcular_sinal(esq, _coxa[lado], _canela[lado])
		_calcular_sinal(esq, _canela[lado], pe[lado])
		_calcular_sinal(esq, pe[lado], dedo[lado])
	_calcular_sinal(esq, _spine, _spine1)
	_calcular_sinal(esq, _spine1, _spine2)
	_calcular_sinal(esq, _neck, _head)
	_sinal_frente[_head] = _sinal_frente.get(_neck, 1.0)
	_pronto = _hips >= 0 and _braco[0] >= 0 and _braco[1] >= 0 and _coxa[0] >= 0 and _coxa[1] >= 0


## Gira o osso um pouco em volta do seu X local e vê se a ponta (o filho) foi para +Z.
func _calcular_sinal(esq: Skeleton3D, osso: int, filho: int) -> void:
	if osso < 0:
		return
	var g := esq.get_bone_global_rest(osso)
	var ponta := Vector3.DOWN
	if filho >= 0:
		ponta = esq.get_bone_global_rest(filho).origin - g.origin
	var eixo_x := g.basis.orthonormalized().x
	var cruz := eixo_x.cross(ponta.normalized()).z
	if absf(cruz) > 0.3:
		_sinal_frente[osso] = 1.0 if cruz >= 0.0 else -1.0
	else:
		# Osso deitado (ex.: pé apontando para a frente): usa o mesmo sentido
		# de giro de uma perna em pé com esse eixo X.
		_sinal_frente[osso] = -1.0 if eixo_x.x >= 0.0 else 1.0


## Zera o passo e a velocidade (teleporte, troca de fase).
func reiniciar() -> void:
	_tem_pos = false
	_vel = Vector3.ZERO
	_andar = 0.0
	_correr = 0.0
	_ar = 0.0


func _process_modification_with_delta(delta: float) -> void:
	var esq := get_skeleton()
	if esq == null or delta <= 0.0:
		return
	if not _pronto:
		_preparar(esq)
		if not _pronto:
			return
	_tempo += delta
	_medir_movimento(esq, delta)

	var esc := esq.global_basis.get_scale().x
	var perna_mundo := maxf(_perna_modelo * esc, 0.01)
	var horizontal := Vector2(_vel.x, _vel.z).length()
	var pernas_por_seg := horizontal / perna_mundo
	_andar = lerpf(_andar, clampf(pernas_por_seg / 0.8, 0.0, 1.0), 1.0 - exp(-8.0 * delta))
	_correr = lerpf(_correr, clampf((pernas_por_seg - 3.5) / 3.0, 0.0, 1.0), 1.0 - exp(-6.0 * delta))
	var no_ar := absf(_vel.y) > perna_mundo * 2.5
	_ar = lerpf(_ar, 1.0 if no_ar else 0.0, 1.0 - exp(-10.0 * delta))
	# Passadas por segundo pela distância andada, com limite (filhote rápido
	# dá passos maiores em vez de mexer as pernas rápido demais).
	var passadas := minf(pernas_por_seg / (tamanho_do_passo * 2.0), passadas_max_por_segundo * (1.0 + 0.6 * _correr))
	_fase_passo = fmod(_fase_passo + passadas * TAU * delta, TAU)

	var f := _fase_passo
	var passo := deg_to_rad(lerpf(passo_andando, passo_correndo, _correr)) * _andar
	var joelho_max := deg_to_rad(lerpf(joelho_andando, joelho_correndo, _correr)) * _andar
	var braco := deg_to_rad(lerpf(braco_andando, braco_correndo, _correr)) * _andar
	var respira := sin(_tempo * respiracoes_por_segundo * TAU)
	var inclina := deg_to_rad(inclinacao_correndo) * _correr + deg_to_rad(3.0) * _andar * (1.0 - _correr)

	# ---- Pernas: SÓ eixo X local, a partir do descanso ----
	var tornozelo_mais_baixo := INF
	for lado in 2:
		var fase_lado := f + (0.0 if lado == 0 else PI)
		var coxa := sin(fase_lado) * passo - deg_to_rad(30.0) * _ar          # + = frente
		_girar_x_local(esq, _coxa[lado], coxa)
		# o joelho dobra (canela vai para TRÁS) enquanto a perna está indo para a frente
		var joelho := maxf(0.0, cos(fase_lado)) * joelho_max + deg_to_rad(2.0) * _andar + deg_to_rad(55.0) * _ar
		_girar_x_local(esq, _canela[lado], -joelho)
		# tornozelo desfaz o giro de coxa + joelho: a sola fica paralela ao chão
		# (no ar, deixa a ponta do pé um pouco para baixo). O X local do pé do
		# Mixamo é diagonal, então aqui o giro é em volta do eixo lateral do esqueleto.
		_girar_eixo_esqueleto(esq, _pe[lado], Vector3.RIGHT, (coxa - joelho) * (1.0 - _ar) + deg_to_rad(15.0) * _ar)
		tornozelo_mais_baixo = minf(tornozelo_mais_baixo, _altura_tornozelo(esq, lado, coxa, -joelho))

	# ---- Quadril: sobe/desce para o pé mais baixo ficar na altura do descanso (no chão) ----
	var ajuste := 0.0
	if _pe[0] >= 0 and tornozelo_mais_baixo < INF:
		var tornozelo_rest := minf(esq.get_bone_global_rest(_pe[0]).origin.y, esq.get_bone_global_rest(_pe[1]).origin.y)
		ajuste = (tornozelo_rest - tornozelo_mais_baixo) * (1.0 - _ar)
	esq.set_bone_pose_position(_hips, esq.get_bone_rest(_hips).origin + Vector3(0, ajuste, 0))
	esq.set_bone_pose_rotation(_hips, esq.get_bone_rest(_hips).basis.get_rotation_quaternion())

	# ---- Tronco: respiração + inclinação ao correr + contra-giro dos ombros ----
	_girar_x_local(esq, _spine, inclina * 0.5 + deg_to_rad(respiracao) * 0.4 * respira)
	_girar_x_local(esq, _spine1, inclina * 0.5 - deg_to_rad(respiracao) * 0.6 * respira)
	_girar_eixo_esqueleto(esq, _spine2, Vector3.UP, -sin(f) * deg_to_rad(4.0) * _andar)
	_girar_x_local(esq, _neck, -inclina * 0.4)
	_girar_x_local(esq, _head, -inclina * 0.3 + deg_to_rad(respiracao) * 0.5 * respira)

	# ---- Braços: abaixa da Pose-T e balança oposto às pernas ----
	for lado in 2:
		var sinal := 1.0 if lado == 0 else -1.0          # esquerdo = +X
		var fase_lado := f + (PI if lado == 0 else 0.0)  # braço esquerdo acompanha a perna direita
		var a: int = _braco[lado]
		var ab: int = _antebraco[lado]
		if a < 0:
			continue
		var origem := esq.get_bone_global_rest(a).origin
		var dir_rest := Vector3(sinal, 0, 0)
		if ab >= 0:
			dir_rest = (esq.get_bone_global_rest(ab).origin - origem).normalized()
		var abre := abertura_bracos + 0.35 * _ar + 0.02 * respira
		var alvo := Vector3(sinal * abre, -1.0, 0.06).normalized()
		# giro no espaço do esqueleto: abaixa e depois balança para frente/trás (em volta de X)
		var abaixa := Quaternion(dir_rest, alvo)
		var balanca := Quaternion(Vector3.RIGHT, -sin(fase_lado) * braco)   # - = mão vai para a frente
		var giro_braco := balanca * abaixa
		_aplicar_giro_esqueleto(esq, a, giro_braco)
		if ab >= 0:
			# cotovelo: a mão vai para a frente, em volta do X do esqueleto,
			# levando em conta que o braço (pai) já girou
			var dobra := deg_to_rad(cotovelo_parado) + deg_to_rad(25.0) * _correr + maxf(0.0, sin(fase_lado)) * braco * 0.6
			var eixo_cotovelo := giro_braco.inverse() * Vector3.RIGHT
			_aplicar_giro_esqueleto(esq, ab, Quaternion(eixo_cotovelo, -dobra))


# ---------------------------------------------------------------------
# Rotações SEMPRE a partir do descanso:  pose = rest * giro_local
# ---------------------------------------------------------------------

## Gira em volta do X local do osso; ângulo positivo = ponta para a frente.
func _girar_x_local(esq: Skeleton3D, osso: int, angulo: float) -> void:
	if osso < 0:
		return
	var rest := esq.get_bone_rest(osso).basis.get_rotation_quaternion()
	var s: float = _sinal_frente.get(osso, 1.0)
	esq.set_bone_pose_rotation(osso, rest * Quaternion(Vector3.RIGHT, angulo * s))


## Altura (espaço do esqueleto, sem mexer o quadril) do tornozelo depois de
## girar coxa e canela em X local — a mesma conta que _girar_x_local faz.
func _altura_tornozelo(esq: Skeleton3D, lado: int, ang_coxa: float, ang_canela: float) -> float:
	var c: int = _coxa[lado]
	var k: int = _canela[lado]
	var p: int = _pe[lado]
	if c < 0 or k < 0 or p < 0:
		return INF
	var gc := esq.get_bone_global_rest(c)
	var gk := esq.get_bone_global_rest(k)
	var gp := esq.get_bone_global_rest(p)
	var rot_coxa := Basis(gc.basis.orthonormalized().x, ang_coxa * float(_sinal_frente.get(c, 1.0)))
	var rot_canela := Basis(gk.basis.orthonormalized().x, ang_canela * float(_sinal_frente.get(k, 1.0)))
	var joelho := gc.origin + rot_coxa * (gk.origin - gc.origin)
	var tornozelo := joelho + rot_coxa * rot_canela * (gp.origin - gk.origin)
	return tornozelo.y


## Gira em volta de um eixo do ESQUELETO (convertido para o espaço local de descanso do osso).
func _girar_eixo_esqueleto(esq: Skeleton3D, osso: int, eixo: Vector3, angulo: float) -> void:
	_aplicar_giro_esqueleto(esq, osso, Quaternion(eixo.normalized(), angulo))


## Aplica um giro dado no espaço do esqueleto, como rotação local sobre o descanso:
## local = rest * (G⁻¹ · giro · G), onde G é a rotação global de descanso do osso.
func _aplicar_giro_esqueleto(esq: Skeleton3D, osso: int, giro: Quaternion) -> void:
	if osso < 0:
		return
	var rest := esq.get_bone_rest(osso).basis.get_rotation_quaternion()
	var g := esq.get_bone_global_rest(osso).basis.get_rotation_quaternion()
	esq.set_bone_pose_rotation(osso, rest * (g.inverse() * giro * g))


func _medir_movimento(esq: Skeleton3D, delta: float) -> void:
	var pos := esq.global_position
	if not _tem_pos:
		_pos_anterior = pos
		_tem_pos = true
		return
	var v := (pos - _pos_anterior) / delta
	_pos_anterior = pos
	if v.length() > 25.0:      # teleporte
		v = Vector3.ZERO
	_vel = _vel.lerp(v, 1.0 - exp(-12.0 * delta))


## Aceita "Hips", "mixamorig:Hips" ou "mixamorig_Hips".
func _osso(esq: Skeleton3D, nome: String) -> int:
	var i := esq.find_bone(nome)
	if i >= 0:
		return i
	for b in esq.get_bone_count():
		var n := esq.get_bone_name(b)
		if n.ends_with(":" + nome) or n.ends_with("_" + nome):
			return b
	return -1

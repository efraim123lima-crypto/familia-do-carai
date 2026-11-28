# =====================================================================
# AnimacaoProcedural.gd  —  Tira os modelos Mixamo da Pose-T, sem arquivos de animação
# ---------------------------------------------------------------------
# É um SkeletonModifier3D: fica DENTRO do Skeleton3D do modelo e, a cada
# quadro, gira os ossos padrão do Mixamo a partir da pose de descanso:
#
#   - Parado: braços abaixados ao lado do corpo, cotovelos levemente
#     dobrados e respiração suave no tronco e na cabeça.
#   - Andando / correndo: pernas e braços balançam alternados, joelhos
#     dobram, o quadril (Hips) sobe e desce a cada passo e o corpo inclina
#     para a frente ao correr.
#   - No ar (pulo / queda): pernas encolhidas e braços abertos.
#
# A velocidade é medida pelo próprio movimento do esqueleto no mundo, então
# funciona na mãe, nos filhotes e em qualquer modelo Mixamo sem mexer nos
# scripts deles. Ele precisa vir ANTES do SpringBoneSimulator3D na lista de
# filhos do esqueleto: assim cauda, cabelo e orelhas balançam com o corpo.
#
# O FisicaSecundaria cria este nó sozinho. Os ajustes ficam no Inspetor
# do nó "AnimacaoProcedural" (dentro do Skeleton3D, ao rodar o jogo) ou
# nos campos "anim_*" do FisicaSecundaria.
#
# Eixos (espaço do esqueleto Mixamo): +Y = cima, +Z = frente do personagem,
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
## Balanço das pernas ao andar e ao correr (graus).
@export_range(0.0, 60.0, 1.0) var passo_andando: float = 26.0
@export_range(0.0, 80.0, 1.0) var passo_correndo: float = 42.0
## Balanço dos braços ao andar e ao correr (graus).
@export_range(0.0, 60.0, 1.0) var braco_andando: float = 20.0
@export_range(0.0, 80.0, 1.0) var braco_correndo: float = 38.0
## Quanto o quadril sobe a cada passo (em altura do modelo; 0.02 = 2%).
@export_range(0.0, 0.08, 0.001) var sobe_desce_quadril: float = 0.022
## Inclinação do tronco para a frente ao correr (graus).
@export_range(0.0, 30.0, 1.0) var inclinacao_correndo: float = 10.0
## Comprimento do passo, em "pernas" (maior = passos mais lentos).
@export_range(0.5, 4.0, 0.05) var tamanho_do_passo: float = 1.6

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
var _perna_modelo := 0.45     # comprimento da perna nas unidades do modelo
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
	var pe := _osso(esq, "LeftFoot")
	if _coxa[0] >= 0 and pe >= 0:
		_perna_modelo = esq.get_bone_global_rest(_coxa[0]).origin.distance_to(esq.get_bone_global_rest(pe).origin)
	_pronto = _hips >= 0 and _braco[0] >= 0 and _braco[1] >= 0 and _coxa[0] >= 0 and _coxa[1] >= 0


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
	_andar = lerpf(_andar, clampf(pernas_por_seg / 1.2, 0.0, 1.0), 1.0 - exp(-8.0 * delta))
	_correr = lerpf(_correr, clampf((pernas_por_seg - 3.0) / 2.5, 0.0, 1.0), 1.0 - exp(-6.0 * delta))
	var no_ar := absf(_vel.y) > perna_mundo * 2.5
	_ar = lerpf(_ar, 1.0 if no_ar else 0.0, 1.0 - exp(-10.0 * delta))
	# Um passo completo (esquerda + direita) a cada "tamanho_do_passo" pernas andadas
	_fase_passo = fmod(_fase_passo + pernas_por_seg / tamanho_do_passo * PI * delta, TAU)

	var f := _fase_passo
	var passo := deg_to_rad(lerpf(passo_andando, passo_correndo, _correr)) * _andar
	var braco := deg_to_rad(lerpf(braco_andando, braco_correndo, _correr)) * _andar
	var respira := sin(_tempo * respiracoes_por_segundo * TAU)

	# ---- Quadril: sobe e desce duas vezes por ciclo (uma a cada pé) ----
	var sobe := absf(sin(f)) * sobe_desce_quadril * _perna_modelo * 2.2 * _andar * (1.0 + 0.6 * _correr)
	esq.set_bone_pose_position(_hips, esq.get_bone_rest(_hips).origin + Vector3(0, sobe, 0))
	# leve rebolado lateral ao andar
	_girar(esq, _hips, Vector3.FORWARD * -1.0, sin(f) * deg_to_rad(3.0) * _andar)

	# ---- Tronco: respiração + inclinação ao correr + contra-giro dos ombros ----
	var inclina := deg_to_rad(inclinacao_correndo) * _correr + deg_to_rad(4.0) * _andar * (1.0 - _correr)
	_girar(esq, _spine, Vector3.RIGHT, inclina * 0.5 + deg_to_rad(respiracao) * 0.4 * respira)
	_girar(esq, _spine1, Vector3.RIGHT, inclina * 0.5 - deg_to_rad(respiracao) * 0.6 * respira)
	_girar(esq, _spine2, Vector3.UP, -sin(f) * deg_to_rad(5.0) * _andar)
	_girar(esq, _neck, Vector3.RIGHT, -inclina * 0.4)
	_girar(esq, _head, Vector3.RIGHT, -inclina * 0.3 + deg_to_rad(respiracao) * 0.5 * respira + sin(f * 2.0) * deg_to_rad(2.0) * _andar)

	# ---- Braços: abaixa da Pose-T e balança oposto às pernas ----
	for lado in 2:
		var sinal := 1.0 if lado == 0 else -1.0          # esquerdo = +X
		var fase_lado := f + (0.0 if lado == 0 else PI)
		var a: int = _braco[lado]
		var ab: int = _antebraco[lado]
		if a < 0:
			continue
		# direção que o braço aponta no descanso -> direção "abaixado"
		var origem := esq.get_bone_global_rest(a).origin
		var dir_rest := Vector3(sinal, 0, 0)
		if ab >= 0:
			dir_rest = (esq.get_bone_global_rest(ab).origin - origem).normalized()
		var abre := abertura_bracos + 0.35 * _ar + 0.02 * respira
		var alvo := Vector3(sinal * abre, -1.0, 0.06).normalized()
		_girar_para(esq, a, dir_rest, alvo)
		# balanço: braço vai para a frente quando a perna do OUTRO lado vai
		_girar(esq, a, Vector3.RIGHT, sin(fase_lado) * braco)
		if ab >= 0:
			var dobra := deg_to_rad(cotovelo_parado) + deg_to_rad(25.0) * _correr + maxf(0.0, -sin(fase_lado)) * braco * 0.6
			_girar(esq, ab, Vector3.RIGHT, -dobra)

	# ---- Pernas ----
	for lado in 2:
		var fase_lado := f + (PI if lado == 0 else 0.0)
		var c: int = _coxa[lado]
		var k: int = _canela[lado]
		# coxa: negativo em X = para a frente
		var coxa := -sin(fase_lado) * passo - deg_to_rad(30.0) * _ar
		_girar(esq, c, Vector3.RIGHT, coxa)
		if k >= 0:
			# joelho dobra quando a perna está voltando para a frente (no ar)
			var joelho := maxf(0.0, cos(fase_lado)) * passo * 1.4 + deg_to_rad(3.0) * _andar + deg_to_rad(55.0) * _ar
			_girar(esq, k, Vector3.RIGHT, joelho)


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


## Gira o osso em volta de um eixo do ESQUELETO (não do osso), mantendo
## a pose atual dos pais. Os filhos acompanham.
func _girar(esq: Skeleton3D, osso: int, eixo: Vector3, angulo: float) -> void:
	if osso < 0 or absf(angulo) < 0.00001:
		return
	_aplicar_global(esq, osso, Basis(eixo.normalized(), angulo) * esq.get_bone_global_pose(osso).basis)


## Gira o osso para que a direção "de" (no descanso) passe a apontar para "para".
func _girar_para(esq: Skeleton3D, osso: int, de: Vector3, para: Vector3) -> void:
	if osso < 0 or de.is_zero_approx() or de.normalized().is_equal_approx(para.normalized()):
		return
	# Parte da rotação de DESCANSO (em relação ao pai já animado)
	var pai := esq.get_bone_parent(osso)
	var pai_global := esq.get_bone_global_pose(pai).basis if pai >= 0 else Basis()
	var pai_rest := esq.get_bone_global_rest(pai).basis if pai >= 0 else Basis()
	var giro_pai := pai_global * pai_rest.inverse()            # quanto o pai já girou
	var de_atual := (giro_pai * de).normalized()
	var q := Quaternion(de_atual, para.normalized())
	_aplicar_global(esq, osso, Basis(q) * esq.get_bone_global_pose(osso).basis)


func _aplicar_global(esq: Skeleton3D, osso: int, nova_global: Basis) -> void:
	var pai := esq.get_bone_parent(osso)
	var pai_global := esq.get_bone_global_pose(pai).basis if pai >= 0 else Basis()
	var local := (pai_global.orthonormalized().inverse() * nova_global.orthonormalized())
	esq.set_bone_pose_rotation(osso, local.get_rotation_quaternion())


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

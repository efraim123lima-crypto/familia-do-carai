# =====================================================================
# AnimacaoProcedural.gd  —  Animações Mixamo geradas por código (AnimationPlayer)
# ---------------------------------------------------------------------
# Os modelos do Tripo/Mixamo não trazem animações (ficam em Pose-T).
# Este nó, ao começar, MONTA um AnimationPlayer com 4 animações em loop,
# todas calculadas a partir da pose de descanso (rest) de cada osso:
#
#   "parado"    braços abaixados ao lado do corpo + respiração suave
#   "andando"   coxas e joelhos (eixo X local do osso), braços opostos às
#               pernas, quadril sobe/desce com o pé de apoio no chão
#   "correndo"  igual, com passos maiores e tronco inclinado
#   "no_ar"     pernas encolhidas e braços abertos (pulo / queda)
#   "acenar"    (sem loop) levanta o braço direito e dá tchau — gesto("acenar")
#
# Cada chave guarda   rotação = get_bone_rest(osso) * giro_local
# (o giro é pequeno e no eixo certo do osso), então nada torce nem estica.
# Durante o jogo, este nó só mede a velocidade do personagem, escolhe a
# animação (com transição suave) e ajusta a velocidade dela ao passo real.
#
# O AnimationPlayer roda ANTES do SpringBoneSimulator3D: cauda, cabelo e
# orelhas balançam por cima do corpo já animado.
#
# Eixos do ESQUELETO Mixamo: +Y = cima, +Z = frente do personagem,
# +X = lado ESQUERDO do personagem.
# =====================================================================
class_name AnimacaoProcedural
extends Node

## Animações curtas que tocam uma vez por cima do resto (gesto()).
const GESTOS := ["acenar", "colher", "pegar", "cortar", "atacar"]
## Gestos de trabalho (em loop até chamar parar_gesto()):
##   "colher" braços alternam esticando para a frente (frutinhas no arbusto)
##   "pegar"  agacha e pega coisas do chão (gravetos, pedras)
##   "cortar" os dois braços sobem e descem juntos (machadadas na árvore)
## "atacar" (sem loop, 0,7 s): levanta os braços e desce num golpe só.
const GESTOS_TRABALHO := ["colher", "pegar", "cortar"]

## O esqueleto Mixamo a animar (o FisicaSecundaria preenche).
var esqueleto: Skeleton3D = null

## Quanto o braço abre para o lado quando abaixado (0 = colado no corpo).
## -1 = automático: só o suficiente para a mão passar rente ao quadril
## (calculado pela largura dos ombros e do quadril de cada modelo).
@export_range(-1.0, 1.0, 0.01) var abertura_bracos: float = -1.0
## Cotovelo dobrado parado (graus).
@export_range(0.0, 60.0, 1.0) var cotovelo_parado: float = 14.0
## Acima de quantas "pernas por segundo" ele passa a correr (filhote de
## perna curta anda rápido sem precisar correr).
@export_range(2.0, 10.0, 0.1) var correr_acima_de: float = 5.0
## Força da respiração (graus no tronco) e duração de uma respiração (s).
@export_range(0.0, 6.0, 0.1) var respiracao: float = 1.6
@export_range(1.0, 8.0, 0.1) var duracao_respiracao: float = 3.6
## Quanto a coxa vai para a frente/trás ao andar e ao correr (graus).
@export_range(0.0, 60.0, 1.0) var passo_andando: float = 24.0
@export_range(0.0, 80.0, 1.0) var passo_correndo: float = 32.0
## Quanto o joelho dobra na perna que vai para a frente (graus).
@export_range(0.0, 90.0, 1.0) var joelho_andando: float = 25.0
@export_range(0.0, 120.0, 1.0) var joelho_correndo: float = 55.0
## Balanço dos braços ao andar e ao correr (graus).
@export_range(0.0, 60.0, 1.0) var braco_andando: float = 16.0
@export_range(0.0, 80.0, 1.0) var braco_correndo: float = 30.0
## Inclinação do tronco para a frente ao correr (graus).
@export_range(0.0, 30.0, 1.0) var inclinacao_correndo: float = 8.0
## Duração de uma passada completa (esquerda + direita) nas animações (s).
@export_range(0.3, 3.0, 0.05) var duracao_passada_andando: float = 1.0
@export_range(0.2, 2.0, 0.05) var duracao_passada_correndo: float = 0.65
## Balanço da cauda (graus por osso): parado, andando e correndo.
## As molas (SpringBoneSimulator3D) seguem esse balanço com atraso e sobra.
@export_range(0.0, 30.0, 0.5) var cauda_parado: float = 5.0
@export_range(0.0, 40.0, 0.5) var cauda_andando: float = 12.0
@export_range(0.0, 50.0, 0.5) var cauda_correndo: float = 16.0
## Tempo de transição entre animações (s).
@export_range(0.0, 1.0, 0.01) var transicao: float = 0.25

const CHAVES_POR_CICLO := 24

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
var _caudas := []            # [[Tail_01, Tail_02, Tail_03], [TailB_01, ...], ...]
var _perna_modelo := 0.45
var _abertura_auto := 0.15
var _pronto := false
# eixos do corpo no espaço do esqueleto (medidos em _preparar)
var _lado := Vector3.RIGHT     # esquerda do personagem
var _cima := Vector3.UP
var _frente := Vector3.BACK    # +Z

var player: AnimationPlayer = null
var ativo := true:
	set(v):
		ativo = v
		if player:
			player.active = v

# --- movimento medido ---
var _pos_anterior := Vector3.ZERO
var _tem_pos := false
var _vel := Vector3.ZERO


func _ready() -> void:
	if esqueleto == null:
		return
	_preparar(esqueleto)
	if not _pronto:
		push_warning("AnimacaoProcedural: o esqueleto não tem os ossos Mixamo (Hips, LeftArm, LeftUpLeg...).")
		return
	_criar_player()


func _process(delta: float) -> void:
	if player == null or not ativo or delta <= 0.0:
		return
	_medir_movimento(delta)
	if player.current_animation in GESTOS and player.is_playing():
		return   # um gesto (aceno) está tocando: não troca de animação
	var esc := esqueleto.global_basis.get_scale().x
	var perna_mundo := maxf(_perna_modelo * esc, 0.01)
	var horizontal := Vector2(_vel.x, _vel.z).length()

	# Quanto o corpo avança num ciclo da animação: o pé de apoio vai de
	# +L·sen(passo) a -L·sen(passo) em cada meio ciclo -> 4·L·sen(passo) por ciclo.
	# Tocando a animação nessa proporção, o pé de apoio fica parado no chão.
	var v_andar := 4.0 * perna_mundo * sin(deg_to_rad(passo_andando)) / duracao_passada_andando
	var v_correr := 4.0 * perna_mundo * sin(deg_to_rad(passo_correndo)) / duracao_passada_correndo
	var alvo := "parado"
	var velocidade_anim := 1.0
	# Corre quando passa de "correr_acima_de" pernas por segundo; histerese
	# (volta a andar só abaixo de 85% disso) para não ficar trocando de animação
	var ja_correndo := player.current_animation == "correndo"
	var limite_correr := perna_mundo * correr_acima_de * (0.85 if ja_correndo else 1.0)
	if absf(_vel.y) > perna_mundo * 2.5:
		alvo = "no_ar"
	elif horizontal > limite_correr:
		alvo = "correndo"
		velocidade_anim = clampf(horizontal / maxf(v_correr, 0.001), 0.5, 4.5)
	elif horizontal > perna_mundo * 0.25:
		alvo = "andando"
		velocidade_anim = clampf(horizontal / maxf(v_andar, 0.001), 0.3, 2.8)
	if player.current_animation != alvo:
		player.play(alvo, transicao)
	player.speed_scale = velocidade_anim


## Toca um gesto curto (ex.: "acenar"); depois volta sozinho a andar/parar.
func gesto(nome: String) -> void:
	if player and player.has_animation(nome):
		player.speed_scale = 1.0
		player.play(nome, 0.15)


## Para um gesto de trabalho (colher/pegar/cortar) e volta a andar/parar.
func parar_gesto() -> void:
	if player and player.current_animation in GESTOS:
		player.play("parado", transicao)


## Zera a velocidade medida e volta para "parado" (teleporte, troca de fase).
func reiniciar() -> void:
	_tem_pos = false
	_vel = Vector3.ZERO
	if player and player.has_animation("parado") and not (player.current_animation in GESTOS and player.is_playing()):
		player.play("parado", 0.0)


# ---------------------------------------------------------------------
# Montagem do AnimationPlayer
# ---------------------------------------------------------------------

func _criar_player() -> void:
	var raiz := esqueleto.get_parent()
	player = AnimationPlayer.new()
	player.name = "AnimacoesGeradas"
	raiz.add_child(player)
	player.root_node = player.get_path_to(raiz)

	var biblioteca := AnimationLibrary.new()
	biblioteca.add_animation("parado", _gerar("parado", duracao_respiracao))
	biblioteca.add_animation("andando", _gerar("andando", duracao_passada_andando))
	biblioteca.add_animation("correndo", _gerar("correndo", duracao_passada_correndo))
	biblioteca.add_animation("no_ar", _gerar("no_ar", 1.0))
	var aceno := _gerar("acenar", 1.4)
	aceno.loop_mode = Animation.LOOP_NONE
	biblioteca.add_animation("acenar", aceno)
	biblioteca.add_animation("colher", _gerar("colher", 1.1))
	biblioteca.add_animation("pegar", _gerar("pegar", 1.3))
	biblioteca.add_animation("cortar", _gerar("cortar", 0.9))
	var ataque := _gerar("atacar", 0.7)
	ataque.loop_mode = Animation.LOOP_NONE
	biblioteca.add_animation("atacar", ataque)
	player.add_animation_library("", biblioteca)
	player.play("parado")


## Gera uma animação em loop amostrando a pose em CHAVES_POR_CICLO pontos.
func _gerar(tipo: String, duracao: float) -> Animation:
	var anim := Animation.new()
	anim.length = duracao
	anim.loop_mode = Animation.LOOP_LINEAR
	# trilhas relativas ao root_node do player (o pai do esqueleto)
	var prefixo := String(esqueleto.get_parent().get_path_to(esqueleto))

	var trilhas := {}
	for osso in _ossos_animados():
		var t := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t, NodePath("%s:%s" % [prefixo, esqueleto.get_bone_name(osso)]))
		anim.track_set_interpolation_type(t, Animation.INTERPOLATION_LINEAR)
		trilhas[osso] = t
	var t_hips := anim.add_track(Animation.TYPE_POSITION_3D)
	anim.track_set_path(t_hips, NodePath("%s:%s" % [prefixo, esqueleto.get_bone_name(_hips)]))
	anim.track_set_interpolation_type(t_hips, Animation.INTERPOLATION_LINEAR)

	var chaves := CHAVES_POR_CICLO + (1 if tipo in GESTOS else 0)   # gesto: chave final também
	for k in chaves:
		var u := float(k) / CHAVES_POR_CICLO          # 0..1 dentro do ciclo
		var tempo := u * duracao
		var pose := _pose(tipo, u)
		for osso in trilhas:
			anim.rotation_track_insert_key(trilhas[osso], tempo, pose.get(osso, _rest(osso)))
		anim.position_track_insert_key(t_hips, tempo, pose["quadril"])
	return anim


func _ossos_animados() -> Array:
	var lista := [_hips, _spine, _spine1, _spine2, _neck, _head]
	for lado in 2:
		lista.append_array([_braco[lado], _antebraco[lado], _coxa[lado], _canela[lado], _pe[lado]])
	for cadeia in _caudas:
		lista.append_array(cadeia)
	return lista.filter(func(o): return o >= 0)


# ---------------------------------------------------------------------
# A pose de um instante: {osso: Quaternion, "quadril": Vector3}
#
# Todos os giros usam os EIXOS DO CORPO medidos neste esqueleto
# (_lado = esquerda do personagem, _cima, _frente), e não X/Y/Z fixos:
# alguns .glb trazem o esqueleto girado 90° (pernas separadas em Z).
# ---------------------------------------------------------------------

func _pose(tipo: String, u: float) -> Dictionary:
	var andar := 1.0 if tipo == "andando" or tipo == "correndo" else 0.0
	var correr := 1.0 if tipo == "correndo" else 0.0
	var ar := 1.0 if tipo == "no_ar" else 0.0
	var f := u * TAU                                   # fase da passada
	var respira := sin(u * TAU) if tipo == "parado" else 0.0
	var aceno := 0.0                                   # 0..1: quanto o braço direito está levantado
	if tipo == "acenar":
		aceno = smoothstep(0.0, 0.18, u) * (1.0 - smoothstep(0.82, 1.0, u))
	var colher := 1.0 if tipo == "colher" else 0.0
	var pegar := 1.0 if tipo == "pegar" else 0.0
	var cortar := 1.0 if tipo == "cortar" or tipo == "atacar" else 0.0
	var forca_trab := 1.0          # quanto o gesto de trabalho/ataque manda nos braços
	var golpe_ataque := -1.0
	if tipo == "atacar":
		# 0-35%: levanta; 35-55%: golpe rápido; 55-100%: volta ao normal
		golpe_ataque = smoothstep(0.0, 0.35, u) * (1.0 - smoothstep(0.35, 0.55, u))
		forca_trab = smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.75, 1.0, u))
	var agacha := (0.85 + 0.15 * sin(f)) * pegar          # 0..1 quanto agacha
	var golpe := 0.0                                       # cortar: 1 = braços no alto, 0 = golpe embaixo
	if cortar > 0.0:
		golpe = pow(0.5 + 0.5 * cos(f), 0.6) if golpe_ataque < 0.0 else golpe_ataque
	var passo := deg_to_rad(lerpf(passo_andando, passo_correndo, correr)) * andar
	var joelho_max := deg_to_rad(lerpf(joelho_andando, joelho_correndo, correr)) * andar
	var braco := deg_to_rad(lerpf(braco_andando, braco_correndo, correr)) * andar
	var inclina := deg_to_rad(inclinacao_correndo) * correr + deg_to_rad(3.0) * andar * (1.0 - correr)
	var pose := {}

	# ---- Pernas: só para a frente/trás (em volta do eixo lateral do corpo) ----
	# Cada perna: meio ciclo de APOIO (pé vai da frente para trás com velocidade
	# CONSTANTE, perna esticada: assim o pé fica parado no chão enquanto o corpo
	# anda) e meio ciclo de BALANÇO (volta para a frente com o joelho dobrado).
	var tornozelo_mais_baixo := INF
	var avanco := [0.0, 0.0]          # posição do pé para a frente (-1..1) de cada perna
	var alcance := sin(passo)
	for lado in 2:
		var u_perna := fposmod(u + (0.0 if lado == 0 else 0.5), 1.0)
		var x: float
		var joelho_passo: float
		if u_perna < 0.5:
			var s := u_perna / 0.5
			x = alcance * (1.0 - 2.0 * s)
			joelho_passo = 0.0
		else:
			var s := (u_perna - 0.5) / 0.5
			x = -alcance + 2.0 * alcance * (0.5 - 0.5 * cos(PI * s))
			joelho_passo = sin(PI * s) * joelho_max
		avanco[lado] = x / alcance if alcance > 0.0001 else 0.0
		var coxa := asin(clampf(x, -1.0, 1.0)) - deg_to_rad(30.0) * ar      # + = frente
		var joelho := joelho_passo + deg_to_rad(2.0) * andar + deg_to_rad(55.0) * ar
		coxa += deg_to_rad(70.0) * agacha                    # agachado: coxa para a frente...
		joelho += deg_to_rad(120.0) * agacha                 # ...e joelho bem dobrado
		pose[_coxa[lado]] = _rot_corpo(_coxa[lado], _giro_frente(coxa))
		if _canela[lado] >= 0:
			pose[_canela[lado]] = _rot_corpo(_canela[lado], _giro_frente(-joelho))   # canela vai para TRÁS
		if _pe[lado] >= 0:
			# tornozelo desfaz coxa + joelho: sola paralela ao chão (no ar, ponta para baixo)
			pose[_pe[lado]] = _rot_corpo(_pe[lado], _giro_frente(-(coxa - joelho) * (1.0 - ar) - deg_to_rad(15.0) * ar))
		tornozelo_mais_baixo = minf(tornozelo_mais_baixo, _altura_tornozelo(lado, coxa, -joelho))

	# ---- Quadril: o pé mais baixo fica na altura do descanso (no chão) ----
	var ajuste := 0.0
	if _pe[0] >= 0 and _pe[1] >= 0 and tornozelo_mais_baixo < INF:
		var tornozelo_rest := minf(_altura(esqueleto.get_bone_global_rest(_pe[0]).origin), _altura(esqueleto.get_bone_global_rest(_pe[1]).origin))
		ajuste = (tornozelo_rest - tornozelo_mais_baixo) * (1.0 - ar)
	var sobe := _cima * ajuste
	var pai_hips := esqueleto.get_bone_parent(_hips)
	if pai_hips >= 0:   # a posição do Hips fica no espaço do pai
		sobe = esqueleto.get_bone_global_rest(pai_hips).basis.inverse() * sobe
	pose["quadril"] = esqueleto.get_bone_rest(_hips).origin + sobe
	pose[_hips] = _rest(_hips)

	# ---- Tronco: respiração + inclinação + contra-giro dos ombros ----
	inclina += deg_to_rad(12.0) * colher + deg_to_rad(55.0) * agacha + deg_to_rad(22.0) * (1.0 - golpe) * cortar * forca_trab
	pose[_spine] = _rot_corpo(_spine, _giro_tronco(inclina * 0.5 + deg_to_rad(respiracao) * 0.4 * respira))
	pose[_spine1] = _rot_corpo(_spine1, _giro_tronco(inclina * 0.5 - deg_to_rad(respiracao) * 0.6 * respira))
	pose[_spine2] = _rot_corpo(_spine2, Quaternion(_cima, -sin(f) * deg_to_rad(4.0) * andar))
	pose[_neck] = _rot_corpo(_neck, _giro_tronco(-inclina * 0.4))
	pose[_head] = _rot_corpo(_head, _giro_tronco(-inclina * 0.3 + deg_to_rad(respiracao) * 0.5 * respira))

	# ---- Braços: abaixa da Pose-T e balança oposto às pernas ----
	for lado in 2:
		var a: int = _braco[lado]
		var ab: int = _antebraco[lado]
		if a < 0:
			continue
		var sinal := 1.0 if lado == 0 else -1.0          # esquerdo = _lado
		var frente_braco: float = avanco[1 - lado]       # braço esquerdo acompanha a perna direita
		var origem := esqueleto.get_bone_global_rest(a).origin
		var dir_rest := _lado * sinal
		if ab >= 0:
			dir_rest = (esqueleto.get_bone_global_rest(ab).origin - origem).normalized()
		var abre := (_abertura_auto if abertura_bracos < 0.0 else abertura_bracos) + 0.35 * ar + 0.02 * respira
		var alvo := (_lado * (sinal * abre) - _cima + _frente * 0.06).normalized()
		var abaixa := Quaternion(dir_rest, alvo)
		var balanca := _giro_frente(frente_braco * braco)   # + = mão vai para a frente
		var giro_braco := balanca * abaixa
		pose[a] = _rot_corpo(a, giro_braco)
		if ab >= 0:
			# cotovelo: a mão vai para a frente, levando em conta que o braço já girou
			var dobra := deg_to_rad(cotovelo_parado) + deg_to_rad(25.0) * correr + maxf(0.0, frente_braco) * braco * 0.6
			var eixo_cotovelo := giro_braco.inverse() * _lado
			pose[ab] = _rot_corpo(ab, Quaternion(eixo_cotovelo, -dobra))
			if lado == 1 and aceno > 0.0:
				# Aceno: braço direito para cima e para o lado, antebraço balançando (tchau!)
				var alto := (_lado * -0.55 + _cima * 0.8 + _frente * 0.2).normalized()
				var giro_alto := Quaternion(dir_rest, alto)
				pose[a] = _rot_corpo(a, giro_braco.slerp(giro_alto, aceno))
				var tchau := deg_to_rad(25.0) + sin(u * TAU * 3.0) * deg_to_rad(28.0)
				var eixo_tchau := giro_alto.inverse() * _frente
				var antebraco_parado := Quaternion(eixo_cotovelo, -dobra)
				pose[ab] = _rot_corpo(ab, antebraco_parado.slerp(Quaternion(eixo_tchau, tchau), aceno))
			# ---- Gestos de trabalho ----
			var trabalho := Vector3.ZERO   # para onde o braço aponta
			var dobra_trab := 0.0
			if colher > 0.0:
				var estica := 0.5 + 0.5 * sin(f + PI * lado)      # um braço de cada vez
				trabalho = (_frente * 0.9 + _cima * (0.1 + 0.45 * estica) + _lado * sinal * 0.15).normalized()
				dobra_trab = deg_to_rad(lerpf(70.0, 10.0, estica))
			elif pegar > 0.0:
				var pega := 0.5 + 0.5 * sin(f * 2.0 + PI * lado)
				trabalho = (_frente * (0.55 + 0.25 * pega) - _cima * 0.8 + _lado * sinal * 0.12).normalized()
				dobra_trab = deg_to_rad(lerpf(35.0, 5.0, pega))
			elif cortar > 0.0:
				# no alto (um pouco para trás) -> golpe para a frente e para baixo
				var alto := (_cima * 0.95 + _frente * 0.2 + _lado * sinal * 0.08).normalized()
				var baixo := (_frente * 0.85 - _cima * 0.45 + _lado * sinal * 0.05).normalized()
				trabalho = baixo.slerp(alto, golpe)
				dobra_trab = deg_to_rad(lerpf(15.0, 70.0, golpe))
			if trabalho != Vector3.ZERO:
				var giro_trab := giro_braco.slerp(Quaternion(dir_rest, trabalho), forca_trab)
				pose[a] = _rot_corpo(a, giro_trab)
				if ab >= 0:
					var eixo_t := giro_trab.inverse() * _lado
					pose[ab] = _rot_corpo(ab, Quaternion(eixo_t, -lerpf(deg_to_rad(cotovelo_parado), dobra_trab, forca_trab)))

	# ---- Cauda(s): balança de um lado para o outro no ritmo do corpo, cada
	# osso um pouco atrasado (efeito chicote); as molas fazem o resto ----
	var amp := deg_to_rad(lerpf(cauda_parado, lerpf(cauda_andando, cauda_correndo, correr), andar))
	for c in _caudas.size():
		var cadeia: Array = _caudas[c]
		for j in cadeia.size():
			var atraso := 0.8 * j + 1.3 * c                    # cada cauda num tempo diferente
			var lado_a_lado := sin(f - atraso) * amp
			var sobe_desce := sin(2.0 * f - atraso) * amp * 0.35 * andar
			pose[cadeia[j]] = _rot_corpo(cadeia[j], Quaternion(_cima, lado_a_lado) * Quaternion(_lado, sobe_desce))
	return pose


# ---------------------------------------------------------------------
# Rotações SEMPRE a partir do descanso:  rotação = rest * giro_local
# ---------------------------------------------------------------------

func _rest(osso: int) -> Quaternion:
	return esqueleto.get_bone_rest(osso).basis.get_rotation_quaternion()


## Giro em volta do eixo lateral do corpo: ângulo + leva para a FRENTE
## o que aponta para BAIXO (pernas, braços).
func _giro_frente(angulo: float) -> Quaternion:
	return Quaternion(_lado, -angulo)


## Mesmo eixo, para o que aponta para CIMA (coluna, pescoço, cabeça):
## ângulo + inclina o topo para a frente.
func _giro_tronco(angulo: float) -> Quaternion:
	return Quaternion(_lado, angulo)


## Giro dado no espaço do esqueleto, convertido para local sobre o descanso:
## local = rest * (G⁻¹ · giro · G), onde G é a rotação global de descanso do osso.
func _rot_corpo(osso: int, giro: Quaternion) -> Quaternion:
	if osso < 0:
		return Quaternion.IDENTITY
	var g := esqueleto.get_bone_global_rest(osso).basis.get_rotation_quaternion()
	return _rest(osso) * (g.inverse() * giro * g)


func _altura(p: Vector3) -> float:
	return p.dot(_cima)


## Altura do tornozelo (sem mexer o quadril) depois de girar coxa e canela
## — a mesma conta de _giro_frente.
func _altura_tornozelo(lado: int, ang_coxa: float, ang_canela: float) -> float:
	var c: int = _coxa[lado]
	var k: int = _canela[lado]
	var p: int = _pe[lado]
	if c < 0 or k < 0 or p < 0:
		return INF
	var gc := esqueleto.get_bone_global_rest(c).origin
	var gk := esqueleto.get_bone_global_rest(k).origin
	var gp := esqueleto.get_bone_global_rest(p).origin
	var rot_coxa := Basis(_giro_frente(ang_coxa))
	var rot_canela := Basis(_giro_frente(ang_canela))
	var joelho := gc + rot_coxa * (gk - gc)
	var tornozelo := joelho + rot_coxa * rot_canela * (gp - gk)
	return _altura(tornozelo)


# ---------------------------------------------------------------------
# Preparação
# ---------------------------------------------------------------------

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
	_pe = [_osso(esq, "LeftFoot"), _osso(esq, "RightFoot")]
	_caudas = []
	for prefixo in ["Tail", "TailB", "TailC"]:
		var cadeia := []
		for j in range(1, 4):
			var b := esq.find_bone("%s_%02d" % [prefixo, j])
			if b >= 0:
				cadeia.append(b)
		if not cadeia.is_empty():
			_caudas.append(cadeia)
	_pronto = _hips >= 0 and _spine >= 0 and _spine1 >= 0 and _spine2 >= 0 and _neck >= 0 and _head >= 0 and _braco[0] >= 0 and _braco[1] >= 0 and _coxa[0] >= 0 and _coxa[1] >= 0
	if not _pronto:
		return
	# Eixos do corpo medidos nos próprios ossos (funciona com esqueleto girado)
	var q_esq := esq.get_bone_global_rest(_coxa[0]).origin
	var q_dir := esq.get_bone_global_rest(_coxa[1]).origin
	var quadril := esq.get_bone_global_rest(_hips).origin
	var cabeca := esq.get_bone_global_rest(_head).origin
	_cima = (cabeca - quadril).normalized()
	_lado = q_esq - q_dir
	_lado = (_lado - _cima * _lado.dot(_cima)).normalized()
	_frente = _lado.cross(_cima).normalized()
	_cima = _frente.cross(_lado).normalized()
	if _pe[0] >= 0:
		_perna_modelo = q_esq.distance_to(esq.get_bone_global_rest(_pe[0]).origin)
	# Abertura automática dos braços: a mão deve passar rente ao quadril.
	# Quadril (com roupa/coxas) ~ 2,6x a distância do centro até a junta da coxa.
	var ombro := esq.get_bone_global_rest(_braco[0]).origin
	var largura_ombro := (ombro - quadril).dot(_lado)
	var borda_quadril := (q_esq - quadril).dot(_lado) * 2.6
	var comp_braco := ombro.distance_to(esq.get_bone_global_rest(_antebraco[0]).origin) * 2.0 if _antebraco[0] >= 0 else 0.3
	_abertura_auto = clampf((borda_quadril - largura_ombro) / maxf(comp_braco, 0.01), 0.1, 0.3)


func _medir_movimento(delta: float) -> void:
	var pos := esqueleto.global_position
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

# =====================================================================
# FisicaSecundaria.gd  —  Balanço elástico de cauda, orelhas, cabelo (e seios, só adultos)
# ---------------------------------------------------------------------
# Os modelos do Tripo têm só o esqueleto padrão do Mixamo (sem ossos de
# cauda/orelhas/cabelo). Então a física funciona assim:
#
#   1) Este script mede a VELOCIDADE e a ACELERAÇÃO do personagem
#      (correr, frear de repente, pular, cair).
#   2) Cada parte é uma "mola" com peso: quando o corpo acelera para um
#      lado, a parte fica para trás; quando ele para, ela passa do ponto
#      e volta balançando até se acalmar (rigidez + amortecimento).
#   3) O resultado vai para o shader fisica_secundaria.gdshader, que move
#      só os vértices daquela região (a base fica presa, a ponta balança).
#   4) Cada região é presa a um osso do Mixamo (Hips, Head, Spine2...),
#      então ela acompanha as animações.
#
# COMO USAR
#   - Coloque um nó "Node" chamado FisicaSecundaria dentro do personagem,
#     com este script, e arraste o modelo (.glb instanciado) para "Modelo".
#   - Escolha o "Tipo de personagem". A região "Seios" só funciona para
#     "adulta" (a mãe); em adolescentes e crianças ela é sempre ignorada.
#   - Ligue "Mostrar regiões" e dê Play: as áreas que balançam ficam
#     ROSA. Ajuste âncora/raio/eixo de cada parte até o rosa cobrir só a
#     cauda, só as orelhas etc. Depois desligue.
#
# Distâncias ("âncora", "comprimento", "raio", "limite") estão nas
# unidades do MODELO (os modelos do Tripo têm ~1 de altura), olhando para
# +Z (padrão do Mixamo). Então "-Z" = para trás, "+Y" = para cima.
# =====================================================================
class_name FisicaSecundaria
extends Node

const SHADER := preload("res://shaders/fisica_secundaria.gdshader")
## A ordem aqui é a ordem das regiões no shader (0 a 3).
const PARTES := ["cauda", "orelhas", "cabelo", "seios"]

## O modelo .glb instanciado (o nó que tem o Skeleton3D e a malha dentro).
@export var modelo: Node3D
## A região "seios" só é usada em personagens adultos.
@export_enum("adulta", "adolescente", "crianca") var tipo_personagem: String = "adulta"
## Pinta de rosa os vértices que balançam (para ajustar as regiões).
@export var mostrar_regioes: bool = false
## Multiplicador de TUDO (0 = sem balanço, 1 = normal, 2 = o dobro).
@export_range(0.0, 3.0, 0.05) var balanco_geral: float = 1.0
## Quanto suavizar a aceleração medida (evita tremedeira). 0 = nada, 0.9 = muito.
@export_range(0.0, 0.95, 0.05) var suavizar_aceleracao: float = 0.4

@export_group("Ossos com mola (física real)")
## Se o modelo tiver os ossos extras (Tail_01, Ear_L, Hair_*_01, Breast_L...),
## cria um SpringBoneSimulator3D para eles e DESLIGA o balanço do shader nessas
## regiões (para não balançar dobrado). Regiões sem osso continuam no shader.
@export var usar_ossos_com_mola: bool = true
## Força que puxa cada parte de volta (maior = mais dura; aqui bem mole para
## o balanço aparecer). Depois o "freio" (arrasto: maior = para de balançar
## mais cedo) e a gravidade (puxa para baixo).
@export_range(0.01, 10.0, 0.01) var mola_cauda_rigidez: float = 0.2
@export_range(0.0, 1.0, 0.01) var mola_cauda_arrasto: float = 0.15
@export_range(0.0, 3.0, 0.05) var mola_cauda_gravidade: float = 0.3
@export_range(0.01, 10.0, 0.01) var mola_orelhas_rigidez: float = 0.35
@export_range(0.0, 1.0, 0.01) var mola_orelhas_arrasto: float = 0.15
@export_range(0.01, 10.0, 0.01) var mola_cabelo_rigidez: float = 0.35
@export_range(0.0, 1.0, 0.01) var mola_cabelo_arrasto: float = 0.1
@export_range(0.0, 3.0, 0.05) var mola_cabelo_gravidade: float = 0.0
## Só usada em personagem "adulta" (quando "Seios gelatina" está desligado).
@export_range(0.01, 10.0, 0.01) var mola_seios_rigidez: float = 3.0
@export_range(0.0, 1.0, 0.01) var mola_seios_arrasto: float = 0.25
@export_range(0.01, 0.5, 0.01) var mola_seios_comprimento: float = 0.06
## Seios (só adulta) com a MolaGelatina: balançam e vão e voltam algumas
## vezes depois de um pulo, parada ou virada.
@export var seios_gelatina: bool = true
## Balanços por segundo (menor = mais mole e lento).
@export_range(0.5, 8.0, 0.1) var gelatina_frequencia: float = 3.2
## 0 = não para de balançar, 1 = não balança.
@export_range(0.01, 1.0, 0.01) var gelatina_amortecimento: float = 0.12
## Ângulo máximo do balanço (graus).
@export_range(1.0, 45.0, 0.5) var gelatina_angulo_maximo: float = 28.0
## Comprimento da ponta extra de cada cadeia (o "braço de alavanca" da mola).
@export_range(0.01, 0.5, 0.01) var mola_comprimento_ponta: float = 0.15

@export_group("Animação procedural (sem Pose-T)")
## Cria um AnimacaoProcedural no esqueleto: braços abaixados, respiração,
## passos ao andar/correr e pernas encolhidas no pulo.
@export var usar_animacao_procedural: bool = true

@export_group("Aparência do material")
## Limite de "metal". Pelo não é metal: valores altos deixam o modelo escuro/espelhado de dia.
@export_range(0.0, 1.0, 0.05) var metal_maximo: float = 0.1
## Rugosidade mínima (maior = menos brilho de plástico).
@export_range(0.0, 1.0, 0.05) var rugosidade_minima: float = 0.45
## Clareia (>1) ou escurece (<1) a textura.
@export_range(0.3, 2.0, 0.05) var brilho_textura: float = 1.0

# ---------------------------------------------------------------------
# CAUDA — mola mais mole e com bastante inércia (balança muito)
# ---------------------------------------------------------------------
@export_group("Cauda")
@export var cauda_ativa: bool = true
@export_range(0.0, 3.0, 0.05) var cauda_intensidade: float = 1.0
## Força da mola: maior = volta mais rápido e balança menos.
@export_range(1.0, 300.0, 1.0) var cauda_rigidez: float = 30.0
## "Freio": maior = para de balançar mais cedo.
@export_range(0.0, 40.0, 0.1) var cauda_amortecimento: float = 3.5
## Quanto a parte "fica para trás" quando o corpo acelera.
@export_range(0.0, 2.0, 0.01) var cauda_inercia: float = 0.25
## Deslocamento máximo da ponta.
@export_range(0.0, 0.5, 0.005) var cauda_limite: float = 0.12
## Balanço suave mesmo parada (de um lado para o outro).
@export_range(0.0, 0.2, 0.005) var cauda_balanco_parado: float = 0.02
@export_range(0.0, 4.0, 0.05) var cauda_frequencia_parado: float = 1.1
@export_subgroup("Posição da região")
@export var cauda_osso: String = "Hips"
@export var cauda_ancora: Vector3 = Vector3(0.0, -0.03, -0.08)
@export var cauda_eixo: Vector3 = Vector3(0.0, -0.15, -1.0)
@export var cauda_comprimento: float = 0.35
@export var cauda_raio: float = 0.45
@export_range(0.3, 4.0, 0.05) var cauda_curva: float = 1.6

# ---------------------------------------------------------------------
# ORELHAS — mola firme, tremidinha rápida
# ---------------------------------------------------------------------
@export_group("Orelhas")
@export var orelhas_ativa: bool = true
@export_range(0.0, 3.0, 0.05) var orelhas_intensidade: float = 1.0
@export_range(1.0, 300.0, 1.0) var orelhas_rigidez: float = 80.0
@export_range(0.0, 40.0, 0.1) var orelhas_amortecimento: float = 6.0
@export_range(0.0, 2.0, 0.01) var orelhas_inercia: float = 0.12
@export_range(0.0, 0.5, 0.005) var orelhas_limite: float = 0.03
@export_subgroup("Posição da região")
@export var orelhas_osso: String = "Head"
## O topo da cabeça fica ~0,1 acima do osso Head nesses modelos.
@export var orelhas_ancora: Vector3 = Vector3(0.0, 0.09, 0.0)
@export var orelhas_eixo: Vector3 = Vector3(0.0, 1.0, 0.0)
@export var orelhas_comprimento: float = 0.1
@export var orelhas_raio: float = 0.16
@export_range(0.3, 4.0, 0.05) var orelhas_curva: float = 1.5

# ---------------------------------------------------------------------
# CABELO — meio-termo, cai para baixo/para trás da cabeça
# ---------------------------------------------------------------------
@export_group("Cabelo")
@export var cabelo_ativa: bool = true
@export_range(0.0, 3.0, 0.05) var cabelo_intensidade: float = 1.0
@export_range(1.0, 300.0, 1.0) var cabelo_rigidez: float = 45.0
@export_range(0.0, 40.0, 0.1) var cabelo_amortecimento: float = 4.5
@export_range(0.0, 2.0, 0.01) var cabelo_inercia: float = 0.15
@export_range(0.0, 0.5, 0.005) var cabelo_limite: float = 0.05
@export_subgroup("Posição da região")
@export var cabelo_osso: String = "Head"
@export var cabelo_ancora: Vector3 = Vector3(0.0, 0.03, -0.05)
@export var cabelo_eixo: Vector3 = Vector3(0.0, -1.0, -0.25)
@export var cabelo_comprimento: float = 0.22
@export var cabelo_raio: float = 0.2
@export_range(0.3, 4.0, 0.05) var cabelo_curva: float = 1.2

# ---------------------------------------------------------------------
# SEIOS — SÓ para personagem "adulta" (a mãe). Balanço curto e contido,
# quase só na vertical. Em adolescentes e crianças é sempre ignorado.
# ---------------------------------------------------------------------
@export_group("Seios (somente adulta)")
@export var seios_ativa: bool = true
@export_range(0.0, 3.0, 0.05) var seios_intensidade: float = 1.0
@export_range(1.0, 300.0, 1.0) var seios_rigidez: float = 70.0
@export_range(0.0, 40.0, 0.1) var seios_amortecimento: float = 5.0
@export_range(0.0, 2.0, 0.01) var seios_inercia: float = 0.07
@export_range(0.0, 0.5, 0.005) var seios_limite: float = 0.015
## Em quais direções pode balançar (X = lados, Y = cima/baixo, Z = frente/trás).
@export var seios_eixos_livres: Vector3 = Vector3(0.25, 1.0, 0.4)
@export_subgroup("Posição da região")
@export var seios_osso: String = "Spine2"
@export var seios_ancora: Vector3 = Vector3(0.0, 0.02, 0.03)
@export var seios_eixo: Vector3 = Vector3(0.0, 0.0, 1.0)
@export var seios_comprimento: float = 0.08
@export var seios_raio: float = 0.1
@export_range(0.3, 4.0, 0.05) var seios_curva: float = 1.0

# ---------- estado interno ----------
var _esqueleto: Skeleton3D = null
var _ossos: Array[int] = []                 # índice do osso de cada parte (-1 = não achou)
var _malhas: Array[MeshInstance3D] = []
var _materiais: Array = []                  # para cada malha: Array de ShaderMaterial
var _posicao_mola: Array[Vector3] = []      # deslocamento atual de cada parte (espaço do modelo)
var _velocidade_mola: Array[Vector3] = []
var _pos_anterior := Vector3.ZERO
var _vel_anterior := Vector3.ZERO
var _aceleracao := Vector3.ZERO
var _tempo := 0.0
var _pronto := false


func _ready() -> void:
	if modelo == null:
		modelo = get_parent() as Node3D
	if modelo == null:
		push_warning("FisicaSecundaria: arraste o modelo para o campo 'Modelo' no Inspetor.")
		return
	_esqueleto = _achar_esqueleto(modelo)
	if _esqueleto == null:
		push_warning("FisicaSecundaria: não achei um Skeleton3D dentro de '%s'." % modelo.name)
	for parte in PARTES:
		_ossos.append(_achar_osso(str(get(parte + "_osso"))))
		_posicao_mola.append(Vector3.ZERO)
		_velocidade_mola.append(Vector3.ZERO)
	# A animação entra ANTES das molas: as molas reagem ao corpo já animado.
	if usar_animacao_procedural and _esqueleto:
		animacao = AnimacaoProcedural.new()
		animacao.name = "AnimacaoProcedural"
		animacao.esqueleto = _esqueleto
		for chave in ajustes_animacao:   # ex.: passada de bonecos pequenos
			animacao.set(chave, ajustes_animacao[chave])
		add_child(animacao)   # ele cria o AnimationPlayer ao lado do esqueleto
	if usar_ossos_com_mola and _esqueleto:
		_criar_molas_dos_ossos()
	_preparar_materiais()
	_pos_anterior = modelo.global_position
	_pronto = not _malhas.is_empty()


## Tinge o modelo com uma cor (ex.: a cor do pelo da variação do filhote).
## forca: 0 = textura original, 1 = totalmente tingido.
func definir_tom(cor: Color, forca: float) -> void:
	for lista in _materiais:
		for mat in lista:
			(mat as ShaderMaterial).set_shader_parameter("tom_pelo", cor)
			(mat as ShaderMaterial).set_shader_parameter("forca_tom", forca)


func _process(delta: float) -> void:
	if not _pronto or delta <= 0.0:
		return
	var visivel := modelo.is_visible_in_tree()
	if animacao:
		animacao.ativo = visivel
		if visivel and not _estava_visivel:
			animacao.reiniciar()
	if molas:
		molas.active = visivel
		if visivel and not _estava_visivel:
			_quadros_para_reiniciar = 3   # acabou de aparecer (troca de fase)
		if _quadros_para_reiniciar > 0:
			_quadros_para_reiniciar -= 1
			molas.reset()
	_estava_visivel = visivel
	if not visivel:
		_pos_anterior = modelo.global_position   # modelo escondido (ex.: troca de fase): não calcula nada
		return
	_tempo += delta

	# 1) Velocidade e aceleração do personagem (no mundo)
	var vel := (modelo.global_position - _pos_anterior) / delta
	_pos_anterior = modelo.global_position
	if vel.length() > 25.0:
		# Teletransporte (carregou o save, desmaiou e voltou para a toca...): não "chicoteia"
		_reiniciar_molas()
		reiniciar_molas_dos_ossos()
		if animacao:
			animacao.reiniciar()
		_vel_anterior = Vector3.ZERO
		return
	var acel_medida := (vel - _vel_anterior) / delta
	_vel_anterior = vel
	_aceleracao = _aceleracao.lerp(acel_medida, 1.0 - suavizar_aceleracao)

	# 2) Passa a aceleração para o "ponto de vista" do modelo (frente/trás/lados dele)
	var acel_local: Vector3 = modelo.global_basis.inverse() * _aceleracao

	# 3) Atualiza a mola de cada parte (2 passos menores = mais estável)
	var passo := minf(delta, 1.0 / 30.0) / 2.0
	for i in PARTES.size():
		var parte: String = PARTES[i]
		if not _parte_ligada(parte):
			_posicao_mola[i] = Vector3.ZERO
			_velocidade_mola[i] = Vector3.ZERO
			continue
		var rigidez: float = get(parte + "_rigidez")
		var amortecimento: float = get(parte + "_amortecimento")
		var inercia: float = get(parte + "_inercia")
		var limite: float = get(parte + "_limite")
		var livres: Vector3 = _valor(parte, "eixos_livres", Vector3.ONE)
		var p := _posicao_mola[i]
		var v := _velocidade_mola[i]
		for _sub in 2:
			# Mola: puxa de volta para o centro; freio: segura a velocidade;
			# inércia: o corpo acelerou -> a parte é "empurrada" para o lado contrário
			var forca := -rigidez * p - amortecimento * v - acel_local * inercia
			v += forca * passo
			p += v * passo
		p *= livres
		if p.length() > limite:
			p = p.normalized() * limite
			v *= 0.5
		_posicao_mola[i] = p
		_velocidade_mola[i] = v

	# 4) Manda tudo para o shader de cada malha
	for m in _malhas.size():
		_enviar_para_shader(_malhas[m], _materiais[m])


# ---------------------------------------------------------------------
# Envio para o shader (convertendo do espaço do MODELO para o da MALHA)
# ---------------------------------------------------------------------
func _enviar_para_shader(malha: MeshInstance3D, materiais: Array) -> void:
	var modelo_para_malha: Transform3D = malha.global_transform.affine_inverse() * modelo.global_transform
	var base: Basis = modelo_para_malha.basis
	var escala := (base * Vector3.RIGHT).length()   # quanto 1 unidade do modelo vale na malha

	var ancoras := PackedVector3Array()
	var eixos := PackedVector3Array()
	var deslocamentos := PackedVector3Array()
	var comprimentos := PackedFloat32Array()
	var raios := PackedFloat32Array()
	var curvas := PackedFloat32Array()

	for i in PARTES.size():
		var parte: String = PARTES[i]
		if not _parte_ligada(parte):
			ancoras.append(Vector3.ZERO)
			eixos.append(Vector3.UP)
			deslocamentos.append(Vector3.ZERO)
			comprimentos.append(1.0)
			raios.append(0.0)   # raio 0 = região desligada no shader
			curvas.append(1.0)
			continue

		# Onde fica a base da região: posição do osso + o ajuste "âncora"
		var ponto_osso_modelo := Vector3.ZERO
		if _esqueleto and _ossos[i] >= 0:
			var osso_mundo: Vector3 = _esqueleto.global_transform * _esqueleto.get_bone_global_pose(_ossos[i]).origin
			ponto_osso_modelo = modelo.global_transform.affine_inverse() * osso_mundo
		var ajuste_ancora: Vector3 = get(parte + "_ancora")
		var ancora_modelo: Vector3 = ponto_osso_modelo + ajuste_ancora

		# Deslocamento final = mola + balanço parado, vezes as intensidades
		var desloc: Vector3 = _posicao_mola[i]
		var amplitude_parado: float = _valor(parte, "balanco_parado", 0.0)
		if amplitude_parado > 0.0:
			var freq: float = _valor(parte, "frequencia_parado", 1.0)
			desloc += Vector3(sin(_tempo * freq * TAU) * amplitude_parado, 0.0, 0.0)
		desloc *= float(get(parte + "_intensidade")) * balanco_geral

		var eixo_modelo: Vector3 = get(parte + "_eixo")
		ancoras.append(modelo_para_malha * ancora_modelo)
		eixos.append((base * eixo_modelo).normalized())
		deslocamentos.append(base * desloc)
		comprimentos.append(float(get(parte + "_comprimento")) * escala)
		raios.append(float(get(parte + "_raio")) * escala)
		curvas.append(float(get(parte + "_curva")))

	for mat in materiais:
		var sm := mat as ShaderMaterial
		sm.set_shader_parameter("ancora", ancoras)
		sm.set_shader_parameter("eixo", eixos)
		sm.set_shader_parameter("deslocamento", deslocamentos)
		sm.set_shader_parameter("comprimento", comprimentos)
		sm.set_shader_parameter("raio", raios)
		sm.set_shader_parameter("curva", curvas)
		sm.set_shader_parameter("mostrar_regioes", mostrar_regioes)
		sm.set_shader_parameter("deformar", molas == null)


# ---------------------------------------------------------------------
# Preparação
# ---------------------------------------------------------------------

## Troca o material de cada malha do modelo pelo nosso shader, copiando
## textura, cor, normal, rugosidade e metal do material original.
func _preparar_materiais() -> void:
	for no in modelo.find_children("*", "MeshInstance3D", true, false):
		var malha := no as MeshInstance3D
		if malha.mesh == null:
			continue
		var lista: Array = []
		for s in malha.mesh.get_surface_count():
			var original := malha.get_active_material(s)
			var novo := ShaderMaterial.new()
			novo.shader = SHADER
			if original is BaseMaterial3D:
				var b := original as BaseMaterial3D
				novo.set_shader_parameter("cor_albedo", b.albedo_color)
				if b.albedo_texture:
					novo.set_shader_parameter("textura_albedo", b.albedo_texture)
					novo.set_shader_parameter("usar_textura", true)
				if b.normal_enabled and b.normal_texture:
					novo.set_shader_parameter("textura_normal", b.normal_texture)
					novo.set_shader_parameter("usar_normal", true)
					novo.set_shader_parameter("forca_normal", b.normal_scale)
				novo.set_shader_parameter("rugosidade", b.roughness)
				novo.set_shader_parameter("metalico", b.metallic)
				# Textura de metal/rugosidade do Tripo (a mesma imagem serve para os dois)
				var textura_rm: Texture2D = b.roughness_texture if b.roughness_texture else b.metallic_texture
				if textura_rm:
					novo.set_shader_parameter("textura_rm", textura_rm)
					novo.set_shader_parameter("usar_rm", true)
			novo.set_shader_parameter("metal_maximo", metal_maximo)
			novo.set_shader_parameter("rugosidade_minima", rugosidade_minima)
			novo.set_shader_parameter("brilho_textura", brilho_textura)
			# Com ossos com mola, o shader não desloca vértice nenhum (corpo e
			# pernas ficam só com a pele do esqueleto; o balanço é dos ossos).
			novo.set_shader_parameter("deformar", molas == null)
			malha.set_surface_override_material(s, novo)
			lista.append(novo)
		malha.extra_cull_margin = 0.5   # os vértices saem um pouco do lugar: não sumir da câmera
		_malhas.append(malha)
		_materiais.append(lista)


## Física real: um SpringBoneSimulator3D dentro do esqueleto, com uma
## "cadeia" para cada grupo de ossos extras que o modelo tiver.
## Cada região que ganhou osso sai do shader (ex.: cauda_ativa = false).
var molas: SpringBoneSimulator3D = null
## Valores para a AnimacaoProcedural antes de ela gerar as animações
## (ex.: {"passo_andando": 34.0}). Use antes de pôr o nó na cena.
var ajustes_animacao: Dictionary = {}
var animacao: AnimacaoProcedural = null
var _quadros_para_reiniciar := 3
var _estava_visivel := false

func _criar_molas_dos_ossos() -> void:
	# [região do shader, osso raiz, osso da ponta, rigidez, arrasto, gravidade]
	var cadeias := [
		["cauda", "Tail_01", "Tail_03", mola_cauda_rigidez, mola_cauda_arrasto, mola_cauda_gravidade],
		["cauda", "TailB_01", "TailB_03", mola_cauda_rigidez, mola_cauda_arrasto, mola_cauda_gravidade],
		["cauda", "TailC_01", "TailC_03", mola_cauda_rigidez, mola_cauda_arrasto, mola_cauda_gravidade],
		["orelhas", "Ear_L", "Ear_L", mola_orelhas_rigidez, mola_orelhas_arrasto, 0.0],
		["orelhas", "Ear_R", "Ear_R", mola_orelhas_rigidez, mola_orelhas_arrasto, 0.0],
		["cabelo", "Hair_L_01", "Hair_L_02", mola_cabelo_rigidez, mola_cabelo_arrasto, mola_cabelo_gravidade],
		["cabelo", "Hair_R_01", "Hair_R_02", mola_cabelo_rigidez, mola_cabelo_arrasto, mola_cabelo_gravidade],
		["cabelo", "Hair_Back_01", "Hair_Back_02", mola_cabelo_rigidez, mola_cabelo_arrasto, mola_cabelo_gravidade],
	]
	if tipo_personagem == "adulta" and not seios_gelatina:   # nunca em adolescentes ou crianças
		cadeias.append(["seios", "Breast_L", "Breast_L", mola_seios_rigidez, mola_seios_arrasto, 0.0])
		cadeias.append(["seios", "Breast_R", "Breast_R", mola_seios_rigidez, mola_seios_arrasto, 0.0])

	var validas := []
	for c in cadeias:
		if _esqueleto.find_bone(c[1]) >= 0 and _esqueleto.find_bone(c[2]) >= 0:
			validas.append(c)
	if validas.is_empty():
		# Modelo de outra origem: procura cadeias pelo NOME dos ossos
		validas = _cadeias_pelo_nome()
	if validas.is_empty():
		return   # modelo sem ossos extras: fica tudo no shader

	molas = SpringBoneSimulator3D.new()
	molas.name = "MolasDosOssos"
	molas.set_setting_count(validas.size())
	for i in validas.size():
		var c: Array = validas[i]
		molas.set_root_bone_name(i, c[1])
		molas.set_end_bone_name(i, c[2])
		# A ponta do último osso também balança (senão um osso sozinho não teria o que mover)
		molas.set_extend_end_bone(i, true)
		# Ossos vindos do Blender apontam para o seu +Y local.
		molas.set_end_bone_direction(i, SkeletonModifier3D.BONE_DIRECTION_PLUS_Y)
		molas.set_end_bone_length(i, mola_seios_comprimento if c[0] == "seios" else mola_comprimento_ponta)
		molas.set_stiffness(i, c[3])
		molas.set_drag(i, c[4])
		molas.set_gravity(i, c[5])
		molas.set_radius(i, 0.01)
		set(str(c[0]) + "_ativa", false)   # tira essa região do shader
	_esqueleto.add_child(molas)   # roda depois do AnimationPlayer: balança sobre o corpo animado
	_criar_gelatina()


## Seios da adulta com a MolaGelatina (balanço que vai e volta).
var gelatina: MolaGelatina = null

func _criar_gelatina() -> void:
	if tipo_personagem != "adulta" or not seios_gelatina:
		return   # nunca em adolescentes ou crianças
	if _esqueleto.find_bone("Breast_L") < 0 or _esqueleto.find_bone("Breast_R") < 0:
		return
	gelatina = MolaGelatina.new()
	gelatina.name = "MolaGelatina"
	gelatina.ossos = PackedStringArray(["Breast_L", "Breast_R"])
	gelatina.frequencia = gelatina_frequencia
	gelatina.amortecimento = gelatina_amortecimento
	gelatina.angulo_maximo = gelatina_angulo_maximo
	seios_ativa = false   # tira a região do shader
	_esqueleto.add_child(gelatina)


## Para .glb que não passaram pelo ossos_secundarios.py: acha cadeias de
## cauda, orelhas e cabelo pelo nome dos ossos. Cada cadeia começa no osso
## cujo pai NÃO tem a palavra e segue pelo primeiro filho que também tem.
## Seios só entram em personagem "adulta".
const PALAVRAS_REGIAO := {
	"cauda": "tail|shippo|cola",
	"orelhas": "(^|[^a-z])ear([^a-z]|$)|mimi|oreja",
	"cabelo": "hair|kami|pelo|cabello",
	"seios": "breast|bust|oppai|pecho",
}

func _cadeias_pelo_nome() -> Array:
	var resultado := []
	# Rigs do Blender (Rigify) têm cópias ORG-/MCH-; os que deformam são os DEF-
	var tem_def := false
	for b in _esqueleto.get_bone_count():
		if _esqueleto.get_bone_name(b).begins_with("DEF-"):
			tem_def = true
			break
	var rigidez := {"cauda": mola_cauda_rigidez, "orelhas": mola_orelhas_rigidez, "cabelo": mola_cabelo_rigidez, "seios": mola_seios_rigidez}
	var arrasto := {"cauda": mola_cauda_arrasto, "orelhas": mola_orelhas_arrasto, "cabelo": mola_cabelo_arrasto, "seios": mola_seios_arrasto}
	var gravidade := {"cauda": mola_cauda_gravidade, "orelhas": 0.0, "cabelo": mola_cabelo_gravidade, "seios": 0.0}
	for regiao in PALAVRAS_REGIAO:
		if regiao == "seios" and tipo_personagem != "adulta":
			continue
		var re := RegEx.create_from_string("(?i)" + str(PALAVRAS_REGIAO[regiao]))
		var bate := func(osso: int) -> bool:
			if osso < 0:
				return false
			var n := _esqueleto.get_bone_name(osso)
			if tem_def and not n.begins_with("DEF-"):
				return false
			return re.search(n) != null
		for b in _esqueleto.get_bone_count():
			if not bate.call(b) or bate.call(_esqueleto.get_bone_parent(b)):
				continue
			# desce pela cadeia
			var fim := b
			var guarda := 0
			while guarda < 32:
				guarda += 1
				var prox := -1
				for filho in _esqueleto.get_bone_children(fim):
					if bate.call(filho):
						prox = filho
						break
				if prox < 0:
					break
				fim = prox
			resultado.append([regiao, _esqueleto.get_bone_name(b), _esqueleto.get_bone_name(fim), rigidez[regiao], arrasto[regiao], gravidade[regiao]])
			if resultado.size() >= 24:
				return resultado
	return resultado


## Põe os ossos de volta no lugar, parados (início, teleporte, troca de modelo).
func reiniciar_molas_dos_ossos() -> void:
	if molas:
		molas.reset()
	if gelatina:
		gelatina.reiniciar()


func _achar_esqueleto(raiz: Node) -> Skeleton3D:
	var achados := raiz.find_children("*", "Skeleton3D", true, false)
	return achados[0] as Skeleton3D if not achados.is_empty() else null


## Acha o osso pelo nome. Aceita "Hips", "mixamorig:Hips" ou "mixamorig_Hips".
func _achar_osso(nome: String) -> int:
	if _esqueleto == null or nome == "":
		return -1
	var indice := _esqueleto.find_bone(nome)
	if indice >= 0:
		return indice
	for b in _esqueleto.get_bone_count():
		var n := _esqueleto.get_bone_name(b)
		if n.ends_with(":" + nome) or n.ends_with("_" + nome):
			return b
	push_warning("FisicaSecundaria: osso '%s' não encontrado; a região vai ficar presa no centro do modelo." % nome)
	return -1


func _parte_ligada(parte: String) -> bool:
	if parte == "seios" and tipo_personagem != "adulta":
		return false   # nunca em adolescentes ou crianças
	return bool(get(parte + "_ativa"))


## Lê "<parte>_<campo>" se existir; senão devolve o padrão.
func _valor(parte: String, campo: String, padrao: Variant) -> Variant:
	var v: Variant = get(parte + "_" + campo)
	return padrao if v == null else v


func _reiniciar_molas() -> void:
	for i in PARTES.size():
		_posicao_mola[i] = Vector3.ZERO
		_velocidade_mola[i] = Vector3.ZERO
	_aceleracao = Vector3.ZERO

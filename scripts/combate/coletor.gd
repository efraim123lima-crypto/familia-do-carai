# =====================================================================
# Coletor.gd  —  Espírito invocado pelo dom "Invocar Coletores"
# ---------------------------------------------------------------------
# Criado por código (Coletor.new()) pelo filhote.
# Um espiritozinho explorador (modelo espirito_coletor.glb, com esqueleto,
# bem pequeno) com um brilho dourado. Ele ANDA pelo chão e:
#   1) vai até uma fonte de recurso, desviando de obstáculos (Caminhante)
#   2) trabalha um tempo (cada recurso tem o seu jeito):
#        frutinha -> colhe no arbusto            (gesto "colher")
#        graveto  -> corta a árvore seca e depois
#                    pega os gravetos no chão     ("cortar" + "pegar")
#        pedra / cristal -> agacha e pega do chão ("pegar")
#   3) leva o item na mão até o ESTOQUE da toca (Módulo 14) e entrega
#   4) some
# =====================================================================
class_name Coletor
extends Node3D

const MODELO := "res://assets/modelos/espiritos/espirito_coletor.glb"
## Altura do espírito em metros (os filhotes pequenos têm ~0,7 m).
const ALTURA := 0.32
## Etapas de trabalho de cada recurso: [gesto, segundos].
const TRABALHO := {
	"fruta":   [["colher", 2.5]],
	"graveto": [["cortar", 3.0], ["pegar", 1.4]],
	"pedra":   [["pegar", 2.5]],
	"cristal": [["pegar", 3.0]],
}

var dono: Node3D = null      # o filhote que invocou
var fonte: Node3D = null     # de onde vai colher
var velocidade: float = 0.8   # andando (m/s) — perninhas curtas, mas apressadas
var _carregando := ""        # id do recurso que está levando ("" = mãos vazias)
var _vida_util := 150.0   # dá tempo de ir ao bosque e voltar à toca
var _estado := "indo"        # indo, trabalhando, voltando
var _etapas: Array = []      # etapas de trabalho que faltam
var _tempo_etapa := 0.0
var _visual: Node3D = null
var _fisica: FisicaSecundaria = null
var _item: Node3D = null     # o que ele leva na mão
var _caminho: Caminhante = null   # desvia de obstáculos (malha de navegação)


func _ready() -> void:
	_caminho = Caminhante.criar(self, 0.2)
	var cor := Color(1.0, 0.85, 0.3)
	_visual = Node3D.new()
	add_child(_visual)
	var cena: PackedScene = load(MODELO) if ResourceLoader.exists(MODELO) else null
	if cena:
		var modelo := cena.instantiate() as Node3D
		modelo.name = "Modelo"
		_visual.add_child(modelo)
		# o .glb olha para +Z e tem 0,545 m: gira para olhar para -Z e diminui
		modelo.transform = Transform3D(Basis(Vector3.UP, PI) * (ALTURA / 0.545), Vector3.ZERO)
		# animação procedural (andar, parado, gestos de trabalho)
		_fisica = FisicaSecundaria.new()
		_fisica.name = "Fisica"
		_fisica.modelo = modelo
		_fisica.tipo_personagem = "crianca"
		# passada de perninha curta: passos rápidos e largos, sem "correr"
		_fisica.ajustes_animacao = {"passo_andando": 34.0, "duracao_passada_andando": 0.6, "correr_acima_de": 9.0}
		add_child(_fisica)
	else:
		# sem o modelo: a luzinha antiga
		var esfera := SphereMesh.new()
		esfera.radius = 0.12
		esfera.height = 0.24
		var mat := StandardMaterial3D.new()
		mat.albedo_color = cor
		mat.emission_enabled = true
		mat.emission = cor
		mat.emission_energy_multiplier = 2.5
		var malha := MeshInstance3D.new()
		malha.mesh = esfera
		malha.material_override = mat
		malha.position.y = 0.3
		_visual.add_child(malha)
	var luz := OmniLight3D.new()
	luz.light_color = cor
	luz.light_energy = 0.5
	luz.omni_range = 1.0
	luz.position.y = ALTURA * 0.6
	add_child(luz)


func _process(delta: float) -> void:
	_vida_util -= delta
	if _vida_util <= 0.0 or not is_instance_valid(dono):
		queue_free()
		return

	match _estado:
		"indo":
			if not is_instance_valid(fonte) or not fonte.call("tem_recurso"):
				queue_free()   # alguém colheu antes
				return
			if _andar_ate(fonte.global_position, 0.75, delta):
				_etapas = TRABALHO.get(str(fonte.get("tipo")), [["pegar", 2.0]]).duplicate()
				_estado = "trabalhando"
				_proxima_etapa()
		"trabalhando":
			if is_instance_valid(fonte):
				_virar_para(fonte.global_position - global_position, delta)
			_tempo_etapa -= delta
			if _tempo_etapa <= 0.0:
				if not _etapas.is_empty():
					_proxima_etapa()
				else:
					_terminar_trabalho()
		"voltando":
			# Módulo 14: leva para o estoque da toca (sem estoque: entrega ao filhote)
			var estoque := EstoqueToca.mais_perto(get_tree(), global_position)
			var destino := estoque.global_position if estoque else dono.global_position
			if _andar_ate(destino, 1.0 if estoque else 0.6, delta):
				FamiliaManager.adicionar_recurso(_carregando, 1)
				queue_free()


## Anda no chão até perto do alvo. Devolve true quando chegou.
func _andar_ate(alvo: Vector3, perto: float, delta: float) -> bool:
	var falta := Vector3(alvo.x - global_position.x, 0.0, alvo.z - global_position.z)
	if falta.length() <= perto + 0.02:
		return true
	# vai pelo caminho da malha de navegação (contorna caixa, construções...)
	var ponto := _caminho.proximo_ponto(alvo) if _caminho else alvo
	var rumo := Vector3(ponto.x - global_position.x, 0.0, ponto.z - global_position.z)
	if rumo.length() < 0.01:
		rumo = falta
	var passo := rumo.normalized() * minf(velocidade * delta, falta.length() - perto)
	global_position += passo
	global_position.y = _altura_do_chao()
	_virar_para(rumo, delta)
	return false


func _proxima_etapa() -> void:
	var etapa: Array = _etapas.pop_front()
	_tempo_etapa = float(etapa[1])
	if _fisica and _fisica.animacao:
		_fisica.animacao.gesto(str(etapa[0]))


func _terminar_trabalho() -> void:
	if _fisica and _fisica.animacao:
		_fisica.animacao.parar_gesto()
	if not is_instance_valid(fonte) or fonte.call("colher", 1) <= 0:
		queue_free()
		return
	_carregando = str(fonte.get("tipo"))
	_mostrar_item(_carregando)
	_estado = "voltando"


## Gira suavemente para a direção (o modelo já está virado para -Z).
func _virar_para(direcao: Vector3, delta: float) -> void:
	if Vector2(direcao.x, direcao.z).length() < 0.01:
		return
	var angulo := atan2(-direcao.x, -direcao.z)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, angulo, 10.0 * delta)


## Altura do chão embaixo dele (raio para baixo); 0 se não achar.
func _altura_do_chao() -> float:
	var espaco := get_world_3d().direct_space_state
	var de := global_position + Vector3(0, 1.0, 0)
	var consulta := PhysicsRayQueryParameters3D.create(de, de + Vector3(0, -3.0, 0), 1)
	var ignorar: Array[RID] = []
	for no in [fonte, dono]:   # não sobe em cima do arbusto nem do filhote
		if is_instance_valid(no) and no is CollisionObject3D:
			ignorar.append((no as CollisionObject3D).get_rid())
	consulta.exclude = ignorar
	var hit := espaco.intersect_ray(consulta)
	return hit.position.y if hit else 0.0


## Um item pequeno na frente do peito, mostrando o que ele leva.
func _mostrar_item(tipo: String) -> void:
	var malha := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	match tipo:
		"fruta":
			var m := SphereMesh.new()
			m.radius = 0.035
			m.height = 0.07
			malha.mesh = m
			mat.albedo_color = Color(0.9, 0.1, 0.15)
		"graveto":
			var m := CylinderMesh.new()
			m.top_radius = 0.008
			m.bottom_radius = 0.01
			m.height = 0.16
			malha.mesh = m
			mat.albedo_color = Color(0.45, 0.3, 0.15)
			malha.rotation_degrees = Vector3(0, 0, 80)
		"pedra":
			var m := SphereMesh.new()
			m.radius = 0.035
			m.height = 0.055
			malha.mesh = m
			mat.albedo_color = Color(0.55, 0.55, 0.58)
		_:
			var m := PrismMesh.new()
			m.size = Vector3(0.04, 0.07, 0.04)
			malha.mesh = m
			mat.albedo_color = Color(0.5, 0.8, 1.0)
			mat.emission_enabled = true
			mat.emission = Color(0.4, 0.7, 1.0)
	malha.material_override = mat
	_item = Node3D.new()
	_item.add_child(malha)
	_item.position = Vector3(0, ALTURA * 0.5, -0.07)   # na frente do peito (frente = -Z)
	_visual.add_child(_item)

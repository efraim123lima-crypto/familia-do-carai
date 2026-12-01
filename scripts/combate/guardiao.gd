# =====================================================================
# Guardiao.gd  —  Minion invocado pelo dom "Invocar Guardiões"
# ---------------------------------------------------------------------
# É criado por código (Guardiao.new()) pelo filhote. Não precisa de cena.
# Um cavaleiro de armadura com dois machados (modelo guardiao.glb, com
# esqueleto). Ele ANDA pelo chão (desviando de obstáculos) até a Sombra mais próxima e dá golpes de
# machado (gesto "atacar"). Sem inimigos, fica perto do filhote.
# Some sozinho depois de "duracao" segundos.
#
# Também guarda uma função útil para todos os dons:
#   Guardiao.hostil_mais_perto(get_tree(), posicao, raio)
# =====================================================================
class_name Guardiao
extends Node3D

const MODELO := "res://assets/modelos/guardioes/guardiao.glb"
## Altura do guardião em metros (a mãe tem ~1,7 m).
const ALTURA := 1.5
## Altura do .glb (sem escala).
const ALTURA_MODELO := 1.9
## Distância para golpear (m) e tempo entre golpes (s).
const ALCANCE := 1.3
const RECARGA := 1.1
## Momento do golpe dentro da animação (s): quando o machado desce.
const MOMENTO_DO_GOLPE := 0.32

var dono: Node3D = null       # o filhote que invocou (o guardião volta para perto dele)
var dano: float = 4.0
var duracao: float = 20.0
var velocidade: float = 2.0   # andando (m/s)
var _recarga := 0.0
var _golpe_em := -1.0         # contagem até o machado acertar
var _alvo_golpe: Node3D = null
var _visual: Node3D = null
var _fisica: FisicaSecundaria = null
var _caminho: Caminhante = null   # desvia de obstáculos (malha de navegação)


func _ready() -> void:
	_caminho = Caminhante.criar(self, 0.5)
	var cor := Color(0.4, 0.8, 1.0)
	_visual = Node3D.new()
	add_child(_visual)
	var cena: PackedScene = load(MODELO) if ResourceLoader.exists(MODELO) else null
	if cena:
		var modelo := cena.instantiate() as Node3D
		modelo.name = "Modelo"
		_visual.add_child(modelo)
		# o .glb olha para +Z: gira para olhar para -Z e ajusta a altura
		modelo.transform = Transform3D(Basis(Vector3.UP, PI) * (ALTURA / ALTURA_MODELO), Vector3.ZERO)
		_fisica = FisicaSecundaria.new()
		_fisica.name = "Fisica"
		_fisica.modelo = modelo
		_fisica.tipo_personagem = "crianca"   # sem molas extras
		add_child(_fisica)
	else:
		_montar_visual_antigo(cor)
	var luz := OmniLight3D.new()   # brilho azul das runas (fica lindo à noite)
	luz.light_color = cor
	luz.omni_range = 2.5
	luz.light_energy = 0.8
	luz.position.y = ALTURA * 0.6
	add_child(luz)


func _process(delta: float) -> void:
	duracao -= delta
	if duracao <= 0.0:
		queue_free()
		return
	_recarga -= delta

	# o machado acerta no meio da animação
	if _golpe_em >= 0.0:
		_golpe_em -= delta
		if _golpe_em < 0.0 and is_instance_valid(_alvo_golpe) \
				and _distancia_plana(_alvo_golpe.global_position) < ALCANCE + 0.5:
			_alvo_golpe.call("receber_ataque", dano, global_position)
		return   # parado enquanto golpeia

	var alvo := Guardiao.hostil_mais_perto(get_tree(), global_position, 12.0)
	if alvo:
		if _distancia_plana(alvo.global_position) > ALCANCE:
			_andar_para(alvo.global_position, delta)
		else:
			_virar_para(alvo.global_position - global_position, delta)
			if _recarga <= 0.0:
				_golpear(alvo)
	elif is_instance_valid(dono):
		# sem inimigos: fica do lado do filhote
		if _distancia_plana(dono.global_position) > 1.6:
			_andar_para(dono.global_position, delta)


func _golpear(alvo: Node3D) -> void:
	_recarga = RECARGA
	_alvo_golpe = alvo
	_golpe_em = MOMENTO_DO_GOLPE
	if _fisica and _fisica.animacao:
		_fisica.animacao.gesto("atacar")
	else:
		_golpe_em = 0.0


func _andar_para(destino: Vector3, delta: float) -> void:
	var falta := Vector3(destino.x - global_position.x, 0.0, destino.z - global_position.z)
	if falta.length() < 0.01:
		return
	# vai pelo caminho da malha de navegação (contorna caixa, construções...)
	var ponto := _caminho.proximo_ponto(destino) if _caminho else destino
	var rumo := Vector3(ponto.x - global_position.x, 0.0, ponto.z - global_position.z)
	if rumo.length() < 0.01:
		rumo = falta
	global_position += rumo.normalized() * minf(velocidade * delta, falta.length())
	global_position.y = _altura_do_chao()
	_virar_para(rumo, delta)


func _distancia_plana(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


## Gira suavemente para a direção (o modelo já está virado para -Z).
func _virar_para(direcao: Vector3, delta: float) -> void:
	if Vector2(direcao.x, direcao.z).length() < 0.01:
		return
	var angulo := atan2(-direcao.x, -direcao.z)
	_visual.rotation.y = lerp_angle(_visual.rotation.y, angulo, 8.0 * delta)


## Altura do chão embaixo dele (raio para baixo); 0 se não achar.
func _altura_do_chao() -> float:
	var espaco := get_world_3d().direct_space_state
	var de := global_position + Vector3(0, 1.0, 0)
	var consulta := PhysicsRayQueryParameters3D.create(de, de + Vector3(0, -3.0, 0), 1)
	var ignorar: Array[RID] = []
	if is_instance_valid(dono) and dono is CollisionObject3D:
		ignorar.append((dono as CollisionObject3D).get_rid())
	for h in get_tree().get_nodes_in_group("hostil"):   # não sobe em cima das Sombras
		if h is CollisionObject3D:
			ignorar.append((h as CollisionObject3D).get_rid())
	consulta.exclude = ignorar
	var hit := espaco.intersect_ray(consulta)
	return hit.position.y if hit else 0.0


func _montar_visual_antigo(cor: Color) -> void:
	var esfera := SphereMesh.new()
	esfera.radius = 0.18
	esfera.height = 0.36
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cor
	mat.emission_enabled = true
	mat.emission = cor
	mat.emission_energy_multiplier = 2.5
	var malha := MeshInstance3D.new()
	malha.mesh = esfera
	malha.material_override = mat
	malha.position.y = 0.8
	_visual.add_child(malha)


## Procura a criatura hostil (grupo "hostil") mais perto de "ponto", até "raio" metros.
static func hostil_mais_perto(arvore: SceneTree, ponto: Vector3, raio: float) -> Node3D:
	var melhor: Node3D = null
	var menor := raio
	for no in arvore.get_nodes_in_group("hostil"):
		var h := no as Node3D
		if h == null:
			continue
		var d := ponto.distance_to(h.global_position)
		if d < menor:
			melhor = h
			menor = d
	return melhor

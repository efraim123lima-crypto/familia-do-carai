# =====================================================================
# Guardiao.gd  —  Minion invocado pelo dom "Invocar Guardiões"
# ---------------------------------------------------------------------
# É criado por código (Guardiao.new()) pelo filhote. Não precisa de cena.
# Uma bolinha de luz azul que voa até a Sombra mais próxima e ataca.
# Some sozinho depois de "duracao" segundos.
#
# Também guarda uma função útil para todos os dons:
#   Guardiao.hostil_mais_perto(get_tree(), posicao, raio)
# =====================================================================
class_name Guardiao
extends Node3D

var dono: Node3D = null       # o filhote que invocou (o guardião volta para perto dele)
var dano: float = 4.0
var duracao: float = 15.0
var velocidade: float = 4.5
var _recarga := 0.0
var _tempo := 0.0


func _ready() -> void:
	_montar_visual(Color(0.4, 0.8, 1.0))


func _process(delta: float) -> void:
	duracao -= delta
	_tempo += delta
	if duracao <= 0.0:
		queue_free()
		return
	_recarga -= delta

	var alvo := Guardiao.hostil_mais_perto(get_tree(), global_position, 12.0)
	var destino: Vector3
	if alvo:
		destino = alvo.global_position + Vector3(0, 0.6, 0)
	elif is_instance_valid(dono):
		# Sem inimigos: fica rodando em volta do dono
		destino = dono.global_position + Vector3(cos(_tempo * 2.0), 1.2, sin(_tempo * 2.0))
	else:
		destino = global_position

	global_position = global_position.move_toward(destino, velocidade * delta)

	if alvo and _recarga <= 0.0 and global_position.distance_to(destino) < 0.9:
		alvo.call("receber_ataque", dano, global_position)
		_recarga = 0.8


func _montar_visual(cor: Color) -> void:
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
	add_child(malha)
	var luz := OmniLight3D.new()   # brilha de verdade (fica lindo à noite)
	luz.light_color = cor
	luz.omni_range = 3.0
	luz.light_energy = 1.5
	add_child(luz)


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

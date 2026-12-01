# =====================================================================
# Caminhante.gd  —  Anda desviando de obstáculos pela malha de navegação
# ---------------------------------------------------------------------
# Para quem não tem Cérebro (espírito coletor, guardião...): cria um
# NavigationAgent3D no personagem e diz qual é o PRÓXIMO ponto do caminho
# até o destino, contornando a caixa, as construções etc. (tudo que está
# no grupo "navegacao" — ver scripts/mundo/navegacao.gd).
#
# Uso:
#   var cam := Caminhante.criar(self)
#   var ponto := cam.proximo_ponto(destino)   # ande na direção desse ponto
# =====================================================================
class_name Caminhante
extends RefCounted

var corpo: Node3D
var agente: NavigationAgent3D


static func criar(personagem: Node3D, raio := 0.35) -> Caminhante:
	var c := Caminhante.new()
	c.corpo = personagem
	c.agente = NavigationAgent3D.new()
	c.agente.name = "Agente"
	c.agente.path_desired_distance = 0.6
	c.agente.target_desired_distance = 0.6
	c.agente.radius = raio
	personagem.add_child(c.agente)
	return c


## Próximo ponto do caminho até "destino". Sem malha pronta (ou sem
## caminho possível) devolve o próprio destino: anda reto, como antes.
func proximo_ponto(destino: Vector3) -> Vector3:
	if not is_instance_valid(agente) or not agente.is_inside_tree():
		return destino
	# só pede caminho novo quando o destino muda de verdade
	if agente.target_position.distance_to(destino) > 0.25:
		agente.target_position = destino
	var mapa := agente.get_navigation_map()
	if not mapa.is_valid() or NavigationServer3D.map_get_iteration_id(mapa) == 0:
		return destino
	var pos := corpo.global_position
	# pedir o próximo ponto é o que faz o Godot calcular o caminho: vem primeiro
	var p := agente.get_next_path_position()
	var caminho := agente.get_current_navigation_path()
	if caminho.is_empty():
		return destino
	# a malha fica um pouco acima do chão: compara só no plano (x, z)
	var i := agente.get_current_navigation_path_index()
	while _plano(p - pos) < 0.3 and i + 1 < caminho.size():
		i += 1
		p = caminho[i]
	# o fim do caminho fica na borda da malha; se o destino está logo ali
	# (ex.: dentro de um arbusto), segue para o destino de verdade
	if i + 1 >= caminho.size() and _plano(p - pos) < 0.3:
		return destino
	return p


static func _plano(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()

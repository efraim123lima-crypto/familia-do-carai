# =====================================================================
# Coletor.gd  —  Minion invocado pelo dom "Invocar Coletores"
# ---------------------------------------------------------------------
# Criado por código (Coletor.new()) pelo filhote.
# Uma luzinha dourada que:
#   1) voa até uma fonte de recurso
#   2) colhe 1 recurso
#   3) volta até o filhote e entrega no estoque da família
#   4) some
# =====================================================================
class_name Coletor
extends Node3D

var dono: Node3D = null      # o filhote que invocou
var fonte: Node3D = null     # de onde vai colher
var velocidade: float = 3.5
var _carregando := ""        # id do recurso que está levando ("" = mãos vazias)
var _vida_util := 30.0


func _ready() -> void:
	var cor := Color(1.0, 0.85, 0.3)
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
	add_child(malha)
	var luz := OmniLight3D.new()
	luz.light_color = cor
	luz.omni_range = 2.0
	add_child(luz)


func _process(delta: float) -> void:
	_vida_util -= delta
	if _vida_util <= 0.0 or not is_instance_valid(dono):
		queue_free()
		return

	if _carregando == "":
		# Indo buscar
		if not is_instance_valid(fonte) or not fonte.call("tem_recurso"):
			queue_free()   # alguém colheu antes
			return
		var destino := fonte.global_position + Vector3(0, 0.8, 0)
		global_position = global_position.move_toward(destino, velocidade * delta)
		if global_position.distance_to(destino) < 0.4:
			if fonte.call("colher", 1) > 0:
				_carregando = fonte.get("tipo")
			else:
				queue_free()
	else:
		# Voltando para entregar
		var destino := dono.global_position + Vector3(0, 1.0, 0)
		global_position = global_position.move_toward(destino, velocidade * delta)
		if global_position.distance_to(destino) < 0.5:
			FamiliaManager.adicionar_recurso(_carregando, 1)
			queue_free()

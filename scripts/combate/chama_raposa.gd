# =====================================================================
# ChamaRaposa.gd  —  Bolinha de fogo do dom "Fogo de Raposa"
# ---------------------------------------------------------------------
# Criada por código (ChamaRaposa.new()) pelo filhote.
# Persegue o alvo, causa dano ao encostar e some. Some também
# depois de 3 segundos ou se o alvo desaparecer.
# =====================================================================
class_name ChamaRaposa
extends Node3D

var alvo: Node3D = null
var dano: float = 6.0
var velocidade: float = 9.0
var _vida_util := 3.0


func _ready() -> void:
	var cor := Color(1.0, 0.5, 0.1)
	var esfera := SphereMesh.new()
	esfera.radius = 0.12
	esfera.height = 0.24
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cor
	mat.emission_enabled = true
	mat.emission = cor
	mat.emission_energy_multiplier = 4.0
	var malha := MeshInstance3D.new()
	malha.mesh = esfera
	malha.material_override = mat
	add_child(malha)
	var luz := OmniLight3D.new()
	luz.light_color = cor
	luz.omni_range = 2.5
	add_child(luz)


func _process(delta: float) -> void:
	_vida_util -= delta
	if _vida_util <= 0.0 or not is_instance_valid(alvo):
		queue_free()
		return
	var destino := alvo.global_position + Vector3(0, 0.6, 0)
	global_position = global_position.move_toward(destino, velocidade * delta)
	if global_position.distance_to(destino) < 0.4:
		alvo.call("receber_ataque", dano, global_position)
		queue_free()

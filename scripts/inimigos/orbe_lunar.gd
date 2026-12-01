# =====================================================================
# OrbeLunar.gd  —  Esfera abissal da Sombra Anciã
# ---------------------------------------------------------------------
# Núcleo preto, aura violeta HDR, rastro de partículas e OmniLight3D.
# Persegue o alvo DEVAGAR por "duracao" segundos (dá para fugir!) e
# explode: no fim do tempo ou ao encostar em alguém da família.
# =====================================================================
class_name OrbeLunar
extends Node3D

var alvo: Node3D = null
var dano := 10.0
var chefe: Node = null
var vel := Vector3.ZERO
var duracao := 3.0
var velocidade := 3.2
var raio_explosao := 1.6
var _t := 0.0
var _foi := false
var _rastro: GPUParticles3D


func _ready() -> void:
	# núcleo preto (não soma luz: é um "buraco" no ar)
	var nucleo := MeshInstance3D.new()
	var esf := SphereMesh.new()
	esf.radius = 0.18
	esf.height = 0.36
	nucleo.mesh = esf
	var preto := StandardMaterial3D.new()
	preto.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	preto.albedo_color = Color(0.02, 0.0, 0.04)
	nucleo.material_override = preto
	add_child(nucleo)
	# aura violeta HDR (billboard, soma luz)
	var aura := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 1.1)
	aura.mesh = q
	var m := ChefeEfeitos.mat_brilho(Color(2.6, 0.8, 4.0), 1.0, true)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = ChefeEfeitos.textura_redonda(Color(1, 1, 1, 1), Color(1, 1, 1, 0))
	aura.material_override = m
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(aura)
	# rastro de partículas (fumaça roxa) no espaço do mundo
	_rastro = GPUParticles3D.new()
	_rastro.amount = 40
	_rastro.lifetime = 0.8
	_rastro.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.12
	pm.gravity = Vector3(0, 0.4, 0)
	pm.initial_velocity_min = 0.0
	pm.initial_velocity_max = 0.3
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	pm.color_ramp = ChefeEfeitos.rampa([Color(1.6, 0.5, 2.4, 0.8), Color(0.5, 0.15, 0.8, 0.4), Color(0.2, 0.1, 0.3, 0.0)], [0.0, 0.4, 1.0])
	_rastro.process_material = pm
	_rastro.draw_pass_1 = ChefeEfeitos.quad_particula(0.35, true)
	add_child(_rastro)
	var luz := OmniLight3D.new()
	luz.light_color = ChefeEfeitos.VIOLETA
	luz.light_energy = 2.5
	luz.omni_range = 4.0
	add_child(luz)


func _process(delta: float) -> void:
	if _foi:
		return
	_t += delta
	if is_instance_valid(alvo):
		var centro := alvo.global_position + Vector3(0, 0.8, 0)
		vel = vel.move_toward((centro - global_position).normalized() * velocidade, 4.0 * delta)
		if global_position.distance_to(centro) < 0.7:
			_explodir()
			return
	global_position += vel * delta
	if _t >= duracao:
		_explodir()


func _explodir() -> void:
	_foi = true
	var cena := get_parent()
	ChefeEfeitos.rajada(cena, global_position, 50, [Color(3.0, 1.2, 4.2, 1.0), Color(1.2, 0.2, 2.0, 0.8), Color(0.1, 0.0, 0.2, 0.0)],
			3.0, 7.0, -3.0, 0.09, 0.7)
	ChefeEfeitos.luz_rapida(cena, global_position, ChefeEfeitos.VIOLETA, 6.0, 6.0, 0.35)
	if chefe and is_instance_valid(chefe) and chefe.has_method("ferir_area"):
		chefe.ferir_area(global_position, raio_explosao, dano, 1.2)
	queue_free()

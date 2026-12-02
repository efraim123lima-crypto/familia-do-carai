# =====================================================================
# SombrasNoturnas.gd  —  Os inimigos só aparecem DE NOITE (Módulo 14)
# ---------------------------------------------------------------------
# Criado pelo MundoAberto. De noite (TimeManager.eh_noite: 19h às 5h):
#   - Sombras nascem pelo mundo, entre DIST_MIN e DIST_MAX metros do pai,
#     em terra firme, nunca na Área Segura nem perto de fogueiras;
#   - quanto mais dias passam, mais Sombras ao mesmo tempo (até max_noite).
# De dia nenhuma nasce (as Terras Sombrias também ficam vazias), e ao
# AMANHECER todas as Sombras se desfazem em fumaça (o chefe não: ele tem
# o seu próprio horário na Lua Cheia).
# =====================================================================
class_name SombrasNoturnas
extends Node

const CENA_SOMBRA := preload("res://cenas/inimigos/sombra.tscn")
const DIST_MIN := 26.0
const DIST_MAX := 48.0

@export var min_noite := 3
@export var max_noite := 8
@export var intervalo := 7.0

var _sombras: Array = []
var _relogio := 0.0
var _era_noite := false


func _process(delta: float) -> void:
	var noite := TimeManager.eh_noite()
	if _era_noite and not noite:
		amanhecer()
	_era_noite = noite
	if not noite:
		return
	_relogio += delta
	if _relogio < intervalo:
		return
	_relogio = 0.0
	_sombras = _sombras.filter(func(s): return is_instance_valid(s))
	var limite := mini(min_noite + floori(TimeManager.dia / 2.0), max_noite)
	if _sombras.size() < limite:
		_nascer()


func _nascer() -> void:
	var pai := get_tree().get_first_node_in_group("pai") as Node3D
	var terreno := get_tree().get_first_node_in_group("terreno")
	if pai == null or terreno == null:
		return
	for _t in 20:
		var ang := randf() * TAU
		var dist := randf_range(DIST_MIN, DIST_MAX)
		var p := pai.global_position + Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		var h: float = terreno.call("altura_em", p.x, p.z)
		if h < Terreno.NIVEL_MAR + 0.4 or terreno.call("eh_riacho", p.x, p.z):
			continue
		if _protegido(p):
			continue
		p.y = h + 0.5
		var s := CENA_SOMBRA.instantiate() as Node3D
		s.position = p   # ANTES de entrar na cena: ela guarda o ponto de origem no _ready
		get_tree().current_scene.add_child(s)
		_sombras.append(s)
		_fumaca(p)
		return


func _protegido(p: Vector3) -> bool:
	for z in get_tree().get_nodes_in_group("protecao"):
		if z.has_method("contem") and z.call("contem", p):
			return true
	return false


## Ao nascer do sol: todas as Sombras (menos o chefe) se desfazem.
func amanhecer() -> void:
	for no in get_tree().get_nodes_in_group("hostil"):
		if no.is_in_group("chefe") or not (no is Node3D):
			continue
		_fumaca((no as Node3D).global_position)
		var t := (no as Node3D).create_tween()
		t.tween_property(no, "scale", Vector3.ONE * 0.05, 0.8)
		t.tween_callback(no.queue_free)
	_sombras.clear()
	print("[Noite] Amanheceu: as Sombras se desfizeram.")


## Fumacinha roxa onde uma Sombra aparece ou some.
func _fumaca(p: Vector3) -> void:
	var fx := GPUParticles3D.new()
	fx.one_shot = true
	fx.amount = 24
	fx.lifetime = 1.2
	fx.explosiveness = 0.8
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 60.0
	m.initial_velocity_min = 0.6
	m.initial_velocity_max = 1.6
	m.gravity = Vector3(0, 0.4, 0)
	m.scale_min = 0.3
	m.scale_max = 0.7
	m.color = Color(0.35, 0.15, 0.5, 0.8)
	fx.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.6, 0.6)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	q.material = mat
	fx.draw_pass_1 = q
	fx.position = p + Vector3(0, 0.5, 0)
	get_tree().current_scene.add_child(fx)
	fx.emitting = true
	get_tree().create_timer(2.0).timeout.connect(fx.queue_free)

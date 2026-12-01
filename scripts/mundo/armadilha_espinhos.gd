# =====================================================================
# ArmadilhaEspinhos.gd  —  Armadilha das Terras Sombrias
# ---------------------------------------------------------------------
# Uma placa escura no chão com rachaduras roxas. Quando alguém da
# família pisa perto, os espinhos sobem (dano) e descem; recarrega em 3 s.
# =====================================================================
class_name ArmadilhaEspinhos
extends Node3D

@export var dano := 8.0
@export var raio := 0.9
var _recarga := 0.0
var _espinhos: Array[MeshInstance3D] = []
var _brilho: StandardMaterial3D


func _ready() -> void:
	add_to_group("armadilha")
	var base := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = raio
	d.bottom_radius = raio
	d.height = 0.05
	base.mesh = d
	_brilho = StandardMaterial3D.new()
	_brilho.albedo_color = Color(0.1, 0.06, 0.12)
	_brilho.emission_enabled = true
	_brilho.emission = Color(0.5, 0.1, 0.8)
	_brilho.emission_energy_multiplier = 0.6
	base.material_override = _brilho
	base.position.y = 0.025
	add_child(base)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.08, 0.04, 0.1)
	m.emission_enabled = true
	m.emission = Color(0.5, 0.15, 0.9)
	for i in 7:
		var e := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.09
		cone.height = 0.8
		cone.radial_segments = 5
		e.mesh = cone
		e.material_override = m
		var a := i * TAU / 7.0
		var r := 0.0 if i == 0 else raio * 0.55
		e.position = Vector3(cos(a) * r, -0.45, sin(a) * r)
		add_child(e)
		_espinhos.append(e)


func _process(delta: float) -> void:
	_recarga -= delta
	_brilho.emission_energy_multiplier = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 300.0)
	if _recarga > 0.0:
		return
	for no in get_tree().get_nodes_in_group("familia"):
		var membro := no as Node3D
		if membro and Vector2(membro.global_position.x - global_position.x, membro.global_position.z - global_position.z).length() < raio:
			_disparar()
			return


func _disparar() -> void:
	_recarga = 3.0
	for e in _espinhos:
		var tw := e.create_tween()
		tw.tween_property(e, "position:y", 0.35, 0.08)
		tw.tween_interval(0.6)
		tw.tween_property(e, "position:y", -0.45, 0.4)
	for no in get_tree().get_nodes_in_group("familia"):
		var membro := no as Node3D
		if membro and Vector2(membro.global_position.x - global_position.x, membro.global_position.z - global_position.z).length() < raio + 0.3:
			var v := membro.get_node_or_null("Vida") as Vida
			if v:
				v.receber_dano(dano)
	var som := get_node_or_null("/root/SomManager")
	if som:
		som.tocar_em("explosao", global_position, -10.0)

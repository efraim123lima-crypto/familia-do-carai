# =====================================================================
# EventoLuaCheia.gd  —  Chama e dispensa a chefe nas noites de lua cheia
# ---------------------------------------------------------------------
# Vai no nó "EventoLuaCheia" (Node) da cena do mundo.
#   - 18h do dia de lua cheia: avisa que hoje é noite de lua cheia
#   - 20h: a Sombra Anciã desperta no centro da Área Perigosa
#   - 05h: se ainda estiver viva, ela volta para as trevas (some)
# Dormir na cama durante a lua cheia "pula" a luta (mas sem recompensa!).
# =====================================================================
extends Node

const CENA_CHEFE := preload("res://cenas/inimigos/chefe_sombra.tscn")

@export var hora_aparecer: int = 20
@export var hora_ir_embora: int = 5

var _chefe: Node3D = null


func _ready() -> void:
	add_to_group("evento_lua_cheia")
	TimeManager.hora_passou.connect(_on_hora_passou)


func _on_hora_passou(dia: int, hora: int) -> void:
	if hora == 18 and TimeManager.eh_dia_de_lua_cheia(dia):
		FamiliaManager.avisar("Esta noite é de LUA CHEIA! Às %dh a Sombra Anciã desperta..." % hora_aparecer)

	if hora == hora_aparecer and TimeManager.eh_noite_de_lua_cheia() and not chefe_viva():
		invocar()

	if hora == hora_ir_embora and chefe_viva():
		FamiliaManager.avisar("Amanheceu... a Sombra Anciã voltou para as trevas.")
		_chefe.queue_free()
		_chefe = null


func chefe_viva() -> bool:
	return is_instance_valid(_chefe)


## Coloca a chefe no centro da Área Perigosa (a tecla U do HUD também chama, para testes).
func invocar() -> void:
	if chefe_viva():
		return
	var zona := get_tree().get_first_node_in_group("zona_perigosa") as Node3D
	var centro := zona.global_position if zona else Vector3(0, 0, -17)
	_chefe = CENA_CHEFE.instantiate() as Node3D
	get_tree().current_scene.add_child(_chefe)
	_chefe.global_position = centro + Vector3(0, 0.5, 0)

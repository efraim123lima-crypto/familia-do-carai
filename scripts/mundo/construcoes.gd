# =====================================================================
# Construcoes.gd  —  Coloca no mundo as construções da família
# ---------------------------------------------------------------------
# Vai no nó "Construcoes" (Node3D) da cena do mundo.
# Funciona igual ao spawner de filhotes:
#   - ao abrir a cena, recria tudo que está em FamiliaManager.construcoes
#     (é assim que as construções voltam depois de carregar um save)
#   - quando algo novo é construído, cria o objeto 3D na hora
# =====================================================================
extends Node3D

const CENA := preload("res://cenas/mundo/construcao.tscn")


func _ready() -> void:
	for dados in FamiliaManager.construcoes:
		_criar(dados)
	FamiliaManager.construcao_adicionada.connect(_criar)


func _criar(dados: Dictionary) -> void:
	var c = CENA.instantiate()   # sem ":=" para poder mudar "tipo"
	c.tipo = dados["tipo"]
	add_child(c)
	c.global_position = Vector3(float(dados["x"]), 0.0, float(dados["z"]))
	c.rotation.y = float(dados.get("giro", 0.0))

# =====================================================================
# Construcoes.gd  —  Coloca no mundo as construções da família
# ---------------------------------------------------------------------
# Vai no nó "Construcoes" (Node3D) da cena do mundo.
# Funciona igual ao spawner de filhotes:
#   - ao abrir a cena, recria tudo que está em FamiliaManager.construcoes
#     (é assim que as construções voltam depois de carregar um save)
#   - quando algo novo é construído, cria o objeto 3D na hora
#   - Módulo 14: quando uma construção sobe de nível ou é movida, atualiza;
#     quando é demolida, some.
# =====================================================================
extends Node3D

const CENA := preload("res://cenas/mundo/construcao.tscn")

var _por_id := {}     # id da construção -> nó 3D


func _ready() -> void:
	FamiliaManager.normalizar_construcoes()
	for dados in FamiliaManager.construcoes:
		_criar(dados)
	FamiliaManager.construcao_adicionada.connect(_criar)
	FamiliaManager.construcao_mudou.connect(_mudou)
	FamiliaManager.construcao_removida.connect(_removida)


func _criar(dados: Dictionary) -> void:
	var c = CENA.instantiate()   # sem ":=" para poder mudar "tipo"
	c.tipo = dados["tipo"]
	c.dados = dados
	add_child(c)
	c.global_position = Vector3(float(dados["x"]), 0.0, float(dados["z"]))
	c.rotation.y = float(dados.get("giro", 0.0))
	_por_id[int(dados["id"])] = c


func _mudou(dados: Dictionary) -> void:
	var c = _por_id.get(int(dados["id"]))
	if c and is_instance_valid(c):
		c.atualizar(dados)


func _removida(dados: Dictionary) -> void:
	var c = _por_id.get(int(dados["id"]))
	_por_id.erase(int(dados["id"]))
	if c and is_instance_valid(c):
		c.queue_free()

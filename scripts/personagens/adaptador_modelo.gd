# =====================================================================
# AdaptadorModelo.gd  —  Encaixa um modelo .glb num personagem antigo
# ---------------------------------------------------------------------
# Vai num nó "AdaptadorModelo" (Node) dentro da mãe ou do filhote.
# Esconde o boneco antigo de formas simples (Corpo, Cabeca, Orelhas...)
# quando o personagem tem um modelo .glb — os nós continuam lá; desmarque
# "esconder_formas_antigas" para vê-los de novo.
# =====================================================================
class_name AdaptadorModelo
extends Node

## Os modelos .glb deste personagem.
@export var modelos: Array[Node3D] = []
## Esconde as formas simples antigas.
@export var esconder_formas_antigas: bool = true
@export var formas_antigas: Array[String] = ["Corpo", "Cabeca", "OrelhaE", "OrelhaD", "Cauda", "Focinho"]

var _personagem: Node3D


func _ready() -> void:
	_personagem = get_parent() as Node3D
	_esconder_formas()


## Troca a lista de modelos depois que a cena já começou
## (o filhote cria o modelo sorteado em tempo de jogo).
func definir_modelos(lista: Array[Node3D]) -> void:
	modelos = lista
	_esconder_formas()


func _esconder_formas() -> void:
	if not esconder_formas_antigas or modelos.is_empty():
		return
	for nome in formas_antigas:
		var forma := _personagem.find_child(nome, true, false) as Node3D
		if forma and not _faz_parte_de_um_modelo(forma):
			forma.visible = false


func _faz_parte_de_um_modelo(no: Node) -> bool:
	for m in modelos:
		if m and (m == no or m.is_ancestor_of(no)):
			return true
	return false

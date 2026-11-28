# =====================================================================
# Vida.gd  —  "Barra de vida" reutilizável
# ---------------------------------------------------------------------
# É um COMPONENTE: um nó "Vida" (tipo Node) que você coloca dentro de
# qualquer personagem (pai, mãe, filhote, criatura). Assim todos usam
# a mesma regra de dano e cura, sem repetir código.
#
# Quem quiser causar dano faz:   alvo.get_node("Vida").receber_dano(10)
# Quem quiser saber se acabou:   vida.acabou.connect(minha_funcao)
# =====================================================================
class_name Vida
extends Node

signal mudou(atual: float, maximo: float)
signal acabou()   # chegou a 0

@export var maximo: float = 100.0
var atual: float = 0.0
## Escudo (dom Escudo de Folhas): absorve o dano antes da vida.
var escudo: float = 0.0


func _ready() -> void:
	atual = maximo


## Dá um escudo (não soma: fica com o maior entre o atual e o novo).
func dar_escudo(quantidade: float) -> void:
	escudo = maxf(escudo, quantidade)
	mudou.emit(atual, maximo)


func receber_dano(quantidade: float) -> void:
	if atual <= 0.0:
		return   # já desmaiado, não apanha mais
	if escudo > 0.0:
		var absorvido := minf(escudo, quantidade)
		escudo -= absorvido
		quantidade -= absorvido
		if quantidade <= 0.0:
			mudou.emit(atual, maximo)
			return
	atual = maxf(atual - quantidade, 0.0)
	mudou.emit(atual, maximo)
	if atual <= 0.0:
		acabou.emit()


func curar(quantidade: float) -> void:
	atual = minf(atual + quantidade, maximo)
	mudou.emit(atual, maximo)


## Troca o máximo (ex.: filhote cresceu) mantendo a mesma porcentagem.
func mudar_maximo(novo_maximo: float) -> void:
	var proporcao := atual / maximo
	maximo = novo_maximo
	atual = maximo * proporcao
	mudou.emit(atual, maximo)


func esta_ferido() -> bool:
	return atual < maximo


func texto() -> String:
	var t := "%d/%d" % [int(ceil(atual)), int(maximo)]
	if escudo > 0.0:
		t += " (+%d escudo)" % int(ceil(escudo))
	return t

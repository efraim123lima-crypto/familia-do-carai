# =====================================================================
# Inventario.gd  —  Mochila e Hotbar do pai (Módulo 14)
# ---------------------------------------------------------------------
# AUTOLOAD (depois do FamiliaManager).
#
# As QUANTIDADES ficam no estoque da família (FamiliaManager.estoque):
# o que os filhotes e espíritos levam para a toca aparece na mochila, e o
# que o pai coleta vai para o mesmo lugar. Aqui só fica a ARRUMAÇÃO:
#   slots[0..7]   -> a HOTBAR (teclas 1 a 8 ou rodinha do mouse)
#   slots[8..31]  -> o resto da MOCHILA (tecla I)
# Cada slot guarda o id de um item ("graveto", "machado", "bloco_pedra"...)
# ou "" se estiver vazio. Um item que acaba (0) libera o slot; um item
# novo entra no primeiro slot livre (blocos e ferramentas preferem a hotbar).
# =====================================================================
extends Node

signal mudou()
signal selecao_mudou(indice: int)

const TOTAL := 32
const HOTBAR := 8

var slots: Array[String] = []
var selecionado := 0


func _ready() -> void:
	slots.resize(TOTAL)
	slots.fill("")
	FamiliaManager.estoque_mudou.connect(func(_e): sincronizar())
	sincronizar()


func quantidade(id: String) -> int:
	return int(FamiliaManager.estoque.get(id, 0)) if id != "" else 0


func item_selecionado() -> String:
	return slots[selecionado]


func selecionar(indice: int) -> void:
	selecionado = posmod(indice, HOTBAR)
	selecao_mudou.emit(selecionado)


## Troca dois slots de lugar (arrastar na tela do inventário).
func trocar(a: int, b: int) -> void:
	if a == b or a < 0 or b < 0 or a >= TOTAL or b >= TOTAL:
		return
	var t := slots[a]
	slots[a] = slots[b]
	slots[b] = t
	mudou.emit()


## Arruma os slots conforme o estoque: tira o que acabou e põe o que chegou.
func sincronizar() -> void:
	for i in TOTAL:
		if slots[i] != "" and quantidade(slots[i]) <= 0:
			slots[i] = ""
	for id in FamiliaManager.estoque:
		if quantidade(id) > 0 and not slots.has(id):
			var tipo: String = Catalogo.info_item(id).get("tipo", "")
			var livre := _primeiro_livre(0)
			if tipo == "" and livre < HOTBAR and _livres_na_hotbar() <= 2:
				# recursos simples deixam 2 lugares da hotbar para ferramentas/blocos
				var fora := _primeiro_livre(HOTBAR)
				if fora >= 0:
					livre = fora
			if livre >= 0:
				slots[livre] = id
	mudou.emit()


func _primeiro_livre(desde: int) -> int:
	for i in range(desde, TOTAL):
		if slots[i] == "":
			return i
	return -1


func _livres_na_hotbar() -> int:
	var n := 0
	for i in HOTBAR:
		if slots[i] == "":
			n += 1
	return n


# ---------- Save ----------
func para_dicionario() -> Dictionary:
	return {"slots": Array(slots), "selecionado": selecionado}


func carregar_dicionario(d: Dictionary) -> void:
	slots.fill("")
	var lista: Array = d.get("slots", [])
	for i in mini(lista.size(), TOTAL):
		slots[i] = str(lista[i])
	selecionado = clampi(int(d.get("selecionado", 0)), 0, HOTBAR - 1)
	sincronizar()


func reiniciar() -> void:
	slots.fill("")
	selecionado = 0
	sincronizar()

# =====================================================================
# AdaptadorModelo.gd  —  Encaixa um modelo .glb num personagem antigo
# ---------------------------------------------------------------------
# Vai num nó "AdaptadorModelo" (Node) dentro da mãe ou do filhote.
# Ele faz duas coisas:
#   1) Esconde o boneco antigo de formas simples (Corpo, Cabeca, Orelhas...)
#      — os nós continuam lá; desmarque "esconder_formas_antigas" para voltar.
#   2) Faz os pontos de roupa (PontoCabeca, PontoPescoco, PontoCorpo)
#      SEGUIREM os ossos do modelo a cada quadro. Assim chapéus, lenços e
#      vestidos do guarda-roupa ficam no lugar certo, inclusive com animação.
#
# Se houver mais de um modelo (filhote: criança e adolescente), ele usa
# sempre o que estiver VISÍVEL.
# =====================================================================
class_name AdaptadorModelo
extends Node

## Os modelos .glb deste personagem (o visível é o usado).
@export var modelos: Array[Node3D] = []
## Esconde as formas simples antigas.
@export var esconder_formas_antigas: bool = true
@export var formas_antigas: Array[String] = ["Corpo", "Cabeca", "OrelhaE", "OrelhaD", "Cauda", "Focinho"]
## Tamanho das roupas neste modelo (o modelo tem cabeça e corpo mais finos que o boneco antigo).
@export_range(0.2, 2.0, 0.05) var tamanho_roupas: float = 0.6

@export_group("Pontos de roupa")
## Osso de cada ponto + ajuste (em metros, no espaço do personagem: +Y = cima, -Z = frente).
@export var osso_cabeca: String = "Head"
@export var ajuste_cabeca: Vector3 = Vector3(0.0, 0.1, 0.0)
@export var osso_pescoco: String = "Neck"
@export var ajuste_pescoco: Vector3 = Vector3(0.0, 0.03, 0.0)
@export var osso_corpo: String = "Hips"
@export var ajuste_corpo: Vector3 = Vector3(0.0, 0.05, 0.0)

var _pontos := {}        # nome do ponto -> Marker3D
var _ligados := {}       # esqueletos já conectados
var _personagem: Node3D


func _ready() -> void:
	_personagem = get_parent() as Node3D
	# O personagem usa esta variável ao vestir as roupas (mae.gd / filhote.gd).
	# Como este nó fica pronto ANTES do personagem, o valor já vale na primeira vez.
	_personagem.set("tamanho_roupa", tamanho_roupas)

	if esconder_formas_antigas:
		for nome in formas_antigas:
			var forma := _personagem.find_child(nome, true, false) as Node3D
			if forma and not _faz_parte_de_um_modelo(forma):
				forma.visible = false

	for nome in ["PontoCabeca", "PontoPescoco", "PontoCorpo"]:
		var ponto := _personagem.find_child(nome, true, false) as Node3D
		if ponto:
			_pontos[nome] = ponto

	_ligar_esqueletos()


## Troca a lista de modelos depois que a cena já começou
## (o filhote cria o modelo sorteado em tempo de jogo).
func definir_modelos(lista: Array[Node3D]) -> void:
	modelos = lista
	if esconder_formas_antigas:
		for nome in formas_antigas:
			var forma := _personagem.find_child(nome, true, false) as Node3D
			if forma and not _faz_parte_de_um_modelo(forma):
				forma.visible = false
	_ligar_esqueletos()


## Os pontos são atualizados quando o esqueleto termina a pose final
## (depois da AnimacaoProcedural e das molas), senão as roupas ficariam
## paradas na pose de descanso enquanto o corpo anda.
func _ligar_esqueletos() -> void:
	for m in modelos:
		if m == null:
			continue
		var esq: Skeleton3D = _achar_esqueleto(m)
		if esq and not _ligados.has(esq):
			_ligados[esq] = true
			esq.skeleton_updated.connect(_on_esqueleto_atualizado.bind(m, esq))


func _on_esqueleto_atualizado(modelo: Node3D, esqueleto: Skeleton3D) -> void:
	if modelo != _modelo_visivel():
		return
	_mover_ponto("PontoCabeca", esqueleto, osso_cabeca, ajuste_cabeca)
	_mover_ponto("PontoPescoco", esqueleto, osso_pescoco, ajuste_pescoco)
	_mover_ponto("PontoCorpo", esqueleto, osso_corpo, ajuste_corpo)


## Coloca o ponto em cima do osso (+ ajuste). A ROTAÇÃO do ponto não muda,
## então a "frente" das roupas continua sendo a frente do personagem.
func _mover_ponto(nome: String, esqueleto: Skeleton3D, osso: String, ajuste: Vector3) -> void:
	if not _pontos.has(nome):
		return
	var indice := _achar_osso(esqueleto, osso)
	if indice < 0:
		return
	var ponto: Node3D = _pontos[nome]
	var osso_mundo: Vector3 = esqueleto.global_transform * esqueleto.get_bone_global_pose(indice).origin
	var pai_do_ponto := ponto.get_parent() as Node3D
	ponto.global_position = osso_mundo + pai_do_ponto.global_basis * ajuste


func _modelo_visivel() -> Node3D:
	for m in modelos:
		if m and m.is_visible_in_tree():
			return m
	return null


func _faz_parte_de_um_modelo(no: Node) -> bool:
	for m in modelos:
		if m and (m == no or m.is_ancestor_of(no)):
			return true
	return false


func _achar_esqueleto(raiz: Node) -> Skeleton3D:
	var achados := raiz.find_children("*", "Skeleton3D", true, false)
	return achados[0] as Skeleton3D if not achados.is_empty() else null


## Aceita "Head", "mixamorig:Head" ou "mixamorig_Head".
func _achar_osso(esqueleto: Skeleton3D, nome: String) -> int:
	var indice := esqueleto.find_bone(nome)
	if indice >= 0:
		return indice
	for b in esqueleto.get_bone_count():
		var n := esqueleto.get_bone_name(b)
		if n.ends_with(":" + nome) or n.ends_with("_" + nome):
			return b
	return -1

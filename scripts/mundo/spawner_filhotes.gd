# =====================================================================
# SpawnerFilhotes.gd  —  Coloca o boneco 3D no mundo quando um filhote nasce
# ---------------------------------------------------------------------
# Vai no nó "Familia" (Node3D) da cena do mundo. A posição desse nó é a
# "toca": os filhotes nascem e passeiam em volta dela.
# =====================================================================
extends Node3D

# preload = carrega a cena do filhote uma vez só, quando o jogo abre
const CENA_FILHOTE := preload("res://cenas/personagens/filhote.tscn")


func _ready() -> void:
	FamiliaManager.filhote_nasceu.connect(_on_filhote_nasceu)
	# Se já existirem filhotes (no futuro, vindos de um save), cria todos
	for f in FamiliaManager.filhotes:
		_on_filhote_nasceu(f)


func _on_filhote_nasceu(ficha: DadosFilhote) -> void:
	var boneco = CENA_FILHOTE.instantiate()   # sem ":=" de propósito: assim podemos chamar configurar()
	boneco.configurar(ficha, global_position)
	add_child(boneco)
	boneco.position = Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0))

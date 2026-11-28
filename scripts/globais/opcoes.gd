# =====================================================================
# Opcoes.gd  —  Configurações do jogador (Módulo 13)
# ---------------------------------------------------------------------
# AUTOLOAD. Fica DEPOIS do SomManager na lista (porque mexe no volume dele).
# Guarda as opções num arquivo separado do save do jogo:
#   user://opcoes.cfg   (assim "Novo Jogo" não apaga as suas opções)
# =====================================================================
extends Node

const CAMINHO := "user://opcoes.cfg"

var volume_musica: float = 70.0        # 0 a 100
var volume_efeitos: float = 80.0       # 0 a 100
var sensibilidade_nivel: float = 5.0   # 1 a 10
var tela_cheia: bool = false
var mostrar_hud_teste: bool = false    # ajuda do HUD (lista de teclas) — tecla F1 liga/desliga


func _ready() -> void:
	carregar()
	aplicar()


## Sensibilidade real usada pelo pai ao mexer o mouse.
func get_sensibilidade() -> float:
	return 0.0005 * sensibilidade_nivel


## Aplica tudo (volume, tela cheia...). Chame depois de mudar qualquer opção.
func aplicar() -> void:
	SomManager.definir_volumes(volume_musica, volume_efeitos)
	var modo_desejado := DisplayServer.WINDOW_MODE_FULLSCREEN if tela_cheia else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != modo_desejado:
		DisplayServer.window_set_mode(modo_desejado)


func salvar() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("som", "musica", volume_musica)
	cfg.set_value("som", "efeitos", volume_efeitos)
	cfg.set_value("controles", "sensibilidade", sensibilidade_nivel)
	cfg.set_value("tela", "tela_cheia", tela_cheia)
	cfg.set_value("tela", "mostrar_hud_teste", mostrar_hud_teste)
	cfg.save(CAMINHO)


func carregar() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CAMINHO) != OK:
		return   # primeira vez: fica com os valores padrão
	volume_musica = cfg.get_value("som", "musica", volume_musica)
	volume_efeitos = cfg.get_value("som", "efeitos", volume_efeitos)
	sensibilidade_nivel = cfg.get_value("controles", "sensibilidade", sensibilidade_nivel)
	tela_cheia = cfg.get_value("tela", "tela_cheia", tela_cheia)
	mostrar_hud_teste = cfg.get_value("tela", "mostrar_hud_teste", mostrar_hud_teste)

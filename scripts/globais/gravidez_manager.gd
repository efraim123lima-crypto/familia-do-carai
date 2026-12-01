# =====================================================================
# GravidezManager.gd  —  Controla a gestação da mãe raposa
# ---------------------------------------------------------------------
# Também é um AUTOLOAD. Regra do jogo: a gestação dura EXATAMENTE
# 1 dia inteiro de jogo (1440 minutos), contado a partir do momento
# em que a mãe engravida. Ex.: engravidou no Dia 2 às 15:30
#   -> o filhote nasce no Dia 3 às 15:30.
#
# Ele não conta tempo sozinho: escuta o aviso "minuto_passou" do
# TimeManager. Por isso funciona também com o tempo acelerado ou
# quando a mãe dorme e o tempo é pulado.
#
# IMPORTANTE: na lista de Autoloads, TimeManager precisa vir ANTES deste.
# =====================================================================
extends Node

# ---------- SINAIS ----------
signal gravidez_iniciada()
signal progresso_mudou(porcentagem: float)  # 0.0 a 100.0
signal nascimento()                         # o Módulo de Filhos vai escutar este aviso

# ---------- ESTADO ----------
var gravida: bool = false
var minuto_da_concepcao: int = 0            # minuto absoluto do TimeManager na concepção
var duracao_em_minutos: int = 0             # preenchido no _ready (= 1 dia)


func _ready() -> void:
	duracao_em_minutos = TimeManager.MINUTOS_POR_DIA
	# Conecta: "quando o TimeManager avisar que um minuto passou, chame _on_minuto_passou"
	TimeManager.minuto_passou.connect(_on_minuto_passou)


## Chame isto quando a mãe engravidar (no futuro, vindo de um evento do jogo).
## Retorna false se ela já estiver grávida.
func engravidar() -> bool:
	if gravida:
		return false
	gravida = true
	minuto_da_concepcao = TimeManager.get_minuto_absoluto()
	print("[Gravidez] Começou em ", TimeManager.get_texto_relogio())
	gravidez_iniciada.emit()
	progresso_mudou.emit(0.0)
	return true


## Porcentagem da gestação (0 a 100). Útil para uma barrinha na interface.
func get_progresso() -> float:
	if not gravida:
		return 0.0
	var passados := TimeManager.get_minuto_absoluto() - minuto_da_concepcao
	return clampf(passados * 100.0 / duracao_em_minutos, 0.0, 100.0)


## Quanto falta, em texto, ex.: "13h 20min"
@warning_ignore("integer_division")
func get_tempo_restante_texto() -> String:
	if not gravida:
		return "-"
	var faltam := maxi(duracao_em_minutos - (TimeManager.get_minuto_absoluto() - minuto_da_concepcao), 0)
	@warning_ignore("integer_division")
	return "%dh %02dmin" % [faltam / 60, faltam % 60]


func _on_minuto_passou(_dia: int, _hora: int, minuto: int) -> void:
	if not gravida:
		return

	# Avisa o progresso a cada 10 minutos de jogo (não precisa ser a cada minuto).
	if minuto % 10 == 0:
		progresso_mudou.emit(get_progresso())

	var minutos_passados := TimeManager.get_minuto_absoluto() - minuto_da_concepcao
	if minutos_passados >= duracao_em_minutos:
		_dar_a_luz()


func _dar_a_luz() -> void:
	gravida = false
	print("[Gravidez] Nasceu um filhote em ", TimeManager.get_texto_relogio(), "!")
	progresso_mudou.emit(100.0)
	nascimento.emit()

# =====================================================================
# TimeManager.gd  —  O "relógio" global do jogo
# ---------------------------------------------------------------------
# Este script é um AUTOLOAD (Singleton): o Godot o carrega sozinho
# quando o jogo abre, e QUALQUER outro script pode acessá-lo escrevendo
# apenas "TimeManager". Ex.: TimeManager.hora, TimeManager.pausar()
#
# Ele NÃO desenha nada na tela. Só conta o tempo e "avisa" (emite sinais)
# quando um minuto, uma hora ou um dia passa. Outros sistemas (sol,
# gravidez, crescimento dos filhos...) só escutam esses avisos.
# =====================================================================
extends Node

# ---------- SINAIS (os "avisos" que este relógio dispara) ----------
signal minuto_passou(dia: int, hora: int, minuto: int)
signal hora_passou(dia: int, hora: int)
signal dia_passou(dia: int)                 # disparado à meia-noite
signal periodo_mudou(periodo: String)       # "madrugada", "manha", "tarde", "noite"

# ---------- CONSTANTES ----------
const MINUTOS_POR_DIA: int = 1440           # 24 h * 60 min

# ---------- CONFIGURAÇÕES (mude à vontade) ----------
## Quantos SEGUNDOS REAIS dura 1 dia inteiro no jogo. 600 = 10 minutos reais.
@export var segundos_reais_por_dia: float = 600.0
## Hora em que o jogo começa (6 = 06:00 da manhã).
@export var hora_inicial: int = 6
## Multiplicador de velocidade (1 = normal, 60 = muito rápido, útil para testes).
var velocidade: float = 1.0
## Se true, o tempo para (menus, cutscenes...).
var pausado: bool = false

# ---------- ESTADO ATUAL ----------
# minutos_totais é a "fonte da verdade": quantos minutos de jogo se
# passaram desde o início do Dia 1 às 00:00. Todo o resto é calculado a partir dele.
var minutos_totais: float = 0.0
var dia: int = 1
var hora: int = 0
var minuto: int = 0
var periodo: String = ""

# Guarda o último minuto inteiro já processado (para não repetir avisos).
var _ultimo_minuto_inteiro: int = 0


func _ready() -> void:
	minutos_totais = hora_inicial * 60.0
	_ultimo_minuto_inteiro = int(minutos_totais)
	_calcular_a_partir_de(_ultimo_minuto_inteiro)
	periodo = _calcular_periodo(hora)


# _process roda a cada quadro (frame). "delta" = segundos desde o último quadro.
func _process(delta: float) -> void:
	if pausado:
		return
	# Converte segundos reais em minutos de jogo.
	var minutos_por_segundo: float = MINUTOS_POR_DIA / segundos_reais_por_dia
	minutos_totais += delta * minutos_por_segundo * velocidade
	_processar_minutos_novos()


## Pula o tempo para frente (ex.: dormir 8 horas -> avancar_minutos(480)).
## Todos os avisos são disparados, então a gravidez/crescimento continuam corretos.
func avancar_minutos(quantidade: float) -> void:
	minutos_totais += quantidade
	_processar_minutos_novos()


## Usado pelo SaveManager: coloca o relógio num momento exato, SEM disparar avisos.
func carregar_minutos(total: float) -> void:
	minutos_totais = total
	_ultimo_minuto_inteiro = int(total)
	_calcular_a_partir_de(_ultimo_minuto_inteiro)
	periodo = _calcular_periodo(hora)


func pausar() -> void:
	pausado = true


func continuar() -> void:
	pausado = false


## Retorna de 0.0 (meia-noite) a 1.0 (meia-noite seguinte). 0.5 = meio-dia.
## Usado pelo ciclo de luz para girar o sol.
func get_progresso_do_dia() -> float:
	return fmod(minutos_totais, MINUTOS_POR_DIA) / MINUTOS_POR_DIA


## Texto pronto para a interface, ex.: "Dia 3 - 07:05"
func get_texto_relogio() -> String:
	return "Dia %d - %02d:%02d" % [dia, hora, minuto]


## Minuto absoluto (inteiro) que o relógio está processando agora.
## Use isto (e não minutos_totais) para contar prazos como a gravidez:
## funciona certo até quando o tempo é pulado de uma vez.
func get_minuto_absoluto() -> int:
	return _ultimo_minuto_inteiro


func eh_noite() -> bool:
	return hora >= 19 or hora < 5


# ---------------------------------------------------------------------
# Lua cheia (Módulo 11)
# A noite de lua cheia começa às 19h do dia de lua cheia e vai até as 5h do dia seguinte.
# ---------------------------------------------------------------------
## A cada quantos dias tem lua cheia (4 = Dia 4, 8, 12...).
@export var intervalo_lua_cheia: int = 4


func eh_dia_de_lua_cheia(d: int) -> bool:
	return d > 0 and d % intervalo_lua_cheia == 0


func eh_noite_de_lua_cheia() -> bool:
	return (hora >= 19 and eh_dia_de_lua_cheia(dia)) or (hora < 5 and eh_dia_de_lua_cheia(dia - 1))


## O dia da próxima lua cheia (pode ser hoje).
func get_proxima_lua_cheia() -> int:
	var d := dia
	while not eh_dia_de_lua_cheia(d):
		d += 1
	return d


# ---------------------------------------------------------------------
# Funções internas (o "_" no começo do nome indica que são de uso interno)
# ---------------------------------------------------------------------

# Percorre cada minuto inteiro que passou desde o último quadro e dispara
# os avisos na ordem certa. Assim, mesmo em velocidade alta nenhum
# minuto/hora/dia é "pulado".
func _processar_minutos_novos() -> void:
	var minuto_atual_inteiro := int(minutos_totais)
	while _ultimo_minuto_inteiro < minuto_atual_inteiro:
		_ultimo_minuto_inteiro += 1
		_calcular_a_partir_de(_ultimo_minuto_inteiro)

		minuto_passou.emit(dia, hora, minuto)

		if minuto == 0:
			hora_passou.emit(dia, hora)
			if hora == 0:
				dia_passou.emit(dia)
			var novo_periodo := _calcular_periodo(hora)
			if novo_periodo != periodo:
				periodo = novo_periodo
				periodo_mudou.emit(periodo)


# (a linha abaixo só silencia um aviso amarelo do Godot sobre divisão de inteiros — é proposital)
@warning_ignore("integer_division")
func _calcular_a_partir_de(total: int) -> void:
	@warning_ignore("integer_division")
	dia = total / MINUTOS_POR_DIA + 1
	var minuto_do_dia := total % MINUTOS_POR_DIA
	@warning_ignore("integer_division")
	hora = minuto_do_dia / 60
	minuto = minuto_do_dia % 60


func _calcular_periodo(h: int) -> String:
	if h >= 5 and h < 12:
		return "manha"
	elif h >= 12 and h < 18:
		return "tarde"
	elif h >= 18:
		return "noite"
	return "madrugada"

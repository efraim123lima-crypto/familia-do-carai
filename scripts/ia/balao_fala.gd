# =====================================================================
# BalaoFala.gd  —  Balão de fala 3D em cima da cabeça (Módulo 16)
# ---------------------------------------------------------------------
# Um Label3D que sempre olha para a câmera, aparece e some suavemente.
#   balao.falar("Mama!")               -> fala se não falou há pouco
#   balao.falar("Medo!", 2.5, true)     -> urgente: fala mesmo assim
# "intervalo_minimo" evita que o personagem fale o tempo todo.
# =====================================================================
class_name BalaoFala
extends Label3D

## Segundos mínimos entre duas falas comuns (as urgentes ignoram).
@export var intervalo_minimo: float = 6.0

var _tween: Tween = null
var _ultima_fala_ms := -100000


func _ready() -> void:
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	no_depth_test = true          # aparece mesmo atrás de folhas/cabelo
	fixed_size = false
	font_size = 40
	outline_size = 14
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # frases longas quebram em 2 linhas
	width = 420.0
	modulate = Color(1, 0.95, 0.7, 0)   # amarelinho: diferente da placa com o nome
	outline_modulate = Color(0.1, 0.07, 0.05, 0)
	render_priority = 10
	visible = false


## true se pode falar agora (passou o intervalo).
func pode_falar() -> bool:
	return Time.get_ticks_msec() - _ultima_fala_ms > intervalo_minimo * 1000.0


func falar(texto: String, segundos: float = 2.6, urgente: bool = false) -> bool:
	if texto == "" or (not urgente and not pode_falar()):
		return false
	_ultima_fala_ms = Time.get_ticks_msec()
	text = texto
	visible = true
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	# aparece (0,25 s) -> fica -> some (0,4 s)
	_tween.tween_method(_alfa, 0.0, 1.0, 0.25)
	_tween.tween_interval(segundos)
	_tween.tween_method(_alfa, 1.0, 0.0, 0.4)
	_tween.tween_callback(func(): visible = false)
	return true


func _alfa(a: float) -> void:
	modulate = Color(1, 0.95, 0.7, a)
	outline_modulate = Color(0.1, 0.07, 0.05, a)

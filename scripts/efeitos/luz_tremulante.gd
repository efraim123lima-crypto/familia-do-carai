# =====================================================================
# LuzTremulante.gd  —  OmniLight3D que tremula como uma chama
# ---------------------------------------------------------------------
# A energia oscila suave entre energia_min e energia_max (ruído, não um
# seno certinho) e o alcance respira um pouco em volta de "alcance".
# "forca" multiplica tudo (ex.: 0.6 para as chamas em órbita).
# =====================================================================
class_name LuzTremulante
extends OmniLight3D

@export var energia_min: float = 2.5
@export var energia_max: float = 4.0
@export var alcance: float = 8.0
@export_range(0.0, 2.0, 0.05) var forca: float = 1.0

var _ruido := FastNoiseLite.new()
var _t := 0.0


func _ready() -> void:
	_ruido.seed = randi()
	_ruido.frequency = 2.2
	_t = randf() * 100.0
	shadow_enabled = false
	omni_range = alcance


func _process(delta: float) -> void:
	_t += delta
	var n := 0.5 + 0.5 * _ruido.get_noise_1d(_t * 6.0)            # 0..1, tremido
	var lento := 0.5 + 0.5 * sin(_t * 1.7)                         # respiração
	light_energy = lerpf(energia_min, energia_max, clampf(n * 0.8 + lento * 0.2, 0.0, 1.0)) * forca
	omni_range = alcance * (0.95 + 0.05 * n)

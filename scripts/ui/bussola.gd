# =====================================================================
# Bussola.gd  —  Radar/bússola no canto da tela (Módulo 14)
# ---------------------------------------------------------------------
# Um círculo no canto superior direito. O centro é o pai e o "para cima"
# é para onde ele está olhando (gira com a câmera). Mostra:
#   T  verde   -> a Toca (Clareira)
#   B  amarelo -> o recurso do Bosque mais perto (frutinha, madeira, pedra)
#   S  roxo    -> as Terras Sombrias
#   F  verde-escuro -> a Floresta Densa
#   D  areia   -> o Deserto Árido      G  branco -> a Tundra Nevada (gelo)
#   !  vermelho-> a Sombra Anciã (se estiver acordada)
#   N          -> o norte
# O que está longe fica preso na borda, com a distância em metros.
# =====================================================================
class_name Bussola
extends Control

const RAIO := 70.0          # tamanho do círculo na tela (px)
const ALCANCE := 45.0       # metros do centro até a borda

var _fonte := ThemeDB.fallback_font


func _ready() -> void:
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -RAIO * 2.0 - 24.0
	offset_right = -24.0
	offset_top = 24.0
	offset_bottom = 24.0 + RAIO * 2.0 + 18.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_d: float) -> void:
	queue_redraw()


func _draw() -> void:
	var pai := get_tree().get_first_node_in_group("pai") as Node3D
	var cam := get_viewport().get_camera_3d()
	if pai == null or cam == null:
		return
	var centro := Vector2(RAIO, RAIO)
	draw_circle(centro, RAIO, Color(0.05, 0.07, 0.08, 0.55))
	draw_arc(centro, RAIO, 0.0, TAU, 48, Color(0.9, 0.85, 0.7, 0.8), 2.0)
	draw_arc(centro, RAIO * 0.5, 0.0, TAU, 32, Color(0.9, 0.85, 0.7, 0.2), 1.0)
	# para onde a câmera olha (no chão) = "para cima" no radar
	var frente := -cam.global_basis.z
	var ang_cam := atan2(frente.x, -frente.z)
	# Norte (-Z do mundo)
	_marcar(pai.global_position + Vector3(0, 0, -1000), pai, ang_cam, "N", Color(0.95, 0.95, 0.95), false)
	# Toca
	var toca := get_tree().get_first_node_in_group("marco_toca") as Node3D
	if toca == null:
		toca = get_tree().get_first_node_in_group("zona_segura") as Node3D
	if toca:
		_marcar(toca.global_position, pai, ang_cam, "T", Color(0.45, 1.0, 0.5), true)
	# Bosque: recurso mais perto que ainda tem algo para colher
	var melhor: Node3D = null
	var menor := INF
	for no in get_tree().get_nodes_in_group("fonte_recurso"):
		var f := no as Node3D
		if str(f.get("tipo")) == "cristal" or f.call("esta_vazia"):
			continue
		var d := f.global_position.distance_to(pai.global_position)
		if d < menor:
			menor = d
			melhor = f
	if melhor:
		_marcar(melhor.global_position, pai, ang_cam, "B", Color(1.0, 0.85, 0.3), true)
	# Terras Sombrias
	var sombrio := get_tree().get_first_node_in_group("marco_sombrio") as Node3D
	if sombrio == null:
		sombrio = get_tree().get_first_node_in_group("zona_perigosa") as Node3D
	if sombrio:
		_marcar(sombrio.global_position, pai, ang_cam, "S", Color(0.8, 0.45, 1.0), true)
	# Floresta de Pinheiros
	var pinheiral := get_tree().get_first_node_in_group("marco_pinheiral") as Node3D
	if pinheiral:
		_marcar(pinheiral.global_position, pai, ang_cam, "F", Color(0.3, 0.75, 0.45), true)
	for par in [["marco_deserto", "D", Color(0.95, 0.8, 0.45)], ["marco_tundra", "G", Color(0.9, 0.95, 1.0)]]:
		var m := get_tree().get_first_node_in_group(par[0]) as Node3D
		if m:
			_marcar(m.global_position, pai, ang_cam, par[1], par[2], true)
	# Sombra Anciã
	var chefe := get_tree().get_first_node_in_group("chefe") as Node3D
	if chefe:
		_marcar(chefe.global_position, pai, ang_cam, "!", Color(1.0, 0.25, 0.3), true)
	# o pai (seta no centro)
	draw_colored_polygon(PackedVector2Array([centro + Vector2(0, -8), centro + Vector2(6, 6), centro + Vector2(-6, 6)]), Color(1, 1, 1))
	draw_string(_fonte, Vector2(0, RAIO * 2.0 + 15.0), "T toca F flor. D des. G gelo S ilhas", HORIZONTAL_ALIGNMENT_CENTER, RAIO * 2.0, 11, Color(0.9, 0.9, 0.9, 0.85))


func _marcar(ponto: Vector3, pai: Node3D, ang_cam: float, letra: String, cor: Color, com_distancia: bool) -> void:
	var rel := Vector2(ponto.x - pai.global_position.x, ponto.z - pai.global_position.z)
	var dist := rel.length()
	# gira para a câmera olhar "para cima"
	var r := rel.rotated(-ang_cam)
	var p := r / ALCANCE * RAIO
	var na_borda := p.length() > RAIO - 9.0
	if na_borda:
		p = p.normalized() * (RAIO - 9.0)
	var tela := Vector2(RAIO, RAIO) + p
	draw_circle(tela, 8.0, Color(0, 0, 0, 0.6))
	draw_circle(tela, 6.5, cor)
	draw_string(_fonte, tela + Vector2(-4, 4), letra, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.05, 0.05, 0.05))
	if com_distancia and na_borda:
		draw_string(_fonte, tela + Vector2(-12, -10), "%dm" % int(dist), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, cor)

# =====================================================================
# MapaUI.gd  —  Mapa do mundo (tecla M) (Módulo 14)
# ---------------------------------------------------------------------
# Criado pelo HudDebug. [M] abre/fecha (Esc também fecha). O jogo continua.
# O desenho do mundo vem do Terreno (Terreno.imagem_mapa: cor de cada bioma
# + sombra do relevo, mar e riachos). Por cima, ao vivo:
#   seta branca  -> o pai (aponta para onde ele olha)
#   T verde      -> a Toca           pontinhos amarelos -> a família
#   quadradinhos -> construções      ! vermelho -> Sombras perto / o chefe
#   nomes dos biomas, o Altar (Ilhas Sombrias) e as suas pontes/blocos
# [Rodinha] aproxima/afasta (o zoom segue o pai).
# =====================================================================
class_name MapaUI
extends Control

const NOMES := [
	["Planície da Toca", Terreno.CENTRO_TOCA + Vector2(0, -22)],
	["Floresta Densa", Terreno.CENTRO_FLORESTA],
	["Deserto Árido", Terreno.CENTRO_DESERTO],
	["Tundra Nevada", Terreno.CENTRO_TUNDRA],
	["Ilhas Sombrias", Terreno.CENTRO_ILHA + Vector2(0, -36)],
]

var _textura: ImageTexture
var _zoom := 1.0
var _fonte := ThemeDB.fallback_font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func esta_aberto() -> bool:
	return visible


func alternar() -> void:
	visible = not visible
	if visible and _textura == null:
		var terreno := get_tree().get_first_node_in_group("terreno")
		if terreno:
			_textura = ImageTexture.create_from_image(terreno.call("imagem_mapa"))
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_M:
			alternar()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE and visible:
			alternar()
			get_viewport().set_input_as_handled()
	elif visible and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = minf(_zoom * 1.25, 4.0)
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = maxf(_zoom / 1.25, 1.0)
			get_viewport().set_input_as_handled()


func _process(_d: float) -> void:
	if visible:
		queue_redraw()


# ---------------------------------------------------------------------
# Desenho
# ---------------------------------------------------------------------
## Quadrado da tela onde o mapa aparece e o "centro" (em metros) que ele mostra.
func _area() -> Rect2:
	var tela := get_viewport_rect().size
	var lado := minf(tela.x, tela.y) - 90.0
	return Rect2((tela - Vector2(lado, lado)) / 2.0 + Vector2(0, 10), Vector2(lado, lado))


func _centro_m() -> Vector2:
	var pai := get_tree().get_first_node_in_group("pai") as Node3D
	if _zoom <= 1.0 or pai == null:
		return Vector2.ZERO
	var meia := Terreno.TAMANHO / 2.0 / _zoom
	var lim := Terreno.TAMANHO / 2.0 - meia
	return Vector2(clampf(pai.global_position.x, -lim, lim), clampf(pai.global_position.z, -lim, lim))


## Metros do mundo (x, z) -> pixel da tela.
func _para_tela(x: float, z: float) -> Vector2:
	var area := _area()
	var c := _centro_m()
	var metros_visiveis := Terreno.TAMANHO / _zoom
	return area.get_center() + Vector2(x - c.x, z - c.y) / metros_visiveis * area.size.x


func _draw() -> void:
	if not visible:
		return
	var area := _area()
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color(0, 0, 0, 0.55))
	draw_rect(area.grow(6), Color(0.08, 0.09, 0.11, 0.95))
	if _textura:
		var c := _centro_m()
		var metros := Terreno.TAMANHO / _zoom
		var origem := Vector2(c.x - metros / 2.0, c.y - metros / 2.0) + Vector2.ONE * Terreno.TAMANHO / 2.0
		draw_texture_rect_region(_textura, area, Rect2(origem, Vector2(metros, metros)))
	draw_rect(area, Color(0.9, 0.85, 0.7), false, 2.0)

	# nomes dos biomas
	for n in NOMES:
		var p := _para_tela(n[1].x, n[1].y)
		if area.has_point(p):
			_texto(p, n[0], 15, Color(1, 1, 1, 0.9), true)

	# construções e blocos
	for no in get_tree().get_nodes_in_group("construcao"):
		var p := _para_tela((no as Node3D).global_position.x, (no as Node3D).global_position.z)
		if area.has_point(p):
			draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), Color(1.0, 0.7, 0.3))
	for b in FamiliaManager.blocos:
		var p := _para_tela(float(b["x"]) + 0.5, float(b["z"]) + 0.5)
		if area.has_point(p):
			draw_rect(Rect2(p - Vector2(1.5, 1.5), Vector2(3, 3)), Color(0.75, 0.55, 0.35))

	# altar / Terras Sombrias
	var sombrio := get_tree().get_first_node_in_group("marco_sombrio") as Node3D
	if sombrio:
		_marca(_para_tela(sombrio.global_position.x, sombrio.global_position.z), "A", Color(0.8, 0.45, 1.0))

	# Toca
	var toca := get_tree().get_first_node_in_group("marco_toca") as Node3D
	if toca:
		_marca(_para_tela(toca.global_position.x, toca.global_position.z), "T", Color(0.45, 1.0, 0.5))

	# família
	for grupo in ["filhote_boneco", "mae"]:
		for no in get_tree().get_nodes_in_group(grupo):
			var p := _para_tela((no as Node3D).global_position.x, (no as Node3D).global_position.z)
			if area.has_point(p):
				draw_circle(p, 3.5, Color(0, 0, 0, 0.7))
				draw_circle(p, 2.5, Color(1.0, 0.85, 0.3) if grupo != "mae" else Color(1.0, 0.5, 0.7))

	# Sombras perto do pai e o chefe
	var pai := get_tree().get_first_node_in_group("pai") as Node3D
	for no in get_tree().get_nodes_in_group("hostil"):
		var h := no as Node3D
		if pai == null or (not h.is_in_group("chefe") and h.global_position.distance_to(pai.global_position) > 60.0):
			continue
		var p := _para_tela(h.global_position.x, h.global_position.z)
		if area.has_point(p):
			_texto(p, "!", 16 if h.is_in_group("chefe") else 13, Color(1.0, 0.25, 0.3), true)

	# o pai: seta para onde olha
	if pai:
		var p := _para_tela(pai.global_position.x, pai.global_position.z)
		var frente := -pai.global_basis.z
		var dir := Vector2(frente.x, frente.z).normalized()
		var lado := Vector2(-dir.y, dir.x)
		var pontos := PackedVector2Array([p + dir * 10.0, p - dir * 6.0 + lado * 6.0, p - dir * 3.0, p - dir * 6.0 - lado * 6.0])
		draw_colored_polygon(pontos, Color(0, 0, 0, 0.8))
		draw_colored_polygon(PackedVector2Array([p + dir * 8.0, p - dir * 4.5 + lado * 4.5, p - dir * 2.0, p - dir * 4.5 - lado * 4.5]), Color.WHITE)

	# norte, título e legenda
	_texto(Vector2(area.get_center().x, area.position.y - 22), "MAPA DO MUNDO   [M] fechar   [Rodinha] zoom %.1fx" % _zoom, 17, Color(1, 1, 1), true)
	_texto(area.position + Vector2(18, 20), "N ↑", 15, Color(1, 1, 1, 0.9), true)
	_texto(Vector2(area.get_center().x, area.end.y + 22),
		"seta = você   T = Toca   A = Altar da Sombra Anciã   • amarelo = família   • rosa = mãe   ■ = construções   ! = Sombras perto", 13, Color(0.9, 0.9, 0.9), true)


func _marca(p: Vector2, letra: String, cor: Color) -> void:
	if not _area().has_point(p):
		return
	draw_circle(p, 9.0, Color(0, 0, 0, 0.7))
	draw_circle(p, 7.5, cor)
	_texto(p + Vector2(0, 1), letra, 12, Color(0.05, 0.05, 0.05), true)


func _texto(p: Vector2, t: String, tamanho: int, cor: Color, centralizado: bool) -> void:
	var largura := _fonte.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho).x
	var pos := p + Vector2(-largura / 2.0 if centralizado else 0.0, tamanho * 0.35)
	draw_string_outline(_fonte, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho, 4, Color(0, 0, 0, 0.85))
	draw_string(_fonte, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, tamanho, cor)

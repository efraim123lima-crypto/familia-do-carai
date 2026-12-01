# =====================================================================
# Icones.gd  —  Ícones dos recursos (gerados no ComfyUI, Módulo 14)
# ---------------------------------------------------------------------
# res://assets/icones/  madeira.png  pedra.png  fruta.png  cristal_lunar.png
# (Areia usa a textura de areia do Poly Haven.)
# Uso:
#   Icones.textura("fruta")                       -> Texture2D
#   Icones.linha({"graveto": 3, "pedra": 2}, 28)  -> HBoxContainer com ícone + número
# =====================================================================
class_name Icones
extends RefCounted

const ARQUIVOS := {
	"graveto": "res://assets/icones/madeira.png",
	"pedra": "res://assets/icones/pedra.png",
	"fruta": "res://assets/icones/fruta.png",
	"cristal": "res://assets/icones/cristal_lunar.png",
	"areia": "res://assets/biomas/texturas/areia_cor.jpg",
}


static func textura(id: String) -> Texture2D:
	var caminho: String = ARQUIVOS.get(id, "")
	return load(caminho) as Texture2D if caminho != "" and ResourceLoader.exists(caminho) else null


## Um ícone com um número ao lado (ex.: madeira x3). "falta" pinta o número de vermelho.
static func item(id: String, texto: String, lado: int, falta := false) -> HBoxContainer:
	var caixa := HBoxContainer.new()
	caixa.add_theme_constant_override("separation", 2)
	caixa.tooltip_text = Catalogo.nome_item(id)
	var icone := TextureRect.new()
	icone.texture = textura(id)
	icone.custom_minimum_size = Vector2(lado, lado)
	icone.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icone.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icone.mouse_filter = Control.MOUSE_FILTER_PASS
	caixa.add_child(icone)
	var rotulo := Label.new()
	rotulo.text = texto
	rotulo.add_theme_font_size_override("font_size", int(lado * 0.62))
	rotulo.add_theme_color_override("font_outline_color", Color.BLACK)
	rotulo.add_theme_constant_override("outline_size", 5)
	if falta:
		rotulo.modulate = Color(1.0, 0.45, 0.45)
	caixa.add_child(rotulo)
	return caixa


## Linha de custo: ícone + quantidade de cada recurso (vermelho se faltar no estoque).
static func linha(custo: Dictionary, lado := 26) -> HBoxContainer:
	var linha_h := HBoxContainer.new()
	linha_h.add_theme_constant_override("separation", 10)
	for id in custo:
		var falta := int(FamiliaManager.estoque.get(id, 0)) < int(custo[id])
		linha_h.add_child(item(id, str(custo[id]), lado, falta))
	return linha_h

# =====================================================================
# CatalogoModelos.gd  —  Sorteia a aparência (o arquivo .glb) de cada filhote
# ---------------------------------------------------------------------
# Coloque os modelos nas pastas:
#   res://assets/modelos/femeas/   -> aparências das fêmeas
#   res://assets/modelos/machos/   -> aparências dos machos
# Qualquer .glb nessas pastas entra no sorteio, sem mexer em código.
#
# O modelo sorteado fica salvo na ficha (DadosFilhote.modelo) e o filhote
# usa o MESMO modelo a vida inteira (só o tamanho muda ao crescer).
#
# Para ter animação e balanço, o .glb precisa de esqueleto Mixamo
# (Hips, Spine, Head, LeftUpLeg...). Os ossos de cauda/orelhas/cabelo
# são criados pelo script ferramentas/ossos_secundarios.py.
# =====================================================================
class_name CatalogoModelos
extends RefCounted

const PASTA_FEMEAS := "res://assets/modelos/femeas/"
const PASTA_MACHOS := "res://assets/modelos/machos/"


## Lista os .glb da pasta do sexo ("fêmea" ou "macho").
static func listar(sexo: String) -> PackedStringArray:
	var pasta := PASTA_MACHOS if sexo == "macho" else PASTA_FEMEAS
	var achados := PackedStringArray()
	var dir := DirAccess.open(pasta)
	if dir == null:
		return achados
	for arquivo in dir.get_files():
		# No jogo exportado os arquivos aparecem como "x.glb.import" / "x.glb.remap"
		var nome := arquivo.trim_suffix(".import").trim_suffix(".remap")
		if nome.to_lower().ends_with(".glb") and not achados.has(pasta + nome):
			achados.append(pasta + nome)
	achados.sort()
	return achados


## Sorteia um modelo para o sexo. Se a pasta estiver vazia, tenta a do outro sexo.
static func sortear(sexo: String) -> String:
	var lista := listar(sexo)
	if lista.is_empty():
		lista = listar("fêmea" if sexo == "macho" else "macho")
	if lista.is_empty():
		push_warning("CatalogoModelos: nenhum .glb em %s nem em %s." % [PASTA_FEMEAS, PASTA_MACHOS])
		return ""
	return lista[randi() % lista.size()]


## O modelo ainda existe? (o arquivo pode ter sido apagado ou renomeado)
static func existe(caminho: String) -> bool:
	return caminho != "" and ResourceLoader.exists(caminho)
